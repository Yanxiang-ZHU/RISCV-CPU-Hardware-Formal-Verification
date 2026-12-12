module j12_top (
    input clk,
    input rst,
    input [31:0] instr,
    input [31:0] mem_data
);

    myCPU dut (
        .clk(clk),
        .rst(rst),
        .instr(instr),
        .mem_data(mem_data)
    );

endmodule


module j12_checker (
    input clk,
    input rst,

    input [31:0] ID_EX_INSTR,
    input [4:0] ID_EX_ALU_OP,
    input ID_EX_REG_WRITE,

    input [4:0] ID_EX_RS1_ADDR,
    input [4:0] ID_EX_RS2_ADDR,
    input [4:0] ID_EX_RD,

    input [31:0] ID_EX_RS1,
    input [31:0] ID_EX_RS2,
    input [31:0] ID_EX_ACC,

    input [31:0] alu_in1,
    input [31:0] alu_in2,
    input [31:0] acc_fwd,

    input [4:0] EX_MEM_RD,
    input EX_MEM_REG_WRITE,
    input EX_MEM_JUMP,
    input EX_MEM_MEM_TO_REG,
    input [31:0] EX_MEM_PC,
    input [31:0] EX_MEM_ALU_RESULT,

    input [4:0] MEM_WB_RD,
    input MEM_WB_REG_WRITE,
    input MEM_WB_JUMP,
    input MEM_WB_MEM_TO_REG,
    input [31:0] MEM_WB_PC,
    input [31:0] MEM_WB_ALU_RESULT,
    input [31:0] MEM_WB_MEM_DATA,

    input [31:0] mem_data
);

    // Independent legal DOTP encoding.
    wire legal_dotp =
        ID_EX_INSTR[6:0]   == 7'b0001011 &&
        ID_EX_INSTR[14:12] == 3'b000 &&
        ID_EX_INSTR[31:25] == 7'b0000000;

    wire dotp_ex =
        legal_dotp &&
        ID_EX_REG_WRITE &&
        (ID_EX_ALU_OP == 5'h12);

    // Independent producer values.
    wire [31:0] ex_value =
        EX_MEM_JUMP ? EX_MEM_PC + 32'd4 :
        EX_MEM_MEM_TO_REG ? mem_data :
        EX_MEM_ALU_RESULT;

    wire [31:0] wb_value_ref =
        MEM_WB_JUMP ? MEM_WB_PC + 32'd4 :
        MEM_WB_MEM_TO_REG ? MEM_WB_MEM_DATA :
        MEM_WB_ALU_RESULT;

    wire ex_valid =
        EX_MEM_REG_WRITE && EX_MEM_RD != 0;

    wire wb_valid =
        MEM_WB_REG_WRITE && MEM_WB_RD != 0;

    wire ex_a =
        ex_valid && EX_MEM_RD == ID_EX_RS1_ADDR;

    wire ex_b =
        ex_valid && EX_MEM_RD == ID_EX_RS2_ADDR;

    wire ex_acc =
        ex_valid && EX_MEM_RD == ID_EX_RD;

    wire wb_a =
        wb_valid && MEM_WB_RD == ID_EX_RS1_ADDR;

    wire wb_b =
        wb_valid && MEM_WB_RD == ID_EX_RS2_ADDR;

    wire wb_acc =
        wb_valid && MEM_WB_RD == ID_EX_RD;

    // Architectural forwarding priority:
    // x0 > EX/MEM > MEM/WB > captured operand.

    wire [31:0] want_a =
        ID_EX_RS1_ADDR == 0 ? 32'b0 :
        ex_a ? ex_value :
        wb_a ? wb_value_ref :
        ID_EX_RS1;

    wire [31:0] want_b =
        ID_EX_RS2_ADDR == 0 ? 32'b0 :
        ex_b ? ex_value :
        wb_b ? wb_value_ref :
        ID_EX_RS2;

    wire [31:0] want_acc =
        ID_EX_RD == 0 ? 32'b0 :
        ex_acc ? ex_value :
        wb_acc ? wb_value_ref :
        ID_EX_ACC;

    // P4: Three complete operand-path checks.

    p4_rs1_value:
    assert property (
        @(posedge clk) disable iff (rst)
        dotp_ex |-> alu_in1 == want_a
    );

    p4_rs2_value:
    assert property (
        @(posedge clk) disable iff (rst)
        dotp_ex |-> alu_in2 == want_b
    );

    p4_acc_value:
    assert property (
        @(posedge clk) disable iff (rst)
        dotp_ex |-> acc_fwd == want_acc
    );

    // Isolate rs2 jump-link forwarding.

    p4_rs2_ex_jump:
    assert property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ex_b && EX_MEM_JUMP
        |-> alu_in2 == EX_MEM_PC + 32'd4
    );

    p4_rs2_wb_jump:
    assert property (
        @(posedge clk) disable iff (rst)
        dotp_ex && !ex_b && wb_b && MEM_WB_JUMP
        |-> alu_in2 == MEM_WB_PC + 32'd4
    );

    // Isolate rs2 load forwarding.

    p4_rs2_ex_load:
    assert property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ex_b &&
        EX_MEM_MEM_TO_REG && !EX_MEM_JUMP
        |-> alu_in2 == mem_data
    );

    p4_rs2_wb_load:
    assert property (
        @(posedge clk) disable iff (rst)
        dotp_ex && !ex_b && wb_b &&
        MEM_WB_MEM_TO_REG && !MEM_WB_JUMP
        |-> alu_in2 == MEM_WB_MEM_DATA
    );

    // P3/P4: x0 protection.

    p3_x0_rs1:
    assert property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ID_EX_RS1_ADDR == 0
        |-> alu_in1 == 0
    );

    p3_x0_rs2:
    assert property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ID_EX_RS2_ADDR == 0
        |-> alu_in2 == 0
    );

    p3_x0_acc:
    assert property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ID_EX_RD == 0
        |-> acc_fwd == 0
    );

    // Non-vacuity and scenario coverage.

    c_dotp:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex
    );

    c_rs1_ex:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ex_a
    );

    c_rs1_wb:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && !ex_a && wb_a
    );

    c_rs2_ex:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ex_b
    );

    c_rs2_wb:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && !ex_b && wb_b
    );

    c_acc_ex:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ex_acc
    );

    c_acc_wb:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && !ex_acc && wb_acc
    );

    c_dual_rs1:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ex_a && wb_a &&
        ex_value != wb_value_ref
    );

    c_dual_rs2:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ex_b && wb_b &&
        ex_value != wb_value_ref
    );

    c_dual_acc:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ex_acc && wb_acc &&
        ex_value != wb_value_ref
    );

    c_overlap_rs1:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ID_EX_RD != 0 &&
        ID_EX_RD == ID_EX_RS1_ADDR
    );

    c_overlap_rs2:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ID_EX_RD != 0 &&
        ID_EX_RD == ID_EX_RS2_ADDR
    );

    c_ex_jump:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ex_b && EX_MEM_JUMP
    );

    c_wb_jump:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && !ex_b && wb_b && MEM_WB_JUMP
    );

    c_ex_load:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && ex_b &&
        EX_MEM_MEM_TO_REG && !EX_MEM_JUMP
    );

    c_wb_load:
    cover property (
        @(posedge clk) disable iff (rst)
        dotp_ex && !ex_b && wb_b &&
        MEM_WB_MEM_TO_REG && !MEM_WB_JUMP
    );

endmodule

bind myCPU j12_checker checker_inst (.*);
