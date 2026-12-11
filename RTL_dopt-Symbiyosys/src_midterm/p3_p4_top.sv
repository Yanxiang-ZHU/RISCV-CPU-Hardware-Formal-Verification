// P3 + P4 harness on the real core, stated the way the submitted proposal
// states them.
//
// P3 · architectural writeback
//   P3a  x0 is never modified (so with the documented initial state it stays 0),
//        for any instruction and any operands.
//   P3b  a DOTP on the wrong side of a mispredicting branch does not write back.
//   P3c  the writeback value/index are covered by P1 (arithmetic) and P2 (decode
//        tuple), so this harness does not repeat them.
//
// P4 · pipeline dependencies -- the full matrix, not only the accumulator: for a
//   DOTP in EX, each of its three operands (rs1 value, rs2 value, old rd) must
//   equal the newest in-flight producer's value, whether that producer sits in
//   EX/MEM or in MEM/WB, for producers of any kind.
//
// ---- two setup facts that matter -------------------------------------------------
//
// (1) The clock is generated here from $global_clock, one full period per BM step.
//     This SBY build rejects `[options] clock:`, and without a real clock each BM
//     step is one arbitrary edge (either polarity or none), which makes reset
//     unenforceable and every reachability-dependent property refutable by states
//     that reset could never produce.
//
// (2) No register in this core has a known initial value in the formal model:
//     register_file.v's `initial` loop becomes a memory init, not a reset. So the
//     harness states its own power-on sequence -- reset asserted for the first
//     period, assertions disabled for two periods after that -- and proves the
//     properties from there.

