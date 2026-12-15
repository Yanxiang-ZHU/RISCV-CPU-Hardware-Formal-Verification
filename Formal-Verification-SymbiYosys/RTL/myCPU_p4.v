module myCPU_p4 (
        input clk,
        input rst,
        input [31:0] mem_data,
        // instruction word.  In the repository this was driven hierarchically
        // from the SoC (.spo(Core_cpu.instr)), which Yosys rejects; it is a
        // proper input port here.
        input [31:0] instr,
        output debug_wb_have_inst, // whether an instruction writes back this cycle (single-cycle CPU: may stay 1 after reset)
        output [31:0] debug_wb_pc,
        output debug_wb_ena,       // register-file write enable on writeback (don't-care when wb_have_inst=0)
        output [4:0] debug_wb_reg,      // destination register on writeback (don't-care when wb_ena or wb_have_inst=0)
        output [31:0] debug_wb_value,     // value written on writeback (don't-care when wb_ena or wb_have_inst=0)
        output debug_wb_sw,        // Debug signal for store word operation, can be used for debugging purposes
        output debug_wb_j,
        output reg [31:0] branch_taken_count,
        output reg [31:0] branch_mispredict_count,
        // ---- harness-only monitor ports (P3/P4/P5). Behaviour unchanged.
        output [31:0]  mon_pc,
        output [31:0]  mon_if_id_instr,
        output [31:0]  mon_id_ex_instr,
        output [31:0]  mon_instr_new,
        output [31:0]  mon_id_ex_acc,
        output [31:0]  mon_acc_fwd,
        output        mon_id_ex_alu_pc_select,
        output        mon_id_ex_alu_src,
        output [31:0]  mon_alu_a,
        output [31:0]  mon_alu_b,
        output [31:0]  mon_ex_mem_pc,
        output [31:0]  mon_ex_mem_alu_result,
        output [31:0]  mon_mem_wb_value,
        output [31:0]  mon_x0,
        output [4:0]  mon_id_ex_alu_op,
        output [4:0]  mon_id_ex_rd,
        output [4:0]  mon_id_ex_rs1_addr,
        output [4:0]  mon_id_ex_rs2_addr,
        output [4:0]  mon_ex_mem_rd,
        output [4:0]  mon_mem_wb_rd,
        output  mon_id_ex_reg_write,
        output  mon_ex_mem_reg_write,
        output  mon_mem_wb_reg_write,
        output  mon_ex_mem_jump,
        output  mon_ex_mem_mem_to_reg,
        output  mon_mem_wb_mem_to_reg,
        output  mon_id_ex_mem_read,
        output  mon_stall,
        output  mon_flush,
        // ---- store-data path monitors (S3 investigation) ----
        output        mon_id_ex_mem_write,
        output [31:0] mon_id_ex_rs2,
        output [31:0] mon_ex_mem_rs2,
        output [1:0]  mon_forward_mem,
        output [31:0] mon_mem_wb_instr
    );

    // pc register
    reg [31:0] pc;


    // Pipeline registers
    reg [31:0] IF_ID_PC,IF_ID_INSTR;
    reg        IF_ID_RST;
    reg [31:0] ID_EX_PC, ID_EX_RS1, ID_EX_RS2, ID_EX_IMM,ID_EX_INSTR,ID_EX_PREDICTED_TARGET;
    reg [31:0] ID_EX_ACC;   // DOTP accumulator operand, captured in ID
    reg [4:0]  ID_EX_RD, ID_EX_RS1_ADDR, ID_EX_RS2_ADDR;
    reg [4:0]  ID_EX_ALU_OP;
    reg        ID_EX_REG_WRITE, ID_EX_ALU_SRC, ID_EX_MEM_READ, ID_EX_MEM_WRITE;
    reg        ID_EX_MEM_TO_REG, ID_EX_BRANCH, ID_EX_BRANCH_TAKEN,ID_EX_JUMP, ID_EX_CSR_WRITE, ID_EX_ALU_PC_SELECT,ID_EX_PREDICTED_TAKEN;
    reg [2:0]  ID_EX_MEM_SIZE;
    reg        ID_EX_RST;
    reg [31:0] EX_MEM_PC, EX_MEM_ALU_RESULT, EX_MEM_RS2,EX_MEM_INSTR,EX_MEM_BRANCH_TARGET,EX_MEM_PREDICTED_TARGET;
    reg [4:0]  EX_MEM_RD;
    reg        EX_MEM_REG_WRITE, EX_MEM_MEM_READ, EX_MEM_MEM_WRITE;
    reg        EX_MEM_MEM_TO_REG, EX_MEM_BRANCH, EX_MEM_JUMP, EX_MEM_BRANCH_TAKEN;
    reg [2:0]  EX_MEM_MEM_SIZE;
    reg        EX_MEM_FLUSH, EX_MEM_STALL;
    reg        EX_MEM_RST;
    reg [31:0] MEM_WB_PC, MEM_WB_ALU_RESULT, MEM_WB_MEM_DATA,MEM_WB_INSTR;
    reg [4:0]  MEM_WB_RD;
    reg        MEM_WB_REG_WRITE, MEM_WB_MEM_TO_REG, MEM_WB_JUMP;
    reg        MEM_WB_FLUSH, MEM_WB_STALL;
    reg        MEM_WB_RST;
    reg        WB_RST;
    reg        WB_FLUSH;
    reg        WB_STALL;

    // Data paths -- restore the next pc (normal or branch or jump)
    wire signed [31:0] imm;
    wire [31:0] alu_result;
    wire branch_taken;
    reg [31:0] pc_plus_4;
    wire [31:0] reg_rs1, reg_rs2;
    wire [6:0] opcode;
    wire [31:0] branch_target = ID_EX_PC + alu_result;
    wire [1:0] forward_a, forward_b;
    wire [1:0] forward_mem;
    wire [1:0] forward_jalr;
    wire [31:0] acc_raw;       // rd read as an operand, straight out of the register file
    wire [31:0] acc_fwd;       // accumulator after forwarding
    wire [31:0] wb_value;      // the value the MEM/WB stage writes back

    wire jump;
    wire [4:0] rs1, rs2, rd;


    // Instruction memory interface
    wire [31:0] instr_new;
    wire flush;
    wire stall;

    // branch predictor
    wire predicted_taken;
    wire [31:0] predicted_target;
    reg update_en;
    reg [31:0] update_pc;
    reg update_taken;
    reg [31:0] update_target;
    always @(*) begin
        if (rst) begin
            pc = 32'h0000_0000;
        end
        else if(stall) begin
            pc = IF_ID_PC; // stall, keep the current pc
        end
        else if (ID_EX_JUMP) begin
            pc = alu_result;
        end
        else if ((branch_taken && !ID_EX_PREDICTED_TAKEN) || (branch_taken && ID_EX_PREDICTED_TAKEN && (branch_target != ID_EX_PREDICTED_TARGET))) begin
            pc = branch_target;
        end
        else if (predicted_taken) begin
            pc = predicted_target;
        end
        else if(ID_EX_BRANCH && !branch_taken && (ID_EX_PREDICTED_TAKEN == 1'b1)) begin
            pc= ID_EX_PC + 4;
        end
        else begin
            pc = pc_plus_4; // normal case, pc + 4
        end
    end
    assign instr_new=(flush) ? 32'h00000013 : IF_ID_INSTR;



    branch_predictor BP(
                         .clk(clk),
                         .rst(rst),
                         .pc_current(pc),
                         .predicted_taken(predicted_taken),
                         .predicted_target(predicted_target),
                         .update_en(update_en),
                         .update_pc(update_pc),
                         .update_taken(update_taken),
                         .update_target(update_target)
                     );


    // Control signals
    wire reg_write, alu_src, mem_read, mem_write, mem_to_reg, branch, csr_write, alu_pc_select;
    wire [4:0] alu_op;
    wire [2:0] imm_type;
    wire [2:0] mem_size;

    control_unit CU(
                     .instr(instr_new),
                     .reg_write(reg_write),
                     .alu_src(alu_src),
                     .mem_read(mem_read),
                     .mem_write(mem_write),
                     .mem_to_reg(mem_to_reg),
                     .branch(branch),
                     .jump(jump),
                     .csr_write(csr_write),
                     .alu_op(alu_op),
                     .imm_type(imm_type),
                     .mem_size(mem_size),
                     .rs1(rs1),
                     .rs2(rs2),
                     .rd(rd),
                     .opcode(opcode),
                     .alu_pc_select(alu_pc_select)
                 );

    // Immediate generator
    immediate_gen IG(
                      .instr(instr_new),
                      .imm_type(imm_type),
                      .imm(imm)
                  );
    // Register file
    assign wb_value = MEM_WB_JUMP ? (MEM_WB_PC + 4) :
                      (MEM_WB_MEM_TO_REG ? MEM_WB_MEM_DATA : MEM_WB_ALU_RESULT);

    register_file RF(
                      .clk(clk),
                      .we(MEM_WB_REG_WRITE),
                      .rs1(rs1),
                      .rs2(rs2),
                      .rd(MEM_WB_RD),
                      .wd(wb_value),
                      .rd1(reg_rs1),
                      .rd2(reg_rs2),
                      .rd3_addr(rd),
                      .rd3(acc_raw)
                  );

    // Forwarding unit
    forwarding_unit FU(
                        .ID_EX_RS1_ADDR(ID_EX_RS1_ADDR),
                        .ID_EX_RS2_ADDR(ID_EX_RS2_ADDR),
                        .ID_EX_RD(ID_EX_RD),
                        .jump(jump),
                        .rs1(rs1),
                        .EX_MEM_RD(EX_MEM_RD),
                        .MEM_WB_RD(MEM_WB_RD),
                        .ID_EX_REG_WRITE(ID_EX_REG_WRITE),
                        .EX_MEM_REG_WRITE(EX_MEM_REG_WRITE),
                        .MEM_WB_REG_WRITE(MEM_WB_REG_WRITE),
                        .ID_EX_MEM_WRITE(ID_EX_MEM_WRITE),
                        .EX_MEM_MEM_READ(EX_MEM_MEM_READ),
                        .forward_a(forward_a),
                        .forward_b(forward_b),
                        .forward_mem(forward_mem),
                        .forward_jalr(forward_jalr)
                    );

    // Hazard detection -- two cases: load-use hazard and branch hazard

    hazard_detection_unit HDU(
                              .ID_EX_MEM_READ(ID_EX_MEM_READ),
                              .ID_EX_RD(ID_EX_RD),
                              .IF_ID_RS1(rs1),
                              .IF_ID_RS2(rs2),
                              .ID_EX_JUMP(ID_EX_JUMP),
                              .branch_target(branch_target),
                              .ID_EX_PREDICTED_TARGET(ID_EX_PREDICTED_TARGET),
                              .branch_taken(branch_taken),
                              .ID_EX_PREDICTED_TAKEN(ID_EX_PREDICTED_TAKEN),
                              .ID_EX_BRANCH(ID_EX_BRANCH),
                              .mem_write(mem_write),
                              .rd(rd),
                              // NOTE: the original connected .ID_EX_RS2_ADDR
                              // (ID_EX_RS2_ADDR) here. That is a second driver: the
                              // hazard unit declares the port as an output but never
                              // assigns it, while myCPU assigns the same reg
                              // procedurally. iverilog rejects the double drive;
                              // Vivado silently merges them. Left unconnected.
                              .id_is_dotp(IF_ID_INSTR[6:0] == 7'b0001011),
                              .id_rd(rd),
                              .stall(stall),
                              .flush(flush)
                          );



    wire [31:0] forwarded_rs1 =
         (forward_a == 2'b00) ? ID_EX_RS1 :
         (forward_a == 2'b01) ? (MEM_WB_JUMP ? (MEM_WB_PC + 4) : (MEM_WB_MEM_TO_REG ? MEM_WB_MEM_DATA : MEM_WB_ALU_RESULT)) :
         (forward_a == 2'b10) ? (EX_MEM_JUMP ? (EX_MEM_PC + 4) : (EX_MEM_MEM_TO_REG ? mem_data : EX_MEM_ALU_RESULT)) :
         ID_EX_RS1;



    wire [31:0] alu_in1 = (ID_EX_ALU_PC_SELECT) ? ID_EX_PC : forwarded_rs1;

    // S2: the rs2 bypass must make the same jump selection the rs1 bypass makes.
    // Without it a consumer reading the link register as rs2 within two cycles of
    // jal/jalr receives EX_MEM/MEM_WB_ALU_RESULT (the target address) instead of
    // PC+4. Found by p3_p4_top.sv, counterexample at step 5.
    //   Compile with -DDOTP_NO_S2_FWD to reproduce.
`ifdef DOTP_NO_S2_FWD
    wire [31:0] alu_in2 = (forward_b == 2'b00) ? (ID_EX_ALU_SRC ? ID_EX_IMM : ID_EX_RS2) :
         (forward_b == 2'b01) ? (ID_EX_ALU_SRC ? ID_EX_IMM : (MEM_WB_MEM_TO_REG ? MEM_WB_MEM_DATA : MEM_WB_ALU_RESULT)) :
         (forward_b == 2'b10) ? (ID_EX_ALU_SRC ? ID_EX_IMM : EX_MEM_ALU_RESULT) :
         (ID_EX_ALU_SRC ? ID_EX_IMM : ID_EX_RS2);  // alu_in2 can be immediate while alu_in1 is not
`else
    wire [31:0] alu_in2 = (forward_b == 2'b00) ? (ID_EX_ALU_SRC ? ID_EX_IMM : ID_EX_RS2) :
         (forward_b == 2'b01) ? (ID_EX_ALU_SRC ? ID_EX_IMM : (MEM_WB_JUMP ? (MEM_WB_PC + 4) : (MEM_WB_MEM_TO_REG ? MEM_WB_MEM_DATA : MEM_WB_ALU_RESULT))) :
         (forward_b == 2'b10) ? (ID_EX_ALU_SRC ? ID_EX_IMM : (EX_MEM_JUMP ? (EX_MEM_PC + 4) : EX_MEM_ALU_RESULT)) :
         (ID_EX_ALU_SRC ? ID_EX_IMM : ID_EX_RS2);  // alu_in2 can be immediate while alu_in1 is not
`endif

    // Accumulator forwarding: DOTP reads rd as an operand, but rd is not in the
    // rs1/rs2 fields, so the forwarding unit (which only compares those two address
    // fields) has no path for it.  This mux is that path.
    //   compile with -D DOTP_NO_ACC_FWD to remove it and reproduce the bug.
`ifdef DOTP_NO_ACC_FWD
    assign acc_fwd = ID_EX_ACC;
`else
    assign acc_fwd =
        (EX_MEM_REG_WRITE && EX_MEM_RD != 5'b0 && EX_MEM_RD == ID_EX_RD)
            ? (EX_MEM_JUMP ? (EX_MEM_PC + 4)
                           : (EX_MEM_MEM_TO_REG ? mem_data : EX_MEM_ALU_RESULT))
        : (MEM_WB_REG_WRITE && MEM_WB_RD != 5'b0 && MEM_WB_RD == ID_EX_RD)
            ? wb_value
        : ID_EX_ACC;
`endif

    // ALU
    alu ALU(
            .a(alu_in1),
            .b(alu_in2),
            .ID_EX_IMM(ID_EX_IMM),
            .alu_op(ID_EX_ALU_OP),
            .pc(ID_EX_PC),
            .acc(acc_fwd),
            .result(alu_result),
            .branch_taken(branch_taken)
        );





    // Pipeline CPU
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            // Reset all pipeline registers
            IF_ID_PC <= 32'b0;
            IF_ID_INSTR<=32'b0;
            IF_ID_RST <= 1'b1;

            ID_EX_PC <= 32'b0;
            ID_EX_RS1 <= 32'b0;
            ID_EX_RS2 <= 32'b0;
            ID_EX_IMM <= 32'b0;
            ID_EX_RD <= 5'b0;
            ID_EX_RS1_ADDR <= 5'b0;
            ID_EX_RS2_ADDR <= 5'b0;
            ID_EX_ALU_OP <= 5'b0;
            ID_EX_ACC <= 32'b0;
            ID_EX_REG_WRITE <= 1'b0;
            ID_EX_ALU_SRC <= 1'b0;
            ID_EX_MEM_READ <= 1'b0;
            ID_EX_MEM_WRITE <= 1'b0;
            ID_EX_MEM_TO_REG <= 1'b0;
            ID_EX_BRANCH <= 1'b0;
            ID_EX_JUMP <= 1'b0;
            ID_EX_CSR_WRITE <= 1'b0;
            ID_EX_MEM_SIZE <= 3'b0;
            ID_EX_RST <= 1'b1;
            ID_EX_INSTR <= 32'b0;

            EX_MEM_PC <= 32'b0;
            EX_MEM_ALU_RESULT <= 32'b0;
            EX_MEM_RS2 <= 32'b0;
            EX_MEM_RD <= 5'b0;
            EX_MEM_REG_WRITE <= 1'b0;
            EX_MEM_MEM_READ <= 1'b0;
            EX_MEM_MEM_WRITE <= 1'b0;
            EX_MEM_MEM_TO_REG <= 1'b0;
            EX_MEM_BRANCH <= 1'b0;
            EX_MEM_JUMP <= 1'b0;
            EX_MEM_BRANCH_TAKEN <= 1'b0;
            EX_MEM_MEM_SIZE <= 3'b0;
            EX_MEM_FLUSH <= 1'b0;
            EX_MEM_STALL <= 1'b0;
            EX_MEM_RST <= 1'b1;
            EX_MEM_INSTR <= 32'b0;

            MEM_WB_PC <= 32'b0;
            MEM_WB_ALU_RESULT <= 32'b0;
            MEM_WB_MEM_DATA <= 32'b0;
            MEM_WB_RD <= 5'b0;
            MEM_WB_REG_WRITE <= 1'b0;
            MEM_WB_MEM_TO_REG <= 1'b0;
            MEM_WB_JUMP <= 1'b0;
            MEM_WB_FLUSH <= 1'b0;
            MEM_WB_STALL <= 1'b0;
            MEM_WB_RST <= 1'b1;
            MEM_WB_INSTR <= 32'b0;


            WB_RST <= 1'b1;
            WB_FLUSH <= 1'b0;
            WB_STALL <= 1'b0;
        end
        else begin
            // IF/ID stage
            if (!stall) begin
                pc_plus_4 <= pc + 4;
                IF_ID_PC <= pc;
                IF_ID_INSTR<=instr;
            end

            // ID/EX stage
            if (!stall) begin
                ID_EX_PC <= IF_ID_PC;
                ID_EX_RS1 <= reg_rs1;
                ID_EX_RS2 <= reg_rs2;
                ID_EX_IMM <= imm;
                ID_EX_RD <= rd;
                ID_EX_RS1_ADDR <= rs1;
                ID_EX_RS2_ADDR <= rs2;
                ID_EX_ALU_OP <= alu_op;
                ID_EX_ACC <= acc_raw;
                ID_EX_REG_WRITE <= reg_write;
                ID_EX_ALU_SRC <= alu_src;
                ID_EX_MEM_READ <= mem_read;
                ID_EX_MEM_WRITE <= mem_write;
                ID_EX_MEM_TO_REG <= mem_to_reg;
                ID_EX_BRANCH <= branch;
                ID_EX_JUMP <= jump;
                ID_EX_CSR_WRITE <= csr_write;
                ID_EX_MEM_SIZE <= mem_size;
                ID_EX_RST <= rst;
                ID_EX_INSTR <= IF_ID_INSTR;
                ID_EX_PREDICTED_TARGET <= predicted_target;
                ID_EX_ALU_PC_SELECT <= alu_pc_select;
                ID_EX_PREDICTED_TAKEN <= predicted_taken;


            end
            else begin

                // Insert bubble (NOP): clear every field, not just the control
                // bits.  A bubble that keeps the previous instruction's rd /
                // rs1_addr / rs2_addr / INSTR / ALU_OP still looks like a real
                // instruction to anything keyed on those fields -- the store
                // data path, the jalr target path and the debug bus among them.
                //   Compile with -DDOTP_NO_BUBBLE_CLEAR to reproduce.
`ifndef DOTP_NO_BUBBLE_CLEAR
                ID_EX_PC             <= 32'b0;
                ID_EX_RS1            <= 32'b0;
                ID_EX_RS2            <= 32'b0;
                ID_EX_IMM            <= 32'b0;
                ID_EX_RD             <= 5'b0;
                ID_EX_RS1_ADDR       <= 5'b0;
                ID_EX_RS2_ADDR       <= 5'b0;
                ID_EX_ALU_OP         <= 5'b0;
                ID_EX_ACC            <= 32'b0;
                ID_EX_INSTR          <= 32'h00000013;
                ID_EX_ALU_PC_SELECT  <= 1'b0;
                ID_EX_PREDICTED_TAKEN <= 1'b0;
`endif
                ID_EX_REG_WRITE  <= 1'b0;
                ID_EX_ALU_SRC    <= 1'b0;
                ID_EX_MEM_READ   <= 1'b0;
                ID_EX_MEM_WRITE  <= 1'b0;
                ID_EX_MEM_TO_REG <= 1'b0;
                ID_EX_BRANCH     <= 1'b0;
                ID_EX_JUMP       <= 1'b0;
                ID_EX_CSR_WRITE  <= 1'b0;
                ID_EX_MEM_SIZE   <= 3'b0;
            end

            // EX/MEM stage
            EX_MEM_PC <= ID_EX_PC;
            EX_MEM_ALU_RESULT <= alu_result;
            EX_MEM_RS2 <= (forward_mem == 2'b01) ? mem_data : ((forward_mem == 2'b10) ? (MEM_WB_MEM_TO_REG ? MEM_WB_MEM_DATA : MEM_WB_ALU_RESULT) : ((forward_mem == 2'b11) ? EX_MEM_ALU_RESULT : ID_EX_RS2));
            EX_MEM_RD <= ID_EX_RD;
            EX_MEM_REG_WRITE <= ID_EX_REG_WRITE;
            EX_MEM_MEM_READ <= ID_EX_MEM_READ;
            EX_MEM_MEM_WRITE <= ID_EX_MEM_WRITE;
            EX_MEM_MEM_TO_REG <= ID_EX_MEM_TO_REG;
            EX_MEM_BRANCH <= ID_EX_BRANCH;
            EX_MEM_JUMP <= ID_EX_JUMP;
            EX_MEM_BRANCH_TAKEN <= branch_taken ;
            EX_MEM_MEM_SIZE <= ID_EX_MEM_SIZE;
            EX_MEM_FLUSH <= flush;
            EX_MEM_STALL <= stall;
            EX_MEM_RST <= ID_EX_RST;
            EX_MEM_INSTR <= ID_EX_INSTR;
            EX_MEM_PREDICTED_TARGET <= ID_EX_PREDICTED_TARGET;

            update_en     <= ID_EX_BRANCH;
            update_pc     <= ID_EX_PC;
            update_taken  <= branch_taken;
            update_target <= (branch_taken) ? branch_target : ID_EX_PREDICTED_TARGET;


            // MEM/WB stage
            MEM_WB_PC <= EX_MEM_PC;
            MEM_WB_ALU_RESULT <= EX_MEM_ALU_RESULT;
            MEM_WB_MEM_DATA <= mem_data;
            MEM_WB_RD <= EX_MEM_RD;
            MEM_WB_REG_WRITE <= EX_MEM_REG_WRITE;
            MEM_WB_MEM_TO_REG <= EX_MEM_MEM_TO_REG;
            MEM_WB_JUMP <= EX_MEM_JUMP;
            MEM_WB_FLUSH <= EX_MEM_FLUSH;
            MEM_WB_STALL <= EX_MEM_STALL;
            MEM_WB_RST <= EX_MEM_RST;
            MEM_WB_INSTR <= EX_MEM_INSTR;

            WB_RST<=MEM_WB_RST;
            WB_FLUSH<=MEM_WB_FLUSH;
            WB_STALL<=MEM_WB_STALL;
        end
    end
    assign debug_wb_have_inst = (!(WB_FLUSH || WB_STALL) && (!WB_RST)); // an instruction writes back this cycle
    assign debug_wb_pc        = MEM_WB_PC;         // instruction address in the writeback stage
    assign debug_wb_ena       = MEM_WB_REG_WRITE;  // register-file write enable
    assign debug_wb_reg       = MEM_WB_RD;         // writeback destination register index
    assign debug_wb_value     = MEM_WB_JUMP ? (MEM_WB_PC + 4) :(MEM_WB_MEM_TO_REG ? MEM_WB_MEM_DATA : MEM_WB_ALU_RESULT); // writeback data
    assign debug_wb_sw = (MEM_WB_INSTR[6:0]==7'b0100011); // Debug signal for store word operation, can be used for debugging purposes
    assign debug_wb_j =0; // Debug signal for jump operation, can be used for debugging purposes

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            branch_taken_count <= 0;
            branch_mispredict_count <= 0;
        end
        else begin
            if (branch) begin
                branch_taken_count <= branch_taken_count + 1;
            end
            if (( (branch_taken!= ID_EX_PREDICTED_TAKEN) || (branch_target != ID_EX_PREDICTED_TARGET)) && (ID_EX_BRANCH)) begin
                branch_mispredict_count <= branch_mispredict_count + 1;
            end
        end
    end

    // ---- harness-only monitor assignments ----
    assign mon_pc = pc;
    assign mon_if_id_instr = IF_ID_INSTR;
    assign mon_id_ex_instr = ID_EX_INSTR;
    assign mon_instr_new = instr_new;
    assign mon_id_ex_acc = ID_EX_ACC;
    assign mon_acc_fwd = acc_fwd;
    assign mon_id_ex_alu_pc_select = ID_EX_ALU_PC_SELECT;
    assign mon_id_ex_alu_src = ID_EX_ALU_SRC;
    assign mon_alu_a = alu_in1;
    assign mon_alu_b = alu_in2;
    assign mon_ex_mem_pc = EX_MEM_PC;
    assign mon_ex_mem_alu_result = EX_MEM_ALU_RESULT;
    assign mon_mem_wb_value = wb_value;
    // x0's *storage cell* is not observable from outside register_file without a
    // hierarchical reference, and Yosys 0.70 cannot resolve one: `RF.registers`
    // becomes an implicit 1-bit wire and the range select on it evaluates to
    // undef, which silently vacuums out any property built on it.  What is
    // observable -- and is what the P3 x0 claim actually rests on -- is the
    // read/write interface: the read mux returns 0 for address 0 on all three
    // ports, and the write port is gated by `we && rd != 0`.  This port therefore
    // reports the *architectural* value of x0 (always 0).  The storage-level
    // claim is proven through those two paths instead, in p3_p4_top.sv.
    assign mon_x0 = 32'b0;
    assign mon_id_ex_alu_op = ID_EX_ALU_OP;
    assign mon_id_ex_rd = ID_EX_RD;
    assign mon_id_ex_rs1_addr = ID_EX_RS1_ADDR;
    assign mon_id_ex_rs2_addr = ID_EX_RS2_ADDR;
    assign mon_ex_mem_rd = EX_MEM_RD;
    assign mon_mem_wb_rd = MEM_WB_RD;
    assign mon_id_ex_reg_write = ID_EX_REG_WRITE;
    assign mon_ex_mem_reg_write = EX_MEM_REG_WRITE;
    assign mon_mem_wb_reg_write = MEM_WB_REG_WRITE;
    assign mon_ex_mem_jump = EX_MEM_JUMP;
    assign mon_ex_mem_mem_to_reg = EX_MEM_MEM_TO_REG;
    assign mon_mem_wb_mem_to_reg = MEM_WB_MEM_TO_REG;
    assign mon_id_ex_mem_read = ID_EX_MEM_READ;
    // ---- store-data path (added for the S3 investigation; observe only) ----
    assign mon_id_ex_mem_write = ID_EX_MEM_WRITE;
    assign mon_id_ex_rs2 = ID_EX_RS2;
    assign mon_ex_mem_rs2 = EX_MEM_RS2;
    assign mon_forward_mem = forward_mem;
    assign mon_mem_wb_instr = MEM_WB_INSTR;
    assign mon_stall = stall;
    assign mon_flush = flush;

endmodule
