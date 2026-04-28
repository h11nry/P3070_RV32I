import rv32i_pkg::*;

module regfile (
    input  logic clk,
    input  logic rst_n,
    input  logic [4:0] raddr1,
    output logic [XLEN-1:0] rdata1,
    input  logic [4:0] raddr2,
    output logic [XLEN-1:0] rdata2,
    input  logic we,
    input  logic [4:0] waddr,
    input  logic [XLEN-1:0] wdata,
    output logic [XLEN-1:0] x0_out,
    output logic [XLEN-1:0] x1_out,
    output logic [XLEN-1:0] x2_out,
    output logic [XLEN-1:0] x3_out,
    output logic [XLEN-1:0] x4_out,
    output logic [XLEN-1:0] x5_out,
    output logic [XLEN-1:0] x6_out,
    output logic [XLEN-1:0] x7_out
);
    logic [XLEN-1:0] regs [0:REG_COUNT-1];
    integer i;

    assign rdata1 = (raddr1 == 5'd0) ? 32'h00000000 : regs[raddr1];
    assign rdata2 = (raddr2 == 5'd0) ? 32'h00000000 : regs[raddr2];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < REG_COUNT; i = i + 1) begin
                regs[i] <= 32'h00000000;
            end
        end else if (we && (waddr != 5'd0)) begin
            regs[waddr] <= wdata;
            $display("[REGFILE] Write x%0d = %08h at time %0t", waddr, wdata, $time);
        end
    end

    assign x0_out = 32'h00000000;
    assign x1_out = regs[1];
    assign x2_out = regs[2];
    assign x3_out = regs[3];
    assign x4_out = regs[4];
    assign x5_out = regs[5];
    assign x6_out = regs[6];
    assign x7_out = regs[7];
endmodule
