`include "defines.vh"
// Instruction decoder. Architectural registers share one 6-bit name space:
// 0..31 = r0..r31, 32..47 = f0..f15. Destination/source 0 means "none" (r0).
module decoder (
    input      [31:0] instr,
    output reg [1:0]  fu,
    output     [5:0]  op,
    output reg [5:0]  src1,
    output reg [5:0]  src2,
    output reg [5:0]  dst,
    output reg [31:0] imm,
    output reg        use_imm,
    output reg [2:0]  lat,        // execution latency in cycles
    output            is_load,
    output            is_store,
    output            is_branch,
    output            is_jump,
    output            is_halt
);
    assign op = instr[31:26];
    wire [4:0] f_rd  = instr[25:21];
    wire [4:0] f_rs1 = instr[20:16];
    wire [4:0] f_rs2 = instr[15:11];
    wire [31:0] simm = {{16{instr[15]}}, instr[15:0]};
    wire [31:0] zimm = {16'd0, instr[15:0]};

    assign is_load   = (op == `OP_LW) || (op == `OP_FLW);
    assign is_store  = (op == `OP_SW) || (op == `OP_FSW);
    assign is_branch = (op == `OP_BEQ) || (op == `OP_BNE) || (op == `OP_BLT) || (op == `OP_BGE);
    assign is_jump   = (op == `OP_J);
    assign is_halt   = (op == `OP_HALT);

    always @* begin
        fu = `FU_NONE; src1 = 6'd0; src2 = 6'd0; dst = 6'd0;
        imm = simm; use_imm = 1'b0; lat = 3'd1;
        case (op)
            `OP_ADD, `OP_SUB, `OP_AND, `OP_OR, `OP_XOR, `OP_SLT,
            `OP_SLL, `OP_SRL, `OP_SRA, `OP_MUL: begin
                fu = `FU_ALU; src1 = {1'b0, f_rs1}; src2 = {1'b0, f_rs2}; dst = {1'b0, f_rd};
                if (op == `OP_MUL) lat = 3'd3;
            end
            `OP_ADDI, `OP_SLTI, `OP_SLLI, `OP_SRLI, `OP_SRAI: begin
                fu = `FU_ALU; src1 = {1'b0, f_rs1}; dst = {1'b0, f_rd}; use_imm = 1'b1;
            end
            `OP_ANDI, `OP_ORI, `OP_XORI: begin
                fu = `FU_ALU; src1 = {1'b0, f_rs1}; dst = {1'b0, f_rd}; use_imm = 1'b1; imm = zimm;
            end
            `OP_LUI: begin
                fu = `FU_ALU; dst = {1'b0, f_rd}; use_imm = 1'b1; imm = {instr[15:0], 16'd0};
            end
            `OP_LW: begin
                fu = `FU_LSU; src1 = {1'b0, f_rs1}; dst = {1'b0, f_rd}; lat = 3'd2;
            end
            `OP_FLW: begin
                fu = `FU_LSU; src1 = {1'b0, f_rs1}; dst = {2'b10, f_rd[3:0]}; lat = 3'd2;
            end
            `OP_SW: begin
                fu = `FU_LSU; src1 = {1'b0, f_rs1}; src2 = {1'b0, f_rd};
            end
            `OP_FSW: begin
                fu = `FU_LSU; src1 = {1'b0, f_rs1}; src2 = {2'b10, f_rd[3:0]};
            end
            `OP_FADD, `OP_FSUB, `OP_FMUL: begin
                fu = `FU_FPU; src1 = {2'b10, f_rs1[3:0]}; src2 = {2'b10, f_rs2[3:0]};
                dst = {2'b10, f_rd[3:0]};
                lat = (op == `OP_FMUL) ? 3'd4 : 3'd3;
            end
            `OP_BEQ, `OP_BNE, `OP_BLT, `OP_BGE: begin
                fu = `FU_ALU; src1 = {1'b0, f_rs1}; src2 = {1'b0, f_rd};
            end
            default: ; // NOP, J, HALT need no functional unit
        endcase
    end
endmodule
