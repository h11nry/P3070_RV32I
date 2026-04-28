import rv32i_pkg::*;

module alu (
    input  logic [XLEN-1:0] a,
    input  logic [XLEN-1:0] b,
    input  alu_op_t op,
    output logic [XLEN-1:0] result,
    output logic z,
    output logic n
);
    always_comb begin
        unique case (op)
            ALU_ADD:    result = a + b;
            ALU_SUB:    result = a - b;
            ALU_AND:    result = a & b;
            ALU_OR:     result = a | b;
            ALU_XOR:    result = a ^ b;
            ALU_SLL:    result = a << b[4:0];
            ALU_SRL:    result = a >> b[4:0];
            ALU_SRA:    result = $signed(a) >>> b[4:0];
            ALU_SLT:    result = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;
            ALU_SLTU:   result = (a < b) ? 32'd1 : 32'd0;
            ALU_PASS_A: result = a;
            ALU_PASS_B: result = b;
            default:    result = 32'h00000000;
        endcase
    end

    assign z = (result == 32'h00000000);
    assign n = result[XLEN-1];
endmodule
