clear; clc;

case_dir = "rtl_test_case_multichannel";
cfg = cic_read_package(fullfile(case_dir, "CIC-parameters.sv"));
expected = read_sample_file(fullfile(case_dir, "expected_output.txt"), 2);
rtl_out = read_sample_file(fullfile(case_dir, "rtl_output.txt"), 2);

result = compare_multichannel_vectors(expected, rtl_out, cfg.NUM_CHANNELS);
for c = 1:cfg.NUM_CHANNELS
    stats = result.channels{c};
    fprintf("TID=%d: expected=%d RTL=%d compared=%d mismatches=%d\n", ...
        c-1, stats.expected_len, stats.rtl_len, stats.compare_len, stats.num_mismatches);
    if stats.num_mismatches > 0
        fprintf("  Первая ошибка: индекс=%d expected=%d RTL=%d\n", ...
            stats.first_mismatch_index, stats.first_expected_value, stats.first_rtl_value);
    end
end
fprintf("Всего: compared=%d mismatches=%d missing=%d extra=%d\n", ...
    result.compare_len, result.num_mismatches, result.missing_samples, result.extra_samples);
assert(result.full_match, "Многоканальный RTL не совпал с golden model");
fprintf("OK: совпадение по всем TID\n");
