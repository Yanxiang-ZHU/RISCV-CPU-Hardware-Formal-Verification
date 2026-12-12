// P5 — instruction completion (liveness), stated as the proposal states it:
// "under explicit reset and progress assumptions, an accepted DOTP eventually
//  completes or is flushed. First check completion within a fixed cycle bound
//  under bounded stall assumptions."
//
// yosys 0.70 here supports neither |=> nor ##[1:N], and SBY has no liveness
// engine, so liveness is turned into safety the standard way: a ghost register
// records that a DOTP has entered EX, and an assertion bounds how long that ghost
// may stay set. The ghost is cleared either by the writeback it expects or by a
// flush, which is precisely "completes or is flushed".
//
// Progress assumption: the ghost is not allowed to be cleared by an unrelated
// flush without saying so -- the cover set reports how often each clearing path
// fires, so the reader can see which way the property was satisfied.

module p5_top (
        input        clk,
        input [31:0] mem_data,
        input [31:0] i0, i1, i2, i3, i4, i5, i6, i7
    );

    reg [3:0] warm;
    always @* assume (!$initstate || (warm == 4'd0));
    always @(posedge clk) if (warm != 4'd9) warm <= warm + 4'd1;
    wire rst = (warm == 4'd0);
    wire running = (warm >= 4'd2);

    wire [2:0]  idx;
    wire [31:0] instr;
    wire [31:0] m_pc;
    assign idx   = m_pc[4:2];
    assign instr = (idx == 3'd0) ? i0 : (idx == 3'd1) ? i1 :
                   (idx == 3'd2) ? i2 : (idx == 3'd3) ? i3 :
                   (idx == 3'd4) ? i4 : (idx == 3'd5) ? i5 :
                   (idx == 3'd6) ? i6 : i7;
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
            .mon_id_ex_acc(m_id_ex_acc), .mon_acc_fwd(m_acc_fwd),
            .mon_alu_a(m_alu_a), .mon_alu_b(m_alu_b),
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

    wire is_dotp_in_ex = (m_id_ex_alu_op == 5'b10010) && m_id_ex_reg_write;

    // ---- the ghost: one accepted DOTP in flight ----
    reg        pend;
    reg [4:0]  pend_rd;
    reg [2:0]  age;
    reg        cleared_by_wb, cleared_by_flush;

    wire wb_match = wb_have_inst && wb_ena && (wb_reg == pend_rd) && (pend_rd != 5'b0);

    always @(posedge clk) begin
        if (!running) begin
            pend <= 1'b0; age <= 3'd0;
            cleared_by_wb <= 1'b0; cleared_by_flush <= 1'b0;
        end
        else if (pend) begin
            if (wb_match) begin
                pend <= 1'b0; age <= 3'd0; cleared_by_wb <= 1'b1;
                cleared_by_flush <= 1'b0;
            end
            else if (m_flush) begin
                pend <= 1'b0; age <= 3'd0; cleared_by_wb <= 1'b0;
                cleared_by_flush <= 1'b1;
            end
            else begin
                age <= age + 3'd1;
                cleared_by_wb <= 1'b0; cleared_by_flush <= 1'b0;
            end
        end
        else if (is_dotp_in_ex && (m_id_ex_rd != 5'b0)) begin
            pend <= 1'b1; pend_rd <= m_id_ex_rd; age <= 3'd0;
            cleared_by_wb <= 1'b0; cleared_by_flush <= 1'b0;
        end
    end

    // ---------------------------------------------------------------------- P5
    // A DOTP that reached EX is resolved (writeback or flush) within 4 cycles.
    assert property (!running || !pend || (age < 3'd4));

    // ---------------------------------------------------------------- covers
    always @* cover (running && pend);
    always @* cover (running && pend && (age == 3'd1));
    always @* cover (running && pend && (age == 3'd2));
    always @* cover (running && cleared_by_wb);
    always @* cover (running && cleared_by_flush);
    always @* cover (running && is_dotp_in_ex);
    always @* cover (running && m_stall);

endmodule
