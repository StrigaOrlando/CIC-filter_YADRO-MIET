clear; clc;

% ============================================================
% TEST_PRUNING_CONFIGS
%
% Отдельная проверка параметрического расчёта Hogenauer pruning.
%
% Проверяется не конкретный сигнал, а сам алгоритм вычисления:
%   - Bj;
%   - AccumWidth;
%   - монотонность Bj;
%   - корректность ширин;
%   - теоретический noise budget Hogenauer.
%
% Эта проверка нужна для нескольких разных конфигураций CIC,
% чтобы убедиться, что pruning работает не только для
% N=3, R=8, M=1, IN=12, OUT=12.
% ============================================================


% ============================================================
% Конфигурации
% ============================================================

configs = {};


% ------------------------------------------------------------
% 1. Небольшой CIC
% ------------------------------------------------------------

cfg = make_cfg( ...
    12, ...          % IN_WIDTH
    10, ...          % OUT_WIDTH
    4, ...           % R
    1, ...           % M
    2, ...           % N
    "custom", ...
    "trunc", ...
    false);

cfg.PRUNING_EN = true;

configs{end+1} = struct( ...
    "name", "N2_R4_M1", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 2. Проверка M = 2
% ------------------------------------------------------------

cfg = make_cfg( ...
    12, ...
    10, ...
    8, ...
    2, ...
    3, ...
    "custom", ...
    "trunc", ...
    false);

cfg.PRUNING_EN = true;

configs{end+1} = struct( ...
    "name", "N3_R8_M2", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 3. N = 4
% ------------------------------------------------------------

cfg = make_cfg( ...
    16, ...
    12, ...
    16, ...
    1, ...
    4, ...
    "custom", ...
    "trunc", ...
    false);

cfg.PRUNING_EN = true;

configs{end+1} = struct( ...
    "name", "N4_R16_M1", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 4. N = 5
% ------------------------------------------------------------

cfg = make_cfg( ...
    16, ...
    12, ...
    32, ...
    1, ...
    5, ...
    "custom", ...
    "trunc", ...
    false);

cfg.PRUNING_EN = true;

configs{end+1} = struct( ...
    "name", "N5_R32_M1", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 5. N = 6
% ------------------------------------------------------------

cfg = make_cfg( ...
    20, ...
    16, ...
    64, ...
    1, ...
    6, ...
    "custom", ...
    "trunc", ...
    false);

cfg.PRUNING_EN = true;

configs{end+1} = struct( ...
    "name", "N6_R64_M1", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 6. Маленький R, большая входная ширина
% ------------------------------------------------------------

cfg = make_cfg( ...
    20, ...
    16, ...
    2, ...
    1, ...
    3, ...
    "custom", ...
    "trunc", ...
    false);

cfg.PRUNING_EN = true;

configs{end+1} = struct( ...
    "name", "N3_R2_M1", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 7. Больший R
% ------------------------------------------------------------

cfg = make_cfg( ...
    16, ...
    12, ...
    128, ...
    1, ...
    3, ...
    "custom", ...
    "trunc", ...
    false);

cfg.PRUNING_EN = true;

configs{end+1} = struct( ...
    "name", "N3_R128_M1", ...
    "cfg", cfg);


% ============================================================
% Счётчики
% ============================================================

total = length(configs);
passed = 0;
failed = 0;


fprintf("============================================================\n");
fprintf("        HOGENAUER PRUNING CONFIGURATION TEST\n");
fprintf("============================================================\n");
fprintf("Конфигураций: %d\n\n", total);


% ============================================================
% Основной цикл
% ============================================================

for idx = 1:total

    name = configs{idx}.name;
    cfg = configs{idx}.cfg;

    fprintf("------------------------------------------------------------\n");
    fprintf("Конфигурация %02d: %s\n", idx, name);
    fprintf("------------------------------------------------------------\n");

    fprintf( ...
        "IN=%d OUT=%d R=%d M=%d N=%d\n", ...
        cfg.IN_WIDTH, ...
        cfg.OUT_WIDTH, ...
        cfg.R, ...
        cfg.M, ...
        cfg.N);


    try

        % ========================================================
        % Расчёт pruning
        % ========================================================

        [Bj, accum_width, pruning_info] = ...
            cic_calc_pruning(cfg);

        stats = ...
            cic_check_pruning_budget(cfg);


        % ========================================================
        % Проверка количества стадий
        % ========================================================

        expected_stages = ...
            2 * cfg.N + 1;

        if length(Bj) ~= expected_stages

            error( ...
                "Bj имеет длину %d вместо %d.", ...
                length(Bj), ...
                expected_stages);

        end


        if length(accum_width) ~= expected_stages

            error( ...
                "AccumWidth имеет длину %d вместо %d.", ...
                length(accum_width), ...
                expected_stages);

        end


        % ========================================================
        % Проверка целочисленности
        % ========================================================

        if any(Bj ~= round(Bj))

            error( ...
                "Bj содержит нецелые значения.");

        end


        if any(accum_width ~= round(accum_width))

            error( ...
                "AccumWidth содержит нецелые значения.");

        end


        % ========================================================
        % Проверка диапазона Bj
        % ========================================================

        if any(Bj < 0)

            error( ...
                "Bj содержит отрицательные значения.");

        end


        if any(Bj > pruning_info.full_width)

            error( ...
                "Bj превышает FULL_WIDTH.");

        end


        % ========================================================
        % Проверка монотонности Bj
        % ========================================================

        if any(diff(Bj) < 0)

            error( ...
                "Bj уменьшается между стадиями.");

        end


        % ========================================================
        % Проверка AccumWidth
        % ========================================================

        if any(accum_width <= 0)

            error( ...
                "AccumWidth содержит нулевую или отрицательную ширину.");

        end


        expected_width = ...
            pruning_info.full_width - Bj;

        % Финальная стадия задаётся OUT_WIDTH
        expected_width(end) = ...
            cfg.OUT_WIDTH;


        if any(accum_width ~= expected_width)

            error( ...
                "AccumWidth не соответствует FULL_WIDTH - Bj.");

        end


        % ========================================================
        % Проверка финальной стадии
        % ========================================================

        expected_final_B = ...
            pruning_info.full_width - cfg.OUT_WIDTH;

        if Bj(end) ~= expected_final_B

            error( ...
                "Финальный Bj = %d, ожидалось %d.", ...
                Bj(end), ...
                expected_final_B);

        end


        if accum_width(end) ~= cfg.OUT_WIDTH

            error( ...
                "Финальный AccumWidth = %d, ожидалось %d.", ...
                accum_width(end), ...
                cfg.OUT_WIDTH);

        end


        % ========================================================
        % Проверка Fj
        % ========================================================

        if length(stats.F) ~= expected_stages

            error( ...
                "Некорректное количество Fj.");

        end


        if any(stats.F <= 0)

            error( ...
                "Fj содержит неположительные значения.");

        end


        if any(isnan(stats.F)) || any(isinf(stats.F))

            error( ...
                "Fj содержит NaN или Inf.");

        end


        % ========================================================
        % Проверка теоретического noise budget
        % ========================================================

        if stats.internal_variance < 0

            error( ...
                "Внутренняя дисперсия pruning отрицательна.");

        end


        if stats.final_variance < 0

            error( ...
                "Допустимая дисперсия отрицательна.");

        end


        if ~stats.pass

            error( ...
                "Hogenauer budget превышен: " + ...
                "internal=%.6g, allowed=%.6g.", ...
                stats.internal_variance, ...
                stats.final_variance);

        end


        if stats.budget_ratio > 1

            error( ...
                "Использовано больше 100%% noise budget.");

        end


        % ========================================================
        % Вывод результатов
        % ========================================================

        fprintf("Bj:         ");

        for k = 1:length(Bj)
            fprintf("%d ", Bj(k));
        end

        fprintf("\n");


        fprintf("AccumWidth: ");

        for k = 1:length(accum_width)
            fprintf("%d ", accum_width(k));
        end

        fprintf("\n");


        fprintf( ...
            "FULL_WIDTH = %d | TRUNC_BITS = %d\n", ...
            pruning_info.full_width, ...
            pruning_info.trunc_bits);


        fprintf( ...
            "Noise budget: %.2f %% used\n", ...
            100 * stats.budget_ratio);


        fprintf( ...
            "Sigma pruning = %.6f output LSB\n", ...
            stats.internal_sigma_output_lsb);


        fprintf( ...
            "Sigma final   = %.6f output LSB\n", ...
            stats.final_sigma_output_lsb);


        fprintf("RESULT: PASS\n\n");


        passed = passed + 1;


    catch ME

        fprintf("RESULT: FAIL\n");
        fprintf("%s\n\n", ME.message);

        failed = failed + 1;

    end

end


% ============================================================
% Итог
% ============================================================

fprintf("============================================================\n");
fprintf("                         ИТОГ\n");
fprintf("============================================================\n");

fprintf("Всего конфигураций: %d\n", total);
fprintf("Успешно:            %d\n", passed);
fprintf("С ошибкой:          %d\n", failed);

fprintf("============================================================\n");


if failed == 0

    fprintf("\n");
    fprintf( ...
        "Все конфигурации Hogenauer pruning прошли проверку.\n");

else

    error( ...
        "Некоторые pruning-конфигурации не прошли проверку: %d из %d.", ...
        failed, ...
        total);

end