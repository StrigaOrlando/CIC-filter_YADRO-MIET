function write_sample_file(filename, samples)
% WRITE_SAMPLE_FILE Запись целых отсчётов: data или TID data
    fid = fopen(filename, 'w');
    assert(fid >= 0, "Не удалось открыть файл: %s", filename);
    cleanup = onCleanup(@() fclose(fid));
    if size(samples, 2) == 1
        fprintf(fid, '%d\n', samples.');
    elseif size(samples, 2) == 2
        fprintf(fid, '%d %d\n', samples.');
    else
        error("Ожидается один или два столбца");
    end
end
