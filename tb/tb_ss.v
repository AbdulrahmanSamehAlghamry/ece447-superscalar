`timescale 1ns/1ps
// Self-checking testbench for the superscalar core.
// Plusargs: +prog= +data= +expreg= +expmem= +trace +vcd=<file>
module tb_ss;
    parameter POLICY = 2, NUM_ALU = 2, ISSUE_W = 2, ROB_DEPTH = 16, WINDOW = 8, PREDICT = 1;
    reg clk = 0, rst = 1;
    wire halted;
    always #5 clk = ~clk;
    core_ss #(.POLICY(POLICY), .NUM_ALU(NUM_ALU), .ISSUE_W(ISSUE_W), .ROB_DEPTH(ROB_DEPTH),
              .WINDOW(WINDOW), .PREDICT(PREDICT)) dut (.clk(clk), .rst(rst), .halted(halted));

    reg [1023:0] prog, data, expreg, expmem, vcd;
    reg [31:0] xr [0:47];
    reg [31:0] xm [0:1023];
    integer vcd_on = 0, cycles = 0, insts = 0, errors = 0, trace = 0, i;
    integer st [0:6];
    integer hist [0:4];
    integer u_alu = 0, u_fpu = 0, u_lsu = 0, flushes = 0, g_raw = 0, g_war = 0, g_waw = 0,
            g_struct = 0, waw_cyc = 0, res_cyc = 0, robfull = 0;

    // array words have to be named one by one to appear in the waveform
    genvar g;
    generate for (g = 0; g < NUM_ALU + 2; g = g + 1) begin : WAVE
        initial begin
            #1;
            if ($test$plusargs("vcd")) $dumpvars(0, dut.ex_v[g], dut.ex_rob[g], dut.is_v[g], dut.is_rob[g]);
        end
    end endgenerate

    initial begin
        for (i = 0; i < 7; i = i + 1) st[i] = 0;
        for (i = 0; i < 5; i = i + 1) hist[i] = 0;
        if (!$value$plusargs("prog=%s", prog)) begin $display("missing +prog"); $finish; end
        trace = $test$plusargs("trace");
        vcd_on = $value$plusargs("vcd=%s", vcd);
        if (vcd_on) $dumpfile(vcd);
        #1;
        $readmemh(prog, dut.u_imem.mem);
        if ($value$plusargs("data=%s", data)) $readmemh(data, dut.u_dmem.mem);
        if (vcd_on) $dumpvars(0, tb_ss);
        repeat (2) @(posedge clk);
        @(negedge clk) rst = 0;
    end

    // sample in the middle of each cycle, when combinational logic is stable
    always @(negedge clk) if (!rst && !halted) begin
        cycles = cycles + 1;
        hist[dut.n_issued] = hist[dut.n_issued] + 1;
        st[dut.stall_reason] = st[dut.stall_reason] + 1;
        if (dut.waw_block) waw_cyc = waw_cyc + 1;
        if (dut.res_block) res_cyc = res_cyc + 1;
        if (dut.count == ROB_DEPTH) robfull = robfull + 1;
        for (i = 0; i < NUM_ALU; i = i + 1) if (dut.is_v[i]) u_alu = u_alu + 1;
        if (dut.is_v[NUM_ALU]) u_fpu = u_fpu + 1;
        if (dut.is_v[NUM_ALU+1]) u_lsu = u_lsu + 1;
        if (dut.flush) flushes = flushes + 1;
        if (dut.disp1) begin
            if (dut.dep_raw1 || dut.dep_raw2) g_raw = g_raw + 1;
            if (dut.dep_war) g_war = g_war + 1;
            if (dut.dep_waw) g_waw = g_waw + 1;
            if (dut.dep_struct) g_struct = g_struct + 1;
        end
        insts = insts + dut.n_commit;
        if (trace) begin
            if (dut.disp0) $display("T %0d D %0d %0d", cycles, dut.fd_pc0, dut.tail);
            if (dut.disp1) $display("T %0d D %0d %0d", cycles, dut.fd_pc1, dut.tail1);
            for (i = 0; i < NUM_ALU + 2; i = i + 1) begin
                if (dut.is_v[i]) $display("T %0d I %0d %0d %0d", cycles, dut.r_pc[dut.is_rob[i]], dut.is_rob[i], i);
                if (dut.bus_v[i]) $display("T %0d W %0d %0d %0d", cycles, dut.r_pc[dut.bus_rob[i]], dut.bus_rob[i], i);
            end
            if (dut.c0) $display("T %0d C %0d %0d", cycles, dut.r_pc[dut.head], dut.head);
            if (dut.c1) $display("T %0d C %0d %0d", cycles, dut.r_pc[dut.head1], dut.head1);
            if (dut.flush) $display("T %0d F %0d 0", cycles, dut.flush_pc);
        end
    end

    always @(posedge clk) if (!rst) begin
        if (halted) begin
            if ($value$plusargs("expreg=%s", expreg)) begin
                $readmemh(expreg, xr);
                for (i = 1; i < 48; i = i + 1)
                    if (dut.prf[dut.rrat[i]] !== xr[i]) begin
                        errors = errors + 1;
                        $display("MISMATCH reg %0d got %h expected %h", i, dut.prf[dut.rrat[i]], xr[i]);
                    end
            end
            if ($value$plusargs("expmem=%s", expmem)) begin
                $readmemh(expmem, xm);
                for (i = 0; i < 1024; i = i + 1)
                    if (dut.u_dmem.mem[i] !== xm[i]) begin
                        errors = errors + 1;
                        if (errors < 20) $display("MISMATCH mem %0d got %h expected %h", i, dut.u_dmem.mem[i], xm[i]);
                    end
            end
            $display("STATS cycles=%0d insts=%0d errors=%0d issue0=%0d issue1=%0d issue2=%0d st_data=%0d st_waw=%0d st_res=%0d st_order=%0d st_branch=%0d st_fetch=%0d waw_cycles=%0d alu_ops=%0d fpu_ops=%0d lsu_ops=%0d flushes=%0d grp_raw=%0d grp_war=%0d grp_waw=%0d grp_struct=%0d rob_full=%0d res_cycles=%0d",
                cycles, insts, errors, hist[0], hist[1], hist[2]+hist[3]+hist[4], st[1], st[2], st[3], st[4], st[5], st[6],
                waw_cyc, u_alu, u_fpu, u_lsu, flushes, g_raw, g_war, g_waw, g_struct, robfull, res_cyc);
            $finish;
        end
        if (cycles > 200000) begin $display("TIMEOUT"); $finish; end
    end
endmodule
