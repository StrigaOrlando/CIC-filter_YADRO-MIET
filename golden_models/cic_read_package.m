function cfg = cic_read_package(filename)
% CIC_READ_PACKAGE Загрузка параметров из CIC-parameters.sv
% Поддерживаются числовые константы и массивы, создаваемые gen_package_file.py
    source = fileread(filename);
    source = regexprep(source, '//[^\r\n]*', '');
    assert(~isempty(regexp(source, '\bpackage\s+cic_parameters_pkg\s*;', 'once')), ...
        "Не найден package cic_parameters_pkg");

    output_mode = get_parameter(source, 'OUTPUT_MODE');
    round_mode = get_parameter(source, 'ROUND_MODE');
    output_names = ["custom", "full"];
    round_names = ["trunc", "ceil", "fix"];
    assert(isscalar(output_mode) && ismember(output_mode, [0, 1]), "Некорректный OUTPUT_MODE");
    assert(isscalar(round_mode) && ismember(round_mode, [0, 1, 2]), "Некорректный ROUND_MODE");

    cfg = make_cfg(get_parameter(source, 'IN_WIDTH'), get_parameter(source, 'OUT_WIDTH'), ...
        get_parameter(source, 'R'), get_parameter(source, 'M'), get_parameter(source, 'N'), ...
        output_names(output_mode+1), round_names(round_mode+1), ...
        get_parameter(source, 'NORMALIZE'), get_parameter(source, 'NUM_CHANNELS'));

    fields = {'PRUNING_EN', 'PRE_NORM_WIDTH', 'COMP_AFR', 'COMP_L', ...
        'COMP_COEFF_FRAC_BITS', 'COMP_COEFF_Q', 'COMP_GROWTH_W', 'Bj', ...
        'NORM_FRAC_BITS', 'NORM_CSD_TERM_COUNT', 'NORM_CSD_SHIFT', 'NORM_CSD_NEGATIVE'};
    for k = 1:numel(fields)
        cfg.(fields{k}) = get_parameter(source, fields{k});
    end
    cfg.ACCUM_WIDTH = get_parameter(source, 'AccumWidth');
    cfg.PACKAGE_FILE = char(filename);
    cfg = cic_validate_cfg(cfg);

    assert(get_parameter(source, 'FULL_WIDTH') == cfg.IN_WIDTH + ceil(log2((cfg.R*cfg.M)^cfg.N)), ...
        "FULL_WIDTH в package не соответствует расчёту");
end

function value = get_parameter(source, name)
    pattern = ['\blocalparam\s+[^;\r\n]*?\b', name, ...
        '\s*(?:\[[^\]\r\n]+\]\s*)?=\s*([^;\r\n]+);'];
    matched = regexp(source, pattern, 'tokens');
    assert(numel(matched) == 1, "Ожидается одно определение параметра %s", name);
    expression = strtrim(matched{1}{1});
    array_token = regexp(expression, '^''\{(.*)\}$', 'tokens', 'once');
    if isempty(array_token)
        tokens = {expression};
    else
        tokens = strsplit(array_token{1}, ',');
    end
    value = zeros(1, numel(tokens));
    for k = 1:numel(tokens)
        token = strtrim(tokens{k});
        sized = regexp(token, '^\d+''([bd])([0-9]+)$', 'tokens', 'once');
        if ~isempty(sized)
            if strcmp(sized{1}, 'b')
                value(k) = bin2dec(sized{2});
            else
                value(k) = str2double(sized{2});
            end
        else
            value(k) = str2double(token);
        end
    end
    assert(all(isfinite(value) & value == fix(value)), "Параметр %s должен содержать целые константы", name);
end
