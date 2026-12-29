"""Write the mandatory and directed assembly programs into programs/."""
import os, random
os.chdir(os.path.join(os.path.dirname(__file__), ".."))


def w(name, text):
    with open(f"programs/{name}.s", "w") as f:
        f.write(text.strip() + "\n")


DRAIN = "\n".join(["nop"] * 16)     # empty the pipeline before the block
INIT = "\n".join(f"li r{i}, {3*i+1}" for i in range(1, 14))
FINIT = ".float 0 1.5 2.25 -3.0 4.0 0.5 10.0 -0.125 7.0 100.0\n" + \
        "\n".join(f"flw f{i}, {4*i}(r0)" for i in range(1, 9))

w("dep_test", f"""
# 12-instruction mixed integer / FP dependency program
{INIT}
{FINIT}
{DRAIN}
block:
add  r1, r2, r3      # I1
sub  r4, r1, r5      # I2
fmul f1, f2, f3      # I3
fadd f4, f1, f5      # I4
add  r2, r6, r7      # I5
fadd f2, f6, f7      # I6
and  r1, r8, r9      # I7
or   r10, r1, r4     # I8
fmul f1, f6, f8      # I9
sub  r5, r10, r2     # I10
fadd f8, f1, f4      # I11
add  r4, r5, r10     # I12
halt
""")
w("rename_before", f"""
# 8 instructions with false dependencies (before software renaming)
{INIT}
{DRAIN}
block:
mul  r1, r2, r3      # I1
add  r4, r1, r5      # I2
add  r1, r6, r7      # I3
sub  r8, r1, r9      # I4
mul  r2, r10, r11    # I5
add  r2, r12, r13    # I6
add  r5, r2, r8      # I7
or   r9, r5, r4      # I8
halt
""")
w("rename_after", f"""
# the same computation after renaming: every destination is a new register
{INIT}
{DRAIN}
block:
mul  r14, r2, r3     # I1
add  r15, r14, r5    # I2
add  r16, r6, r7     # I3
sub  r17, r16, r9    # I4
mul  r18, r10, r11   # I5
add  r19, r12, r13   # I6
add  r20, r19, r17   # I7
or   r21, r20, r15   # I8
halt
""")

rnd = random.Random(7)
vals = [rnd.randrange(0, 1000) for _ in range(32)]
w("bubble_sort", f"""
# bubble sort of 32 words at address 0; inner loop is compare-and-swap
.word 0 {' '.join(map(str, vals))}
li r1, 31            # passes left
outer:
li r2, 0             # pointer
addi r3, r1, 0       # comparisons left
inner:
lw   r4, 0(r2)
lw   r5, 4(r2)
bge  r5, r4, noswap
sw   r5, 0(r2)
sw   r4, 4(r2)
noswap:
addi r2, r2, 4
addi r3, r3, -1
bne  r3, r0, inner
addi r1, r1, -1
bne  r1, r0, outer
halt
""")

arr = ".float 0 " + " ".join(f"{i*0.5:.1f}" for i in range(64)) + "\n.float 1024 3.25"
for name, k, sched in [("array_plain", 1, False), ("array_unroll2", 2, True),
                       ("array_unroll4", 4, True), ("array_unroll4_naive", 4, False)]:
    ld = [f"flw  f{1+2*j}, {4*j}(r1)" for j in range(k)]
    ad = [f"fadd f{2+2*j}, f{1+2*j}, f0" for j in range(k)]
    st = [f"fsw  f{2+2*j}, {4*j}(r1)" for j in range(k)]
    # scheduled: all loads, all adds, all stores; naive: copy the body k times
    body = "\n".join(ld + ad + st if sched else [x for t in zip(ld, ad, st) for x in t])
    w(name, f"""
# x[i] = x[i] + s for 64 elements, unroll factor {k}{" (scheduled)" if sched else ""}
{arr}
flw f0, 1024(r0)
li r1, 0
li r2, 256
loop:
{body}
addi r1, r1, {4*k}
blt  r1, r2, loop
halt
""")

