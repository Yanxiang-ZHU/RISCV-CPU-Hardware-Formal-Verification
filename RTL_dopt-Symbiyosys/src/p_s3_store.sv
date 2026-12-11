// ============================================================================
// p_s3_store.sv — S3, stated as the store-data path property.
//
// The RTL keeps the *datapath* fields of ID/EX (rd, rs1/rs2 addrs, rs2 value,
// INSTR) when it inserts a stall bubble and clears only the control fields.
// The store-data forwarding unit (`forwarding_unit.v`, forward_mem) keys on
// EX_MEM_RD / MEM_WB_RD and does NOT consult EX_MEM_REG_WRITE / MEM_WB_REG_WRITE.
// A slot that does not write anything -- a stall bubble, a branch, a store --
// therefore keeps a stale rd that can satisfy the comparison and hijack a real
// store's data.
//
//   Property (P-S3-store):
//     if the instruction in EX/MEM is a store, the value it writes to memory
//     (EX_MEM_RS2) must be the value that instruction read from rs2 in ID,
//     unless a *genuine* producer -- one with reg_write and rd != 0 -- is
//     writing that same register, in which case it must be that producer's
//     value.
//
// The program is pinned so the scenario is shallow and the trace is complete:
//   0x00  lw   x26, 0(x1)     producer of x26        (mem_to_reg)
//   0x04  add  x5, x26, x0    load-use consumer      (forces the stall)
//   0x08  sw   x26, 0(x3)     store whose rs2 is x26 (the victim)
//   0x0C.. addi x0, x0, 0
// ============================================================================

module p_s3_store (
        input        clk,
        input        rst,
        input [31:0] mem_data,
        input [31:0] i0, i1, i2, i3, i4, i5, i6, i7
    );

    reg [4:0] cyc = 5'd0;
    always @(posedge clk) cyc <= cyc + 5'd1;
    always @* assume (rst == (cyc == 5'd0));
    wire running = (cyc >= 5'd2);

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
    // 0x00 lw  x26, 0(x1)   0x0020D883
    // 0x04 add x5, x26, x0  0x000D02B3
    // 0x08 sw  x26, 0(x3)   0x01A1A023
    always @* assume (i0 == 32'h0020D883);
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

    // ------------------------------------------------ the store-data property
    // Track the store from ID/EX into EX/MEM one stage behind it.
    reg        g_store_exmem;
    reg [4:0]  g_rs2addr_exmem;
    reg [31:0] g_rs2val_exmem;
    always @(posedge clk) begin
        if (rst) begin
            g_store_exmem   <= 1'b0;
            g_rs2addr_exmem <= 5'b0;
            g_rs2val_exmem  <= 32'b0;
        end else begin
            g_store_exmem   <= m_id_ex_mem_write;
            g_rs2addr_exmem <= m_id_ex_rs2_addr;
            g_rs2val_exmem  <= m_id_ex_rs2;
        end
    end

    // genuine producers of that register, one and two stages ahead of EX/MEM
    wire exmem_prod = m_ex_mem_reg_write && (m_ex_mem_rd != 5'b0)
                      && (m_ex_mem_rd == g_rs2addr_exmem);
    wire memwb_prod = m_mem_wb_reg_write && (m_mem_wb_rd != 5'b0)
                      && (m_mem_wb_rd == g_rs2addr_exmem);

    // the value the producer must supply
    wire [31:0] exmem_val = m_ex_mem_jump ? (m_ex_mem_pc + 32'd4)
                           : m_ex_mem_mem_to_reg ? mem_data
                           : m_ex_mem_alu_result;
    wire [31:0] memwb_val = m_mem_wb_jump ? (m_mem_wb_pc + 32'd4)
                           : m_mem_wb_mem_to_reg ? m_mem_wb_value
                           : m_mem_wb_value;

    // ---- P-S3-forward: the forwarding control itself must never name a slot
    // that is not a genuine register producer.  This is combinational and needs
    // no ghost: it states exactly what `forwarding_unit.v` omits (it compares
    // rd addresses but never consults REG_WRITE).
    wire exmem_prod_now = m_ex_mem_reg_write && (m_ex_mem_rd != 5'b0)
                          && (m_ex_mem_rd == m_id_ex_rs2_addr);
    wire memwb_prod_now = m_mem_wb_reg_write && (m_mem_wb_rd != 5'b0)
                          && (m_mem_wb_rd == m_id_ex_rs2_addr);
    always @* assert (!running || (m_forward_mem != 2'b01) || exmem_prod_now);
    always @* assert (!running || (m_forward_mem != 2'b11) || exmem_prod_now);
    always @* assert (!running || (m_forward_mem != 2'b10) || memwb_prod_now);
    always @* cover (running && (m_forward_mem != 2'b00) && !exmem_prod_now && !memwb_prod_now);

    // P-S3-store
    always @* assert (!running || !g_store_exmem
                      || ( exmem_prod && (m_ex_mem_rs2 == exmem_val))
                      || ( !exmem_prod && memwb_prod && (m_ex_mem_rs2 == memwb_val))
                      || ( !exmem_prod && !memwb_prod && (m_ex_mem_rs2 == g_rs2val_exmem)));

    // and the forwarding control must not claim a source that is not a producer
    always @* assert (!running || (m_forward_mem != 2'b01) || exmem_prod);
    always @* assert (!running || (m_forward_mem != 2'b11) || exmem_prod);
    always @* assert (!running || (m_forward_mem != 2'b10) || memwb_prod);

    always @* cover (running && g_store_exmem && exmem_prod);
    always @* cover (running && g_store_exmem && !exmem_prod && memwb_prod);
    always @* cover (running && g_store_exmem && !exmem_prod && !memwb_prod
                     && (m_ex_mem_rs2 != g_rs2val_exmem));   // the CEX

endmodule
