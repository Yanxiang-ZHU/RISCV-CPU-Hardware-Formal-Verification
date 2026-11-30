// Independent reference model of the DOTP datapath.
// Written from the specification, not from alu.v:
//   rd <- acc + sum_{i=0..3} sext8(x[8i+7:8i]) * sext8(y[8i+7:8i])   (mod 2^32)
// Products are exact in 16 bits; the sum is a balanced adder tree in 32 bits;
// the accumulator is added last. Nothing here is a copy of the RTL's structure.

module golden_dotp (
        input  [31:0] x,
        input  [31:0] y,
        input  [31:0] acc,
        output [31:0] r
    );

    // 8-bit signed views. $signed on a part-select gives the signed value of the
    // slice, so the extension is done by the language rather than by hand.
    wire signed [7:0] x0 = x[7:0];
    wire signed [7:0] x1 = x[15:8];
    wire signed [7:0] x2 = x[23:16];
    wire signed [7:0] x3 = x[31:24];
    wire signed [7:0] y0 = y[7:0];
    wire signed [7:0] y1 = y[15:8];
    wire signed [7:0] y2 = y[23:16];
    wire signed [7:0] y3 = y[31:24];

    // 15-bit signed products (8x8 signed needs 16 bits including sign; 15 is
    // enough because -128*-128 = 16384 fits in 15 signed bits).
    wire signed [15:0] p0 = x0 * y0;
    wire signed [15:0] p1 = x1 * y1;
    wire signed [15:0] p2 = x2 * y2;
    wire signed [15:0] p3 = x3 * y3;

    wire signed [31:0] s01 = p0 + p1;          // range [-65536, 65536]
    wire signed [31:0] s23 = p2 + p3;
    wire signed [31:0] s   = s01 + s23;        // range [-131072, 131072]

    assign r = acc + s;                        // 32-bit wrap, no saturation

endmodule
