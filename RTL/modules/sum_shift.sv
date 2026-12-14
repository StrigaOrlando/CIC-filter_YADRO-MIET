

module sum_shift #(
    parameter MAX_WIDTH = 8,
    parameter SHIFT_A = 1,
    parameter SHIFT_B = 1,
    parameter SIGN_A = 1,
    parameter SIGN_B = 1,
    parameter OSHIFT = 0
)(
    input [MAX_WIDTH-1:0] i_data_a,
    input [MAX_WIDTH-1:0] i_data_b,

    output logic [MAX_WIDTH-1:0] o_data
);

    wire [MAX_WIDTH-1:0] term_a = (SIGN_A < 0) ? -(i_data_a << SHIFT_A) : (i_data_a << SHIFT_A);
    wire [MAX_WIDTH-1:0] term_b = (SIGN_B < 0) ? -(i_data_b << SHIFT_B) : (i_data_b << SHIFT_B);
    wire [MAX_WIDTH-1:0] sum_ab;
//    always_comb sum_ab = term_a + term_b;
    assign sum_ab = term_a + term_b;
    assign o_data = sum_ab << OSHIFT;

endmodule
