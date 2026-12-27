"""Tk widgets, status displays and user-facing launcher actions."""
import base64
import math
import os
import struct
import time
import zlib
from functools import lru_cache

# Same restrained club identity as the actual in-game entrance. The symbols
# are original line geometry, rasterized into Tk's native PNG images without
# adding Pillow, browser widgets, external fonts or packaging dependencies.
INK, BOARD, CARD, LINE = "#121918", "#1c2724", "#202d29", "#3d4d45"
PAPER, MUTED, GOLD, GOLD_HOVER, TEAL, RED = (
    "#f4eddf", "#b5c5b9", "#d9b677", "#edd09b", "#91baa9", "#f2a59a")


def _poly(*points):
    return list(zip(points, points[1:]))


def _ring(cx, cy, r, start=0.0, end=2 * math.pi):
    points = [(cx + r * math.cos(start + (end - start) * i / 24),
               cy + r * math.sin(start + (end - start) * i / 24)) for i in range(25)]
    return _poly(*points)


def _icon_geometry(name):
    if name == "play":
        return _poly((8, 5), (19, 12), (8, 19), (8, 5))
    if name == "download":
        return _poly((12, 4), (12, 15)) + _poly((7, 10), (12, 15), (17, 10)) + _poly((5, 16), (5, 20), (19, 20), (19, 16))
    if name == "check":
        return _poly((12, 3), (20, 6), (19, 14), (16, 18), (12, 21), (8, 18), (5, 14), (4, 6), (12, 3)) + _poly((8, 12), (11, 15), (16, 9))
    if name == "update":
        return _ring(12, 12, 7.5, -.8, 4.5) + _poly((11, 3.5), (17, 3.5), (18.5, 9))
    if name == "repair":
        return _poly((6, 4), (4, 8), (6.5, 12), (10, 12), (18, 20), (21, 17), (13, 9), (13, 5), (9, 3), (9, 7), (6, 7), (6, 4))
    if name == "diagnostic":
        return _poly((3, 5), (21, 5), (21, 19), (3, 19), (3, 5)) + _poly((5, 13), (8, 13), (10, 8), (13, 16), (15, 11), (19, 11))
    if name == "gear":
        segments = _ring(12, 12, 3.3) + _ring(12, 12, 7.5)
        for i in range(8):
            a = i * math.pi / 4
            segments += _poly((12 + 7.5 * math.cos(a), 12 + 7.5 * math.sin(a)),
                              (12 + 10 * math.cos(a), 12 + 10 * math.sin(a)))
        return segments
    if name == "log":
        return _poly((6, 3), (15, 3), (19, 7), (19, 21), (6, 21), (6, 3)) + _poly((15, 3), (15, 7), (19, 7)) + _poly((9, 11), (16, 11)) + _poly((9, 15), (16, 15)) + _poly((9, 18), (13, 18))
    if name == "copy":
        return _poly((8, 8), (20, 8), (20, 20), (8, 20), (8, 8)) + _poly((16, 8), (16, 4), (4, 4), (4, 16), (8, 16))
    if name == "folder":
        return _poly((3, 6), (10, 6), (12, 9), (21, 9), (21, 19), (3, 19), (3, 6))
    if name == "close":
        return _poly((6, 6), (18, 18)) + _poly((18, 6), (6, 18))
    return []


@lru_cache(maxsize=64)
def _icon_png(name, color, side=20):
    # 3x3 coverage produces clean, rounded stroke ends at native launcher size.
    segs = _icon_geometry(name)
    rgb = tuple(int(color[i:i + 2], 16) for i in (1, 3, 5))
    pixels = bytearray()
    for y in range(side):
        pixels.append(0)  # PNG filter: none.
        for x in range(side):
            hits = 0
            for sy in range(3):
                for sx in range(3):
                    px, py = (x + (sx + .5) / 3) * 24 / side, (y + (sy + .5) / 3) * 24 / side
                    for (ax, ay), (bx, by) in segs:
                        dx, dy = bx - ax, by - ay
                        length = dx * dx + dy * dy
                        t = min(1., max(0., ((px - ax) * dx + (py - ay) * dy) / length)) if length else 0.
                        if (px - ax - t * dx) ** 2 + (py - ay - t * dy) ** 2 <= .95 ** 2:
                            hits += 1
                            break
            pixels.extend((*rgb, round(255 * hits / 9)))
    def chunk(kind, raw):
        return struct.pack(">I", len(raw)) + kind + raw + struct.pack(">I", zlib.crc32(kind + raw) & 0xFFFFFFFF)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(bytes(pixels))) + chunk(b"IEND", b""))


