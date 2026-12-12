clear; clc; close all;

% ============================================================
% Автоматическая регрессионная проверка CIC golden model
%
% Проверяются:
%   1. Базовый CIC
%   2. Разные R, M, N
%   3. Разные режимы округления
%   4. Нормировка
%   5. PRE_NORM + нормировка
%   6. FIR-компенсация
%   7. PRE_NORM + нормировка + FIR
%   8. Hogenauer pruning
%   9. Pruning + normalization
%  10. Pruning + normalization + FIR
%
% Для pruning дополнительно проверяется:
%   - корректность Bj и AccumWidth;
%   - длина промежуточных стадий;
%   - численная ошибка относительно модели без pruning;
%   - теоретический Hogenauer noise budget.
%
% Это проверка MATLAB golden model БЕЗ RTL.
% ============================================================


% ============================================================
% Папка результатов
% ============================================================

out_dir = "cic_test_vectors";

if ~exist(out_dir, "dir")
    mkdir(out_dir);
end


% ============================================================
% Наборы конфигураций
% ============================================================

cases = {};


% ------------------------------------------------------------
% 1. Базовый CIC, полный выход
% ------------------------------------------------------------

cfg = make_cfg(16, 16, 4, 1, 2, ...
    "full", "trunc", false);

cases{end+1} = struct( ...
    "name", "base_full", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 2. Базовый CIC, custom + trunc
% ------------------------------------------------------------

cfg = make_cfg(16, 16, 8, 1, 3, ...
    "custom", "trunc", false);

cases{end+1} = struct( ...
    "name", "base_custom_trunc", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 3. Custom + ceil
% ------------------------------------------------------------

cfg = make_cfg(16, 16, 16, 1, 4, ...
    "custom", "ceil", false);

cases{end+1} = struct( ...
    "name", "base_custom_ceil", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 4. Custom + fix
% ------------------------------------------------------------

cfg = make_cfg(16, 16, 32, 1, 5, ...
    "custom", "fix", false);

cases{end+1} = struct( ...
    "name", "base_custom_fix", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 5. Проверка M = 2
% ------------------------------------------------------------

cfg = make_cfg(12, 12, 8, 2, 3, ...
    "custom", "trunc", false);

cases{end+1} = struct( ...
    "name", "diff_delay_M2", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 6. Нормировка без PRE_NORM
% ------------------------------------------------------------

cfg = make_cfg(16, 16, 4, 1, 2, ...
    "custom", "trunc", true);

cfg.PRE_NORM_WIDTH = 0;
cfg.COMP_AFR = false;

cases{end+1} = struct( ...
    "name", "normalize_only", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 7. PRE_NORM + нормировка
% ------------------------------------------------------------

cfg = make_cfg(16, 16, 4, 1, 2, ...
    "custom", "trunc", true);

cfg.PRE_NORM_WIDTH = 18;
cfg.COMP_AFR = false;

cases{end+1} = struct( ...
    "name", "pre_norm_normalize", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 8. FIR без нормировки
% ------------------------------------------------------------

cfg = make_cfg(16, 16, 4, 1, 2, ...
    "full", "trunc", false);

cfg.PRE_NORM_WIDTH = 0;

cfg.COMP_AFR = true;
cfg.COMP_L = 5;
cfg.COMP_COEFF_FRAC_BITS = 5;
cfg.COMP_COEFF_Q = [64 -16 1 0];
cfg.COMP_GROWTH_W = 2;

cases{end+1} = struct( ...
    "name", "fir_only", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 9. Нормировка + FIR
% ------------------------------------------------------------

cfg = make_cfg(16, 16, 4, 1, 2, ...
    "custom", "trunc", true);

cfg.PRE_NORM_WIDTH = 0;

cfg.COMP_AFR = true;
cfg.COMP_L = 5;
cfg.COMP_COEFF_FRAC_BITS = 5;
cfg.COMP_COEFF_Q = [64 -16 1 0];
cfg.COMP_GROWTH_W = 2;

cases{end+1} = struct( ...
    "name", "normalize_fir", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 10. PRE_NORM + normalization + FIR
% ------------------------------------------------------------

cfg = make_cfg(16, 16, 4, 1, 2, ...
    "custom", "trunc", true);

cfg.PRE_NORM_WIDTH = 18;

cfg.COMP_AFR = true;
cfg.COMP_L = 5;
cfg.COMP_COEFF_FRAC_BITS = 5;
cfg.COMP_COEFF_Q = [64 -16 1 0];
cfg.COMP_GROWTH_W = 2;

cases{end+1} = struct( ...
    "name", "pre_norm_normalize_fir", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 11. Hogenauer pruning
% ------------------------------------------------------------

cfg = make_cfg(12, 12, 8, 1, 3, ...
    "custom", "trunc", false);

cfg.PRUNING_EN = true;
cfg.PRE_NORM_WIDTH = 0;
cfg.COMP_AFR = false;

cases{end+1} = struct( ...
    "name", "pruning_only", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 12. Hogenauer pruning + normalization
% ------------------------------------------------------------

cfg = make_cfg(12, 12, 8, 1, 3, ...
    "custom", "trunc", true);

cfg.PRUNING_EN = true;
cfg.PRE_NORM_WIDTH = 0;
cfg.COMP_AFR = false;

cases{end+1} = struct( ...
    "name", "pruning_normalize", ...
    "cfg", cfg);


% ------------------------------------------------------------
% 13. Hogenauer pruning + normalization + FIR
% ------------------------------------------------------------

cfg = make_cfg(12, 12, 8, 1, 3, ...
    "custom", "trunc", true);

cfg.PRUNING_EN = true;
cfg.PRE_NORM_WIDTH = 0;

cfg.COMP_AFR = true;
cfg.COMP_L = 5;
cfg.COMP_COEFF_FRAC_BITS = 5;
cfg.COMP_COEFF_Q = [64 -16 1 0];
cfg.COMP_GROWTH_W = 2;

cases{end+1} = struct( ...
    "name", "pruning_normalize_fir", ...
    "cfg", cfg);


% ============================================================
% Параметры тестирования
% ============================================================

num_samples_base = 1024;

total_tests = 0;
passed_tests = 0;
failed_tests = 0;


fprintf("============================================================\n");
fprintf("     CIC GOLDEN MODEL REGRESSION\n");
fprintf("============================================================\n");
fprintf("Конфигураций: %d\n\n", length(cases));


% ============================================================
% Основной цикл
% ============================================================

for case_idx = 1:length(cases)

    case_name = cases{case_idx}.name;
    cfg = cases{case_idx}.cfg;

    fprintf("\n");
    fprintf("------------------------------------------------------------\n");
    fprintf("Конфигурация %02d: %s\n", case_idx, case_name);
    fprintf("------------------------------------------------------------\n");

    fprintf( ...
        "IN=%d OUT=%d R=%d M=%d N=%d | %s | %s\n", ...
        cfg.IN_WIDTH, ...
        cfg.OUT_WIDTH, ...
        cfg.R, ...
        cfg.M, ...
        cfg.N, ...
        cfg.OUTPUT_MODE, ...
        cfg.ROUND_MODE);

    fprintf( ...
        "NORMALIZE=%d PRE_NORM_WIDTH=%d COMP_AFR=%d PRUNING_EN=%d\n", ...
        cfg.NORMALIZE, ...
        cfg.PRE_NORM_WIDTH, ...
        cfg.COMP_AFR, ...
        cfg.PRUNING_EN);


    % --------------------------------------------------------
    % Длина входа кратна R
    % --------------------------------------------------------

    num_samples = ...
        ceil(num_samples_base / cfg.R) * cfg.R;


    % --------------------------------------------------------
    % Генерация воздействий
    % --------------------------------------------------------

    tests = make_test_inputs(cfg, num_samples);


    % --------------------------------------------------------
    % Теоретическая проверка pruning для конфигурации
    % --------------------------------------------------------

    pruning_budget_stats = [];

    if cfg.PRUNING_EN

        pruning_budget_stats = ...
            cic_check_pruning_budget(cfg);

        if ~pruning_budget_stats.pass

            error( ...
                "Конфигурация %s не проходит Hogenauer budget: " + ...
                "internal variance = %.6f, allowed variance = %.6f.", ...
                case_name, ...
                pruning_budget_stats.internal_variance, ...
                pruning_budget_stats.final_variance);

        end

        fprintf( ...
            "Hogenauer budget: PASS | used = %.2f %% | " + ...
            "sigma = %.6f LSB\n", ...
            100 * pruning_budget_stats.budget_ratio, ...
            pruning_budget_stats.internal_sigma_output_lsb);

    end


    % --------------------------------------------------------
    % Цикл по тестам
    % --------------------------------------------------------

    for test_idx = 1:length(tests)

        test_name = tests{test_idx}.name;
        x = tests{test_idx}.x;

        total_tests = total_tests + 1;

        try

            % ====================================================
            % Golden model
            % ====================================================

            [y, info] = cic_golden_fixed(x, cfg);


            % ====================================================
            % Базовая проверка
            % ====================================================

            check_result( ...
                x, ...
                y, ...
                info, ...
                cfg, ...
                test_name);


            expected_len = floor(length(x) / cfg.R);


            % ====================================================
            % Проверка промежуточных сигналов
            % ====================================================

            vectors_to_check = { ...
                info.after_pre_norm, ...
                info.after_normalization, ...
                info.after_compensation, ...
                info.after_comp_resize ...
            };

            vector_names = { ...
                "after_pre_norm", ...
                "after_normalization", ...
                "after_compensation", ...
                "after_comp_resize" ...
            };


            for v = 1:length(vectors_to_check)

                data = vectors_to_check{v};

                if length(data) ~= expected_len

                    error( ...
                        "Некорректная длина %s: %d вместо %d.", ...
                        vector_names{v}, ...
                        length(data), ...
                        expected_len);

                end


                if any(isnan(data)) || any(isinf(data))

                    error( ...
                        "%s содержит NaN или Inf.", ...
                        vector_names{v});

                end


                if any(data ~= round(data))

                    error( ...
                        "%s содержит нецелые значения.", ...
                        vector_names{v});

                end

            end


            % ====================================================
            % Проверка внутренних стадий pruning
            % ====================================================

            if cfg.PRUNING_EN

                if length(info.Bj) ~= 2*cfg.N + 1
                    error("Некорректная длина Bj.");
                end

                if length(info.accum_width) ~= 2*cfg.N + 1
                    error("Некорректная длина accum_width.");
                end


                % Проверка допустимости разрядностей внутренних стадий
                if any(info.Bj < 0) || any(info.accum_width <= 0)
                    error("Некорректные параметры pruning.");
                end


                if length(info.integrator_stages) ~= cfg.N
                    error("Некорректное количество integrator_stages.");
                end


                if length(info.comb_stages) ~= cfg.N
                    error("Некорректное количество comb_stages.");
                end


                % Интеграторные стадии
                for st = 1:cfg.N

                    stage_data = info.integrator_stages{st};

                    if length(stage_data) ~= length(x)

                        error( ...
                            "Некорректная длина integrator stage %d.", ...
                            st);

                    end

                    if any(isnan(stage_data)) || any(isinf(stage_data))
                        error("Integrator stage %d содержит NaN/Inf.", st);
                    end

                    if any(stage_data ~= round(stage_data))
                        error("Integrator stage %d содержит нецелые значения.", st);
                    end

                end


                % Comb-стадии
                for st = 1:cfg.N

                    stage_data = info.comb_stages{st};

                    if length(stage_data) ~= expected_len

                        error( ...
                            "Некорректная длина comb stage %d.", ...
                            st);

                    end

                    if any(isnan(stage_data)) || any(isinf(stage_data))
                        error("Comb stage %d содержит NaN/Inf.", st);
                    end

                    if any(stage_data ~= round(stage_data))
                        error("Comb stage %d содержит нецелые значения.", st);
                    end

                end


                % --------------------------------------------
                % Теоретическая проверка Hogenauer budget
                % --------------------------------------------

                if ~pruning_budget_stats.pass

                    error( ...
                        "Hogenauer pruning budget превышен: " + ...
                        "internal variance = %.6f, " + ...
                        "allowed variance = %.6f.", ...
                        pruning_budget_stats.internal_variance, ...
                        pruning_budget_stats.final_variance);

                end

            end


            % ====================================================
            % Проверка постоянного входа
            % ====================================================

            if strcmp(test_name, "constant_input")

                % ------------------------------------------------
                % После normalization
                % ------------------------------------------------

                if cfg.NORMALIZE

                    steady_norm = ...
                        info.after_normalization( ...
                        max(1,end-7):end);

                    steady_span = ...
                        max(steady_norm) - min(steady_norm);


                    if cfg.PRUNING_EN

                        % При pruning допускается небольшой
                        % квантовочный разброс.

                        if steady_span > 1

                            error( ...
                                "После нормировки с pruning " + ...
                                "разброс установившегося уровня " + ...
                                "слишком велик: %g LSB.", ...
                                steady_span);

                        end

                    else

                        if steady_span ~= 0

                            error( ...
                                "После нормировки постоянный вход " + ...
                                "не вышел на установившийся уровень.");

                        end

                    end

                end


                % ------------------------------------------------
                % После FIR
                % ------------------------------------------------

                if cfg.COMP_AFR

                    steady_comp = ...
                        info.after_compensation( ...
                        max(1,end-7):end);

                    steady_comp_span = ...
                        max(steady_comp) - min(steady_comp);


                    if cfg.PRUNING_EN

                        % FIR может немного усилить
                        % квантовочное колебание pruning.

                        if steady_comp_span > 3

                            error( ...
                                "После FIR с pruning разброс " + ...
                                "установившегося уровня слишком велик: " + ...
                                "%g LSB.", ...
                                steady_comp_span);

                        end

                    else

                        if steady_comp_span ~= 0

                            error( ...
                                "После FIR постоянный вход " + ...
                                "не вышел на установившийся уровень.");

                        end

                    end

                end

            end


            % ====================================================
            % Сравнение pruning ON / OFF
            % ====================================================

            pruning_max_error = NaN;
            pruning_mean_error = NaN;
            pruning_rmse = NaN;
            pruning_mismatch_count = NaN;


            if cfg.PRUNING_EN

                cfg_ref = cfg;
                cfg_ref.PRUNING_EN = false;

                [y_ref, ~] = ...
                    cic_golden_fixed(x, cfg_ref);


                if length(y_ref) ~= length(y)

                    error( ...
                        "Длины выходов pruning ON/OFF не совпадают.");

                end


                diff_pruning = ...
                    y - y_ref;


                pruning_max_error = ...
                    max(abs(diff_pruning));

                pruning_mean_error = ...
                    mean(diff_pruning);

                pruning_rmse = ...
                    sqrt(mean(diff_pruning.^2));

                pruning_mismatch_count = ...
                    nnz(diff_pruning);

            end


            % ====================================================
            % Папка конкретного теста
            % ====================================================

            test_dir_name = sprintf( ...
                "cfg%02d_%s_%s", ...
                case_idx, ...
                case_name, ...
                test_name);

            case_dir = fullfile( ...
                out_dir, ...
                test_dir_name);

            if ~exist(case_dir, "dir")
                mkdir(case_dir);
            end


            % ====================================================
            % Сохранение основных векторов
            % ====================================================

            write_vector_txt( ...
                fullfile(case_dir, "input.txt"), ...
                x);

            write_vector_txt( ...
                fullfile(case_dir, "expected_output.txt"), ...
                y);

            write_vector_txt( ...
                fullfile(case_dir, "after_integrators.txt"), ...
                info.after_integrators);

            write_vector_txt( ...
                fullfile(case_dir, "after_decimator.txt"), ...
                info.after_decimator);

            write_vector_txt( ...
                fullfile(case_dir, "after_combs.txt"), ...
                info.after_combs);

            write_vector_txt( ...
                fullfile(case_dir, "after_pre_norm.txt"), ...
                info.after_pre_norm);

            write_vector_txt( ...
                fullfile(case_dir, "after_normalization.txt"), ...
                info.after_normalization);

            write_vector_txt( ...
                fullfile(case_dir, "after_compensation.txt"), ...
                info.after_compensation);

            write_vector_txt( ...
                fullfile(case_dir, "after_comp_resize.txt"), ...
                info.after_comp_resize);


            % ====================================================
            % Дополнительные pruning-векторы
            % ====================================================

            if cfg.PRUNING_EN

                for st = 1:cfg.N

                    filename = sprintf( ...
                        "integrator_stage_%d.txt", ...
                        st);

                    write_vector_txt( ...
                        fullfile(case_dir, filename), ...
                        info.integrator_stages{st});

                end


                for st = 1:cfg.N

                    filename = sprintf( ...
                        "comb_stage_%d.txt", ...
                        st);

                    write_vector_txt( ...
                        fullfile(case_dir, filename), ...
                        info.comb_stages{st});

                end

            end


            % ====================================================
            % info.txt
            % ====================================================

            write_info_txt( ...
                fullfile(case_dir, "info.txt"), ...
                cfg, ...
                info, ...
                test_name, ...
                length(x), ...
                length(y));


            % ====================================================
            % Статистика pruning
            % ====================================================

            if cfg.PRUNING_EN

                % ------------------------------------------------
                % pruning_error.txt
                % ------------------------------------------------

                fid = fopen( ...
                    fullfile(case_dir, "pruning_error.txt"), ...
                    "w");

                if fid < 0
                    error("Не удалось создать pruning_error.txt");
                end

                cleanup_error = onCleanup(@() fclose(fid));

                fprintf(fid, ...
                    "max_abs_error = %.12g\n", ...
                    pruning_max_error);

                fprintf(fid, ...
                    "mean_error = %.12g\n", ...
                    pruning_mean_error);

                fprintf(fid, ...
                    "rmse = %.12g\n", ...
                    pruning_rmse);

                fprintf(fid, ...
                    "mismatch_count = %d\n", ...
                    pruning_mismatch_count);

                fprintf(fid, ...
                    "output_length = %d\n", ...
                    length(y));

                clear cleanup_error;


                % ------------------------------------------------
                % pruning_budget.txt
                % ------------------------------------------------

                fid = fopen( ...
                    fullfile(case_dir, "pruning_budget.txt"), ...
                    "w");

                if fid < 0
                    error("Не удалось создать pruning_budget.txt");
                end

                cleanup_budget = onCleanup(@() fclose(fid));

                fprintf(fid, "Bj =");

                for k = 1:length(pruning_budget_stats.Bj)
                    fprintf(fid, " %d", pruning_budget_stats.Bj(k));
                end

                fprintf(fid, "\n");


                fprintf(fid, "Fj =");

                for k = 1:length(pruning_budget_stats.F)
                    fprintf(fid, " %.12g", pruning_budget_stats.F(k));
                end

                fprintf(fid, "\n");


                fprintf(fid, "stage_variance =");

                for k = 1:length(pruning_budget_stats.stage_variance)

                    fprintf( ...
                        fid, ...
                        " %.12g", ...
                        pruning_budget_stats.stage_variance(k));

                end

                fprintf(fid, "\n");


                fprintf(fid, ...
                    "internal_variance = %.12g\n", ...
                    pruning_budget_stats.internal_variance);

                fprintf(fid, ...
                    "final_variance = %.12g\n", ...
                    pruning_budget_stats.final_variance);

                fprintf(fid, ...
                    "budget_ratio = %.12g\n", ...
                    pruning_budget_stats.budget_ratio);

                fprintf(fid, ...
                    "budget_used_percent = %.6f\n", ...
                    100 * pruning_budget_stats.budget_ratio);

                fprintf(fid, ...
                    "internal_sigma_output_lsb = %.12g\n", ...
                    pruning_budget_stats.internal_sigma_output_lsb);

                fprintf(fid, ...
                    "final_sigma_output_lsb = %.12g\n", ...
                    pruning_budget_stats.final_sigma_output_lsb);

                fprintf(fid, ...
                    "pass = %d\n", ...
                    pruning_budget_stats.pass);

                clear cleanup_budget;

            end


            % ====================================================
            % Успешный тест
            % ====================================================

            if cfg.PRUNING_EN

                fprintf( ...
                    "  [OK] %-30s | len=%4d | out=%2d | " + ...
                    "prune max=%g RMSE=%.4g | budget=%.1f%%\n", ...
                    test_name, ...
                    length(y), ...
                    info.output_width, ...
                    pruning_max_error, ...
                    pruning_rmse, ...
                    100 * pruning_budget_stats.budget_ratio);

            else

                fprintf( ...
                    "  [OK] %-30s | len=%4d | out_width=%2d\n", ...
                    test_name, ...
                    length(y), ...
                    info.output_width);

            end


            passed_tests = ...
                passed_tests + 1;


        catch ME

            % ====================================================
            % Ошибка
            % ====================================================

            fprintf( ...
                "  [FAIL] %s\n", ...
                test_name);

            fprintf( ...
                "         %s\n", ...
                ME.message);

            failed_tests = ...
                failed_tests + 1;

        end

    end

end


% ============================================================
% Итог
% ============================================================

fprintf("\n");
fprintf("============================================================\n");
fprintf("                    ИТОГ\n");
fprintf("============================================================\n");

fprintf("Всего тестов:       %d\n", total_tests);
fprintf("Успешно:            %d\n", passed_tests);
fprintf("С ошибкой:          %d\n", failed_tests);

fprintf("============================================================\n");


if failed_tests == 0

    fprintf("\n");
    fprintf("Все тесты golden model завершены успешно.\n");

else

    error( ...
        "Часть тестов завершилась с ошибкой: %d из %d.", ...
        failed_tests, ...
        total_tests);

end