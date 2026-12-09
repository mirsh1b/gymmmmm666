"""DVOR Windows launcher: explicit updates, integrity checks and runtime health."""
from __future__ import annotations

import argparse
import csv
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

from windows_updater import (
    API, REQUIRED, read_json, release_info, local_matches, download_file,
    recover_interrupted_updates,
)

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


def game_core_installed(root: Path) -> bool:
    """The game itself can still launch when an optional helper needs repair."""
    try:
        return all((root / name).is_file() and (root / name).stat().st_size > 0
                   for name in ("Dvor.exe", "Dvor.pck"))
    except OSError:
        return False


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
    def __init__(self, root: Path, auto_check: bool = True):
        import tkinter as tk
        from tkinter import ttk

        self.tk, self.ttk = tk, ttk
        self.root_dir = root.resolve()
        self.install_mode = not game_core_installed(self.root_dir)
        self.game_launch_blocked = self.install_mode
        self.process = None
        self.updater_process = None
        self.game_log = self.root_dir / "dvor-session.log"
        self.update_status_path = self.root_dir / "launcher-update-status.json"
        self.manifest = None
        self.update_tag = ""
        self.changed = []
        self.repair_mode = False
        self.checking = False
        self.diagnosing = False
        self.updating = False
        self.closing = False
        self.last_health_write = 0.0
        self.results = queue.Queue()

        self.root = tk.Tk()
        self.root.title("ДВОР  |  Launcher")
        self.root.geometry("1000x690")
        self.root.minsize(920, 640)
        self.root.configure(bg="#0b1017")
        self.root.protocol("WM_DELETE_WINDOW", self.close)

        self.status = tk.StringVar(value="Готов к запуску")
        self.detail = tk.StringVar(value="Подключаемся к стабильному каналу обновлений.")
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

    def _build_ui(self):
        tk, ttk = self.tk, self.ttk
        style = ttk.Style(self.root)
        try:
            style.theme_use("clam")
        except tk.TclError:
            pass

        style.configure("App.TFrame", background="#0b1017")
        style.configure("Sidebar.TFrame", background="#101925")
        style.configure("Card.TFrame", background="#121d2a")
        style.configure("Brand.TLabel", background="#0b1017", foreground="#f4f7fb",
                        font=("Segoe UI", 22, "bold"))
        style.configure("Muted.TLabel", background="#0b1017", foreground="#8292a6",
                        font=("Segoe UI", 9))
        style.configure("SidebarTitle.TLabel", background="#101925", foreground="#687b91",
                        font=("Segoe UI", 8, "bold"))
        style.configure("CardTitle.TLabel", background="#121d2a", foreground="#f3f6fa",
                        font=("Segoe UI", 12, "bold"))
        style.configure("Status.TLabel", background="#121d2a", foreground="#72d6a0",
                        font=("Segoe UI", 13, "bold"))
        style.configure("Detail.TLabel", background="#121d2a", foreground="#a7b5c5",
                        font=("Segoe UI", 10))
        style.configure("Build.TLabel", background="#121d2a", foreground="#8192a8",
                        font=("Segoe UI", 9))
        style.configure("TButton", font=("Segoe UI", 9, "bold"), padding=(13, 10))
        style.configure("Accent.TButton", foreground="#ffffff", background="#2878d7",
                        borderwidth=0, padding=(18, 13))
        style.map("Accent.TButton",
                  background=[("active", "#388be9"), ("disabled", "#273b51")],
                  foreground=[("disabled", "#8292a6")])
        style.configure("Secondary.TButton", foreground="#dce6f1", background="#1a2939",
                        borderwidth=0, padding=(13, 10))
        style.map("Secondary.TButton", background=[("active", "#26394e"), ("disabled", "#17212d")])
        style.configure("Nav.TButton", foreground="#b8c5d4", background="#101925",
                        anchor="w", borderwidth=0, padding=(12, 11))
        style.map("Nav.TButton", background=[("active", "#1a2a3c")],
                  foreground=[("active", "#ffffff")])
        style.configure("Accent.Horizontal.TProgressbar", troughcolor="#202d3b",
                        background="#3b91ef", bordercolor="#202d3b", lightcolor="#3b91ef",
                        darkcolor="#3b91ef", thickness=9)

        shell = ttk.Frame(self.root, style="App.TFrame", padding=(22, 18))
        shell.pack(fill="both", expand=True)

        header = ttk.Frame(shell, style="App.TFrame")
        header.pack(fill="x", pady=(0, 16))
        mark = tk.Canvas(header, width=42, height=42, bg="#0b1017", highlightthickness=0)
        mark.pack(side="left", padx=(0, 12))
        mark.create_oval(2, 2, 40, 40, fill="#1b4e7e", outline="#3d8bd4", width=1)
        mark.create_text(21, 21, text="Д", fill="#ffffff", font=("Segoe UI", 20, "bold"))
        brand = ttk.Frame(header, style="App.TFrame")
        brand.pack(side="left", anchor="center")
        ttk.Label(brand, text="ДВОР", style="Brand.TLabel").pack(anchor="w")
        ttk.Label(brand, text="PC GAME CLIENT  /  WINDOWS x64", style="Muted.TLabel").pack(anchor="w")
        ttk.Label(header, textvariable=self.build, style="Muted.TLabel",
                  anchor="e", justify="right").pack(side="right", padx=(16, 0))

        body = ttk.Frame(shell, style="App.TFrame")
        body.pack(fill="both", expand=True)

        sidebar = ttk.Frame(body, style="Sidebar.TFrame", padding=(12, 16))
        sidebar.pack(side="left", fill="y", padx=(0, 16))
        ttk.Label(sidebar, text="НАВИГАЦИЯ", style="SidebarTitle.TLabel").pack(
            anchor="w", padx=8, pady=(2, 12))
        ttk.Button(sidebar, text="⌂   Обзор", style="Nav.TButton",
                   command=self.show_home).pack(fill="x", pady=2)
        ttk.Button(sidebar, text="↻   Обновления", style="Nav.TButton",
                   command=self.check).pack(fill="x", pady=2)
        ttk.Button(sidebar, text="⚙   Настройки", style="Nav.TButton",
                   command=self.open_settings).pack(fill="x", pady=2)
        ttk.Button(sidebar, text="✓   Диагностика", style="Nav.TButton",
                   command=self.diagnostics).pack(fill="x", pady=2)
        spacer = ttk.Frame(sidebar, style="Sidebar.TFrame")
        spacer.pack(fill="both", expand=True)
        ttk.Separator(sidebar).pack(fill="x", pady=12)
        ttk.Label(sidebar, text="БЕЗОПАСНОСТЬ", style="SidebarTitle.TLabel").pack(
            anchor="w", padx=8, pady=(2, 6))
        ttk.Label(sidebar, text="SHA-256\nПроверка файлов\nЛокальные сохранения",
                  background="#101925", foreground="#7f91a6",
                  font=("Segoe UI", 9), justify="left").pack(anchor="w", padx=8)

        main = ttk.Frame(body, style="App.TFrame")
        main.pack(side="left", fill="both", expand=True)

        self.hero = tk.Canvas(main, height=190, bg="#111b27", highlightthickness=0)
        self.hero.pack(fill="x")
        self.hero.bind("<Configure>", self.draw_hero)
        self.hero.after_idle(lambda: self.draw_hero(None))

        card = ttk.Frame(main, style="Card.TFrame", padding=(18, 16))
        card.pack(fill="x", pady=(14, 0))
        status_row = ttk.Frame(card, style="Card.TFrame")
        status_row.pack(fill="x")
        ttk.Label(status_row, text="СОСТОЯНИЕ ИГРЫ", style="SidebarTitle.TLabel").pack(side="left")
        self.status_label = ttk.Label(status_row, textvariable=self.status, style="Status.TLabel")
        self.status_label.pack(side="right")
        ttk.Label(card, textvariable=self.detail, style="Detail.TLabel",
                  wraplength=700, justify="left").pack(anchor="w", fill="x", pady=(10, 9))
        ttk.Label(card, textvariable=self.build, style="Build.TLabel").pack(anchor="w", pady=(0, 12))

        progress_row = ttk.Frame(card, style="Card.TFrame")
        progress_row.pack(fill="x")
        self.progressbar = ttk.Progressbar(
            progress_row, maximum=100, variable=self.progress_value,
            style="Accent.Horizontal.TProgressbar", mode="determinate")
        self.progressbar.pack(side="left", fill="x", expand=True, padx=(0, 12))
        ttk.Label(progress_row, textvariable=self.progress_text, style="Build.TLabel",
                  width=29, anchor="e").pack(side="right")

        actions = ttk.Frame(card, style="Card.TFrame")
        actions.pack(fill="x", pady=(16, 0))
        self.play_button = ttk.Button(
            actions, text="⬇  СКАЧАТЬ ИГРУ" if self.install_mode else "▶  ИГРАТЬ",
            command=self.update if self.install_mode else self.play, style="Accent.TButton",
            state="disabled" if self.install_mode else "normal")
        self.play_button.pack(side="left", padx=(0, 8))
        self.check_button = ttk.Button(
            actions, text="ПРОВЕРИТЬ ФАЙЛЫ", command=self.check, style="Secondary.TButton")
        self.check_button.pack(side="left", padx=4)
        self.update_button = ttk.Button(
            actions, text="ОБНОВИТЬ", command=self.update, style="Secondary.TButton",
            state="disabled")
        self.update_button.pack(side="left", padx=4)
        ttk.Button(actions, text="ЛОГИ", command=self.open_log,
                   style="Secondary.TButton").pack(side="right")

        activity = ttk.Frame(main, style="Card.TFrame", padding=(16, 12))
        activity.pack(fill="both", expand=True, pady=(14, 0))
        activity_head = ttk.Frame(activity, style="Card.TFrame")
        activity_head.pack(fill="x", pady=(0, 7))
        ttk.Label(activity_head, text="АКТИВНОСТЬ", style="CardTitle.TLabel").pack(side="left")
        ttk.Label(activity_head, text="Локальный журнал лаунчера",
                  background="#121d2a", foreground="#71849a",
                  font=("Segoe UI", 8)).pack(side="right")
        self.monitor = tk.Text(
            activity, height=6, bg="#0d151f", fg="#9fb1c5",
            insertbackground="#ffffff", relief="flat", borderwidth=0,
            font=("Consolas", 9), wrap="word", padx=12, pady=9,
            state="disabled")
        self.monitor.pack(fill="both", expand=True)

        footer = ttk.Frame(shell, style="App.TFrame")
        footer.pack(fill="x", pady=(12, 0))
        ttk.Label(footer, text="НАДЁЖНАЯ УСТАНОВКА  ·  ПРОВЕРКА ЦЕЛОСТНОСТИ  ·  СОХРАНЕНИЯ НЕ ТРОГАЕМ",
                  style="Muted.TLabel").pack(side="left")
        ttk.Label(footer, text="DVOR", style="Muted.TLabel").pack(side="right")

    def draw_hero(self, _event):
        if not hasattr(self, "hero"):
            return
        canvas = self.hero
        canvas.delete("all")
        width = max(1, canvas.winfo_width())
        height = max(1, canvas.winfo_height())
        top = (17, 30, 45)
        bottom = (12, 20, 30)
        for y in range(0, height, 4):
            t = y / max(1, height)
            color = "#" + "".join(f"{round(top[i] * (1 - t) + bottom[i] * t):02x}" for i in range(3))
            canvas.create_rectangle(0, y, width, y + 4, fill=color, outline=color)
        for x in range(width - 320, width, 34):
            canvas.create_line(x, 0, x - 70, height, fill="#182b3d", width=1)
        cx, cy = width - 150, height // 2 + 5
        for radius, color in ((94, "#142638"), (72, "#172e44"), (48, "#1a3854")):
            canvas.create_oval(cx - radius, cy - radius, cx + radius, cy + radius,
                               fill=color, outline="")
        canvas.create_line(cx - 106, cy, cx + 106, cy, fill="#8da7bf", width=8)
        for offset, size, color in ((-86, 23, "#4e86b4"), (-70, 16, "#2c6597"),
                                    (70, 16, "#2c6597"), (86, 23, "#4e86b4")):
            canvas.create_rectangle(cx + offset - size // 2, cy - 44, cx + offset + size // 2,
                                    cy + 44, fill=color, outline="#8fb5d4", width=1)
        canvas.create_text(28, 27, text="ДВОР", anchor="nw",
                           fill="#f3f7fb", font=("Segoe UI", 25, "bold"))
        canvas.create_text(30, 78, text="Твой двор. Твоя история.", anchor="nw",
                           fill="#e1eaf3", font=("Segoe UI", 17, "bold"))
        canvas.create_text(31, 115, text="ТРЕНИРУЙСЯ  ·  СТАНОВИСЬ СИЛЬНЕЕ  ·  ВЫХОДИ НА РИНГ",
                           anchor="nw", fill="#8fa5bb", font=("Segoe UI", 8, "bold"))
        canvas.create_rectangle(30, 151, 164, 154, fill="#3d91e7", outline="")

    def show_home(self):
        if self.updating:
            return
        if self.install_mode:
            self.set_detail("Игра ещё не установлена. После проверки можно скачать и установить её автоматически.")
        elif self.process is not None and self.process.poll() is None:
            self.set_detail(f"Игра запущена · PID {self.process.pid}. Лаунчер следит за процессом и логом.")
        else:
            self.set_detail("Выбери действие: запустить игру, проверить файлы или установить доступное обновление.")

    def log(self, message: str):
        stamp = time.strftime("%H:%M:%S")
        line = f"[{stamp}] {message}"
        try:
            with (self.root_dir / "launcher.log").open("a", encoding="utf-8") as stream:
                stream.write(line + "\n")
        except OSError:
            pass
        if hasattr(self, "monitor"):
            self.monitor.configure(state="normal")
            self.monitor.insert("end", line + "\n")
            lines = int(self.monitor.index("end-1c").split(".")[0])
            if lines > 180:
                self.monitor.delete("1.0", f"{lines - 180}.0")
            self.monitor.see("end")
            self.monitor.configure(state="disabled")

    def set_status(self, value: str):
        self.status.set(value)
        if not hasattr(self, "status_label"):
            return
        lowered = value.lower()
        if any(token in lowered for token in ("ошиб", "не удалось", "повреж", "недоступ")):
            color = "#ff8585"
        elif any(token in lowered for token in ("не установ", "провер", "скач", "установ", "обновлен")):
            color = "#79baff"
        else:
            color = "#72d6a0"
        self.status_label.configure(foreground=color)

    def set_detail(self, value: str):
        self.detail.set(value)

    @staticmethod
    def format_bytes(value):
        amount = max(0, float(value or 0))
        units = ("Б", "КБ", "МБ", "ГБ")
        for unit in units:
            if amount < 1024 or unit == units[-1]:
                return f"{amount:.1f} {unit}" if unit != "Б" else f"{int(amount)} Б"
            amount /= 1024
        return f"{amount:.1f} ГБ"

    def set_progress(self, value=None, label=None, indeterminate=False):
        if not hasattr(self, "progressbar"):
            return
        if indeterminate:
            self.progressbar.configure(mode="indeterminate")
            self.progressbar.start(12)
        else:
            self.progressbar.stop()
            self.progressbar.configure(mode="determinate")
            if value is not None:
                self.progress_value.set(max(0.0, min(100.0, float(value))))
        if label is not None:
            self.progress_text.set(label)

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
            self.game_launch_blocked = self.install_mode
            self.play_button.configure(
                text="⬇  СКАЧАТЬ ИГРУ" if self.install_mode else "▶  ИГРАТЬ",
                command=self.update if self.install_mode else self.play,
                state="disabled" if self.install_mode else "normal")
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
        self.game_launch_blocked = self.install_mode or any(
            name in {"Dvor.exe", "Dvor.pck"} for name in self.changed)
        self.repair_mode = (not self.install_mode and bool(self.changed)
                            and build_number(self.root_dir) >= self.manifest["build"])
        self.build.set(format_build_label(self.root_dir, latest_build=self.manifest["build"],
                                          install=self.install_mode))
        self.play_button.configure(
            text="⬇  СКАЧАТЬ ИГРУ" if self.install_mode else "▶  ИГРАТЬ",
            command=self.update if self.install_mode else self.play,
            state="normal" if self.install_mode and self.changed else
                  ("disabled" if self.game_launch_blocked else "normal"))

        if self.install_mode:
            self.update_button.configure(text="УСТАНОВИТЬ", state="disabled")
            if self.changed:
                self.set_status("ГОТОВО К УСТАНОВКЕ")
                self.set_detail(f"Доступна сборка {self.update_tag}. Загрузка начнётся только после твоего нажатия.")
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
                self.update_button.configure(text="ВОССТАНОВИТЬ", state="normal")
                write_health(self.root_dir, "repair_available")
            else:
                self.set_status("ДОСТУПНО ОБНОВЛЕНИЕ")
                self.set_detail(f"Новая сборка {self.update_tag}. Изменится только файлов: {len(self.changed)}; остальное повторно скачивать не нужно.")
                self.update_button.configure(text="ОБНОВИТЬ", state="normal")
                write_health(self.root_dir, "update_available")
            self.log(f"Managed file differences: {self.changed}")
        else:
            self.set_status("ИГРА АКТУАЛЬНА")
            self.set_detail(f"Релиз {self.update_tag}. Все управляемые файлы совпадают с SHA-256 манифеста.")
            self.update_button.configure(text="ОБНОВИТЬ", state="disabled")
            self.log("All managed files pass SHA-256 verification.")
            write_health(self.root_dir, "up_to_date")
        self.set_progress(0, "Проверка завершена")

    def _restore_action_buttons(self):
        if self.install_mode:
            self.play_button.configure(text="⬇  СКАЧАТЬ ИГРУ", command=self.update,
                                       state="normal" if self.changed else "disabled")
        else:
            self.play_button.configure(text="▶  ИГРАТЬ", command=self.play,
                                       state="disabled" if self.game_launch_blocked else "normal")
        self.check_button.configure(state="normal")
        self.update_button.configure(
            text="ВОССТАНОВИТЬ" if self.repair_mode else "ОБНОВИТЬ",
            state="normal" if self.changed else "disabled")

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

    def play(self):
        if self.updating:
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
        if self.updating or self.checking or self.diagnosing:
            return
        if self.process is not None and self.process.poll() is None:
            self.set_status("ЗАКРОЙ ИГРУ ДЛЯ ДИАГНОСТИКИ")
            self.set_detail("Диагностика запускает отдельный headless-процесс Godot.")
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

    def open_folder(self):
        try:
            os.startfile(str(self.root_dir))
        except (AttributeError, OSError) as exc:
            self.set_status("НЕ УДАЛОСЬ ОТКРЫТЬ ПАПКУ")
            self.set_detail(str(exc))

    def open_log(self):
        path = self.root_dir / "launcher.log"
        if not path.is_file():
            self.log("Журнал пока пуст.")
        try:
            os.startfile(str(path))
        except (AttributeError, OSError) as exc:
            self.set_status("НЕ УДАЛОСЬ ОТКРЫТЬ ЛОГ")
            self.set_detail(str(exc))

    def copy_diagnostics(self):
        pieces = []
        for name in ("launcher.log", "launcher-health.json",
                     "launcher-update-status.json", "dvor-session.log",
                     "dvor-diagnostic.log"):
            path = self.root_dir / name
            if path.is_file():
                try:
                    content = path.read_text(encoding="utf-8", errors="replace")
                    pieces.append(f"===== {name} =====\n{content[-60000:]}")
                except OSError:
                    pass
        report = "\n\n".join(pieces) or "DVOR launcher: no diagnostic logs yet."
        self.root.clipboard_clear()
        self.root.clipboard_append(report[-250000:])
        self.set_status("ОТЧЁТ СКОПИРОВАН")
        self.set_detail("Диагностику можно вставить в сообщение об ошибке.")

    def open_settings(self):
        window = self.tk.Toplevel(self.root)
        window.title("ДВОР · Настройки")
        window.geometry("560x360")
        window.resizable(False, False)
        window.configure(bg="#0f1823")
        window.transient(self.root)
        frame = self.ttk.Frame(window, style="Card.TFrame", padding=22)
        frame.pack(fill="both", expand=True, padx=14, pady=14)
        self.ttk.Label(frame, text="НАСТРОЙКИ ЛАУНЧЕРА",
                       style="CardTitle.TLabel").pack(anchor="w", pady=(0, 12))
        self.ttk.Label(frame, text="Папка игры", style="Build.TLabel").pack(anchor="w")
        path_label = self.ttk.Label(
            frame, text=str(self.root_dir), background="#121d2a",
            foreground="#d6e0eb", wraplength=490, justify="left")
        path_label.pack(anchor="w", fill="x", pady=(5, 16))
        self.ttk.Label(
            frame, text="Загрузка выполняется параллельно, каждый файл проверяется по SHA-256.\n"
                        "Временные файлы и резервные копии не затрагивают локальные сохранения.",
            style="Detail.TLabel", justify="left").pack(anchor="w", pady=(0, 18))
        buttons = self.ttk.Frame(frame, style="Card.TFrame")
        buttons.pack(fill="x")
        self.ttk.Button(buttons, text="ОТКРЫТЬ ПАПКУ", command=self.open_folder,
                        style="Secondary.TButton").pack(side="left", padx=(0, 8))
        self.ttk.Button(buttons, text="СКОПИРОВАТЬ ОТЧЁТ", command=self.copy_diagnostics,
                        style="Secondary.TButton").pack(side="left", padx=8)
        self.ttk.Button(buttons, text="ЗАКРЫТЬ", command=window.destroy,
                        style="Accent.TButton").pack(side="right")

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
