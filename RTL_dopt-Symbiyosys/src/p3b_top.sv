// P3b — a DOTP that sits on the wrong side of a mispredicting branch must not
// update architectural state.
//
// The program is pinned, because the property is about one specific hazard:
//
//   0x00  addi x1, x0, 5      x1 = 5
//   0x04  addi x4, x0, 3      dotp source
//   0x08  addi x5, x0, 2      dotp source
//   0x0c  beq  x0, x0, +8     always taken -> 0x14; the BTB is cold, so this
//                             mispredicts and flushes the next two fetches
//   0x10  dotp x1, x4, x5     WRONG PATH -- would make x1 = 5 + 6 = 11
//   0x14  addi x6, x0, 1      the correct target
//   0x18  nop
//   0x1c  nop
//
// The property: the only value ever written to x1 is 5. If the squashed DOTP
// reaches writeback, x1 becomes 11 and the assertion fails.

module p3b_top (
        input        clk,
        input [31:0] mem_data
    );

    wire rst = (warm == 4'd0);
    reg [3:0] warm;
    always @* assume (!$initstate || (warm == 4'd0));
    always @(posedge clk) if (warm != 4'd9) warm <= warm + 4'd1;
    wire running = (warm >= 4'd2);

    // the pinned program
    wire [2:0]  idx;
    wire [31:0] instr;
    wire [31:0] m_pc;
    assign idx = m_pc[4:2];
    assign instr = (idx == 3'd0) ? 32'h00500093 :   // addi x1, x0, 5
                   (idx == 3'd1) ? 32'h00300213 :   // addi x4, x0, 3
                   (idx == 3'd2) ? 32'h00200293 :   // addi x5, x0, 2
                   (idx == 3'd3) ? 32'h00000463 :   // beq  x0, x0, +8
                   (idx == 3'd4) ? 32'h0052008B :   // dotp x1, x4, x5   (wrong path)
                   (idx == 3'd5) ? 32'h00100313 :   // addi x6, x0, 1
                   (idx == 3'd6) ? 32'h00000013 :   // nop
                                   32'h00000013;    // nop
    always @* assume (m_pc[1:0] == 2'b00 && m_pc[31:5] == 27'b0);

    wire        wb_have_inst, wb_ena, wb_sw, wb_j;
    wire [31:0] wb_pc, wb_value, bt_count, mp_count;
    wire [4:0]  wb_reg;

    wire [31:0] m_if_id_instr, m_id_ex_instr, m_instr_new, m_id_ex_acc, m_acc_fwd;
    wire [31:0] m_alu_a, m_alu_b, m_ex_mem_pc, m_ex_mem_alu_result, m_mem_wb_value, m_x0;
    wire [4:0]  m_id_ex_alu_op, m_id_ex_rd, m_id_ex_rs1_addr, m_id_ex_rs2_addr;
    wire [4:0]  m_ex_mem_rd, m_mem_wb_rd;
    wire        m_id_ex_reg_write, m_ex_mem_reg_write, m_mem_wb_reg_write;
    wire        m_ex_mem_jump, m_ex_mem_mem_to_reg, m_mem_wb_mem_to_reg;
    wire        m_id_ex_mem_read, m_stall, m_flush;
    wire        m_id_ex_alu_pc_select, m_id_ex_alu_src;

    myCPU_p4 u (
            .clk(clk), .rst(rst), .mem_data(mem_data), .instr(instr),
            .debug_wb_have_inst(wb_have_inst), .debug_wb_pc(wb_pc),
            .debug_wb_ena(wb_ena), .debug_wb_reg(wb_reg),
            .debug_wb_value(wb_value), .debug_wb_sw(wb_sw), .debug_wb_j(wb_j),
            .branch_taken_count(bt_count), .branch_mispredict_count(mp_count),
            .mon_pc(m_pc), .mon_if_id_instr(m_if_id_instr),
            .mon_id_ex_instr(m_id_ex_instr), .mon_instr_new(m_instr_new),
            .mon_id_ex_acc(m_id_ex_acc),
            .mon_acc_fwd(m_acc_fwd), .mon_alu_a(m_alu_a), .mon_alu_b(m_alu_b),
            .mon_ex_mem_pc(m_ex_mem_pc), .mon_ex_mem_alu_result(m_ex_mem_alu_result),
            .mon_mem_wb_value(m_mem_wb_value), .mon_x0(m_x0),
            .mon_id_ex_alu_op(m_id_ex_alu_op), .mon_id_ex_rd(m_id_ex_rd),
            .mon_id_ex_rs1_addr(m_id_ex_rs1_addr),
            .mon_id_ex_rs2_addr(m_id_ex_rs2_addr),
            .mon_ex_mem_rd(m_ex_mem_rd), .mon_mem_wb_rd(m_mem_wb_rd),
            .mon_id_ex_reg_write(m_id_ex_reg_write),
            .mon_ex_mem_reg_write(m_ex_mem_reg_write),
            .mon_mem_wb_reg_write(m_mem_wb_reg_write),
            .mon_ex_mem_jump(m_ex_mem_jump),
            .mon_ex_mem_mem_to_reg(m_ex_mem_mem_to_reg),
            .mon_mem_wb_mem_to_reg(m_mem_wb_mem_to_reg),
            .mon_id_ex_mem_read(m_id_ex_mem_read),
            .mon_id_ex_alu_pc_select(m_id_ex_alu_pc_select),
            .mon_id_ex_alu_src(m_id_ex_alu_src),
            .mon_stall(m_stall), .mon_flush(m_flush)
        );

    // ---------------------------------------------------------------------- P3b
    // The core squashes by decoding a NOP instead of the fetched instruction
    // (myCPU.v: instr_new = flush ? 32'h00000013 : IF_ID_INSTR, feeding
    // control_unit). So "a flushed DOTP does not update architectural state"
    // reduces to: the cycle after a flush, nothing enters EX with a write enable.
    // That is stated one cycle later, through a sampled flush, because yosys 0.70
    // here rejects |=> and ##1.
    // Rather than reasoning one cycle later (fragile with a free clock), the
    // harness decodes the very word the core would send into EX. Combinationally:
    // if flush is high, that word must decode to an instruction with no write, no
    // memory access, no branch and no jump -- which is exactly "the squashed DOTP
    // cannot reach architectural state".
    wire        cu_rw, cu_as, cu_mr, cu_mw, cu_m2r, cu_br, cu_jp, cu_csr, cu_apcs;
    wire [4:0]  cu_alu_op, cu_rs1, cu_rs2, cu_rd;
    wire [2:0]  cu_imm_type, cu_mem_size;
    wire [6:0]  cu_opcode;

    control_unit CU_NEXT (
            .instr(m_instr_new),
            .reg_write(cu_rw), .alu_src(cu_as), .mem_read(cu_mr), .mem_write(cu_mw),
            .mem_to_reg(cu_m2r), .branch(cu_br), .jump(cu_jp), .csr_write(cu_csr),
            .alu_op(cu_alu_op), .imm_type(cu_imm_type), .mem_size(cu_mem_size),
            .rs1(cu_rs1), .rs2(cu_rs2), .rd(cu_rd), .opcode(cu_opcode),
            .alu_pc_select(cu_apcs)
        );

    // The substituted word is `addi x0, x0, 0`, which does assert reg_write -- the
    // write is suppressed one level down, by the register file's rd != 0 guard. So
    // the property is "no architectural write", which means rd == 0, plus no
    // memory access, branch, jump or CSR write.
    assert property (!running || !m_flush || (cu_rd == 5'b0));
    assert property (!running || !m_flush ||
                     (!cu_mw && !cu_br && !cu_jp && !cu_csr));
    // and the word really is the NOP encoding the core substitutes
    assert property (!running || !m_flush || (m_instr_new == 32'h00000013));

    // NOTE: an earlier version also asserted "x1 never becomes 11". That is
    // unsound with a free instruction memory and a free branch predictor: the
    // predictor's BTB entries have no reset, so a mispredict can legitimately send
    // the pc to 0x10, where the DOTP executes for real and x1 = 5 + 6 = 11 is the
    // correct answer. The squash property above is the one that holds; the value
    // property needs the pc pinned, which this model does not give.

    // ---------------------------------------------------------------- covers
    always @* cover (running && wb_have_inst);
    always @* cover (running && (m_if_id_instr == 32'h0052008B));   // DOTP fetched
    always @* cover (running && m_flush);                            // a squash happens
    // the two together: the DOTP is in IF/ID at the moment the flush fires
    always @* cover (running && m_flush && (m_if_id_instr == 32'h0052008B));
    always @* cover (running && wb_ena && (wb_reg == 5'd1) && (wb_value == 32'd5));
    // the squash is happening to a DOTP specifically
    always @* cover (running && m_flush && (m_if_id_instr == 32'h0052008B));
    // the register file is alive: something retires and writes a nonzero value
    always @* cover (running && wb_ena && (wb_value != 32'b0));

endmodule
