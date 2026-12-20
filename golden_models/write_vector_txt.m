function write_vector_txt(filename, v)
% WRITE_VECTOR_TXT Запись целочисленного вектора в текстовый файл.
%
% Формат файла:
%   одно число в одной строке.
%
% Такой формат удобно читать в testbench через fscanf.

    write_sample_file(filename, v(:));
end
