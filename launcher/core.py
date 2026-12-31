"""Launcher logic without the window: settings, installing the patch, live switches."""
import ctypes
import ctypes.wintypes as wt
import filecmp
import json
import os
import shutil
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
EXE = getattr(sys, "frozen", False)             # running as the packed .exe
ROOT = os.path.dirname(sys.executable if EXE else HERE)
ASSETS = os.path.join(HERE, "assets")
sys.path[:0] = [HERE, os.path.join(ROOT, "bridge")]
import modkit  # noqa: E402
import procmem  # noqa: E402
import update  # noqa: E402

MODS = os.path.join(ROOT, "mods")
_dev = os.path.join(ROOT, "launcher")


def unpack_mods(src, dst, version):
    """Put this version's mods in dst, once per version. A file that was different is kept as .bak."""
    mark = os.path.join(dst, "version.txt")
    old = "old"
    if os.path.isfile(mark):
        with open(mark, encoding="utf-8", errors="replace") as f:
            old = "".join(x for x in f.read(20) if x.isalnum() or x == ".") or "old"
    if old == version:
        return
    os.makedirs(dst, exist_ok=True)
    for name in os.listdir(src):
        a, b = os.path.join(src, name), os.path.join(dst, name)
        if os.path.exists(b):
            if filecmp.cmp(a, b, shallow=False):
                continue
            os.replace(b, f"{b}.{old}.bak")
        shutil.copyfile(a, b)
    with open(mark, "w", encoding="utf-8") as f:
        f.write(version)


if EXE and not os.path.isdir(_dev):             # not in the source folder, where mods are edited by hand
    try:
        unpack_mods(os.path.join(HERE, "mods"), MODS, update.VERSION)
    except OSError:
        pass
if EXE and not os.path.isdir(MODS):             # read-only folder: use the copy inside the .exe
    MODS = os.path.join(HERE, "mods")
CONFIG = os.path.join(_dev if os.path.isdir(_dev) else ROOT, "config.json")
PNACH = modkit.SERIAL + ".pnach"
# instructions of the game that no mod changes: proof that this exact version is running
GAME_WORDS = {0x0050754C: 0xA0436D00, 0x00232974: 0x00000000, 0x002329A8: 0x8E510524}


def load_config():
    try:
        with open(CONFIG, encoding="utf-8") as f:
            c = json.load(f)
        lang = c.get("lang") if c.get("lang") in ("pt", "en") else ""
        return {"pcsx2": str(c.get("pcsx2", "")), "off": [str(x) for x in c.get("off", [])], "lang": lang,
                "seen": str(c.get("seen", ""))}   # version whose news the player has read
    except (OSError, ValueError, AttributeError, TypeError):
        return {"pcsx2": "", "off": [], "lang": "", "seen": ""}      # no language: follow Windows


def save_config(c):
    tmp = CONFIG + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(c, f, indent=2, ensure_ascii=False)
    os.replace(tmp, CONFIG)


def documents():
    buf = ctypes.create_unicode_buffer(wt.MAX_PATH)
    ctypes.windll.shell32.SHGetFolderPathW(None, 5, None, 0, buf)
    return buf.value


def pcsx2_folders(exe):
    """-> (cheats folder, are cheats enabled? None = settings file not found)"""
    base = os.path.dirname(exe)
    if not any(os.path.exists(os.path.join(base, n)) for n in ("portable.ini", "portable.txt")):
        base = os.path.join(documents(), "PCSX2")
    cheats, enabled, section = "cheats", None, ""
    try:
        with open(os.path.join(base, "inis", "PCSX2.ini"), encoding="utf-8-sig", errors="replace") as f:
            enabled = False
            for line in f:
                s = line.strip()
                if s.startswith("["):
                    section = s
                key, _, val = (x.strip() for x in s.partition("="))
                if section == "[EmuCore]" and key == "EnableCheats":
                    enabled = val.lower() == "true"
                elif section == "[Folders]" and key == "Cheats" and val:
                    cheats = val
    except OSError:
        pass
    return os.path.join(base, cheats), enabled


def is_ours(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return modkit.MARK in f.readline()
    except OSError:
        return False


def write_pnach(path, built, off):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="ascii", newline="\n") as f:
        f.write(modkit.pnach(built, off))
    os.replace(tmp, path)


def install(exe, built, off):
    """Write the patch in PCSX2's cheats folder. Keeps a copy of a file we did not make."""
    folder, _ = pcsx2_folders(exe)
    os.makedirs(folder, exist_ok=True)
    path, backup = os.path.join(folder, PNACH), None
    if os.path.exists(path) and not is_ours(path):
        n = 0
        while True:
            backup = f"{path}.original{n or ''}.bak"
            if not os.path.exists(backup):
                break
            n += 1
        shutil.copy2(path, backup)
    write_pnach(path, built, off)
    return path, backup


class Watcher(threading.Thread):
    """Keeps the switches in every running copy of the game equal to the wanted state."""

    def __init__(self, built, off):
        super().__init__(daemon=True)
        self.lock = threading.Lock()
        self.built, self.off = built, set(off)
        self.state, self.exe = "closed", ""
        self.games = {}
        self.stop = threading.Event()

    def set(self, built=None, off=None):
        with self.lock:
            if built is not None:
                self.built = built
            if off is not None:
                self.off = set(off)

    def run(self):
        scan = 0.0
        while not self.stop.is_set():
            if time.monotonic() >= scan:
                self.scan()
                scan = time.monotonic() + 2
            self.sync()
            self.stop.wait(0.2)
        for m in self.games.values():
            m.close()

    def scan(self):
        try:
            pids = set(procmem.find_pids())
        except OSError:
            return
        for pid in set(self.games) - pids:
            self.games.pop(pid).close()
        self.waiting = False
        for pid in pids - set(self.games):
            try:
                self.games[pid] = procmem.ProcMem(pid)
            except (procmem.ProcMemError, OSError):
                self.waiting = True         # emulator open, no game yet

    def check(self, m, built, off):
        if any(m.read(a) != w for a, w in GAME_WORDS.items()):
            return "other"
        if m.read(modkit.SIGN) != modkit.MAGIC:
            return "nomods"
        if m.read(modkit.SIGN + 4) != built["build"]:
            return "oldmods"
        for t in built["toggles"]:
            want = int(t["id"] in off)
            if m.read(t["addr"]) != want:
                m.write(t["addr"], want)
        return "ok"

    def sync(self):
        with self.lock:
            built, off = self.built, set(self.off)
        best, exe = ("waiting" if getattr(self, "waiting", False) else "closed"), ""
        rank = ["closed", "waiting", "other", "nomods", "oldmods", "ok"]
        for pid, m in list(self.games.items()):
            try:
                s = self.check(m, built, off)
            except (procmem.ProcMemError, OSError):
                self.games.pop(pid).close()
                continue
            if rank.index(s) > rank.index(best):
                best, exe = s, m.exe_path
            exe = exe or m.exe_path
        self.state, self.exe = best, exe
