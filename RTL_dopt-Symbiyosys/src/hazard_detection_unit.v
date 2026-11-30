// This module implements a hazard detection unit for a RISC-V processor. It detects hazards in the pipeline and generates control signals to handle them.

module hazard_detection_unit(
        input ID_EX_MEM_READ,
        input [4:0] ID_EX_RD,
        input [4:0] IF_ID_RS1, IF_ID_RS2,
        input branch_taken,
        input ID_EX_JUMP,
        input mem_write,
        input [4:0] rd,
        input ID_EX_BRANCH,
        input [31:0] branch_target,
        input ID_EX_PREDICTED_TAKEN,
        input [31:0] ID_EX_PREDICTED_TARGET,
        // DOTP reads rd as the accumulator operand, so a load in EX that targets rd
        // is a load-use hazard too, even though rd is not in the rs1/rs2 fields.
        input id_is_dotp,
        input [4:0] id_rd,
        // The repository also declares "output reg [4:0] ID_EX_RS2_ADDR" here and
        // connects it to myCPU's own ID_EX_RS2_ADDR register. It is never assigned
        // in this module, so it was a second (undriven) driver of a pipeline
        // register. Removed.
        output reg stall,
        output reg flush
    );

    wire hazard1, hazard2, hazard3;
    assign hazard1 = (IF_ID_RS1 != 5'b0) ? (ID_EX_RD == IF_ID_RS1) : 1'b0;
    assign hazard2 = (IF_ID_RS2 != 5'b0) ? (ID_EX_RD == IF_ID_RS2) : 1'b0;
    assign hazard3 = (id_is_dotp && id_rd != 5'b0) ? (ID_EX_RD == id_rd) : 1'b0;

    always @(*) begin
        stall = ID_EX_MEM_READ && (hazard1 || hazard2 || hazard3) && ! (mem_write);
        flush = (branch_taken && (branch_target != ID_EX_PREDICTED_TARGET)) || ID_EX_JUMP || ( ID_EX_BRANCH && branch_taken==0 && ID_EX_PREDICTED_TAKEN ==1);
    end
endmodule
