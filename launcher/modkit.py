"""Turn the text files in mods/ into one .pnach for Mega Man X8 SLES-52988 (CRC AA3F4F82).

    python launcher/modkit.py <out.pnach>

Every mod is always loaded; each one checks a switch in RAM (0 = on, 1 = off), so the
launcher can turn it on and off while the game runs. Changing code in RAM from outside
is not reliable, because PCSX2 keeps a compiled copy of it.

Mod file format (see mods/LEIA-ME.md):
    @toggle <id> | <name> | <description> [| <English name> | <English description>]
    @var <NAME>                 one zeroed word of storage
    @code <NAME>                a routine; the address is chosen here
    @at <address>               instructions written over the game's own
Extra instructions: `ifoff reg, id, label`, `lwv reg, VAR`, `swv reg, VAR, tmp`, and for
floats `lwcv freg, VAR, tmp`, `swcv freg, VAR, tmp`. `word NAME` writes a routine's address
(for the game's function tables).
"""
import glob
import os
import struct
import sys
import zlib

SERIAL = "SLES-52988_AA3F4F82"
MARK = "[mmx8-mods]"
CODE, CODE_END = 0x0F0000, 0x0FE000     # RAM that was all zero in gameplay
VARS, VARS_END = 0x0FE000, 0x0FF000
SIGN = 0x0FF000                         # magic, build id
FLAGS, FLAGS_END = 0x0FF010, 0x0FF800
MAGIC = 0x4D443858                      # "X8DM"

R = {n: i for i, n in enumerate(
    "zero at v0 v1 a0 a1 a2 a3 t0 t1 t2 t3 t4 t5 t6 t7 "
    "s0 s1 s2 s3 s4 s5 s6 s7 t8 t9 k0 k1 gp sp fp ra".split())}
MEM = {"lw": 0x23, "lh": 0x21, "lhu": 0x25, "lb": 0x20, "lbu": 0x24, "sb": 0x28, "sh": 0x29,
       "sw": 0x2B, "ld": 0x37, "sd": 0x3F}
REG3 = {"addu": 0x21, "subu": 0x23, "and": 0x24, "or": 0x25, "xor": 0x26, "slt": 0x2A}
IMM = {"addiu": 9, "slti": 0x0A, "andi": 0x0C, "ori": 0x0D, "xori": 0x0E}
SHIFT = {"sll": 0, "srl": 2, "sra": 3}
BRANCH1 = {"blez": 6, "bgtz": 7}


class ModError(ValueError):
    pass


def split_addr(a):
    """(hi, lo) for lui + signed 16-bit offset."""
    return (a + 0x8000) >> 16, hex(((a & 0xFFFF) ^ 0x8000) - 0x8000)


def expand(line, sym):
    """Turn the extra instructions into real ones."""
    op, _, rest = line.partition(" ")
    a = [x.strip() for x in rest.split(",")] if rest.strip() else []
    if op == "ifoff":
        hi, lo = split_addr(sym["flag " + a[1]])
        return [f"lui {a[0]}, {hi:#x}", f"lw {a[0]}, {lo}({a[0]})", f"bne {a[0]}, zero, {a[2]}", "nop"]
    if op == "lwv":
        hi, lo = split_addr(sym["var " + a[1]])
        return [f"lui {a[0]}, {hi:#x}", f"lw {a[0]}, {lo}({a[0]})"]
    if op == "swv":
        hi, lo = split_addr(sym["var " + a[1]])
        return [f"lui {a[2]}, {hi:#x}", f"sw {a[0]}, {lo}({a[2]})"]
    if op in ("lwcv", "swcv"):
        hi, lo = split_addr(sym["var " + a[1]])
        return [f"lui {a[2]}, {hi:#x}", f"{op[:-1]}1 {a[0]}, {lo}({a[2]})"]
    return [line]


def assemble(base, lines, sym):
    """-> [(address, word, text)]"""
    code, labels, pc = [], {}, base
    for raw in lines:
        if raw.endswith(":"):
            labels[raw[:-1]] = pc
            continue
        for s in expand(raw, sym):
            code.append((pc, s))
            pc += 4
    return [(pc, encode(pc, s, labels, sym), s) for pc, s in code]


