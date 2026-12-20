function samples = read_sample_file(filename, num_columns)
% READ_SAMPLE_FILE Строгое чтение целочисленных строк с известным числом полей
    fid = fopen(filename, 'r');
    assert(fid >= 0, "Не удалось открыть файл: %s", filename);
    cleanup = onCleanup(@() fclose(fid));
    samples = zeros(0, num_columns);
    line_number = 0;
    while true
        line = fgetl(fid);
        if ~ischar(line)
            break;
        end
        line_number = line_number + 1;
        if isempty(strtrim(line))
            continue;
        end
        tokens = regexp(strtrim(line), '\s+', 'split');
        values = str2double(tokens);
        assert(numel(values) == num_columns && all(isfinite(values) & values == fix(values)), ...
            "Некорректная строка %d в %s", line_number, filename);
        samples(end+1, :) = values;
    end
end
