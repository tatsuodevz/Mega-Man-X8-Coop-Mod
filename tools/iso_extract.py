"""Minimal ISO9660 reader: list the root directory or extract one file.

Usage:
  python -I tools/iso_extract.py <game.iso> list
  python -I tools/iso_extract.py <game.iso> get <NAME> <out_path>

Only reads the primary volume descriptor and root directory (enough for
SYSTEM.CNF and the boot ELF on PS2 discs). Never writes to the ISO.
"""
import struct
import sys

SECTOR = 2048


def read_root(f):
    f.seek(16 * SECTOR)
    pvd = f.read(SECTOR)
    if pvd[1:6] != b"CD001":
        raise SystemExit("not an ISO9660 image")
    root = pvd[156:156 + 34]
    lba, size = struct.unpack_from("<I", root, 2)[0], struct.unpack_from("<I", root, 10)[0]
    f.seek(lba * SECTOR)
    data = f.read(size)
    entries, i = [], 0
    while i < len(data):
        ln = data[i]
        if ln == 0:  # padding to the next sector
            i = (i // SECTOR + 1) * SECTOR
            continue
        rec = data[i:i + ln]
        elba = struct.unpack_from("<I", rec, 2)[0]
        esize = struct.unpack_from("<I", rec, 10)[0]
        flags = rec[25]
        nlen = rec[32]
        name = rec[33:33 + nlen].decode("ascii", "replace")
        if name not in ("\x00", "\x01"):
            entries.append((name.split(";")[0], elba, esize, bool(flags & 2)))
        i += ln
    return entries


def main():
    iso, cmd = sys.argv[1], sys.argv[2]
    with open(iso, "rb") as f:
        entries = read_root(f)
        if cmd == "list":
            for name, lba, size, is_dir in entries:
                print(f"{'D' if is_dir else 'F'} {name:20} lba={lba:<8} size={size}")
        elif cmd == "get":
            want = sys.argv[3].upper()
            for name, lba, size, _ in entries:
                if name.upper() == want:
                    f.seek(lba * SECTOR)
                    with open(sys.argv[4], "wb") as out:
                        out.write(f.read(size))
                    print(f"wrote {size} bytes")
                    return
            raise SystemExit(f"{want} not found")


if __name__ == "__main__":
    main()