def encode(pc, s, labels, sym):
    op, _, rest = s.partition(" ")
    a = [x.strip() for x in rest.split(",")] if rest.strip() else []

    def branch(t):
        d = (labels[t] - pc - 4) >> 2
        if not -0x8000 <= d < 0x8000:
            raise ModError(f"branch too far: {s}")
        return d & 0xFFFF

    def target(t):
        return (sym["code " + t] if "code " + t in sym else int(t, 0)) >> 2

    def fr(x):
        return int(x[1:])
    if op == "nop":
        return 0
    if op == "word":                    # data, or the address of a routine
        return sym["code " + a[0]] if "code " + a[0] in sym else int(a[0], 0)
    if op == "jr":
        return R[a[0]] << 21 | 8
    if op == "jalr":
        return R[a[0]] << 21 | 31 << 11 | 9
    if op in ("j", "jal"):
        return (2 if op == "j" else 3) << 26 | target(a[0])
    if op == "lui":
        return 0x0F << 26 | R[a[0]] << 16 | int(a[1], 0)
    if op == "li":
        return 9 << 26 | R[a[0]] << 16 | int(a[1], 0) & 0xFFFF
    if op == "move":
        return R[a[1]] << 21 | R[a[0]] << 11 | 0x2D
    if op in REG3:
        return R[a[1]] << 21 | R[a[2]] << 16 | R[a[0]] << 11 | REG3[op]
    if op in IMM:
        return IMM[op] << 26 | R[a[1]] << 21 | R[a[0]] << 16 | int(a[2], 0) & 0xFFFF
    if op in SHIFT:
        return R[a[1]] << 16 | R[a[0]] << 11 | int(a[2], 0) << 6 | SHIFT[op]
    if op == "sllv":                    # rd, value, amount
        return R[a[2]] << 21 | R[a[1]] << 16 | R[a[0]] << 11 | 4
    if op in ("beq", "bne"):
        return (4 if op == "beq" else 5) << 26 | R[a[0]] << 21 | R[a[1]] << 16 | branch(a[2])
    if op == "b":
        return 4 << 26 | branch(a[0])
    if op in BRANCH1:
        return BRANCH1[op] << 26 | R[a[0]] << 21 | branch(a[1])
    if op in MEM or op in ("lwc1", "swc1"):
        off, _, reg = a[1].partition("(")
        code, rt = (MEM[op], R[a[0]]) if op in MEM else (0x31 if op == "lwc1" else 0x39, fr(a[0]))
        return code << 26 | R[reg[:-1]] << 21 | rt << 16 | int(off, 0) & 0xFFFF
    if op == "mtc1":
        return 0x11 << 26 | 4 << 21 | R[a[0]] << 16 | fr(a[1]) << 11
    if op in ("add.s", "sub.s", "mul.s", "div.s", "max.s", "min.s"):
        return 0x46000000 | fr(a[2]) << 16 | fr(a[1]) << 11 | fr(a[0]) << 6 | \
            {"add.s": 0, "sub.s": 1, "mul.s": 2, "div.s": 3, "max.s": 0x28, "min.s": 0x29}[op]
    if op == "sqrt.s":                  # R5900 encoding: the operand is in ft
        return 0x46000004 | fr(a[1]) << 16 | fr(a[0]) << 6
    if op == "cvt.s.w":
        return 0x46800020 | fr(a[1]) << 11 | fr(a[0]) << 6
    if op == "c.lt.s":                  # R5900 encoding
        return 0x46000000 | fr(a[1]) << 16 | fr(a[0]) << 11 | 0x34
    if op == "bc1f":
        return 0x45000000 | branch(a[0])
    raise ModError(f"unknown instruction: {s}")


