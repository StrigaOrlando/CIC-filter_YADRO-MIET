module sum_shift #(
    parameter int FIR_MAX_WIDTH = 8,
    parameter int SHIFT_A = 1,
    parameter int SHIFT_B = 1,
    parameter int SIGN_A = 1,
    parameter int SIGN_B = 1,
    parameter int FIR_OSHIFT = 0
)(
    input  logic signed [FIR_MAX_WIDTH-1:0] i_data_a,
    input  logic signed [FIR_MAX_WIDTH-1:0] i_data_b,
    output logic signed [FIR_MAX_WIDTH-1:0] o_data
);
    wire signed [FIR_MAX_WIDTH-1:0] term_a =
        (SIGN_A == 0) ? '0 : ((SIGN_A < 0) ? -(i_data_a <<< SHIFT_A) : (i_data_a <<< SHIFT_A));
    wire signed [FIR_MAX_WIDTH-1:0] term_b =
        (SIGN_B == 0) ? '0 : ((SIGN_B < 0) ? -(i_data_b <<< SHIFT_B) : (i_data_b <<< SHIFT_B));
    wire signed [FIR_MAX_WIDTH-1:0] sum_ab = term_a + term_b;
    generate
        if (FIR_OSHIFT < 0)
            assign o_data = sum_ab >>> (-FIR_OSHIFT);
        else
            assign o_data = sum_ab <<< FIR_OSHIFT;
    endgenerate
endmodule
