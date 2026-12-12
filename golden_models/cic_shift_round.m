function y = cic_shift_round(x, shift, round_mode)
% CIC_SHIFT_ROUND Арифметический сдвиг с режимом округления RTL
    divisor = 2^shift;
    switch string(round_mode)
        case "trunc"
            y = floor(x / divisor);
        case "ceil"
            y = ceil(x / divisor);
        case "fix"
            y = fix(x / divisor);
        otherwise
            error("Неизвестный режим округления: %s", round_mode);
    end
end
