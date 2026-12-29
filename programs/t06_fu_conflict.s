.float 0 1.5 2.5 3.5 4.5
flw f1,0(r0)
flw f2,4(r0)
flw f3,8(r0)
flw f4,12(r0)
fadd f5,f1,f2
fmul f6,f3,f4
fsub f7,f1,f4
fadd f8,f2,f3
fmul f9,f1,f1
fadd f10,f4,f4
fsw f5,32(r0)
fsw f6,36(r0)
fsw f7,40(r0)
fsw f8,44(r0)
halt
