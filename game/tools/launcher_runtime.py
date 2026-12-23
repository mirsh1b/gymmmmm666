"""Game process supervision, package diagnostics and health reporting."""
from __future__ import annotations

import csv
import json
import os
from pathlib import Path
import subprocess
import time

from windows_updater import REQUIRED

ERROR_MARKERS = ("SCRIPT ERROR:", "Parse Error:", "ERROR:")


def inspect_package(root: Path) -> list[str]:
    return sorted(name for name in REQUIRED
                  if not (root / name).is_file() or (root / name).stat().st_size <= 0)


def game_core_installed(root: Path) -> bool:
    """The game itself can still launch when an optional helper needs repair."""
    try:
        return all((root / name).is_file() and (root / name).stat().st_size > 0
                   for name in ("Dvor.exe", "Dvor.pck"))
    except OSError:
        return False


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


class LauncherRuntime:
    def play(self):
        if self.updating or self.checking or self.diagnosing:
            return
        if self.process is not None and self.process.poll() is None:
            self.set_status("ИГРА УЖЕ ЗАПУЩЕНА")
            return
        try:
            if game_is_running():
                self.set_status("ИГРА УЖЕ ЗАПУЩЕНА")
                self.set_detail("Обнаружен работающий Dvor.exe. Переключись в окно игры.")
                return
        except (OSError, subprocess.SubprocessError):
            pass
        if not game_core_installed(self.root_dir) or self.game_launch_blocked:
            self.install_mode = not game_core_installed(self.root_dir)
            self.set_status("ФАЙЛЫ ИГРЫ НУЖНО ВОССТАНОВИТЬ")
            self.set_detail("Нажми «Проверить файлы», затем восстанови повреждённые компоненты. Сохранения останутся на месте.")
            if self.install_mode:
                self.play_button.configure(text="⬇  СКАЧАТЬ ИГРУ", command=self.update, state="disabled")
            return
        try:
            self.game_log.unlink(missing_ok=True)
            self.process = subprocess.Popen(
                [str(self.root_dir / "Dvor.exe"), "--log-file", str(self.game_log)],
                cwd=str(self.root_dir), close_fds=True)
            self.started_at = time.monotonic()
            self.set_status("ЗАПУСК ИГРЫ…")
            self.set_detail("Проверяю, что процесс запустился и не завершился с ошибкой.")
            self.log(f"Game process started: pid={self.process.pid}")
            write_health(self.root_dir, "game_starting", self.process.pid, self.game_log)
            self.play_button.configure(state="disabled")
        except Exception as exc:
            self.set_status("НЕ УДАЛОСЬ ЗАПУСТИТЬ")
            self.set_detail(str(exc))
            self.log("Game launch failed: " + repr(exc))

    def poll_game(self):
        if self.closing:
            return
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
                if not self.updating:
                    self._restore_action_buttons()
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
        if self.updating or self.checking or self.diagnosing:
            return
        if self.process is not None and self.process.poll() is None:
            self.set_status("ЗАКРОЙ ИГРУ ДЛЯ ДИАГНОСТИКИ")
            self.set_detail("Диагностика запускает отдельный headless-процесс Godot.")
            return
        if self.game_launch_blocked:
            self.set_status("СНАЧАЛА ПРОВЕРЬ И ВОССТАНОВИ ФАЙЛЫ")
            self.set_detail("Диагностический запуск недоступен, пока комплект игры не прошёл проверку.")
            return
        self.diagnosing = True
        self.check_button.configure(state="disabled")
        self.update_button.configure(state="disabled")
        self.set_status("ДИАГНОСТИКА · ПРОВЕРКА ФАЙЛОВ")
        self.set_detail("Проверяю комплектность и выполняю короткий headless-запуск Godot.")
        self.set_progress(0, "Диагностика", indeterminate=True)
        self.async_job(self.run_diagnostics, self.diagnostics_done)

    def run_diagnostics(self):
        missing = inspect_package(self.root_dir)
        if missing:
            return {"ok": False, "detail": "Missing: " + ", ".join(missing)}
        log = self.root_dir / "dvor-diagnostic.log"
        log.unlink(missing_ok=True)
        try:
            result = subprocess.run(
                [str(self.root_dir / "Dvor.exe"), "--headless", "--quit-after", "30",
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
        return {"ok": True, "detail": "Файлы на месте; headless smoke test Godot прошёл."}

    def diagnostics_done(self, result, error):
        self.diagnosing = False
        self.progressbar.stop()
        self.progressbar.configure(mode="determinate")
        if error or not result or not result["ok"]:
            detail = error or result["detail"]
            self.set_status("ДИАГНОСТИКА НЕ ПРОЙДЕНА")
            self.set_detail(detail)
            write_health(self.root_dir, "diagnostics_failed")
            self.log("Diagnostics failed: " + detail)
        else:
            self.set_status("ДИАГНОСТИКА ПРОЙДЕНА")
            self.set_detail(result["detail"])
            write_health(self.root_dir, "diagnostics_passed")
            self.log(result["detail"])
        self.set_progress(0, "Диагностика завершена")
        self._restore_action_buttons()
