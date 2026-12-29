li r1,0
li r2,50
li r3,0
loop:
add r3,r3,r1
addi r1,r1,1
blt r1,r2,loop
sw r3,0(r0)
halt
