#!/usr/bin/env python3
"""Cycle-by-cycle execution tables, dependency lists and policy-rule checks.
usage: trace.py PROGRAM [A|B|C]   (prints the table of the block after 'block:')"""
import sys
from sim import *


def run_trace(name, policy, **params):
    base, n = load(name)
    st, out = simulate(build(POLICY=POL[policy], **params), base, ["+trace"])
    live, insts = {}, []
    for line in out.splitlines():
        if not line.startswith("T "):
            continue
        t = line.split()
        cyc, kind, pc = int(t[1]), t[2], int(t[3])
        if kind == "F":
            continue
        idx = int(t[4])
        if kind == "D":
            live[idx] = dict(pc=pc, D=cyc, I=None, W=None, C=None, fu=None)
            insts.append(live[idx])
        else:
            e = live[idx]
            assert e["pc"] == pc, (name, line)
            e[kind] = cyc
            if kind == "I":
                e["fu"] = int(t[5])
    return insts, st


def check_rules(name, policy):
    """Return (violations, number of instructions issued ahead of an older one)."""
    insts, _ = run_trace(name, policy)
    words = isa.assemble(open(os.path.join(ROOT, "programs", name + ".s")).read())[0]
    bad = ooo = 0
    com = [e for e in insts if e["C"] is not None and e["I"] is not None]
    last_i = last_w = 0
    writer_done = {}
    for e in com:
        if e["I"] < last_i:
            ooo += 1
            bad += policy != "C"
        if policy == "A" and e["W"] < last_w:
            bad += 1
        last_i, last_w = max(last_i, e["I"]), max(last_w, e["W"])
        dst = dest(words[e["pc"]])
        if dst and policy != "C":
            bad += e["I"] < writer_done.get(dst, 0)       # WAW must have stalled
        if dst:
            writer_done[dst] = e["W"]
    return bad, ooo


def operands(word):
    op = isa.NAME[word >> 26]
    rd, a, b = (word >> 21) & 31, (word >> 16) & 31, (word >> 11) & 31
    r, f = lambda x: f"r{x}" if x else None, lambda x: f"f{x & 15}"
    if op in ("fadd", "fsub", "fmul"): return f(rd), [f(a), f(b)]
    if op in isa.R3: return r(rd), [r(a), r(b)]
    if op in isa.RI: return r(rd), [r(a)]
    if op == "lui": return r(rd), []
    if op == "lw": return r(rd), [r(a)]
    if op == "flw": return f(rd), [r(a)]
    if op == "sw": return None, [r(a), r(rd)]
    if op == "fsw": return None, [r(a), f(rd)]
    if op in isa.BR: return None, [r(a), r(rd)]
    return None, []


def dest(word):
    return operands(word)[0]


def source_block(name):
    text = open(os.path.join(ROOT, "programs", name + ".s")).read()
    body = text.split("block:")[1]
    lines = [l.split("#")[0].strip() for l in body.splitlines()]
    lines = [l for l in lines if l and l != "halt"]
    first = len(isa.assemble(text.split("block:")[0])[0])
    words = isa.assemble(text)[0][first:first + len(lines)]
    return first, lines, words


def dependencies(words):
    """True RAW (from the latest writer), and WAR / WAW between instruction pairs."""
    out = dict(RAW=[], WAR=[], WAW=[])
    writer, readers = {}, {}
    for i, w in enumerate(words, 1):
        d, srcs = operands(w)
        for s in dict.fromkeys(x for x in srcs if x):
            if s in writer:
                out["RAW"].append((writer[s], i, s))
            readers.setdefault(s, []).append(i)
        if d:
            out["WAR"] += [(j, i, d) for j in readers.get(d, []) if j != i]
            if d in writer:
                out["WAW"].append((writer[d], i, d))
            writer[d], readers[d] = i, []
    return out


def table(name, policy, **params):
    """Rows (label, asm, D, I, unit, W, C), cycles counted from the first dispatch."""
    insts, _ = run_trace(name, policy, **params)
    first, lines, _ = source_block(name)
    sel = [next(e for e in insts if e["pc"] == first + k and e["C"]) for k in range(len(lines))]
    t0 = sel[0]["D"] - 1
    nalu = params.get("NUM_ALU", 2)
    unit = lambda f: f"ALU{f}" if f < nalu else ("FPU" if f == nalu else "LSU")
    return [(f"I{k+1}", lines[k], e["D"] - t0, e["I"] - t0, unit(e["fu"]), e["W"] - t0, e["C"] - t0)
            for k, e in enumerate(sel)]


if __name__ == "__main__":
    name, policy = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "C"
    if "block:" in open(os.path.join(ROOT, "programs", name + ".s")).read():
        print("     instruction              D   I  unit    W   C")
        for r in table(name, policy):
            print(f"{r[0]:4s} {r[1]:22s}{r[2]:4d}{r[3]:4d}  {r[4]:5s}{r[5]:4d}{r[6]:4d}")
        for k, v in dependencies(source_block(name)[2]).items():
            print(k, ", ".join(f"I{a}->I{b}({r})" for a, b, r in v) or "none")
    else:
        for e in run_trace(name, policy)[0][:200]:
            print(e)
