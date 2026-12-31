"""Mega-Man X8 Mod Manager: window to switch the mods on and off while the game runs."""
import os
import sys
import tkinter as tk
from tkinter import filedialog, messagebox

import core
import modkit
import news
import update

NAME, AUTHOR = "Mega-Man X8 Mod Manager", "by TatsuoDev"
BG, TEXT, DIM, WARN = "#0b0c20", "#ffffff", "#c3cfe6", "#ffc857"
LEFT, WIDTH, HEIGHT = 536, 1060, 680            # cards start / window size; the art is on the left
CARD_H, STEP = 68, 74
FONT = "Segoe UI"                               # negative sizes below are pixels
STATES = {"closed": DIM, "waiting": DIM, "other": DIM, "nomods": WARN, "oldmods": WARN, "ok": "#5be584"}
PT = {
    "closed": "Jogo fechado. As escolhas valem quando ele abrir.",
    "waiting": "PCSX2 aberto, esperando o jogo.",
    "other": "PCSX2 aberto, mas não é o Mega Man X8 europeu (SLES-52988).",
    "nomods": "O jogo está aberto sem os mods. Clique em Instalar e reinicie o jogo.",
    "oldmods": "Os mods mudaram. Clique em Instalar e reinicie o jogo.",
    "ok": "Conectado: as mudanças valem na hora.",
    "install": "Instalar mods", "choose": "Escolher PCSX2", "folder": "Pasta de mods", "reload": "Recarregar",
    "none": "ainda não escolhido", "pick": "Escolha o pcsx2-qt.exe",
    "bad": "Erro em um mod", "bad_text": "Nada mudou. Corrija o arquivo e recarregue.",
    "nosave": "Não consegui salvar", "noinstall": "Não consegui instalar", "done": "Pronto",
    "done_text": "Mods instalados em:\n{}\n\nSe o jogo estiver aberto, reinicie.",
    "backup": "Já existia outro arquivo de cheats. Guardei uma cópia em:\n{}",
    "cheats": "Falta um passo: os cheats estão desligados no PCSX2. Ligue em Configurações > Emulação, "
              "opção de cheats (Enable Cheats).",
    "update": "Nova versão {} disponível! Clique aqui para atualizar.",
    "busy": "Baixando a versão {}: {}%. O launcher vai reabrir sozinho.",
    "noupdate": "Não consegui atualizar", "noupdate_text": "Nada mudou no seu launcher. Vou abrir a página para você baixar.",
    "news": "Novidades da versão {}", "gotit": "Entendi",
    "news_foot": "Para valer no jogo: clique em Instalar mods e reinicie o jogo.",
}
EN = {
    "closed": "Game closed. Your choices apply when it opens.",
    "waiting": "PCSX2 is open, waiting for the game.",
    "other": "PCSX2 is open, but this is not the European Mega Man X8 (SLES-52988).",
    "nomods": "The game is running without the mods. Click Install, then restart the game.",
    "oldmods": "The mods have changed. Click Install, then restart the game.",
    "ok": "Connected: changes apply instantly.",
    "install": "Install mods", "choose": "Choose PCSX2", "folder": "Mods folder", "reload": "Reload",
    "none": "not chosen yet", "pick": "Choose pcsx2-qt.exe",
    "bad": "Error in a mod", "bad_text": "Nothing changed. Fix the file and reload.",
    "nosave": "Could not save", "noinstall": "Could not install", "done": "Done",
    "done_text": "Mods installed in:\n{}\n\nIf the game is running, restart it.",
    "backup": "Another cheat file was already there. A copy was kept in:\n{}",
    "cheats": "One step left: cheats are turned off in PCSX2. Turn on Enable Cheats in "
              "Settings > Emulation.",
    "update": "New version {} available! Click here to update.",
    "busy": "Downloading version {}: {}%. The launcher will reopen by itself.",
    "noupdate": "Could not update", "noupdate_text": "Your launcher was not changed. The download page will open now.",
    "news": "What's new in version {}", "gotit": "Got it",
    "news_foot": "To use this in the game: click Install mods, then restart the game.",
}


def language(saved):
    """--pt or --en on the command line, then the saved choice, then Windows' own language."""
    for x in ("pt", "en"):
        if "--" + x in sys.argv:
            return x
    return saved or ("pt" if core.ctypes.windll.kernel32.GetUserDefaultUILanguage() & 0x3FF == 0x16 else "en")


