"""Tells the player when a newer version is on GitHub. Never downloads or installs anything.

One request to the public releases page when the launcher opens. GitHub answers with the address
of the latest release, which ends in its tag (.../releases/tag/1.1). Nothing about the player or
the PC is sent. No internet, or any other problem: the launcher just shows no notice.
"""
import re
import threading
import urllib.request

VERSION = "1.1"                                 # must be the tag of the GitHub release
PAGE = "https://github.com/tatsuodevz/Mega-Man-X8-Coop-Mod/releases/latest"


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
            ask = urllib.request.Request(self.page, headers={"User-Agent": "mmx8-mod-manager"})
            with urllib.request.urlopen(ask, timeout=10) as answer:
                self.found = newer(answer.geturl())
        except Exception:                       # a failed check must never disturb the launcher
            pass
