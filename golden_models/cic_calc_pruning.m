function [Bj, accum_width, info] = cic_calc_pruning(cfg)
% CIC_CALC_PRUNING
% Расчёт параметров Hogenauer pruning для CIC-фильтра.
%
% Алгоритм повторяет расчёт из:
%   materials/gen_package_file.py
%
% Вход:
%   cfg.N
%   cfg.R
%   cfg.M
%   cfg.IN_WIDTH
%   cfg.OUT_WIDTH
%
% Выход:
%   Bj          - количество отброшенных младших бит
%                 относительно полной разрядности
%
%   accum_width - оставшаяся разрядность на каждой стадии
%
%   info        - дополнительные расчётные параметры
%
% Количество стадий:
%   2*N + 1
%
% Нумерация:
%   1 ... N       - интеграторы
%   N+1 ... 2*N   - comb-секции
%   2*N+1         - конечный выход


    N = cfg.N;
    R = cfg.R;
    M = cfg.M;

    Bin = cfg.IN_WIDTH;
    Bout = cfg.OUT_WIDTH;


    % ============================================================
    % Основные параметры CIC
    % ============================================================

    gain = (R * M)^N;

    bits_growth = ceil(log2(gain));

    full_width = Bin + bits_growth;

    trunc_bits = full_width - Bout;

    % Если OUT_WIDTH больше полной ширины,
    % фактического выходного усечения нет.
    if trunc_bits < 0
        trunc_bits = 0;
    end


    % ============================================================
    % Fj для всех стадий
    % ============================================================

    num_stages = 2 * N + 1;

    F = zeros(1, num_stages);


    % ============================================================
    % 1. Интеграторы j = 1 ... N-1
    % ============================================================

    for j = N-1:-1:1

        h_length = (R * M - 1) * N + j;

        h = zeros(1, h_length);

        for k = 0:h_length-1

            s = 0;

            for L = 0:floor(k / (R * M))

                term = ...
                    (-1)^L * ...
                    nchoosek(N, L) * ...
                    nchoosek( ...
                        N - j + k - R*M*L, ...
                        k - R*M*L);

                s = s + term;

            end

            h(k + 1) = s;

        end

        F(j) = sqrt(sum(h.^2));

    end


    % ============================================================
    % 2. Последний интегратор j = N
    % ============================================================

    % sqrt(C(2*(N-1), N-1))
    F_many_combs = sqrt( ...
        nchoosek(2 * (N - 1), N - 1));

    F(N) = F_many_combs * sqrt(R * M);


    % ============================================================
    % 3. Comb-секции j = N+1 ... 2N
    % ============================================================

    for j = 2*N:-1:N+1

        comb_index = 2*N - j + 1;

        F(j) = sqrt( ...
            nchoosek(2 * comb_index, comb_index));

    end


    % ============================================================
    % 4. Финальная стадия
    % ============================================================

    F(2*N + 1) = 1;


    % ============================================================
    % Расчёт Bj
    % ============================================================

    minus_log2_F = -log2(F);

    % Разрешённая дисперсия ошибки выходного усечения
    trunc_noise_variance = ...
        (2^trunc_bits)^2 / 12;

    trunc_noise_std = ...
        sqrt(trunc_noise_variance);

    % Расчёт повторяет gen_package_file.py
    log2_noise_std = log2(trunc_noise_std);
    half_log_6_over_N = 0.5 * log2(6 / N);
    Bj = max(0, floor(minus_log2_F(1:2*N) + log2_noise_std + half_log_6_over_N));
    Bj(end+1) = trunc_bits;
    Bj(1) = 0;
    accum_width = full_width - Bj;
    accum_width(end) = Bout;

    % При сравнении с готовым package фактические Bj имеют приоритет
    if isfield(cfg, "Bj") && ~isempty(cfg.Bj)
        validateattributes(cfg.Bj, {'numeric'}, ...
            {'vector','real','finite','integer','nonnegative','numel',num_stages});
        Bj = double(cfg.Bj(:).');
        accum_width = full_width - Bj;
        accum_width(end) = Bout;
    end
    assert(all(accum_width(1:2*N) >= 1), "Ширина внутренней стадии должна быть положительной");

    if isfield(cfg, "ACCUM_WIDTH") && ~isempty(cfg.ACCUM_WIDTH)
        assert(isequal(double(cfg.ACCUM_WIDTH(:).'), accum_width), ...
            "AccumWidth в package не соответствует FULL_WIDTH и Bj");
    end

    % ============================================================
    % Дополнительная информация
    % ============================================================

    info.gain = gain;
    info.bits_growth = bits_growth;
    info.full_width = full_width;
    info.trunc_bits = trunc_bits;

    info.num_stages = num_stages;

    info.F = F;
    info.minus_log2_F = minus_log2_F;

end