# bubble sort of 32 words at address 0; inner loop is compare-and-swap
.word 0 331 970 154 404 666 49 74 840 548 96 374 596 59 931 519 219 38 88 444 428 71 246 92 564 434 60 846 579 126 970 228 645
li r1, 31            # passes left
outer:
li r2, 0             # pointer
addi r3, r1, 0       # comparisons left
inner:
lw   r4, 0(r2)
lw   r5, 4(r2)
bge  r5, r4, noswap
sw   r5, 0(r2)
sw   r4, 4(r2)
noswap:
addi r2, r2, 4
addi r3, r3, -1
bne  r3, r0, inner
addi r1, r1, -1
bne  r1, r0, outer
halt
