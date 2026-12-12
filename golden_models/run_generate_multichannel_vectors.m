clear; clc;

% Вход и выход имеют формат: TID signed_data (по одной паре на строку)
% Для RTL-сравнения можно задать путь к конкретному package
package_file = "../RTL/modules/CIC-parameters.sv";
out_dir = "rtl_test_case_multichannel";
if ~exist(out_dir, 'dir')
    mkdir(out_dir);
end
copyfile(package_file, fullfile(out_dir, "CIC-parameters.sv"));
cfg = cic_read_package(fullfile(out_dir, "CIC-parameters.sv"));

% Разные длины и сигналы каналов, в том числе разные фазы децимации
rng(1, 'twister');
num_samples = 128 * cfg.NUM_CHANNELS + 3;
tid = mod(randperm(num_samples).'-1, cfg.NUM_CHANNELS);
x = randi([-2^(cfg.IN_WIDTH-1), 2^(cfg.IN_WIDTH-1)-1], num_samples, 1);
[y, info, tid_out] = cic_golden_fixed(x, cfg, tid);

write_sample_file(fullfile(out_dir, "input.txt"), [tid, x]);
write_sample_file(fullfile(out_dir, "expected_output.txt"), [tid_out, y]);
write_info_txt(fullfile(out_dir, "info.txt"), cfg, info, ...
    "rtl_multichannel_case", numel(x), numel(y));
fprintf("Сохранены %d входных и %d выходных отсчётов в %s\n", numel(x), numel(y), out_dir);
