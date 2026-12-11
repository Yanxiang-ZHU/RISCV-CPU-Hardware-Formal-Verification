// ============================================================================
// p_s3_final.sv — S3, split into what is provable and what is merely suspected.
//
//   G_S3_BUB   the stall bubble must leave a clean ID/EX datapath.  The RTL
//              clears only the nine control fields and leaves PC/RS1/RS2/IMM/
//              RD/RS1_ADDR/RS2_ADDR/ALU_OP holding the previous instruction.
//   G_S3_FWD   the two forwarding paths that do NOT consult REG_WRITE --
//              forward_mem (store data) and forward_jalr (jalr target) -- must
//              not select a slot that is not a genuine register producer.
//   G_S3_STORE the value a store writes to memory must be the value its rs2
//              had, unless a genuine producer of rs2 is in flight.
//
// Clock is free: one BMC step is one arbitrary edge for all state, a superset
// of real behaviour and sound for safety properties.  Reset in cycle 0, all
// assertions gated on `running`.  No assumption is placed on the DUT that it
// does not already impose.
// ============================================================================

module p_s3_final (
        input        clk,
        input        rst,
        input [31:0] mem_data,
        input [31:0] i0, i1, i2, i3, i4, i5, i6, i7
    );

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
    wire        m_id_ex_mem_write;
    wire [31:0] m_id_ex_rs2, m_ex_mem_rs2;
    wire [1:0]  m_forward_mem;
    wire [31:0] m_mem_wb_instr;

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
            .mon_id_ex_mem_read(m_id_ex_mem_read), .mon_stall(m_stall), .mon_flush(m_flush),
            .mon_id_ex_mem_write(m_id_ex_mem_write), .mon_id_ex_rs2(m_id_ex_rs2),
            .mon_ex_mem_rs2(m_ex_mem_rs2), .mon_forward_mem(m_forward_mem),
            .mon_mem_wb_instr(m_mem_wb_instr)
        );

    always @* assume (m_pc[1:0] == 2'b00 && m_pc[31:5] == 27'b0);

