`timescale 1ns/1ps
// Self-checking testbench for the scalar baseline.
module tb_scalar;
    parameter PREDICT = 1;
    reg clk = 0, rst = 1;
    wire halted;
    always #5 clk = ~clk;
    core_scalar #(.PREDICT(PREDICT)) dut (.clk(clk), .rst(rst), .halted(halted));

    reg [1023:0] prog, data, expreg, expmem, vcd;
    reg [31:0] xr [0:47];
    reg [31:0] xm [0:1023];
    integer cycles = 0, insts = 0, errors = 0, i, s_data = 0, s_multi = 0, s_br = 0;

    initial begin
        if (!$value$plusargs("prog=%s", prog)) begin $display("missing +prog"); $finish; end
        #1;
        $readmemh(prog, dut.u_imem.mem);
        if ($value$plusargs("data=%s", data)) $readmemh(data, dut.u_dmem.mem);
        if ($value$plusargs("vcd=%s", vcd)) begin $dumpfile(vcd); $dumpvars(0, tb_scalar); end
        repeat (2) @(posedge clk);
        @(negedge clk) rst = 0;
    end

    always @(negedge clk) if (!rst && !halted) begin
        cycles = cycles + 1;
        if (dut.w_v) insts = insts + 1;
        if (dut.ex_busy) s_multi = s_multi + 1;
        else if (dut.ex_flush) s_br = s_br + 1;
        else if (dut.load_use) s_data = s_data + 1;
    end

    always @(posedge clk) if (!rst) begin
        if (halted) begin
            if ($value$plusargs("expreg=%s", expreg)) begin
                $readmemh(expreg, xr);
                for (i = 1; i < 48; i = i + 1)
                    if (dut.regs[i] !== xr[i]) begin
                        errors = errors + 1;
                        $display("MISMATCH reg %0d got %h expected %h", i, dut.regs[i], xr[i]);
                    end
            end
            if ($value$plusargs("expmem=%s", expmem)) begin
                $readmemh(expmem, xm);
                for (i = 0; i < 1024; i = i + 1)
                    if (dut.u_dmem.mem[i] !== xm[i]) errors = errors + 1;
            end
            $display("STATS cycles=%0d insts=%0d errors=%0d st_data=%0d st_multi=%0d st_branch=%0d",
                     cycles, insts, errors, s_data, s_multi, 2 * s_br);
            $finish;
        end
        if (cycles > 500000) begin $display("TIMEOUT"); $finish; end
    end
endmodule
