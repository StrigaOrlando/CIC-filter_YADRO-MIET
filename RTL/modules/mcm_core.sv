module mcm_core #(
    parameter int FIR_IN_WIDTH = 12,
    parameter int FIR_MAX_WIDTH = 30,
    parameter int FIR_NUM_COEF = 12,
    parameter int FIR_NUM_STAGES = 4,
    parameter int FIR_NUM_CALC = 4,

    parameter int FIR_PRE_COEF_ADD [2][FIR_NUM_STAGES][FIR_NUM_CALC] = '{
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

    parameter int FIR_PRE_COEF_SHIFT [2][FIR_NUM_STAGES][FIR_NUM_CALC] = '{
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

    parameter int FIR_OSHIFT [FIR_NUM_STAGES][FIR_NUM_CALC] = '{
        '{0, 0, 3, 0},
        '{0, 0, 1, 0},
        '{0, 0, 0, 0},
        '{0, 0, 0, 0}
    },

    parameter int FIR_TARG_COEF [FIR_NUM_STAGES][FIR_NUM_CALC] = '{
        '{0, 8, 2, 3},
        '{4, 0, 5, 0},
        '{6, 7, 0, 0},
        '{1, 0, 0, 0}
    }
)(
    input logic clk,
    input logic rst_n,
    input logic signed [FIR_IN_WIDTH-1:0] i_x,
    output logic signed [FIR_MAX_WIDTH-1:0] coef [FIR_NUM_COEF]
);
    localparam int SLOTS = FIR_NUM_STAGES * FIR_NUM_CALC;
    wire signed [FIR_MAX_WIDTH-1:0] x_ext = $signed(i_x);
    wire signed [FIR_MAX_WIDTH-1:0] value [FIR_NUM_STAGES][SLOTS+2];
    logic signed [FIR_MAX_WIDTH-1:0] pipe_ff [FIR_NUM_STAGES][SLOTS+2];

    function automatic int abs_addr(input int a);
        return a < 0 ? -a : a;
    endfunction

    function automatic int tap_address(input int tap);
        tap_address = 0;
        for (int i=0;i<FIR_NUM_STAGES;i++)
            for (int j=0;j<FIR_NUM_CALC;j++)
                if (FIR_TARG_COEF[i][j] == tap)
                    tap_address = i*FIR_NUM_CALC + j + 2;
    endfunction

    generate
        for (genvar i=0; i<FIR_NUM_STAGES; i++) begin : gen_stage
            assign value[i][0] = '0;
            if (i == 0) assign value[i][1] = x_ext;
            else        assign value[i][1] = pipe_ff[i-1][1];

            for (genvar j=0; j<SLOTS; j++) begin : gen_node
                if (j < i*FIR_NUM_CALC) begin : gen_delay
                    assign value[i][j+2] = pipe_ff[i-1][j+2];
                end else if (j < (i+1)*FIR_NUM_CALC) begin : gen_calc
                    localparam int COL = j-i*FIR_NUM_CALC;
                    localparam int A = FIR_PRE_COEF_ADD[0][i][COL];
                    localparam int B = FIR_PRE_COEF_ADD[1][i][COL];
                    localparam int AA = abs_addr(A);
                    localparam int BB = abs_addr(B);

                    sum_shift #(
                        .FIR_MAX_WIDTH(FIR_MAX_WIDTH),
                        .SHIFT_A(FIR_PRE_COEF_SHIFT[0][i][COL]),
                        .SHIFT_B(FIR_PRE_COEF_SHIFT[1][i][COL]),
                        .SIGN_A(A),
                        .SIGN_B(B),
                        .FIR_OSHIFT(FIR_OSHIFT[i][COL])
                    ) u_sum (
                        .i_data_a(value[i][AA]),
                        .i_data_b(value[i][BB]),
                        .o_data(value[i][j+2])
                    );
                end else begin : gen_unused
                    assign value[i][j+2] = '0;
                end
            end

            if (i < FIR_NUM_STAGES-1) begin : gen_pipe
                for (genvar p=0; p<SLOTS+2; p++) begin : gen_reg
                    if (p <= (i+1)*FIR_NUM_CALC+1) begin
                        always_ff @(posedge clk or negedge rst_n) begin
                            if (!rst_n) pipe_ff[i][p] <= '0;
                            else        pipe_ff[i][p] <= value[i][p];
                        end
                    end else begin
                        assign pipe_ff[i][p] = '0;
                    end
                end
            end else begin : gen_no_pipe
                for (genvar p=0; p<SLOTS+2; p++) begin
                    assign pipe_ff[i][p] = '0;
                end
            end
        end

        for (genvar c=0;c<FIR_NUM_COEF;c++) begin : gen_output
            localparam int ADDR = tap_address(c+1);
            assign coef[c] = value[FIR_NUM_STAGES-1][ADDR];
        end
    endgenerate
endmodule
