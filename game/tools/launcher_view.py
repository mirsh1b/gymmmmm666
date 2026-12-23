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

        ink, card, border = "#112424", "#1a3030", "#35514e"
        paper, soft, amber = "#f4efdf", "#afc8c0", "#ffcb81"
        for name, color in (("App", ink), ("Card", card)):
            style.configure(name + ".TFrame", background=color)
        for name, fg, pts, weight in (("CardTitle", paper, 15, "bold"),
                                       ("Status", paper, 14, "bold"),
                                       ("Detail", soft, 10, "normal"),
                                       ("Build", soft, 9, "normal")):
            style.configure(name + ".TLabel", background=card, foreground=fg,
                            font=("Segoe UI", pts, weight))
        for name, bg, fg, active, font_size in (("Accent", amber, ink, "#ffe0aa", 15),
                                                ("Secondary", border, paper, "#4c6560", 10)):
            style.configure(name + ".TButton", background=bg, foreground=fg, borderwidth=0,
                            focusthickness=2, focuscolor="#87d4c6", padding=(15, 9),
                            font=("Segoe UI", font_size, "bold"))
            style.map(name + ".TButton", background=[("disabled", "#31403e"), ("active", active)],
                      foreground=[("disabled", "#98aaa5")])
        style.configure("Accent.Horizontal.TProgressbar", troughcolor="#293f3c",
                        background="#8fd3be", bordercolor=card, thickness=7)
        self.root.configure(bg=ink)
        shell = ttk.Frame(self.root, style="App.TFrame", padding=(22, 16))
        shell.pack(fill="both", expand=True)
        self.hero = tk.Canvas(shell, height=132, bg=ink, highlightthickness=0)
        self.hero.pack(fill="x")
        self.hero.bind("<Configure>", self.draw_hero)

        panel = ttk.Frame(shell, style="Card.TFrame", padding=(20, 15))
        panel.pack(fill="x", pady=(8, 0))
        title = ttk.Frame(panel, style="Card.TFrame")
        title.pack(fill="x")
        self.status_label = ttk.Label(title, textvariable=self.status, style="Status.TLabel")
        self.status_label.pack(anchor="w")
        self.build_label = ttk.Label(title, textvariable=self.build, style="Build.TLabel")
        self.build_label.pack(anchor="w", pady=(2, 0))
        detail = ttk.Label(panel, textvariable=self.detail, style="Detail.TLabel", justify="left")
        detail.pack(fill="x", pady=(9, 6))
        detail.bind("<Configure>", lambda e: detail.configure(wraplength=max(180, e.width - 4)))
        progress_row = ttk.Frame(panel, style="Card.TFrame")
        progress_row.pack(fill="x")
        self.progressbar = ttk.Progressbar(progress_row, maximum=100, variable=self.progress_value,
                                           style="Accent.Horizontal.TProgressbar", mode="determinate")
        self.progressbar.pack(side="left", fill="x", expand=True, padx=(0, 10))
        ttk.Label(progress_row, textvariable=self.progress_text, style="Build.TLabel").pack(side="right")
        actions = ttk.Frame(panel, style="Card.TFrame")
        actions.pack(fill="x", pady=(15, 0))
        self.play_button = ttk.Button(actions, text="Скачать игру" if self.install_mode else "Играть",
                                      command=self.update if self.install_mode else self.play,
                                      style="Accent.TButton", state="disabled" if self.install_mode else "normal")
        self.play_button.pack(side="left", fill="x", expand=True, padx=(0, 8))
        self.check_button = ttk.Button(actions, text="Проверить файлы", command=self.check, style="Secondary.TButton")
        self.check_button.pack(side="left")
        class UpdateAction(ttk.Button):
            # The installer already has a primary action; repair/update only appears when actionable.
            def configure(self, cnf=None, **kw):
                result = super().configure(cnf, **kw)
                if "state" in kw:
                    if kw["state"] == "disabled":
                        self.pack_forget()
                    elif not self.winfo_manager():
                        self.pack(side="left", padx=(8, 0))
                return result
        self.update_button = UpdateAction(actions, text="Обновить", command=self.update,
                                          style="Secondary.TButton", state="disabled")

        foot = ttk.Frame(shell, style="App.TFrame")
        foot.pack(fill="x", pady=(12, 0))
        self.details_button = ttk.Button(foot, text="Диагностика  +", command=self.toggle_details,
                                         style="Secondary.TButton")
        self.details_button.pack(side="left")
        ttk.Button(foot, text="Настройки", style="Secondary.TButton",
                   command=self.open_settings).pack(side="right")
        self.diagnostic_drawer = ttk.Frame(shell, style="Card.TFrame", padding=(10, 8))
        controls = ttk.Frame(self.diagnostic_drawer, style="Card.TFrame")
        controls.pack(fill="x", pady=(0, 6))
        for caption, fn in (("Проверить запуск", self.diagnostics), ("Журнал", self.open_log),
                            ("Скопировать отчёт", self.copy_diagnostics)):
            ttk.Button(controls, text=caption, command=fn, style="Secondary.TButton").pack(side="left", padx=(0, 6))
        self.monitor = tk.Text(self.diagnostic_drawer, height=3, relief="flat", borderwidth=0,
                               bg="#102120", fg=soft, font=("Consolas", 9), wrap="word",
                               padx=8, pady=5, state="disabled")
        self.monitor.pack(fill="both", expand=True)
        self.diagnostics_open = False

    def toggle_details(self):
        self.diagnostics_open = not self.diagnostics_open
        if self.diagnostics_open:
            # At minimum desktop size the drawer must still fit its controls.
            self.root.minsize(630, 590)
            self.diagnostic_drawer.pack(fill="both", expand=True, pady=(8, 0))
        else:
            self.diagnostic_drawer.pack_forget()
            self.root.minsize(630, 450)
        self.details_button.configure(text="Диагностика  −" if self.diagnostics_open else "Диагностика  +")

    def draw_hero(self, _event):
        c = self.hero
        c.delete("all")
        w, h = c.winfo_width(), c.winfo_height()
        c.create_text(0, 11, anchor="nw", text="КЛУБ УЛИЧНОЙ ТРЕНИРОВКИ",
                      font=("Segoe UI", 9, "bold"), fill="#93cebb")
        c.create_text(-2, 30, anchor="nw", text="ДВОР", font=("Segoe UI", 41, "bold"), fill="#f3edda")
        c.create_text(2, 105, anchor="nw", text="Твоя площадка. Твоя карьера.",
                      font=("Segoe UI", 11), fill="#a9c2b9")
        # Court architecture: perspective lanes, paired uprights and suspended rings.
        x = w - 208
        c.create_oval(x + 95, 4, x + 153, 62, outline="", fill="#cca979")
        for i, hh in enumerate((58, 42, 66, 35, 48)):
            xx = x - 49 + i * 57
            c.create_rectangle(xx, h - hh - 19, xx + 51, h - 17, fill="#233e3b", outline="")
            for col in (10, 25, 40):
                c.create_line(xx + col, h - hh - 11, xx + col, h - hh - 5, fill="#54706a", width=2)
        c.create_line(x-48,h-18,w,h-18,fill="#659383",width=2)
        for i in range(4):
            c.create_line(x-40+i*52,h-17,x-112+i*68,h,fill="#3e6057")
        for xx in (x+12, x+108):
            c.create_line(xx, h-19, xx, 38, fill="#b9c9b8", width=4)
        c.create_line(x+12,38,x+108,38,fill="#f7c581",width=4)
        for xx in (x+48,x+72):
            c.create_line(xx,39,xx,67,fill="#829c8c",width=2)
            c.create_oval(xx-6,66,xx+6,80,outline="#eec28d",width=2)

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
