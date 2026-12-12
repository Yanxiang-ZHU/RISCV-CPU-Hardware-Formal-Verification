// P4 — accumulator forwarding, stated on the real pipeline.
//
// The core used here is myCPU_p4.v: a copy of myCPU.v with monitor ports added
// and not one line of behaviour changed. Hierarchical references were tried
// first and silently failed (Yosys 0.70 warns "Identifier `u.pc' is implicitly
// declared" and creates a 1-bit wire, so every property compares undef against
// undef and passes). Ports are the way that does not lie.
//
// mem_data is free, so a load is abstracted to "returns an arbitrary value".
// Instruction memory is eight free words selected by the core's own pc, with pc
// held inside them: the proof ranges over eight-instruction programs rather than
// over one binary. That is the difference between this harness and the trace
// test, which walks one fixed program.
//
// The property:
//
//   if the instruction in EX is a DOTP whose accumulator register rd is being
//   written back by the instruction in EX_MEM, then the value presented on the
//   ALU's accumulator port must be the EX_MEM writeback value, not the copy of
//   rd that was latched in ID.

module p4_top (
        input        clk,
        input        rst,
        input [31:0] mem_data,
        input [31:0] i0, i1, i2, i3, i4, i5, i6, i7
    );

    wire [2:0]  idx;
    wire [31:0] instr;

    wire        wb_have_inst;
    wire [31:0] wb_pc, wb_value;
    wire        wb_ena, wb_sw, wb_j;
    wire [4:0]  wb_reg;
    wire [31:0] bt_count, mp_count;

    wire [31:0] m_pc, m_if_id_instr, m_id_ex_acc, m_acc_fwd;
    wire [31:0] m_ex_mem_pc, m_ex_mem_alu_result;
    wire [4:0]  m_id_ex_alu_op, m_id_ex_rd, m_ex_mem_rd;
    wire        m_id_ex_reg_write, m_ex_mem_reg_write, m_ex_mem_jump, m_ex_mem_mem_to_reg;

    myCPU_p4 u (
            .clk(clk),
            .rst(rst),
            .mem_data(mem_data),
            .instr(instr),
            .debug_wb_have_inst(wb_have_inst),
            .debug_wb_pc(wb_pc),
            .debug_wb_ena(wb_ena),
            .debug_wb_reg(wb_reg),
            .debug_wb_value(wb_value),
            .debug_wb_sw(wb_sw),
            .debug_wb_j(wb_j),
            .branch_taken_count(bt_count),
            .branch_mispredict_count(mp_count),
            .mon_pc(m_pc),
            .mon_if_id_instr(m_if_id_instr),
            .mon_id_ex_acc(m_id_ex_acc),
            .mon_acc_fwd(m_acc_fwd),
            .mon_id_ex_alu_op(m_id_ex_alu_op),
            .mon_id_ex_rd(m_id_ex_rd),
            .mon_ex_mem_rd(m_ex_mem_rd),
            .mon_id_ex_reg_write(m_id_ex_reg_write),
            .mon_ex_mem_reg_write(m_ex_mem_reg_write),
            .mon_ex_mem_jump(m_ex_mem_jump),
            .mon_ex_mem_mem_to_reg(m_ex_mem_mem_to_reg),
            .mon_ex_mem_pc(m_ex_mem_pc),
            .mon_ex_mem_alu_result(m_ex_mem_alu_result)
        );

    // cycle counter: reset only in the first cycle, so the proof looks at
    // running hardware rather than at a design held in reset
    reg [3:0] cyc = 4'd0;
    always @(posedge clk) cyc <= cyc + 4'd1;
    always @* assume (rst == (cyc == 4'd0));

    // the eight-word instruction memory, addressed by the core's own pc
    assign idx   = m_pc[4:2];
    assign instr = (idx == 3'd0) ? i0 :
                   (idx == 3'd1) ? i1 :
                   (idx == 3'd2) ? i2 :
                   (idx == 3'd3) ? i3 :
                   (idx == 3'd4) ? i4 :
                   (idx == 3'd5) ? i5 :
                   (idx == 3'd6) ? i6 : i7;

    // stay inside the ROM and stay word-aligned
    always @* assume (m_pc[1:0] == 2'b00 && m_pc[31:5] == 27'b0);

`ifdef CONCRETE_PROGRAM
    // The witness program. Same property, one fixed program instead of a
    // symbolic one, so the counterexample has numbers in it a human can read.
    //   0x00 lui  x2,0x7F80    0x04 addi x2,x2,-128
    //   0x08 lui  x3,0x01010   0x0c addi x3,x3,0x101
    //   0x10 dotp x1,x2,x3     0x14 dotp x1,x2,x3
    always @* assume (i0 == 32'h07f80137);
    always @* assume (i1 == 32'hf8010113);
    always @* assume (i2 == 32'h010101b7);
    always @* assume (i3 == 32'h10118193);
    always @* assume (i4 == 32'h0031008b);
    always @* assume (i5 == 32'h0031008b);
    always @* assume (i6 == 32'h00000013);
    always @* assume (i7 == 32'h00000013);
`endif

    // ---- the required operand, and the operand actually presented ----
    wire        ex_writes_rd = m_ex_mem_reg_write && (m_ex_mem_rd != 5'b0);
    wire        ex_writes_id_rd = ex_writes_rd && (m_ex_mem_rd == m_id_ex_rd);
    wire [31:0] ex_wb_value = m_ex_mem_jump ? (m_ex_mem_pc + 32'd4) :
                              m_ex_mem_mem_to_reg ? mem_data : m_ex_mem_alu_result;

    wire is_dotp_in_ex = (m_id_ex_alu_op == 5'b10010) && m_id_ex_reg_write;

    // ------------------------------------------------------------------ P4
    // A dependent reader of rd one cycle behind a DOTP must see the new value.
    assert property (!(is_dotp_in_ex && ex_writes_id_rd) || (m_acc_fwd == ex_wb_value));

    // ---------------------------------------------------------------- covers
    // non-vacuity checks, in the order the chain of reasoning runs
    always @* cover (cyc == 4'd3);                              // clock is running
    always @* cover (wb_have_inst);                             // instructions retire
    always @* cover (m_if_id_instr[6:0] == 7'b0001011);         // DOTP is fetched
    always @* cover (is_dotp_in_ex);                            // DOTP is in EX
    always @* cover (is_dotp_in_ex && ex_writes_id_rd);         // antecedent fires
    // and the latched copy is genuinely stale there, i.e. the forwarding path is
    // doing work rather than restating a tautology
    always @* cover (is_dotp_in_ex && ex_writes_id_rd && (m_acc_fwd != m_id_ex_acc));

endmodule
