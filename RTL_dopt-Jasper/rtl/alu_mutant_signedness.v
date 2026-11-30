// This module implements the ALU (Arithmetic Logic Unit) for a RISC-V processor. It performs various arithmetic and logical operations based on the control signals provided. The ALU can also handle branch instructions and immediate values.

module alu_mutant(
        input [31:0] a, b,
        input [31:0] ID_EX_IMM,
        input [4:0] alu_op,
        input [31:0] pc,
        input [31:0] acc,          // accumulator operand for DOTP (old rd)
        output reg [31:0] result,
        output reg branch_taken
    );

    // DOTP4: four-way signed 8-bit dot product accumulating into a 32-bit value.
    // Semantics match ARMv8.2-A SDOT / Intel VPDPBUSD: exact products, 32-bit wrap.
    function automatic [31:0] dotp4(input [31:0] x, input [31:0] y);
        integer i;
        reg signed [31:0] s;
        reg signed [31:0] p;
        begin
            s = 32'sd0;
            for (i = 0; i < 4; i = i + 1) begin
                // MUTANT (signedness): lanes are zero-extended instead of
                // sign-extended, so every negative lane reads as 128 + |v|.
                p = $signed({24'b0, x[8*i +: 8]}) *
                    $signed({24'b0, y[8*i +: 8]});
                s = s + p;
            end
            dotp4 = s;
        end
    endfunction

    always @(*) begin
        result = 32'b0;
        branch_taken = 1'b0;

        case (alu_op)
            5'b00010:
                result = a + b;        // ADD
            5'b00110:
                result = a - b;        // SUB
            5'b00000:
                result = a & b;        // AND
            5'b00001:
                result = a | b;        // OR
            5'b00011:
                result = a ^ b;        // XOR
            5'b00100:
                result = a << b[4:0];  // SLL
            5'b00101:
                result = a >> b[4:0];  // SRL
            5'b00111:
                result = $signed(a) >>> b[4:0];  // SRA

            5'b01000: begin                       // BEQ
                result = (a == b) ? ID_EX_IMM : 32'd0;
                branch_taken = (a == b);
            end
            5'b01001: begin                       // BNE
                result = (a != b) ? ID_EX_IMM : 32'd0;
                branch_taken = (a != b);
            end
            5'b01010: begin                       // BLT
                result = ($signed(a) < $signed(b)) ? ID_EX_IMM : 32'd0;
                branch_taken = ($signed(a) < $signed(b));
            end
            5'b01011: begin                       // BGE
                result = ($signed(a) >= $signed(b)) ? ID_EX_IMM : 32'd0;
                branch_taken = ($signed(a) >= $signed(b));
            end
            5'b01100: begin                       // BLTU
                result = (a < b) ? ID_EX_IMM : 32'd0;
                branch_taken = (a < b);
            end
            5'b01101: begin                       // BGEU
                result = (a >= b) ? ID_EX_IMM : 32'd0;
                branch_taken = (a >= b);
            end

            5'b01110:
                result = b;                      // LUI
            5'b01111:
                result = pc + b;                 // AUIPC (PC + imm)

            // slt, slti
            5'b11010: begin
                result = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;
            end

            // sltu, sltiu
            5'b11100: begin
                result = (a < b) ? 32'd1 : 32'd0;
            end

            // DOTP: rd = rd + sum_i sext8(rs1[8i+:8]) * sext8(rs2[8i+:8])
            5'b10010: begin
                result = acc + dotp4(a, b);
            end


            default: begin
                result = 32'b0;
                branch_taken = 1'b0;
            end
        endcase

    end
endmodule
