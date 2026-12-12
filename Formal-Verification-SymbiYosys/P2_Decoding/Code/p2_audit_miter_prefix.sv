// ============================================================================
// Audit harness for P2: the three decode claims plus the funct7 half of the
// contract that the current main RTL does not implement.
// 
// This is the *project* decoder (module control_unit), not the renamed copy in
// jasper_dotp/, so the audit runs against the real source file.
// ============================================================================
`include "dotp_events.svh"

module p2_audit_miter_prefix (
        input [31:0] instr
    );

    // ---- baseline RV32I decoder (pristine, module control_unit_base) ----
    wire        b_rw, b_as, b_mr, b_mw, b_m2r, b_br, b_jp, b_csr, b_apcs;
    wire [4:0]  b_alu_op, b_rs1, b_rs2, b_rd;
    wire [2:0]  b_imm_type, b_mem_size;
    wire [6:0]  b_opcode;

    control_unit_base base (
            .instr(instr),
            .reg_write(b_rw), .alu_src(b_as), .mem_read(b_mr), .mem_write(b_mw),
            .mem_to_reg(b_m2r), .branch(b_br), .jump(b_jp), .csr_write(b_csr),
            .alu_op(b_alu_op), .imm_type(b_imm_type), .mem_size(b_mem_size),
            .rs1(b_rs1), .rs2(b_rs2), .rd(b_rd), .opcode(b_opcode),
            .alu_pc_select(b_apcs)
        );

    // ---- decoder under test ----
    wire        e_rw, e_as, e_mr, e_mw, e_m2r, e_br, e_jp, e_csr, e_apcs;
    wire [4:0]  e_alu_op, e_rs1, e_rs2, e_rd;
    wire [2:0]  e_imm_type, e_mem_size;
    wire [6:0]  e_opcode;

    control_unit_prefix dut (
            .instr(instr),
            .reg_write(e_rw), .alu_src(e_as), .mem_read(e_mr), .mem_write(e_mw),
            .mem_to_reg(e_m2r), .branch(e_br), .jump(e_jp), .csr_write(e_csr),
            .alu_op(e_alu_op), .imm_type(e_imm_type), .mem_size(e_mem_size),
            .rs1(e_rs1), .rs2(e_rs2), .rd(e_rd), .opcode(e_opcode),
            .alu_pc_select(e_apcs)
        );

    wire tuple_equal =
        (e_rw == b_rw) && (e_as == b_as) && (e_mr == b_mr) && (e_mw == b_mw) &&
        (e_m2r == b_m2r) && (e_br == b_br) && (e_jp == b_jp) &&
        (e_csr == b_csr) && (e_apcs == b_apcs) && (e_alu_op == b_alu_op) &&
        (e_imm_type == b_imm_type) && (e_mem_size == b_mem_size) &&
        (e_rs1 == b_rs1) && (e_rs2 == b_rs2) && (e_rd == b_rd) &&
        (e_opcode == b_opcode);

    // A1 · isolation: non-custom-0 words decode exactly as the baseline
    wire p2_a1 = is_custom0(instr) || tuple_equal;

    // A2 · no illegal writeback
    wire p2_a2 = !e_rw || b_rw || is_custom0(instr);

    // A3 · the legal encoding produces the specified tuple
    wire p2_a3 =
        !is_dotp_enc(instr) ||
        (e_rw == 1'b1) && (e_as == 1'b0) && (e_alu_op == 5'b10010) &&
        (e_rs1 == instr[19:15]) && (e_rs2 == instr[24:20]) && (e_rd == instr[11:7]) &&
        (e_mr == 1'b0) && (e_mw == 1'b0) && (e_br == 1'b0) &&
        (e_jp == 1'b0) && (e_csr == 1'b0) && (e_m2r == 1'b0) && (e_apcs == 1'b0);

    // A4 · funct3 half of the contract  (this is S1)
    wire p2_a4 = !bad_funct3(instr) || (e_rw == 1'b0);

    // A5 · funct7 half of the contract  (not implemented in the current RTL)
    wire p2_a5 = !bad_funct7(instr) || (e_rw == 1'b0);

    always @* p2_a1_isolation: assert (p2_a1);
    always @* p2_a2_no_illegal_wb: assert (p2_a2);
    always @* p2_a3_legal_tuple: assert (p2_a3);
    always @* p2_a4_bad_funct3: assert (p2_a4);
    always @* p2_a5_bad_funct7: assert (p2_a5);

    always @* cover (is_dotp_enc(instr) && e_rw);
    always @* cover (bad_funct3(instr));
    always @* cover (bad_funct7(instr));
    always @* cover (instr[6:0] == 7'b0110011);
    always @* cover (instr[6:0] == 7'b0000011);
    always @* cover (instr[6:0] == 7'b1100011);

endmodule
