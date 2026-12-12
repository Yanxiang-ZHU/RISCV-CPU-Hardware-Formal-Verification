// ============================================================================
// P1 checks, shared by the Jasper wrapper and the local SBY harness.
//
// Only the *predicates* live here; each tool writes its own assertion syntax.
// That keeps the logic single-sourced while letting Jasper use concurrent SVA
// and Yosys use its own form, instead of pretending one syntax fits both.
//
// The DUT is the real alu.v with alu_op pinned to the DOTP encoding, so the
// proof covers the real case-arm and the real dotp4() function, not a toy copy.
// ============================================================================

// The specification, from the submitted proposal section 2:
//   rd <- rd + sum_{i=0..3} sext8(rs1[8i+7:8i]) * sext8(rs2[8i+7:8i])  (mod 2^32)
// Products are exact in 16 bits, the sum is carried in 32 bits, and the
// accumulator is added modulo 2^32 with no saturation.

// Reference model, written from the sentence above (golden/golden_dotp.v).

// The three properties that make the check non-trivial:
//   EQ        the RTL and the reference model agree on every input
//   NEG       sign extension actually matters here (both operands negative)
//   WRAP      the accumulator add wraps rather than saturates
//   EXTREME   -128 x -128 = 16384, the only product that needs 15 magnitude bits

function automatic logic p1_trigger_negative(input logic [31:0] a, input logic [31:0] b);
    // low lane negative in both operands
    p1_trigger_negative = a[7] & b[7];
endfunction

function automatic logic p1_trigger_wrap(input logic [31:0] a, input logic [31:0] b,
                                         input logic [31:0] acc);
    // a partial sum large enough to push the accumulator past 2^32
    logic signed [31:0] prod;
    prod = $signed({{24{a[7]}}, a[7:0]}) * $signed({{24{b[7]}}, b[7:0]});
    p1_trigger_wrap = (acc > (32'hFFFF_FFFF - 32'h0001_0000)) && (prod > 0);
endfunction

function automatic logic p1_trigger_extreme(input logic [31:0] a, input logic [31:0] b);
    // -128 in lane 0 of both operands
    p1_trigger_extreme = (a[7:0] == 8'h80) && (b[7:0] == 8'h80);
endfunction
