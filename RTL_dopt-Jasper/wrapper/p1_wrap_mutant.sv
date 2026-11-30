// ----------------------------------------------------------------------------
// P1 wrapper, signedness mutant (zero-extension instead of sign-extension).
//
// Top module for JasperGold. Same assertions as the correct wrapper; the only
// difference is which ALU module is instantiated. Expected: p1_eq FAILS. Everything is combinational except the clock port,
// which exists only to give the concurrent assertions a clocking event; there is
// no state and no reset, so the clock imposes no assumption on the data.
//
// Inputs a, b, acc are free 96 bits: 2^96 operand triples.
// ----------------------------------------------------------------------------
// `ifdef YOSYS_MIRROR emits the same named properties in Yosys-immediate form,
// so the local mirror run exercises this very file. Jasper always takes the
// `else` branch (concurrent SVA). Defined only by the local sby scripts.
`include "p1_checks.svh"

module p1_wrap_mutant (
        input        clk,
        input [31:0] a,
        input [31:0] b,
        input [31:0] acc
    );

    wire [31:0] r_dut;
    wire [31:0] r_gold;

    alu_mutant dut (
            .a(a),
            .b(b),
            .ID_EX_IMM(32'b0),
            .alu_op(5'b10010),          // DOTP
            .pc(32'b0),
            .acc(acc),
            .result(r_dut),
            .branch_taken()
        );

    golden_dotp gold (
            .x(a),
            .y(b),
            .acc(acc),
            .r(r_gold)
        );

    // P1_EQ: the real datapath equals the reference model on every input
    `ifdef YOSYS_MIRROR
    always @* p1_eq: assert (r_dut == r_gold);
    `else
    p1_eq: assert property (@(posedge clk) r_dut == r_gold);
    `endif
    // non-vacuity: the interesting operand classes are actually reachable
    `ifdef YOSYS_MIRROR
    always @* p1_cov_negative: cover (p1_trigger_negative(a, b));
    `else
    p1_cov_negative: cover property (@(posedge clk) p1_trigger_negative(a, b));
    `endif
    `ifdef YOSYS_MIRROR
    always @* p1_cov_wrap: cover (p1_trigger_wrap(a, b, acc));
    `else
    p1_cov_wrap: cover property (@(posedge clk) p1_trigger_wrap(a, b, acc));
    `endif
    `ifdef YOSYS_MIRROR
    always @* p1_cov_extreme: cover (p1_trigger_extreme(a, b));
    `else
    p1_cov_extreme: cover property (@(posedge clk) p1_trigger_extreme(a, b));
    `endif
    `ifdef YOSYS_MIRROR
    always @* p1_cov_acc: cover (acc != 32'b0);
    `else
    p1_cov_acc: cover property (@(posedge clk) acc != 32'b0);
    `endif
endmodule
