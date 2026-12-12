// ============================================================================
// p_s3s4_top.sv — the S3 / S4 investigation harness.
//
// Three property groups, selected at compile time:
//
//   G_S3S4_FWD    LOAD -> DOTP operand forwarding, one dependency per variant
//                 (DEP_RS1 / DEP_RS2 / DEP_ACC).  When the producer of a DOTP
//                 operand is a LOAD, the value presented to the ALU must be the
//                 *loaded* data, never the load's own address
//                 (EX_MEM_ALU_RESULT).
//   G_S3S4_BUBBLE a stall bubble must not look like a real instruction: it must
//                 not decode as a store, must not be presented as a writeback,
//                 and must not feed the store-data forwarding path (which is
//                 keyed on rd and does NOT consult reg_write).
//   G_S3S4_WB     debug_wb_have_inst must describe the same slot as
//                 debug_wb_ena / debug_wb_pc / debug_wb_reg / debug_wb_value.
//
// The clock is a free input: one BMC step is one arbitrary edge for all state,
// which is a superset of real behaviour and sound for safety properties.  The
// harness therefore states its own power-on sequence (reset in cycle 0) and
// gates every assertion on `running`, exactly as the earlier P3/P4/P5 harnesses
// do.  Nothing here assumes a value the RTL does not provide.
//
// Compile with one of:
//   -DG_S3S4_FWD -DCONCRETE_LOADUSE -DDEP_RS1   (or DEP_RS2 / DEP_ACC)
//   -DG_S3S4_BUBBLE
//   -DG_S3S4_WB
// ============================================================================

