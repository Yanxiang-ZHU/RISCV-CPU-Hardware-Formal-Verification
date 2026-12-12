module j17_top (
    input clk,
    input [31:0] instr
);

    wire b_rw, b_as, b_mr, b_mw, b_m2r;
    wire b_br, b_jp, b_csr, b_apcs;
    wire [4:0] b_alu_op, b_rs1, b_rs2, b_rd;
    wire [2:0] b_imm_type, b_mem_size;
    wire [6:0] b_opcode;

    control_unit_base base (
        .instr(instr),
        .reg_write(b_rw),
        .alu_src(b_as),
        .mem_read(b_mr),
        .mem_write(b_mw),
        .mem_to_reg(b_m2r),
        .branch(b_br),
        .jump(b_jp),
        .csr_write(b_csr),
        .alu_op(b_alu_op),
        .imm_type(b_imm_type),
        .mem_size(b_mem_size),
        .rs1(b_rs1),
        .rs2(b_rs2),
        .rd(b_rd),
        .opcode(b_opcode),
        .alu_pc_select(b_apcs)
    );

    wire e_rw, e_as, e_mr, e_mw, e_m2r;
    wire e_br, e_jp, e_csr, e_apcs;
    wire [4:0] e_alu_op, e_rs1, e_rs2, e_rd;
    wire [2:0] e_imm_type, e_mem_size;
    wire [6:0] e_opcode;

    control_unit dut (
        .instr(instr),
        .reg_write(e_rw),
        .alu_src(e_as),
        .mem_read(e_mr),
        .mem_write(e_mw),
        .mem_to_reg(e_m2r),
        .branch(e_br),
        .jump(e_jp),
        .csr_write(e_csr),
        .alu_op(e_alu_op),
        .imm_type(e_imm_type),
        .mem_size(e_mem_size),
        .rs1(e_rs1),
        .rs2(e_rs2),
        .rd(e_rd),
        .opcode(e_opcode),
        .alu_pc_select(e_apcs)
    );

    wire custom0 = instr[6:0] == 7'b0001011;

    wire legal_dotp =
        custom0 &&
        instr[14:12] == 3'b000 &&
        instr[31:25] == 7'b0000000;

    wire bad_funct3 =
        custom0 && instr[14:12] != 3'b000;

    wire bad_funct7 =
        custom0 &&
        instr[14:12] == 3'b000 &&
        instr[31:25] != 7'b0000000;

    wire tuple_equal =
        {e_rw,e_as,e_mr,e_mw,e_m2r,
         e_br,e_jp,e_csr,e_apcs,e_alu_op,
         e_imm_type,e_mem_size,e_rs1,e_rs2,
         e_rd,e_opcode}
        ==
        {b_rw,b_as,b_mr,b_mw,b_m2r,
         b_br,b_jp,b_csr,b_apcs,b_alu_op,
         b_imm_type,b_mem_size,b_rs1,b_rs2,
         b_rd,b_opcode};

    // A1: Legacy decoder isolation.
    p2_a1_isolation:
    assert property (
        @(posedge clk)
        !custom0 |-> tuple_equal
    );

    // A2: No new non-custom register write.
    p2_a2_no_illegal_wb:
    assert property (
        @(posedge clk)
        e_rw && !custom0 |-> b_rw
    );

    // A3: Complete legal DOTP decode.
    p2_a3_legal_tuple:
    assert property (
        @(posedge clk)
        legal_dotp |->
        e_rw &&
        !e_as &&
        e_alu_op == 5'b10010 &&
        e_rs1 == instr[19:15] &&
        e_rs2 == instr[24:20] &&
        e_rd == instr[11:7] &&
        !e_mr && !e_mw &&
        !e_br && !e_jp &&
        !e_csr && !e_m2r && !e_apcs
    );

    // A4: Reject incorrect funct3.
    p2_a4_bad_funct3:
    assert property (
        @(posedge clk)
        bad_funct3 |-> !e_rw
    );

    // A5: Reject incorrect funct7.
    p2_a5_bad_funct7:
    assert property (
        @(posedge clk)
        bad_funct7 |-> !e_rw
    );

    // A6: Invalid custom encodings have no side effects.
    p2_a6_invalid_no_effect:
    assert property (
        @(posedge clk)
        custom0 && !legal_dotp |->
        !e_rw && !e_mr && !e_mw &&
        !e_br && !e_jp && !e_csr
    );

    // A7: Invalid custom encodings cannot select DOTP ALU.
    p2_a7_invalid_no_dotp:
    assert property (
        @(posedge clk)
        custom0 && !legal_dotp
        |-> e_alu_op != 5'b10010
    );

    c_legal_dotp:
    cover property (@(posedge clk) legal_dotp);

    c_bad_funct3:
    cover property (@(posedge clk) bad_funct3);

    c_bad_funct7:
    cover property (@(posedge clk) bad_funct7);

    c_r_type:
    cover property (
        @(posedge clk) instr[6:0] == 7'b0110011
    );

    c_load:
    cover property (
        @(posedge clk) instr[6:0] == 7'b0000011
    );

    c_branch:
    cover property (
        @(posedge clk) instr[6:0] == 7'b1100011
    );

endmodule
