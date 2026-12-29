.float 0 2.0 3.0
flw f1,0(r0)
flw f2,4(r0)
li r1,5
li r2,6
fmul f3,f1,f2
mul r3,r1,r2
fadd f4,f3,f1
add r4,r3,r1
li r1,100
flw f1,4(r0)
halt
