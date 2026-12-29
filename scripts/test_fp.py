#!/usr/bin/env python3
"""Random and corner-case vectors for fp_add / fp_mul."""
import random, subprocess
from sim import *

r = random.Random(3)
special = [0, 0x80000000, 1, 0x007FFFFF, 0x00800000, 0x80800000, 0x3F800000, 0xBF800000,
           0x3F800001, 0x3F7FFFFF, 0x7F7FFFFF, 0xFF7FFFFF, 0x7F800000, 0xFF800000, 0x7FC00000, 0x34000000, 0x33800000]


def rand():
    k = r.random()
    if k < 0.3:
        return r.getrandbits(32)
    if k < 0.85:                                  # nearby exponents exercise alignment/cancellation
        return (r.getrandbits(1) << 31) | (r.randrange(100, 156) << 23) | r.getrandbits(23)
    if k < 0.93:
        return (r.getrandbits(1) << 31) | (r.choice([1, 2, 3, 63, 64, 253, 254]) << 23) | r.getrandbits(23)
    return r.choice(special)


pairs = [(a, b) for a in special for b in special] + [(rand(), rand()) for _ in range(100000)]
pairs += [(a, a ^ 0x80000000 ^ r.getrandbits(3)) for a in (rand() for _ in range(5000))]
os.makedirs(BUILD, exist_ok=True)
vec = os.path.join(BUILD, "fp_vectors.txt")
with open(vec, "w") as f:
    for a, b in pairs:
        f.write(f"{a:08x} {b:08x} {isa.fpu('fadd',a,b):08x} {isa.fpu('fsub',a,b):08x} {isa.fpu('fmul',a,b):08x}\n")
exe = os.path.join(BUILD, "tb_fp.vvp")
subprocess.run(["iverilog", "-g2005-sv", "-o", exe, os.path.join(ROOT, "tb", "tb_fp.v"),
                os.path.join(ROOT, "rtl", "fp_add.v"), os.path.join(ROOT, "rtl", "fp_mul.v")], check=True)
out = subprocess.run(["vvp", "-n", exe, "+vec=" + vec], capture_output=True, text=True).stdout
print(out, end="")
sys.exit(0 if "errors=0" in out else 1)
