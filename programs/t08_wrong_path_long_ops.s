.float 0 2.0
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
halt
