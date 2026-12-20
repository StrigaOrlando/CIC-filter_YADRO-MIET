function [y, info] = cic_fir_comp_fixed(x, in_width, cfg, tid)
% CIC_FIR_COMP_FIXED
% Bit-exact модель безумножительного симметричного FIR-компенсатора.

    if ~isfield(cfg, "NUM_CHANNELS")
        cfg.NUM_CHANNELS = 1;
    end
    if nargin < 4
        tid = [];
    end
    tid = cic_validate_tids(tid, numel(x), cfg.NUM_CHANNELS);
    L = cfg.COMP_L;
    coeff_q = cfg.COMP_COEFF_Q;
    frac_bits = cfg.COMP_COEFF_FRAC_BITS;
    input_frac_bits = 0;
    if isfield(cfg, "FIR_INPUT_FRAC_BITS")
        input_frac_bits = cfg.FIR_INPUT_FRAC_BITS;
    end
    scale_shift = frac_bits + input_frac_bits;
    out_width = in_width - input_frac_bits + cfg.COMP_GROWTH_W;
    use_residue = scale_shift > 0;
    residue = zeros(cfg.NUM_CHANNELS, 1);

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

    assert(acc_width <= 53 && out_width <= 53, ...
        "Разрядность КИХ превышает точную целочисленную арифметику double (53 бита)");
    if use_residue
        assert(max(acc_width + 1, scale_shift + 2) <= 53, ...
            "Разрядность КИХ с переносом остатка превышает точность double");
    end
    delay_line = zeros(L - 1, cfg.NUM_CHANNELS);
    y = zeros(size(x));
    before_resize = zeros(size(x));

    for n = 1:length(x)

        channel = tid(n) + 1;
        fir_window = zeros(L, 1);
        fir_window(1) = x(n);

        if L > 1
            fir_window(2:end) = delay_line(:, channel);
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

        % Снятие масштаба коэффициентов с округлением по ROUND_MODE
        adjusted = acc;
        if use_residue
            adjusted = adjusted + residue(channel);
        end
        scaled = cic_shift_round(adjusted, scale_shift, cfg.ROUND_MODE);
        if use_residue
            residue(channel) = adjusted - scaled * 2^scale_shift;
        end
        before_resize(n) = scaled;
        y(n) = cic_wrap_signed(scaled, out_width);

        % Обновление линии задержки
        if L > 1
            delay_line(:, channel) = [x(n); delay_line(1:end-1, channel)];
        end

    end

    info.acc_width = acc_width;
    info.output_width = out_width;
    info.before_resize = before_resize;

end