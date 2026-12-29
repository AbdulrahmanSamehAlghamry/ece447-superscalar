// Behavioural instruction memory: two consecutive words per cycle.
module imem #(parameter WORDS = 1024) (
    input  [31:0] addr,          // word address
    output [31:0] instr0,
    output [31:0] instr1
);
    reg [31:0] mem [0:WORDS-1];
    integer i;
    initial for (i = 0; i < WORDS; i = i + 1) mem[i] = 32'hFC000000;   // HALT
    assign instr0 = mem[addr % WORDS];
    assign instr1 = mem[(addr + 32'd1) % WORDS];
endmodule

// Behavioural data memory: asynchronous read, synchronous write.
// Byte addresses, word accesses only (the two low bits are ignored).
module dmem #(parameter WORDS = 1024) (
    input         clk,
    input  [31:0] raddr,
    output [31:0] rdata,
    input         we,
    input  [31:0] waddr,
    input  [31:0] wdata
);
    reg [31:0] mem [0:WORDS-1];
    integer i;
    initial for (i = 0; i < WORDS; i = i + 1) mem[i] = 32'd0;
    assign rdata = mem[(raddr >> 2) % WORDS];
    always @(posedge clk) if (we) mem[(waddr >> 2) % WORDS] <= wdata;
endmodule
