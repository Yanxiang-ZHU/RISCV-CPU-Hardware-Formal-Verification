// P4/S3 — operand presentation, stated against the in-flight producers.
//
// For the instruction currently in EX, each source it actually reads must be
// presented with the writeback value of the youngest OLDER instruction that
// writes that register.  Older instructions live in EX/MEM (younger of the two)
// and MEM/WB (older).  If neither writes the source, the operand comes from the
// register file and there is nothing to compare against, so the property is
// silent there.
//
// This is the property that a load-use hazard has to satisfy: a LOAD producer
// must deliver mem_data, not EX_MEM_ALU_RESULT (which is the load's *address*).
// Three source classes are covered, one per dependency the DOTP instruction has:
//
//   rs1          (mon_id_ex_rs1_addr)  read when !mon_id_ex_alu_pc_select
//   rs2          (mon_id_ex_rs2_addr)  read when !mon_id_ex_alu_src
//   accumulator  (mon_id_ex_rd)        read when the instruction is a DOTP
//
// mem_data is a free input, so this checks *which source the mux selects*, not
// the value a memory would return.  That is the part the RTL controls.
//
// Compile with one of: -DG_P4_ALL  -DG_P4_RS1 -DG_P4_RS2 -DG_P4_ACC
//                      -DG_P4_JUMPLINK -DG_S3_BUBBLE

