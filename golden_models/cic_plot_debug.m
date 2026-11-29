function cic_plot_debug(x_in, y_out, info, cfg)
% CIC_PLOT_DEBUG
% Отладочная визуализация сигналов CIC golden model.
%
% Функция вызывается из cic_golden_fixed.m при:
%
%   cfg.PLOT_ENABLE = true
%
% Режимы:
%
%   cfg.PLOT_INTERNAL = false
%       отображаются:
%       1. вход;
%       2. итоговый выход.
%
%   cfg.PLOT_INTERNAL = true
%       отображается полный тракт:
%
%       1. вход;
%       2. после интеграторов;
%       3. после децимации;
%       4. после comb;
%       5. после PRE_NORM;
%       6. после normalization;
%       7. до FIR;
%       8. после FIR;
%       9. итоговый выход.
%
% При включённом pruning в заголовке дополнительно
% выводятся Bj, ширина после CIC и pruning shift.
%
% cfg.PLOT_MAX_SAMPLES ограничивает число отображаемых
% отсчётов только для графика и не влияет на расчёт модели.


    % ============================================================
    % Ограничение количества отображаемых отсчётов
    % ============================================================

    max_samples = cfg.PLOT_MAX_SAMPLES;


    x_plot = ...
        limit_vector(x_in, max_samples);

    y_int_plot = ...
        limit_vector(info.after_integrators, max_samples);

    y_dec_plot = ...
        limit_vector(info.after_decimator, max_samples);

    y_comb_plot = ...
        limit_vector(info.after_combs, max_samples);

    y_pre_norm_plot = ...
        limit_vector(info.after_pre_norm, max_samples);

    y_norm_plot = ...
        limit_vector(info.after_normalization, max_samples);

    y_before_comp_plot = ...
        limit_vector(info.before_compensation, max_samples);

    y_comp_plot = ...
        limit_vector(info.after_compensation, max_samples);

    y_out_plot = ...
        limit_vector(y_out, max_samples);


    % ============================================================
    % Название окна
    % ============================================================

    fig_name = sprintf( ...
        "CIC debug: R=%d, M=%d, N=%d, IN=%d, OUT=%d", ...
        cfg.R, ...
        cfg.M, ...
        cfg.N, ...
        cfg.IN_WIDTH, ...
        cfg.OUT_WIDTH);


    figure( ...
        "Name", fig_name, ...
        "NumberTitle", "off");


    % ============================================================
    % Короткий режим
    % ============================================================

    if ~cfg.PLOT_INTERNAL

        tiledlayout(2, 1, ...
            "TileSpacing", "compact", ...
            "Padding", "compact");


        % --------------------------------------------------------
        % Вход
        % --------------------------------------------------------

        nexttile;

        plot(x_plot, "-o");

        grid on;

        title("Входной сигнал");

        xlabel("Номер входного отсчёта");
        ylabel("x[n]");


        % --------------------------------------------------------
        % Выход
        % --------------------------------------------------------

        nexttile;

        stem(y_out_plot, "filled");

        grid on;

        title( ...
            sprintf( ...
                "Итоговый выход, width = %d", ...
                info.output_width));

        xlabel("Номер выходного отсчёта");
        ylabel("y_{out}");


        % --------------------------------------------------------
        % Общий заголовок
        % --------------------------------------------------------

        sgtitle( ...
            make_super_title(cfg, info));

        return;

    end


    % ============================================================
    % Полный внутренний режим
    % ============================================================

    tiledlayout(3, 3, ...
        "TileSpacing", "compact", ...
        "Padding", "compact");


    % ============================================================
    % 1. Вход
    % ============================================================

    nexttile;

    plot(x_plot, "-o");

    grid on;

    title( ...
        sprintf( ...
            "Вход, %d бит", ...
            cfg.IN_WIDTH));

    xlabel("Входной отсчёт");
    ylabel("x[n]");


    % ============================================================
    % 2. После интеграторов
    % ============================================================

    nexttile;

    plot(y_int_plot, "-o");

    grid on;


    if cfg.PRUNING_EN

        int_width = ...
            info.accum_width(cfg.N);

        title( ...
            sprintf( ...
                "После интеграторов, %d бит", ...
                int_width));

    else

        title( ...
            sprintf( ...
                "После интеграторов, %d бит", ...
                info.full_width));

    end


    xlabel("Входной отсчёт");
    ylabel("y_{int}");


    % ============================================================
    % 3. После децимации
    % ============================================================

    nexttile;

    stem(y_dec_plot, "filled");

    grid on;

    title( ...
        sprintf( ...
            "После децимации, phase = %d", ...
            info.decimation_phase));

    xlabel("Выходной отсчёт");
    ylabel("y_{dec}");


    % ============================================================
    % 4. После comb
    % ============================================================

    nexttile;

    stem(y_comb_plot, "filled");

    grid on;

    title( ...
        sprintf( ...
            "После comb, %d бит", ...
            info.cic_output_width));

    xlabel("Выходной отсчёт");
    ylabel("y_{comb}");


    % ============================================================
    % 5. После PRE_NORM
    % ============================================================

    nexttile;

    stem(y_pre_norm_plot, "filled");

    grid on;

    title( ...
        sprintf( ...
            "После PRE\\_NORM, %d бит", ...
            info.pre_norm_width));

    xlabel("Выходной отсчёт");
    ylabel("y_{pre}");


    % ============================================================
    % 6. После normalization
    % ============================================================

    nexttile;

    stem(y_norm_plot, "filled");

    grid on;


    if cfg.NORMALIZE

        title( ...
            sprintf( ...
                "После normalization, gain = %g", ...
                info.norm_gain));

    else

        title("Normalization OFF");

    end


    xlabel("Выходной отсчёт");
    ylabel("y_{norm}");


    % ============================================================
    % 7. Вход FIR
    % ============================================================

    nexttile;

    stem(y_before_comp_plot, "filled");

    grid on;

    title( ...
        sprintf( ...
            "Перед FIR, %d бит", ...
            info.effective_width));

    xlabel("Выходной отсчёт");
    ylabel("y_{FIR,in}");


    % ============================================================
    % 8. После FIR
    % ============================================================

    nexttile;

    stem(y_comp_plot, "filled");

    grid on;


    if cfg.COMP_AFR

        title( ...
            sprintf( ...
                "После FIR, %d бит", ...
                info.comp_width));

    else

        title("FIR OFF");

    end


    xlabel("Выходной отсчёт");
    ylabel("y_{FIR,out}");


    % ============================================================
    % 9. Итоговый выход
    % ============================================================

    nexttile;

    stem(y_out_plot, "filled");

    grid on;

    title( ...
        sprintf( ...
            "Итоговый выход, %d бит", ...
            info.output_width));

    xlabel("Выходной отсчёт");
    ylabel("y_{out}");


    % ============================================================
    % Общий заголовок
    % ============================================================

    sgtitle( ...
        make_super_title(cfg, info));

