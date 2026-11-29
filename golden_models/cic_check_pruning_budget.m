function stats = cic_check_pruning_budget(cfg)
% CIC_CHECK_PRUNING_BUDGET
% Проверка теоретического Hogenauer noise budget.
%
% Проверяется условие:
%
%   сумма дисперсий ошибок внутренних стадий
%       <=
%   дисперсия конечного выходного усечения
%
% Расчёт выполняется на основе Fj и Bj.

    [Bj, ~, pruning_info] = ...
        cic_calc_pruning(cfg);

    F = pruning_info.F;

    N = cfg.N;

    % ============================================================
    % Внутренние источники ошибки: j = 1 ... 2N
    % ============================================================

    stage_variance = zeros(1, 2*N);

    for j = 1:2*N

        if Bj(j) == 0

            % Нет усечения -> нет источника ошибки
            stage_variance(j) = 0;

        else

            quant_variance = ...
                (2^Bj(j))^2 / 12;

            stage_variance(j) = ...
                quant_variance * F(j)^2;

        end

    end


    % ============================================================
    % Суммарная внутренняя дисперсия pruning
    % ============================================================

    internal_variance = ...
        sum(stage_variance);


    % ============================================================
    % Допустимый бюджет:
    % ошибка конечного усечения
    % ============================================================

    final_B = Bj(2*N + 1);

    final_variance = ...
        (2^final_B)^2 / 12;


    % ============================================================
    % Перевод в LSB конечного выхода
    % ============================================================

    output_scale = 2^final_B;

    internal_sigma_output_lsb = ...
        sqrt(internal_variance) / output_scale;

    final_sigma_output_lsb = ...
        sqrt(final_variance) / output_scale;


    % ============================================================
    % Отношение использованного бюджета
    % ============================================================

    if final_variance > 0

        budget_ratio = ...
            internal_variance / final_variance;

    else

        budget_ratio = 0;

    end


    % ============================================================
    % Проверка
    % ============================================================

    pass = ...
        internal_variance <= final_variance;


    % ============================================================
    % Результаты
    % ============================================================

    stats.Bj = Bj;
    stats.F = F;

    stats.stage_variance = ...
        stage_variance;

    stats.internal_variance = ...
        internal_variance;

    stats.final_variance = ...
        final_variance;

    stats.internal_sigma_output_lsb = ...
        internal_sigma_output_lsb;

    stats.final_sigma_output_lsb = ...
        final_sigma_output_lsb;

    stats.budget_ratio = ...
        budget_ratio;

    stats.pass = pass;

end