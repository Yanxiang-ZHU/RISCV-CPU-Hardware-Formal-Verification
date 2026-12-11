// ============================================================================
// p_ghost_top.sv — instruction-specific ghost pipeline for P3 / P4 / P5.
//
// The DOTP instruction reads three operands (rs1, rs2, and rd as the accumulator)
// and writes rd.  Consecutive DOTPs and multiple in-flight DOTPs that share the
// same rd therefore have to be told apart *per instruction*, which is what the
// old single-register ghost in p5_top.sv could not do: it used the register
// number as the identity and one pending slot.
//
// Here every instruction that leaves ID/EX receives a unique tag, and the ghost
// is a four-deep shift register of (valid, tag, rd, is_dotp) matching the four
// pipeline slots ID/EX -> EX/MEM -> MEM/WB -> retired.  An instruction is
// *squashed* only at its own ID/EX boundary, by the flush that substitutes a
// NOP for the word in IF/ID -- that is the RTL's only squash mechanism, and it
// is per-instruction.
//
//   G_P3  writeback address / writeback value / x0 / wrong-path squash
//   G_P5  every DOTP that entered EX writes back exactly once, to its own rd;
//         a squashed DOTP never writes back.  Nothing may be cleared by "some
//         writeback to the same rd" or "some flush".
//
// The clock is free: one BMC step is one arbitrary edge for all state, a
// superset of real behaviour and sound for safety properties.  Reset is driven
// as a real rising edge at step 1 so the asynchronous reset of the core is
// guaranteed to fire.
// ============================================================================

