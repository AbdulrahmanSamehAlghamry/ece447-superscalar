// Latency pipeline of one functional unit. An operation entering with latency
// L drives the result bus L-1 cycles later. stage[k] drives it in k-1 cycles.
// One result bus per unit; the issue logic guarantees there is no collision.
module fu_pipe #(parameter RW = 4) (
    input               clk,
    input               rst,
    input               in_valid,
    input      [2:0]    in_lat,
    input      [RW-1:0] in_rob,
    input      [31:0]   in_val,
    // squash of wrong-path operations
    input               flush,
    input      [RW-1:0] head,
    input      [RW-1:0] flush_age,
    output              out_valid,
    output     [RW-1:0] out_rob,
    output     [31:0]   out_val,
    output     [5:1]    busy        // busy[k]: stage k is occupied
);
    reg          v   [1:3];
    reg [RW-1:0] rob [1:3];
    reg [31:0]   val [1:3];

    function squash(input [RW-1:0] r, input fl, input [RW-1:0] h, input [RW-1:0] fa);
        reg [RW-1:0] age;
        begin age = r - h; squash = fl && (age > fa); end
    endfunction

    wire direct = in_valid && (in_lat == 3'd1) && !squash(in_rob, flush, head, flush_age);
    wire held   = v[1] && !squash(rob[1], flush, head, flush_age);
    assign out_valid = direct || held;
    assign out_rob   = v[1] ? rob[1] : in_rob;
    assign out_val   = v[1] ? val[1] : in_val;
    assign busy      = {2'b00, v[3], v[2], v[1]};

    integer k;
    always @(posedge clk) begin
        for (k = 1; k <= 3; k = k + 1) begin
            if (rst) v[k] <= 1'b0;
            else if (in_valid && (in_lat == k + 1) && !squash(in_rob, flush, head, flush_age)) begin
                v[k] <= 1'b1; rob[k] <= in_rob; val[k] <= in_val;
            end else if (k < 3) begin
                v[k]   <= v[k+1] && !squash(rob[k+1], flush, head, flush_age);
                rob[k] <= rob[k+1];
                val[k] <= val[k+1];
            end else v[k] <= 1'b0;
        end
    end
endmodule
