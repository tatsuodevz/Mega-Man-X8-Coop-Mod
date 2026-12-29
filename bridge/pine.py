"""Small PINE (PCSX2 IPC) client.

Protocol reference: https://github.com/GovanifY/pine (PCSX2 implementation in
pcsx2/PINE.cpp). On Windows PINE listens on TCP 127.0.0.1:<slot>, default 28011.

Request:  u32 total_size | u8 opcode | args...      (little endian)
Reply:    u32 total_size | u8 result (0 ok, 0xFF fail) | payload...

Batched requests are allowed: several commands in one packet, one reply each,
concatenated. `batch()` uses this to read many addresses in one round trip.
"""
import socket
import struct

OP_READ8, OP_READ16, OP_READ32, OP_READ64 = 0, 1, 2, 3
OP_WRITE8, OP_WRITE16, OP_WRITE32, OP_WRITE64 = 4, 5, 6, 7
OP_VERSION, OP_SAVESTATE, OP_LOADSTATE = 8, 9, 0xA
OP_TITLE, OP_ID, OP_UUID, OP_GAMEVERSION, OP_STATUS = 0xB, 0xC, 0xD, 0xE, 0xF

STATUS_NAMES = {0: "running", 1: "paused", 2: "shutdown"}

_READ = {1: (OP_READ8, "<B"), 2: (OP_READ16, "<H"), 4: (OP_READ32, "<I"), 8: (OP_READ64, "<Q")}
_WRITE = {1: (OP_WRITE8, "<B"), 2: (OP_WRITE16, "<H"), 4: (OP_WRITE32, "<I"), 8: (OP_WRITE64, "<Q")}


class PineError(RuntimeError):
    pass


class Pine:
    def __init__(self, slot=28011, host="127.0.0.1", timeout=5.0):
        self.sock = socket.create_connection((host, slot), timeout=timeout)
        self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)

    def close(self):
        self.sock.close()

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()

    # -- transport -------------------------------------------------------
    def _recv_exact(self, n):
        buf = bytearray()
        while len(buf) < n:
            chunk = self.sock.recv(n - len(buf))
            if not chunk:
                raise PineError("connection closed")
            buf += chunk
        return bytes(buf)

    def _call(self, body):
        self.sock.sendall(struct.pack("<I", len(body) + 4) + body)
        size = struct.unpack("<I", self._recv_exact(4))[0]
        reply = self._recv_exact(size - 4)
        if reply[0] != 0:
            raise PineError(f"command failed (opcode {body[0]:#x})")
        return reply[1:]

    # -- memory ----------------------------------------------------------
    def read(self, addr, size=4):
        op, fmt = _READ[size]
        return struct.unpack(fmt, self._call(struct.pack("<BI", op, addr)))[0]

    def write(self, addr, value, size=4):
        op, fmt = _WRITE[size]
        self._call(struct.pack("<BI", op, addr) + struct.pack(fmt, value))

    def read_bytes(self, addr, length):
        """Read a block using batched 64-bit reads (PINE has no bulk read)."""
        out = bytearray()
        aligned = addr & ~7
        end = addr + length
        reqs = [(a, 8) for a in range(aligned, end, 8)]
        for vals in _chunks(reqs, 512):
            for v in self.batch_read(vals):
                out += struct.pack("<Q", v)
        start = addr - aligned
        return bytes(out[start:start + length])

    def batch_read(self, reqs):
        """reqs: list of (addr, size). One packet, one round trip."""
        body = b"".join(struct.pack("<BI", _READ[s][0], a) for a, s in reqs)
        self.sock.sendall(struct.pack("<I", len(body) + 4) + body)
        size = struct.unpack("<I", self._recv_exact(4))[0]
        reply = self._recv_exact(size - 4)
        if reply[0] != 0:
            raise PineError("batch read failed")
        vals, off = [], 1
        for _, s in reqs:
            vals.append(struct.unpack_from(_READ[s][1], reply, off)[0])
            off += s
        return vals

    def batch_write(self, writes):
        """writes: list of (addr, value, size)."""
        body = b"".join(struct.pack("<BI", _WRITE[s][0], a) + struct.pack(_WRITE[s][1], v)
                        for a, v, s in writes)
        self._call(body)

    # -- metadata --------------------------------------------------------
    def _string(self, op):
        payload = self._call(bytes([op]))
        n = struct.unpack_from("<I", payload)[0]
        return payload[4:4 + n].rstrip(b"\x00").decode("utf-8", "replace")

    def version(self):
        return self._string(OP_VERSION)

    def title(self):
        return self._string(OP_TITLE)

    def game_id(self):
        return self._string(OP_ID)

    def game_version(self):
        return self._string(OP_GAMEVERSION)

    def status(self):
        return STATUS_NAMES.get(struct.unpack("<I", self._call(bytes([OP_STATUS])))[0], "unknown")

    def save_state(self, slot):
        self._call(struct.pack("<BB", OP_SAVESTATE, slot))

    def load_state(self, slot):
        self._call(struct.pack("<BB", OP_LOADSTATE, slot))


def _chunks(seq, n):
    for i in range(0, len(seq), n):
        yield seq[i:i + n]


if __name__ == "__main__":
    import sys
    slot = int(sys.argv[1]) if len(sys.argv) > 1 else 28011
    with Pine(slot) as p:
        print("version:", p.version())
        print("status: ", p.status())
        print("id:     ", p.game_id())
        print("title:  ", p.title())
        print("gamever:", p.game_version())
