module cic_fir_comp #(
    parameter int IN_WIDTH             = 16                                            ,
    parameter int OUT_WIDTH            = 24                                            ,
    parameter int L                    = 7                                             ,
    parameter int COEFF_FRAC_BITS      = 7                                             ,
    parameter int signed COEFF_Q [0:3] = '{256, -64, 1, 4}                             ,
    parameter int NUM_CHANNELS         = 1                                             ,
    parameter int TID_WIDTH            = (NUM_CHANNELS <= 1) ? 1 : $clog2(NUM_CHANNELS),
    parameter int ROUND_MODE           = 0                                             ,
    parameter int IN_FRAC_BITS         = 0
) (
    input  logic                            clk          ,
    input  logic                            rst_n        ,

    input  logic signed [IN_WIDTH  - 1 : 0] i_din        ,
    input  logic                            i_din_valid  ,
    input  logic        [TID_WIDTH - 1 : 0] i_tid        ,

    output logic signed [OUT_WIDTH - 1 : 0] o_dout       ,
    output logic                            o_dout_valid
);

    localparam int HALF_TAPS = (L - 1) / 2  ; // Количество пар симметричных отсчётов
    localparam int N_TERMS   = HALF_TAPS + 1; // Количество независимых коэффициентов
    localparam int SCALE_SHIFT = COEFF_FRAC_BITS + IN_FRAC_BITS;
    localparam int SYM_WIDTH = IN_WIDTH + 1 ; // Разрядность суммы пары отсчётов

// Максимальный сдвиг среди коэффициентов
    function automatic int calc_max_coeff_shift;
        int abs_coeff;
        begin
            calc_max_coeff_shift = 0;

            for (int i = 0; i <= HALF_TAPS; i = i + 1) begin
                abs_coeff = (COEFF_Q[i] < 0) ? -COEFF_Q[i] : COEFF_Q[i];

                if ((abs_coeff > 1) && ($clog2(abs_coeff) > calc_max_coeff_shift))
                    calc_max_coeff_shift = $clog2(abs_coeff);
            end
        end
    endfunction

    localparam int MAX_COEFF_SHIFT = calc_max_coeff_shift();
    localparam int ACC_WIDTH       = SYM_WIDTH + MAX_COEFF_SHIFT + $clog2(N_TERMS) + 1; // Внутренняя разрядность КИХ
    localparam int ADJ_WIDTH = (ACC_WIDTH+1 > SCALE_SHIFT+2) ? ACC_WIDTH+1 : SCALE_SHIFT+2;

    // Отдельная линия задержки КИХ для каждого TID
    logic signed [IN_WIDTH  - 1 : 0] delay_q_ff [0:NUM_CHANNELS-1][0:L-2];
    logic signed [IN_WIDTH  - 1 : 0] fir_window [0:L-1]                  ;
    logic signed [SYM_WIDTH - 1 : 0] sym_data [0:HALF_TAPS]              ;
    logic signed [ACC_WIDTH - 1 : 0] coeff_term [0:HALF_TAPS]            ;
    logic signed [ACC_WIDTH - 1 : 0] sum_stage [0:HALF_TAPS]             ;
    logic signed [ADJ_WIDTH-1 : 0] scaled_sum                            ;
    logic signed [ADJ_WIDTH-1 : 0] floor_value                           ;
    logic fractional_nonzero                                             ;
    logic signed [OUT_WIDTH - 1 : 0] resized_sum                         ;
    logic [TID_WIDTH - 1 : 0] state_tid                                  ;

// Линия задержки входных отсчётов
    assign state_tid = (NUM_CHANNELS <= 1) ? '0 : i_tid;

    always_ff @(posedge clk, negedge rst_n) begin
        if (~rst_n) begin
            for (int c = 0; c < NUM_CHANNELS; c = c + 1)
                for (int i = 0; i < L - 1; i = i + 1)
                    delay_q_ff[c][i] <= '0;
        end
        else if (i_din_valid) begin
            delay_q_ff[state_tid][0] <= i_din;

            for (int i = 1; i < L - 1; i = i + 1)
                delay_q_ff[state_tid][i] <= delay_q_ff[state_tid][i - 1];
        end
    end

// Окно отсчётов КИХ для текущего TID
    assign fir_window[0] = i_din;

    generate
        for (genvar i = 1; i < L; i = i + 1) begin : gen_fir_window
            assign fir_window[i] = delay_q_ff[state_tid][i - 1];
        end
    endgenerate

