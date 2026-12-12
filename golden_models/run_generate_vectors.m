clear; clc; close all;

% ============================================================
% RUN_GENERATE_VECTORS
%
% Генерация входных и эталонных выходных данных
% для последующего сравнения MATLAB golden model с RTL.
%
% Основной сценарий:
%
%   1. Настроить cfg.
%   2. Выбрать входное воздействие x.
%   3. Запустить этот файл.
%   4. Передать input.txt в RTL testbench.
%   5. Сравнить RTL-выход с expected_output.txt.
%
% Если итоговый выход не совпадает, можно использовать
% сохранённые промежуточные сигналы для поиска стадии,
% на которой появляется расхождение.
% ============================================================


% ============================================================
% Папка результатов
% ============================================================

out_dir = "rtl_test_case";

if ~exist(out_dir, "dir")
    mkdir(out_dir);
end


% ============================================================
% 1. Базовая конфигурация CIC
% ============================================================
%
% make_cfg(
%   IN_WIDTH,
%   OUT_WIDTH,
%   R,
%   M,
%   N,
%   OUTPUT_MODE,
%   ROUND_MODE,
%   NORMALIZE)
%
% OUTPUT_MODE:
%   "full"   - сохраняется текущая эффективная разрядность;
%   "custom" - выход приводится к OUT_WIDTH.
%
% ROUND_MODE:
%   "trunc" - усечение;
%   "ceil"  - округление к +inf;
%   "fix"   - округление к нулю.
%
% NORMALIZE:
%   false - выключена;
%   true  - включена.

cfg = make_cfg( ...
    12, ...
    12, ...
    8, ...
    1, ...
    3, ...
    "custom", ...
    "trunc", ...
    true);


% ============================================================
% 2. Hogenauer pruning
% ============================================================
%
% false - внутренние стадии работают с полной разрядностью;
% true  - используются рассчитанные Bj и AccumWidth.

cfg.PRUNING_EN = true;


% ============================================================
% 3. PRE_NORM
% ============================================================
%
% 0 - выключен.
%
% Иначе задаётся требуемая ширина после CIC
% перед блоком normalization.
%
% Важно:
% PRE_NORM применяется только при NORMALIZE = true.

cfg.PRE_NORM_WIDTH = 0;


% ============================================================
% 4. FIR-компенсация АЧХ
% ============================================================

cfg.COMP_AFR = true;

cfg.COMP_L = 5;

cfg.COMP_COEFF_FRAC_BITS = 5;

cfg.COMP_COEFF_Q = ...
    [64 -16 1 0];

cfg.COMP_GROWTH_W = 2;


% Для точного соответствия RTL можно вместо ручных параметров
% загрузить фактический package:
% cfg = cic_read_package("../RTL/modules/CIC-parameters.sv");
% cfg.NUM_CHANNELS = 1; % Для одноканального top/testbench

% ============================================================
% 5. Фаза децимации
% ============================================================
%
% По умолчанию используется:
%
%   DECIMATION_PHASE = R
%
% То есть первый выход CIC соответствует R-му
% входному отсчёту.
%
% RTL должен использовать ту же фазу.

cfg.DECIMATION_PHASE = cfg.R;


% ============================================================
% 6. Графики
% ============================================================
%
% Для генерации файлов обычно выключены.

cfg.PLOT_ENABLE = false;

cfg.PLOT_INTERNAL = true;

cfg.PLOT_MAX_SAMPLES = 64;


% ============================================================
% 7. Выбор входного воздействия
% ============================================================
%
% Желательно, чтобы num_samples был кратен R.

num_samples = 1024;

num_samples = ...
    ceil(num_samples / cfg.R) * cfg.R;


in_min = ...
    -2^(cfg.IN_WIDTH - 1);

in_max = ...
     2^(cfg.IN_WIDTH - 1) - 1;


% ============================================================
% ВАРИАНТ 1: постоянный вход
% ============================================================

x = 100 * ones(num_samples, 1);


% ============================================================
% ВАРИАНТ 2: одиночный импульс
% ============================================================

% x = zeros(num_samples, 1);
% x(1) = 100;


