function tid = cic_validate_tids(tid, num_samples, num_channels)
% CIC_VALIDATE_TIDS Проверка идентификаторов принятых отсчётов
    if isempty(tid) && num_channels == 1
        tid = zeros(num_samples, 1);
    end
    assert(isnumeric(tid) && isreal(tid) && (isvector(tid) || isempty(tid)), ...
        "TID должен быть числовым вектором");
    tid = double(tid(:));
    assert(numel(tid) == num_samples, "Для каждого входного отсчёта требуется один TID");
    assert(all(isfinite(tid) & tid == fix(tid) & tid >= 0 & tid < num_channels), ...
        "TID должен быть целым числом от 0 до NUM_CHANNELS-1");
end
