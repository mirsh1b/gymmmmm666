"""DVOR Windows launcher: explicit updates, integrity checks and runtime health."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import queue
import subprocess
import sys
import tempfile
import threading
import time
import traceback

from launcher_runtime import (
    LauncherRuntime, game_core_installed, game_is_running, inspect_package, write_health,
)
from launcher_view import LauncherView
from windows_updater import (
    API, REQUIRED, read_json, release_info, local_matches, download_file,
    recover_interrupted_updates,
)

INSTALL_MARKERS = ("Dvor.exe", "Dvor.pck", "DvorServer.exe", "DvorUpdater.exe",
                   "version.txt", "build_number.txt", "START_GAME.cmd")


def resolve_install_root(launcher_dir: Path, local_app_data=None, home=None) -> Path:
    """Use an existing game folder, otherwise install under the current user's LocalAppData."""
    launcher_dir = Path(launcher_dir).resolve()
    if not inspect_package(launcher_dir) or any((launcher_dir / name).exists() for name in INSTALL_MARKERS):
        return launcher_dir
    if local_app_data is None:
        local_app_data = os.environ.get("LOCALAPPDATA")
    if local_app_data:
        base = Path(local_app_data)
    else:
        base = Path(home or Path.home()) / "AppData" / "Local"
    return (base / "DVOR").resolve()


def updater_command(helper: Path, root: Path, pid: int, tag: str, install: bool = False) -> list[str]:
    command = [str(helper), "--root", str(root), "--pid", str(pid), "--tag", tag]
    if install:
        command.append("--install")
    return command


def build_number(root: Path) -> int:
    try:
        value = int((root / "build_number.txt").read_text(encoding="ascii").strip())
        return max(0, value)
    except (OSError, ValueError):
        return 0


def format_build_label(root: Path, latest_build: int | None = None, install: bool = False) -> str:
    """Describe the installed build accurately, including a clean first install."""
    if install:
        if latest_build is None:
            return "Игра не установлена"
        return f"Игра не установлена   ·   Доступна сборка: {latest_build}"
    installed = build_number(root)
    if latest_build is None:
        return f"Установленная сборка: {installed}"
    return f"Установленная сборка: {installed}   ·   Последняя: {latest_build}"


def _probe_writable(path: Path) -> None:
    with tempfile.NamedTemporaryFile(prefix=".dvor-write-test-", dir=path, delete=False) as stream:
        probe = Path(stream.name)
        stream.write(b"ok")
    probe.unlink(missing_ok=True)


def prepare_install_root(root: Path) -> Path:
    """Create a writable install directory, falling back only for a clean install."""
    root = Path(root).resolve()
    try:
        root.mkdir(parents=True, exist_ok=True)
        _probe_writable(root)
        return root
    except OSError:
        if any((root / name).exists() for name in INSTALL_MARKERS):
            raise
        fallback = (Path.home() / "Games" / "DVOR").resolve()
        fallback.mkdir(parents=True, exist_ok=True)
        _probe_writable(fallback)
        return fallback


def check_updates(root: Path):
    release = read_json(API)
    tag = release.get("tag_name", "")
    # Reuse the response rather than asking GitHub for the same release twice.
    manifest = release_info(tag, build_number(root), release_payload=release)
    changed = [item["name"] for item in manifest["files"]
               if not local_matches(root / item["name"], item)]
    return manifest, changed


def _console_report(message: str) -> None:
    """Write diagnostics when a console exists; PyInstaller windowed builds have none."""
    stream = getattr(sys, "stdout", None)
    if stream is None:
        return
    try:
        stream.write(message + "\n")
        stream.flush()
    except (AttributeError, OSError, UnicodeError, ValueError):
        pass


def self_test(root: Path) -> int:
    missing = inspect_package(root)
    if missing:
        _console_report("PACKAGE FAIL: " + ", ".join(missing))
        return 2
    _console_report("PACKAGE OK: required game, server, updater and launcher files exist.")
    return 0


