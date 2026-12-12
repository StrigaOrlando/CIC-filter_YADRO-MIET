function result = compare_multichannel_vectors(expected, rtl_out, num_channels)
% COMPARE_MULTICHANNEL_VECTORS Побитовая сверка по TID
% Формат expected и rtl_out: две колонки [TID, signed data]
% Порядок между каналами может отличаться из-за арбитража
    validateattributes(num_channels, {'numeric'}, {'scalar','integer','positive'});
    assert(size(expected, 2) == 2 && size(rtl_out, 2) == 2, ...
        "Ожидаются два столбца: TID и signed data");
    cic_validate_tids(expected(:,1), size(expected,1), num_channels);
    cic_validate_tids(rtl_out(:,1), size(rtl_out,1), num_channels);
    assert(all(isfinite(expected(:,2)) & expected(:,2) == fix(expected(:,2))) && ...
        all(isfinite(rtl_out(:,2)) & rtl_out(:,2) == fix(rtl_out(:,2))), ...
        "Отсчёты должны быть конечными целыми числами");

    result.expected_len = size(expected, 1);
    result.rtl_len = size(rtl_out, 1);
    result.compare_len = 0;
    result.num_mismatches = 0;
    result.missing_samples = 0;
    result.extra_samples = 0;
    result.full_match = true;
    result.channels = cell(num_channels, 1);

    for c = 1:num_channels
        ref = expected(expected(:,1) == c-1, 2);
        actual = rtl_out(rtl_out(:,1) == c-1, 2);
        stats = compare_vectors(ref, actual);
        result.channels{c} = stats;
        result.compare_len = result.compare_len + stats.compare_len;
        result.num_mismatches = result.num_mismatches + stats.num_mismatches;
        result.missing_samples = result.missing_samples + max(0, stats.expected_len - stats.rtl_len);
        result.extra_samples = result.extra_samples + max(0, stats.rtl_len - stats.expected_len);
        result.full_match = result.full_match && stats.full_match;
    end
end
