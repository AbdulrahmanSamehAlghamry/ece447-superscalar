li r1,64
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
halt
