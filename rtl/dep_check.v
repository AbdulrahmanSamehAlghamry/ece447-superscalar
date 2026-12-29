`include "defines.vh"
// Dependency and resource-conflict check inside one two-instruction group.
// raw1/raw2 also drive the rename bypass of the younger instruction.
module dep_check (
    input        valid,
    input  [5:0] dst0, src1_0, src2_0,
    input  [1:0] fu0,
    input  [5:0] dst1, src1_1, src2_1,
    input  [1:0] fu1,
    output       raw1,       // I1 source 1 is produced by I0
    output       raw2,       // I1 source 2 is produced by I0
    output       war,        // I1 overwrites a register I0 reads
    output       waw,        // I0 and I1 write the same register
    output       struct_hz   // both need the single FP ALU or the single LSU
);
    assign raw1 = valid && (dst0 != 0) && (src1_1 == dst0);
    assign raw2 = valid && (dst0 != 0) && (src2_1 == dst0);
    assign war  = valid && (dst1 != 0) && ((dst1 == src1_0) || (dst1 == src2_0));
    assign waw  = valid && (dst0 != 0) && (dst0 == dst1);
    assign struct_hz = valid && (fu0 == fu1) && ((fu0 == `FU_FPU) || (fu0 == `FU_LSU));
endmodule
