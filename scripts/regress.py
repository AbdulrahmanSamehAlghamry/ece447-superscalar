#!/usr/bin/env python3
"""Full regression: every program + random programs on scalar and policies A, B, C."""
import argparse, sys
from concurrent.futures import ThreadPoolExecutor
from sim import *
from gen_random import make

ap = argparse.ArgumentParser()
ap.add_argument("--random", type=int, default=100, help="number of random programs")
ap.add_argument("--seed", type=int, default=1)
args = ap.parse_args()

configs = [("scalar", "scalar", {})]
configs += [(f"policy {p}", "ss", {"POLICY": v}) for p, v in POL.items()]
configs += [("C alu=1", "ss", {"NUM_ALU": 1}), ("C alu=4 width=4", "ss", {"NUM_ALU": 4, "ISSUE_W": 4}),
            ("C rob=32 win=16", "ss", {"ROB_DEPTH": 32, "WINDOW": 16}),
            ("C rob=4 win=2", "ss", {"ROB_DEPTH": 4, "WINDOW": 2}),
            ("A not-taken", "ss", {"POLICY": 0, "PREDICT": 0}),
            ("C not-taken", "ss", {"PREDICT": 0})]
sims = [(label, build(core, **p)) for label, core, p in configs]

tests = [load(n) for n in programs()]
tests += [prepare(f"rand_{s}", make(s)) for s in range(args.seed, args.seed + args.random)]
fails = 0
for label, vvp in sims:
    bad = []
    with ThreadPoolExecutor(os.cpu_count()) as ex:
        results = list(ex.map(lambda t: simulate(vvp, t[0]), tests))
    for (base, n), (st, out) in zip(tests, results):
        if st["errors"] or st["insts"] != n:
            bad.append((os.path.basename(base), st["errors"], st["insts"], n))
    fails += len(bad)
    print(f"{label:18s} {len(tests)-len(bad)}/{len(tests)} passed", *bad[:5], flush=True)
print("REGRESSION", "PASSED" if not fails else f"FAILED ({fails})")
sys.exit(1 if fails else 0)