module p_fwd_top (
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

    reg [4:0] cyc = 5'd0;
    always @(posedge clk) cyc <= cyc + 5'd1;
    always @* assume (rst == (cyc == 5'd0));

    // eight-word instruction memory addressed by the core's own pc
    assign idx   = m_pc[4:2];
    assign instr = (idx == 3'd0) ? i0 : (idx == 3'd1) ? i1 : (idx == 3'd2) ? i2 :
                   (idx == 3'd3) ? i3 : (idx == 3'd4) ? i4 : (idx == 3'd5) ? i5 :
                   (idx == 3'd6) ? i6 : i7;
    always @* assume (m_pc[1:0] == 2'b00 && m_pc[31:5] == 27'b0);

`ifdef CONCRETE_LOADUSE
    // LOAD -> DOTP, one dependency per variant, selected by DEP_RS1 / DEP_RS2 / DEP_ACC.
    //   0x00 lw   x5, 0(x1)      producer
    //   0x04 dotp x7, x5, x8     consumer (rs1)
    //   0x08 dotp x7, x8, x5     consumer (rs2)
    //   0x0c dotp x5, x8, x9     consumer (accumulator)
    //   0x10 addi x0, x0, 0      filler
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

    // ---------------------------------------------------------------- prologue
    always @* cover (cyc == 5'd3);
    always @* cover (wb_have_inst);
    always @* cover (m_id_ex_mem_read);
    always @* cover (m_stall);

    // ------------------------------------------------------- producer summary
    // An older instruction in EX/MEM writes a register when reg_write and rd != 0.
    wire ex_mem_writes = m_ex_mem_reg_write && (m_ex_mem_rd != 5'b0);
    wire mem_wb_writes = m_mem_wb_reg_write && (m_mem_wb_rd != 5'b0);

    // the value that producer would write back
    wire [31:0] ex_mem_wb_value = m_ex_mem_jump ? (m_ex_mem_pc + 32'd4)
                                 : m_ex_mem_mem_to_reg ? mem_data
                                 : m_ex_mem_alu_result;
    wire [31:0] mem_wb_wb_value = m_mem_wb_value;

    // ------------------------------------------------------------- P4: rs1
    wire ex_reads_rs1 = !m_id_ex_alu_pc_select;
    wire s1_ex = ex_reads_rs1 && ex_mem_writes && (m_ex_mem_rd == m_id_ex_rs1_addr);
    wire s1_me = ex_reads_rs1 && !s1_ex && mem_wb_writes && (m_mem_wb_rd == m_id_ex_rs1_addr);
`ifdef G_P4_RS1
    assert property (!s1_ex || (m_alu_a == ex_mem_wb_value));
    assert property (!s1_me || (m_alu_a == mem_wb_wb_value));
`endif
    always @* cover (s1_ex);
    always @* cover (s1_me);
    always @* cover (s1_ex && m_ex_mem_mem_to_reg);   // the LOAD producer case

    // ------------------------------------------------------------- P4: rs2
    wire ex_reads_rs2 = !m_id_ex_alu_src;
    wire s2_ex = ex_reads_rs2 && ex_mem_writes && (m_ex_mem_rd == m_id_ex_rs2_addr);
    wire s2_me = ex_reads_rs2 && !s2_ex && mem_wb_writes && (m_mem_wb_rd == m_id_ex_rs2_addr);
`ifdef G_P4_RS2
    assert property (!s2_ex || (m_alu_b == ex_mem_wb_value));
    assert property (!s2_me || (m_alu_b == mem_wb_wb_value));
`endif
    always @* cover (s2_ex);
    always @* cover (s2_me);
    always @* cover (s2_ex && m_ex_mem_mem_to_reg);

    // -------------------------------------------------- P4: accumulator (rd)
    wire ex_is_dotp = (m_id_ex_alu_op == 5'b10010) && m_id_ex_reg_write;
    wire s3_ex = ex_is_dotp && ex_mem_writes && (m_ex_mem_rd == m_id_ex_rd);
    wire s3_me = ex_is_dotp && !s3_ex && mem_wb_writes && (m_mem_wb_rd == m_id_ex_rd);
`ifdef G_P4_ACC
    assert property (!s3_ex || (m_acc_fwd == ex_mem_wb_value));
    assert property (!s3_me || (m_acc_fwd == mem_wb_wb_value));
`endif
    always @* cover (s3_ex);
    always @* cover (s3_me);
    always @* cover (s3_ex && m_ex_mem_mem_to_reg);

    // --------------------------------------- P4: double producer, same register
    // When both EX/MEM and MEM/WB write the same source, the younger (EX/MEM)
    // one must win.
    wire s1_both = ex_reads_rs1 && ex_mem_writes && mem_wb_writes
                   && (m_ex_mem_rd == m_id_ex_rs1_addr) && (m_mem_wb_rd == m_id_ex_rs1_addr);
    wire s2_both = ex_reads_rs2 && ex_mem_writes && mem_wb_writes
                   && (m_ex_mem_rd == m_id_ex_rs2_addr) && (m_mem_wb_rd == m_id_ex_rs2_addr);
    wire s3_both = ex_is_dotp && ex_mem_writes && mem_wb_writes
                   && (m_ex_mem_rd == m_id_ex_rd) && (m_mem_wb_rd == m_id_ex_rd);
`ifdef G_P4_ALL
    assert property (!s1_both || (m_alu_a == ex_mem_wb_value));
    assert property (!s2_both || (m_alu_b == ex_mem_wb_value));
    assert property (!s3_both || (m_acc_fwd == ex_mem_wb_value));
`endif
    always @* cover (s1_both);
    always @* cover (s2_both);
    always @* cover (s3_both);

    // ------------------------------------ P4: jump-link producer (the S2 case)
    // A jal/jalr writes PC+4, not its ALU result (which is the target address).
`ifdef G_P4_JUMPLINK
    assert property (!s1_ex || !m_ex_mem_jump || (m_alu_a == (m_ex_mem_pc + 32'd4)));
    assert property (!s2_ex || !m_ex_mem_jump || (m_alu_b == (m_ex_mem_pc + 32'd4)));
    assert property (!s3_ex || !m_ex_mem_jump || (m_acc_fwd == (m_ex_mem_pc + 32'd4)));
`endif
    always @* cover (s1_ex && m_ex_mem_jump);
    always @* cover (s2_ex && m_ex_mem_jump);
    always @* cover (s3_ex && m_ex_mem_jump);

    // -------------------------------------------- S3: bubble must not look real
    // A stall bubble is inserted when m_stall is asserted at a posedge.  If the
    // ID/EX datapath fields are not cleared along with the control fields, the
    // bubble carries the previous instruction's opcode word down to MEM/WB, and
    // anything decoded from that word (debug_wb_sw above all) lies.
`ifdef G_S3_BUBBLE
    // the slot in ID/EX is a bubble exactly when the previous cycle stalled
    reg g_bubble_ex;
    always @(posedge clk) begin
        if (rst) g_bubble_ex <= 1'b1;
        else     g_bubble_ex <= m_stall;
    end
    assert property (!g_bubble_ex || (!wb_sw));
    // and the bubble must not be presented as a writeback either
    assert property (!g_bubble_ex || (!m_id_ex_reg_write && !m_id_ex_mem_read));
    always @* cover (g_bubble_ex && wb_sw);      // would be the counterexample
`endif

endmodule
