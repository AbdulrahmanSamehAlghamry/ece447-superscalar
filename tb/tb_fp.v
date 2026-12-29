`timescale 1ns/1ps
// Unit test of the FP adder and multiplier against reference vectors.
module tb_fp;
    reg [31:0] a, b, ea, es, em;
    wire [31:0] ya, ys, ym;
    reg [1023:0] vec;
    integer fd, n = 0, err = 0;
    fp_add u0 (.a(a), .b(b), .sub(1'b0), .y(ya));
    fp_add u1 (.a(a), .b(b), .sub(1'b1), .y(ys));
    fp_mul u2 (.a(a), .b(b), .y(ym));
    initial begin
        if (!$value$plusargs("vec=%s", vec)) $finish;
        fd = $fopen(vec, "r");
        while ($fscanf(fd, "%h %h %h %h %h\n", a, b, ea, es, em) == 5) begin
            #1 n = n + 1;
            if (ya !== ea || ys !== es || ym !== em) begin
                err = err + 1;
                if (err < 10) $display("FAIL a=%h b=%h add %h/%h sub %h/%h mul %h/%h", a, b, ya, ea, ys, es, ym, em);
            end
        end
        $display("FPTEST vectors=%0d errors=%0d", n, err);
        $finish(0);
    end
endmodule