T = {}                                          # the texts on screen: PT or EN


class Switch:
    """One mod: a card on the canvas with its on/off button."""

    def __init__(self, app, mod, y, on):
        self.app, self.on = app, on
        c, x = app.canvas, LEFT
        c.create_image(x, y, image=app.pic["card"], anchor="nw", tags="card")
        c.create_text(x + 16, y + 9, text=mod["name" + app.suffix], fill=TEXT, font=(FONT, -16, "bold"), anchor="nw",
                      tags="card")
        c.create_text(x + 16, y + 31, text=mod["desc" + app.suffix], fill=DIM, font=(FONT, -12), anchor="nw", width=400,
                      tags="card")
        self.item = c.create_image(x + 432, y + 20, anchor="nw", tags="card")
        app.clickable((x, y, x + 500, y + CARD_H), self.flip, "card")
        self.draw()

    def flip(self):
        self.on = not self.on
        self.draw()
        self.app.changed()

    def draw(self):
        self.app.canvas.itemconfig(self.item, image=self.app.pic["on" if self.on else "off"])


class App(tk.Tk):
    def __init__(self):
        super().__init__()
        self.title(NAME)
        self.configure(bg=BG)
        self.resizable(False, False)
        self.iconbitmap(default=os.path.join(core.ASSETS, "icon.ico"))
        self.cfg = core.load_config()
        self.set_language(language(self.cfg["lang"]))
        self.switches = {}
        self.reading = update.VERSION in news.NEWS and self.cfg["seen"] != update.VERSION   # news on screen
        self.built = {"toggles": [], "words": [], "build": 0}
        self.pic = {n: tk.PhotoImage(file=os.path.join(core.ASSETS, n + ".png"))
                    for n in ("bg", "card", "on", "off", "btn", "btn_main")}

        c = self.canvas = tk.Canvas(self, width=WIDTH, height=HEIGHT, bg=BG, highlightthickness=0,
                                    takefocus=1)
        c.pack()
        c.create_image(0, 0, image=self.pic["bg"], anchor="nw")
        c.create_text(LEFT, 10, text=NAME, fill=TEXT, font=(FONT, -26, "bold"), anchor="nw", tags="title")
        c.create_text(LEFT + 1, 46, text=AUTHOR, fill="#2ec4ff", font=(FONT, -14, "bold"), anchor="nw", tags="author")
        for d, color in ((1, BG), (0, TEXT)):   # dark copy behind, to read well over the art
            c.create_text(12 + d, HEIGHT - 10 + d, text="v" + update.VERSION, fill=color, font=(FONT, -14, "bold"),
                          anchor="sw", tags="version")
        self.status = c.create_text(LEFT, 74, font=(FONT, -14, "bold"), anchor="nw", width=500)
        self.where = c.create_text(LEFT, 0, fill=DIM, font=(FONT, -12), anchor="nw", width=500, tags="foot")
        self.targets = []                       # (tag, box, action): what a click or the keyboard reaches
        self.cursor = -1
        self.ring = c.create_rectangle(0, 0, 0, 0, outline="", width=2)
        c.bind("<Button-1>", self.click)
        c.bind("<Motion>", lambda e: c.config(cursor="hand2" if self.at(e) else ""))
        for key, step in (("<Tab>", 1), ("<Down>", 1), ("<Shift-Tab>", -1), ("<Up>", -1)):
            c.bind(key, lambda _, s=step: self.move(s))
        for key in ("<space>", "<Return>"):
            c.bind(key, lambda _: self.cursor >= 0 and self.targets[self.cursor][2]())
        c.bind("<Escape>", lambda _: self.reading and self.close_news())
        c.focus_set()

        self.update, self.checker, self.updater = "", update.Checker(), None
        if core.EXE:
            update.clean_up(sys.executable)
        self.checker.start()
        self.watcher = core.Watcher(self.built, self.cfg["off"])
        self.reload()
        self.watcher.start()
        self.protocol("WM_DELETE_WINDOW", self.close)
        self.tick()

    def set_language(self, lang):
        self.lang, self.suffix = lang, "" if lang == "pt" else "_en"
        T.update(PT if lang == "pt" else EN)

    def swap_language(self):
        self.set_language("en" if self.lang == "pt" else "pt")
        self.cfg["lang"], off = self.lang, self.off()
        self.show(off)
        try:
            core.save_config(self.cfg)
        except OSError as e:
            messagebox.showerror(T["nosave"], str(e))

    def language_button(self):
        x, y = LEFT + 381, 22
        c = self.canvas
        c.create_image(x, y, image=self.pic["btn"], anchor="nw", tags="button")
        for dx, text, on in ((36, "PT", self.lang == "pt"), (59, "|", False), (83, "EN", self.lang == "en")):
            c.create_text(x + dx, y + 18, text=text, fill="#2ec4ff" if on else DIM,
                          font=(FONT, -14, "bold" if on else "normal"), tags="button")
        self.clickable((x, y, x + 119, y + 36), self.swap_language, "button")

    def open_news(self):
        self.reading = True
        self.show(self.off())

    def close_news(self):
        self.reading, self.cfg["seen"] = False, update.VERSION
        self.show(self.off())
        try:
            core.save_config(self.cfg)
        except OSError:
            pass                                # it only means the news show up again next time

    def news_panel(self):
        """What this version brings, over the cards. Only its button and the language work meanwhile."""
        c, x, bottom = self.canvas, LEFT, HEIGHT - 3
        self.targets = []
        c.create_rectangle(x, 104, x + 500, bottom, fill="#12142e", outline="#2ec4ff", width=2, tags="news")
        c.create_text(x + 24, 124, text=T["news"].format(update.VERSION), fill=TEXT, font=(FONT, -22, "bold"),
                      anchor="nw", tags="news")
        items = news.NEWS[update.VERSION][self.lang]
        y, step = 170, min(100, 396 // len(items))      # five items is the most that fits
        for title, text in items:
            c.create_rectangle(x + 24, y + 3, x + 28, y + 66, fill="#2ec4ff", outline="", tags="news")
            c.create_text(x + 42, y, text=title, fill="#2ec4ff", font=(FONT, -17, "bold"), anchor="nw", tags="news")
            c.create_text(x + 42, y + 27, text=text, fill=TEXT, font=(FONT, -14), anchor="nw", width=430, tags="news")
            y += step
        c.create_text(x + 24, bottom - 104, text=T["news_foot"], fill=WARN, font=(FONT, -14, "bold"), anchor="nw",
                      width=452, tags="news")
        left, top = x + 190, bottom - 54
        c.create_image(left, top, image=self.pic["btn_main"], anchor="nw", tags="news")
        c.create_text(left + 59, top + 18, text=T["gotit"], fill=BG, font=(FONT, -13, "bold"), tags="news")
        self.clickable((left, top, left + 119, top + 36), self.close_news, "news")

    def clickable(self, box, action, tag):
        self.targets.append((tag, box, action))

    def at(self, e):
        for t in self.targets:
            x0, y0, x1, y1 = t[1]
            if x0 <= e.x <= x1 and y0 <= e.y <= y1:
                return t
        return None

    def click(self, e):
        self.cursor = -1
        self.canvas.itemconfig(self.ring, outline="")
        t = self.at(e)
        if t:
            t[2]()

    def move(self, step):
        n = len(self.targets)
        self.cursor = (self.cursor + step) % n if self.cursor >= 0 else (0 if step > 0 else n - 1)
        x0, y0, x1, y1 = self.targets[self.cursor][1]
        self.canvas.coords(self.ring, x0 - 2, y0 - 2, x1 + 2, y1 + 2)
        self.canvas.itemconfig(self.ring, outline=TEXT)
        self.canvas.tag_raise(self.ring)
        return "break"

    def footer(self, y):
        """Path of PCSX2 and the buttons, under the last card."""
        c = self.canvas
        c.coords(self.where, LEFT, y)
        c.delete("button")
        for i, (text, cmd) in enumerate(((T["install"], self.install), (T["choose"], self.choose),
                                         (T["folder"], lambda: os.startfile(core.MODS)),
                                         (T["reload"], self.reload))):
            x, top = LEFT + 127 * i, y + 40
            c.create_image(x, top, image=self.pic["btn" if i else "btn_main"], anchor="nw", tags="button")
            c.create_text(x + 59, top + 18, text=text, fill=TEXT if i else BG, font=(FONT, -13, "bold"),
                          tags="button")
            self.clickable((x, top, x + 119, top + 36), cmd, "button")
        if self.update:
            box = (LEFT, y + 82, LEFT + 500, y + 106)
            c.create_rectangle(*box, fill=WARN, outline="", tags="button")
            c.create_text(LEFT + 250, y + 94, text=self.notice(), fill=BG, font=(FONT, -13, "bold"),
                          tags=("button", "notice"))
            self.clickable(box, self.get_update, "button")
        c.config(height=max(HEIGHT, y + 110))

    def notice(self):
        return T["busy"].format(self.update, self.updater.percent) if self.updater else T["update"].format(self.update)

    def get_update(self):
        if not core.EXE:                        # running from the source code: nothing to swap
            os.startfile(update.PAGE)
        elif not self.updater:
            self.updater = update.Updater(self.update, sys.executable)
            self.updater.start()

    def finish_update(self):
        """-> True if the new version has opened and this one must close"""
        error, ready = self.updater.error, self.updater.state == "ready"
        if ready:
            try:
                update.restart(sys.executable)
                return True
            except OSError as e:
                error = str(e)
        self.updater = None
        messagebox.showerror(T["noupdate"], f"{T['noupdate_text']}\n\n{error}")
        os.startfile(update.PAGE)
        return False

    def off(self):
        # keep choices about mods that are not in the folder right now
        known = {t["id"] for t in self.built["toggles"]}
        return sorted({i for i, s in self.switches.items() if not s.on}
                      | (set(self.cfg["off"]) - known))

    def reload(self):
        try:
            self.built = modkit.build(core.MODS)
        except (modkit.ModError, OSError, ValueError, KeyError, IndexError) as e:
            messagebox.showerror(T["bad"], f"{T['bad_text']}\n\n{e}")
            return
        self.show(self.cfg["off"])
        self.watcher.set(built=self.built, off=self.off())

    def show(self, off):
        """Draw the cards and buttons in the current language."""
        self.canvas.delete("card", "news")
        self.canvas.itemconfig(self.ring, outline="")
        self.switches, self.targets, self.cursor = {}, [], -1
        y = 118
        for t in self.built["toggles"]:
            self.switches[t["id"]] = Switch(self, t, y, t["id"] not in off)
            y += STEP
        self.footer(y + 8)
        if self.reading:
            self.news_panel()
        elif update.VERSION in news.NEWS:       # the version number brings the news back
            self.clickable((6, HEIGHT - 34, 60, HEIGHT - 4), self.open_news, "version")
        self.language_button()

    def changed(self):
        self.cfg["off"] = self.off()
        self.watcher.set(off=self.cfg["off"])
        try:
            core.save_config(self.cfg)
            # same choice next time the game starts, even without the launcher
            if self.cfg["pcsx2"]:
                path = os.path.join(core.pcsx2_folders(self.cfg["pcsx2"])[0], core.PNACH)
                if core.is_ours(path):
                    core.write_pnach(path, self.built, self.cfg["off"])
        except OSError as e:
            messagebox.showerror(T["nosave"], str(e))

    def choose(self):
        p = filedialog.askopenfilename(title=T["pick"],
                                       filetypes=[("PCSX2", "pcsx2*.exe")])
        if p:
            self.cfg["pcsx2"] = os.path.normpath(p)
            core.save_config(self.cfg)
        return bool(p)

    def install(self):
        if not self.cfg["pcsx2"] and self.watcher.exe:
            self.cfg["pcsx2"] = self.watcher.exe
        if not os.path.isfile(self.cfg["pcsx2"]) and not self.choose():
            return
        try:
            path, backup = core.install(self.cfg["pcsx2"], self.built, self.off())
            core.save_config(self.cfg)
        except OSError as e:
            messagebox.showerror(T["noinstall"], str(e))
            return
        msg = T["done_text"].format(path)
        if backup:
            msg += "\n\n" + T["backup"].format(backup)
        if core.pcsx2_folders(self.cfg["pcsx2"])[1] is not True:
            msg += "\n\n" + T["cheats"]
        messagebox.showinfo(T["done"], msg)

    def tick(self):
        color, text = STATES[self.watcher.state], T[self.watcher.state]
        self.canvas.itemconfig(self.status, text="●  " + text, fill=color)
        self.canvas.itemconfig(self.where, text="PCSX2: " + (self.cfg["pcsx2"] or T["none"]))
        if self.updater:
            if self.updater.state != "busy" and self.finish_update():
                self.close()
                return
            self.canvas.itemconfig("notice", text=self.notice())
        elif self.checker.found != self.update:
            self.update = self.checker.found
            self.show(self.off())
        self.after(200, self.tick)

    def close(self):
        self.watcher.stop.set()
        self.watcher.join(2)
        self.destroy()


if __name__ == "__main__":
    App().mainloop()
