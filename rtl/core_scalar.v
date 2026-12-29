`include "defines.vh"
// Milestone 1 baseline: single-issue 5-stage pipeline IF-ID-EX-MEM-WB with
// forwarding, load-use stall, multi-cycle EX (MUL, FP) and the same static
// predictor as the superscalar core.
module core_scalar #(parameter PREDICT = 1) (
    input  clk,
    input  rst,
    output reg halted
);
    reg [31:0] pc;
    reg        fetch_stop;
    reg [31:0] regs [0:47];
    // IF/ID
    reg        fd_v, fd_pt;
    reg [31:0] fd_i, fd_pc;
    // ID/EX
    reg        x_v, x_ld, x_st, x_br, x_halt, x_uimm, x_pt;
    reg [5:0]  x_op, x_s1, x_s2, x_d;
    reg [31:0] x_a, x_b, x_imm, x_pc;
    reg [2:0]  x_lat, x_cnt;
    // EX/MEM
    reg        m_v, m_ld, m_st, m_halt;
    reg [5:0]  m_d;
    reg [31:0] m_y, m_sd, m_pc;
    // MEM/WB
    reg        w_v, w_halt;
    reg [5:0]  w_d;
    reg [31:0] w_y, w_pc;

    wire [31:0] i0, i1;
    imem u_imem (.addr(pc), .instr0(i0), .instr1(i1));
    wire if_r = (i0[31:26] == `OP_J) ||
                (PREDICT != 0 && i0[31:26] >= `OP_BEQ && i0[31:26] <= `OP_BGE && i0[15]);
    wire [31:0] if_t = (i0[31:26] == `OP_J) ? {16'd0, i0[15:0]}
                                            : pc + 32'd1 + {{16{i0[15]}}, i0[15:0]};

    wire [1:0]  d_fu;
    wire [5:0]  d_op, d_s1, d_s2, d_d;
    wire [31:0] d_imm;
    wire        d_ui, d_ld, d_st, d_br, d_j, d_h;
    wire [2:0]  d_lat;
    decoder u_dec (.instr(fd_i), .fu(d_fu), .op(d_op), .src1(d_s1), .src2(d_s2), .dst(d_d),
        .imm(d_imm), .use_imm(d_ui), .lat(d_lat), .is_load(d_ld), .is_store(d_st),
        .is_branch(d_br), .is_jump(d_j), .is_halt(d_h));

    // forwarding into EX
    wire [31:0] fa = (x_s1 != 0 && m_v && !m_ld && m_d == x_s1) ? m_y :
                     (x_s1 != 0 && w_v && w_d == x_s1) ? w_y : x_a;
    wire [31:0] fb = (x_s2 != 0 && m_v && !m_ld && m_d == x_s2) ? m_y :
                     (x_s2 != 0 && w_v && w_d == x_s2) ? w_y : x_b;

    wire [31:0] alu_y, fadd_y, fmul_y;
    wire        taken;
    alu    u_alu  (.op(x_op), .a(fa), .b(x_uimm ? x_imm : fb), .y(alu_y), .taken(taken));
    fp_add u_fadd (.a(fa), .b(fb), .sub(x_op == `OP_FSUB), .y(fadd_y));
    fp_mul u_fmul (.a(fa), .b(fb), .y(fmul_y));
    wire [31:0] ex_y = (x_ld || x_st) ? fa + x_imm :
                       (x_op == `OP_FADD || x_op == `OP_FSUB) ? fadd_y :
                       (x_op == `OP_FMUL) ? fmul_y : alu_y;

    // loads spend their second latency cycle in MEM, so only ALU/FPU hold EX
    wire ex_busy  = x_v && !x_ld && (x_cnt + 3'd1 < x_lat);
    wire ex_flush = x_v && x_br && (taken != x_pt);
    wire load_use = fd_v && x_v && x_ld && x_d != 0 && (d_s1 == x_d || d_s2 == x_d);

    wire [31:0] mem_rdata;
    dmem u_dmem (.clk(clk), .raddr(m_y), .rdata(mem_rdata),
                 .we(m_v && m_st), .waddr(m_y), .wdata(m_sd));

    // register read with write-through
    wire [31:0] rd1 = (w_v && w_d != 0 && w_d == d_s1) ? w_y : regs[d_s1];
    wire [31:0] rd2 = (w_v && w_d != 0 && w_d == d_s2) ? w_y : regs[d_s2];

    integer k;
    always @(posedge clk) begin
        if (rst) begin
            pc <= 0; fetch_stop <= 0; halted <= 0;
            fd_v <= 0; x_v <= 0; m_v <= 0; w_v <= 0; x_cnt <= 0;
            for (k = 0; k < 48; k = k + 1) regs[k] <= 0;
        end else if (!halted) begin
            // WB
            if (w_v && w_d != 0) regs[w_d] <= w_y;
            if (w_v && w_halt) halted <= 1'b1;
            // MEM -> WB
            w_v <= m_v; w_d <= m_d; w_halt <= m_halt; w_pc <= m_pc;
            w_y <= m_ld ? mem_rdata : m_y;
            // EX -> MEM
            m_v <= x_v && !ex_busy; m_d <= x_d; m_ld <= x_ld; m_st <= x_st;
            m_halt <= x_halt; m_y <= ex_y; m_sd <= fb; m_pc <= x_pc;
            if (ex_busy) begin
                x_cnt <= x_cnt + 1'b1;
                x_a <= fa; x_b <= fb;               // hold forwarded operands
            end else begin
                x_cnt <= 0;
                // ID -> EX
                x_v <= fd_v && !load_use && !ex_flush;
                x_op <= d_op; x_s1 <= d_s1; x_s2 <= d_s2; x_d <= d_d;
                x_a <= rd1; x_b <= rd2; x_imm <= d_imm; x_uimm <= d_ui; x_lat <= d_lat;
                x_ld <= d_ld; x_st <= d_st; x_br <= d_br; x_halt <= d_h;
                x_pt <= fd_pt; x_pc <= fd_pc;
                // IF -> ID
                if (ex_flush) begin
                    fd_v <= 0; fetch_stop <= 0;
                    pc <= x_pc + 32'd1 + (taken ? x_imm : 32'd0);
                end else if (!load_use) begin
                    fd_v <= !fetch_stop; fd_i <= i0; fd_pc <= pc; fd_pt <= if_r;
                    if (!fetch_stop) begin
                        if (i0[31:26] == `OP_HALT) fetch_stop <= 1'b1;
                        else pc <= if_r ? if_t : pc + 1;
                    end
                end
            end
        end
    end
endmodule
