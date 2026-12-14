function [hCOE, shift, info] = calc_cic_fir_coef(varargin)
%CALC_CIC_FIR_COEF Design and quantize a CIC compensation FIR.
%   [hCOE, shift] = calc_cic_fir_coef() returns a row vector of
%   signed integer-valued taps (stored as doubles) and a common shift.
%   The quantized taps in real units are hCOE ./ 2^shift.
%   Positional order: showPlot, R, N, M, NFIR, Bc, Fo, useKaiser, beta,
%                     showCoefficients.
%   Defaults:         false, 8, 6, 1, 16, 16, [], false, 8, true.
%   Any parameter can also be supplied by name after the positional inputs.
%   Examples: calc_cic_fir_coef(true, Fo=0.25, M=2)
%             calc_cic_fir_coef(showPlot=true, Bc=18)
%   Set showPlot to true to plot the full and zoomed responses.
%   The taps are printed 16 per line in the Command Window by default.
%   Set showCoefficients to false to suppress this display.
%   R and N are the CIC decimation factor and number of stages. M is the
%   differential delay of each comb stage in samples after decimation.
%   NFIR is the FIR length (order + 1), Bc is the signed tap width, and Fo
%   is the design cutoff in cycles per FIR sample. A numeric Fo must lie
%   between zero and min(0.5, 1/M). Omit Fo or pass [] for automatic tuning.
%   [hCOE, shift, info] also returns the chosen Fo, Fpass (within +/-0.5 dB
%   from DC), Fstop, and StopbandPeakDb for the quantized cascade. Fpass
%   and Fstop are in cycles per FIR sample. From the first stopband entry
%   at Fstop through the CIC input Nyquist frequency, the response must
%   remain at least 60 dB below DC on the evaluation grid. The function
%   errors if no tested design meets this requirement.
%   Set useKaiser to true to multiply the compensator taps by the taps
%   of an auxiliary Kaiser-windowed lowpass filter. beta controls the
%   shape of that window. FIR design requires Signal Processing Toolbox.

    names = {'showPlot', 'R', 'N', 'M', 'NFIR', 'Bc', 'Fo', 'useKaiser', 'beta', 'showCoefficients'};
    values = {false, 8, 6, 1, 16, 16, [], false, 8, true};

    firstName = find(cellfun(@(arg) ischar(arg) || isstring(arg), varargin), 1);
    if isempty(firstName)
        firstName = numel(varargin) + 1;
    end

    positionalCount = firstName - 1;
    if positionalCount > numel(values)
        error('calc_cic_fir_coef:TooManyPositionalInputs', ...
            'At most %d positional arguments are allowed.', numel(values));
    end
    values(1:positionalCount) = varargin(1:positionalCount);
    supplied = false(size(values));
    supplied(1:positionalCount) = true;

    for k = firstName:2:numel(varargin)
        name = varargin{k};
        if ~((ischar(name) && isrow(name)) || (isstring(name) && isscalar(name) && ~ismissing(name)))
            error('calc_cic_fir_coef:InvalidParameterName', ...
                'Expected a parameter name at input %d. Place positional arguments first.', k);
        end
        index = find(strcmpi(name, names), 1);
        if isempty(index)
            error('calc_cic_fir_coef:UnknownParameter', 'Unknown parameter "%s".', char(name));
        end
        if k == numel(varargin)
            error('calc_cic_fir_coef:MissingParameterValue', 'Supply a value for "%s".', names{index});
        end
        if supplied(index)
            error('calc_cic_fir_coef:DuplicateParameter', 'Supply "%s" only once.', names{index});
        end
        values{index} = varargin{k+1};
        supplied(index) = true;
    end

    [hCOE, shift, info] = designFilter(values{:});
end

