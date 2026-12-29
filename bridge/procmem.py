"""Direct EE RAM access to a running PCSX2 (Windows), no PINE needed.

PCSX2 1.7+ exports the symbol `EEmem` (a pointer to the 32 MB PS2 main RAM
block) from pcsx2-qt.exe for memory tools. We read that pointer once, then use
ReadProcessMemory / WriteProcessMemory at EEmem + (ps2_addr & 0x1FFFFFF).

Why not PINE: on PCSX2 v1.7.5416 (Windows) PINE logs "Error while binding to
socket" even though the port is free and other programs can bind it (see
NOTES.md). This backend has the same read/write API as pine.Pine, so the rest
of the bridge does not care which one it gets.
"""
import ctypes
import ctypes.wintypes as wt
import struct

PROCESS_VM_READ = 0x0010
PROCESS_VM_WRITE = 0x0020
PROCESS_VM_OPERATION = 0x0008
PROCESS_QUERY_INFORMATION = 0x0400
EE_SIZE = 32 * 1024 * 1024

_k32 = ctypes.WinDLL("kernel32", use_last_error=True)
_psapi = ctypes.WinDLL("psapi", use_last_error=True)
_k32.OpenProcess.restype = wt.HANDLE
_k32.OpenProcess.argtypes = [wt.DWORD, wt.BOOL, wt.DWORD]
_k32.ReadProcessMemory.argtypes = [wt.HANDLE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t,
                                   ctypes.POINTER(ctypes.c_size_t)]
_k32.WriteProcessMemory.argtypes = [wt.HANDLE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t,
                                    ctypes.POINTER(ctypes.c_size_t)]
_k32.CloseHandle.argtypes = [wt.HANDLE]
_psapi.EnumProcessModulesEx.argtypes = [wt.HANDLE, ctypes.POINTER(wt.HMODULE), wt.DWORD,
                                        ctypes.POINTER(wt.DWORD), wt.DWORD]
_psapi.GetModuleFileNameExW.argtypes = [wt.HANDLE, wt.HMODULE, wt.LPWSTR, wt.DWORD]

_FMT = {1: "<B", 2: "<H", 4: "<I", 8: "<Q"}


class ProcMemError(RuntimeError):
    pass


def export_rva(exe_path, symbol):
    """Find an exported symbol's RVA by parsing the PE export table on disk."""
    d = open(exe_path, "rb").read()
    pe = struct.unpack_from("<I", d, 0x3C)[0]
    nsec = struct.unpack_from("<H", d, pe + 6)[0]
    optsz = struct.unpack_from("<H", d, pe + 20)[0]
    opt = pe + 24
    exp_rva = struct.unpack_from("<I", d, opt + 112)[0]
    secs = [struct.unpack_from("<8sIIII", d, opt + optsz + i * 40) for i in range(nsec)]

    def off(rva):
        for _, vsize, va, rsize, raw in secs:
            if va <= rva < va + max(vsize, rsize):
                return rva - va + raw
        raise ProcMemError(f"rva {rva:#x} not in any section")

    o = off(exp_rva)
    nnames, afn, anm, aord = struct.unpack_from("<IIII", d, o + 24)
    for i in range(nnames):
        name = d[off(struct.unpack_from("<I", d, off(anm) + 4 * i)[0]):].split(b"\0")[0]
        if name == symbol.encode():
            ordinal = struct.unpack_from("<H", d, off(aord) + 2 * i)[0]
            return struct.unpack_from("<I", d, off(afn) + 4 * ordinal)[0]
    raise ProcMemError(f"{symbol} not exported by {exe_path}")


def find_pids(exe_name="pcsx2-qt.exe"):
    import subprocess
    out = subprocess.run(["tasklist", "/FO", "CSV", "/NH", "/FI", f"IMAGENAME eq {exe_name}"],
                         capture_output=True, text=True, errors="replace",
                         creationflags=0x08000000).stdout  # no console window
    return [int(line.split('","')[1]) for line in out.splitlines() if line.startswith('"')]


class ProcMem:
    def __init__(self, pid):
        self.pid = pid
        self.h = _k32.OpenProcess(PROCESS_VM_READ | PROCESS_VM_WRITE | PROCESS_VM_OPERATION
                                  | PROCESS_QUERY_INFORMATION, False, pid)
        if not self.h:
            raise ProcMemError(f"OpenProcess({pid}) failed: {ctypes.get_last_error()}")
        base, path = self._main_module()
        self.exe_path = path
        ptr = self._raw_read(base + export_rva(path, "EEmem"), 8)
        self.ee_base = struct.unpack("<Q", ptr)[0]
        if not self.ee_base:
            raise ProcMemError("EEmem is NULL (is a game running?)")

    def _main_module(self):
        mods = (wt.HMODULE * 1)()
        needed = wt.DWORD()
        if not _psapi.EnumProcessModulesEx(self.h, mods, ctypes.sizeof(mods), ctypes.byref(needed), 3):
            raise ProcMemError(f"EnumProcessModulesEx failed: {ctypes.get_last_error()}")
        buf = ctypes.create_unicode_buffer(1024)
        _psapi.GetModuleFileNameExW(self.h, mods[0], buf, 1024)
        return mods[0], buf.value

    def _raw_read(self, host_addr, n):
        buf = ctypes.create_string_buffer(n)
        got = ctypes.c_size_t()
        if not _k32.ReadProcessMemory(self.h, ctypes.c_void_p(host_addr), buf, n, ctypes.byref(got)):
            raise ProcMemError(f"ReadProcessMemory failed: {ctypes.get_last_error()}")
        return buf.raw[:got.value]

    def _raw_write(self, host_addr, data):
        got = ctypes.c_size_t()
        if not _k32.WriteProcessMemory(self.h, ctypes.c_void_p(host_addr), data, len(data),
                                       ctypes.byref(got)):
            raise ProcMemError(f"WriteProcessMemory failed: {ctypes.get_last_error()}")

    def _host(self, ps2_addr, n):
        a = ps2_addr & 0x1FFFFFF
        if a + n > EE_SIZE:
            raise ProcMemError(f"address {ps2_addr:#x}+{n} outside EE RAM")
        return self.ee_base + a

    # same API as pine.Pine ------------------------------------------------
    def read(self, addr, size=4):
        return struct.unpack(_FMT[size], self._raw_read(self._host(addr, size), size))[0]

    def write(self, addr, value, size=4):
        self._raw_write(self._host(addr, size), struct.pack(_FMT[size], value))

    def read_bytes(self, addr, length):
        return self._raw_read(self._host(addr, length), length)

    def write_bytes(self, addr, data):
        self._raw_write(self._host(addr, len(data)), bytes(data))

    def batch_read(self, reqs):
        return [self.read(a, s) for a, s in reqs]

    def batch_write(self, writes):
        for a, v, s in writes:
            self.write(a, v, s)

    def dump_ee(self):
        return self._raw_read(self.ee_base, EE_SIZE)

    def close(self):
        if self.h:
            _k32.CloseHandle(self.h)
            self.h = None

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()


if __name__ == "__main__":
    for pid in find_pids():
        with ProcMem(pid) as m:
            # the boot ELF is loaded at 0x100000; first word of its code region
            print(f"pid {pid}: exe={m.exe_path}")
            print(f"  EEmem host base = {m.ee_base:#x}")
            print(f"  EE[0x100008] = {m.read(0x100008):#010x}")
