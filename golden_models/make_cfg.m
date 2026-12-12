function cfg = make_cfg(IN_WIDTH, OUT_WIDTH, R, M, N, OUTPUT_MODE, ROUND_MODE, NORMALIZE, NUM_CHANNELS)
% MAKE_CFG Создание структуры параметров CIC-фильтра.

    cfg.IN_WIDTH = IN_WIDTH;
    cfg.OUT_WIDTH = OUT_WIDTH;

    cfg.R = R;
    cfg.M = M;
    cfg.N = N;

    cfg.OUTPUT_MODE = string(OUTPUT_MODE);
    cfg.ROUND_MODE = string(ROUND_MODE);
    cfg.NORMALIZE = logical(NORMALIZE);
    if nargin < 9
        NUM_CHANNELS = 1;
    end
    cfg.NUM_CHANNELS = NUM_CHANNELS;

    % Предварительное уменьшение разрядности перед нормировкой
    cfg.PRE_NORM_WIDTH = 0;

    % FIR-компенсация
    cfg.COMP_AFR = false;
    cfg.COMP_L = 5;
    cfg.COMP_COEFF_FRAC_BITS = 5;
    cfg.COMP_COEFF_Q = [64, -16, 1, 0];
    cfg.COMP_GROWTH_W = 2;

    % Hogenauer pruning
    cfg.PRUNING_EN = false;

    % Bj и AccumWidth заполняются для конкретной конфигурации
    % при включённом pruning.
    cfg.Bj = [];
    cfg.ACCUM_WIDTH = [];
end