def parse(path):
    mod = {"file": os.path.basename(path), "toggles": [], "vars": [], "blocks": []}
    with open(path, encoding="utf-8-sig") as f:
        for raw in f:
            s = raw.split("#")[0].strip()
            if not s:
                continue
            if not s.startswith("@"):
                if not mod["blocks"]:
                    raise ModError(f"{mod['file']}: instruction outside a block: {s}")
                mod["blocks"][-1][2].append(s)
                continue
            key, _, rest = s.partition(" ")
            if key == "@toggle":
                f = [x.strip() for x in rest.split("|")]
                if len(f) not in (3, 5):
                    raise ValueError("@toggle needs 3 or 5 fields")
                mod["toggles"].append({"id": f[0], "name": f[1], "desc": f[2],
                                       "name_en": f[-2], "desc_en": f[-1]})
            elif key == "@var":
                mod["vars"].append(rest.strip())
            elif key in ("@code", "@at"):
                mod["blocks"].append((key[1:], rest.strip(), []))
            else:
                raise ModError(f"{mod['file']}: unknown line: {s}")
    return mod


def build(mods_dir):
    """-> {toggles: [{id, name, desc, addr}], words: [(address, word, text)], build: int}"""
    mods = [parse(p) for p in sorted(glob.glob(os.path.join(mods_dir, "*.mod")))]
    sym, toggles, blocks = {}, [], []

    def define(key, value):
        if key in sym:
            raise ModError(f"defined twice: {key}")
        sym[key] = value
    for mod in mods:
        for t in mod["toggles"]:
            addr = FLAGS + 4 * len(toggles)
            define("flag " + t["id"], addr)
            toggles.append(dict(t, addr=addr))
        for v in mod["vars"]:
            define("var " + v, VARS + 4 * sum(k.startswith("var ") for k in sym))
    if FLAGS + 4 * len(toggles) > FLAGS_END:
        raise ModError("too many toggles")
    pc = CODE
    for mod in mods:
        for kind, name, lines in mod["blocks"]:
            if kind == "code":
                define("code " + name, pc)
                base = pc
                pc += 4 * sum(len(expand(s, sym)) for s in lines if not s.endswith(":"))
                pc = (pc + 15) & ~15
            else:
                base = int(name, 0)
            blocks.append((f"{mod['file']}: {kind} {name}", base, lines))
    if pc > CODE_END:
        raise ModError("mods do not fit in the free RAM")
    words, used = [], {}
    for title, base, lines in blocks:
        try:
            out = assemble(base, lines, sym)
        except (KeyError, IndexError) as e:
            raise ModError(f"{title}: bad name or operand {e}") from e
        for addr, w, s in out:
            if addr in used:
                raise ModError(f"{title} and {used[addr]} both change {addr:#x}")
            used[addr] = title
            words.append((addr, w, f"{title}: {s}"))
    by_addr = {addr: w for addr, w, _ in words}
    for addr, w, text in words:                 # a call overwrites ra before its delay slot runs
        slot = by_addr.get(addr + 4)
        if slot is None or not (w >> 26 == 3 or (w >> 26 == 0 and w & 63 == 9)):
            continue
        if 31 in (slot >> 21 & 31, slot >> 16 & 31) or (slot >> 26 == 0 and slot >> 11 & 31 == 31):
            raise ModError(f"{text}: the next instruction uses ra, which the call already changed")
    ident = repr([(a, w) for a, w, _ in words]) + repr([t["id"] for t in toggles])
    return {"toggles": toggles, "words": words, "build": zlib.crc32(ident.encode()) or 1}


def pnach(built, off=()):
    out = [f"gametitle=Mega Man X8 (SLES-52988) {MARK}",
           "comment=Generated by launcher/modkit.py from mods/. Do not edit."]
    out += [f"patch=0,EE,{t['addr']:08x},word,{int(t['id'] in off):08x} // switch: {t['id']}"
            for t in built["toggles"]]
    out += [f"patch=1,EE,{a:08x},word,{w:08x} // {s}" for a, w, s in
            [(SIGN, MAGIC, "magic"), (SIGN + 4, built["build"], "build id")] + built["words"]]
    return "\n".join(out) + "\n"


def f32_hi(x):
    """Upper half of a float, for lui."""
    return struct.unpack(">H", struct.pack(">f", x)[:2])[0]


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    b = build(os.path.join(here, "..", "mods"))
    with open(sys.argv[1], "w", encoding="ascii", newline="\n") as fh:
        fh.write(pnach(b))
    print(f"{len(b['words'])} words, build {b['build']:08x}, switches: "
          + ", ".join(f"{t['id']}={t['addr']:#x}" for t in b["toggles"]))