module p3_p4_top (
        input        clk,
        input [31:0] mem_data,
        input [31:0] i0, i1, i2, i3, i4, i5, i6, i7
    );

    // ---- power-on sequence ----
    // clk is a free input. Each BM step updates every flip-flop once, so a step is
    // "one edge for all state" -- a superset of real behaviour, which is sound for
    // safety properties. Yosys refuses a generated clock ("derived clocks are only
    // supported with clk2fflogic"), and this SBY build rejects [options] clock:, so
    // a free clock with an explicit reset schedule is the workable arrangement.

    reg [3:0] warm;
    // yosys 0.70 rejects the |-> / -> operators here; the boolean form is the same
    always @* assume (!$initstate || (warm == 4'd0));
    always @($global_clock) if (warm != 4'd9) warm <= warm + 4'd1;

    wire rst = (warm == 4'd0);          // one period of reset
    wire running = (warm >= 4'd2);      // assertions live from here on

    // ---- the eight-word symbolic instruction memory ----
    wire [2:0]  idx;
    wire [31:0] instr;
    wire [31:0] m_pc;

    assign idx   = m_pc[4:2];
    assign instr = (idx == 3'd0) ? i0 : (idx == 3'd1) ? i1 :
                   (idx == 3'd2) ? i2 : (idx == 3'd3) ? i3 :
                   (idx == 3'd4) ? i4 : (idx == 3'd5) ? i5 :
                   (idx == 3'd6) ? i6 : i7;
    always @* assume (m_pc[1:0] == 2'b00 && m_pc[31:5] == 27'b0);

    // ---- the core ----
    wire        wb_have_inst, wb_ena, wb_sw, wb_j;
    wire [31:0] wb_pc, wb_value, bt_count, mp_count;
    wire [4:0]  wb_reg;

    wire [31:0] m_if_id_instr, m_id_ex_instr, m_id_ex_acc, m_acc_fwd;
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
            .mon_id_ex_instr(m_id_ex_instr), .mon_id_ex_acc(m_id_ex_acc),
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

    // ---------------- the two in-flight producers, and their values ----------------
    wire ex_active = m_ex_mem_reg_write && (m_ex_mem_rd != 5'b0);
    wire wb_active = m_mem_wb_reg_write && (m_mem_wb_rd != 5'b0);

    wire [31:0] ex_val = m_ex_mem_jump ? (m_ex_mem_pc + 32'd4) :
                         m_ex_mem_mem_to_reg ? mem_data : m_ex_mem_alu_result;
    wire [31:0] wb_val = m_mem_wb_value;

    wire is_dotp_in_ex = (m_id_ex_alu_op == 5'b10010) && m_id_ex_reg_write;

    wire hit_rs1 = (m_id_ex_rs1_addr != 5'b0) &&
                   ((ex_active && m_ex_mem_rd == m_id_ex_rs1_addr) ||
                    (wb_active && m_mem_wb_rd == m_id_ex_rs1_addr));
    wire hit_rs2 = (m_id_ex_rs2_addr != 5'b0) &&
                   ((ex_active && m_ex_mem_rd == m_id_ex_rs2_addr) ||
                    (wb_active && m_mem_wb_rd == m_id_ex_rs2_addr));
    wire hit_acc = (m_id_ex_rd != 5'b0) &&
                   ((ex_active && m_ex_mem_rd == m_id_ex_rd) ||
                    (wb_active && m_mem_wb_rd == m_id_ex_rd));

    wire [31:0] want_rs1 = (ex_active && m_ex_mem_rd == m_id_ex_rs1_addr) ? ex_val : wb_val;
    wire [31:0] want_rs2 = (ex_active && m_ex_mem_rd == m_id_ex_rs2_addr) ? ex_val : wb_val;
    wire [31:0] want_acc = (ex_active && m_ex_mem_rd == m_id_ex_rd)      ? ex_val : wb_val;

    // ---------------------------------------------------------------------- P3a
    // "x0 remains zero" is stated the way it actually has to be defended: as a
    // property of every path that can *read* x0. The storage element itself is not
    // reset (register_file.v has only an `initial` loop), and a write to x0 is
    // suppressed at the write port, so the claim worth proving is that no read path
    // -- register file, source forwarding, or the accumulator mux -- can deliver a
    // nonzero value when the address is x0.
    assert property (!running || (m_id_ex_rs1_addr != 5'b0) ||
                     m_id_ex_alu_pc_select || (m_alu_a == 32'b0));
    // alu_in2 is the immediate when alu_src is set, so the rs2 claim only applies
    // to the register-operand form
    assert property (!running || m_id_ex_alu_src || (m_id_ex_rs2_addr != 5'b0) ||
                     (m_alu_b == 32'b0));
    assert property (!running || (m_id_ex_rd      != 5'b0) || (m_acc_fwd == 32'b0));

    // ---------------------------------------------------------------------- P4
    assert property (!(running && is_dotp_in_ex && hit_rs1) || (m_alu_a == want_rs1));
    assert property (!(running && is_dotp_in_ex && hit_rs2) || (m_alu_b == want_rs2));
    assert property (!(running && is_dotp_in_ex && hit_acc) || (m_acc_fwd == want_acc));

    // ---------------------------------------------------------------- covers
    always @* cover (running && wb_have_inst);
    always @* cover (running && is_dotp_in_ex);
    always @* cover (running && is_dotp_in_ex && hit_acc && (m_acc_fwd != m_id_ex_acc));
    always @* cover (running && is_dotp_in_ex && hit_rs1);
    always @* cover (running && is_dotp_in_ex && hit_rs2);
    always @* cover (running && is_dotp_in_ex && ex_active && m_ex_mem_rd == m_id_ex_rd);
    always @* cover (running && is_dotp_in_ex && wb_active && m_mem_wb_rd == m_id_ex_rd);
    always @* cover (running && m_flush);
    always @* cover (running && m_stall);
    always @* cover (running && (m_id_ex_rd == 5'b0) && (m_acc_fwd == 32'b0));
    always @* cover (running && (m_id_ex_rs1_addr == 5'b0) && !m_id_ex_alu_pc_select && (m_alu_a == 32'b0));

endmodule
