// P1 miter: the DOTP datapath in alu.v against the independent reference model.
//
// The DUT is the full alu.v with alu_op pinned to the DOTP encoding (5'b10010),
// so the proof covers the real case-arm and the real dotp4() function, including
// the accumulator add. The three free inputs (a, b, acc) are 96 bits wide, which
// is 2^96 operand triples -- intractable as a state space, trivial as a
// combinational query.
//
// assert: the two implementations never disagree.
// cover : the comparison is exercised on interesting operands (nonzero
//         accumulator, negative lanes on both sides), so the proof is not vacuous.

module p1_miter (
        input  [31:0] a,
        input  [31:0] b,
        input  [31:0] acc
    );

    wire [31:0] r_dut;
    wire [31:0] r_gold;

    alu dut (
            .a(a),
            .b(b),
            .ID_EX_IMM(32'b0),
            .alu_op(5'b10010),        // DOTP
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

    wire fail = (r_dut != r_gold);
    always @* assert (!fail);

    // non-vacuity: a case with a live accumulator, negative lanes on both
    // operands, and a positive product that cancels part of it.
    wire trigger = (acc != 32'b0)
                   && (a[7] && b[15] && !a[31] && !b[23]);
    always @* cover (trigger);

    // and a case where the naive "sum of unsigned bytes" answer differs, i.e.
    // where sign extension actually matters.
    wire trigger_sign = (a[7] && b[7]);
    always @* cover (trigger_sign);

endmodule
