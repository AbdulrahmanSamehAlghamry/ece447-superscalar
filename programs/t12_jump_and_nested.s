li r1,0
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
halt
