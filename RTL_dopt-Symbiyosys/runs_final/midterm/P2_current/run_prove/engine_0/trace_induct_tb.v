`ifndef VERILATOR
module testbench;
  reg [4095:0] vcdfile;
  reg clock;
`else
module testbench(input clock, output reg genclock);
  initial genclock = 1;
`endif
  reg genclock = 1;
  reg [31:0] cycle = 0;
  reg [31:0] PI_instr;
  p2_audit_miter UUT (
    .instr(PI_instr)
  );
`ifndef VERILATOR
  initial begin
    if ($value$plusargs("vcd=%s", vcdfile)) begin
      $dumpfile(vcdfile);
      $dumpvars(0, testbench);
    end
    #5 clock = 0;
    while (genclock) begin
      #5 clock = 0;
      #5 clock = 1;
    end
  end
`endif
  initial begin
`ifndef VERILATOR
    #1;
`endif

    // state 0
    PI_instr = 32'b01000000000000000011000001100011;
  end
  always @(posedge clock) begin
    // state 1
    if (cycle == 0) begin
      PI_instr <= 32'b10000000000000000000000000001011;
    end

    genclock <= cycle < 1;
    cycle <= cycle + 1;
  end
endmodule
