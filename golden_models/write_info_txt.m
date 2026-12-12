function write_info_txt(filename, cfg, info, test_name, input_len, output_len)
% WRITE_INFO_TXT
% Сохраняет параметры конфигурации и рассчитанные параметры
% CIC golden model в текстовый файл.
%
% Поддерживается сохранение:
%   - базовых параметров CIC;
%   - рассчитанной полной разрядности;
%   - Hogenauer pruning;
%   - PRE_NORM;
%   - normalization;
%   - FIR compensation;
%   - выходной разрядности.
%
% Если pruning включён, дополнительно рассчитывается
% теоретический Hogenauer noise budget.

    fid = fopen(filename, "w");

    if fid < 0
        error("Не удалось открыть файл для записи: %s", filename);
    end

    cleanup = onCleanup(@() fclose(fid));


    % ============================================================
    % Общая информация о тесте
    % ============================================================

    fprintf(fid, "test_name = %s\n", test_name);
    fprintf(fid, "input_len = %d\n", input_len);
    fprintf(fid, "output_len = %d\n", output_len);

    fprintf(fid, "\n");


    % ============================================================
    % CIC PARAMETERS
    % ============================================================

    fprintf(fid, "[CIC PARAMETERS]\n");

    fprintf(fid, "IN_WIDTH = %d\n", cfg.IN_WIDTH);
    fprintf(fid, "OUT_WIDTH = %d\n", cfg.OUT_WIDTH);

    fprintf(fid, "R = %d\n", cfg.R);
    fprintf(fid, "M = %d\n", cfg.M);
    fprintf(fid, "N = %d\n", cfg.N);
    if isfield(info, "num_channels")
        fprintf(fid, "NUM_CHANNELS = %d\n", info.num_channels);
    end
    if isfield(cfg, "PACKAGE_FILE")
        fprintf(fid, "PACKAGE_FILE = %s\n", cfg.PACKAGE_FILE);
    end

    fprintf(fid, "OUTPUT_MODE = %s\n", cfg.OUTPUT_MODE);
    fprintf(fid, "ROUND_MODE = %s\n", cfg.ROUND_MODE);

    fprintf(fid, "NORMALIZE = %d\n", cfg.NORMALIZE);

    if isfield(cfg, "PRUNING_EN")
        fprintf(fid, "PRUNING_EN = %d\n", cfg.PRUNING_EN);
    else
        fprintf(fid, "PRUNING_EN = 0\n");
    end

    fprintf(fid, "\n");


    % ============================================================
    % CIC CALCULATED
    % ============================================================

    fprintf(fid, "[CIC CALCULATED]\n");

    fprintf(fid, ...
        "gain = %.12g\n", ...
        info.gain);

    fprintf(fid, ...
        "growth_width = %d\n", ...
        info.growth_width);

    fprintf(fid, ...
        "full_width = %d\n", ...
        info.full_width);

    fprintf(fid, ...
        "internal_width = %d\n", ...
        info.internal_width);

    fprintf(fid, ...
        "decimation_phase = %d\n", ...
        info.decimation_phase);

    fprintf(fid, "\n");


    % ============================================================
    % HOGENAUER PRUNING
    % ============================================================

    fprintf(fid, "[HOGENAUER PRUNING]\n");

    pruning_enabled = false;

    if isfield(cfg, "PRUNING_EN")
        pruning_enabled = cfg.PRUNING_EN;
    end

    fprintf(fid, ...
        "PRUNING_EN = %d\n", ...
        pruning_enabled);


    % ------------------------------------------------------------
    % Bj
    % ------------------------------------------------------------

    if isfield(info, "Bj")

        fprintf(fid, "Bj =");

        for k = 1:length(info.Bj)
            fprintf(fid, " %d", info.Bj(k));
        end

        fprintf(fid, "\n");

    end


    % ------------------------------------------------------------
    % AccumWidth
    % ------------------------------------------------------------

    if isfield(info, "accum_width")

        fprintf(fid, "AccumWidth =");

        for k = 1:length(info.accum_width)
            fprintf(fid, " %d", info.accum_width(k));
        end

        fprintf(fid, "\n");

    end


    % ------------------------------------------------------------
    % Ширина после CIC
    % ------------------------------------------------------------

    if isfield(info, "cic_output_width")

        fprintf(fid, ...
            "cic_output_width = %d\n", ...
            info.cic_output_width);

    end


    % ------------------------------------------------------------
    % Сколько LSB удалено внутри CIC
    % ------------------------------------------------------------

    if isfield(info, "cic_pruning_shift")

        fprintf(fid, ...
            "cic_pruning_shift = %d\n", ...
            info.cic_pruning_shift);

    end


    % ============================================================
    % Теоретический Hogenauer noise budget
    % ============================================================

    if pruning_enabled

        pruning_stats = ...
            cic_check_pruning_budget(cfg);


        fprintf(fid, "\n");

        fprintf(fid, ...
            "Fj =");

        for k = 1:length(pruning_stats.F)

            fprintf(fid, ...
                " %.12g", ...
                pruning_stats.F(k));

        end

        fprintf(fid, "\n");


        fprintf(fid, ...
            "stage_variance =");

        for k = 1:length(pruning_stats.stage_variance)

            fprintf(fid, ...
                " %.12g", ...
                pruning_stats.stage_variance(k));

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
            "budget_pass = %d\n", ...
            pruning_stats.pass);

    end

    fprintf(fid, "\n");


    % ============================================================
    % PRE_NORM
    % ============================================================

    fprintf(fid, "[PRE_NORM]\n");

    fprintf(fid, ...
        "PRE_NORM_WIDTH_cfg = %d\n", ...
        cfg.PRE_NORM_WIDTH);


    if isfield(info, "pre_norm_width")

        fprintf(fid, ...
            "pre_norm_width = %d\n", ...
            info.pre_norm_width);

    end


    if isfield(info, "pre_norm_shift")

        fprintf(fid, ...
            "pre_norm_shift = %d\n", ...
            info.pre_norm_shift);

    end


    if isfield(info, "total_scale_shift")

        fprintf(fid, ...
            "total_scale_shift = %d\n", ...
            info.total_scale_shift);

    end

    fprintf(fid, "\n");


    % ============================================================
    % NORMALIZATION
    % ============================================================

    fprintf(fid, "[NORMALIZATION]\n");

    fprintf(fid, ...
        "NORMALIZE = %d\n", ...
        cfg.NORMALIZE);


    if isfield(info, "norm_gain")

        fprintf(fid, ...
            "norm_gain = %.12g\n", ...
            info.norm_gain);

    end


    if isfield(info, "NORM_FRAC_BITS")
        fprintf(fid, "NORM_FRAC_BITS = %d\n", info.NORM_FRAC_BITS);
        fprintf(fid, "NORM_CSD_TERM_COUNT = %d\n", info.NORM_CSD_TERM_COUNT);
        fprintf(fid, "NORM_CSD_SHIFT =");
        fprintf(fid, " %d", info.NORM_CSD_SHIFT);
        fprintf(fid, "\nNORM_CSD_NEGATIVE =");
        fprintf(fid, " %d", info.NORM_CSD_NEGATIVE);
        fprintf(fid, "\n");
    end

    if isfield(info, "effective_width")

        fprintf(fid, ...
            "effective_width = %d\n", ...
            info.effective_width);

    end

    fprintf(fid, "\n");


    % ============================================================
    % FIR COMPENSATION
    % ============================================================

    fprintf(fid, "[FIR COMPENSATION]\n");

    fprintf(fid, ...
        "COMP_AFR = %d\n", ...
        cfg.COMP_AFR);


    fprintf(fid, ...
        "COMP_L = %d\n", ...
        cfg.COMP_L);


    fprintf(fid, ...
        "COMP_COEFF_FRAC_BITS = %d\n", ...
        cfg.COMP_COEFF_FRAC_BITS);


    fprintf(fid, ...
        "COMP_GROWTH_W = %d\n", ...
        cfg.COMP_GROWTH_W);


    fprintf(fid, "COMP_COEFF_Q =");

    for k = 1:length(cfg.COMP_COEFF_Q)

        fprintf(fid, ...
            " %d", ...
            cfg.COMP_COEFF_Q(k));

    end

    fprintf(fid, "\n");


    if isfield(info, "comp_acc_width")

        fprintf(fid, ...
            "comp_acc_width = %d\n", ...
            info.comp_acc_width);

    end


    if isfield(info, "comp_width")

        fprintf(fid, ...
            "comp_width = %d\n", ...
            info.comp_width);

    end

    fprintf(fid, "\n");


    % ============================================================
    % OUTPUT
    % ============================================================

    fprintf(fid, "[OUTPUT]\n");


    if isfield(info, "output_width")

        fprintf(fid, ...
            "output_width = %d\n", ...
            info.output_width);

    end


    % ============================================================
    % Закрытие файла
    % ============================================================

    clear cleanup;

end