# 8 instructions with false dependencies (before software renaming)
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
mul  r1, r2, r3      # I1
add  r4, r1, r5      # I2
add  r1, r6, r7      # I3
sub  r8, r1, r9      # I4
mul  r2, r10, r11    # I5
add  r2, r12, r13    # I6
add  r5, r2, r8      # I7
or   r9, r5, r4      # I8
halt
