// ============================================================================
// p_cpu_equiv.sv — myCPU (main RTL) vs myCPU_p4 (formal monitored CPU).
//
// The monitored copy adds mon_* observation outputs and renames the module.
// Everything else must be identical. This miter feeds both instances the same
// clk / rst / instr / mem_data and asserts the nine shared architectural
// outputs agree at every step once the power-on sequence has run. If the
// monitor copy ever stops being a behaviour-preserving superset of the main
// RTL, this finds it -- and that is what licenses quoting every P3/P4/P5
// result obtained on myCPU_p4.v as a statement about myCPU.v.
//
// Both cores initialise their pipeline registers through an async reset, and
// both register files zero their state in an `initial` block, so asserting
// reset in cycle 0 puts the two instances in the same state and the lockstep
// argument is sound from there on.
// ===========================================================================
module p_cpu_equiv (
    input        clk,
    input        rst,
    input [31:0] mem_data,
    input [31:0] instr
);

    // ---- power-on sequence (same convention as p_fwd_top.sv) ----
    // clk is a free input here, so one step is one arbitrary edge for all state;
    // that is a superset of real behaviour and sound for safety properties.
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

    wire        a_have, b_have;
    wire [31:0] a_wbpc, b_wbpc;
    wire        a_ena,  b_ena;
    wire [4:0]  a_reg,  b_reg;
    wire [31:0] a_val,  b_val;
    wire        a_sw,   b_sw;
    wire        a_j,    b_j;
    wire [31:0] a_btc,  b_btc, a_bmc, b_bmc;

    myCPU dut_a (
        .clk(clk), .rst(rst), .mem_data(mem_data), .instr(instr),
        .debug_wb_have_inst(a_have), .debug_wb_pc(a_wbpc), .debug_wb_ena(a_ena),
        .debug_wb_reg(a_reg), .debug_wb_value(a_val), .debug_wb_sw(a_sw),
        .debug_wb_j(a_j),
        .branch_taken_count(a_btc), .branch_mispredict_count(a_bmc)
    );

    myCPU_p4 dut_b (
        .clk(clk), .rst(rst), .mem_data(mem_data), .instr(instr),
        .debug_wb_have_inst(b_have), .debug_wb_pc(b_wbpc), .debug_wb_ena(b_ena),
        .debug_wb_reg(b_reg), .debug_wb_value(b_val), .debug_wb_sw(b_sw),
        .debug_wb_j(b_j),
        .branch_taken_count(b_btc), .branch_mispredict_count(b_bmc),
        .mon_pc(), .mon_if_id_instr(), .mon_id_ex_instr(), .mon_instr_new(),
        .mon_id_ex_acc(), .mon_acc_fwd(), .mon_id_ex_alu_pc_select(),
        .mon_id_ex_alu_src(), .mon_alu_a(), .mon_alu_b(), .mon_ex_mem_pc(),
        .mon_ex_mem_alu_result(), .mon_mem_wb_value(), .mon_x0(),
        .mon_id_ex_alu_op(), .mon_id_ex_rd(), .mon_id_ex_rs1_addr(),
        .mon_id_ex_rs2_addr(), .mon_ex_mem_rd(), .mon_mem_wb_rd(),
        .mon_id_ex_reg_write(), .mon_ex_mem_reg_write(), .mon_mem_wb_reg_write(),
        .mon_ex_mem_jump(), .mon_ex_mem_mem_to_reg(), .mon_mem_wb_mem_to_reg(),
        .mon_id_ex_mem_read(), .mon_stall(), .mon_flush()
    );

    // ---- shared outputs must agree, once past the power-on sequence ----
    always @* assert (!running || (a_have == b_have));
    always @* assert (!running || (a_wbpc == b_wbpc));
    always @* assert (!running || (a_ena  == b_ena));
    always @* assert (!running || (a_reg  == b_reg));
    always @* assert (!running || (a_val  == b_val));
    always @* assert (!running || (a_sw   == b_sw));
    always @* assert (!running || (a_j    == b_j));
    always @* assert (!running || (a_btc  == b_btc));
    always @* assert (!running || (a_bmc  == b_bmc));

    // ---- sanity covers: the comparison is exercised over real states ----
    always @* cover (running && b_ena);                   // a writeback happens
    always @* cover (running && b_j);                     // a jump retires
    always @* cover (running && b_ena && (b_reg == 5'd10)); // non-zero rd writeback
    always @* cover (running && (a_btc != 32'b0));        // branch counter moved
endmodule