// Сложение отсчётов в симметричных позициях окна
// Наример, для L = 5:
// h = [c2 c1 c0 c1 c2]
// y = c0*x[n-2] + c1*(x[n-1] + x[n-3]) + c2*(x[n] + x[n-4])
    assign sym_data[0] = fir_window[HALF_TAPS];

    generate
        for (genvar j = 1; j <= HALF_TAPS; j = j + 1) begin : gen_symmetry
            assign sym_data[j] =
                $signed({fir_window[HALF_TAPS-j][IN_WIDTH-1], fir_window[HALF_TAPS-j]}) +
                $signed({fir_window[HALF_TAPS+j][IN_WIDTH-1], fir_window[HALF_TAPS+j]});
        end
    endgenerate

// Умножение на коэффициенты вида 0 или +/-2^k
    generate
        for (genvar k = 0; k <= HALF_TAPS; k = k + 1) begin : gen_coeff
            localparam int signed COEFF_VALUE = COEFF_Q[k]                                    ;
            localparam int ABS_COEFF          = (COEFF_VALUE < 0) ? -COEFF_VALUE : COEFF_VALUE;
            localparam int COEFF_SHIFT        = (ABS_COEFF <= 1) ? 0 : $clog2(ABS_COEFF)      ;

            logic signed [ACC_WIDTH - 1 : 0] sym_data_ext;

            assign sym_data_ext = {{(ACC_WIDTH-SYM_WIDTH){sym_data[k][SYM_WIDTH-1]}}, sym_data[k]};

            if (COEFF_VALUE == 0)
                assign coeff_term[k] = '0;
            else if (COEFF_VALUE < 0)
                assign coeff_term[k] = -(sym_data_ext <<< COEFF_SHIFT);
            else
                assign coeff_term[k] =  (sym_data_ext <<< COEFF_SHIFT);
        end
    endgenerate

// Итоговое суммирование слагаемых КИХ
    assign sum_stage[0] = coeff_term[0];

    generate
        for (genvar m = 1; m <= HALF_TAPS; m = m + 1) begin : gen_sum
            assign sum_stage[m] = sum_stage[m - 1] + coeff_term[m];
        end
    endgenerate

// Удаление масштаба коэффициентов и сохранённых дробных разрядов входа
    localparam int RES_W = (SCALE_SHIFT > 0) ? SCALE_SHIFT + 1 : 1;
    
    logic signed [ADJ_WIDTH-1:0] adjusted_sum;
    logic signed [ADJ_WIDTH-1:0] raw_extended;
    logic round_increment                    ;
    
    assign raw_extended = $signed(sum_stage[HALF_TAPS]);
    
    generate
        if (SCALE_SHIFT > 0) begin : gen_residue
            logic signed [RES_W-1:0] residue [0:NUM_CHANNELS-1];
            logic signed [ADJ_WIDTH-1:0] residue_ext           ;
            logic signed [RES_W-1:0] residue_next              ;
            
            assign residue_ext = $signed(residue[state_tid])                               ;
            assign adjusted_sum = raw_extended + residue_ext                               ;
            assign residue_next = $signed({round_increment, adjusted_sum[SCALE_SHIFT-1:0]});
            
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    for (int c=0; c<NUM_CHANNELS; c++) residue[c] <= '0;
                end else if (i_din_valid) begin
                    residue[state_tid] <= residue_next;
                end
            end
        end else begin : gen_no_residue
            assign adjusted_sum = raw_extended;
        end
    endgenerate
    assign floor_value = adjusted_sum >>> SCALE_SHIFT;

    generate
        if (SCALE_SHIFT > 0) begin : gen_fractional
            assign fractional_nonzero = |adjusted_sum[SCALE_SHIFT-1:0];
        end else begin : gen_integer
            assign fractional_nonzero = 1'b0;
        end
    endgenerate

// Округление согласно выбранному режиму
    assign round_increment = fractional_nonzero &&
        ((ROUND_MODE == 1) || ((ROUND_MODE == 2) && adjusted_sum[ADJ_WIDTH-1]));
    assign scaled_sum = floor_value + $signed({{(ADJ_WIDTH-1){1'b0}}, round_increment});

// Приведение к выходгой разрядности
    assign resized_sum = $signed(scaled_sum);

// Запись выхода
    always_ff @(posedge clk, negedge rst_n) begin
        if (~rst_n) begin
            o_dout       <= '0  ;
            o_dout_valid <= 1'b0;
        end
        else begin
            o_dout_valid <= i_din_valid;

            if (i_din_valid)
                o_dout <= resized_sum;
        end
    end

endmodule : cic_fir_comp
