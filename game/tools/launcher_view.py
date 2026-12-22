"""Tk widgets, status displays and user-facing launcher actions."""
import os
import time


class LauncherView:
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
        canvas.create_text(31, 115, text="ТРЕНИРУЙСЯ  ·  СТАНОВИСЬ СИЛЬНЕЕ  ·  СТАВЬ РЕКОРДЫ",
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
