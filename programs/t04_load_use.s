.word 0 11 22 33 44
lw r1,0(r0)
add r2,r1,r1
lw r3,4(r0)
lw r4,8(r0)
add r5,r3,r4
lw r6,12(r0)
sw r6,16(r0)
lw r7,16(r0)
add r8,r7,r6
halt
