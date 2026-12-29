"""Build and run simulations (Icarus Verilog) and check them against the ISS."""
import glob, os, subprocess, sys
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import isa

BUILD = os.path.join(ROOT, "build")
RTL = sorted(glob.glob(os.path.join(ROOT, "rtl", "*.v")))
POL = {"A": 0, "B": 1, "C": 2}
_built = {}


def build(core="ss", **params):
    """core 'ss' or 'scalar'; params are Verilog parameters of the testbench."""
    os.makedirs(BUILD, exist_ok=True)
    tb = "tb_ss" if core == "ss" else "tb_scalar"
    tag = tb + "".join(f"_{k}{v}" for k, v in sorted(params.items()))
    if tag not in _built:
        out = os.path.join(BUILD, tag + ".vvp")
        cmd = ["iverilog", "-g2005-sv", "-I", os.path.join(ROOT, "rtl"), "-o", out]
        cmd += [f"-P{tb}.{k}={v}" for k, v in params.items()]
        cmd += [os.path.join(ROOT, "tb", tb + ".v")] + RTL
        p = subprocess.run(cmd, capture_output=True, text=True)
        if p.returncode:
            raise RuntimeError(p.stderr)
        _built[tag] = out
    return _built[tag]


def prepare(name, text):
    """Assemble and run the golden model; write the hex files for one program."""
    os.makedirs(BUILD, exist_ok=True)
    words, data = isa.assemble(text)
    R, M, n = isa.run(words, data)
    base = os.path.join(BUILD, name)

    def dump(suffix, values):
        with open(base + suffix, "w") as f:
            f.write("".join(f"{v:08x}\n" for v in values))

    dump(".hex", words + [0xFC000000] * (1024 - len(words)))
    dump(".data", [data.get(i, 0) for i in range(1024)])
    dump(".reg", R)
    dump(".mem", M)
    return base, n


def simulate(vvp, base, extra=()):
    cmd = ["vvp", "-n", vvp, f"+prog={base}.hex", f"+data={base}.data",
           f"+expreg={base}.reg", f"+expmem={base}.mem", *extra]
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=600).stdout
    stats = None
    for line in out.splitlines():
        if line.startswith("STATS"):
            stats = {k: int(v) for k, v in (t.split("=") for t in line.split()[1:])}
    if stats is None:
        raise RuntimeError(f"no result for {base}:\n{out[-2000:]}")
    return stats, out


def programs():
    return sorted(os.path.basename(p)[:-2] for p in glob.glob(os.path.join(ROOT, "programs", "*.s")))


def load(name):
    with open(os.path.join(ROOT, "programs", name + ".s")) as f:
        return prepare(name, f.read())
