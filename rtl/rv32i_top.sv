import rv32i_pkg::*;

module rv32i_top (
    input  logic clk,
    input  logic rst_n,
    output logic [ADDR_WIDTH-1:0] mem_addr,
    output logic [DATA_WIDTH-1:0] mem_dout,
    input  logic [DATA_WIDTH-1:0] mem_din,
    output logic mem_we,
    output logic mem_en,
    output logic [3:0] mem_wstrb,
    output logic [DATA_WIDTH-1:0] debug_pc,
    output logic [DATA_WIDTH-1:0] debug_x0,
    output logic [DATA_WIDTH-1:0] debug_x1,
    output logic [DATA_WIDTH-1:0] debug_x2,
    output logic [DATA_WIDTH-1:0] debug_x3,
    output logic [2:0] debug_state,
    output logic debug_halt,
    output logic debug_illegal,
    output logic debug_misaligned
);
    logic [DATA_WIDTH-1:0] instruction;
    logic [DATA_WIDTH-1:0] immediate;
    logic [DATA_WIDTH-1:0] datapath_mem_addr;
    logic [DATA_WIDTH-1:0] mem_write_data;
    logic [3:0] datapath_mem_wstrb;
    logic mem_read;
    logic mem_write;
    logic mem_read_fetch;
    logic trap_misaligned;
    logic [DATA_WIDTH-1:0] pc;
    logic [DATA_WIDTH-1:0] alu_a;
    logic [DATA_WIDTH-1:0] alu_b;
    logic [DATA_WIDTH-1:0] alu_result;
    logic [DATA_WIDTH-1:0] writeback_data;
    logic [DATA_WIDTH-1:0] x0;
    logic [DATA_WIDTH-1:0] x1;
    logic [DATA_WIDTH-1:0] x2;
    logic [DATA_WIDTH-1:0] x3;
    logic [DATA_WIDTH-1:0] x4;
    logic [DATA_WIDTH-1:0] x5;
    logic [DATA_WIDTH-1:0] x6;
    logic [DATA_WIDTH-1:0] x7;
    control_signals_t ctrl;

    controlpath controlpath_inst (
        .clk(clk),
        .rst_n(rst_n),
        .instruction(instruction),
        .trap_misaligned(trap_misaligned),
        .ctrl(ctrl),
        .immediate(immediate),
        .mem_read_fetch(mem_read_fetch),
        .current_state(debug_state)
    );

    datapath datapath_inst (
        .clk(clk),
        .rst_n(rst_n),
        .ctrl(ctrl),
        .instruction(instruction),
        .immediate(immediate),
        .mem_read_data(mem_din),
        .mem_write_data(mem_write_data),
        .mem_addr(datapath_mem_addr),
        .mem_wstrb(datapath_mem_wstrb),
        .mem_read(mem_read),
        .mem_write(mem_write),
        .trap_misaligned(trap_misaligned),
        .pc_out(pc),
        .alu_a(alu_a),
        .alu_b(alu_b),
        .alu_result(alu_result),
        .writeback_data(writeback_data),
        .x0_out(x0),
        .x1_out(x1),
        .x2_out(x2),
        .x3_out(x3),
        .x4_out(x4),
        .x5_out(x5),
        .x6_out(x6),
        .x7_out(x7)
    );

    assign mem_en = mem_read_fetch || mem_read || mem_write;
    assign mem_we = mem_write;
    assign mem_dout = mem_write_data;
    assign mem_wstrb = mem_write ? datapath_mem_wstrb : 4'b0000;

    always_comb begin
        if (mem_read_fetch) begin
            mem_addr = pc;
        end else begin
            mem_addr = datapath_mem_addr;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            instruction <= 32'h00000013; // addi x0, x0, 0
        end else if (mem_read_fetch) begin
            instruction <= mem_din;
            $display("[TOP] Fetch PC=%08h instruction=%08h", pc, mem_din);
        end
    end

    assign debug_pc = pc;
    assign debug_x0 = x0;
    assign debug_x1 = x1;
    assign debug_x2 = x2;
    assign debug_x3 = x3;
    assign debug_halt = ctrl.halt;
    assign debug_illegal = ctrl.illegal;
    assign debug_misaligned = trap_misaligned;
endmodule
