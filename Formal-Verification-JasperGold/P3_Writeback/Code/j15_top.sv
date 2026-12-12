module j15_top (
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


module j15_checker (
    input clk,
    input rst,

    input stall,
    input flush,

    input [31:0] IF_ID_INSTR,
    input [31:0] IF_ID_PC,

    input [31:0] ID_EX_INSTR,
    input [31:0] ID_EX_PC,
    input [4:0] ID_EX_RD,
    input [4:0] ID_EX_ALU_OP,
    input ID_EX_REG_WRITE,
    input ID_EX_MEM_WRITE,
    input ID_EX_MEM_READ,
    input ID_EX_BRANCH,
    input ID_EX_JUMP,
    input ID_EX_CSR_WRITE,

    input [31:0] alu_in1,
    input [31:0] alu_in2,
    input [31:0] acc_fwd,
    input [31:0] alu_result,

    input [31:0] EX_MEM_INSTR,
    input [31:0] EX_MEM_PC,
    input [4:0] EX_MEM_RD,
    input EX_MEM_REG_WRITE,
    input [31:0] EX_MEM_ALU_RESULT,

    input [31:0] MEM_WB_INSTR,
    input [31:0] MEM_WB_PC,
    input [4:0] MEM_WB_RD,
    input MEM_WB_REG_WRITE,

    input [31:0] wb_value,
    input debug_wb_have_inst
);

    function automatic legal_dotp;
        input [31:0] insn;
        begin
            legal_dotp =
                insn[6:0]   == 7'b0001011 &&
                insn[14:12] == 3'b000 &&
                insn[31:25] == 7'b0000000;
        end
    endfunction

    // Independent instruction acceptance condition.
    wire accept_dotp =
        legal_dotp(IF_ID_INSTR) &&
        !stall && !flush;

    // A ghost valid bit identifies each accepted
    // dynamic DOTP instance independently of rd.
    reg g_ex_valid;
    reg [31:0] g_ex_instr;
    reg [31:0] g_ex_pc;

    reg g_mem_valid;
    reg [31:0] g_mem_instr;
    reg [31:0] g_mem_pc;
    reg [31:0] g_mem_result;
    reg [4:0] g_mem_rd;

    reg g_wb_valid;
    reg [31:0] g_wb_instr;
    reg [31:0] g_wb_pc;
    reg [31:0] g_wb_result;
    reg [4:0] g_wb_rd;



    always @(posedge clk or posedge rst) begin
        if (rst) begin
            g_ex_valid <= 0;
            g_mem_valid <= 0;
            g_wb_valid <= 0;

            g_ex_instr <= 0;
            g_ex_pc <= 0;

            g_mem_instr <= 0;
            g_mem_pc <= 0;
            g_mem_result <= 0;
            g_mem_rd <= 0;

            g_wb_instr <= 0;
            g_wb_pc <= 0;
            g_wb_result <= 0;
            g_wb_rd <= 0;
        end
        else begin
            // ID -> EX
            g_ex_valid <= accept_dotp;

            if (accept_dotp) begin
                g_ex_instr <= IF_ID_INSTR;
                g_ex_pc <= IF_ID_PC;
            end

            // EX -> MEM
            g_mem_valid <= g_ex_valid;

            if (g_ex_valid) begin
                g_mem_instr <= g_ex_instr;
                g_mem_pc <= g_ex_pc;
                g_mem_rd <= g_ex_instr[11:7];
                g_mem_result <= alu_result;
            end

            // MEM -> WB
            g_wb_valid <= g_mem_valid;

            if (g_mem_valid) begin
                g_wb_instr <= g_mem_instr;
                g_wb_pc <= g_mem_pc;
                g_wb_rd <= g_mem_rd;
                g_wb_result <= g_mem_result;
            end
        end
    end

    // Actual architectural register-write request.
    wire rf_write =
        MEM_WB_REG_WRITE && MEM_WB_RD != 0;

    // ------------------------------------------------
    // P3: instruction identity and execution
    // ------------------------------------------------

    p3_ex_identity:
    assert property (
        @(posedge clk) disable iff (rst)
        g_ex_valid |->
        ID_EX_INSTR == g_ex_instr &&
        ID_EX_PC == g_ex_pc &&
        ID_EX_RD == g_ex_instr[11:7]
    );

    p3_ex_control:
    assert property (
        @(posedge clk) disable iff (rst)
        g_ex_valid |->
        ID_EX_REG_WRITE &&
        ID_EX_ALU_OP == 5'h12 &&
        !ID_EX_MEM_WRITE &&
        !ID_EX_MEM_READ &&
        !ID_EX_BRANCH &&
        !ID_EX_JUMP &&
        !ID_EX_CSR_WRITE
    );



    p3_mem_identity:
    assert property (
        @(posedge clk) disable iff (rst)
        g_mem_valid |->
        EX_MEM_INSTR == g_mem_instr &&
        EX_MEM_PC == g_mem_pc &&
        EX_MEM_RD == g_mem_rd &&
        EX_MEM_REG_WRITE
    );

    p3_mem_transport:
    assert property (
        @(posedge clk) disable iff (rst)
        g_mem_valid |->
        EX_MEM_ALU_RESULT == g_mem_result
    );

    // ------------------------------------------------
    // P3: actual writeback interface at falling edge
    // ------------------------------------------------

    p3_wb_identity:
    assert property (
        @(negedge clk) disable iff (rst)
        g_wb_valid |->
        MEM_WB_INSTR == g_wb_instr &&
        MEM_WB_PC == g_wb_pc &&
        MEM_WB_RD == g_wb_rd
    );

    p3_wb_enable:
    assert property (
        @(negedge clk) disable iff (rst)
        g_wb_valid && g_wb_rd != 0
        |-> rf_write
    );

    p3_wb_transport:
    assert property (
        @(negedge clk) disable iff (rst)
        g_wb_valid && g_wb_rd != 0
        |-> wb_value == g_wb_result
    );

    p3_wb_x0:
    assert property (
        @(negedge clk) disable iff (rst)
        g_wb_valid && g_wb_rd == 0
        |-> !rf_write
    );

    // ------------------------------------------------
    // P3: wrong-path instruction suppression
    // ------------------------------------------------

    p3_squash_control:
    assert property (
        @(posedge clk) disable iff (rst)
        legal_dotp(IF_ID_INSTR) && flush && !stall
        |=>
        ID_EX_RD == 0 &&
        !ID_EX_MEM_WRITE &&
        !ID_EX_MEM_READ &&
        !ID_EX_BRANCH &&
        !ID_EX_JUMP &&
        !ID_EX_CSR_WRITE
    );

    // ------------------------------------------------
    // P5: instruction-specific forward progress
    // ------------------------------------------------


    p5_id_to_ex_progress:
    assert property (
        @(posedge clk) disable iff (rst)
        accept_dotp |=> g_ex_valid
    );

    p5_ex_to_mem_progress:
    assert property (
        @(posedge clk) disable iff (rst)
        g_ex_valid |=> g_mem_valid
    );

    p5_mem_to_wb_progress:
    assert property (
        @(posedge clk) disable iff (rst)
        g_mem_valid |=> g_wb_valid
    );

    p5_bounded_completion:
    assert property (
        @(posedge clk) disable iff (rst)
        accept_dotp |-> ##3
            (g_wb_valid && MEM_WB_REG_WRITE)
    );


    p5_no_spurious_legal_dotp_write:
    assert property (
        @(negedge clk) disable iff (rst)
        legal_dotp(MEM_WB_INSTR) && rf_write
        |-> g_wb_valid
    );

    // ------------------------------------------------
    // Debug interface diagnosis
    // ------------------------------------------------

    diag_debug_retire:
    assert property (
        @(negedge clk) disable iff (rst)
        g_wb_valid && g_wb_rd != 0
        |-> debug_wb_have_inst
    );

    // ------------------------------------------------
    // Coverage
    // ------------------------------------------------

    c_accept:
    cover property (
        @(posedge clk) disable iff (rst)
        accept_dotp
    );

    c_ex:
    cover property (
        @(posedge clk) disable iff (rst)
        g_ex_valid
    );

    c_mem:
    cover property (
        @(posedge clk) disable iff (rst)
        g_mem_valid
    );

    c_wb:
    cover property (
        @(negedge clk) disable iff (rst)
        g_wb_valid && rf_write
    );

    c_x0:
    cover property (
        @(negedge clk) disable iff (rst)
        g_wb_valid && g_wb_rd == 0
    );

    c_squash:
    cover property (
        @(posedge clk) disable iff (rst)
        legal_dotp(IF_ID_INSTR) && flush && !stall
    );

    c_consecutive:
    cover property (
        @(posedge clk) disable iff (rst)
        g_ex_valid && g_mem_valid
    );

    c_consecutive_same_rd:
    cover property (
        @(posedge clk) disable iff (rst)
        g_ex_valid && g_mem_valid &&
        g_ex_instr[11:7] != 0 &&
        g_ex_instr[11:7] == g_mem_rd
    );

    c_three_inflight:
    cover property (
        @(posedge clk) disable iff (rst)
        g_ex_valid && g_mem_valid && g_wb_valid
    );

    c_nonzero_result:
    cover property (
        @(negedge clk) disable iff (rst)
        g_wb_valid && rf_write &&
        g_wb_result != 0
    );

    c_debug_mismatch:
    cover property (
        @(negedge clk) disable iff (rst)
        g_wb_valid && rf_write &&
        !debug_wb_have_inst
    );

endmodule

bind myCPU j15_checker checker_inst (.*);

module rf_checker (
    input clk,
    input we,
    input [4:0] rs1,
    input [4:0] rs2,
    input [4:0] rd,
    input [4:0] rd3_addr,
    input [31:0] rd1,
    input [31:0] rd2,
    input [31:0] rd3
);

    p3_rf_x0_rs1:
    assert property (
        @(posedge clk)
        rs1 == 0 |-> rd1 == 0
    );

    p3_rf_x0_rs2:
    assert property (
        @(posedge clk)
        rs2 == 0 |-> rd2 == 0
    );

    p3_rf_x0_acc:
    assert property (
        @(posedge clk)
        rd3_addr == 0 |-> rd3 == 0
    );

    c_rf_attempt_x0_write:
    cover property (
        @(negedge clk)
        we && rd == 0
    );

endmodule

bind register_file rf_checker rf_check (.*);

module squash_checker (
    input clk,
    input rst,
    input stall,
    input flush,
    input [31:0] IF_ID_INSTR,
    input [4:0] ID_EX_RD,
    input ID_EX_MEM_WRITE,
    input ID_EX_CSR_WRITE,
    input [4:0] EX_MEM_RD,
    input EX_MEM_MEM_WRITE,
    input EX_MEM_REG_WRITE,
    input [4:0] MEM_WB_RD,
    input MEM_WB_REG_WRITE
);

    wire legal_dotp =
        IF_ID_INSTR[6:0] == 7'b0001011 &&
        IF_ID_INSTR[14:12] == 3'b000 &&
        IF_ID_INSTR[31:25] == 7'b0000000;

    wire squash_dotp =
        legal_dotp && flush && !stall;

    reg sq_ex;
    reg sq_mem;
    reg sq_wb;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            sq_ex  <= 0;
            sq_mem <= 0;
            sq_wb  <= 0;
        end
        else begin
            sq_ex  <= squash_dotp;
            sq_mem <= sq_ex;
            sq_wb  <= sq_mem;
        end
    end

    p3_squash_ex_no_effect:
    assert property (
        @(posedge clk) disable iff (rst)
        sq_ex |->
        ID_EX_RD == 0 &&
        !ID_EX_MEM_WRITE &&
        !ID_EX_CSR_WRITE
    );

    p3_squash_mem_no_effect:
    assert property (
        @(posedge clk) disable iff (rst)
        sq_mem |->
        !(EX_MEM_REG_WRITE && EX_MEM_RD != 0) &&
        !EX_MEM_MEM_WRITE
    );

    p3_squash_wb_no_effect:
    assert property (
        @(negedge clk) disable iff (rst)
        sq_wb |->
        !(MEM_WB_REG_WRITE && MEM_WB_RD != 0)
    );

    c_squash_to_wb:
    cover property (
        @(negedge clk) disable iff (rst)
        sq_wb
    );

endmodule

bind myCPU squash_checker
    squash_check (.*);
