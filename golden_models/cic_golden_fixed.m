function [y_out, info, tid_out] = cic_golden_fixed(x_in, cfg, tid_in)
% CIC_GOLDEN_FIXED Эталонная fixed-point модель CIC-дециматора.
% tid_in — TID принятых входных отсчётов (0..NUM_CHANNELS-1)
% tid_out — TID выходных отсчётов в порядке обслуживания общего тракта
%
% Структура:
%   вход
%   -> N интеграторов
%   -> децимация
%   -> N comb-секций
%   -> PRE_NORM
%   -> нормировка
%   -> FIR-компенсация
%   -> формирование выходной разрядности
%
% Поддерживается:
%   - fixed-point signed arithmetic;
%   - wrap-around;
%   - Hogenauer pruning;
%   - PRE_NORM;
%   - нормировка;
%   - FIR-компенсация;
%   - различные режимы округления.


    cfg = cic_validate_cfg(cfg);

    if nargin < 3
        tid_in = [];
    end
    tid_in = cic_validate_tids(tid_in, numel(x_in), cfg.NUM_CHANNELS);
    info.input_tid = tid_in;
    info.num_channels = cfg.NUM_CHANNELS;

    R = cfg.R;
    M = cfg.M;
    N = cfg.N;


    % ============================================================
    % Основные параметры CIC
    % ============================================================

    info.gain = (R * M)^N;

    info.growth_width = ceil(log2(info.gain));

    info.full_width = ...
        cfg.IN_WIDTH + info.growth_width;


    % ============================================================
    % Hogenauer pruning
    % ============================================================

    if cfg.PRUNING_EN

        [Bj, accum_width, pruning_info] = cic_calc_pruning(cfg);

    else

        % Без pruning ни одного LSB внутри CIC не удаляется
        Bj = zeros(1, 2*N + 1);

        accum_width = ...
            info.full_width * ones(1, 2*N + 1);

        % Последняя стадия здесь справочная.
        accum_width(2*N + 1) = info.full_width;

        pruning_info = struct();

    end

    assert(all(accum_width(1:2*N) <= 53) && info.full_width <= 53, ...
        "Разрядность CIC превышает точную целочисленную арифметику double (53 бита)");

    info.Bj = Bj;
    info.accum_width = accum_width;

    % Для совместимости со старым кодом
    info.internal_width = info.full_width;


    % ============================================================
    % Вход
    % ============================================================

    x = cic_wrap_signed( ...
        double(x_in(:)), ...
        cfg.IN_WIDTH);


    % ============================================================
    % Интеграторы
    % ============================================================

    int_states = zeros(N, cfg.NUM_CHANNELS);

    % Сохраняем выход каждой стадии отдельно
    int_stage_data = cell(N, 1);

    for st = 1:N
        int_stage_data{st} = zeros(size(x));
    end


    for i = 1:length(x)

        sample = x(i);
        channel = tid_in(i) + 1;

        % До первого интегратора масштаб исходный:
        % ни одного LSB ещё не удалено.
        previous_B = 0;

        for st = 1:N

            current_B = Bj(st);

            % Сколько дополнительных младших бит надо удалить
            % перед данной стадией
            delta_B = current_B - previous_B;

            % При уменьшении Bj RTL выполняет обратный сдвиг влево
            sample = floor(sample / 2^delta_B);

            % Приведение к ширине текущего аккумулятора
            sample = cic_wrap_signed( ...
                sample, ...
                accum_width(st));

            % Интегратор
            int_states(st, channel) = cic_wrap_signed( ...
                int_states(st, channel) + sample, ...
                accum_width(st));

            sample = int_states(st, channel);

            int_stage_data{st}(i) = sample;

            previous_B = current_B;

        end

    end


    y_int = int_stage_data{N};

    info.integrator_stages = int_stage_data;
    info.after_integrators = y_int;


    % ============================================================
    % Децимация
    % ============================================================

    if isfield(cfg, "DECIMATION_PHASE")
        decimation_phase = cfg.DECIMATION_PHASE;
    else
        decimation_phase = R;
    end

    assert( ...
        decimation_phase >= 1 && ...
        decimation_phase <= R, ...
        "DECIMATION_PHASE должен быть в диапазоне 1..R");


    % Каждый канал имеет собственный счётчик фазы децимации
    phase_count = zeros(cfg.NUM_CHANNELS, 1);
    decimated = false(size(x));
    for i = 1:numel(x)
        channel = tid_in(i) + 1;
        phase_count(channel) = phase_count(channel) + 1;
        decimated(i) = phase_count(channel) == decimation_phase;
        if phase_count(channel) == R
            phase_count(channel) = 0;
        end
    end

    y_dec = y_int(decimated);
    tid_out = tid_in(decimated);
    info.output_tid = tid_out;
    info.decimated_input_indices = find(decimated);

    info.after_decimator = y_dec;
    info.decimation_phase = decimation_phase;


    % ============================================================
    % Comb-секции
    % ============================================================

    y_comb = y_dec;

    comb_stage_data = cell(N, 1);

    % На вход первой comb-секции приходит результат
    % последнего интегратора.
    previous_B = Bj(N);


    for st = 1:N

        stage_index = N + st;

        current_B = Bj(stage_index);

        delta_B = current_B - previous_B;

        % Выравнивание масштаба между каскадами
        stage_input = floor(y_comb / 2^delta_B);

        stage_width = accum_width(stage_index);

        stage_input = cic_wrap_signed( ...
            stage_input, ...
            stage_width);


        % --------------------------------------------------------
        % Comb
        % --------------------------------------------------------

        delay_line = zeros(M, cfg.NUM_CHANNELS);

        stage_out = zeros(size(stage_input));


        for i = 1:length(stage_input)

            current = stage_input(i);
            channel = tid_out(i) + 1;

            delayed = delay_line(end, channel);

            stage_out(i) = cic_wrap_signed( ...
                current - delayed, ...
                stage_width);

            delay_line(:, channel) = [current; delay_line(1:end-1, channel)];

        end


        comb_stage_data{st} = stage_out;

        y_comb = stage_out;

        previous_B = current_B;

    end


    info.comb_stages = comb_stage_data;
    info.after_combs = y_comb;


    % ============================================================
    % Текущая ширина и уже удалённые LSB после CIC
    % ============================================================

    if cfg.PRUNING_EN

        cic_output_width = accum_width(2*N);
        cic_pruning_shift = Bj(2*N);

    else

        cic_output_width = info.full_width;
        cic_pruning_shift = 0;

    end


    info.cic_output_width = cic_output_width;
    info.cic_pruning_shift = cic_pruning_shift;


    % ============================================================
    % PRE_NORM
    % ============================================================

    current_width = cic_output_width;
    assert(~cfg.NORMALIZE || cfg.PRE_NORM_WIDTH <= current_width, ...
        "PRE_NORM_WIDTH превышает ширину последнего comb");

    if cfg.NORMALIZE && ...
            cfg.PRE_NORM_WIDTH > 0 && ...
            cfg.PRE_NORM_WIDTH < current_width

        y_pre_norm = cic_round_output( ...
            y_comb, ...
            current_width, ...
            cfg.PRE_NORM_WIDTH, ...
            cfg.ROUND_MODE);

        pre_norm_width = cfg.PRE_NORM_WIDTH;

    else

        y_pre_norm = y_comb;
        pre_norm_width = current_width;

    end


    info.after_pre_norm = y_pre_norm;

    info.pre_norm_width = pre_norm_width;

    % Здесь это только ДОПОЛНИТЕЛЬНОЕ усечение после CIC.
    info.pre_norm_shift = ...
        current_width - pre_norm_width;


    % ============================================================
    % Общий сдвиг масштаба
    % ============================================================
    %
    % Например:
    %
    % pruning удалил 5 LSB;
    % PRE_NORM удалил ещё 2;
    %
    % total_shift = 7.

    total_scale_shift = ...
        cic_pruning_shift + ...
        info.pre_norm_shift;

    info.total_scale_shift = total_scale_shift;


    % ============================================================
    % Нормировка
    % ============================================================

    norm_keep_frac = 0;
    if cfg.NORMALIZE
        norm_gain = info.gain / 2^total_scale_shift;
        [y_norm, norm_info] = cic_normalize_fixed(y_pre_norm, pre_norm_width, cfg, norm_gain);
        norm_keep_frac = norm_info.keep_frac;
        effective_width = cfg.IN_WIDTH;
        info.NORM_FRAC_BITS = norm_info.NORM_FRAC_BITS;
        info.NORM_CSD_TERM_COUNT = norm_info.NORM_CSD_TERM_COUNT;
        info.NORM_CSD_SHIFT = norm_info.NORM_CSD_SHIFT;
        info.NORM_CSD_NEGATIVE = norm_info.NORM_CSD_NEGATIVE;
        info.norm_acc_width = norm_info.acc_width;
        info.normalization_shift = norm_info.NORM_FRAC_BITS - norm_keep_frac;
    else
        norm_gain = 1;
        effective_width = info.full_width;
        y_norm = cic_wrap_signed(y_comb * 2^cic_pruning_shift, effective_width);
        info.normalization_shift = 0;
    end

    info.norm_gain = norm_gain;

    info.after_normalization = y_norm;

    info.effective_width = effective_width;


    % ============================================================
    % Подготовка входа FIR
    % ============================================================

    fir_input_width = effective_width + norm_keep_frac;
    y_for_comp = cic_wrap_signed(y_norm, fir_input_width);
    cfg.FIR_INPUT_FRAC_BITS = norm_keep_frac;

    info.before_compensation = y_for_comp;


    % ============================================================
    % FIR-компенсация
    % ============================================================

    if cfg.COMP_AFR == 2
        [y_comp, comp_info] = cic_fir_mcm_fixed(y_for_comp, fir_input_width, cfg, tid_out);
        info.fir_before_resize = comp_info.before_resize;
        comp_width = comp_info.output_width;
        info.comp_acc_width = comp_info.acc_width;
    elseif cfg.COMP_AFR == 1

        [y_comp, comp_info] = cic_fir_comp_fixed( ...
                y_for_comp, ...
                fir_input_width, ...
                cfg, tid_out);
        info.fir_before_resize = comp_info.before_resize;

        comp_width = ...
            comp_info.output_width;

        info.comp_acc_width = ...
            comp_info.acc_width;

    else

        y_comp = y_for_comp;

        comp_width = effective_width;

        info.comp_acc_width = ...
            effective_width;

    end


    info.after_compensation = y_comp;

    info.comp_width = comp_width;


    % ============================================================
    % Удаление guard-бит FIR
    % ============================================================

    if cfg.COMP_AFR

        y_effective = cic_wrap_signed( ...
            y_comp, ...
            effective_width);

    else

        y_effective = y_comp;

    end


    info.after_comp_resize = ...
        y_effective;


    % ============================================================
    % Формирование выхода
    % ============================================================

    switch cfg.OUTPUT_MODE

        case "full"

            if cfg.COMP_AFR

                y_out = cic_wrap_signed( ...
                    y_comp, ...
                    comp_width);

                info.output_width = ...
                    comp_width;

            else

                y_out = cic_wrap_signed( ...
                    y_effective, ...
                    effective_width);

                info.output_width = ...
                    effective_width;

            end


        case "custom"

            y_out = cic_round_output( ...
                y_effective, ...
                effective_width, ...
                cfg.OUT_WIDTH, ...
                "fix");

            info.output_width = ...
                cfg.OUT_WIDTH;


        otherwise

            error( ...
                "Неизвестный режим OUTPUT_MODE: %s", ...
                cfg.OUTPUT_MODE);

    end


    info.output = y_out;


    % ============================================================
    % Графики
    % ============================================================

    if cfg.PLOT_ENABLE && cfg.NUM_CHANNELS > 1
        warning("Графики отдельных стадий доступны для одноканального запуска");
    elseif cfg.PLOT_ENABLE
        cic_plot_debug( ...
            x, ...
            y_out, ...
            info, ...
            cfg);
    end

end