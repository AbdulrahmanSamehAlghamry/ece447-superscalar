#!/usr/bin/env python3
"""Run all performance experiments; write docs/results.json and docs/results.csv."""
import csv, json
from sim import *
from trace import *

BENCH = ["dep_test", "rename_before", "rename_after", "bubble_sort", "array_plain",
         "array_unroll2", "array_unroll4", "array_unroll4_naive"]
DIRECTED = [p for p in programs() if p.startswith("t")]
res = dict(main={}, directed={}, alu={}, window={}, predict={}, rename4={}, rules={})


def run(name, core="ss", **p):
    base, n = load(name)
    st, _ = simulate(build(core, **p), base)
    assert st["errors"] == 0 and st["insts"] == n, (name, p, st)
    return st


for b in BENCH + DIRECTED:
    d = res["main" if b in BENCH else "directed"][b] = {"scalar": run(b, "scalar")}
    for p, v in POL.items():
        d[p] = run(b, POLICY=v)
for b in BENCH:
    res["alu"][b] = {f"{p}{n}": run(b, POLICY=POL[p], NUM_ALU=n) for p in "ABC" for n in (1, 2, 4)}
    res["alu"][b]["C4w4"] = run(b, NUM_ALU=4, ISSUE_W=4)
    res["window"][b] = {str(w): run(b, WINDOW=w, ROB_DEPTH=32) for w in (1, 2, 4, 8, 16, 32)}
    res["predict"][b] = {p: run(b, POLICY=POL[p], PREDICT=0) for p in "ABC"}
for b in ["rename_before", "rename_after"]:
    res["rename4"][b] = {p: run(b, POLICY=POL[p], NUM_ALU=4, ISSUE_W=4) for p in "ABC"}
for name in programs():
    res["rules"][name] = {p: check_rules(name, p) for p in "ABC"}
    assert all(v[0] == 0 for v in res["rules"][name].values()), (name, res["rules"][name])

os.makedirs(os.path.join(ROOT, "docs"), exist_ok=True)
json.dump(res, open(os.path.join(ROOT, "docs", "results.json"), "w"), indent=1)
with open(os.path.join(ROOT, "docs", "results.csv"), "w", newline="") as f:
    c = csv.writer(f)
    c.writerow("program config cycles instructions CPI IPC speedup st_data st_waw st_resource st_order st_branch st_fetch waw_blocked_cycles resource_blocked_cycles alu_util fpu_util lsu_util".split())
    for grp in ("main", "directed"):
        for b, d in res[grp].items():
            for cfg, s in d.items():
                row = [b, cfg, s["cycles"], s["insts"], f'{s["cycles"]/s["insts"]:.3f}',
                       f'{s["insts"]/s["cycles"]:.3f}', f'{d["scalar"]["cycles"]/s["cycles"]:.3f}']
                if cfg != "scalar":
                    row += [s[k] for k in "st_data st_waw st_res st_order st_branch st_fetch waw_cycles res_cycles".split()]
                    row += [f'{s["alu_ops"]/(2*s["cycles"]):.3f}', f'{s["fpu_ops"]/s["cycles"]:.3f}',
                            f'{s["lsu_ops"]/s["cycles"]:.3f}']
                c.writerow(row)
print("done: docs/results.json, docs/results.csv")