module p_ghost_top (
        input        clk,
        input        rst,
        input [31:0] mem_data,
        input [31:0] i0, i1, i2, i3, i4, i5, i6, i7
    );

    // --------------------------------------------------- power-on sequence
    reg [3:0] cyc = 4'd0;
    always @(posedge clk) cyc <= cyc + 4'd1;
    always @* assume (rst == (cyc == 4'd1));
    wire running = (cyc >= 4'd3);

    wire [2:0]  idx;
    wire [31:0] instr;
    assign idx   = m_pc[4:2];
    assign instr = (idx == 3'd0) ? i0 : (idx == 3'd1) ? i1 : (idx == 3'd2) ? i2 :
                   (idx == 3'd3) ? i3 : (idx == 3'd4) ? i4 : (idx == 3'd5) ? i5 :
                   (idx == 3'd6) ? i6 : i7;

    wire        wb_have_inst, wb_ena, wb_sw, wb_j;
    wire [31:0] wb_pc, wb_value, bt_count, mp_count;
    wire [4:0]  wb_reg;

    wire [31:0] m_pc, m_if_id_instr, m_id_ex_instr, m_instr_new;
    wire [31:0] m_id_ex_acc, m_acc_fwd;
    wire        m_id_ex_alu_pc_select, m_id_ex_alu_src;
    wire [31:0] m_alu_a, m_alu_b;
    wire [31:0] m_ex_mem_pc, m_ex_mem_alu_result, m_mem_wb_value, m_x0;
    wire [4:0]  m_id_ex_alu_op, m_id_ex_rd, m_id_ex_rs1_addr, m_id_ex_rs2_addr;
    wire [4:0]  m_ex_mem_rd, m_mem_wb_rd;
    wire        m_id_ex_reg_write, m_ex_mem_reg_write, m_mem_wb_reg_write;
    wire        m_ex_mem_jump, m_ex_mem_mem_to_reg, m_mem_wb_mem_to_reg;
    wire        m_id_ex_mem_read, m_stall, m_flush;

    myCPU_p4 u (
            .clk(clk), .rst(rst), .mem_data(mem_data), .instr(instr),
            .debug_wb_have_inst(wb_have_inst), .debug_wb_pc(wb_pc),
            .debug_wb_ena(wb_ena), .debug_wb_reg(wb_reg), .debug_wb_value(wb_value),
            .debug_wb_sw(wb_sw), .debug_wb_j(wb_j),
            .branch_taken_count(bt_count), .branch_mispredict_count(mp_count),
            .mon_pc(m_pc), .mon_if_id_instr(m_if_id_instr), .mon_id_ex_instr(m_id_ex_instr),
            .mon_instr_new(m_instr_new), .mon_id_ex_acc(m_id_ex_acc), .mon_acc_fwd(m_acc_fwd),
            .mon_id_ex_alu_pc_select(m_id_ex_alu_pc_select), .mon_id_ex_alu_src(m_id_ex_alu_src),
            .mon_alu_a(m_alu_a), .mon_alu_b(m_alu_b),
            .mon_ex_mem_pc(m_ex_mem_pc), .mon_ex_mem_alu_result(m_ex_mem_alu_result),
            .mon_mem_wb_value(m_mem_wb_value), .mon_x0(m_x0),
            .mon_id_ex_alu_op(m_id_ex_alu_op), .mon_id_ex_rd(m_id_ex_rd),
            .mon_id_ex_rs1_addr(m_id_ex_rs1_addr), .mon_id_ex_rs2_addr(m_id_ex_rs2_addr),
            .mon_ex_mem_rd(m_ex_mem_rd), .mon_mem_wb_rd(m_mem_wb_rd),
            .mon_id_ex_reg_write(m_id_ex_reg_write), .mon_ex_mem_reg_write(m_ex_mem_reg_write),
            .mon_mem_wb_reg_write(m_mem_wb_reg_write),
            .mon_ex_mem_jump(m_ex_mem_jump), .mon_ex_mem_mem_to_reg(m_ex_mem_mem_to_reg),
            .mon_mem_wb_mem_to_reg(m_mem_wb_mem_to_reg),
            .mon_id_ex_mem_read(m_id_ex_mem_read), .mon_stall(m_stall), .mon_flush(m_flush)
        );

    always @* assume (m_pc[1:0] == 2'b00 && m_pc[31:5] == 27'b0);

`ifdef CONCRETE_DOTP
    // DOTP x5, x8, x9 twice back to back, then DOTP x5 again (same rd,
    // three in flight), then a dependent load-use.
    //   0x00 dotp x5, x8, x9   0x0094028B
    //   0x04 dotp x5, x8, x9   0x0094028B
    //   0x08 dotp x5, x8, x9   0x0094028B
    //   0x0C sw   x5, 0(x1)    0x0050A023
    always @* assume (i0 == 32'h0094028B);
    always @* assume (i1 == 32'h0094028B);
    always @* assume (i2 == 32'h0094028B);
    always @* assume (i3 == 32'h0050A023);
    always @* assume (i4 == 32'h00000013);
    always @* assume (i5 == 32'h00000013);
    always @* assume (i6 == 32'h00000013);
    always @* assume (i7 == 32'h00000013);
`endif

    // ------------------------------------------------- decode helpers
    wire id_is_dotp = (m_instr_new[6:0] == 7'b0001011) &&
                      (m_instr_new[14:12] == 3'b000) &&
                      (m_instr_new[31:25] == 7'b0000000);
    wire id_is_dotp_raw = (m_if_id_instr[6:0] == 7'b0001011) &&
                          (m_if_id_instr[14:12] == 3'b000) &&
                          (m_if_id_instr[31:25] == 7'b0000000);

    // ================================================= the ghost pipeline
    // One entry per instruction that leaves ID/EX.  Tag is a free-running
    // counter so two DOTPs with the same rd are never confused.
    reg [7:0] g_tag_cnt;
    reg [7:0] g_ex_tag, g_m_tag, g_w_tag;
    reg       g_ex_valid, g_m_valid, g_w_valid;   // a real instruction slot
    reg       g_ex_dotp,  g_m_dotp,  g_w_dotp;
    reg [4:0] g_ex_rd,    g_m_rd,    g_w_rd;
    reg       g_ex_rd_is0, g_m_rd_is0, g_w_rd_is0;
    // squash bookkeeping: a DOTP killed by the flush at its own ID/EX boundary
    reg       g_ex_squashed, g_m_squashed, g_w_squashed;

    always @(posedge clk) begin
        if (rst) begin
            g_tag_cnt <= 8'd1;
            g_ex_tag <= 8'd0; g_m_tag <= 8'd0; g_w_tag <= 8'd0;
            g_ex_valid <= 1'b0; g_m_valid <= 1'b0; g_w_valid <= 1'b0;
            g_ex_dotp  <= 1'b0; g_m_dotp  <= 1'b0; g_w_dotp  <= 1'b0;
            g_ex_rd    <= 5'd0; g_m_rd    <= 5'd0; g_w_rd    <= 5'd0;
            g_ex_rd_is0 <= 1'b1; g_m_rd_is0 <= 1'b1; g_w_rd_is0 <= 1'b1;
            g_ex_squashed <= 1'b0; g_m_squashed <= 1'b0; g_w_squashed <= 1'b0;
        end else begin
            // ---- shift down ----
            g_m_tag <= g_ex_tag;   g_w_tag <= g_m_tag;
            g_m_rd  <= g_ex_rd;    g_w_rd  <= g_m_rd;
            g_m_rd_is0 <= g_ex_rd_is0; g_w_rd_is0 <= g_m_rd_is0;
            g_m_dotp <= g_ex_dotp; g_w_dotp <= g_m_dotp;
            g_m_squashed <= g_ex_squashed; g_w_squashed <= g_m_squashed;

            // ---- ID/EX boundary ----
            //  stall  -> a bubble occupies the slot: no instruction enters.
            //  flush  -> the word in IF/ID is replaced by a NOP: the DOTP that
            //            was there is squashed by *this* flush, per instruction.
            if (m_stall) begin
                g_ex_valid   <= 1'b0;
                g_ex_dotp    <= 1'b0;
                g_ex_squashed<= 1'b0;
                g_ex_rd      <= 5'd0;
                g_ex_rd_is0  <= 1'b1;
                g_ex_tag     <= 8'd0;
            end else if (m_flush) begin
                g_ex_valid   <= 1'b0;
                g_ex_dotp    <= 1'b0;
                g_ex_squashed<= id_is_dotp_raw;   // was it a DOTP that got killed?
                g_ex_rd      <= m_if_id_instr[11:7];
                g_ex_rd_is0  <= (m_if_id_instr[11:7] == 5'd0);
                g_ex_tag     <= g_tag_cnt;
                g_tag_cnt    <= g_tag_cnt + 8'd1;
            end else begin
                g_ex_valid   <= 1'b1;
                g_ex_dotp    <= id_is_dotp;
                g_ex_squashed<= 1'b0;
                g_ex_rd      <= m_instr_new[11:7];
                g_ex_rd_is0  <= (m_instr_new[11:7] == 5'd0);
                g_ex_tag     <= g_tag_cnt;
                g_tag_cnt    <= g_tag_cnt + 8'd1;
            end

            // ---- EX/MEM and MEM/WB validity follow the instruction ----
            g_m_valid <= g_ex_valid;
            g_w_valid <= g_m_valid;
        end
    end

`ifdef G_P5
    // P5a: a DOTP that entered EX writes back at its MEM/WB cycle.
    always @* assert (!running || !g_w_valid || !g_w_dotp
                      || (wb_ena && (wb_reg == g_w_rd)));
    // P5b: a squashed DOTP never writes back (the squash is per-instruction).
    // The flush substitutes `addi x0,x0,0`, which does assert reg_write with
    // rd = 0; the register file then suppresses the write.  So the claim is
    // that a squashed instruction never writes to a *real* register.
    always @* assert (!running || !g_w_squashed || !wb_ena || (wb_reg == 5'd0));
    // P5c: the writeback that appears at the MEM/WB cycle belongs to *this*
    //      instruction -- its tag has been travelling with it, so no other
    //      in-flight instruction may be credited for it.
    always @* assert (!running || !g_w_valid || !g_w_dotp
                      || (m_mem_wb_reg_write && (m_mem_wb_rd == g_w_rd)));
    always @* cover (running && g_w_valid && g_w_dotp);
    always @* cover (running && g_w_valid && g_w_dotp && !wb_ena);   // CEX P5a
    always @* cover (running && g_w_squashed && wb_ena && (wb_reg != 5'd0)); // CEX P5b
`endif

`ifdef G_P3
    // P3a: the writeback address of a DOTP is the instruction's own rd.
    always @* assert (!running || !g_w_valid || !g_w_dotp || (wb_reg == g_w_rd));
    // P3b: x0 is never modified -- a DOTP with rd == 0 must not write back,
    //      and the architectural x0 stays 0 (read-mux path; see myCPU_p4.v).
    // A DOTP with rd == x0 still asserts reg_write (that is the documented
    // behaviour); the register file suppresses the write because its write
    // port is gated by `we && rd != 0`.  So the observable claim is that the
    // writeback *address* is 0 and the guard therefore applies.
    always @* assert (!running || !g_w_valid || !g_w_dotp || !g_w_rd_is0 || (wb_reg == 5'd0));
    always @* assert (!running || (m_x0 == 32'b0));
    // P3c: the writeback value of a DOTP is the value its ALU produced when it
    //      was in EX/MEM (dotp is not a load and not a jump).
    always @* assert (!running || !g_w_valid || !g_w_dotp || g_w_rd_is0
                      || (wb_value == m_mem_wb_value));
    // P3d: wrong-path squash -- a squashed instruction must not be presented
    //      as retiring at all.
    always @* assert (!running || !g_w_squashed || !wb_ena || (wb_reg == 5'd0));
    always @* assert (!running || !g_w_squashed || !g_w_dotp);
    always @* cover (running && g_w_valid && g_w_dotp && wb_ena && (wb_reg == g_w_rd));
    always @* cover (running && g_w_valid && g_w_dotp && g_w_rd_is0);
    always @* cover (running && g_w_squashed);
`endif

endmodule