`ifdef CONCRETE_STORE
    // 0x00 lw  x26, 0(x1) = 0x0000AD03 ; 0x04 add x5, x26, x0 = 0x000D02B3
    // 0x08 sw  x26, 0(x3) = 0x01A1A023 ; rest = nop
    always @* assume (i0 == 32'h0000AD03);
    always @* assume (i1 == 32'h000D02B3);
    always @* assume (i2 == 32'h01A1A023);
    always @* assume (i3 == 32'h00000013);
    always @* assume (i4 == 32'h00000013);
    always @* assume (i5 == 32'h00000013);
    always @* assume (i6 == 32'h00000013);
    always @* assume (i7 == 32'h00000013);
`endif

    always @* cover (cyc == 5'd3);
    always @* cover (m_stall);
    always @* cover (m_id_ex_mem_write);

    // ------------------------------------------------------- the bubble ghost
    reg g_bub_idex, g_bub_exmem, g_bub_memwb;
    always @(posedge clk) begin
        if (rst) begin
            // No stall has happened yet, so no slot is a bubble.  The empty
            // pipeline after reset is a *reset* slot, which is covered by
            // WB_RST on the debug bus, not by the bubble ghost.
            g_bub_idex <= 1'b0; g_bub_exmem <= 1'b0; g_bub_memwb <= 1'b0;
        end else begin
            g_bub_idex  <= m_stall;
            g_bub_exmem <= g_bub_idex;
            g_bub_memwb <= g_bub_exmem;
        end
    end

`ifdef G_S3_BUB
    // A bubble must not carry any of the datapath fields the RTL leaves stale.
    // This is the direct statement of the commented-out lines in myCPU_p4.v.
    always @* assert (!running || !g_bub_idex
                      || (m_id_ex_rd == 5'b0 && m_id_ex_rs1_addr == 5'b0
                          && m_id_ex_rs2_addr == 5'b0 && m_id_ex_alu_op == 5'b0));
    // and the bubble must not carry a real opcode word downstream
    always @* assert (!running || !g_bub_memwb || (m_mem_wb_instr == 32'h00000013));
    always @* cover (running && g_bub_idex && (m_id_ex_rd != 5'b0));    // the CEX
`endif

`ifdef G_S3_FWD
    // forward_mem and forward_jalr compare rd addresses and never consult
    // REG_WRITE.  A slot that is not a genuine producer must never be chosen.
    wire exmem_prod_now = m_ex_mem_reg_write && (m_ex_mem_rd != 5'b0)
                          && (m_ex_mem_rd == m_id_ex_rs2_addr);
    wire memwb_prod_now = m_mem_wb_reg_write && (m_mem_wb_rd != 5'b0)
                          && (m_mem_wb_rd == m_id_ex_rs2_addr);
    always @* assert (!running || (m_forward_mem != 2'b01) || exmem_prod_now);
    always @* assert (!running || (m_forward_mem != 2'b11) || exmem_prod_now);
    always @* assert (!running || (m_forward_mem != 2'b10) || memwb_prod_now);
    always @* cover (running && (m_forward_mem != 2'b00) && !exmem_prod_now && !memwb_prod_now);
`endif

`ifdef G_S3_STORE
    // store data provenance
    reg        g_store_exmem;
    reg [4:0]  g_rs2addr_exmem;
    reg [31:0] g_rs2val_exmem;
    always @(posedge clk) begin
        if (rst) begin
            g_store_exmem <= 1'b0; g_rs2addr_exmem <= 5'b0; g_rs2val_exmem <= 32'b0;
        end else begin
            g_store_exmem   <= m_id_ex_mem_write;
            g_rs2addr_exmem <= m_id_ex_rs2_addr;
            g_rs2val_exmem  <= m_id_ex_rs2;
        end
    end
    wire exmem_prod = m_ex_mem_reg_write && (m_ex_mem_rd != 5'b0)
                      && (m_ex_mem_rd == g_rs2addr_exmem);
    wire memwb_prod = m_mem_wb_reg_write && (m_mem_wb_rd != 5'b0)
                      && (m_mem_wb_rd == g_rs2addr_exmem);
    wire [31:0] exmem_val = m_ex_mem_jump ? (m_ex_mem_pc + 32'd4)
                           : m_ex_mem_mem_to_reg ? mem_data : m_ex_mem_alu_result;
    wire [31:0] memwb_val = m_mem_wb_value;

    always @* assert (!running || !g_store_exmem
                      || ( exmem_prod && (m_ex_mem_rs2 == exmem_val))
                      || ( !exmem_prod && memwb_prod && (m_ex_mem_rs2 == memwb_val))
                      || ( !exmem_prod && !memwb_prod && (m_ex_mem_rs2 == g_rs2val_exmem)));
    always @* cover (running && g_store_exmem && exmem_prod);
    always @* cover (running && g_store_exmem && !exmem_prod && memwb_prod);
    always @* cover (running && g_store_exmem && !exmem_prod && !memwb_prod
                     && (m_ex_mem_rs2 != g_rs2val_exmem));
`endif


`ifdef G_S4_WB
    // S4: the debug bus must describe one slot.  debug_wb_ena / pc / reg /
    // value come from MEM_WB; debug_wb_have_inst comes from WB_*, which is one
    // register older.  The stall/flush flags are latched at the *same* edge the
    // bubble is created, so they travel one stage ahead of the slot they mark
    // and WB_STALL lands on the MEM/WB slot -- but that has to be checked, not
    // assumed, and the reset path differs.  Two statements:
    //   (a) a bubble at MEM/WB must not be presented as a retiring instruction;
    //   (b) whenever the bus says a writeback is happening, the bus must also
    //       say an instruction is present.
    always @* assert (!running || !g_bub_memwb || !wb_have_inst);
    always @* assert (!running || !wb_ena || wb_have_inst);
    always @* assert (!running || !wb_have_inst || !g_bub_memwb);
    always @* cover (running && g_bub_memwb && wb_have_inst);   // CEX (a)
    always @* cover (running && wb_ena && !wb_have_inst);       // CEX (b)
    always @* cover (running && wb_have_inst && !wb_ena);
`endif

endmodule
