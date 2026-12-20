function [y, info] = cic_fir_mcm_fixed(x, in_width, cfg, tid)
% CIC_FIR_MCM_FIXED Модель Multiplierless_FIR_Filter по графу из пакета
    input_frac_bits = cfg.FIR_INPUT_FRAC_BITS;
    effective_width = in_width - input_frac_bits;
    node_width = cfg.FIR_MAX_WIDTH + max(in_width - cfg.OUT_WIDTH, 0) + 1;
    out_width = effective_width + max(cfg.FIR_OUT_WIDTH - cfg.OUT_WIDTH, 0) + 1;
    scale_shift = cfg.FIR_OUT_SHIFT + input_frac_bits;

    assert(node_width <= 53 && out_width <= 53, ...
        "Разрядность КИХ MCM превышает точность double");

    n_taps = cfg.FIR_NUM_COEF;
    n_stages = cfg.FIR_NUM_STAGES;
    n_calc = cfg.FIR_NUM_CALC;
    n_slots = n_stages * n_calc;
    tap_nodes = ones(1, n_taps);

    for stage = 1:n_stages
        for col = 1:n_calc
            tap = cfg.FIR_TARG_COEF(stage, col);
            if tap ~= 0
                tap_nodes(tap) = (stage - 1) * n_calc + col + 2;
            end
        end
    end

    delay_line = zeros(n_taps - 1, cfg.NUM_CHANNELS);
    before_resize = zeros(size(x));

    for sample = 1:numel(x)
        % Адреса RTL 0 и 1 — ноль и входной отсчёт
        nodes = zeros(1, n_slots + 2);
        nodes(2) = cic_wrap_signed(x(sample), in_width);

        for stage = 1:n_stages
            for col = 1:n_calc
                slot = (stage - 1) * n_calc + col;
                addresses = cfg.FIR_PRE_COEF_ADD(:, stage, col);
                shifts = cfg.FIR_PRE_COEF_SHIFT(:, stage, col);

                a = sign(addresses(1)) * shift_node( ...
                    nodes(abs(addresses(1)) + 1), shifts(1), node_width);
                b = sign(addresses(2)) * shift_node( ...
                    nodes(abs(addresses(2)) + 1), shifts(2), node_width);

                sum_ab = cic_wrap_signed(a + b, node_width);
                nodes(slot + 2) = shift_node(sum_ab, cfg.FIR_OSHIFT(stage, col), node_width);
            end
        end

        products = nodes(tap_nodes).';
        channel = tid(sample) + 1;
        raw = products(1);
        if n_taps > 1
            raw = cic_wrap_signed(delay_line(1, channel) + raw, node_width);
            delay_line(:, channel) = cic_wrap_signed( ...
                [delay_line(2:end, channel); 0] + products(2:end), node_width);
        end

        before_resize(sample) = cic_shift_round(raw, scale_shift, cfg.ROUND_MODE);
    end

    y = cic_wrap_signed(before_resize, out_width);
    info.acc_width = node_width;
    info.output_width = out_width;
    info.before_resize = before_resize;
end

function y = shift_node(x, shift, width)
    if shift < 0
        y = floor(x / 2^(-shift));
    elseif shift >= width
        y = 0;
    else
        % Сохраняем только биты, которые останутся после сдвига влево
        y = cic_wrap_signed(mod(x, 2^(width - shift)) * 2^shift, width);
    end
end
