import rv32i_pkg::*;

module tb_rv32i;
    logic clk;
    logic rst_n;
    logic [ADDR_WIDTH-1:0] mem_addr;
    logic [DATA_WIDTH-1:0] mem_dout;
    logic [DATA_WIDTH-1:0] mem_din;
    logic mem_we;
    logic mem_en;
    logic [3:0] mem_wstrb;
    logic [DATA_WIDTH-1:0] debug_pc;
    logic [DATA_WIDTH-1:0] debug_x0;
    logic [DATA_WIDTH-1:0] debug_x1;
    logic [DATA_WIDTH-1:0] debug_x2;
    logic [DATA_WIDTH-1:0] debug_x3;
    logic [2:0] debug_state;
    logic debug_halt;
    logic debug_illegal;
    logic debug_misaligned;

    logic [7:0] memory [0:MEM_SIZE_BYTES-1];
    logic [DATA_WIDTH-1:0] mem_din_comb;
    logic [ADDR_WIDTH-1:0] word_addr;
    reg [8*256-1:0] hex_file;
    int max_cycles;
    int verbose;
    bit expect_en;
    logic [31:0] expect_x1;
    logic [31:0] expect_x2;
    logic [31:0] expect_x3;

    rv32i_top dut (
        .clk(clk),
        .rst_n(rst_n),
        .mem_addr(mem_addr),
        .mem_dout(mem_dout),
        .mem_din(mem_din),
        .mem_we(mem_we),
        .mem_en(mem_en),
        .mem_wstrb(mem_wstrb),
        .debug_pc(debug_pc),
        .debug_x0(debug_x0),
        .debug_x1(debug_x1),
        .debug_x2(debug_x2),
        .debug_x3(debug_x3),
        .debug_state(debug_state),
        .debug_halt(debug_halt),
        .debug_illegal(debug_illegal),
        .debug_misaligned(debug_misaligned)
    );

    assign word_addr = {mem_addr[ADDR_WIDTH-1:2], 2'b00};
    assign mem_din = mem_din_comb;

    always_comb begin
        mem_din_comb = 32'h00000000;
        if ((word_addr + 32'd3) < MEM_SIZE_BYTES) begin
            mem_din_comb = {memory[word_addr + 32'd3],
                            memory[word_addr + 32'd2],
                            memory[word_addr + 32'd1],
                            memory[word_addr]};
        end
    end

    always_ff @(posedge clk) begin
        if (mem_en && mem_we) begin
            if ((word_addr + 32'd3) < MEM_SIZE_BYTES) begin
                if (mem_wstrb[0]) memory[word_addr]        <= mem_dout[7:0];
                if (mem_wstrb[1]) memory[word_addr + 32'd1] <= mem_dout[15:8];
                if (mem_wstrb[2]) memory[word_addr + 32'd2] <= mem_dout[23:16];
                if (mem_wstrb[3]) memory[word_addr + 32'd3] <= mem_dout[31:24];
                $display("[TB] Memory write: addr=%08h wstrb=%b data=%08h",
                         mem_addr, mem_wstrb, mem_dout);
            end
        end
    end

    initial begin
        clk = 1'b0;
        forever #10 clk = ~clk;
    end

    initial begin
        integer i;
        integer cyc;
        integer arg_ok;

        $display("========================================");
        $display("=== RV32I_P3070 Simulation Starting ===");
        $display("========================================\n");

        hex_file = "../../asm/smoke_test.hex";
        max_cycles = 80;
        verbose = 1;
        expect_en = 1'b1;
        expect_x1 = 32'h00000010;
        expect_x2 = 32'h0000003a;
        expect_x3 = 32'h00000000;

        arg_ok = $value$plusargs("HEX=%s", hex_file);
        arg_ok = $value$plusargs("MAX_CYCLES=%d", max_cycles);
        arg_ok = $value$plusargs("VERBOSE=%d", verbose);
        arg_ok = $value$plusargs("EXPECT=%d", expect_en);
        arg_ok = $value$plusargs("EXPECT_X1=%h", expect_x1);
        arg_ok = $value$plusargs("EXPECT_X2=%h", expect_x2);
        arg_ok = $value$plusargs("EXPECT_X3=%h", expect_x3);

        for (i = 0; i < MEM_SIZE_BYTES; i = i + 1) begin
            memory[i] = 8'h00;
        end

        $display("Loading HEX bytes: %s", hex_file);
        $readmemh(hex_file, memory);

        $display("=== Memory Content (first 16 bytes) ===");
        for (i = 0; i < 16; i = i + 1) begin
            $display("  mem[%04h] = %02h", i, memory[i]);
        end

        rst_n = 1'b0;
        #40 rst_n = 1'b1;
        $display("\n=== Reset released at time %0t ===\n", $time);

        for (cyc = 0; cyc < max_cycles; cyc = cyc + 1) begin
            @(posedge clk);
        end

        $display("\n========================================");
        $display("=== Final Results ===");
        $display("========================================");
        $display("x0 = %08h", debug_x0);
        $display("x1 = %08h (%0d)", debug_x1, debug_x1);
        $display("x2 = %08h (%0d)", debug_x2, debug_x2);
        $display("x3 = %08h (%0d)", debug_x3, debug_x3);
        $display("PC = %08h", debug_pc);
        $display("State = %0d", debug_state);
        $display("Halt = %0d Illegal = %0d Misaligned = %0d",
                 debug_halt, debug_illegal, debug_misaligned);

        $display("\n=== Test Result ===");
        if (expect_en) begin
            if (debug_x1 == expect_x1 && debug_x2 == expect_x2 && debug_x3 == expect_x3 &&
                debug_x0 == 32'h00000000 && debug_halt && !debug_illegal && !debug_misaligned) begin
                $display("PASS");
            end else begin
                $display("FAIL");
                $display("  Expected: x1=%08h, x2=%08h, x3=%08h, halt=1 illegal=0 misaligned=0",
                         expect_x1, expect_x2, expect_x3);
                $display("  Got:      x1=%08h, x2=%08h, x3=%08h, halt=%0d illegal=%0d misaligned=%0d",
                         debug_x1, debug_x2, debug_x3, debug_halt, debug_illegal, debug_misaligned);
            end
        end else begin
            $display("No expectation check (set +EXPECT=1 to enable)");
        end

        $finish;
    end

    always @(posedge clk) begin
        if (verbose != 0) begin
            $display("----------------------------------------");
            $display("[%0t] PC=%08h | State=%0d | x1=%08h x2=%08h x3=%08h halt=%0d",
                     $time, debug_pc, debug_state, debug_x1, debug_x2, debug_x3, debug_halt);
        end
    end

    initial begin
        $dumpfile("rv32i_waveform.vcd");
        $dumpvars(0, tb_rv32i);
    end
endmodule
