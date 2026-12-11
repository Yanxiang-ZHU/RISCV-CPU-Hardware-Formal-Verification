// Control Unit for RISC-V Processor. This module generates control signals based on the opcode and funct3/funct7 fields of the instruction. It determines whether to write to registers, read from memory, perform ALU operations, etc.

module control_unit(
        input  [31:0] instr,       // instruction input
        output reg reg_write,       // write register or not
        output reg alu_src,         // have immediate operand or not
        output reg mem_read,        // read from memory or not
        output reg mem_write,       // write to memory or not
        output reg mem_to_reg,      // write to register or not
        output reg branch,          // branch or not
        output reg jump,            // jump or not
        output reg csr_write,       // CSR or not
        output reg [4:0] alu_op,    // ALU operands
        output reg [2:0] imm_type,  // add imm_type as output
        output reg [2:0] mem_size,
        output reg [4:0] rs1,
        output reg [4:0] rs2,
        output reg [4:0] rd,
        output reg [6:0] opcode,
        output reg alu_pc_select // New signal to select PC for ALU input
    );
    // ID stage signals (RISC-V instruction format)
    always @(*) begin
        opcode = instr[6:0];
    end
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];
   


    always @(*) begin
        reg_write  = 0;
        alu_src    = 0;
        mem_read   = 0;
        mem_write  = 0;
        mem_to_reg = 0;
        branch     = 0;
        jump       = 0;
        csr_write  = 0;
        alu_op     = 5'b00000;
        imm_type   = 3'b000;
        mem_size   = 3'b010; //default lw
        rs1 = 5'b0;
        rs2 = 5'b0;
        rd = 5'b0;
        alu_pc_select = 0; // Default to 0


        case (opcode)
            // R type (add, sub, and, or, xor, sll, srl, sra, slt, sltu)
            7'b0110011: begin
                reg_write = 1;
                rs1 = instr[19:15];
                rs2 = instr[24:20];
                rd = instr[11:7];
                case (funct3)
                    3'b000:
                        alu_op = (funct7 == 7'b0100000) ? 5'b00110 : 5'b00010; // sub / add
                    3'b111:
                        alu_op = 5'b00000; // and
                    3'b110:
                        alu_op = 5'b00001; // or
                    3'b100:
                        alu_op = 5'b00011; // xor
                    3'b001:
                        alu_op = 5'b00100; // sll
                    3'b101:
                        alu_op = (funct7 == 7'b0100000) ? 5'b00111 : 5'b00101; // sra / srl
                    3'b010:
                        alu_op = 5'b11010; // slt
                    3'b011:
                        alu_op = 5'b11100; // sltu
                    default: alu_op = 5'b0;
                endcase
            end

            // I type (addi, andi, ori, xori, slli, srli, srai, slti, sltiu)
            7'b0010011: begin
                reg_write = 1;
                alu_src = 1;
                imm_type = 3'b000;
                rs1 = instr[19:15];
                rs2 = 5'b0;
                rd = instr[11:7];
                case (funct3)
                    3'b000:
                        alu_op = 5'b00010; // addi
                    3'b111:
                        alu_op = 5'b00000; // andi
                    3'b110:
                        alu_op = 5'b00001; // ori
                    3'b100:
                        alu_op = 5'b00011; // xori
                    3'b001:
                        alu_op = 5'b00100; // slli
                    3'b101:
                        alu_op = (funct7 == 7'b0100000) ? 5'b00111 : 5'b00101; // srai / srli
                    3'b010:
                        alu_op = 5'b11010; // slti
                    3'b011:
                        alu_op = 5'b11100; // sltiu
                    default: alu_op = 5'b0;
                endcase
            end

            // Load (LB,LH,LW,LBU,LHU)
            7'b0000011: begin
                reg_write = 1;
                alu_src = 1;
                mem_read = 1;
                mem_to_reg = 1;
                alu_op = 5'b00010; // calculate address
                imm_type = 3'b000;
                rs1 = instr[19:15];
                rs2 = 5'b0;
                rd = instr[11:7];
                case(funct3)
                    3'b000:
                        mem_size = 3'b000; // LB
                    3'b001:
                        mem_size = 3'b001; // LH
                    3'b010:
                        mem_size = 3'b010; // LW
                    3'b100:
                        mem_size = 3'b100; // LBU
                    3'b101:
                        mem_size = 3'b101; // LHU
                    default: mem_size = 3'b010;
                endcase
            end

            // Store (SB,SH,SW)
            7'b0100011: begin
                mem_write = 1;
                alu_src = 1;
                alu_op = 5'b00010; // calculate address
                imm_type = 3'b001;
                rs1 = instr[19:15];
                rs2 = instr[24:20];
                rd = 5'b0;
                case(funct3)
                    3'b000:
                        mem_size = 3'b000; // SB
                    3'b001:
                        mem_size = 3'b001; // SH
                    3'b010:
                        mem_size = 3'b010; // SW
                    default: mem_size = 3'b010;
                endcase
            end

            // Branch (BEQ, BNE, BLT, BGE, BLTU, BGEU)
            7'b1100011: begin
                branch = 1;
                imm_type = 3'b010;
                rs1 = instr[19:15];
                rs2 = instr[24:20];
                rd = 5'b0;
                case (funct3)
                    3'b000:
                        alu_op = 5'b01000; // BEQ
                    3'b001:
                        alu_op = 5'b01001; // BNE
                    3'b100:
                        alu_op = 5'b01010; // BLT
                    3'b101:
                        alu_op = 5'b01011; // BGE
                    3'b110:
                        alu_op = 5'b01100; // BLTU
                    3'b111:
                        alu_op = 5'b01101; // BGEU
                    default: alu_op = 5'b0;
                endcase
            end

            // JAL
            7'b1101111: begin
                reg_write = 1;
                jump = 1;
                alu_src = 1; // Use immediate
                imm_type = 3'b100;
                alu_op = 5'b00010; // ADD
                alu_pc_select = 1; // Select PC for ALU input
                rs1 = 5'b0;
                rs2 = 5'b0;
                rd = instr[11:7];
            end

            // JALR
            7'b1100111: begin
                reg_write = 1;
                jump = 1;
                alu_src=1;
                imm_type = 3'b000;
                alu_op = 5'b00010; // ADD
                rs1 = instr[19:15];
                rs2 = 5'b0;
                rd = instr[11:7];
            end

            //LUI
            7'b0110111: begin
                reg_write = 1;
                alu_src = 1;
                imm_type = 3'b011;
                alu_op = 5'b01110;
                rs1 = 5'b0;
                rs2 = 5'b0;
                rd = instr[11:7];
            end

            //AUIPC
            7'b0010111: begin
                reg_write = 1;
                alu_src = 1;
                imm_type = 3'b011;
                alu_op = 5'b01111;
                rs1 = 5'b0;
                rs2 = 5'b0;
                rd = instr[11:7];
            end
            // custom-0: DOTP rd, rs1, rs2  (four-way int8 dot product, accumulates into rd)
            // rd is both source (accumulator) and destination: this is a read-modify-write
            // instruction, and the accumulator operand is carried on a separate path.
            7'b0001011: begin
                // Format-level check: the specification fixes funct3 = 3'b000 and
                // funct7 = 7'b0000000.
                //   Without the funct3 guard the decoder keys on the opcode alone, so
                //   all 8 custom-0 funct3 values decode as DOTP.
                //   Property p2_a4_bad_funct3 found that (CEX: 0x4200500B).
                //   Without the funct7 guard, all 128 custom-0 funct7 values with
                //   funct3 = 000 still decode as DOTP. Property p2_a5_bad_funct7 found
                //   that (CEX: 0x0200000B). S1 is two guards, not one.
                //   Compile with -DDOTP_NO_FUNCT7_GUARD to reproduce the second.
`ifdef DOTP_NO_FUNCT7_GUARD
                if (funct3 == 3'b000) begin
`else
                if ((funct3 == 3'b000) && (funct7 == 7'b0000000)) begin
`endif
                    reg_write = 1;
                    alu_src   = 0;
                    alu_op    = 5'b10010;
                    rs1       = instr[19:15];
                    rs2       = instr[24:20];
                    rd        = instr[11:7];
                end
            end
            default: begin
                reg_write  = 0;
                alu_src    = 0;
                mem_read   = 0;
                mem_write  = 0;
                mem_to_reg = 0;
                branch     = 0;
                jump       = 0;
                csr_write  = 0;
                alu_op     = 5'b00000;
                imm_type   = 3'b000;
                mem_size   = 3'b010;
                rs1 = 5'b0;
                rs2 = 5'b0;
                rd = 5'b0;
            end
        endcase
    end
endmodule