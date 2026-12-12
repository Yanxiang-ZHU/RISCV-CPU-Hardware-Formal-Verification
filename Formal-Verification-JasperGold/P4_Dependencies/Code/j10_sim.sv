`timescale 1ns/1ps

module j10_sim;

    reg clk = 0;
    reg rst = 0;

    always #5 clk = ~clk;

    j10_top top (
        .clk(clk),
        .rst(rst),
        .dep_kind(2'd2),
        .mem_data(32'h12345678)
    );

    initial begin
        #1 rst = 1;
        #11 rst = 0;
        #100;
        $finish;
    end

    always @(posedge clk) begin
        if (!rst) begin
            $display(
                "PRE  t=%0t stall=%b flush=%b load=%b ID=%h EX=%h",
                $time,
                top.dut.stall,
                top.dut.flush,
                top.dut.ID_EX_MEM_READ,
                top.dut.IF_ID_INSTR,
                top.dut.ID_EX_INSTR
            );

            #1;

            $display(
                "POST t=%0t stall=%b flush=%b load=%b ID=%h EX=%h",
                $time,
                top.dut.stall,
                top.dut.flush,
                top.dut.ID_EX_MEM_READ,
                top.dut.IF_ID_INSTR,
                top.dut.ID_EX_INSTR
            );
        end
    end

endmodule
