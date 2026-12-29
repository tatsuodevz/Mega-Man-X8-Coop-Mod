"""Snapshot-and-filter RAM scanner for PS2 EE memory (like Cheat Engine's
next-scan, but scriptable).

  python -I tools/ramscan.py snap <name>            save EE RAM to local/scans/<name>.bin
  python -I tools/ramscan.py filter <out> <a> <b> <rule> [--in <prev>] [--type f32|u32|u16|u8]
      rules: inc, dec, same, diff, eq:<v>, range:<lo>:<hi>
      keeps addresses where value(b) vs value(a) matches; --in narrows a previous result
  python -I tools/ramscan.py show <result> [<snap> ...]   print candidates and values
  python -I tools/ramscan.py watch <addr> [--type f32]    print live value 10x/s

Results are JSON lists of addresses in local/scans/<out>.json.
"""
import json
import os
import struct
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, "bridge"))
import procmem  # noqa: E402

SCANS = os.path.join(ROOT, "local", "scans")
TYPES = {"f32": ("<f", 4), "u32": ("<I", 4), "u16": ("<H", 2), "u8": ("<B", 1)}


def connect():
    pids = procmem.find_pids()
    if not pids:
        raise SystemExit("no pcsx2-qt.exe running")
    return procmem.ProcMem(pids[0])


def load(name):
    return open(os.path.join(SCANS, name + ".bin"), "rb").read()


def values(buf, fmt, size, addrs=None):
    import array
    if addrs is None:
        if fmt == "<f":
            arr = array.array("f")
        else:
            arr = array.array({4: "I", 2: "H", 1: "B"}[size])
        arr.frombytes(buf)
        return arr
    return {a: struct.unpack_from(fmt, buf, a)[0] for a in addrs}


def rule_fn(rule):
    if rule == "inc":
        return lambda a, b: b > a
    if rule == "dec":
        return lambda a, b: b < a
    if rule == "same":
        return lambda a, b: a == b
    if rule == "diff":
        return lambda a, b: a != b
    if rule.startswith("eq:"):
        v = float(rule[3:])
        return lambda a, b: b == v
    if rule.startswith("range:"):
        lo, hi = map(float, rule.split(":")[1:])
        return lambda a, b: lo <= b <= hi
    raise SystemExit(f"bad rule {rule}")


def sane_float(v):
    return v == v and abs(v) < 1e7 and (v == 0 or abs(v) > 1e-6)


def main():
    args = sys.argv[1:]
    os.makedirs(SCANS, exist_ok=True)
    opt = {}
    for k in ("--in", "--type"):
        if k in args:
            i = args.index(k)
            opt[k] = args[i + 1]
            del args[i:i + 2]
    typ = opt.get("--type", "f32")
    fmt, size = TYPES[typ]
    cmd = args[0]
    if cmd == "snap":
        with connect() as m:
            data = m.dump_ee()
        open(os.path.join(SCANS, args[1] + ".bin"), "wb").write(data)
        print(f"saved {args[1]} ({len(data)} bytes)")
    elif cmd == "filter":
        out, a, b, rule = args[1:5]
        fn = rule_fn(rule)
        A, B = load(a), load(b)
        if "--in" in opt:
            addrs = json.load(open(os.path.join(SCANS, opt["--in"] + ".json")))
            va, vb = values(A, fmt, size, addrs), values(B, fmt, size, addrs)
            keep = [x for x in addrs if fn(va[x], vb[x]) and (typ != "f32" or sane_float(vb[x]))]
        else:
            va, vb = values(A, fmt, size), values(B, fmt, size)
            keep = []
            for i in range(len(va)):
                x, y = va[i], vb[i]
                if typ == "f32" and not (sane_float(x) and sane_float(y)):
                    continue
                if fn(x, y):
                    keep.append(i * size)
        json.dump(keep, open(os.path.join(SCANS, out + ".json"), "w"))
        print(f"{out}: {len(keep)} candidates")
    elif cmd == "show":
        addrs = json.load(open(os.path.join(SCANS, args[1] + ".json")))
        snaps = [(s, load(s)) for s in args[2:]]
        for x in addrs[:60]:
            vals = "  ".join(f"{s}={struct.unpack_from(fmt, d, x)[0]:.4g}" for s, d in snaps)
            print(f"{x:#09x}  {vals}")
        if len(addrs) > 60:
            print(f"... {len(addrs) - 60} more")
    elif cmd == "watch":
        addr = int(args[1], 16)
        with connect() as m:
            for _ in range(int(opt.get("--n", 30))):
                raw = m.read_bytes(addr, size)
                print(f"{addr:#x} = {struct.unpack(fmt, raw)[0]}")
                time.sleep(0.1)


if __name__ == "__main__":
    main()