module p_s3s4_top (
        input        clk,
        input        rst,
        input [31:0] mem_data,
        input [31:0] i0, i1, i2, i3, i4, i5, i6, i7
    );

    // ---------------------------------------------------------- power-on
    // ---- power-on sequence -------------------------------------------------
    // The core resets its pipeline through an *asynchronous* reset
    // (`always @(posedge clk or posedge rst)`).  If rst is simply held high in
    // step 0 there is no 0->1 edge at the very first state and the reset may
    // never fire, leaving every flip-flop at an unconstrained initial value that
    // the two instances do not agree on.  So rst is driven with a real rising
    // edge at step 1, held for one step, and `running` only comes on after the
    // reset has propagated.
    reg [3:0] cyc = 4'd0;
    always @(posedge clk) cyc <= cyc + 4'd1;
    always @* assume (rst == (cyc == 4'd1));
    wire running = (cyc >= 4'd3);

    // --------------------------------------- 8-word symbolic instruction ROM
    wire [2:0]  idx;
    wire [31:0] instr;
    assign idx   = m_pc[4:2];
    assign instr = (idx == 3'd0) ? i0 : (idx == 3'd1) ? i1 : (idx == 3'd2) ? i2 :
                   (idx == 3'd3) ? i3 : (idx == 3'd4) ? i4 : (idx == 3'd5) ? i5 :
                   (idx == 3'd6) ? i6 : i7;

    // ------------------------------------------- the monitored core + wires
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

`ifdef CONCRETE_LOADUSE
    // LOAD -> DOTP, one dependency per variant.
    //   i0  lw   x5, 0(x1)       producer (mem_to_reg, writes x5)
    //   i1  dotp x7, x5, x8      consumer, rs1          (DEP_RS1)
    //   i2  dotp x7, x8, x5      consumer, rs2          (DEP_RS2)
    //   i3  dotp x5, x8, x9      consumer, accumulator  (DEP_ACC)
    always @* assume (i0 == 32'h0000a283);   // lw   x5, 0(x1)
`ifdef DEP_RS1
    always @* assume (i1 == 32'h0054038b);   // dotp x7, x5, x8
`else
    always @* assume (i1 == 32'h00000013);
`endif
`ifdef DEP_RS2
    always @* assume (i2 == 32'h0082838b);   // dotp x7, x8, x5
`else
    always @* assume (i2 == 32'h00000013);
`endif
`ifdef DEP_ACC
    always @* assume (i3 == 32'h0092828b);   // dotp x5, x8, x9
`else
    always @* assume (i3 == 32'h00000013);
`endif
    always @* assume (i4 == 32'h00000013);
    always @* assume (i5 == 32'h00000013);
    always @* assume (i6 == 32'h00000013);
    always @* assume (i7 == 32'h00000013);
`endif

    // ------------------------------------------------------------- prologue
    always @* cover (cyc == 5'd3);
    always @* cover (wb_have_inst);
    always @* cover (m_id_ex_mem_read);
    always @* cover (m_stall);

    // ------------------------------------------------- shared decode helpers
    // opcode 0100011 = SW; 0000011 = LW; custom-0 with funct3=000 = DOTP
    wire dec_sw   = (m_id_ex_instr[6:0] == 7'b0100011);
    wire dec_swid = (m_if_id_instr[6:0] == 7'b0100011);

    // ======================================================== G_S3S4_FWD
    // mem_data is a free input.  A LOAD producer supplies mem_data in the cycle
    // it sits in EX/MEM, and the registered copy of it in the following cycle
    // (when it has moved to MEM/WB).
    reg [31:0] g_mem_data_d1;
    always @(posedge clk) g_mem_data_d1 <= mem_data;

    wire ex_mem_is_load = m_ex_mem_mem_to_reg;
    wire mem_wb_is_load = m_mem_wb_mem_to_reg;

    wire ex_mem_writes  = m_ex_mem_reg_write && (m_ex_mem_rd != 5'b0);
    wire mem_wb_writes  = m_mem_wb_reg_write && (m_mem_wb_rd != 5'b0);

`ifdef G_S3S4_FWD
    // ---- rs1 ----
    wire rs1_hit_ex = !m_id_ex_alu_pc_select && ex_mem_writes && (m_ex_mem_rd == m_id_ex_rs1_addr);
    wire rs1_hit_me = !m_id_ex_alu_pc_select && !rs1_hit_ex && mem_wb_writes && (m_mem_wb_rd == m_id_ex_rs1_addr);
    always @* assert (!running || !rs1_hit_ex || !ex_mem_is_load || (m_alu_a == mem_data));
    always @* assert (!running || !rs1_hit_me || !mem_wb_is_load || (m_alu_a == g_mem_data_d1));
    always @* assert (!running || !rs1_hit_ex || !ex_mem_is_load
                      || (m_alu_a != m_ex_mem_alu_result) || (mem_data == m_ex_mem_alu_result));
    always @* cover (running && rs1_hit_ex && ex_mem_is_load);
    always @* cover (running && rs1_hit_me && mem_wb_is_load);

    // ---- rs2 ----
    wire rs2_hit_ex = !m_id_ex_alu_src && ex_mem_writes && (m_ex_mem_rd == m_id_ex_rs2_addr);
    wire rs2_hit_me = !m_id_ex_alu_src && !rs2_hit_ex && mem_wb_writes && (m_mem_wb_rd == m_id_ex_rs2_addr);
    always @* assert (!running || !rs2_hit_ex || !ex_mem_is_load || (m_alu_b == mem_data));
    always @* assert (!running || !rs2_hit_me || !mem_wb_is_load || (m_alu_b == g_mem_data_d1));
    always @* assert (!running || !rs2_hit_ex || !ex_mem_is_load
                      || (m_alu_b != m_ex_mem_alu_result) || (mem_data == m_ex_mem_alu_result));
    always @* cover (running && rs2_hit_ex && ex_mem_is_load);
    always @* cover (running && rs2_hit_me && mem_wb_is_load);

    // ---- accumulator: rd is a source of DOTP ----
    wire is_dotp_in_ex = (m_id_ex_alu_op == 5'b10010) && m_id_ex_reg_write;
    wire acc_hit_ex = is_dotp_in_ex && ex_mem_writes && (m_ex_mem_rd == m_id_ex_rd);
    wire acc_hit_me = is_dotp_in_ex && !acc_hit_ex && mem_wb_writes && (m_mem_wb_rd == m_id_ex_rd);
    always @* assert (!running || !acc_hit_ex || !ex_mem_is_load || (m_acc_fwd == mem_data));
    always @* assert (!running || !acc_hit_me || !mem_wb_is_load || (m_acc_fwd == g_mem_data_d1));
    always @* assert (!running || !acc_hit_ex || !ex_mem_is_load
                      || (m_acc_fwd != m_ex_mem_alu_result) || (mem_data == m_ex_mem_alu_result));
    always @* cover (running && acc_hit_ex && ex_mem_is_load);
    always @* cover (running && acc_hit_me && mem_wb_is_load);
`endif

    // ====================================================== G_S3S4_BUBBLE
    // A stall bubble is born in ID/EX at the posedge where m_stall is high, then
    // walks EX/MEM -> MEM/WB.  Note the bubble keeps the *stale* datapath fields
    // (rd, rs1/rs2 addrs, INSTR, ALU_OP) because the RTL only clears control.
    reg g_bub_idex, g_bub_exmem, g_bub_memwb;
    always @(posedge clk) begin
        if (rst) begin
            g_bub_idex  <= 1'b0;
            g_bub_exmem <= 1'b0;
            g_bub_memwb <= 1'b0;
        end else begin
            g_bub_idex  <= m_stall;
            g_bub_exmem <= g_bub_idex;
            g_bub_memwb <= g_bub_exmem;
        end
    end

`ifdef G_S3S4_BUBBLE
    // (a) a bubble must not be presented as a writeback at all
    always @* assert (!running || !g_bub_memwb || (!wb_ena && !wb_have_inst));
    // (b) a bubble must not decode as a store (its INSTR word is stale)
    always @* assert (!running || !g_bub_memwb || !wb_sw);
    // (c) a bubble must not feed the store-data forwarding path.  That path is
    //     keyed on EX_MEM_RD and does NOT consult EX_MEM_REG_WRITE, so a bubble
    //     carrying a stale rd can hijack a real store's data.
    wire store_in_ex      = dec_sw && !g_bub_idex;
    wire bub_prod_of_rs2  = g_bub_exmem && (m_ex_mem_rd != 5'b0)
                            && (m_ex_mem_rd == m_id_ex_rs2_addr);
    always @* assert (!running || !store_in_ex || !bub_prod_of_rs2);
    always @* assert (!running || !store_in_ex || !g_bub_memwb
                      || (m_mem_wb_rd == 5'b0) || (m_mem_wb_rd != m_id_ex_rs2_addr));
    // (d) no double writeback from a bubble slot
    always @* assert (!running || !g_bub_memwb || !m_mem_wb_reg_write);
    // (e) a bubble in IF/ID (after a flush) must not keep a real opcode either
    always @* assert (!running || !m_flush || (m_instr_new == 32'h00000013));

    always @* cover (running && g_bub_memwb);
    always @* cover (running && g_bub_memwb && wb_sw);            // CEX for (b)
    always @* cover (running && store_in_ex && bub_prod_of_rs2);  // CEX for (c)
`endif

    // ========================================================= G_S3S4_WB
    // debug_wb_ena / pc / reg / value come from MEM_WB; debug_wb_have_inst comes
    // from WB_* which is one register older.  If that skew is real, a cycle
    // exists with wb_ena=1 and wb_have_inst=0.
`ifdef G_S3S4_WB
    always @* assert (!running || !wb_ena || wb_have_inst);
    always @* assert (!running || !wb_sw  || wb_have_inst);
    always @* assert (!running || wb_have_inst || (!wb_ena && !wb_sw));
    always @* cover (running && wb_ena);
    always @* cover (running && wb_ena && !wb_have_inst);          // the CEX
    always @* cover (running && wb_have_inst && !wb_ena);
`endif

endmodule
