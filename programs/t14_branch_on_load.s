.word 0 1 0 1 1 0 0 1 0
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
halt
