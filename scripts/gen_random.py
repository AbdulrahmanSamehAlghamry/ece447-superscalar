"""Random legal program generator (always terminates)."""
import random


def make(seed, length=150):
    r = random.Random(seed)
    reg = lambda: f"r{r.randrange(0, 8)}"
    freg = lambda: f"f{r.randrange(0, 6)}"
    off = lambda: 4 * r.randrange(0, 12)          # small range -> frequent aliasing
    fvals = [r.uniform(-50, 50) for _ in range(12)]
    out = [".float 0 " + " ".join(f"{v:.6f}" for v in fvals)]
    out += [f"li r{i}, {r.randrange(-100, 100)}" for i in range(1, 8)]
    out += [f"flw f{i}, {4*i}(r0)" for i in range(6)]
    lab = 0

    def one():
        k = r.random()
        if k < 0.30:
            return f"{r.choice(['add','sub','and','or','xor','slt','sll','srl','sra'])} {reg()}, {reg()}, {reg()}"
        if k < 0.42:
            return f"{r.choice(['addi','andi','ori','xori','slti'])} {reg()}, {reg()}, {r.randrange(-300, 300)}"
        if k < 0.50: return f"mul {reg()}, {reg()}, {reg()}"
        if k < 0.66: return f"{r.choice(['fadd','fsub','fmul'])} {freg()}, {freg()}, {freg()}"
        if k < 0.74: return f"lw {reg()}, {off()}(r0)"
        if k < 0.82: return f"sw {reg()}, {off()}(r0)"
        if k < 0.91: return f"flw {freg()}, {off()}(r0)"
        return f"fsw {freg()}, {off()}(r0)"

    for _ in range(length):
        k = r.random()
        if k < 0.08:                              # forward branch over a few instructions
            lab += 1
            out.append(f"{r.choice(['beq','bne','blt','bge'])} {reg()}, {reg()}, L{lab}")
            out += [one() for _ in range(r.randrange(1, 6))]
            out.append(f"L{lab}:")
        elif k < 0.11:                            # short counted loop
            lab += 1
            out.append(f"li r20, {r.randrange(2, 5)}")
            out.append(f"L{lab}:")
            out += [one() for _ in range(r.randrange(2, 7))]
            out += ["addi r20, r20, -1", f"bne r20, r0, L{lab}"]
        else:
            out.append(one())
    out.append("halt")
    return "\n".join(out) + "\n"
