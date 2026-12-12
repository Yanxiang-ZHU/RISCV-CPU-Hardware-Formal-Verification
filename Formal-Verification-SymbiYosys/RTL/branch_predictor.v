module branch_predictor(
        input         clk,
        input         rst,
        input  [31:0] pc_current,
        output reg    predicted_taken,
        output reg [31:0] predicted_target,
        input         update_en,
        input  [31:0] update_pc,
        input         update_taken,
        input  [31:0] update_target
    );

    integer i;
    // ----------- BHT: 1024-entry 2-bit saturation counter -------------
    reg [1:0] bht_table[0:1023];
    wire [9:0] bht_idx = pc_current[11:2];
    // assign predicted_taken = bht_table[bht_idx][1]; // high bit indicates prediction

    wire [9:0] bht_update_idx = update_pc[11:2];

    // ----------- BTB: 256-entry ------------
    reg [31:0] btb_target[0:255];
    reg [21:0] btb_tag   [0:255];
    reg        btb_valid [0:255];
    wire [7:0] btb_idx = pc_current[9:2];
    wire btb_hit = btb_valid[btb_idx] && (btb_tag[btb_idx] == pc_current[31:10]);

    always @(posedge clk) begin
        if (rst) begin
            predicted_target <= pc_current;
            predicted_taken <= 1'b0;
        end
        else begin
            predicted_target <= btb_hit ? btb_target[btb_idx] : (pc_current + 4);
            predicted_taken <= bht_table[bht_idx][1];
        end
    end

    // ----------- Update Logic -------------
    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < 1024; i = i + 1)
                bht_table[i] = 2'b01;  // default to weakly not taken
            for (i = 0; i < 256; i = i + 1) begin
                btb_tag[i]    = 22'b0;
                btb_target[i] = 32'b0;
                btb_valid[i]  = 1'b0;
            end
        end
        else if (update_en) begin
            // update BHT
            case ({update_taken, bht_table[bht_update_idx]})
                3'b100:
                    bht_table[bht_update_idx] <= 2'b01;
                3'b101:
                    bht_table[bht_update_idx] <= 2'b10;
                3'b110:
                    bht_table[bht_update_idx] <= 2'b11;
                3'b111:
                    bht_table[bht_update_idx] <= 2'b11;
                3'b000:
                    bht_table[bht_update_idx] <= 2'b00;
                3'b001:
                    bht_table[bht_update_idx] <= 2'b00;
                3'b010:
                    bht_table[bht_update_idx] <= 2'b01;
                3'b011:
                    bht_table[bht_update_idx] <= 2'b10;
            endcase

            // update BTB
            if (update_taken) begin
                btb_tag[update_pc[9:2]]    <= update_pc[31:10];
                btb_target[update_pc[9:2]] <= update_target;
                btb_valid[update_pc[9:2]]  <= 1'b1;
            end
        end
    end
endmodule
