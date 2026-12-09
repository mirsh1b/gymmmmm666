"""DVOR Windows launcher: explicit updates, integrity checks and runtime health."""
from __future__ import annotations

import argparse
import csv
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time
import traceback

from windows_updater import API, REQUIRED, read_json, release_info, local_matches, download_file

ERROR_MARKERS = ("SCRIPT ERROR:", "Parse Error:", "ERROR:")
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


def inspect_package(root: Path) -> list[str]:
    return sorted(name for name in REQUIRED
                  if not (root / name).is_file() or (root / name).stat().st_size <= 0)


def check_updates(root: Path):
    release = read_json(API)
    tag = release.get("tag_name", "")
    manifest = release_info(tag, build_number(root))
    changed = [item["name"] for item in manifest["files"]
               if not local_matches(root / item["name"], item)]
    return manifest, changed


def game_is_running() -> bool:
    if os.name != "nt":
        return False
    result = subprocess.run(
        ["tasklist", "/FI", "IMAGENAME eq Dvor.exe", "/FO", "CSV", "/NH"],
        capture_output=True, text=True, timeout=8, check=False,
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    return any(row and row[0].lower() == "dvor.exe"
               for row in csv.reader(result.stdout.splitlines()))


def write_health(root: Path, status: str, game_pid: int = 0, log_path: Path | None = None):
    log_mtime = 0.0
    errors = []
    if log_path and log_path.exists():
        log_mtime = log_path.stat().st_mtime
        try:
            with log_path.open("rb") as stream:
                stream.seek(0, os.SEEK_END)
                length = stream.tell()
                stream.seek(max(0, length - 1024 * 1024))
                lines = stream.read().decode("utf-8", errors="replace").splitlines()
            errors = [line[-400:] for line in lines if any(m in line for m in ERROR_MARKERS)][-20:]
        except OSError:
            pass
    payload = {
        "updated_at_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "launcher_pid": os.getpid(), "game_pid": game_pid,
        "status": status, "game_running": bool(game_pid),
        "game_log": str(log_path.name) if log_path else "",
        "game_log_mtime": log_mtime, "errors": errors,
    }
    target = root / "launcher-health.json"
    temporary = target.with_suffix(".json.tmp")
    try:
        temporary.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
        temporary.replace(target)
    except OSError:
        pass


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


class Launcher:
    def __init__(self, root: Path):
        import tkinter as tk
        from tkinter import ttk
        self.tk, self.ttk = tk, ttk
        self.root_dir = root.resolve()
        self.install_mode = bool(inspect_package(self.root_dir))
        self.process = None
        self.game_log = self.root_dir / "dvor-session.log"
        self.manifest = None
        self.update_tag = ""
        self.changed = []
        self.checking = False
        self.last_health_write = 0.0
        self.root = tk.Tk()
        self.root.title("ДВОР · Launcher")
        self.root.geometry("760x510")
        self.root.minsize(680, 460)
        self.root.configure(bg="#101318")
        self.root.protocol("WM_DELETE_WINDOW", self.close)
        self.status = tk.StringVar(value="Готов к запуску")
        self.detail = tk.StringVar(value="Проверка обновлений ещё не выполнялась.")
        self.build = tk.StringVar(value=format_build_label(self.root_dir, install=self.install_mode))
        style = ttk.Style(self.root)
        style.theme_use("clam")
        style.configure("TFrame", background="#101318")
        style.configure("TLabel", background="#101318", foreground="#e9edf4", font=("Segoe UI", 11))
        style.configure("Title.TLabel", font=("Segoe UI", 27, "bold"), foreground="#ffffff")
        style.configure("Muted.TLabel", foreground="#9ca8b8", font=("Segoe UI", 10))
        style.configure("Status.TLabel", foreground="#a7e4c1", font=("Segoe UI", 12, "bold"))
        style.configure("TButton", font=("Segoe UI", 11, "bold"), padding=(16, 11))
        style.configure("Accent.TButton", foreground="#ffffff", background="#2767b2")
        style.map("Accent.TButton", background=[("active", "#347ed0"), ("disabled", "#39434f")])
        outer = ttk.Frame(self.root, padding=30)
        outer.pack(fill="both", expand=True)
        ttk.Label(outer, text="ДВОР", style="Title.TLabel").pack(anchor="w")
        ttk.Label(outer, text="LAUNCHER  /  WINDOWS x64", style="Muted.TLabel").pack(anchor="w", pady=(0, 22))
        ttk.Label(outer, textvariable=self.status, style="Status.TLabel").pack(anchor="w")
        ttk.Label(outer, textvariable=self.detail, wraplength=680, justify="left").pack(anchor="w", pady=(8, 8))
        ttk.Label(outer, textvariable=self.build, style="Muted.TLabel").pack(anchor="w", pady=(0, 22))
        buttons = ttk.Frame(outer)
        buttons.pack(fill="x", pady=(0, 20))
        self.play_button = ttk.Button(
            buttons,
            text="⬇  СКАЧАТЬ ИГРУ" if self.install_mode else "▶  ИГРАТЬ",
            command=self.update if self.install_mode else self.play,
            state="disabled" if self.install_mode else "normal",
            style="Accent.TButton")
        self.play_button.pack(side="left", padx=(0, 8))
        self.check_button = ttk.Button(buttons, text="ПРОВЕРИТЬ ОБНОВЛЕНИЯ", command=self.check)
        self.check_button.pack(side="left", padx=8)
        self.update_button = ttk.Button(buttons, text="ОБНОВИТЬ", command=self.update, state="disabled", style="Accent.TButton")
        self.update_button.pack(side="left", padx=8)
        ttk.Button(buttons, text="ДИАГНОСТИКА", command=self.diagnostics).pack(side="left", padx=8)
        ttk.Label(outer, text="МОНИТОРИНГ РАБОТЫ", style="Muted.TLabel").pack(anchor="w")
        self.monitor = tk.Text(outer, height=9, bg="#171d25", fg="#b9c8d9", insertbackground="white",
                               relief="flat", borderwidth=0, font=("Consolas", 9), wrap="word")
        self.monitor.pack(fill="both", expand=True, pady=(8, 0))
        self.log("Launcher started. Root: " + str(self.root_dir))
        previous_update = self.root_dir / "launcher-update-status.json"
        if previous_update.is_file():
            try:
                info = json.loads(previous_update.read_text(encoding="utf-8"))
                if info.get("status") in ("success", "failed"):
                    self.set_detail("Последнее обновление: " + str(info.get("status")) + " · " + str(info.get("tag", "")) + " · " + str(info.get("detail", "")))
                    self.log("Previous update: " + json.dumps(info, ensure_ascii=False))
            except (OSError, ValueError):
                self.log("Previous update status file is invalid.")
        missing = inspect_package(self.root_dir)
        if missing:
            self.set_status("ИГРА НЕ УСТАНОВЛЕНА")
            self.set_detail("После проверки можно скачать игру целиком. Папка установки: " + str(self.root_dir))
        self.root.after(500, self.check)
        self.root.after(1000, self.poll_game)
        write_health(self.root_dir, "launcher_ready")

    def log(self, message: str):
        stamp = time.strftime("%H:%M:%S")
        line = f"[{stamp}] {message}"
        try:
            with (self.root_dir / "launcher.log").open("a", encoding="utf-8") as stream:
                stream.write(line + "\n")
        except OSError:
            pass
        if hasattr(self, "monitor"):
            self.monitor.insert("end", line + "\n")
            self.monitor.see("end")

    def set_status(self, value: str):
        self.status.set(value)

    def set_detail(self, value: str):
        self.detail.set(value)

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
            self.root.after(0, lambda: done(result, error))
        threading.Thread(target=work, daemon=True).start()

    def check(self):
        if self.checking:
            return
        self.checking = True
        self.check_button.configure(state="disabled")
        self.update_button.configure(state="disabled")
        if self.install_mode:
            self.play_button.configure(state="disabled")
        self.set_status("Проверяю GitHub и SHA-256 файлов…")
        self.set_detail("Сверяю стабильный релиз и каждый распространяемый файл.")
        self.async_job(lambda: check_updates(self.root_dir), self.checked)

    def checked(self, result, error):
        self.checking = False
        self.check_button.configure(state="normal")
        if error:
            self.install_mode = bool(inspect_package(self.root_dir))
            if self.install_mode:
                self.play_button.configure(text="⬇  СКАЧАТЬ ИГРУ", command=self.update, state="disabled")
            else:
                self.play_button.configure(text="▶  ИГРАТЬ", command=self.play, state="normal")
            self.update_button.configure(state="disabled")
            self.set_status("НЕ УДАЛОСЬ ПРОВЕРИТЬ")
            self.set_detail("Игра не изменена. Проверь интернет и повтори проверку. " + error)
            write_health(self.root_dir, "update_check_failed")
            return
        self.manifest, self.changed = result
        self.update_tag = self.manifest["tag"]
        self.install_mode = bool(inspect_package(self.root_dir))
        self.build.set(format_build_label(self.root_dir, latest_build=self.manifest["build"],
                                          install=self.install_mode))
        if self.install_mode:
            self.play_button.configure(text="⬇  СКАЧАТЬ ИГРУ", command=self.update,
                                       state="normal" if self.changed else "disabled")
            self.update_button.configure(state="disabled")
            if self.changed:
                self.set_status("ГОТОВО К УСТАНОВКЕ")
                self.set_detail(f"Сборка {self.update_tag} будет скачана и установлена в: {self.root_dir}")
                self.log(f"First install available: {self.update_tag}; files={len(self.changed)}")
                write_health(self.root_dir, "install_available")
            else:
                self.set_status("ПАКЕТ НЕПОЛНЫЙ")
                self.set_detail("Манифест не содержит файлов для восстановления. Повтори проверку позже.")
            return
        self.play_button.configure(text="▶  ИГРАТЬ", command=self.play, state="normal")
        if self.changed:
            self.set_status("ДОСТУПНО ОБНОВЛЕНИЕ")
            self.set_detail(f"Нужно обновить файлов: {len(self.changed)} — " + ", ".join(self.changed[:5]))
            self.update_button.configure(state="normal")
            self.log(f"Update available: {self.update_tag}; changed={self.changed}")
            write_health(self.root_dir, "update_available")
        else:
            self.set_status("ИГРА АКТУАЛЬНА · ФАЙЛЫ ПРОВЕРЕНЫ")
            self.set_detail(f"Релиз {self.update_tag}. Все управляемые файлы совпадают с SHA-256 манифеста.")
            self.log("All managed files pass SHA-256 verification.")
            write_health(self.root_dir, "up_to_date")

    def update(self):
        if not self.manifest or not self.changed:
            return
        if self.process is not None and self.process.poll() is None or game_is_running():
            self.set_status("ЗАКРОЙ ИГРУ ПЕРЕД ОБНОВЛЕНИЕМ")
            self.set_detail("Файлы игры нельзя безопасно заменять, пока Dvor.exe запущен.")
            return
        helper = self.root_dir / "DvorUpdater.exe"
        item = next((x for x in self.manifest["files"] if x["name"] == "DvorUpdater.exe"), None)
        if item is None:
            self.set_status("ОШИБКА МАНИФЕСТА")
            return
        try:
            if not local_matches(helper, item):
                helper = Path(tempfile.mkdtemp(prefix="dvor-launcher-")) / "DvorUpdater.exe"
                download_file(self.update_tag, item, helper)
            self.log("Starting verified updater helper.")
            command = updater_command(helper, self.root_dir, os.getpid(), self.update_tag,
                                      install=self.install_mode)
            subprocess.Popen(command, cwd=str(self.root_dir), close_fds=True)
            if self.install_mode:
                self.set_status("СКАЧИВАЮ И УСТАНАВЛИВАЮ ИГРУ")
                self.set_detail("Загружаю полную сборку. Каждый файл проверяется по SHA-256. После установки откроется новый лаунчер.")
            else:
                self.set_status("ОБНОВЛЕНИЕ ЗАПУЩЕНО")
                self.set_detail("Проверенный обновлятор заменит только изменённые файлы и перезапустит игру.")
            write_health(self.root_dir, "updater_handoff")
            self.root.after(500, self.root.destroy)
        except Exception as exc:
            self.set_status("ОШИБКА ОБНОВЛЕНИЯ")
            self.set_detail(str(exc))
            self.log("Update handoff failed: " + repr(exc))

    def play(self):
        if self.process is not None and self.process.poll() is None:
            self.set_status("ИГРА УЖЕ ЗАПУЩЕНА")
            return
        if not (self.root_dir / "Dvor.exe").is_file() or not (self.root_dir / "Dvor.pck").is_file():
            self.set_status("ФАЙЛЫ ИГРЫ ОТСУТСТВУЮТ")
            return
        try:
            self.game_log.unlink(missing_ok=True)
            self.process = subprocess.Popen([str(self.root_dir / "Dvor.exe"), "--log-file", str(self.game_log)],
                                            cwd=str(self.root_dir), close_fds=True)
            self.started_at = time.monotonic()
            self.set_status("ЗАПУСК ИГРЫ…")
            self.set_detail("Проверяю, что процесс не завершился с ошибкой.")
            self.log(f"Game process started: pid={self.process.pid}")
            write_health(self.root_dir, "game_starting", self.process.pid, self.game_log)
            self.play_button.configure(state="disabled")
        except Exception as exc:
            self.set_status("НЕ УДАЛОСЬ ЗАПУСТИТЬ")
            self.set_detail(str(exc))
            self.log("Game launch failed: " + repr(exc))

    def poll_game(self):
        if self.process is not None:
            code = self.process.poll()
            if code is None:
                elapsed = time.monotonic() - getattr(self, "started_at", time.monotonic())
                errors = self.read_game_errors()
                if errors:
                    self.set_status("ОШИБКА В ЛОГЕ ИГРЫ")
                    self.set_detail(errors[-1])
                    self.write_health_if_due("game_log_error", self.process.pid)
                elif elapsed > 8:
                    self.set_status("ИГРА РАБОТАЕТ")
                    self.set_detail(f"Dvor.exe активен · PID {self.process.pid}. Лаунчер проверяет процесс и лог.")
                    self.write_health_if_due("game_running", self.process.pid)
                else:
                    self.write_health_if_due("game_starting", self.process.pid)
            else:
                self.set_status("ИГРА ЗАКРЫТА" if code == 0 else f"ИГРА ЗАВЕРШИЛАСЬ С ОШИБКОЙ ({code})")
                self.set_detail("Смотри dvor-session.log и launcher.log — они сохранены рядом с игрой.")
                self.log(f"Game exited: code={code}")
                write_health(self.root_dir, "game_exit_ok" if code == 0 else "game_crashed", 0, self.game_log)
                self.process = None
                self.play_button.configure(state="normal")
        self.root.after(1500, self.poll_game)

    def write_health_if_due(self, status: str, game_pid: int):
        now = time.monotonic()
        if now - self.last_health_write >= 10.0:
            write_health(self.root_dir, status, game_pid, self.game_log)
            self.last_health_write = now

    def read_game_errors(self):
        if not self.game_log.is_file():
            return []
        try:
            with self.game_log.open("rb") as stream:
                stream.seek(0, os.SEEK_END)
                length = stream.tell()
                stream.seek(max(0, length - 1024 * 1024))
                lines = stream.read().decode("utf-8", errors="replace").splitlines()
            return [line for line in lines if any(marker in line for marker in ERROR_MARKERS)][-10:]
        except OSError:
            return []

    def diagnostics(self):
        if self.process is not None and self.process.poll() is None:
            self.set_status("ЗАКРОЙ ИГРУ ДЛЯ ДИАГНОСТИКИ")
            return
        self.set_status("ДИАГНОСТИКА: ПРОВЕРКА ФАЙЛОВ")
        self.async_job(lambda: self.run_diagnostics(), self.diagnostics_done)

    def run_diagnostics(self):
        missing = inspect_package(self.root_dir)
        if missing:
            return {"ok": False, "detail": "Missing: " + ", ".join(missing)}
        log = self.root_dir / "dvor-diagnostic.log"
        log.unlink(missing_ok=True)
        try:
            result = subprocess.run([str(self.root_dir / "Dvor.exe"), "--headless", "--quit-after", "30",
                                     "--log-file", str(log)], cwd=str(self.root_dir),
                                    capture_output=True, text=True, timeout=45, check=False,
                                    creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        except subprocess.TimeoutExpired:
            return {"ok": False, "detail": "Headless smoke test timed out after 45 seconds."}
        output = result.stdout + "\n" + result.stderr
        log_text = log.read_text(encoding="utf-8", errors="replace") if log.exists() else ""
        errors = [line for line in (output + "\n" + log_text).splitlines()
                  if any(marker in line for marker in ERROR_MARKERS)]
        if result.returncode != 0 or errors:
            return {"ok": False, "detail": f"exit={result.returncode}; " + " | ".join(errors[-4:])}
        return {"ok": True, "detail": "Files present; headless Godot startup smoke test passed (30 frames)."}

    def diagnostics_done(self, result, error):
        if error or not result or not result["ok"]:
            self.set_status("ДИАГНОСТИКА НЕ ПРОЙДЕНА")
            self.set_detail(error or result["detail"])
            write_health(self.root_dir, "diagnostics_failed")
            self.log("Diagnostics failed: " + (error or result["detail"]))
        else:
            self.set_status("ДИАГНОСТИКА ПРОЙДЕНА")
            self.set_detail(result["detail"])
            write_health(self.root_dir, "diagnostics_passed")
            self.log(result["detail"])

    def close(self):
        write_health(self.root_dir, "launcher_closed",
                     self.process.pid if self.process and self.process.poll() is None else 0,
                     self.game_log if self.game_log.exists() else None)
        self.root.destroy()

    def run(self):
        self.root.mainloop()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    root = Path(sys.executable if getattr(sys, "frozen", False) else __file__).resolve().parent
    if getattr(sys, "frozen", False):
        root = Path(sys.executable).resolve().parent
    else:
        root = Path(__file__).resolve().parents[1]
    if args.self_test:
        return self_test(root)
    if os.name != "nt":
        _console_report("DVOR Launcher is intended for Windows.")
        return 2
    root = resolve_install_root(root)
    root.mkdir(parents=True, exist_ok=True)
    Launcher(root).run()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
