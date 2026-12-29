# ECE447 - Dual-issue superscalar processor in Verilog

2 integer ALUs, 1 FP ALU, 1 load/store unit, register files, separate instruction and data memories.

## Requirements
Icarus Verilog 11+ and Python 3.8+. GTKWave for waveforms. Yosys only for the synthesis check.

## Run
    make                                   # build programs, FP unit test, full regression
    python3 scripts/regress.py --random 20 # shorter regression
    python3 scripts/experiments.py         # performance data -> docs/results.csv / .json
    python3 scripts/trace.py dep_test C    # cycle table and dependency list (policy A, B or C)
    yosys -s scripts/synth.ys              # synthesis check (reduced ROB size)

On Windows without make, run `python scripts/gen_programs.py`, then the other python commands.

## Live demo
    python3 scripts/trace.py dep_test C
    vvp -n build/tb_ss_POLICY2.vvp +prog=build/dep_test.hex +data=build/dep_test.data \
        +expreg=build/dep_test.reg +expmem=build/dep_test.mem +vcd=build/demo.vcd
    gtkwave build/demo.vcd
Useful signals in tb_ss.dut: pc, fd_pc0, count, n_issued, is_v[0..3], bus_v, n_commit, flush.

## Layout
    rtl/       core_ss.v (superscalar), core_scalar.v (baseline), decoder, ALU, FP adder/multiplier,
               dependency check, functional-unit pipeline, memories
    tb/        self-checking testbenches
    programs/  benchmarks and directed tests (.s)
    scripts/   assembler + reference simulator, regression, experiments, traces
    docs/      measured results

## Parameters of core_ss
POLICY (0=A, 1=B, 2=C), NUM_ALU (1,2,4), ISSUE_W, ROB_DEPTH (power of 2), WINDOW, PREDICT (0/1).

## AI assistance
The code was generated with Claude (Anthropic). See the declaration in the report.
## Team and contributions

| Member | Student ID | Contribution |
|---|---:|---|
| Kirollos Magdy | 231001629 | Architecture, ISA, scalar baseline and integration |
| Muhammed Masoud | 231001406 | RAW/WAR/WAW detection, forwarding, stalls and policies A/B |
| Mostafa Abbas | 231001509 | Register renaming, RAT, physical registers, ROB and policy C |
| Abdulrahman Alghamry | 231001301 | Testbenches, directed/random tests and reference-model verification |
| Mohamed Elbadry | 231000758 | Performance metrics, waveform analysis, report and presentation |

## Important submission note

The original course-sheet 12-instruction dependency test and 8-instruction register-renaming test were not available to the team. The similarly sized programs in this package are team-designed substitutes, not copies of the official sheet programs. This limitation is disclosed in the report and presentation. Do not describe these substitutes as the official course-sheet tests.

## Repository handoff

This ZIP is a source-code package and does not contain a Git history. Submit the actual team repository URL separately and ensure its existing commit history accurately reflects each member's work. Do not manufacture commits or attribute work to a member who did not perform it.