T = {}
T["t01_raw_chain"] = "li r1,1\n" + "add r1,r1,r1\n" * 20 + "halt"
T["t02_waw"] = """li r2,9
li r3,4
mul r1,r2,r3
add r1,r2,r3
addi r4,r1,0
fmul f1,f0,f0
fadd f1,f0,f0
mul r5,r2,r2
addi r5,r0,1
halt"""
T["t03_war"] = """.float 0 2.0 3.0
flw f1,0(r0)
flw f2,4(r0)
li r1,5
li r2,6
fmul f3,f1,f2
mul r3,r1,r2
fadd f4,f3,f1
add r4,r3,r1
li r1,100
flw f1,4(r0)
halt"""
T["t04_load_use"] = """.word 0 11 22 33 44
lw r1,0(r0)
add r2,r1,r1
lw r3,4(r0)
lw r4,8(r0)
add r5,r3,r4
lw r6,12(r0)
sw r6,16(r0)
lw r7,16(r0)
add r8,r7,r6
halt"""
T["t05_store_forward"] = """li r1,64
li r2,5
sw r2,0(r1)
sw r1,0(r1)
lw r3,0(r1)
addi r3,r3,1
sw r3,0(r1)
lw r4,0(r1)
li r5,68
sw r4,0(r5)
lw r6,4(r1)
mul r7,r6,r6
sw r7,8(r1)
lw r8,8(r1)
halt"""
T["t06_fu_conflict"] = """.float 0 1.5 2.5 3.5 4.5
flw f1,0(r0)
flw f2,4(r0)
flw f3,8(r0)
flw f4,12(r0)
fadd f5,f1,f2
fmul f6,f3,f4
fsub f7,f1,f4
fadd f8,f2,f3
fmul f9,f1,f1
fadd f10,f4,f4
fsw f5,32(r0)
fsw f6,36(r0)
fsw f7,40(r0)
fsw f8,44(r0)
halt"""
T["t07_mispredict_forward"] = """li r1,1
li r2,1
beq r1,r2,skip
li r3,111
sw r3,0(r0)
skip:
bne r1,r2,skip2
li r4,222
skip2:
blt r0,r1,skip3
li r5,333
mul r6,r1,r1
skip3:
bge r0,r1,end
li r7,7
end:
halt"""
T["t08_wrong_path_long_ops"] = """.float 0 2.0
flw f1,0(r0)
li r1,3
mul r2,r1,r1
beq r2,r2,target
fmul f2,f1,f1
fmul f3,f1,f1
sw r1,4(r0)
mul r9,r1,r1
lw r10,0(r0)
target:
fadd f4,f1,f1
add r11,r2,r1
halt"""
T["t09_loop_backward"] = """li r1,0
li r2,50
li r3,0
loop:
add r3,r3,r1
addi r1,r1,1
blt r1,r2,loop
sw r3,0(r0)
halt"""
T["t10_alu_ops"] = """li r1,-20
li r2,3
add r3,r1,r2
sub r4,r1,r2
and r5,r1,r2
or r6,r1,r2
xor r7,r1,r2
slt r8,r1,r2
sll r9,r1,r2
srl r10,r1,r2
sra r11,r1,r2
andi r12,r1,0xF0F0
ori r13,r2,0x8000
xori r14,r2,-1
slti r15,r1,0
slli r16,r2,30
srli r17,r1,4
srai r18,r1,4
lui r19,0xABCD
mul r20,r1,r1
addi r0,r1,5
add r21,r0,r0
halt"""
T["t11_fp_special"] = """.word 0 0x7F800000 0xFF800000 0x7FC00001 0x00000001 0x7F7FFFFF 0x00800000 0x80000000 0x3F800000
flw f1,0(r0)
flw f2,4(r0)
flw f3,8(r0)
flw f4,12(r0)
flw f5,16(r0)
flw f6,20(r0)
flw f7,24(r0)
flw f8,28(r0)
fadd f9,f1,f2
fmul f10,f1,f7
fadd f11,f3,f8
fmul f12,f5,f5
fadd f13,f5,f5
fmul f14,f6,f6
fadd f15,f4,f8
fsub f0,f8,f8
fadd f1,f7,f7
halt"""
T["t12_jump_and_nested"] = """li r1,0
li r2,5
outer:
li r3,4
inner:
addi r1,r1,1
addi r3,r3,-1
bne r3,r0,inner
addi r2,r2,-1
beq r2,r0,done
j outer
li r1,999
done:
sw r1,0(r0)
halt"""
T["t13_window_fill"] = """.float 0 1.01
flw f1,0(r0)
fmul f2,f1,f1
fmul f2,f2,f1
fmul f2,f2,f1
fmul f2,f2,f1
""" + "\n".join(f"addi r{i},r0,{i}" for i in range(1, 30)) + "\nfsw f2,4(r0)\nhalt"
T["t14_branch_on_load"] = """.word 0 1 0 1 1 0 0 1 0
li r1,0
li r2,32
li r3,0
loop:
lw r4,0(r1)
beq r4,r0,even
addi r3,r3,10
j cont
even:
addi r3,r3,1
cont:
addi r1,r1,4
blt r1,r2,loop
sw r3,64(r0)
halt"""
for n, t in T.items():
    w(n, t)
print("programs written:", len(os.listdir("programs")))
