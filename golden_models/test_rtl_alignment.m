function test_rtl_alignment()
% TEST_RTL_ALIGNMENT Регрессия арифметики и независимости каналов
    modes = ["trunc", "ceil", "fix"];

    % CSD со знаком минус и дробными отсчётами обоих знаков
    cfg = make_cfg(12, 12, 3, 1, 2, "custom", "trunc", true);
    cfg.NORM_FRAC_BITS = 6;
    cfg.NORM_CSD_TERM_COUNT = 2;
    cfg.NORM_CSD_SHIFT = [3, 0];
    cfg.NORM_CSD_NEGATIVE = [0, 1];
    x = [-65; -64; -9; -1; 0; 1; 9; 64; 65];
    exact = x * 7 / 64;
    ref = {floor(exact), ceil(exact), fix(exact)};
    for k = 1:numel(modes)
        cfg.ROUND_MODE = modes(k);
        y = cic_normalize_fixed(x, 16, cfg, 9);
        assert(isequal(y, ref{k}), "CSD rounding failed");
    end

    % Автоматический расчёт нецелого делителя после pruning
    cfg = make_cfg(12, 12, 3, 1, 2, "custom", "ceil", true);
    cfg.PRUNING_EN = true;
    x = repmat([-13; 5; -2; 4], 30, 1);
    [~, info] = cic_golden_fixed(x, cfg);
    assert(info.norm_gain == 9/4, "Incorrect effective divisor");
    numer = sum((1-2*info.NORM_CSD_NEGATIVE) .* 2.^info.NORM_CSD_SHIFT);
    expected = ceil(info.after_pre_norm * numer / 2^info.NORM_FRAC_BITS);
    assert(isequal(info.after_normalization, cic_wrap_signed(expected, cfg.IN_WIDTH)));

    % Pruning без нормировки: восстановление масштаба до выходного округления
    cfg = make_cfg(12, 12, 8, 1, 3, "full", "trunc", false);
    cfg.PRUNING_EN = true;
    [y, info] = cic_golden_fixed(100 * ones(256, 1), cfg);
    assert(info.cic_pruning_shift == 7 && info.output_width == 21);
    assert(isequal(y, info.after_combs * 2^7));
    assert(y(end) == 51200, "Pruning scale restoration failed");
    cfg.OUTPUT_MODE = "custom";
    y = cic_golden_fixed(100 * ones(256, 1), cfg);
    assert(y(end) == 100);

    % КИХ: центр = 1/2, остальные коэффициенты нулевые
    cfg = make_cfg(12, 12, 3, 1, 2, "full", "trunc", false);
    cfg.COMP_L = 3;
    cfg.COMP_COEFF_Q = [1, 0, 0, 0];
    cfg.COMP_COEFF_FRAC_BITS = 1;
    x = [-3; -1; 1; 3; 0];
    exact = [0; -3; -1; 1; 3] / 2;
    ref = {floor(exact), ceil(exact), fix(exact)};
    for k = 1:numel(modes)
        cfg.ROUND_MODE = modes(k);
        y = cic_fir_comp_fixed(x, 12, cfg);
        assert(isequal(y, ref{k}), "FIR rounding failed");
    end

    % Независимый эталон через свёртку для непрореженных состояний CIC
    cfg = make_cfg(12, 12, 3, 2, 2, "full", "trunc", false);
    x = [10; -4; 7; 1; -12; 5; 2; -2; 3; 4; 0];
    h = conv(ones(6,1), ones(6,1));
    filtered = conv(x, h);
    assert(isequal(cic_golden_fixed(x, cfg), filtered(3:3:numel(x))));

    % Неравномерные потоки, отсутствующие каналы, разные режимы и фазы
    rng(42, 'twister');
    tid = [0; 2; 0; 7; 2; 0; randi([0, 3], 133, 1); 7];
    x = randi([-2048, 2047], numel(tid), 1);
    for k = 1:numel(modes)
        for pattern = 0:7
            cfg = make_cfg(12, 12, 3, 2, 2, "custom", modes(k), bitget(pattern, 1), 8);
            cfg.PRUNING_EN = logical(bitget(pattern, 2));
            cfg.COMP_AFR = logical(bitget(pattern, 3));
            if cfg.NORMALIZE
                cfg.PRE_NORM_WIDTH = 10;
            end
            [y, info, output_tid] = cic_golden_fixed(x, cfg, tid);
            assert(isequal(info.output_tid, output_tid));
            assert(isequal(tid(info.decimated_input_indices), output_tid));
            cfg.NUM_CHANNELS = 1;
            for c = 0:7
                ref = cic_golden_fixed(x(tid == c), cfg);
                assert(isequal(y(output_tid == c), ref), "Channel state leakage");
                assert(sum(output_tid == c) == floor(sum(tid == c)/cfg.R));
            end
        end
    end

    % Сверка межканального порядка допускает различия арбитража
    expected = [0 10; 1 20; 0 11; 1 21];
    actual = [1 20; 1 21; 0 10; 0 11];
    result = compare_multichannel_vectors(expected, actual, 4);
    assert(result.full_match);
    result = compare_multichannel_vectors(expected, actual([1 3 4],:), 4);
    assert(~result.full_match && result.missing_samples == 1);
    actual(3,2) = 12;
    result = compare_multichannel_vectors(expected, actual, 4);
    assert(~result.full_match && result.num_mismatches == 1);

    % Конфигурация из настоящего SV-пакета
    cfg = cic_read_package(fullfile(fileparts(mfilename('fullpath')), '..', 'RTL', 'modules', 'CIC-parameters.sv'));
    assert(cfg.NUM_CHANNELS >= 1 && numel(cfg.Bj) == 2*cfg.N+1);
    [~, info] = cic_golden_fixed(ones(cfg.R*2,1), cfg, zeros(cfg.R*2,1));
    if cfg.NORMALIZE
        assert(isequal(info.NORM_CSD_SHIFT, cfg.NORM_CSD_SHIFT));
        assert(info.NORM_FRAC_BITS == cfg.NORM_FRAC_BITS);
    end
    fprintf("OK: RTL arithmetic alignment and multichannel regression\n");
end