def _primary_icon(text):
    text = text.lower()
    if "восстанов" in text:
        return "repair"
    if "скач" in text or "установ" in text:
        return "download"
    if "обнов" in text:
        return "update"
    if "провер" in text:
        return "check"
    return "play"


class LauncherView:
    def _build_ui(self):
        tk, ttk = self.tk, self.ttk
        style = ttk.Style(self.root)
        try:
            style.theme_use("clam")
        except tk.TclError:
            pass
        self._icon_images = {}

        def image(name, tint=PAPER, side=20):
            key = (name, tint, side)
            if key not in self._icon_images:
                self._icon_images[key] = tk.PhotoImage(master=self.root,
                    data=base64.b64encode(_icon_png(*key)).decode("ascii"))
            return self._icon_images[key]

        class IconAction(ttk.Button):
            def __init__(self, master, icon=None, accent=False, **kw):
                self._fixed_icon, self._accent = icon, accent
                name = icon or _primary_icon(kw.get("text", ""))
                kw.update(image=image(name, INK if accent else PAPER, 24 if accent else 18), compound="left")
                super().__init__(master, **kw)

            def configure(self, cnf=None, **kw):
                if "text" in kw and self._fixed_icon is None:
                    name = _primary_icon(str(kw["text"]))
                    # Runtime captions may carry old Unicode symbols. The
                    # original vector icon replaces only those glyphs.
                    kw["text"] = str(kw["text"]).removeprefix("▶  ").removeprefix("⬇  ")
                    kw["image"] = image(name, INK if self._accent else PAPER, 24 if self._accent else 18)
                return super().configure(cnf, **kw)

        self._premium_button = IconAction
        for name, color in (("App", INK), ("Card", CARD), ("Board", BOARD)):
            style.configure(name + ".TFrame", background=color)
        for name, fg, pts, weight in (("CardTitle", PAPER, 17, "bold"),
                                       ("Status", PAPER, 17, "bold"),
                                       ("Detail", PAPER, 12, "normal"),
                                       ("Build", MUTED, 11, "normal"),
                                       ("Eyebrow", GOLD, 10, "bold")):
            style.configure(name + ".TLabel", background=CARD, foreground=fg,
                            font=("Segoe UI", pts, weight))
        style.configure("Footer.TLabel", background=INK, foreground=MUTED, font=("Segoe UI", 10))
        for name, bg, fg, active, font_size, padding in (
                ("Accent", GOLD, INK, GOLD_HOVER, 16, (15, 10)),
                ("Secondary", BOARD, PAPER, "#34433a", 11, (12, 9))):
            style.configure(name + ".TButton", background=bg, foreground=fg, bordercolor=LINE,
                            borderwidth=1 if name == "Secondary" else 0, relief="flat",
                            focusthickness=2, focuscolor=GOLD_HOVER, padding=padding,
                            font=("Segoe UI", font_size, "bold"))
            style.map(name + ".TButton", background=[("disabled", "#2c3630"), ("pressed", "#b89155" if name == "Accent" else "#405149"), ("active", active)],
                      foreground=[("disabled", "#a1afa5")])
        style.configure("Accent.Horizontal.TProgressbar", troughcolor=LINE, background=TEAL,
                        bordercolor=CARD, thickness=9)
        self.root.configure(bg=INK)
        shell = ttk.Frame(self.root, style="App.TFrame", padding=(22, 16))
        shell.pack(fill="both", expand=True)
        self.overview = ttk.Frame(shell, style="App.TFrame")
        self.overview.pack(fill="x", expand=True)
        self.hero = tk.Canvas(self.overview, height=116, bg=INK, highlightthickness=0)
        self.hero.pack(fill="x")
        self.hero.bind("<Configure>", self.draw_hero)

        panel = ttk.Frame(self.overview, style="Card.TFrame", padding=(20, 15))
        panel.pack(fill="x", pady=(7, 0))
        title = ttk.Frame(panel, style="Card.TFrame")
        title.pack(fill="x")
        ttk.Label(title, text="01  /  СОСТОЯНИЕ ИГРЫ", style="Eyebrow.TLabel").pack(anchor="w")
        self.status_label = ttk.Label(title, textvariable=self.status, style="Status.TLabel")
        self.status_label.pack(fill="x", anchor="w", pady=(3, 0))
        self.status_label.bind("<Configure>", lambda e: self.status_label.configure(wraplength=max(180, e.width - 4)))
        self.build_label = ttk.Label(title, textvariable=self.build, style="Build.TLabel")
        self.build_label.pack(fill="x", anchor="w", pady=(3, 0))
        self.build_label.bind("<Configure>", lambda e: self.build_label.configure(wraplength=max(180, e.width - 4)))
        detail = ttk.Label(panel, textvariable=self.detail, style="Detail.TLabel", justify="left")
        detail.pack(fill="x", pady=(10, 9))
        detail.bind("<Configure>", lambda e: detail.configure(wraplength=max(180, e.width - 4)))
        progress_row = ttk.Frame(panel, style="Card.TFrame")
        progress_row.pack(fill="x")
        self.progressbar = ttk.Progressbar(progress_row, maximum=100, variable=self.progress_value,
                                           style="Accent.Horizontal.TProgressbar", mode="determinate")
        self.progressbar.pack(side="left", fill="x", expand=True, padx=(0, 12))
        ttk.Label(progress_row, textvariable=self.progress_text, style="Build.TLabel").pack(side="right")
        actions = ttk.Frame(panel, style="Card.TFrame")
        actions.pack(fill="x", pady=(14, 0))
        self.play_button = IconAction(actions, text="Скачать игру" if self.install_mode else "Играть",
                                      command=self.update if self.install_mode else self.play,
                                      style="Accent.TButton", state="disabled", accent=True)
        self.play_button.pack(side="left", fill="x", expand=True, padx=(0, 8))
        self.check_button = IconAction(actions, text="Проверить файлы", command=self.check,
                                       style="Secondary.TButton", icon="check")
        self.check_button.pack(side="left")

        class UpdateAction(IconAction):
            # Preserve the shipping visibility gate: do not duplicate a primary repair/update.
            def configure(self, cnf=None, **kw):
                result = super().configure(cnf, **kw)
                if "state" in kw:
                    if kw["state"] == "disabled":
                        self.pack_forget()
                    elif not self.winfo_manager():
                        self.pack(side="left", padx=(8, 0))
                return result
        self.update_button = UpdateAction(actions, text="Обновить", command=self.update,
                                          style="Secondary.TButton", state="disabled", icon="update")
        foot = ttk.Frame(shell, style="App.TFrame")
        foot.pack(fill="x", pady=(14, 0))
        self.details_button = IconAction(foot, text="Диагностика  +", command=self.toggle_details,
                                         style="Secondary.TButton", icon="diagnostic")
        self.details_button.pack(side="left")
        ttk.Label(foot, text="SHA-256  ·  Сохранения отдельно", style="Footer.TLabel", anchor="center").pack(side="left", fill="x", expand=True, padx=8)
        IconAction(foot, text="Настройки", style="Secondary.TButton", icon="gear",
                   command=self.open_settings).pack(side="right")
        self.diagnostic_drawer = ttk.Frame(shell, style="Card.TFrame", padding=(12, 10))
        controls = ttk.Frame(self.diagnostic_drawer, style="Card.TFrame")
        controls.pack(fill="x", pady=(0, 7))
        for caption, fn, symbol in (("Проверить запуск", self.diagnostics, "check"),
                                    ("Журнал", self.open_log, "log"),
                                    ("Скопировать отчёт", self.copy_diagnostics, "copy")):
            IconAction(controls, text=caption, command=fn, style="Secondary.TButton", icon=symbol).pack(side="left", padx=(0, 6))
        self.full_detail = self.detail.get()
        self.status_detail = tk.Text(self.diagnostic_drawer, height=2, relief="flat", borderwidth=0,
                                     bg=BOARD, fg=PAPER, font=("Segoe UI", 11), wrap="word", padx=9, pady=4)
        self.status_detail.insert("1.0", self.full_detail)
        self.status_detail.configure(state="disabled")
        self.status_detail.pack(fill="x", pady=(0, 7))
        self.monitor = tk.Text(self.diagnostic_drawer, height=3, relief="flat", borderwidth=0,
                               bg=INK, fg=MUTED, font=("Consolas", 10), wrap="word",
                               padx=9, pady=6, state="disabled")
        self.monitor.pack(fill="both", expand=True)
        self.diagnostics_open = False

    def toggle_details(self):
        self.diagnostics_open = not self.diagnostics_open
        if self.diagnostics_open:
            self.root.minsize(630, 590)
            self.overview.pack_configure(expand=False)
            self.diagnostic_drawer.pack(fill="both", expand=True, pady=(8, 0))
        else:
            self.diagnostic_drawer.pack_forget()
            self.overview.pack_configure(expand=True)
            self.root.minsize(630, 450)
        self.details_button.configure(text="Диагностика  −" if self.diagnostics_open else "Диагностика  +")

    def draw_hero(self, _event):
        c = self.hero
        c.delete("all")
        w, h = c.winfo_width(), c.winfo_height()
        # The same distinctive pull-up badge used by the game startup. The
        # composed geometry is crisp at all widths; no low-resolution bitmap.
        scale, ox, oy = .53, 29, 55
        def coordinates(points):
            return [v for x, y in points for v in (ox + x * scale, oy + y * scale)]
        c.create_polygon(coordinates([(-48,-35),(-34,-48),(48,-48),(48,35),(34,48),(-48,48)]), fill=GOLD, outline="")
        c.create_line(*coordinates([(-36,-25),(36,-25)]), fill=INK, width=3)
        c.create_line(*coordinates([(-27,-24),(-27,-3),(-12,5),(12,5),(27,-3),(27,-24)]), fill=INK, width=4, joinstyle="round")
        c.create_oval(ox-9*scale, oy-17*scale, ox+9*scale, oy+1*scale, fill=INK, outline="")
        c.create_polygon(coordinates([(-15,3),(15,3),(7,28),(0,34),(-7,28)]), fill=INK, outline="")
        c.create_text(78, 8, anchor="nw", text="КЛУБ УЛИЧНОЙ ТРЕНИРОВКИ", font=("Segoe UI", 9, "bold"), fill=TEAL)
        c.create_text(74, 25, anchor="nw", text="ДВОР", font=("Segoe UI", 35, "bold"), fill=PAPER)
        c.create_text(79, 91, anchor="nw", text="Твоя площадка. Твоя карьера.", font=("Segoe UI", 12), fill=MUTED)
        # Sparse architectural rules with a quiet bronze accent. No fake stats
        # or oversized equipment clipart competing with the game CTA.
        if w >= 520:
            for i in range(5):
                x = w - 188 + i * 36
                c.create_line(x, 6, x - 49, h - 9, fill="#2a3d34", width=1)
            c.create_line(w - 118, 22, w - 5, 22, fill=GOLD, width=2)
            c.create_text(w - 7, 32, anchor="ne", text="КАРЬЕРА / PC", font=("Segoe UI", 10, "bold"), fill=MUTED)
        c.create_line(0, h - 1, w, h - 1, fill=LINE, width=1)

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
            color = RED
        elif any(token in lowered for token in ("не установ", "провер", "скач", "установ", "обновлен")):
            color = GOLD
        else:
            color = TEAL
        self.status_label.configure(foreground=color)

    def set_detail(self, value: str):
        # Bound only the overview, not the actual diagnostic text. Long raw
        # errors must never push the recovery action outside a small window.
        full = str(value)
        if getattr(self, "full_detail", None) != full:
            self.full_detail = full
            if hasattr(self, "status_detail"):
                self.status_detail.configure(state="normal")
                self.status_detail.delete("1.0", "end")
                self.status_detail.insert("1.0", full)
                self.status_detail.configure(state="disabled")
        compact = " ".join(full.split())
        if len(compact) > 180:
            first = compact[:180].rsplit(" ", 1)[0] or compact[:180]
            compact = first + "… (подробнее в диагностике)"
        self.detail.set(compact)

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
        if getattr(self, "full_detail", ""):
            pieces.append("===== Текущее состояние =====\n" + self.full_detail)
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
        window.configure(bg=INK)
        window.transient(self.root)
        frame = self.ttk.Frame(window, style="Card.TFrame", padding=22)
        frame.pack(fill="both", expand=True, padx=14, pady=14)
        self.ttk.Label(frame, text="НАСТРОЙКИ ЛАУНЧЕРА",
                       style="CardTitle.TLabel").pack(anchor="w", pady=(0, 12))
        self.ttk.Label(frame, text="Папка игры", style="Build.TLabel").pack(anchor="w")
        path_label = self.ttk.Label(
            frame, text=str(self.root_dir), background=BOARD,
            foreground=PAPER, wraplength=490, justify="left")
        path_label.pack(anchor="w", fill="x", pady=(5, 16))
        self.ttk.Label(
            frame, text="Загрузка выполняется параллельно, каждый файл проверяется по SHA-256.\n"
                        "Временные файлы и резервные копии не затрагивают локальные сохранения.",
            style="Detail.TLabel", justify="left").pack(anchor="w", pady=(0, 18))
        buttons = self.ttk.Frame(frame, style="Card.TFrame")
        buttons.pack(fill="x")
        self._premium_button(buttons, text="Открыть папку", command=self.open_folder,
                        style="Secondary.TButton", icon="folder").pack(side="left", padx=(0, 8))
        self._premium_button(buttons, text="Скопировать отчёт", command=self.copy_diagnostics,
                        style="Secondary.TButton", icon="copy").pack(side="left", padx=8)
        self._premium_button(buttons, text="Закрыть", command=window.destroy,
                        style="Accent.TButton", icon="close", accent=True).pack(side="right")
