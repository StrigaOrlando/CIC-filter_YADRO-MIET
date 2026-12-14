module mcm_core #(
    parameter IN_WIDTH = 12,
    parameter MAX_WIDTH = 30,
    parameter NUM_COEF = 12,
    parameter NUM_STAGES = 4,
    parameter NUM_CALC = 4,
    parameter int PRE_COEF_ADD [2][NUM_STAGES][NUM_CALC] = '{
        '{
            '{1, 1, 2, 1},
            '{1, 3, 3, 0},
            '{3, 7, 0, 0},
            '{10, 0, 0, 0}
        },
        '{
            '{1, 1, 2, 1},
            '{2, -1, -1, 0},
            '{7, 7, 0, 0},
            '{-2, 0, 0, 0}
        }
    },
    parameter int PRE_COEF_SHIFT [2][NUM_STAGES][NUM_CALC] = '{
        '{
            '{1, 2, 0, 6},
            '{4, 3, 3, 0},
            '{4, 3, 0, 0},
            '{0, 0, 0, 0}
        },
        '{
            '{0, 0, 0, 0},
            '{0, 0, 0, 0},
            '{0, 0, 0, 0},
            '{2, 0, 0, 0}
        }
    },
    parameter int OSHIFT [NUM_STAGES][NUM_CALC] = '{
        '{0, 0, 3, 0},
        '{0, 0, 1, 0},
        '{0, 0, 0, 0},
        '{0, 0, 0, 0}
    },
    parameter int TARG_COEF [NUM_STAGES][NUM_CALC] = '{
        '{0, 8, 2, 3},
        '{4, 0, 5, 0},
        '{6, 7, 0, 0},
        '{1, 0, 0, 0}
    }
)(
    input clk,
    input rst,

    input [IN_WIDTH-1:0] i_x,

    output [MAX_WIDTH-1 : 0] coef [NUM_COEF]
);
    function automatic int abs(input int val);
        return (val<0) ? -val : val;
    endfunction

    logic [MAX_WIDTH-1:0] pre_coef [NUM_STAGES][NUM_STAGES * NUM_CALC + 1] = '{default: 0};

    logic [MAX_WIDTH-1:0] wire_a [NUM_STAGES * NUM_CALC + 1];
    logic [MAX_WIDTH-1:0] wire_b [NUM_STAGES * NUM_CALC + 1];
    logic [MAX_WIDTH-1:0] wire_pre_coef [NUM_STAGES * NUM_CALC + 1];

    generate
        always_ff @(posedge clk) begin
            if (!rst) begin
                pre_coef[0][0] <= i_x;
                for (int i = 1; i < NUM_STAGES; i++) begin
                    pre_coef[i][0] <= pre_coef[i-1][0];
                end
            end
        end
    endgenerate

    generate
        for(genvar i = 0; i < NUM_STAGES; i++) begin : stage
            for (genvar j = 0; j < NUM_CALC; j++) begin : calc

                localparam int IDX = i*NUM_CALC + j + 1;

                if (PRE_COEF_ADD[0][i][j] != 0 || PRE_COEF_ADD[1][i][j] != 0) begin
                    sum_shift #(
                        .MAX_WIDTH(MAX_WIDTH),
                        .SHIFT_A(PRE_COEF_SHIFT[0][i][j]),
                        .SHIFT_B(PRE_COEF_SHIFT[1][i][j]),
                        .SIGN_A(PRE_COEF_ADD[0][i][j]),
                        .SIGN_B(PRE_COEF_ADD[1][i][j]),
                        .OSHIFT(OSHIFT[i][j])
                    ) calc_pre_coef(
                        .i_data_a(wire_a[IDX]),
                        .i_data_b(wire_b[IDX]),
                        .o_data(wire_pre_coef[IDX])
                    );

                    if (i == 0 && abs(PRE_COEF_ADD[0][i][j])-1 == 0) begin
                        assign wire_a[IDX] = i_x;
                        assign wire_b[IDX] = i_x;
                    end else if (abs(PRE_COEF_ADD[0][i][j])-1 <= (i+1)*NUM_CALC && abs(PRE_COEF_ADD[0][i][j])-1 >= i*NUM_CALC) begin
                        assign wire_a[IDX] = wire_pre_coef[abs(PRE_COEF_ADD[0][i][j])-1];
                        assign wire_b[IDX] = '0;
                    end else begin
                        assign wire_a[IDX] = pre_coef[i-1][abs(PRE_COEF_ADD[0][i][j])-1];
                        assign wire_b[IDX] = pre_coef[i-1][abs(PRE_COEF_ADD[1][i][j])-1];
                    end

                    always_ff @(posedge clk) begin
                        if (rst) begin
                            pre_coef[i] = '{default : 0};
                        end else
                        begin
                            pre_coef[i][IDX] <= wire_pre_coef[IDX];

                            for (int k = i; k < NUM_STAGES-2; k++) begin
                                pre_coef[k+1][IDX] <= pre_coef[k][IDX];
                            end
                        end
                    end

                    if (TARG_COEF[i][j] != 0) begin
                        if (i == NUM_STAGES-1)
                            assign coef[TARG_COEF[i][j]-1] = wire_pre_coef[IDX];
                        else
                            assign coef[TARG_COEF[i][j]-1] = pre_coef[NUM_STAGES-2][IDX];
                    end
                end
            end
        end
    endgenerate

endmodule
