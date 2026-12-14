module Multiplierless_FIR_Filter #(
    parameter IN_WIDTH  = cic_parameters_pkg::OUT_WIDTH,
    parameter OUT_WIDTH = cic_parameters_pkg::OUT_WIDTH,
    parameter MAX_WIDTH = cic_parameters_pkg::MAX_WIDTH,
    parameter NUM_COEF  = cic_parameters_pkg::NUM_COEF,
    parameter NUM_STAGES = cic_parameters_pkg::NUM_STAGES,
    parameter NUM_CALC = cic_parameters_pkg::NUM_CALC,

    parameter int PRE_COEF_ADD [2][NUM_STAGES][NUM_CALC] = cic_parameters_pkg::PRE_COEF_ADD,

    parameter int PRE_COEF_SHIFT [2][NUM_STAGES][NUM_CALC] = cic_parameters_pkg::PRE_COEF_SHIFT,

    parameter int OSHIFT [NUM_STAGES][NUM_CALC] = cic_parameters_pkg::OSHIFT,

    parameter int TARG_COEF [NUM_STAGES][NUM_CALC] = cic_parameters_pkg::TARG_COEF
)(

    input clk,
    input rst,

    input [IN_WIDTH-1 : 0] i_x,

    output [OUT_WIDTH-1 : 0] o_y

);

    logic [MAX_WIDTH-1 : 0] out_sum;

    (* dont_touch = "true" *) logic [MAX_WIDTH-1 : 0] coef [NUM_COEF];
    (* dont_touch = "true" *) logic [MAX_WIDTH-1 : 0] dd [NUM_COEF-1] = '{default : 0};

    (* dont_touch = "true" *) mcm_core #(
        .IN_WIDTH(IN_WIDTH),
        .MAX_WIDTH(MAX_WIDTH),
        .NUM_COEF(NUM_COEF),
        .NUM_STAGES(NUM_STAGES),
        .NUM_CALC(NUM_CALC),
        .PRE_COEF_ADD(PRE_COEF_ADD),
        .PRE_COEF_SHIFT(PRE_COEF_SHIFT),
        .OSHIFT(OSHIFT),
        .TARG_COEF(TARG_COEF)
    ) MCM
    (
        .clk(clk),
        .rst(rst),
        .i_x(i_x),
        .coef(coef)
    );

    generate
        always_ff @(posedge clk) begin
            if (rst) begin
                dd <= '{default : '0};
            end else begin
                for(int i = 0; i < NUM_COEF-2; i++) begin
                    dd[i] <= dd[i+1] + coef[i+1];
                end
                dd[NUM_COEF-2] <= coef[NUM_COEF-1];
            end
        end
    endgenerate

    assign out_sum = dd[0] + coef[0];
//    assign o_y = out_sum[OUT_WIDTH-1 : 0];
    assign o_y = out_sum >> 15;

endmodule