% ============================================================
% ВАРИАНТ 3: ступенька
% ============================================================

% x = zeros(num_samples, 1);
%
% step_index = ...
%     floor(num_samples / 4);
%
% x(step_index:end) = 100;


% ============================================================
% ВАРИАНТ 4: синус в полосе пропускания
% ============================================================

% n = (0:num_samples-1).';
%
% amp = ...
%     round(0.25 * in_max);
%
% f_pass = ...
%     1 / (16 * cfg.R);
%
% x = round( ...
%     amp * sin(2*pi*f_pass*n));


% ============================================================
% ВАРИАНТ 5: синус около первого нуля CIC
% ============================================================

% n = (0:num_samples-1).';
%
% amp = ...
%     round(0.25 * in_max);
%
% f_stop = ...
%     1 / (cfg.R * cfg.M);
%
% f_near_stop = ...
%     0.95 * f_stop;
%
% x = round( ...
%     amp * sin(2*pi*f_near_stop*n));


% ============================================================
% ВАРИАНТ 6: псевдослучайный signed-сигнал
% ============================================================

% rng(1);
%
% x = randi( ...
%     [in_min, in_max], ...
%     num_samples, ...
%     1);


% ============================================================
% ВАРИАНТ 7: max/min alternating
% ============================================================

% x = zeros(num_samples, 1);
%
% x(1:2:end) = in_max;
% x(2:2:end) = in_min;


% ============================================================
% 8. Запуск golden model
% ============================================================

[y, info] = ...
    cic_golden_fixed(x, cfg);


% ============================================================
% 9. Теоретическая проверка pruning
% ============================================================

if cfg.PRUNING_EN

    pruning_stats = ...
        cic_check_pruning_budget(cfg);

    if ~pruning_stats.pass

        error( ...
            "Hogenauer pruning budget превышен.");

    end

else

    pruning_stats = [];

end


% ============================================================
% 10. Основные файлы для RTL
% ============================================================

write_vector_txt( ...
    fullfile(out_dir, "input.txt"), ...
    x);

write_vector_txt( ...
    fullfile(out_dir, "expected_output.txt"), ...
    y);


% ============================================================
% 11. Основные промежуточные сигналы
% ============================================================

write_vector_txt( ...
    fullfile(out_dir, "after_integrators.txt"), ...
    info.after_integrators);

write_vector_txt( ...
    fullfile(out_dir, "after_decimator.txt"), ...
    info.after_decimator);

write_vector_txt( ...
    fullfile(out_dir, "after_combs.txt"), ...
    info.after_combs);

write_vector_txt( ...
    fullfile(out_dir, "after_pre_norm.txt"), ...
    info.after_pre_norm);

write_vector_txt( ...
    fullfile(out_dir, "after_normalization.txt"), ...
    info.after_normalization);

write_vector_txt( ...
    fullfile(out_dir, "before_compensation.txt"), ...
    info.before_compensation);

write_vector_txt( ...
    fullfile(out_dir, "after_compensation.txt"), ...
    info.after_compensation);

write_vector_txt( ...
    fullfile(out_dir, "after_comp_resize.txt"), ...
    info.after_comp_resize);


% ============================================================
% 12. Отдельные стадии pruning
% ============================================================

if cfg.PRUNING_EN

    % --------------------------------------------------------
    % Интеграторы
    % --------------------------------------------------------

    for st = 1:cfg.N

        filename = sprintf( ...
            "integrator_stage_%d.txt", ...
            st);

        write_vector_txt( ...
            fullfile(out_dir, filename), ...
            info.integrator_stages{st});

    end


    % --------------------------------------------------------
    % Comb
    % --------------------------------------------------------

    for st = 1:cfg.N

        filename = sprintf( ...
            "comb_stage_%d.txt", ...
            st);

        write_vector_txt( ...
            fullfile(out_dir, filename), ...
            info.comb_stages{st});

    end

end


% ============================================================
% 13. info.txt
% ============================================================

write_info_txt( ...
    fullfile(out_dir, "info.txt"), ...
    cfg, ...
    info, ...
    "rtl_reference_case", ...
    length(x), ...
    length(y));


% ============================================================
% 14. pruning_budget.txt
% ============================================================

