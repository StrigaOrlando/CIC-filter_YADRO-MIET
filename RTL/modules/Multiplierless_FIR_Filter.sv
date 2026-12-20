module Multiplierless_FIR_Filter #(
    parameter int FIR_IN_WIDTH  = cic_parameters_pkg::OUT_WIDTH,
    parameter int FIR_MAX_WIDTH = cic_parameters_pkg::FIR_MAX_WIDTH,
    parameter int FIR_OUT_SHIFT = cic_parameters_pkg::FIR_OUT_SHIFT,
    parameter int FIR_OUT_WIDTH = cic_parameters_pkg::FIR_OUT_WIDTH,
    parameter int IN_FRAC_BITS = 0,
    parameter int ROUND_MODE = cic_parameters_pkg::ROUND_MODE,
    parameter int NUM_CHANNELS = cic_parameters_pkg::NUM_CHANNELS,
    parameter int TID_WIDTH = (NUM_CHANNELS <= 1) ? 1 : $clog2(NUM_CHANNELS),
    parameter int FIR_NUM_COEF = cic_parameters_pkg::FIR_NUM_COEF,
    parameter int FIR_NUM_STAGES = cic_parameters_pkg::FIR_NUM_STAGES,
    parameter int FIR_NUM_CALC = cic_parameters_pkg::FIR_NUM_CALC,
    parameter int FIR_PRE_COEF_ADD [2][FIR_NUM_STAGES][FIR_NUM_CALC] = cic_parameters_pkg::FIR_PRE_COEF_ADD,
    parameter int FIR_PRE_COEF_SHIFT [2][FIR_NUM_STAGES][FIR_NUM_CALC] = cic_parameters_pkg::FIR_PRE_COEF_SHIFT,
    parameter int FIR_OSHIFT [FIR_NUM_STAGES][FIR_NUM_CALC] = cic_parameters_pkg::FIR_OSHIFT,
    parameter int FIR_TARG_COEF [FIR_NUM_STAGES][FIR_NUM_CALC] = cic_parameters_pkg::FIR_TARG_COEF
)(
    input logic clk,
    input logic rst_n,
    input logic i_din_valid,
    input logic signed [FIR_IN_WIDTH-1:0] i_din,
    input logic [TID_WIDTH-1:0] i_tid,
    output logic o_dout_valid,
    output logic signed [FIR_OUT_WIDTH-1:0] o_dout,
    output logic [TID_WIDTH-1:0] o_tid
);
    localparam int MCM_LATENCY = FIR_NUM_STAGES-1;
    localparam int SCALE_SHIFT = FIR_OUT_SHIFT + IN_FRAC_BITS;
    localparam int ADJ_WIDTH = (FIR_MAX_WIDTH+1 > SCALE_SHIFT+2) ? FIR_MAX_WIDTH+1 : SCALE_SHIFT+2;
    localparam int DELAYS = (FIR_NUM_COEF > 1) ? FIR_NUM_COEF-1 : 1;
    logic signed [FIR_MAX_WIDTH-1:0] coef [FIR_NUM_COEF];
    logic signed [FIR_MAX_WIDTH-1:0] dd [NUM_CHANNELS][DELAYS];
    logic signed [FIR_MAX_WIDTH-1:0] dd_next [DELAYS];
    logic signed [FIR_MAX_WIDTH-1:0] out_sum;
    wire [TID_WIDTH-1:0] tid = (NUM_CHANNELS <= 1) ? '0 : i_tid;
    wire [TID_WIDTH-1:0] mcm_tid;
    wire mcm_valid;

    mcm_core #(
        .FIR_IN_WIDTH(FIR_IN_WIDTH), .FIR_MAX_WIDTH(FIR_MAX_WIDTH),
        .FIR_NUM_COEF(FIR_NUM_COEF), .FIR_NUM_STAGES(FIR_NUM_STAGES),
        .FIR_NUM_CALC(FIR_NUM_CALC), .FIR_PRE_COEF_ADD(FIR_PRE_COEF_ADD),
        .FIR_PRE_COEF_SHIFT(FIR_PRE_COEF_SHIFT), .FIR_OSHIFT(FIR_OSHIFT),
        .FIR_TARG_COEF(FIR_TARG_COEF)
    ) u_mcm (.clk(clk), .rst_n(rst_n), .i_x(i_din), .coef(coef));

    generate
        if (MCM_LATENCY == 0) begin : gen_no_latency
            assign mcm_tid = tid;
            assign mcm_valid = i_din_valid;
        end else begin : gen_latency
            logic [TID_WIDTH-1:0] tid_pipe [MCM_LATENCY];
            logic [MCM_LATENCY-1:0] valid_pipe;
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    valid_pipe <= '0;
                    for (int i=0;i<MCM_LATENCY;i++) tid_pipe[i] <= '0;
                end else begin
                    tid_pipe[0] <= tid;
                    valid_pipe[0] <= i_din_valid;
                    for (int i=1;i<MCM_LATENCY;i++) begin
                        tid_pipe[i] <= tid_pipe[i-1];
                        valid_pipe[i] <= valid_pipe[i-1];
                    end
                end
            end
            assign mcm_tid = tid_pipe[MCM_LATENCY-1];
            assign mcm_valid = valid_pipe[MCM_LATENCY-1];
        end
        if (FIR_NUM_COEF == 1) begin : gen_single
            assign out_sum = coef[0];
            assign dd_next[0] = '0;
        end else begin : gen_convolution
            assign out_sum = dd[mcm_tid][0] + coef[0];
            for (genvar j=0;j<FIR_NUM_COEF-2;j++) begin
                assign dd_next[j] = dd[mcm_tid][j+1] + coef[j+1];
            end
            assign dd_next[FIR_NUM_COEF-2] = coef[FIR_NUM_COEF-1];
        end
    endgenerate

    wire signed [ADJ_WIDTH-1:0] raw_extended = $signed(out_sum);
    wire fractional_nonzero;
    wire round_increment;
    generate
        if (SCALE_SHIFT > 0) begin : gen_fractional
            assign fractional_nonzero = |raw_extended[SCALE_SHIFT-1:0];
        end else begin : gen_integer
            assign fractional_nonzero = 1'b0;
        end
    endgenerate
    assign round_increment = fractional_nonzero &&
        ((ROUND_MODE == 1) || ((ROUND_MODE == 2) && raw_extended[ADJ_WIDTH-1]));
    wire signed [ADJ_WIDTH-1:0] scaled_sum =
        (raw_extended >>> SCALE_SHIFT) + $signed(ADJ_WIDTH'(round_increment));

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            o_dout <= '0;
            o_dout_valid <= 1'b0;
            o_tid <= '0;
            for (int c=0;c<NUM_CHANNELS;c++)
                for (int j=0;j<DELAYS;j++) dd[c][j] <= '0;
        end else begin
            o_dout_valid <= mcm_valid;
            if (mcm_valid) begin
                o_dout <= $signed(scaled_sum);
                o_tid <= mcm_tid;
                for (int j=0;j<DELAYS;j++) dd[mcm_tid][j] <= dd_next[j];
            end
        end
    end
endmodule
