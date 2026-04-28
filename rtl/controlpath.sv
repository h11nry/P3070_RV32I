import rv32i_pkg::*;

module controlpath (
    input  logic clk,
    input  logic rst_n,
    input  logic [XLEN-1:0] instruction,
    input  logic trap_misaligned,
    output control_signals_t ctrl,
    output logic [XLEN-1:0] immediate,
    output logic mem_read_fetch,
    output logic [2:0] current_state
);
    state_t state;
    logic [6:0] opcode;
    logic [2:0] funct3;
    logic [6:0] funct7;
    logic decode_halt;
    logic decode_illegal;
    logic op_decode_illegal;

    assign opcode = instruction[6:0];
    assign funct3 = instruction[14:12];
    assign funct7 = instruction[31:25];
    assign current_state = state;
    assign mem_read_fetch = (state == STATE_FETCH);

    always_comb begin
        decode_halt = 1'b0;
        decode_illegal = 1'b0;

        unique case (opcode)
            OPCODE_LUI, OPCODE_AUIPC, OPCODE_JAL, OPCODE_LOAD,
            OPCODE_STORE, OPCODE_OP_IMM, OPCODE_OP, OPCODE_MISC_MEM:
                decode_illegal = 1'b0;

            OPCODE_JALR:
                decode_illegal = (funct3 != 3'b000);

            OPCODE_BRANCH:
                decode_illegal = !((funct3 == 3'b000) || (funct3 == 3'b001) ||
                                   (funct3 == 3'b100) || (funct3 == 3'b101) ||
                                   (funct3 == 3'b110) || (funct3 == 3'b111));

            OPCODE_SYSTEM: begin
                decode_halt = (instruction == INST_ECALL) || (instruction == INST_EBREAK);
                decode_illegal = !decode_halt;
            end

            default:
                decode_illegal = 1'b1;
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= STATE_FETCH;
        end else begin
            unique case (state)
                STATE_FETCH: begin
                    state <= STATE_EXECUTE;
                end

                STATE_EXECUTE: begin
                    if (ctrl.halt || ctrl.illegal || trap_misaligned) begin
                        state <= STATE_HALT;
                    end else begin
                        state <= STATE_FETCH;
                    end
                end

                STATE_HALT: begin
                    state <= STATE_HALT;
                end

                default: begin
                    state <= STATE_FETCH;
                end
            endcase
        end
    end

    always_comb begin
        ctrl.reg_write = 1'b0;
        ctrl.mem_read = 1'b0;
        ctrl.mem_write = 1'b0;
        ctrl.pc_write = 1'b0;
        ctrl.jump = 1'b0;
        ctrl.jalr = 1'b0;
        ctrl.branch = BR_NONE;
        ctrl.alu_src_a = ALU_A_RS1;
        ctrl.alu_src_b = ALU_B_RS2;
        ctrl.alu_op = ALU_ADD;
        ctrl.wb_src = WB_ALU;
        ctrl.mem_size = MEM_WORD;
        ctrl.mem_unsigned = 1'b0;
        ctrl.illegal = 1'b0;
        ctrl.halt = 1'b0;
        immediate = 32'h00000000;
        op_decode_illegal = 1'b0;

        if (state == STATE_HALT) begin
            ctrl.halt = 1'b1;
        end else if (state == STATE_EXECUTE) begin
            ctrl.illegal = decode_illegal;
            ctrl.halt = decode_halt;
            ctrl.pc_write = !(decode_illegal || decode_halt);

            unique case (opcode)
                OPCODE_LUI: begin
                    ctrl.reg_write = 1'b1;
                    ctrl.wb_src = WB_IMM;
                    immediate = imm_u(instruction);
                end

                OPCODE_AUIPC: begin
                    ctrl.reg_write = 1'b1;
                    ctrl.alu_src_a = ALU_A_PC;
                    ctrl.alu_src_b = ALU_B_IMM;
                    ctrl.alu_op = ALU_ADD;
                    ctrl.wb_src = WB_ALU;
                    immediate = imm_u(instruction);
                end

                OPCODE_JAL: begin
                    ctrl.reg_write = 1'b1;
                    ctrl.jump = 1'b1;
                    ctrl.wb_src = WB_PC4;
                    immediate = imm_j(instruction);
                end

                OPCODE_JALR: begin
                    ctrl.reg_write = !decode_illegal;
                    ctrl.jump = !decode_illegal;
                    ctrl.jalr = !decode_illegal;
                    ctrl.wb_src = WB_PC4;
                    immediate = imm_i(instruction);
                end

                OPCODE_BRANCH: begin
                    immediate = imm_b(instruction);
                    unique case (funct3)
                        3'b000: ctrl.branch = BR_BEQ;
                        3'b001: ctrl.branch = BR_BNE;
                        3'b100: ctrl.branch = BR_BLT;
                        3'b101: ctrl.branch = BR_BGE;
                        3'b110: ctrl.branch = BR_BLTU;
                        3'b111: ctrl.branch = BR_BGEU;
                        default: ctrl.branch = BR_NONE;
                    endcase
                end

                OPCODE_LOAD: begin
                    ctrl.reg_write = 1'b1;
                    ctrl.mem_read = 1'b1;
                    ctrl.alu_src_a = ALU_A_RS1;
                    ctrl.alu_src_b = ALU_B_IMM;
                    ctrl.alu_op = ALU_ADD;
                    ctrl.wb_src = WB_MEM;
                    immediate = imm_i(instruction);
                    unique case (funct3)
                        3'b000: begin ctrl.mem_size = MEM_BYTE; ctrl.mem_unsigned = 1'b0; end
                        3'b001: begin ctrl.mem_size = MEM_HALF; ctrl.mem_unsigned = 1'b0; end
                        3'b010: begin ctrl.mem_size = MEM_WORD; ctrl.mem_unsigned = 1'b0; end
                        3'b100: begin ctrl.mem_size = MEM_BYTE; ctrl.mem_unsigned = 1'b1; end
                        3'b101: begin ctrl.mem_size = MEM_HALF; ctrl.mem_unsigned = 1'b1; end
                        default: begin ctrl.illegal = 1'b1; ctrl.reg_write = 1'b0; ctrl.mem_read = 1'b0; ctrl.pc_write = 1'b0; end
                    endcase
                end

                OPCODE_STORE: begin
                    ctrl.mem_write = 1'b1;
                    ctrl.alu_src_a = ALU_A_RS1;
                    ctrl.alu_src_b = ALU_B_IMM;
                    ctrl.alu_op = ALU_ADD;
                    immediate = imm_s(instruction);
                    unique case (funct3)
                        3'b000: ctrl.mem_size = MEM_BYTE;
                        3'b001: ctrl.mem_size = MEM_HALF;
                        3'b010: ctrl.mem_size = MEM_WORD;
                        default: begin ctrl.illegal = 1'b1; ctrl.mem_write = 1'b0; ctrl.pc_write = 1'b0; end
                    endcase
                end

                OPCODE_OP_IMM: begin
                    ctrl.reg_write = 1'b1;
                    ctrl.alu_src_a = ALU_A_RS1;
                    ctrl.alu_src_b = ALU_B_IMM;
                    ctrl.wb_src = WB_ALU;
                    immediate = imm_i(instruction);
                    unique case (funct3)
                        FUNCT3_ADD_SUB: ctrl.alu_op = ALU_ADD;
                        FUNCT3_SLT:     ctrl.alu_op = ALU_SLT;
                        FUNCT3_SLTU:    ctrl.alu_op = ALU_SLTU;
                        FUNCT3_XOR:     ctrl.alu_op = ALU_XOR;
                        FUNCT3_OR:      ctrl.alu_op = ALU_OR;
                        FUNCT3_AND:     ctrl.alu_op = ALU_AND;
                        FUNCT3_SLL: begin
                            ctrl.alu_op = ALU_SLL;
                            immediate = {27'b0, instruction[24:20]};
                            if (funct7 != FUNCT7_BASE) begin ctrl.illegal = 1'b1; ctrl.reg_write = 1'b0; ctrl.pc_write = 1'b0; end
                        end
                        FUNCT3_SR: begin
                            immediate = {27'b0, instruction[24:20]};
                            if (funct7 == FUNCT7_BASE) begin
                                ctrl.alu_op = ALU_SRL;
                            end else if (funct7 == FUNCT7_ALT) begin
                                ctrl.alu_op = ALU_SRA;
                            end else begin
                                ctrl.illegal = 1'b1;
                                ctrl.reg_write = 1'b0;
                                ctrl.pc_write = 1'b0;
                            end
                        end
                        default: begin ctrl.illegal = 1'b1; ctrl.reg_write = 1'b0; ctrl.pc_write = 1'b0; end
                    endcase
                end

                OPCODE_OP: begin
                    ctrl.reg_write = 1'b1;
                    ctrl.alu_src_a = ALU_A_RS1;
                    ctrl.alu_src_b = ALU_B_RS2;
                    ctrl.wb_src = WB_ALU;
                    unique case (funct3)
                        FUNCT3_ADD_SUB: begin
                            if (funct7 == FUNCT7_BASE) begin
                                ctrl.alu_op = ALU_ADD;
                            end else if (funct7 == FUNCT7_ALT) begin
                                ctrl.alu_op = ALU_SUB;
                            end else begin
                                op_decode_illegal = 1'b1;
                            end
                        end
                        FUNCT3_SLL:  begin ctrl.alu_op = ALU_SLL;  op_decode_illegal = (funct7 != FUNCT7_BASE); end
                        FUNCT3_SLT:  begin ctrl.alu_op = ALU_SLT;  op_decode_illegal = (funct7 != FUNCT7_BASE); end
                        FUNCT3_SLTU: begin ctrl.alu_op = ALU_SLTU; op_decode_illegal = (funct7 != FUNCT7_BASE); end
                        FUNCT3_XOR:  begin ctrl.alu_op = ALU_XOR;  op_decode_illegal = (funct7 != FUNCT7_BASE); end
                        FUNCT3_SR: begin
                            if (funct7 == FUNCT7_BASE) begin
                                ctrl.alu_op = ALU_SRL;
                            end else if (funct7 == FUNCT7_ALT) begin
                                ctrl.alu_op = ALU_SRA;
                            end else begin
                                op_decode_illegal = 1'b1;
                            end
                        end
                        FUNCT3_OR:   begin ctrl.alu_op = ALU_OR;   op_decode_illegal = (funct7 != FUNCT7_BASE); end
                        FUNCT3_AND:  begin ctrl.alu_op = ALU_AND;  op_decode_illegal = (funct7 != FUNCT7_BASE); end
                        default: op_decode_illegal = 1'b1;
                    endcase

                    if (op_decode_illegal) begin
                        ctrl.illegal = 1'b1;
                        ctrl.reg_write = 1'b0;
                        ctrl.pc_write = 1'b0;
                    end
                end

                OPCODE_MISC_MEM: begin
                    ctrl.pc_write = 1'b1;
                end

                OPCODE_SYSTEM: begin
                    ctrl.pc_write = 1'b0;
                end

                default: begin
                    ctrl.illegal = 1'b1;
                    ctrl.pc_write = 1'b0;
                end
            endcase
        end
    end
endmodule
