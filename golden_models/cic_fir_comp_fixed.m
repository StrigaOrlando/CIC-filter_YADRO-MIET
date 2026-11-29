function [y, info] = cic_fir_comp_fixed(x, in_width, cfg)
% CIC_FIR_COMP_FIXED
% Bit-exact модель безумножительного симметричного FIR-компенсатора.

    L = cfg.COMP_L;
    coeff_q = cfg.COMP_COEFF_Q;
    frac_bits = cfg.COMP_COEFF_FRAC_BITS;

    half_taps = (L - 1) / 2;
    n_terms = half_taps + 1;

    sym_width = in_width + 1;

    abs_coeff = abs(coeff_q(1:n_terms));
    max_coeff = max(abs_coeff);

    if max_coeff <= 1
        max_coeff_shift = 0;
    else
        max_coeff_shift = ceil(log2(max_coeff));
    end

    acc_width = ...
        sym_width + ...
        max_coeff_shift + ...
        ceil(log2(n_terms)) + 1;

    delay_line = zeros(L - 1, 1);
    y = zeros(size(x));

    for n = 1:length(x)

        fir_window = zeros(L, 1);
        fir_window(1) = x(n);

        if L > 1
            fir_window(2:end) = delay_line;
        end

        sym_data = zeros(n_terms, 1);

        % Центральный отсчёт
        sym_data(1) = ...
            cic_wrap_signed(fir_window(half_taps + 1), sym_width);

        % Симметричные пары
        for k = 1:half_taps

            a = fir_window(half_taps + 1 - k);
            b = fir_window(half_taps + 1 + k);

            sym_data(k + 1) = ...
                cic_wrap_signed(a + b, sym_width);

        end

        acc = 0;

        for k = 1:n_terms

            coeff = coeff_q(k);

            if coeff == 0

                term = 0;

            else

                shift = round(log2(abs(coeff)));

                term = sym_data(k) * 2^shift;

                if coeff < 0
                    term = -term;
                end

            end

            term = cic_wrap_signed(term, acc_width);
            acc = cic_wrap_signed(acc + term, acc_width);

        end

        % Арифметический сдвиг вправо
        scaled = floor(acc / 2^frac_bits);

        y(n) = cic_wrap_signed( ...
            scaled, ...
            in_width + cfg.COMP_GROWTH_W);

        % Обновление линии задержки
        if L > 1
            delay_line = [x(n); delay_line(1:end-1)];
        end

    end

    info.acc_width = acc_width;
    info.output_width = in_width + cfg.COMP_GROWTH_W;

end