function [y, info] = cic_normalize_fixed(x, in_width, cfg, divisor)
% CIC_NORMALIZE_FIXED Безумножительная CSD-нормировка по cic_normalize.sv
% Если коэффициенты переданы в cfg, используются значения из RTL package
    if isfield(cfg, "NORM_FRAC_BITS")
        frac_bits = cfg.NORM_FRAC_BITS;
        shifts = cfg.NORM_CSD_SHIFT(:).';
        negative = logical(cfg.NORM_CSD_NEGATIVE(:).');
    else
        % Используем ту же функцию, что и генератор package
        original_path = path;
        cleanup = onCleanup(@() path(original_path));
        addpath(fullfile(fileparts(mfilename('fullpath')), '..', 'materials'), '-begin');
        c = csd_divider(divisor);
        frac_bits = c.fracBits;
        shifts = c.powers(:).' + frac_bits;
        negative = logical(c.signs(:).');
    end

    keep_frac = 0;
    if cfg.COMP_AFR
        keep_frac = min(2, frac_bits);
    end

    terms = numel(shifts);
    acc_width = max(in_width + max(shifts) + ceil(log2(terms)) + 2, ...
        frac_bits + cfg.IN_WIDTH + 2);

    % SUM_WIDTH в RTL вмещает все слагаемые и их сумму без переполнения
    % Проверяем верхнюю границу модуля суммы для точного double
    if isempty(x)
        scaled = zeros(size(x));
    else
        weights = 2.^shifts;
        bound = max(abs(x(:))) * sum(weights);
        assert(isfinite(bound) && bound <= flintmax, ...
            "CSD: накопление превосходит точную целочисленную арифметику double");
        acc = zeros(size(x));
        for k = 1:terms
            term = x * weights(k);
            if negative(k)
                term = -term;
            end
            acc = acc + term;
        end
        scaled = cic_shift_round(acc, frac_bits - keep_frac, "fix");
    end
    y = cic_wrap_signed(scaled, cfg.IN_WIDTH + keep_frac);
    info.keep_frac = keep_frac;
    info.NORM_FRAC_BITS = frac_bits;
    info.NORM_CSD_TERM_COUNT = terms;
    info.NORM_CSD_SHIFT = shifts;
    info.NORM_CSD_NEGATIVE = double(negative);
    info.acc_width = acc_width;
end