function [hCOE, shift, info] = designFilter(showPlot, R, N, M, NFIR, Bc, Fo, useKaiser, beta, showCoefficients)
    arguments
        showPlot (1,1) logical
        R (1,1) double {mustBeInteger, mustBePositive}
        N (1,1) double {mustBeInteger, mustBePositive}
        M (1,1) double {mustBeInteger, mustBePositive}
        NFIR (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(NFIR, 2)}
        Bc (1,1) double {mustBeInteger, mustBeGreaterThanOrEqual(Bc, 2), mustBeLessThanOrEqual(Bc, 54)}
        Fo double {mustBeReal}
        useKaiser (1,1) logical
        beta (1,1) double {mustBeFinite, mustBeNonnegative}
        showCoefficients (1,1) logical
    end

    nfft = 2^16;
    shift = Bc - 1;
    scale = 2^shift;
    stopbandDb = -60;
    cascadeOrder = R*(NFIR - 1) + N*(R*M - 1);
    responseLength = max(nfft, 2^nextpow2(32*(cascadeOrder + 1)));
    bins = 0:responseLength/2;
    f = bins / responseLength;
    firBins = mod(R*bins, responseLength) + 1;
    cicMagnitude = cicResponse(f, R, N, M);

    if isempty(Fo)
        candidateCount = 80;
        upperCutoff = min(0.5, 1/M);
        candidates = upperCutoff * (1:candidateCount) / (candidateCount + 1);
    else
        validateattributes(Fo, {'double'}, {'scalar', '>', 0, '<', 0.5}, 'calc_cic_fir_coef', 'Fo');
        if Fo >= 1/M
            error('calc_cic_fir_coef:CutoffAtOrAboveCICNull', ...
                'Fo must be below 1/M (%.6g cycles per FIR sample) to stay below the first CIC null.', 1/M);
        end
        candidates = Fo;
    end

    [hCOE, info] = selectDesign(candidates, R, N, M, NFIR, scale, useKaiser, beta, nfft, ...
        f, firBins, cicMagnitude, stopbandDb);

    if showCoefficients
        coefficientsPerLine = 16;
        for first = 1:coefficientsPerLine:numel(hCOE)
            last = min(first + coefficientsPerLine - 1, numel(hCOE));
            fprintf('%s\n', strtrim(sprintf(' %.0f', hCOE(first:last))));
        end
    end

    if showPlot
        firMagnitude = responseOnInputGrid(hCOE, firBins);
        plotResponses(f, cicMagnitude, firMagnitude, info, R, M, Bc, NFIR, stopbandDb);
    end
end

function [hCOE, info] = selectDesign(candidates, R, N, M, NFIR, scale, useKaiser, beta, nfft, ...
        f, firBins, cicMagnitude, stopbandDb)
    windows = {hamming(NFIR), hann(NFIR), blackman(NFIR), ...
        kaiser(NFIR, 4), kaiser(NFIR, 6), kaiser(NFIR, 8)};
    bestScore = -Inf;
    bestPass = -Inf;
    for candidate = candidates
        for w = 1:numel(windows)
            taps = quantizedTaps(candidate, R, N, M, NFIR, scale, useKaiser, beta, nfft, windows{w});
            cascade = responseOnInputGrid(taps, firBins) .* cicMagnitude;
            [passBin, stopBin, peakDb] = cascadeBandEdges(cascade, stopbandDb);
            if isnan(stopBin) || passBin <= 1
                continue;
            end

            passEdge = R*f(passBin);
            stopEdge = R*f(stopBin);
            score = passEdge / stopEdge;
            if score > bestScore || (score == bestScore && passEdge > bestPass)
                bestScore = score;
                bestPass = passEdge;
                hCOE = taps;
                info = struct('Fo', candidate, 'Fpass', passEdge, 'Fstop', stopEdge, ...
                    'TransitionWidth', stopEdge - passEdge, 'StopbandPeakDb', peakDb);
            end
        end
    end
    if bestScore == -Inf
        error('calc_cic_fir_coef:StopbandMaskNotMet', ...
            ['No tested design meets the %.0f dB stopband mask without a transition rebound. ' ...
             'Try a larger NFIR or Bc, or omit Fo to search for a suitable cutoff.'], stopbandDb);
    end
end

function hCOE = quantizedTaps(Fo, R, N, M, NFIR, scale, useKaiser, beta, nfft, window)
    step = 1/nfft;
    fp = 0:step:Fo;
    fs = (Fo + step):step:0.5;
    if isempty(fs)
        fs = 0.5;
    else
        fs(end) = 0.5;
    end

    % Invert the CIC magnitude in the FIR passband. Its DC gain is 1.
    Mp = ones(size(fp));
    Mp(2:end) = abs((R*M)*sin(pi*fp(2:end)/R) ./ sin(pi*M*fp(2:end))).^N;
    gridSize = max(512, 2^nextpow2(ceil(NFIR/2)));
    hFIR = fir2(NFIR - 1, 2*[fp fs], [Mp zeros(size(fs))], gridSize, 25, window);
    peak = max(abs(hFIR));
    if ~isfinite(peak) || peak == 0
        hCOE = zeros(1, NFIR);
        return;
    end
    hFIR = hFIR / peak;

    if useKaiser
        hWeight = fir1(NFIR - 1, Fo/R, 'low', kaiser(NFIR, beta));
        hFIR = hFIR .* hWeight;
    end

    hCOE = min(max(round(hFIR * scale), -scale), scale - 1);
