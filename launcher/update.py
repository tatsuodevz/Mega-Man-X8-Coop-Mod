"""Tells the player when a newer version is on GitHub, and installs it if they click the notice.

One request to the public releases page when the launcher opens. GitHub answers with the address
of the latest release, which ends in its tag (.../releases/tag/1.1). Nothing about the player or
the PC is sent. No internet, or any other problem: the launcher just shows no notice.

Only after the click: downloads the .zip of that release, compares it with the SHA-256 GitHub gives
for it, and swaps the .exe. Any problem leaves the current .exe as it was.
"""
import hashlib
import io
import json
import os
import re
import subprocess
import sys
import threading
import time
import urllib.request
import zipfile

VERSION = "1.3.1"                                 # must be the tag of the GitHub release
PAGE = "https://github.com/tatsuodevz/Mega-Man-X8-Coop-Mod/releases/latest"
API = "https://api.github.com/repos/tatsuodevz/Mega-Man-X8-Coop-Mod/releases/latest"
FILES = "https://github.com/tatsuodevz/Mega-Man-X8-Coop-Mod/releases/download/"    # downloads only from here
AGENT = {"User-Agent": "mmx8-mod-manager"}
LIMIT = 100 * 1024 * 1024


def number(text):
    """"v1.10" -> (1, 10); None if it is not a version number. 1.1 and 1.1.0 are the same."""
    m = re.fullmatch(r"[vV]?(\d{1,6}(?:\.\d{1,6}){0,3})", text)
    if not m:
        return None
    n = [int(x) for x in m[1].split(".")]
    while len(n) > 1 and n[-1] == 0:
        n.pop()
    return tuple(n)


def newer(address, current=VERSION):
    """Address of the latest release -> its version as text if newer than ours, else ""."""
    tag = number(address.rpartition("/releases/tag/")[2])
    return ".".join(map(str, tag if len(tag) > 1 else tag + (0,))) if tag and tag > number(current) else ""


class Checker(threading.Thread):
    def __init__(self, page=PAGE):
        super().__init__(daemon=True)
        self.page, self.found = page, ""

    def run(self):
        try:
            ask = urllib.request.Request(self.page, headers=AGENT)
            with urllib.request.urlopen(ask, timeout=10) as answer:
                self.found = newer(answer.geturl())
        except Exception:                       # a failed check must never disturb the launcher
            pass


class Updater(threading.Thread):
    """Downloads version `want` and puts it in place of `exe`. state: "busy", then "ready" or "failed"."""

    def __init__(self, want, exe):
        super().__init__(daemon=True)
        self.want, self.exe = want, exe
        self.state, self.percent, self.error = "busy", 0, ""

    def run(self):
        try:
            swap(self.exe, self.download())
            self.state = "ready"
        except Exception as e:
            self.error, self.state = str(e) or type(e).__name__, "failed"

    def download(self):
        """-> the bytes of the new .exe, already checked"""
        with urllib.request.urlopen(urllib.request.Request(API, headers=AGENT), timeout=15) as answer:
            release = json.loads(answer.read(LIMIT))
        if number(release["tag_name"]) != number(self.want):
            raise ValueError("the latest release has changed")
        files = [a for a in release["assets"] if a["name"].lower().endswith(".zip")]
        if len(files) != 1:
            raise ValueError("the release must have one .zip")
        url, digest = files[0]["browser_download_url"], files[0].get("digest") or ""
        if not url.startswith(FILES) or not digest.startswith("sha256:"):
            raise ValueError("unexpected file address or no SHA-256")
        data = bytearray()
        with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=30) as answer:
            total = int(answer.headers.get("Content-Length") or 0)
            while part := answer.read(1 << 16):
                data += part
                if len(data) > LIMIT:
                    raise ValueError("file too big")
                self.percent = min(99, len(data) * 100 // total) if total else 0
        if hashlib.sha256(data).hexdigest() != digest[7:].lower():
            raise ValueError("the download is damaged (SHA-256)")
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            inside = [i for i in z.infolist() if i.filename.lower().endswith(".exe")]
            if len(inside) != 1 or inside[0].file_size > LIMIT:
                raise ValueError("the .zip must have one .exe")
            program = z.read(inside[0])
        if program[:2] != b"MZ":
            raise ValueError("not a Windows program")
        return program


def swap(exe, program):
    """A running .exe cannot be overwritten, but it can be renamed: it becomes .old."""
    with open(exe + ".new", "wb") as f:
        f.write(program)
    os.replace(exe, exe + ".old")
    try:
        os.replace(exe + ".new", exe)
    except OSError:
        os.replace(exe + ".old", exe)
        raise


def restart(exe):
    """Open the new version. If Windows refuses, the old one goes back to its place."""
    try:
        subprocess.Popen([exe] + sys.argv[1:], cwd=os.path.dirname(exe),
                         env=dict(os.environ, PYINSTALLER_RESET_ENVIRONMENT="1"))
    except OSError:
        os.replace(exe + ".old", exe)
        raise


def clean_up(exe):
    """Delete what an update left behind. The old version may take a moment to close."""
    def work():
        for name in (exe + ".old", exe + ".new"):
            for _ in range(60):
                try:
                    os.remove(name)
                except FileNotFoundError:
                    pass
                except OSError:
                    time.sleep(.5)
                    continue
                break
    threading.Thread(target=work, daemon=True).start()
