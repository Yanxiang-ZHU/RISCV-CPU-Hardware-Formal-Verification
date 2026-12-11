// The DOTP encoding contract, transcribed from the submitted proposal (sec. 2).
// Kept as functions so the miter, the mutants and the Jasper wrappers all read
// the same definition.
function automatic logic is_custom0(input logic [31:0] w);
    is_custom0 = (w[6:0] == 7'b0001011);
endfunction

function automatic logic is_dotp_enc(input logic [31:0] w);
    is_dotp_enc = is_custom0(w) && (w[14:12] == 3'b000) && (w[31:25] == 7'b0000000);
endfunction

function automatic logic bad_funct3(input logic [31:0] w);
    bad_funct3 = is_custom0(w) && (w[14:12] != 3'b000);
endfunction

function automatic logic bad_funct7(input logic [31:0] w);
    bad_funct7 = is_custom0(w) && (w[14:12] == 3'b000) && (w[31:25] != 7'b0000000);
endfunction