end

function magnitude = responseOnInputGrid(hCOE, firBins)
    spectrum = fft(hCOE, 2*(numel(firBins) - 1));
    magnitude = abs(spectrum(firBins));
end

function [passBin, stopBin, peakDb] = cascadeBandEdges(cascade, stopbandDb)
    passBin = NaN;
    stopBin = NaN;
    peakDb = NaN;
    if cascade(1) == 0 || any(~isfinite(cascade))
        return;
    end
    cascade = cascade / cascade(1);
    ripple = 10^(0.5/20);
    stopLimit = 10^(stopbandDb/20);
    firstStop = find(cascade <= stopLimit, 1);
    if isempty(firstStop) || firstStop == numel(cascade) || any(cascade(firstStop:end) > stopLimit)
        return;
    end
    stopband = cascade(firstStop:end);
    slope = diff(stopband);
    peaks = find(slope(1:end-1) >= 0 & slope(2:end) <= 0) + 1;
    % Leave a small margin for sidelobe maxima between grid points.
    if any(stopband(peaks) > stopLimit*10^(-0.1/20))
        return;
    end

    passBin = find(cascade < 1/ripple | cascade > ripple, 1) - 1;
    transition = cascade(passBin:firstStop);
    % Do not let a sidelobe count as part of a monotonic transition.
    if any(transition > ripple*cummin(transition))
        return;
    end
    stopBin = firstStop;
    peakDb = 20*log10(max(stopband));
end

function magnitude = cicResponse(f, R, N, M)
    magnitude = ones(size(f));
    cicLength = R*M;
    magnitude(2:end) = abs(sin(pi*cicLength*f(2:end)) ./ (cicLength*sin(pi*f(2:end)))).^N;
end

function plotResponses(f, cicMagnitude, firMagnitude, info, R, M, Bc, NFIR, stopbandDb)
    cicDb = normalizedDb(cicMagnitude);
    firDb = normalizedDb(firMagnitude);
    cascade = cicMagnitude .* firMagnitude;
    cascadeDb = 20*log10(cascade / cascade(1));
    cutoff = info.Fo/R;
    cicNyquist = 1/(2*R);
    firstCicNull = 1/(R*M);

    viewNames = {'CIC/FIR Frequency Response', 'CIC/FIR Frequency Response (Zoom)'};
    viewLimits = [0 0.5 -100 5; 0 cicNyquist -7 1];
    for view = 1:numel(viewNames)
        fig = figure('Name', viewNames{view}, 'NumberTitle', 'off');
        ax = axes('Parent', fig);
        hold(ax, 'on');
        pCIC = plot(ax, f, cicDb, 'b-.', 'LineWidth', 2);
        pFIR = plot(ax, f, firDb, '--', 'Color', [0 0.4 0], 'LineWidth', 2);
        pCascade = plot(ax, f, cascadeDb, 'r-', 'LineWidth', 2);
        xline(ax, cutoff, 'k--');
        if view == 1
            yline(ax, stopbandDb, 'r:', 'Stopband limit');
            xline(ax, info.Fstop/R, 'r:', 'Fstop');
            xline(ax, cicNyquist, 'k--');
            if firstCicNull <= 0.5 && firstCicNull ~= cicNyquist
                xline(ax, firstCicNull, 'k--');
            end
        end
        title(ax, {'CIC, Compensating FIR and Cascade', ...
            sprintf('FIR order = %d, Coefficient width = %d', NFIR - 1, Bc)});
        xlabel(ax, 'Normalized frequency (cycles per CIC input sample)');
        ylabel(ax, 'Magnitude (dB)');
        axis(ax, viewLimits(view, :));
        legend(ax, [pCIC pFIR pCascade], {'CIC', 'Compensating FIR', 'Cascade'}, ...
            'Location', 'northeast');
        grid(ax, 'on');
    end
end

function responseDb = normalizedDb(magnitude)
    peak = max(magnitude);
    if peak > 0
        magnitude = magnitude / peak;
    end
    responseDb = 20 * log10(magnitude);
end
