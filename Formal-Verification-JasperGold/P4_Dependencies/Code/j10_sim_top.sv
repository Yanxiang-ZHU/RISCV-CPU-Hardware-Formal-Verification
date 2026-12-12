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


