`include "defines.vh"
// Integer ALU (also performs MUL; its latency is added by fu_pipe) and
// branch condition evaluation.
module alu (
    input      [5:0]  op,
    input      [31:0] a,
    input      [31:0] b,
    output reg [31:0] y,
    output reg        taken
);
    always @* begin
        case (op)
            `OP_ADD, `OP_ADDI: y = a + b;
            `OP_SUB:           y = a - b;
            `OP_AND, `OP_ANDI: y = a & b;
            `OP_OR,  `OP_ORI:  y = a | b;
            `OP_XOR, `OP_XORI: y = a ^ b;
            `OP_SLT, `OP_SLTI: y = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;
            `OP_SLL, `OP_SLLI: y = a << b[4:0];
            `OP_SRL, `OP_SRLI: y = a >> b[4:0];
            `OP_SRA, `OP_SRAI: y = $signed(a) >>> b[4:0];
            `OP_MUL:           y = a * b;
            `OP_LUI:           y = b;
            default:           y = 32'd0;
        endcase
        case (op)
            `OP_BEQ: taken = (a == b);
            `OP_BNE: taken = (a != b);
            `OP_BLT: taken = ($signed(a) <  $signed(b));
            `OP_BGE: taken = ($signed(a) >= $signed(b));
            default: taken = 1'b0;
        endcase
    end
endmodule
