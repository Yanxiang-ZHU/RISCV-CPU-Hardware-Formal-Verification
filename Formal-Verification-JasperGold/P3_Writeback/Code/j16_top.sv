module j16_top (
    input clk,
    input we,
    input [4:0] rs1,
    input [4:0] rs2,
    input [4:0] rd,
    input [4:0] rd3_addr,
    input [31:0] wd
);

    wire [31:0] rd1, rd2, rd3;

    register_file dut (
        .clk(clk),
        .we(we),
        .rs1(rs1),
        .rs2(rs2),
        .rd(rd),
        .wd(wd),
        .rd1(rd1),
        .rd2(rd2),
        .rd3_addr(rd3_addr),
        .rd3(rd3)
    );

    genvar k;

    generate
        for (k = 1; k < 32; k = k + 1) begin : G_RF

            // Target register receives the write data.
            p3_write_effect:
            assert property (
                @(negedge clk)
                we && rd == k
                |=> dut.registers[k] == $past(wd)
            );

            // Other registers remain unchanged.
            p3_no_unintended_write:
            assert property (
                @(negedge clk)
                !(we && rd == k)
                |=> $stable(dut.registers[k])
            );

        end
    endgenerate

    // x0 storage cannot be modified.
    p3_x0_storage_hold:
    assert property (
        @(negedge clk)
        1'b1 |=> $stable(dut.registers[0])
    );

    // All three read ports obey the RF specification.
    p3_read_rs1:
    assert property (
        @(posedge clk)
        rd1 == ((rs1 == 0) ?
               32'b0 : dut.registers[rs1])
    );

    p3_read_rs2:
    assert property (
        @(posedge clk)
        rd2 == ((rs2 == 0) ?
               32'b0 : dut.registers[rs2])
    );

    p3_read_acc:
    assert property (
        @(posedge clk)
        rd3 == ((rd3_addr == 0) ?
               32'b0 : dut.registers[rd3_addr])
    );

    c_write_nonzero:
    cover property (
        @(negedge clk)
        we && rd != 0 && wd != 0
    );

    c_write_x0:
    cover property (
        @(negedge clk)
        we && rd == 0 && wd != 0
    );

    c_write_disabled:
    cover property (
        @(negedge clk)
        !we && rd != 0
    );

    c_read_overlap:
    cover property (
        @(posedge clk)
        rs1 == rs2 && rs2 == rd3_addr &&
        rs1 != 0
    );

endmodule
