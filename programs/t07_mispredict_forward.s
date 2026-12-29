li r1,1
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
halt
