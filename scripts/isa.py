"""ISA-S32 assembler and instruction-set simulator (golden reference model)."""
import re, struct

OPS = dict(nop=0, add=1, sub=2, and_=3, or_=4, xor=5, slt=6, sll=7, srl=8, sra=9, mul=10,
           addi=11, andi=12, ori=13, xori=14, slti=15, slli=16, srli=17, srai=18, lui=19,
           lw=20, sw=21, flw=22, fsw=23, fadd=24, fsub=25, fmul=26,
           beq=27, bne=28, blt=29, bge=30, j=31, halt=63)
OPS["and"] = OPS.pop("and_"); OPS["or"] = OPS.pop("or_")
NAME = {v: k for k, v in OPS.items()}
R3 = {"add", "sub", "and", "or", "xor", "slt", "sll", "srl", "sra", "mul", "fadd", "fsub", "fmul"}
RI = {"addi", "andi", "ori", "xori", "slti", "slli", "srli", "srai"}
BR = {"beq", "bne", "blt", "bge"}
MEM = {"lw", "sw", "flw", "fsw"}
DMEM_WORDS = 1024


def f2b(x):
    return struct.unpack("<I", struct.pack("<f", x))[0]


def assemble(text):
    """Return (instruction words, {word index: data word}). Directives:
    .word ADDR v0 v1 ...   .float ADDR v0 v1 ..."""
    lines, labels, data = [], {}, {}
    for raw in text.splitlines():
        s = raw.split("#")[0].strip()
        if not s:
            continue
        if s.startswith(".word") or s.startswith(".float"):
            t = s.replace(",", " ").split()
            base = int(t[1], 0) // 4
            for i, v in enumerate(t[2:]):
                data[base + i] = f2b(float(v)) if t[0] == ".float" else int(v, 0) & 0xFFFFFFFF
            continue
        while ":" in s:
            lab, s = s.split(":", 1)
            labels[lab.strip()] = len(lines)
            s = s.strip()
        if s:
            lines.append(s)

    def reg(t, kind="r"):
        m = re.fullmatch(kind + r"(\d+)", t)
        if not m or int(m.group(1)) >= (32 if kind == "r" else 16):
            raise ValueError("bad register " + t)
        return int(m.group(1))

    words = []
    for pc, s in enumerate(lines):
        t = s.replace(",", " ").split()
        m, a = t[0].lower(), t[1:]
        if m == "li":
            m, a = "addi", [a[0], "r0", a[1]]
        elif m == "bgez":
            m, a = "bge", [a[0], "r0", a[1]]
        rd = rs1 = rs2 = imm = 0
        if m in R3:
            k = "f" if m[0] == "f" else "r"
            rd, rs1, rs2 = reg(a[0], k), reg(a[1], k), reg(a[2], k)
            imm = rs2 << 11
        elif m in RI:
            rd, rs1, imm = reg(a[0]), reg(a[1]), int(a[2], 0)
        elif m == "lui":
            rd, imm = reg(a[0]), int(a[1], 0)
        elif m in MEM:
            rd = reg(a[0], "f" if m[0] == "f" else "r")
            g = re.fullmatch(r"(-?\w+)\((r\d+)\)", a[1])
            imm, rs1 = int(g.group(1), 0), reg(g.group(2))
        elif m in BR:
            rs1, rd = reg(a[0]), reg(a[1])          # rs2 is held in bits 25:21
            imm = labels[a[2]] - (pc + 1)
        elif m == "j":
            imm = labels[a[0]]
        elif m not in ("nop", "halt"):
            raise ValueError("unknown instruction " + s)
        words.append((OPS[m] << 26) | (rd << 21) | (rs1 << 16) | (imm & 0xFFFF))
    return words, data


def _f(b):
    if (b >> 23) & 0xFF == 0:
        b &= 0x80000000                               # flush subnormal inputs
    return struct.unpack("<f", struct.pack("<I", b))[0]


def fpu(op, a, b):
    x, y = _f(a), _f(b)
    if op == "fsub":
        y = -y
    r = x * y if op == "fmul" else x + y
    if r != r:
        return 0x7FC00000
    if r != 0 and abs(r) < 2.0 ** -126:
        return 0x80000000 if r < 0 else 0             # flush tiny results
    try:
        return f2b(r)
    except OverflowError:
        return 0xFF800000 if r < 0 else 0x7F800000


def sgn(v):
    return v - (1 << 32) if v & 0x80000000 else v


def run(words, data, limit=2_000_000):
    """Execute; return (registers[48], memory, number of instructions)."""
    R = [0] * 48
    M = [0] * DMEM_WORDS
    for k, v in data.items():
        M[k] = v
    pc = n = 0
    M32 = 0xFFFFFFFF
    while True:
        w = words[pc] if pc < len(words) else 0xFC000000
        op = NAME[w >> 26]
        rd, rs1, rs2 = (w >> 21) & 31, (w >> 16) & 31, (w >> 11) & 31
        imm = w & 0xFFFF
        simm = imm - 0x10000 if imm & 0x8000 else imm
        n += 1
        if n > limit:
            raise RuntimeError("instruction limit exceeded")
        nxt, val, dst = pc + 1, None, rd
        a, b = R[rs1], R[rs2]
        if op in RI or op == "lui":
            b = imm if op in ("andi", "ori", "xori") else simm & M32
        base = op[:-1] if op in RI else op
        if base == "add": val = a + b
        elif base == "sub": val = a - b
        elif base == "and": val = a & b
        elif base == "or": val = a | b
        elif base == "xor": val = a ^ b
        elif base == "slt": val = int(sgn(a) < sgn(b))
        elif base == "sll": val = a << (b & 31)
        elif base == "srl": val = a >> (b & 31)
        elif base == "sra": val = sgn(a) >> (b & 31)
        elif base == "mul": val = a * b
        elif op == "lui": val = imm << 16
        elif op in ("fadd", "fsub", "fmul"):
            val, dst = fpu(op, R[32 + (rs1 & 15)], R[32 + (rs2 & 15)]), 32 + (rd & 15)
        elif op in MEM:
            ea = (((R[rs1] + simm) & M32) >> 2) % DMEM_WORDS
            if op == "lw": val = M[ea]
            elif op == "flw": val, dst = M[ea], 32 + (rd & 15)
            elif op == "sw": M[ea] = R[rd]
            else: M[ea] = R[32 + (rd & 15)]
        elif op in BR:
            x, y = R[rs1], R[rd]
            t = {"beq": x == y, "bne": x != y, "blt": sgn(x) < sgn(y), "bge": sgn(x) >= sgn(y)}[op]
            if t: nxt = pc + 1 + simm
        elif op == "j": nxt = imm
        elif op == "halt":
            return R, M, n
        if val is not None and dst != 0:
            R[dst] = val & M32
        pc = nxt
