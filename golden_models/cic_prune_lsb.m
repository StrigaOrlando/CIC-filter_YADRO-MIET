function y = cic_prune_lsb(x, in_width, out_width)
% CIC_PRUNE_LSB
% Уменьшение разрядности за счёт удаления младших битов.
%
% Например:
%   in_width  = 21
%   out_width = 18
%
% означает удаление 3 младших бит.
%
% Используется арифметический сдвиг вправо.

    shift = in_width - out_width;

    if shift <= 0
        y = cic_wrap_signed(x, out_width);
        return;
    end

    % Арифметический сдвиг вправо:
    % для отрицательных значений соответствует floor.
    y = floor(x / 2^shift);

    y = cic_wrap_signed(y, out_width);

end