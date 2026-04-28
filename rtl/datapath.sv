import rv32i_pkg::*;

module datapath (
    input  logic clk,
    input  logic rst_n,
    input  control_signals_t ctrl,
    input  logic [XLEN-1:0] instruction,
    input  logic [XLEN-1:0] immediate,
    input  logic [XLEN-1:0] mem_read_data,
    output logic [XLEN-1:0] mem_write_data,
    output logic [ADDR_WIDTH-1:0] mem_addr,
    output logic [3:0] mem_wstrb,
    output logic mem_read,
    output logic mem_write,
    output logic trap_misaligned,
    output logic [XLEN-1:0] pc_out,
    output logic [XLEN-1:0] alu_a,
    output logic [XLEN-1:0] alu_b,
    output logic [XLEN-1:0] alu_result,
    output logic [XLEN-1:0] writeback_data,
    output logic [XLEN-1:0] x0_out,
    output logic [XLEN-1:0] x1_out,
    output logic [XLEN-1:0] x2_out,
    output logic [XLEN-1:0] x3_out,
    output logic [XLEN-1:0] x4_out,
    output logic [XLEN-1:0] x5_out,
    output logic [XLEN-1:0] x6_out,
    output logic [XLEN-1:0] x7_out
);
    logic [XLEN-1:0] pc;
    logic [XLEN-1:0] reg_rdata1;
    logic [XLEN-1:0] reg_rdata2;
    logic [XLEN-1:0] load_data;
    logic [XLEN-1:0] pc_plus4;
    logic [XLEN-1:0] pc_target;
    logic [4:0] rd;
    logic [4:0] rs1;
    logic [4:0] rs2;
    logic branch_taken;
    logic data_misaligned;
    logic instr_misaligned;
    logic alu_z;
    logic alu_n;
    logic rf_we;

    assign rd = instruction[11:7];
    assign rs1 = instruction[19:15];
    assign rs2 = instruction[24:20];
    assign pc_plus4 = pc + 32'd4;

    regfile regfile_inst (
        .clk(clk),
        .rst_n(rst_n),
        .raddr1(rs1),
        .rdata1(reg_rdata1),
        .raddr2(rs2),
        .rdata2(reg_rdata2),
        .we(rf_we),
        .waddr(rd),
        .wdata(writeback_data),
        .x0_out(x0_out),
        .x1_out(x1_out),
        .x2_out(x2_out),
        .x3_out(x3_out),
        .x4_out(x4_out),
        .x5_out(x5_out),
        .x6_out(x6_out),
        .x7_out(x7_out)
    );

    always_comb begin
        unique case (ctrl.alu_src_a)
            ALU_A_RS1:  alu_a = reg_rdata1;
            ALU_A_PC:   alu_a = pc;
            ALU_A_ZERO: alu_a = 32'h00000000;
            default:    alu_a = reg_rdata1;
        endcase

        unique case (ctrl.alu_src_b)
            ALU_B_RS2:  alu_b = reg_rdata2;
            ALU_B_IMM:  alu_b = immediate;
            ALU_B_FOUR: alu_b = 32'd4;
            default:    alu_b = reg_rdata2;
        endcase
    end

    alu alu_inst (
        .a(alu_a),
        .b(alu_b),
        .op(ctrl.alu_op),
        .result(alu_result),
        .z(alu_z),
        .n(alu_n)
    );

    always_comb begin
        unique case (ctrl.branch)
            BR_BEQ:  branch_taken = (reg_rdata1 == reg_rdata2);
            BR_BNE:  branch_taken = (reg_rdata1 != reg_rdata2);
            BR_BLT:  branch_taken = ($signed(reg_rdata1) < $signed(reg_rdata2));
            BR_BGE:  branch_taken = ($signed(reg_rdata1) >= $signed(reg_rdata2));
            BR_BLTU: branch_taken = (reg_rdata1 < reg_rdata2);
            BR_BGEU: branch_taken = (reg_rdata1 >= reg_rdata2);
            default: branch_taken = 1'b0;
        endcase
    end

    always_comb begin
        if (ctrl.jalr) begin
            pc_target = (reg_rdata1 + immediate) & 32'hfffffffe;
        end else if (ctrl.jump || branch_taken) begin
            pc_target = pc + immediate;
        end else begin
            pc_target = pc_plus4;
        end
    end

    always_comb begin
        unique case (ctrl.mem_size)
            MEM_BYTE: begin
                unique case (alu_result[1:0])
                    2'b00: load_data = ctrl.mem_unsigned ? {24'h0, mem_read_data[7:0]} :
                                                        {{24{mem_read_data[7]}}, mem_read_data[7:0]};
                    2'b01: load_data = ctrl.mem_unsigned ? {24'h0, mem_read_data[15:8]} :
                                                        {{24{mem_read_data[15]}}, mem_read_data[15:8]};
                    2'b10: load_data = ctrl.mem_unsigned ? {24'h0, mem_read_data[23:16]} :
                                                        {{24{mem_read_data[23]}}, mem_read_data[23:16]};
                    default: load_data = ctrl.mem_unsigned ? {24'h0, mem_read_data[31:24]} :
                                                          {{24{mem_read_data[31]}}, mem_read_data[31:24]};
                endcase
            end

            MEM_HALF: begin
                if (alu_result[1] == 1'b0) begin
                    load_data = ctrl.mem_unsigned ? {16'h0, mem_read_data[15:0]} :
                                                    {{16{mem_read_data[15]}}, mem_read_data[15:0]};
                end else begin
                    load_data = ctrl.mem_unsigned ? {16'h0, mem_read_data[31:16]} :
                                                    {{16{mem_read_data[31]}}, mem_read_data[31:16]};
                end
            end

            default: begin
                load_data = mem_read_data;
            end
        endcase
    end

    always_comb begin
        unique case (ctrl.wb_src)
            WB_ALU: writeback_data = alu_result;
            WB_MEM: writeback_data = load_data;
            WB_PC4: writeback_data = pc_plus4;
            WB_IMM: writeback_data = immediate;
            default: writeback_data = alu_result;
        endcase
    end

    always_comb begin
        mem_write_data = 32'h00000000;
        mem_wstrb = 4'b0000;

        unique case (ctrl.mem_size)
            MEM_BYTE: begin
                mem_write_data = {4{reg_rdata2[7:0]}} << (8 * alu_result[1:0]);
                mem_wstrb = 4'b0001 << alu_result[1:0];
            end

            MEM_HALF: begin
                mem_write_data = {2{reg_rdata2[15:0]}} << (16 * alu_result[1]);
                mem_wstrb = alu_result[1] ? 4'b1100 : 4'b0011;
            end

            default: begin
                mem_write_data = reg_rdata2;
                mem_wstrb = 4'b1111;
            end
        endcase
    end

    always_comb begin
        data_misaligned = 1'b0;
        if (ctrl.mem_read || ctrl.mem_write) begin
            unique case (ctrl.mem_size)
                MEM_HALF: data_misaligned = alu_result[0];
                MEM_WORD: data_misaligned = |alu_result[1:0];
                default:  data_misaligned = 1'b0;
            endcase
        end

        instr_misaligned = ctrl.pc_write && (pc_target[1:0] != 2'b00);
        trap_misaligned = data_misaligned || instr_misaligned;
    end

    assign rf_we = ctrl.reg_write && !trap_misaligned && !ctrl.illegal && !ctrl.halt;
    assign mem_addr = alu_result;
    assign mem_read = ctrl.mem_read && !trap_misaligned && !ctrl.illegal && !ctrl.halt;
    assign mem_write = ctrl.mem_write && !trap_misaligned && !ctrl.illegal && !ctrl.halt;
    assign pc_out = pc;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc <= 32'h00000000;
        end else if (ctrl.pc_write && !trap_misaligned && !ctrl.illegal && !ctrl.halt) begin
            pc <= pc_target;
            $display("[DATAPATH] PC next = %08h", pc_target);
        end
    end
endmodule
