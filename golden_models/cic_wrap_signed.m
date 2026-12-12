function y = cic_wrap_signed(x, width)
% CIC_WRAP_SIGNED Приведение чисел к знаковому диапазону width бит.
%
% Моделирует поведение дополнительного кода при переполнении:
% если значение выходит за диапазон, оно возвращается в диапазон
% по правилу wrap-around.
%
% Диапазон:
%   -2^(width-1) ... 2^(width-1)-1

    validateattributes(width, {'numeric'}, {'scalar','integer','positive','<=',53});
    x = round(double(x));
    assert(all(isfinite(x(:)) & abs(x(:)) <= flintmax), ...
        "Промежуточное значение превышает точность double");
    modulus = 2^width;
    y = x - floor(x / modulus) * modulus;
    negative = y >= modulus / 2;
    y(negative) = y(negative) - modulus;
end