if cfg.PRUNING_EN

    fid = fopen( ...
        fullfile(out_dir, "pruning_budget.txt"), ...
        "w");

    if fid < 0
        error("Не удалось создать pruning_budget.txt");
    end

    cleanup = onCleanup(@() fclose(fid));


    fprintf(fid, "Bj =");

    for k = 1:length(pruning_stats.Bj)

        fprintf( ...
            fid, ...
            " %d", ...
            pruning_stats.Bj(k));

    end

    fprintf(fid, "\n");


    fprintf(fid, ...
        "internal_variance = %.12g\n", ...
        pruning_stats.internal_variance);

    fprintf(fid, ...
        "final_variance = %.12g\n", ...
        pruning_stats.final_variance);

    fprintf(fid, ...
        "budget_ratio = %.12g\n", ...
        pruning_stats.budget_ratio);

    fprintf(fid, ...
        "budget_used_percent = %.6f\n", ...
        100 * pruning_stats.budget_ratio);

    fprintf(fid, ...
        "internal_sigma_output_lsb = %.12g\n", ...
        pruning_stats.internal_sigma_output_lsb);

    fprintf(fid, ...
        "final_sigma_output_lsb = %.12g\n", ...
        pruning_stats.final_sigma_output_lsb);

    fprintf(fid, ...
        "pass = %d\n", ...
        pruning_stats.pass);


    clear cleanup;

end


% ============================================================
% 15. Краткий вывод
% ============================================================

fprintf("\n");
fprintf("============================================================\n");
fprintf("       RTL REFERENCE VECTORS GENERATED\n");
fprintf("============================================================\n");

fprintf("Папка: %s\n\n", out_dir);

fprintf("Основные файлы:\n");
fprintf("  input.txt                - вход RTL\n");
fprintf("  expected_output.txt      - эталонный выход MATLAB\n");
fprintf("  info.txt                 - параметры конфигурации\n");

fprintf("\n");

fprintf("Параметры:\n");

fprintf( ...
    "IN_WIDTH = %d\n", ...
    cfg.IN_WIDTH);

fprintf( ...
    "OUT_WIDTH = %d\n", ...
    cfg.OUT_WIDTH);

fprintf( ...
    "R = %d\n", ...
    cfg.R);

fprintf( ...
    "M = %d\n", ...
    cfg.M);

fprintf( ...
    "N = %d\n", ...
    cfg.N);

fprintf( ...
    "OUTPUT_MODE = %s\n", ...
    cfg.OUTPUT_MODE);

fprintf( ...
    "ROUND_MODE = %s\n", ...
    cfg.ROUND_MODE);

fprintf( ...
    "NORMALIZE = %d\n", ...
    cfg.NORMALIZE);

fprintf( ...
    "PRE_NORM_WIDTH = %d\n", ...
    cfg.PRE_NORM_WIDTH);

fprintf( ...
    "PRUNING_EN = %d\n", ...
    cfg.PRUNING_EN);

fprintf( ...
    "COMP_AFR = %d\n", ...
    cfg.COMP_AFR);

fprintf( ...
    "DECIMATION_PHASE = %d\n", ...
    info.decimation_phase);


fprintf("\n");

fprintf( ...
    "gain = %g\n", ...
    info.gain);

fprintf( ...
    "full_width = %d\n", ...
    info.full_width);

fprintf( ...
    "cic_output_width = %d\n", ...
    info.cic_output_width);

fprintf( ...
    "effective_width = %d\n", ...
    info.effective_width);

fprintf( ...
    "output_width = %d\n", ...
    info.output_width);


if cfg.PRUNING_EN

    fprintf( ...
        "cic_pruning_shift = %d\n", ...
        info.cic_pruning_shift);

    fprintf( ...
        "Hogenauer budget = %.2f %%\n", ...
        100 * pruning_stats.budget_ratio);

end


fprintf("\n");

fprintf( ...
    "input length = %d\n", ...
    length(x));

fprintf( ...
    "output length = %d\n", ...
    length(y));

fprintf("\n");

fprintf( ...
    "Генерация завершена успешно.\n");

fprintf("============================================================\n");