class Launcher(LauncherView, LauncherRuntime):
    def __init__(self, root: Path, auto_check: bool = True):
        import tkinter as tk
        from tkinter import ttk

        self.tk, self.ttk = tk, ttk
        self.root_dir = root.resolve()
        self.install_mode = not game_core_installed(self.root_dir)
        self.repair_marker = self.root_dir / ".dvor-repair-required"
        self.game_launch_blocked = self.install_mode or self.repair_marker.exists()
        self.process = None
        self.updater_process = None
        self.game_log = self.root_dir / "dvor-session.log"
        self.update_status_path = self.root_dir / "launcher-update-status.json"
        self.manifest = None
        self.update_tag = ""
        self.changed = []
        self.repair_mode = self.repair_marker.exists()
        self.checking = False
        self.diagnosing = False
        self.updating = False
        self.closing = False
        self.last_health_write = 0.0
        self.results = queue.Queue()

        self.root = tk.Tk()
        self.root.title("ДВОР · Лаунчер")
        self.root.geometry("820x490")
        self.root.minsize(630, 450)
        self.root.configure(bg="#0b1017")
        self.root.protocol("WM_DELETE_WINDOW", self.close)

        self.status = tk.StringVar(value="Готов к запуску")
        self.detail = tk.StringVar(value="Проверяем стабильный выпуск игры.")
        self.build = tk.StringVar(value=format_build_label(self.root_dir, install=self.install_mode))
        self.progress_text = tk.StringVar(value="Ожидание")
        self.progress_value = tk.DoubleVar(value=0.0)

        self._build_ui()
        self.log("Launcher started. Root: " + str(self.root_dir))

        previous_update = self.root_dir / "launcher-update-status.json"
        if previous_update.is_file():
            try:
                info = json.loads(previous_update.read_text(encoding="utf-8"))
                if info.get("status") in ("success", "failed"):
                    self.set_detail(
                        "Последнее обновление: " + str(info.get("status")) + " · "
                        + str(info.get("tag", "")) + " · " + str(info.get("detail", "")))
                    self.log("Previous update: " + json.dumps(info, ensure_ascii=False))
            except (OSError, ValueError):
                self.log("Previous update status file is invalid.")

        if self.install_mode:
            self.set_status("ИГРА НЕ УСТАНОВЛЕНА")
            self.set_detail("После проверки можно скачать полную сборку. Сохранения останутся отдельно от файлов игры.")

        self.root.after(80, self._drain_queue)
        if auto_check:
            self.root.after(450, self.check)
        self.root.after(1000, self.poll_game)
        write_health(self.root_dir, "launcher_ready")

    def async_job(self, fn, done):
        def work():
            try:
                result = fn()
                error = None
            except Exception as exc:
                result, error = None, f"{type(exc).__name__}: {exc}"
                trace = traceback.format_exc()
                try:
                    with (self.root_dir / "launcher.log").open("a", encoding="utf-8") as stream:
                        stream.write(f"[{time.strftime('%H:%M:%S')}] ERROR: {error}\n{trace}\n")
                except OSError:
                    pass
            self.results.put((done, result, error))
        threading.Thread(target=work, daemon=True, name="dvor-launcher-worker").start()

    def _drain_queue(self):
        if self.closing:
            return
        while True:
            try:
                callback, result, error = self.results.get_nowait()
            except queue.Empty:
                break
            callback(result, error)
        self.root.after(80, self._drain_queue)

    def check(self):
        if self.checking or self.diagnosing or self.updating:
            return
        self.checking = True
        self.check_button.configure(state="disabled")
        self.update_button.configure(state="disabled")
        self.play_button.configure(state="disabled")
        self.set_status("ПРОВЕРЯЮ РЕЛИЗ И ФАЙЛЫ")
        self.set_detail("Получаю стабильный релиз и сверяю SHA-256 каждого файла. Игра и сохранения не изменяются.")
        self.set_progress(0, "Проверка целостности", indeterminate=True)
        self.async_job(lambda: check_updates(self.root_dir), self.checked)

    def checked(self, result, error):
        self.checking = False
        self.progressbar.stop()
        self.progressbar.configure(mode="determinate")
        self.check_button.configure(state="normal")
        if error:
            self.install_mode = not game_core_installed(self.root_dir)
            # A network error must not turn a known damaged install back into a playable one.
            self.game_launch_blocked = self.game_launch_blocked or self.install_mode or self.repair_marker.exists()
            self.play_button.configure(
                text="ПОВТОРИТЬ ПРОВЕРКУ" if self.game_launch_blocked else "▶  ИГРАТЬ",
                command=self.check if self.game_launch_blocked else self.play, state="normal")
            self.update_button.configure(state="disabled")
            self.set_status("НЕ УДАЛОСЬ ПРОВЕРИТЬ")
            self.set_detail("Ни один игровой файл не изменён. Проверь интернет и повтори попытку. " + error)
            self.set_progress(0, "Проверка не завершена")
            write_health(self.root_dir, "update_check_failed")
            self.log("Update check failed: " + error)
            return

        self.manifest, self.changed = result
        self.update_tag = self.manifest["tag"]
        self.install_mode = not game_core_installed(self.root_dir)
        installed = build_number(self.root_dir)
        self.repair_mode = bool(self.changed) and (installed >= self.manifest["build"] or self.repair_marker.exists())
        if self.repair_mode:
            self.install_mode = False  # Restore an existing install, including a missing EXE or PCK.
        self.game_launch_blocked = self.install_mode or self.repair_mode or any(
            name in {"Dvor.exe", "Dvor.pck"} for name in self.changed)
        try:
            if self.repair_mode:
                self.repair_marker.write_text("Awaiting a clean file verification.\n", encoding="ascii")
            elif not self.changed:
                self.repair_marker.unlink(missing_ok=True)
        except OSError as exc:
            self.log("Could not save integrity status: " + str(exc))
        self.build.set(format_build_label(self.root_dir, latest_build=self.manifest["build"],
                                          install=self.install_mode))
        self._restore_action_buttons()

        if self.install_mode:
            self.update_button.configure(text="УСТАНОВИТЬ", state="disabled")
            if self.changed:
                self.set_status("ГОТОВО К УСТАНОВКЕ")
                self.set_detail(f"Доступна сборка {self.manifest['build']}. Загрузка начнётся только после твоего нажатия.")
                self.log(f"First install available: {self.update_tag}; files={len(self.changed)}")
                write_health(self.root_dir, "install_available")
            else:
                self.set_status("ПАКЕТ НЕПОЛНЫЙ")
                self.set_detail("В релизе не найдено файлов для установки. Повтори проверку позже.")
            self.set_progress(0, "Ожидание установки")
            return

        if self.changed:
            if self.repair_mode:
                self.set_status("НАЙДЕНЫ ПОВРЕЖДЁННЫЕ ФАЙЛЫ")
                self.set_detail(f"Сборка уже актуальна, но повреждено или отсутствует файлов: {len(self.changed)}. Их можно восстановить без удаления сохранений.")
                write_health(self.root_dir, "repair_available")
            else:
                self.set_status("ДОСТУПНО ОБНОВЛЕНИЕ")
                self.set_detail(f"Новая сборка {self.manifest['build']}. Изменится только файлов: {len(self.changed)}; остальное повторно скачивать не нужно.")
                write_health(self.root_dir, "update_available")
            self.log(f"Managed file differences: {self.changed}")
        else:
            self.set_status("ИГРА АКТУАЛЬНА")
            self.set_detail("Файлы проверены. Можно начинать тренировку.")
            self.update_button.configure(text="ОБНОВИТЬ", state="disabled")
            self.log("All managed files pass SHA-256 verification.")
            write_health(self.root_dir, "up_to_date")
        self.set_progress(100, "Проверка завершена")

    def _restore_action_buttons(self):
        action = self.play
        text = "▶  ИГРАТЬ"
        if self.repair_mode:
            action, text = self.update, "ВОССТАНОВИТЬ ИГРУ"
        elif self.install_mode:
            action, text = self.update, "⬇  СКАЧАТЬ ИГРУ"
        elif self.game_launch_blocked and self.changed:
            action, text = self.update, "ОБНОВИТЬ ИГРУ"
        if self.game_launch_blocked and not self.manifest:
            action, text = self.check, "ПРОВЕРИТЬ ФАЙЛЫ"
        ready = bool(self.changed) if action == self.update else not self.game_launch_blocked or action == self.check
        self.play_button.configure(text=text, command=action, state="normal" if ready else "disabled")
        self.check_button.configure(state="normal")
        # A playable older installation can optionally update. Never duplicate the primary repair action.
        self.update_button.configure(text="ОБНОВИТЬ",
                                     state="normal" if self.changed and action == self.play else "disabled")

    def update(self):
        if self.updating or self.checking or self.diagnosing or not self.manifest or not self.changed:
            return
        if self.process is not None and self.process.poll() is None:
            self.set_status("ЗАКРОЙ ИГРУ ПЕРЕД ОБНОВЛЕНИЕМ")
            self.set_detail("Файлы нельзя безопасно заменять, пока Dvor.exe запущен.")
            return
        try:
            if game_is_running():
                self.set_status("ЗАКРОЙ ИГРУ ПЕРЕД ОБНОВЛЕНИЕМ")
                self.set_detail("Обнаружен работающий Dvor.exe. Закрой игру и повтори попытку.")
                return
        except (OSError, subprocess.SubprocessError) as exc:
            self.set_status("НЕ УДАЛОСЬ ПРОВЕРИТЬ ПРОЦЕСС ИГРЫ")
            self.set_detail(str(exc))
            return

        helper_item = next((item for item in self.manifest["files"]
                            if item["name"] == "DvorUpdater.exe"), None)
        if helper_item is None:
            self.set_status("ОШИБКА МАНИФЕСТА")
            self.set_detail("В релизе отсутствует отдельный проверенный обновлятор.")
            return

        self.updating = True
        self.play_button.configure(state="disabled")
        self.check_button.configure(state="disabled")
        self.update_button.configure(state="disabled")
        self.set_status("ГОТОВЛЮ БЕЗОПАСНОЕ ОБНОВЛЕНИЕ")
        self.set_detail("Проверяю отдельный обновлятор. Затем покажу общий прогресс загрузки и проверки файлов.")
        self.set_progress(0, "Подготовка обновлятора", indeterminate=True)
        self.update_status_path.unlink(missing_ok=True)

        def prepare_and_start():
            helper = self.root_dir / "DvorUpdater.exe"
            if not local_matches(helper, helper_item):
                helper = Path(tempfile.mkdtemp(prefix="dvor-launcher-")) / "DvorUpdater.exe"
                download_file(self.update_tag, helper_item, helper)
            command = updater_command(helper, self.root_dir, os.getpid(), self.update_tag,
                                      install=self.install_mode)
            return subprocess.Popen(
                command, cwd=str(self.root_dir), close_fds=True,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))

        self.async_job(prepare_and_start, self.update_started)

    def update_started(self, process, error):
        if error:
            self.updating = False
            self.set_status("НЕ УДАЛОСЬ ЗАПУСТИТЬ ОБНОВЛЕНИЕ")
            self.set_detail(error)
            self.set_progress(0, "Обновление не запущено")
            self.log("Update handoff failed: " + error)
            self._restore_action_buttons()
            return
        self.updater_process = process
        self.set_status("ПОДГОТОВКА ЗАГРУЗКИ")
        self.set_detail("Обновлятор проверяет манифест. Можно следить за скоростью и общим прогрессом здесь.")
        self.set_progress(0, "Подключение к GitHub")
        self.log(f"Verified updater started: pid={process.pid}")
        self.root.after(180, self.poll_update)

    def poll_update(self):
        if self.closing or not self.updating:
            return
        info = {}
        if self.update_status_path.is_file():
            try:
                info = json.loads(self.update_status_path.read_text(encoding="utf-8"))
            except (OSError, ValueError):
                info = {}

        state = info.get("status", "")
        if state in ("started", "downloading"):
            percent = int(info.get("percent", 0) or 0)
            speed = self.format_bytes(info.get("speed_bytes_sec", 0)) + "/с"
            downloaded = self.format_bytes(info.get("downloaded_bytes", 0))
            total = self.format_bytes(info.get("total_bytes", 0))
            current = str(info.get("current_file", "Подготовка файлов"))
            completed = int(info.get("completed_files", 0) or 0)
            count = int(info.get("total_files", 0) or 0)
            self.set_status(f"СКАЧИВАЮ И ПРОВЕРЯЮ · {percent}%")
            self.set_detail(f"{current} · готово файлов: {completed}/{count} · {downloaded} из {total}")
            self.set_progress(percent, f"{speed}  ·  {percent}%")
        elif state == "ready_to_install":
            self.set_status("ФАЙЛЫ ПРОВЕРЕНЫ · ЗАВЕРШАЮ ЛАУНЧЕР")
            self.set_detail("Загрузка и SHA-256 проверка завершены. Закрываю окно, чтобы безопасно заменить файлы.")
            self.set_progress(100, "Готово к установке")
            self.log("All downloaded files passed SHA-256; handing off to installer.")
            self.root.after(150, self.close)
            return
        elif state == "failed":
            self.updating = False
            detail = str(info.get("detail", "Обновление завершилось ошибкой."))
            self.set_status("ОБНОВЛЕНИЕ НЕ УДАЛОСЬ")
            self.set_detail(detail + " Игра и сохранения не удалены; можно повторить попытку.")
            self.set_progress(0, "Можно повторить")
            self.log("Updater failed: " + detail)
            self._restore_action_buttons()
            return
        elif state == "installing":
            self.set_status("УСТАНОВКА ПРОВЕРЕННЫХ ФАЙЛОВ")
            self.set_detail("Обновлятор заменяет файлы по журналируемой транзакции. Сохранения не затрагиваются.")
            self.set_progress(100, "Установка")
        else:
            self.set_status("ПОДГОТОВКА ОБНОВЛЕНИЯ")
            self.set_detail("Проверяю релиз и готовлю файлы. Если сеть прервётся, загрузка попробует продолжиться.")
            self.set_progress(0, "Подготовка")

        if self.updater_process is not None:
            code = self.updater_process.poll()
            if code is not None and state not in ("ready_to_install", "installing", "success", "failed"):
                self.updating = False
                detail = f"Обновлятор завершился без отчёта (код {code})."
                self.set_status("ОБНОВЛЕНИЕ ПРЕРВАНО")
                self.set_detail(detail + " Запусти проверку и повтори попытку.")
                self.set_progress(0, "Можно повторить")
                self.log(detail)
                self._restore_action_buttons()
                return
        self.root.after(250, self.poll_update)

    def close(self):
        if self.closing:
            return
        self.closing = True
        write_health(self.root_dir, "launcher_closed",
                     self.process.pid if self.process and self.process.poll() is None else 0,
                     self.game_log if self.game_log.exists() else None)
        try:
            self.root.destroy()
        except self.tk.TclError:
            pass

    def run(self):
        self.root.mainloop()

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--ui-self-test", action="store_true",
                        help="Create and close the real launcher window for CI validation.")
    args = parser.parse_args()
    if getattr(sys, "frozen", False):
        root = Path(sys.executable).resolve().parent
    else:
        root = Path(__file__).resolve().parents[1]
    if args.self_test:
        return self_test(root)
    if os.name != "nt":
        _console_report("DVOR Launcher is intended for Windows.")
        return 2

    if args.ui_self_test:
        with tempfile.TemporaryDirectory(prefix="dvor-launcher-ui-test-") as folder:
            app = Launcher(Path(folder), auto_check=False)
            app.root.after(300, app.close)
            app.run()
        return 0

    root = resolve_install_root(root)
    try:
        root = prepare_install_root(root)
        recovered = recover_interrupted_updates(root)
        if recovered:
            _console_report("Recovered interrupted update transaction(s): " + ", ".join(recovered))
    except Exception as exc:
        _console_report(f"DVOR could not prepare the install folder: {exc}")
        try:
            from tkinter import messagebox
            messagebox.showerror("ДВОР · Восстановление", str(exc))
        except Exception:
            pass
        return 3

    Launcher(root).run()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
