module j10_top (
    input clk,
    input rst,
    input [1:0] dep_kind,
    input [31:0] mem_data
);

    reg [2:0] step;

    always @(posedge clk or posedge rst) begin
        if (rst)
            step <= 0;
        else if (step < 7)
            step <= step + 1;
    end

    function automatic [31:0] dotp;
        input [4:0] rd, rs1, rs2;
        begin
            dotp = {7'b0000000, rs2, rs1,
                    3'b000, rd, 7'b0001011};
        end
    endfunction

    reg [31:0] instr;

    always @* begin
        instr = 32'h00000013;

        case (step)
            0: instr = 32'h00002283; // lw x5, 0(x0)

            1: begin
                case (dep_kind)
                    0: instr = dotp(6, 5, 2);
                    1: instr = dotp(6, 1, 5);
                    default: instr = dotp(5, 1, 2);
                endcase
            end

            default: instr = 32'h00000013;
        endcase
    end

    myCPU dut (
        .clk(clk),
        .rst(rst),
        .instr(instr),
        .mem_data(mem_data)
    );

endmodule


module j10_checker (
    input clk,
    input rst,
    input stall,
    input flush,
    input [31:0] IF_ID_INSTR,
    input [4:0] ID_EX_RD,
    input ID_EX_MEM_READ,
    input ID_EX_REG_WRITE,
    input ID_EX_MEM_WRITE,
    input ID_EX_BRANCH,
    input ID_EX_JUMP,
    input ID_EX_CSR_WRITE
);

    wire legal_dotp =
        IF_ID_INSTR[6:0]   == 7'b0001011 &&
        IF_ID_INSTR[14:12] == 3'b000 &&
        IF_ID_INSTR[31:25] == 7'b0000000;

    wire load_active =
        ID_EX_MEM_READ && (ID_EX_RD != 0);

    wire dep_rs1 =
        load_active &&
        (ID_EX_RD == IF_ID_INSTR[19:15]);

    wire dep_rs2 =
        load_active &&
        (ID_EX_RD == IF_ID_INSTR[24:20]);

    wire dep_acc =
        load_active &&
        (ID_EX_RD == IF_ID_INSTR[11:7]);

    wire hazard =
        legal_dotp && !flush &&
        (dep_rs1 || dep_rs2 || dep_acc);

    // A1: Detect all three dependency types.
    p4_hazard_detect:
    assert property (
        @(posedge clk) disable iff (rst)
        hazard |-> stall
    );

    // A2: A stall must insert an EX bubble.
    p4_stall_bubble:
    assert property (
        @(posedge clk) disable iff (rst)
        hazard && stall
        |=> !ID_EX_MEM_READ &&
            !ID_EX_REG_WRITE &&
            !ID_EX_MEM_WRITE &&
            !ID_EX_BRANCH &&
            !ID_EX_JUMP &&
            !ID_EX_CSR_WRITE
    );

    // A3: No external memory wait states in this model.
    p4_stall_release:
    assert property (
        @(posedge clk) disable iff (rst)
        hazard && stall |=> !stall
    );

    // A4: The dependent instruction must be preserved.
    p4_ifid_hold:
    assert property (
        @(posedge clk) disable iff (rst)
        hazard && stall |=> $stable(IF_ID_INSTR)
    );

    // Non-vacuity covers.
    c4_rs1_hazard:
    cover property (
        @(posedge clk) disable iff (rst)
        legal_dotp && !flush && dep_rs1 && stall
    );

    c4_rs2_hazard:
    cover property (
        @(posedge clk) disable iff (rst)
        legal_dotp && !flush && dep_rs2 && stall
    );

    c4_acc_hazard:
    cover property (
        @(posedge clk) disable iff (rst)
        legal_dotp && !flush && dep_acc && stall
    );

    // Witness of persistent stall.
    c4_persistent_stall:
    cover property (
        @(posedge clk) disable iff (rst)
        (hazard && stall) ##1 stall ##1 stall
    );

endmodule


bind myCPU j10_checker checker_inst (
    .clk(clk),
    .rst(rst),
    .stall(stall),
    .flush(flush),
    .IF_ID_INSTR(IF_ID_INSTR),
    .ID_EX_RD(ID_EX_RD),
    .ID_EX_MEM_READ(ID_EX_MEM_READ),
    .ID_EX_REG_WRITE(ID_EX_REG_WRITE),
    .ID_EX_MEM_WRITE(ID_EX_MEM_WRITE),
    .ID_EX_BRANCH(ID_EX_BRANCH),
    .ID_EX_JUMP(ID_EX_JUMP),
    .ID_EX_CSR_WRITE(ID_EX_CSR_WRITE)
);
