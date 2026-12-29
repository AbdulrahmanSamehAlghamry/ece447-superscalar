`include "defines.vh"
// Dual-issue superscalar core.
//   Fetch -> Decode/Rename/Dispatch -> Issue -> Execute -> Write-back -> Commit
//   POLICY 0 (A): in-order issue, in-order completion
//   POLICY 1 (B): in-order issue, out-of-order completion
//   POLICY 2 (C): out-of-order issue and completion with register renaming
// The reorder buffer (ROB) is also the central instruction window.
module core_ss #(
    parameter POLICY    = 2,
    parameter NUM_ALU   = 2,       // 1, 2 or 4
    parameter ISSUE_W   = 2,       // maximum instructions issued per cycle
    parameter ROB_DEPTH = 16,      // power of two
    parameter WINDOW    = 8,       // oldest un-issued entries searched (policy C)
    parameter PREDICT   = 1        // 0: predict not taken, 1: backward taken
) (
    input  clk,
    input  rst,
    output reg halted
);
    localparam RW    = $clog2(ROB_DEPTH);
    localparam NARCH = 48;
    localparam NPHYS = NARCH + ROB_DEPTH;
    localparam PW    = $clog2(NPHYS);
    localparam NFU   = NUM_ALU + 2;       // ALUs, then FP ALU, then LSU
    localparam F_FPU = NUM_ALU;
    localparam F_LSU = NUM_ALU + 1;
    // reasons for a cycle in which nothing issues
    localparam R_NONE = 0, R_DATA = 1, R_WAW = 2, R_RES = 3, R_ORDER = 4,
               R_BRANCH = 5, R_FETCH = 6;

    // ------------------------------------------------------------ state
    reg [31:0]  pc;
    reg         fetch_stop;
    reg         fd_v0, fd_v1, fd_pt0, fd_pt1;
    reg [31:0]  fd_i0, fd_i1, fd_pc0, fd_pc1;

    reg [PW-1:0] rat  [0:NARCH-1];        // speculative register alias table
    reg [PW-1:0] rrat [0:NARCH-1];        // committed register alias table
    reg [31:0]   prf  [0:NPHYS-1];        // physical register file
    reg          prdy [0:NPHYS-1];

    reg            r_valid [0:ROB_DEPTH-1];
    reg            r_iss   [0:ROB_DEPTH-1];
    reg            r_done  [0:ROB_DEPTH-1];
    reg [31:0]     r_pc    [0:ROB_DEPTH-1];
    reg [1:0]      r_fu    [0:ROB_DEPTH-1];
    reg [5:0]      r_op    [0:ROB_DEPTH-1];
    reg [2:0]      r_lat   [0:ROB_DEPTH-1];
    reg [31:0]     r_imm   [0:ROB_DEPTH-1];
    reg            r_uimm  [0:ROB_DEPTH-1];
    reg            r_load  [0:ROB_DEPTH-1];
    reg            r_store [0:ROB_DEPTH-1];
    reg            r_br    [0:ROB_DEPTH-1];
    reg            r_halt  [0:ROB_DEPTH-1];
    reg            r_pt    [0:ROB_DEPTH-1];
    reg [PW-1:0]   r_p1    [0:ROB_DEPTH-1];
    reg [PW-1:0]   r_p2    [0:ROB_DEPTH-1];
    reg [PW-1:0]   r_pd    [0:ROB_DEPTH-1];
    reg [5:0]      r_ad    [0:ROB_DEPTH-1];
    reg [31:0]     r_saddr [0:ROB_DEPTH-1];
    reg [31:0]     r_sdata [0:ROB_DEPTH-1];
    reg [RW-1:0]   head, tail;
    reg [RW:0]     count;

    reg            ex_v   [0:NFU-1];      // issue -> execute pipeline register
    reg [RW-1:0]   ex_rob [0:NFU-1];
    reg            recovering;

    // ------------------------------------------------------------ fetch
    wire [31:0] if_i0, if_i1;
    imem u_imem (.addr(pc), .instr0(if_i0), .instr1(if_i1));

    function redirects(input [31:0] i);    // predicted-taken control flow
        redirects = (i[31:26] == `OP_J) ||
                    (PREDICT != 0 && i[31:26] >= `OP_BEQ && i[31:26] <= `OP_BGE && i[15]);
    endfunction
    function [31:0] target(input [31:0] i, input [31:0] p);
        target = (i[31:26] == `OP_J) ? {16'd0, i[15:0]} : p + 32'd1 + {{16{i[15]}}, i[15:0]};
    endfunction

    wire if_r0 = redirects(if_i0), if_r1 = redirects(if_i1);
    wire if_h0 = (if_i0[31:26] == `OP_HALT), if_h1 = (if_i1[31:26] == `OP_HALT);
    wire if_v1 = !if_r0 && !if_h0;

    // ------------------------------------------------------------ decode
    wire [1:0]  d_fu0, d_fu1;
    wire [5:0]  d_op0, d_op1, d_s10, d_s11, d_s20, d_s21, d_d0, d_d1;
    wire [31:0] d_imm0, d_imm1;
    wire        d_ui0, d_ui1, d_ld0, d_ld1, d_st0, d_st1, d_br0, d_br1, d_j0, d_j1, d_h0, d_h1;
    wire [2:0]  d_lat0, d_lat1;
    decoder u_dec0 (.instr(fd_i0), .fu(d_fu0), .op(d_op0), .src1(d_s10), .src2(d_s20), .dst(d_d0),
        .imm(d_imm0), .use_imm(d_ui0), .lat(d_lat0), .is_load(d_ld0), .is_store(d_st0),
        .is_branch(d_br0), .is_jump(d_j0), .is_halt(d_h0));
    decoder u_dec1 (.instr(fd_i1), .fu(d_fu1), .op(d_op1), .src1(d_s11), .src2(d_s21), .dst(d_d1),
        .imm(d_imm1), .use_imm(d_ui1), .lat(d_lat1), .is_load(d_ld1), .is_store(d_st1),
        .is_branch(d_br1), .is_jump(d_j1), .is_halt(d_h1));

    wire dep_raw1, dep_raw2, dep_war, dep_waw, dep_struct;
    dep_check u_dep (.valid(fd_v0 && fd_v1),
        .dst0(d_d0), .src1_0(d_s10), .src2_0(d_s20), .fu0(d_fu0),
        .dst1(d_d1), .src1_1(d_s11), .src2_1(d_s21), .fu1(d_fu1),
        .raw1(dep_raw1), .raw2(dep_raw2), .war(dep_war), .waw(dep_waw), .struct_hz(dep_struct));

    // ------------------------------------------------------------ execute
    wire [NFU-1:0]   bus_v;
    wire [RW-1:0]    bus_rob [0:NFU-1];
    wire [31:0]      bus_val [0:NFU-1];
    wire [5:1]       busy    [0:NFU-1];
    wire [31:0]      opa     [0:NFU-1];
    wire [31:0]      opb     [0:NFU-1];
    wire [NUM_ALU-1:0] mispred;
    wire [31:0]      br_next [0:NUM_ALU-1];
    reg              flush;
    reg [RW-1:0]     flush_age;
    reg [31:0]       flush_pc;

    genvar g;
    generate
        for (g = 0; g < NFU; g = g + 1) begin : FU
            assign opa[g] = prf[r_p1[ex_rob[g]]];
            assign opb[g] = prf[r_p2[ex_rob[g]]];
        end
        for (g = 0; g < NUM_ALU; g = g + 1) begin : INT
            wire [31:0] y;
            wire        taken;
            alu u_alu (.op(r_op[ex_rob[g]]), .a(opa[g]),
                       .b(r_uimm[ex_rob[g]] ? r_imm[ex_rob[g]] : opb[g]), .y(y), .taken(taken));
            assign mispred[g] = ex_v[g] && r_br[ex_rob[g]] && (taken != r_pt[ex_rob[g]]);
            assign br_next[g] = r_pc[ex_rob[g]] + 32'd1 + (taken ? r_imm[ex_rob[g]] : 32'd0);
            fu_pipe #(.RW(RW)) u_pipe (.clk(clk), .rst(rst), .in_valid(ex_v[g]),
                .in_lat(r_lat[ex_rob[g]]), .in_rob(ex_rob[g]), .in_val(y),
                .flush(flush), .head(head), .flush_age(flush_age),
                .out_valid(bus_v[g]), .out_rob(bus_rob[g]), .out_val(bus_val[g]), .busy(busy[g]));
        end
    endgenerate

    // FP ALU
    wire [31:0] fadd_y, fmul_y;
    fp_add u_fadd (.a(opa[F_FPU]), .b(opb[F_FPU]), .sub(r_op[ex_rob[F_FPU]] == `OP_FSUB), .y(fadd_y));
    fp_mul u_fmul (.a(opa[F_FPU]), .b(opb[F_FPU]), .y(fmul_y));
    fu_pipe #(.RW(RW)) u_fpipe (.clk(clk), .rst(rst), .in_valid(ex_v[F_FPU]),
        .in_lat(r_lat[ex_rob[F_FPU]]), .in_rob(ex_rob[F_FPU]),
        .in_val(r_op[ex_rob[F_FPU]] == `OP_FMUL ? fmul_y : fadd_y),
        .flush(flush), .head(head), .flush_age(flush_age),
        .out_valid(bus_v[F_FPU]), .out_rob(bus_rob[F_FPU]), .out_val(bus_val[F_FPU]), .busy(busy[F_FPU]));

    // Load/store unit
    wire [31:0] ls_addr = opa[F_LSU] + r_imm[ex_rob[F_LSU]];
    wire [31:0] mem_rdata;
    reg  [31:0] ld_val;
    reg         st_we;
    reg  [31:0] st_waddr, st_wdata;
    dmem u_dmem (.clk(clk), .raddr(ls_addr), .rdata(mem_rdata),
                 .we(st_we), .waddr(st_waddr), .wdata(st_wdata));

    // store-to-load forwarding: youngest older store to the same word wins
    integer fo;
    reg [RW-1:0] fi, ls_age;
    always @* begin
        ld_val = mem_rdata; fi = head;
        ls_age = ex_rob[F_LSU] - head;
        for (fo = 0; fo < ROB_DEPTH; fo = fo + 1) begin
            fi = head + fo;
            if (fo < ls_age && r_valid[fi] && r_store[fi] && (r_saddr[fi][31:2] == ls_addr[31:2]))
                ld_val = r_sdata[fi];
        end
    end
    fu_pipe #(.RW(RW)) u_lpipe (.clk(clk), .rst(rst), .in_valid(ex_v[F_LSU]),
        .in_lat(r_lat[ex_rob[F_LSU]]), .in_rob(ex_rob[F_LSU]), .in_val(ld_val),
        .flush(flush), .head(head), .flush_age(flush_age),
        .out_valid(bus_v[F_LSU]), .out_rob(bus_rob[F_LSU]), .out_val(bus_val[F_LSU]), .busy(busy[F_LSU]));

    // branch resolution: the oldest mispredicted branch of this cycle wins
    integer b;
    reg [RW-1:0] bage;
    always @* begin
        flush = 1'b0; flush_age = 0; flush_pc = 32'd0; bage = 0;
        for (b = 0; b < NUM_ALU; b = b + 1) begin
            bage = ex_rob[b] - head;
            if (mispred[b] && (!flush || bage < flush_age)) begin
                flush = 1'b1; flush_age = bage; flush_pc = br_next[b];
            end
        end
    end

    // ------------------------------------------------------------ commit
    wire [RW-1:0] head1 = head + 1'b1;
    wire c0 = !halted && (count != 0) && r_done[head];
    wire c1 = c0 && (count > 1) && r_done[head1] && !r_halt[head] && !(r_store[head] && r_store[head1]);
    always @* begin
        st_we = 1'b0; st_waddr = 32'd0; st_wdata = 32'd0;
        if (c0 && r_store[head]) begin
            st_we = 1'b1; st_waddr = r_saddr[head]; st_wdata = r_sdata[head];
        end else if (c1 && r_store[head1]) begin
            st_we = 1'b1; st_waddr = r_saddr[head1]; st_wdata = r_sdata[head1];
        end
    end

    // ------------------------------------------------------------ issue (wake-up and select)
    reg            is_v   [0:NFU-1];
    reg [RW-1:0]   is_rob [0:NFU-1];
    reg [2:0]      n_issued;
    reg [2:0]      stall_reason;
    reg            waw_block;              // a WAW hazard held an instruction this cycle
    reg            res_block;              // a ready instruction found its unit busy

    integer o, f, w, k;
    reg [RW-1:0]   e;
    reg [NARCH-1:0] pend;                  // registers with an older unfinished writer
    reg            stop, st_unknown, rdy1, rdy2, got;
    reg [2:0]      why, first_why, max_lat_new;
    reg            order_ok, finishing;

    always @* begin
        for (f = 0; f < NFU; f = f + 1) begin is_v[f] = 1'b0; is_rob[f] = 0; end
        n_issued = 0; pend = 0; stop = 1'b0; st_unknown = 1'b0; w = 0;
        first_why = R_NONE; waw_block = 1'b0; res_block = 1'b0; max_lat_new = 0;
        // defaults for the temporaries (no latches)
        e = head; rdy1 = 1'b0; rdy2 = 1'b0; got = 1'b0; why = R_NONE;
        order_ok = 1'b1; finishing = 1'b0;
        for (o = 0; o < ROB_DEPTH; o = o + 1) begin
            e = head + o;
            if (o < count && !r_done[e] && !stop) begin
                if (!r_iss[e]) begin
                    if (POLICY == 2 && w >= WINDOW) stop = 1'b1;
                    else begin
                        w = w + 1;
                        // wake-up: register ready, or produced on a result bus now
                        rdy1 = prdy[r_p1[e]];
                        rdy2 = prdy[r_p2[e]];
                        for (f = 0; f < NFU; f = f + 1) begin
                            if (bus_v[f] && r_pd[bus_rob[f]] == r_p1[e]) rdy1 = 1'b1;
                            if (bus_v[f] && r_pd[bus_rob[f]] == r_p2[e]) rdy2 = 1'b1;
                        end
                        why = R_NONE;
                        got = 1'b0;
                        if (!(rdy1 && rdy2) || (r_load[e] && st_unknown)) why = R_DATA;
                        else if (POLICY != 2 && r_ad[e] != 0 && pend[r_ad[e]]) begin
                            why = R_WAW; waw_block = 1'b1;
                        end else begin
                            // policy A: nothing older may finish after this one
                            order_ok = 1'b1;
                            if (POLICY == 0) begin
                                if (max_lat_new > r_lat[e]) order_ok = 1'b0;
                                for (f = 0; f < NFU; f = f + 1) begin
                                    for (k = 1; k <= 3; k = k + 1)
                                        if (busy[f][k] && k > r_lat[e] + 1) order_ok = 1'b0;
                                    if (ex_v[f] && r_lat[ex_rob[f]] > r_lat[e] + 1) order_ok = 1'b0;
                                end
                            end
                            // select a free unit whose result bus is free in L cycles
                            for (f = 0; f < NFU; f = f + 1) begin
                                if (!got && !is_v[f] && n_issued < ISSUE_W &&
                                    ((r_fu[e] == `FU_ALU && f < NUM_ALU) ||
                                     (r_fu[e] == `FU_FPU && f == F_FPU) ||
                                     (r_fu[e] == `FU_LSU && f == F_LSU)) &&
                                    !(r_lat[e] < 3'd3 && busy[f][r_lat[e] + 1]) &&
                                    !(ex_v[f] && r_lat[ex_rob[f]] == r_lat[e] + 1)) begin
                                    if (order_ok) begin
                                        got = 1'b1; is_v[f] = 1'b1; is_rob[f] = e;
                                        n_issued = n_issued + 1'b1;
                                        if (r_lat[e] > max_lat_new) max_lat_new = r_lat[e];
                                    end
                                end
                            end
                            if (!got) why = order_ok ? R_RES : R_ORDER;
                            if (!got && order_ok && n_issued < ISSUE_W) res_block = 1'b1;
                        end
                        if (!got) begin
                            if (first_why == R_NONE) first_why = why;
                            if (POLICY != 2) stop = 1'b1;          // in-order issue
                        end
                    end
                end
                // an operation on a result bus now no longer blocks younger ones
                finishing = 1'b0;
                for (f = 0; f < NFU; f = f + 1)
                    if (bus_v[f] && bus_rob[f] == e) finishing = 1'b1;
                if (!finishing) begin
                    if (r_ad[e] != 0) pend[r_ad[e]] = 1'b1;
                    if (r_store[e]) st_unknown = 1'b1;
                end
            end
        end
        if (flush) begin
            for (f = 0; f < NFU; f = f + 1) is_v[f] = 1'b0;
            n_issued = 0;
        end
        if (n_issued != 0) stall_reason = R_NONE;
        else if (flush) stall_reason = R_BRANCH;
        else if (first_why != R_NONE) stall_reason = first_why;
        else if (recovering) stall_reason = R_BRANCH;
        else stall_reason = R_FETCH;
    end

    // ------------------------------------------------------------ rename / dispatch
    reg [NPHYS-1:0] used;
    reg [PW-1:0]    free0, free1;
    reg             fnd0, fnd1;
    integer a, i, p;
    always @* begin                         // free list as a bit vector
        used = 0;
        used[0] = 1'b1;
        for (a = 0; a < NARCH; a = a + 1) used[rrat[a]] = 1'b1;
        for (i = 0; i < ROB_DEPTH; i = i + 1) if (r_valid[i]) used[r_pd[i]] = 1'b1;
        free0 = 0; free1 = 0; fnd0 = 1'b0; fnd1 = 1'b0;
        for (p = 1; p < NPHYS; p = p + 1) begin
            if (!used[p]) begin
                if (!fnd0) begin free0 = p; fnd0 = 1'b1; end
                else if (!fnd1) begin free1 = p; fnd1 = 1'b1; end
            end
        end
    end

    wire disp0 = fd_v0 && !flush && !halted && (count < ROB_DEPTH);
    wire disp1 = disp0 && fd_v1 && (count < ROB_DEPTH - 1);

    wire [PW-1:0] new0 = (d_d0 != 0) ? free0 : {PW{1'b0}};
    wire [PW-1:0] new1 = (d_d1 != 0) ? ((d_d0 != 0) ? free1 : free0) : {PW{1'b0}};
    wire [PW-1:0] ps10 = rat[d_s10], ps20 = rat[d_s20];
    wire [PW-1:0] ps11 = dep_raw1 ? new0 : rat[d_s11];
    wire [PW-1:0] ps21 = dep_raw2 ? new0 : rat[d_s21];
    wire [RW-1:0] tail1 = tail + 1'b1;

    wire fetch_go = !fetch_stop && !halted &&
                    ((!fd_v0) || (disp0 && (!fd_v1 || disp1)));

    wire [1:0] n_commit = {1'b0, c0} + {1'b0, c1};
    wire [1:0] n_disp   = {1'b0, disp0} + {1'b0, disp1};

    // ------------------------------------------------------------ sequential update
    integer s, t;
    reg [RW-1:0] ri;
    reg [PW-1:0] nrat [0:NARCH-1];

    task enter(input [RW-1:0] idx, input [31:0] ipc, input [1:0] fu, input [5:0] op,
               input [2:0] lat, input [31:0] imm, input uimm, input ld, input st, input br,
               input hlt, input pt, input [PW-1:0] p1, input [PW-1:0] p2,
               input [PW-1:0] pd, input [5:0] ad);
        begin
            r_valid[idx] <= 1'b1;
            r_iss[idx]   <= (fu == `FU_NONE);
            r_done[idx]  <= (fu == `FU_NONE);
            r_pc[idx] <= ipc; r_fu[idx] <= fu; r_op[idx] <= op; r_lat[idx] <= lat;
            r_imm[idx] <= imm; r_uimm[idx] <= uimm; r_load[idx] <= ld; r_store[idx] <= st;
            r_br[idx] <= br; r_halt[idx] <= hlt; r_pt[idx] <= pt;
            r_p1[idx] <= p1; r_p2[idx] <= p2; r_pd[idx] <= pd; r_ad[idx] <= ad;
            if (pd != 0) prdy[pd] <= 1'b0;
        end
    endtask

    always @(posedge clk) begin
        if (rst) begin
            pc <= 0; fetch_stop <= 0; fd_v0 <= 0; fd_v1 <= 0; halted <= 0;
            head <= 0; tail <= 0; count <= 0; recovering <= 0;
            for (s = 0; s < NARCH; s = s + 1) begin rat[s] <= s; rrat[s] <= s; end
            for (s = 0; s < NPHYS; s = s + 1) begin prf[s] <= 0; prdy[s] <= 1'b1; end
            for (s = 0; s < ROB_DEPTH; s = s + 1) begin
                r_valid[s] <= 0; r_iss[s] <= 0; r_done[s] <= 0; r_store[s] <= 0;
                r_pd[s] <= 0; r_p1[s] <= 0; r_p2[s] <= 0; r_lat[s] <= 1; r_br[s] <= 0;
                r_op[s] <= 0; r_imm[s] <= 0; r_uimm[s] <= 0; r_pc[s] <= 0; r_pt[s] <= 0;
                r_saddr[s] <= 0; r_sdata[s] <= 0;
            end
            for (s = 0; s < NFU; s = s + 1) begin ex_v[s] <= 0; ex_rob[s] <= 0; end
        end else begin
            // issue
            for (s = 0; s < NFU; s = s + 1) begin
                ex_v[s] <= is_v[s];
                if (is_v[s]) begin ex_rob[s] <= is_rob[s]; r_iss[is_rob[s]] <= 1'b1; end
            end
            // stores record address and data during execute
            if (ex_v[F_LSU] && r_store[ex_rob[F_LSU]]) begin
                r_saddr[ex_rob[F_LSU]] <= ls_addr;
                r_sdata[ex_rob[F_LSU]] <= opb[F_LSU];
            end
            // write-back
            for (s = 0; s < NFU; s = s + 1) begin
                if (bus_v[s]) begin
                    r_done[bus_rob[s]] <= 1'b1;
                    if (r_pd[bus_rob[s]] != 0) begin
                        prf[r_pd[bus_rob[s]]]  <= bus_val[s];
                        prdy[r_pd[bus_rob[s]]] <= 1'b1;
                    end
                end
            end
            // commit
            if (c0) begin
                r_valid[head] <= 1'b0;
                if (r_ad[head] != 0) rrat[r_ad[head]] <= r_pd[head];
                if (r_halt[head]) halted <= 1'b1;
            end
            if (c1) begin
                r_valid[head1] <= 1'b0;
                if (r_ad[head1] != 0) rrat[r_ad[head1]] <= r_pd[head1];
                if (r_halt[head1]) halted <= 1'b1;
            end
            head <= head + n_commit;

            if (flush) begin
                // misprediction recovery: squash younger entries, rebuild the RAT
                for (s = 0; s < NARCH; s = s + 1) nrat[s] = rrat[s];
                for (t = 0; t < ROB_DEPTH; t = t + 1) begin
                    ri = head + t;
                    if (t <= flush_age) begin
                        if (r_ad[ri] != 0) nrat[r_ad[ri]] = r_pd[ri];
                    end else if (t < count) begin
                        r_valid[ri] <= 1'b0;
                    end
                end
                for (s = 0; s < NARCH; s = s + 1) rat[s] <= nrat[s];
                tail  <= head + flush_age + 1'b1;
                count <= flush_age + 1'b1 - n_commit;
                pc <= flush_pc; fd_v0 <= 0; fd_v1 <= 0; fetch_stop <= 0;
                recovering <= 1'b1;
            end else begin
                if (n_issued != 0) recovering <= 1'b0;
                // rename and dispatch
                if (disp0) begin
                    enter(tail, fd_pc0, d_fu0, d_op0, d_lat0, d_imm0, d_ui0, d_ld0, d_st0, d_br0,
                          d_h0, fd_pt0, ps10, ps20, new0, d_d0);
                    if (d_d0 != 0) rat[d_d0] <= new0;
                end
                if (disp1) begin
                    enter(tail1, fd_pc1, d_fu1, d_op1, d_lat1, d_imm1, d_ui1, d_ld1, d_st1, d_br1,
                          d_h1, fd_pt1, ps11, ps21, new1, d_d1);
                    if (d_d1 != 0) rat[d_d1] <= new1;       // later write wins (WAW)
                end
                tail  <= tail + n_disp;
                count <= count + n_disp - n_commit;
                // fetch
                if (fetch_go) begin
                    fd_v0 <= 1'b1; fd_i0 <= if_i0; fd_pc0 <= pc; fd_pt0 <= if_r0;
                    fd_v1 <= if_v1; fd_i1 <= if_i1; fd_pc1 <= pc + 1; fd_pt1 <= if_r1;
                    if (if_r0)      pc <= target(if_i0, pc);
                    else if (if_h0) fetch_stop <= 1'b1;
                    else if (if_r1) pc <= target(if_i1, pc + 1);
                    else begin
                        pc <= pc + 2;
                        if (if_h1) fetch_stop <= 1'b1;
                    end
                end else if (disp0 && fd_v1 && !disp1) begin
                    fd_i0 <= fd_i1; fd_pc0 <= fd_pc1; fd_pt0 <= fd_pt1; fd_v1 <= 1'b0;
                end else if (disp0) begin
                    fd_v0 <= 1'b0; fd_v1 <= 1'b0;
                end
            end
        end
    end
endmodule
