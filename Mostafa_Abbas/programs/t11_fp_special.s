.word 0 0x7F800000 0xFF800000 0x7FC00001 0x00000001 0x7F7FFFFF 0x00800000 0x80000000 0x3F800000
flw f1,0(r0)
flw f2,4(r0)
flw f3,8(r0)
flw f4,12(r0)
flw f5,16(r0)
flw f6,20(r0)
flw f7,24(r0)
flw f8,28(r0)
fadd f9,f1,f2
fmul f10,f1,f7
fadd f11,f3,f8
fmul f12,f5,f5
fadd f13,f5,f5
fmul f14,f6,f6
fadd f15,f4,f8
fsub f0,f8,f8
fadd f1,f7,f7
halt
