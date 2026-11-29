function cfg = cic_validate_cfg(cfg)
% CIC_VALIDATE_CFG Проверка параметров модели CIC-фильтра.
%
% Проверяются:
%   IN_WIDTH: 10..20
%   R: 2..700
%   N: 2..6
%   M: 1 или 2
%
%   OUTPUT_MODE:
%       "full"   - полная выходная разрядность
%       "custom" - выходная разрядность OUT_WIDTH
%
%   ROUND_MODE:
%       "trunc" - усечение
%       "ceil"  - округление к +inf
%       "fix"   - округление к нулю
%
%   NORMALIZE:
%       true / false
%
%   PRE_NORM_WIDTH:
%       0 - предварительное уменьшение разрядности выключено
%       >0 - требуемая разрядность перед нормировкой
%
%   FIR-компенсация:
%       COMP_AFR
%       COMP_L
%       COMP_COEFF_FRAC_BITS
%       COMP_COEFF_Q
%       COMP_GROWTH_W
%
% Дополнительно:
%   DECIMATION_PHASE, если задан, должен быть в диапазоне 1..R.
%
% Отладочная визуализация:
%   PLOT_ENABLE
%   PLOT_INTERNAL
%   PLOT_MAX_SAMPLES


    % ============================================================
    % Обязательные базовые параметры
    % ============================================================

    required_fields = [ ...
        "IN_WIDTH", ...
        "OUT_WIDTH", ...
        "R", ...
        "M", ...
        "N", ...
        "OUTPUT_MODE", ...
        "ROUND_MODE", ...
        "NORMALIZE" ...
    ];

    for k = 1:length(required_fields)

        if ~isfield(cfg, required_fields(k))

            error( ...
                "В cfg отсутствует обязательное поле: %s", ...
                required_fields(k));

        end

    end


    % ============================================================
    % Базовые ограничения CIC
    % ============================================================

    assert( ...
        cfg.IN_WIDTH >= 10 && cfg.IN_WIDTH <= 20, ...
        "IN_WIDTH должен быть в диапазоне 10..20");

    assert( ...
        cfg.OUT_WIDTH >= 1, ...
        "OUT_WIDTH должен быть положительным");

    assert( ...
        cfg.R >= 2 && cfg.R <= 700, ...
        "R должен быть в диапазоне 2..700");

    assert( ...
        cfg.N >= 2 && cfg.N <= 6, ...
        "N должен быть в диапазоне 2..6");

    assert( ...
        cfg.M == 1 || cfg.M == 2, ...
        "M должен быть равен 1 или 2");


    % ============================================================
    % Режим выходной разрядности
    % ============================================================

    cfg.OUTPUT_MODE = string(cfg.OUTPUT_MODE);

    assert( ...
        any(cfg.OUTPUT_MODE == ["full", "custom"]), ...
        "OUTPUT_MODE должен быть 'full' или 'custom'");


    % ============================================================
    % Режим округления
    % ============================================================

    cfg.ROUND_MODE = string(cfg.ROUND_MODE);

    assert( ...
        any(cfg.ROUND_MODE == ["trunc", "ceil", "fix"]), ...
        "ROUND_MODE должен быть 'trunc', 'ceil' или 'fix'");


    % ============================================================
    % Нормировка
    % ============================================================

    assert( ...
        islogical(cfg.NORMALIZE) || isnumeric(cfg.NORMALIZE), ...
        "NORMALIZE должен быть true/false");

    cfg.NORMALIZE = logical(cfg.NORMALIZE);


    % ============================================================
    % Расчёт базовых разрядностей
    % ============================================================

    gain = (cfg.R * cfg.M)^cfg.N;

    growth_width = ceil(log2(gain));

    full_width = cfg.IN_WIDTH + growth_width;


    % ============================================================
    % PRE_NORM
    % ============================================================

    if ~isfield(cfg, "PRE_NORM_WIDTH")
        cfg.PRE_NORM_WIDTH = 0;
    end

    assert( ...
        isnumeric(cfg.PRE_NORM_WIDTH) && ...
        isscalar(cfg.PRE_NORM_WIDTH) && ...
        cfg.PRE_NORM_WIDTH >= 0 && ...
        fix(cfg.PRE_NORM_WIDTH) == cfg.PRE_NORM_WIDTH, ...
        "PRE_NORM_WIDTH должен быть неотрицательным целым числом");

    if cfg.PRE_NORM_WIDTH > 0

        assert( ...
            cfg.PRE_NORM_WIDTH <= full_width, ...
            "PRE_NORM_WIDTH не должен превышать FULL_WIDTH = %d", ...
            full_width);

    end


    % ============================================================
    % FIR-компенсация
    % ============================================================

    if ~isfield(cfg, "COMP_AFR")
        cfg.COMP_AFR = false;
    end

    assert( ...
        islogical(cfg.COMP_AFR) || isnumeric(cfg.COMP_AFR), ...
        "COMP_AFR должен быть true/false");

    cfg.COMP_AFR = logical(cfg.COMP_AFR);


    if ~isfield(cfg, "COMP_L")
        cfg.COMP_L = 5;
    end

    assert( ...
        isnumeric(cfg.COMP_L) && ...
        isscalar(cfg.COMP_L) && ...
        any(cfg.COMP_L == [3, 5, 7]), ...
        "COMP_L должен быть равен 3, 5 или 7");


    if ~isfield(cfg, "COMP_COEFF_FRAC_BITS")
        cfg.COMP_COEFF_FRAC_BITS = 5;
    end

    assert( ...
        isnumeric(cfg.COMP_COEFF_FRAC_BITS) && ...
        isscalar(cfg.COMP_COEFF_FRAC_BITS) && ...
        cfg.COMP_COEFF_FRAC_BITS >= 0 && ...
        fix(cfg.COMP_COEFF_FRAC_BITS) == cfg.COMP_COEFF_FRAC_BITS, ...
        "COMP_COEFF_FRAC_BITS должен быть неотрицательным целым числом");


    if ~isfield(cfg, "COMP_COEFF_Q")
        cfg.COMP_COEFF_Q = [64, -16, 1, 0];
    end

    assert( ...
        isnumeric(cfg.COMP_COEFF_Q), ...
        "COMP_COEFF_Q должен быть числовым вектором");

    assert( ...
        isvector(cfg.COMP_COEFF_Q), ...
        "COMP_COEFF_Q должен быть одномерным вектором");

    half_taps = (cfg.COMP_L - 1) / 2;
    n_terms = half_taps + 1;

    assert( ...
        length(cfg.COMP_COEFF_Q) >= n_terms, ...
        "Для COMP_L=%d требуется минимум %d коэффициента COMP_COEFF_Q", ...
        cfg.COMP_L, n_terms);


    % ------------------------------------------------------------
    % Проверка коэффициентов FIR
    %
    % Текущий RTL cic_fir_comp.sv реализует коэффициенты вида:
    %   0
    %   +2^k
    %   -2^k
    %
    % Поэтому проверяем только используемые коэффициенты.
    % ------------------------------------------------------------

    used_coeff = cfg.COMP_COEFF_Q(1:n_terms);

    for k = 1:length(used_coeff)

        c = used_coeff(k);

        assert( ...
            fix(c) == c, ...
            "Коэффициенты COMP_COEFF_Q должны быть целыми");

        if c ~= 0

            abs_c = abs(c);

            is_power_of_two = ...
                abs(log2(abs_c) - round(log2(abs_c))) < 1e-12;

            assert( ...
                is_power_of_two, ...
                "COMP_COEFF_Q(%d) = %d не является 0 или +/-2^k", ...
                k, c);

        end

    end


    if ~isfield(cfg, "COMP_GROWTH_W")
        cfg.COMP_GROWTH_W = 2;
    end

    assert( ...
        isnumeric(cfg.COMP_GROWTH_W) && ...
        isscalar(cfg.COMP_GROWTH_W) && ...
        cfg.COMP_GROWTH_W >= 0 && ...
        fix(cfg.COMP_GROWTH_W) == cfg.COMP_GROWTH_W, ...
        "COMP_GROWTH_W должен быть неотрицательным целым числом");


    % ============================================================
    % Проверка совместимости PRE_NORM и NORMALIZE
    % ============================================================

    if ~cfg.NORMALIZE && cfg.PRE_NORM_WIDTH > 0

        warning( ...
            "PRE_NORM_WIDTH задан, но NORMALIZE=false. " + ...
            "Предварительное уменьшение разрядности использоваться не будет.");

    end


    % ============================================================
    % Проверка коэффициента нормировки после PRE_NORM
    % ============================================================

    if cfg.NORMALIZE

        if cfg.PRE_NORM_WIDTH > 0
            pre_norm_width = cfg.PRE_NORM_WIDTH;
        else
            pre_norm_width = full_width;
        end

        pre_norm_shift = full_width - pre_norm_width;

        norm_gain = floor(gain / 2^pre_norm_shift);

        assert( ...
            norm_gain >= 1, ...
            "После PRE_NORM коэффициент нормировки стал меньше 1");

        % В текущем RTL:
        % NORM_GAIN = GAIN >> PRE_NORM_SHIFT
        %
        % Если GAIN не делится на 2^PRE_NORM_SHIFT без остатка,
        % часть масштаба теряется.
        if mod(gain, 2^pre_norm_shift) ~= 0

            warning( ...
                "GAIN=%d не делится точно на 2^PRE_NORM_SHIFT=%d. " + ...
                "NORM_GAIN будет усечён до %d, как в текущем RTL.", ...
                gain, ...
                2^pre_norm_shift, ...
                norm_gain);

        end

    end


    % ============================================================
    % Фаза децимации
    % ============================================================

    if isfield(cfg, "DECIMATION_PHASE")

        assert( ...
            cfg.DECIMATION_PHASE >= 1 && ...
            cfg.DECIMATION_PHASE <= cfg.R && ...
            fix(cfg.DECIMATION_PHASE) == cfg.DECIMATION_PHASE, ...
            "DECIMATION_PHASE должен быть целым числом в диапазоне 1..R");

    end


    % ============================================================
    % Отладочная визуализация
    % ============================================================

    if ~isfield(cfg, "PLOT_ENABLE")
        cfg.PLOT_ENABLE = false;
    end

    if ~isfield(cfg, "PLOT_INTERNAL")
        cfg.PLOT_INTERNAL = true;
    end

    if ~isfield(cfg, "PLOT_MAX_SAMPLES")
        cfg.PLOT_MAX_SAMPLES = 300;
    end

    cfg.PLOT_ENABLE = logical(cfg.PLOT_ENABLE);
    cfg.PLOT_INTERNAL = logical(cfg.PLOT_INTERNAL);

    assert( ...
        cfg.PLOT_MAX_SAMPLES >= 1 && ...
        fix(cfg.PLOT_MAX_SAMPLES) == cfg.PLOT_MAX_SAMPLES, ...
        "PLOT_MAX_SAMPLES должен быть положительным целым числом");

end