# the same computation after renaming: every destination is a new register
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
mul  r14, r2, r3     # I1
add  r15, r14, r5    # I2
add  r16, r6, r7     # I3
sub  r17, r16, r9    # I4
mul  r18, r10, r11   # I5
add  r19, r12, r13   # I6
add  r20, r19, r17   # I7
or   r21, r20, r15   # I8
halt
