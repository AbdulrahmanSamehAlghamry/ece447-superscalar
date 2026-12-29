# 12-instruction mixed integer / FP dependency program
li r1, 4
li r2, 7
li r3, 10
li r4, 13
li r5, 16
li r6, 19
li r7, 22
li r8, 25
li r9, 28
li r10, 31
li r11, 34
li r12, 37
li r13, 40
.float 0 1.5 2.25 -3.0 4.0 0.5 10.0 -0.125 7.0 100.0
flw f1, 4(r0)
flw f2, 8(r0)
flw f3, 12(r0)
flw f4, 16(r0)
flw f5, 20(r0)
flw f6, 24(r0)
flw f7, 28(r0)
flw f8, 32(r0)
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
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