end


% ==============================================================
% Ограничение длины отображаемого вектора
% ==============================================================

function y = limit_vector(x, max_samples)
% LIMIT_VECTOR
% Возвращает первые max_samples отсчётов вектора.

    x = x(:);

    if length(x) > max_samples

        y = x(1:max_samples);

    else

        y = x;

    end

end


% ==============================================================
% Формирование общего заголовка
% ==============================================================

function txt = make_super_title(cfg, info)
% MAKE_SUPER_TITLE
% Формирует строку с основными параметрами модели.


    txt = sprintf( ...
        "CIC: R=%d, M=%d, N=%d | gain=%g | full=%d | out=%d", ...
        cfg.R, ...
        cfg.M, ...
        cfg.N, ...
        info.gain, ...
        info.full_width, ...
        info.output_width);


    % ----------------------------------------------------------
    % Pruning
    % ----------------------------------------------------------

    if cfg.PRUNING_EN

        bj_text = sprintf("%d ", info.Bj);

        bj_text = strtrim(bj_text);

        txt = sprintf( ...
            "%s | pruning ON: Bj=[%s], shift=%d", ...
            txt, ...
            bj_text, ...
            info.cic_pruning_shift);

    else

        txt = sprintf( ...
            "%s | pruning OFF", ...
            txt);

    end


    % ----------------------------------------------------------
    % Normalization
    % ----------------------------------------------------------

    if cfg.NORMALIZE

        txt = sprintf( ...
            "%s | norm ON", ...
            txt);

    else

        txt = sprintf( ...
            "%s | norm OFF", ...
            txt);

    end


    % ----------------------------------------------------------
    % FIR
    % ----------------------------------------------------------

    if cfg.COMP_AFR

        txt = sprintf( ...
            "%s | FIR ON", ...
            txt);

    else

        txt = sprintf( ...
            "%s | FIR OFF", ...
            txt);

    end

end