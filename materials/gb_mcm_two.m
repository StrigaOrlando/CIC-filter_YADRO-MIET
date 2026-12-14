function [stages, outputs, info, nodes, maxWidth, WIDTH, MAX_WIDTH, O_WIDTH, ...
        NUM_COEF, STAGES, CALC, PRE_COEF_ADD, PRE_COEF_SHIFT, OSHIFT, TARG_COEF] = ...
        gb_mcm_two(coefficients, maxStates, inputWidth)
%GB_MCM_TWO Build a shared shift-add graph for a vector of FIR coefficients.
%   [STAGES, OUTPUTS, INFO] = GB_MCM_TWO([51 77 104 21]) searches by increasing
%   number of auxiliary nodes (Aksoy, Gunes and Flores, 2010, Sec. 3).
%   It minimizes additions/subtractions within the search bounds, with
%   fixed shifts free. The graph is scheduled as a pipeline with one
%   addition/subtraction per clock along each path. Stage 0 is the input.
%
%   Example:
%       [stages, outputs, info, nodes, maxWidth] = ...
%           gb_mcm_two([51 77 104 21], [], 16);
%       disp(stages)
%       disp(outputs)
%       writetable(stages, 'gb_stages.csv')

    coefficientAttributes = {'real', 'finite', 'integer', ...
        '>=', -flintmax, '<=', flintmax};
    if nargin < 2
        maxStates = 10000;
    elseif nargin == 2 && isscalar(coefficients)
        validateattributes(coefficients, {'numeric'}, coefficientAttributes, ...
            mfilename, 'coefficient1');
        validateattributes(maxStates, {'numeric'}, ...
            [coefficientAttributes, {'scalar'}], mfilename, 'coefficient2');
        coefficients = [double(coefficients), double(maxStates)];
        maxStates = 10000;
    elseif nargin == 3 && isempty(maxStates)
        maxStates = 10000;
    end
    validateattributes(coefficients, {'numeric'}, ...
        [coefficientAttributes, {'vector', 'nonempty'}], mfilename, 'coefficients');
    validateattributes(maxStates, {'numeric'}, ...
        {'real', 'finite', 'integer', 'scalar', 'nonnegative', '<=', flintmax}, ...
        mfilename, 'maxStates');
    if nargin == 3
        validateattributes(inputWidth, {'numeric'}, ...
            {'real', 'finite', 'integer', 'scalar', 'positive', '<=', double(intmax('int32'))}, ...
            mfilename, 'inputWidth');
    end

    coefficients = full(double(coefficients(:)));
    coefficientCount = numel(coefficients);
    maxStates = double(maxStates);
    base = abs(coefficients);
    outputShift = zeros(coefficientCount, 1);
    for k = 1:coefficientCount
        if base(k) ~= 0
            [base(k), outputShift(k)] = oddPart(base(k));
        end
    end
    targets = unique(base(base > 1));
    [~, bitWidth] = log2(max([1; targets]));
    if bitWidth > 25
        error('gb_mcm_two:BitWidth', ...
            'Each nonzero coefficient must have an odd part of at most 25 bits.');
    end

    [rows, isOptimal, statesChecked] = findGraph(targets, bitWidth, maxStates);
    [hasNode, nodeIndex] = ismember(base, rows(:, 1));
    if any(base > 0 & ~hasNode)
        error('gb_mcm_two:IncompleteGraph', ...
            'The graph is missing a source needed for an output.');
    end
    [nodes, depth] = stageTable(rows, coefficients);
    outputStage = ones(coefficientCount, 1);
    outputStage(hasNode) = max(depth(nodeIndex(hasNode)), 1);
    equation = cell(coefficientCount, 1);
    for k = 1:coefficientCount
        rhs = operand(base(k), outputShift(k));
        if coefficients(k) == 0
            rhs = '0';
        elseif coefficients(k) < 0
            rhs = sprintf('-(%s)', rhs);
        end
        equation{k} = sprintf('%dx = %s', coefficients(k), rhs);
        if ~ismember(coefficients(k), nodes.Coefficient)
            outputRow = table(outputStage(k), coefficients(k), {'Target'}, ...
                base(k), outputShift(k), 0, 0, 0, 0, equation(k), false, ...
                'VariableNames', nodes.Properties.VariableNames);
            nodes = [nodes; outputRow]; %#ok<AGROW>
        end
    end
    nodes = clockDelays(sortrows(nodes, {'Stage', 'Coefficient'}));
    outputs = table((1:coefficientCount)', coefficients, base, outputShift, sign(coefficients), ...
        outputStage, equation, 'VariableNames', ...
        {'Output', 'Coefficient', 'BaseCoefficient', 'LeftShift', 'Sign', ...
         'Stage', 'Equation'});
    latency = max([depth; outputStage]);
    outputs.DelayToOutput = latency - outputStage;
    info = struct('OperationCount', size(rows, 1) - 1, ...
        'Depth', max(depth), 'Latency', latency, ...
        'IsOptimal', isOptimal, 'StatesChecked', statesChecked);
    maxWidth = [];
    WIDTH = [];
    if nargin == 3
        WIDTH = double(inputWidth);
        maxWidth = maximumWordLength(rows, coefficients, WIDTH);
    end
    O_WIDTH = WIDTH;
    MAX_WIDTH = maxWidth;
    NUM_COEF = coefficientCount;
    schedule = rtlSchedule(nodes, outputs);
    stages = clockTable(schedule);
    if nargout >= 10
        [STAGES, CALC, PRE_COEF_ADD, PRE_COEF_SHIFT, OSHIFT, TARG_COEF] = ...
            rtlParameters(schedule);
    end
end

function schedule = rtlSchedule(nodes, outputs)
    % Place an arithmetic node or sign/shift conversion once per value.
    % Every later tap for the same value copies the first result.
    arithmetic = nodes(nodes.IsArithmetic, :);
    [~, tap] = ismember(arithmetic.Coefficient, outputs.Coefficient);
    needsSlot = true(height(outputs), 1);
    needsSlot(tap(tap > 0)) = false;
    routes = outputs(needsSlot, :);
    [~, firstTap] = ismember(routes.Coefficient, outputs.Coefficient);
    isCopy = routes.Output ~= firstTap;

    schedule = arithmetic(:, {'Stage', 'Coefficient', 'Role', 'Equation', ...
        'Left', 'Right', 'LeftShift', 'RightShift', 'RightSign'});
    schedule.LeftSign = ones(height(arithmetic), 1);
    schedule.PostShift = -arithmetic.PostShift;
    schedule.Tap = tap;
    schedule.SortCoefficient = arithmetic.Coefficient;
    schedule.IsRoute = false(height(arithmetic), 1);
    schedule.IsCopy = false(height(arithmetic), 1);

    role = repmat({'Target'}, height(routes), 1);
    role(isCopy) = repmat({'Copy'}, nnz(isCopy), 1);
    equation = routes.Equation;
    for k = find(isCopy).'
        equation{k} = sprintf('tap(%d) = %.0fx', routes.Output(k), routes.Coefficient(k));
    end
    left = routes.BaseCoefficient;
    left(isCopy) = routes.Coefficient(isCopy);
    leftSign = routes.Sign;
    leftSign(isCopy) = 1;
    shift = routes.LeftShift;
    shift(isCopy) = 0;
    zero = zeros(height(routes), 1);
    routeSlots = table(routes.Stage, routes.Coefficient, role, equation, ...
        left, zero, zero, zero, zero, leftSign, shift, routes.Output, ...
        max(routes.Coefficient, routes.BaseCoefficient), true(height(routes), 1), ...
        isCopy, 'VariableNames', schedule.Properties.VariableNames);
    schedule = sortrows([schedule; routeSlots], ...
        {'Stage', 'SortCoefficient', 'IsRoute', 'Tap'});
end

function [stageCount, calcCount, preAdd, preShift, postShift, target] = rtlParameters(schedule)
    slotsPerStage = accumarray(schedule.Stage, 1);
    stageCount = numel(slotsPerStage);
    calcCount = max(slotsPerStage);
    stageOffsets = cumsum(slotsPerStage) - slotsPerStage;
    columns = (1:height(schedule))' - stageOffsets(schedule.Stage);
    addresses = 1 + (schedule.Stage - 1) * calcCount + columns;

    definesValue = ~schedule.IsCopy & schedule.Coefficient ~= 0 & schedule.Coefficient ~= 1;
    sources = [0; 1; schedule.Coefficient(definesValue)];
    sourceAddresses = [0; 1; addresses(definesValue)];
    [~, leftSource] = ismember(schedule.Left, sources);
    [~, rightSource] = ismember(schedule.Right, sources);
    leftAddress = schedule.LeftSign .* sourceAddresses(leftSource);
    rightAddress = schedule.RightSign .* sourceAddresses(rightSource);

    preAdd = zeros(stageCount, calcCount, 2);
    preShift = zeros(stageCount, calcCount, 2);
    postShift = zeros(stageCount, calcCount);
    target = zeros(stageCount, calcCount);
    for k = 1:height(schedule)
        stage = schedule.Stage(k);
        column = columns(k);
        preAdd(stage, column, 1) = leftAddress(k);
        preAdd(stage, column, 2) = rightAddress(k);
        preShift(stage, column, 1) = schedule.LeftShift(k);
        preShift(stage, column, 2) = schedule.RightShift(k);
        postShift(stage, column) = schedule.PostShift(k);
        target(stage, column) = schedule.Tap(k);
    end
end

function width = maximumWordLength(rows, coefficients, inputWidth)
    % Include both shifted operands and the arithmetic result before PostShift.
    left = rows(:, 2) .* 2.^rows(:, 3);
    right = rows(:, 5) .* 2.^rows(:, 6);
    beforePostShift = rows(:, 1) .* 2.^rows(:, 7);
    [fraction, exponent] = log2(max([left; right; beforePostShift; abs(coefficients)]));
    mcmGrowth = exponent - (fraction == 0.5);

    % Every FIR partial sum uses a suffix of the coefficients. Each term
    % can be zero, so the full accumulator range also covers each suffix.
    width = inputWidth + max(mcmGrowth, accumulatorGrowth(coefficients, inputWidth));
end

function growth = accumulatorGrowth(coefficients, inputWidth)
    % Let P and N be the sums of positive coefficients and negative
    % magnitudes, A = P + N, and Q = 2^(inputWidth - 1). The full sum has
    % bounds [-A*Q + N, A*Q - P]. The extra bits must cover both
    % A - floor(N/Q) and A - floor((P-1)/Q) with a power of two.
    % Count binary digits so large coefficient sums stay exact and Q need
    % never be represented as a floating-point number.
    positive = uint64(coefficients(coefficients > 0));
    negative = uint64(-coefficients(coefficients < 0));
    [~, coefficientBits] = log2(max(1, max(abs(coefficients))));
    digitCount = coefficientBits + nextpow2(numel(coefficients)) + 1;
    digitCounts = zeros(digitCount, 2);
    for bit = 1:coefficientBits
        digitCounts(bit, :) = [nnz(bitget(positive, bit)), nnz(bitget(negative, bit))];
    end

    sumBits = carryBinaryDigits(digitCounts);
    droppedBits = min(inputWidth - 1, digitCount);
    kept = 1:(digitCount - droppedBits);
    bounds = repmat(sum(digitCounts, 2), 1, 2);
    bounds(kept, :) = bounds(kept, :) - sumBits(kept + droppedBits, :);
    % floor((P-1)/Q) is floor(P/Q) minus one when P is divisible by Q.
    bounds(1, 1) = bounds(1, 1) + ~any(sumBits(1:droppedBits, 1));
    bounds = carryBinaryDigits(bounds);

    growth = 0;
    for column = 1:2
        highest = find(bounds(:, column), 1, 'last');
        if ~isempty(highest)
            growth = max(growth, highest - (nnz(bounds(:, column)) == 1));
        end
    end
end

function bits = carryBinaryDigits(bits)
    % Normalize binary digits with a carry or borrow into the next row.
    for k = 1:(size(bits, 1) - 1)
        bits(k + 1, :) = bits(k + 1, :) + floor(bits(k, :) / 2);
        bits(k, :) = mod(bits(k, :), 2);
    end
end

function [best, isOptimal, statesChecked] = findGraph(targets, bitWidth, maxStates)
    % A row represents ((left << a) + sign*(right << b)) / 2^r.
    % Column order: [value, left, a, sign, right, b, r].
    source = [1, 0, 0, 0, 0, 0, 0];
    isOptimal = true;
    statesChecked = 1;
    maxShift = bitWidth + 1;
    maxNode = 2^maxShift - 1;
    [root, choices] = addReachableTargets(source, targets, maxShift, maxNode);
    if all(ismember(targets, root(:, 1)))
        best = root;
        return
    end

    best = prefixGraph(root, targets, false);
    signedGraph = prefixGraph(root, targets, true);
    if size(signedGraph, 1) < size(best, 1)
        best = signedGraph;
    end

    maxAuxiliary = size(best, 1) - 1 - numel(targets);
    frontier = {struct('Rows', root, 'Choices', choices)};
    for auxiliary = 1:(maxAuxiliary - 1)
        nextFrontier = {};
        seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
        for k = 1:numel(frontier)
            state = frontier{k};
            for j = 1:size(state.Choices, 1)
                if statesChecked - 1 >= maxStates
                    isOptimal = false;
                    return
                end
                statesChecked = statesChecked + 1;
                child = [state.Rows; state.Choices(j, :)];
                [child, choices] = addReachableTargets(child, targets, maxShift, maxNode);
                if all(ismember(targets, child(:, 1)))
                    best = child;
                    return
                end
                if auxiliary < maxAuxiliary - 1
                    key = sprintf('%.0f,', sort(child(:, 1)));
                    if ~isKey(seen, key)
                        seen(key) = true;
                        nextFrontier{end + 1} = struct('Rows', child, 'Choices', choices); %#ok<AGROW>
                    end
                end
            end
        end
        frontier = nextFrontier;
        if isempty(frontier)
            break
        end
    end
end

function rows = prefixGraph(rows, targets, allowSubtraction)
    % Complete the reachable targets using c = 2^k*p +/- 1.
    for target = targets(:)'
        value = target;
        chain = zeros(0, 7);
        while ~ismember(value, rows(:, 1))
            operationSign = 1;
            if allowSubtraction && value > 3 && mod(value, 4) == 3
                % Adding one to the coefficient collapses its trailing ones.
                operationSign = -1;
            end
            [parent, shift] = oddPart(value - operationSign);
            chain(end + 1, :) = [value, parent, shift, operationSign, 1, 0, 0]; %#ok<AGROW>
            value = parent;
        end
        rows = [rows; flipud(chain)]; %#ok<AGROW>
    end
end

function [rows, choices] = addReachableTargets(rows, targets, maxShift, maxNode)
    while true
        pending = setdiff(targets, rows(:, 1));
        if isempty(pending)
            choices = zeros(0, 7);
            return
        end

        choices = availableOperations(rows(:, 1), maxShift, maxNode);
        addNow = ismember(choices(:, 1), pending);
        if ~any(addNow)
            return
        end
        rows = [rows; choices(addNow, :)]; %#ok<AGROW>
    end
end

function operations = availableOperations(nodes, maxShift, maxNode)
    % A shared left shift on both operands cancels in normalization.
    % Try every ordered pair with a left shift on the first operand only.
    [left, right, leftShift, opSign] = ndgrid(nodes, nodes, 0:maxShift, [1, -1]);
    left = left(:);
    right = right(:);
    leftShift = leftShift(:);
    opSign = opSign(:);
    raw = left .* 2.^leftShift + opSign .* right;
    nonzero = raw ~= 0;
    left = left(nonzero);
    right = right(nonzero);
    leftShift = leftShift(nonzero);
    opSign = opSign(nonzero);
    raw = raw(nonzero);

    % Swap subtraction inputs when needed so every stored signal is positive.
    reversed = raw < 0;
    [value, postShift] = oddPart(abs(raw));
    rightShift = zeros(size(leftShift));
    rightShift(reversed) = leftShift(reversed);
    leftShift(reversed) = 0;
    temp = left(reversed);
    left(reversed) = right(reversed);
    right(reversed) = temp;

    keep = value <= maxNode & ~ismember(value, nodes);
    operations = [value, left, leftShift, opSign, right, rightShift, postShift];
    operations = operations(keep, :);
    [~, first] = unique(operations(:, 1), 'first');
    operations = operations(first, :);
end

function [value, shift] = oddPart(value)
    % Strip factors of two from strictly positive integers.
    shift = zeros(size(value));
    even = mod(value, 2) == 0;
    while any(even)
        value(even) = value(even) / 2;
        shift(even) = shift(even) + 1;
        even = mod(value, 2) == 0;
    end
end

function [stages, depth] = stageTable(rows, coefficients)
    count = size(rows, 1);
    depth = zeros(count, 1);
    role = repmat({'Intermediate'}, count, 1);
    isTarget = ismember(rows(:, 1), coefficients);
    role(isTarget) = repmat({'Target'}, nnz(isTarget), 1);
    role{1} = 'Input';
    equation = cell(count, 1);
    equation{1} = 'x';
    for k = 2:count
        row = rows(k, :);
        [found, parents] = ismember(row([2, 5]), rows(1:k - 1, 1));
        if ~all(found)
            error('gb_mcm_two:InvalidGraph', ...
                'An operation refers to a source that has not been computed.');
        end
        depth(k) = 1 + max(depth(parents));
        symbols = '+-';
        symbol = symbols(1 + (row(4) < 0));
        rhs = sprintf('%s %s %s', operand(row(2), row(3)), ...
            symbol, operand(row(5), row(6)));
        if row(7) > 0
            rhs = sprintf('(%s) >> %d', rhs, row(7));
        end
        equation{k} = sprintf('%dx = %s', row(1), rhs);
    end
    isArithmetic = [false; true(count - 1, 1)];
    stages = table(depth, rows(:, 1), role, rows(:, 2), rows(:, 3), rows(:, 4), ...
        rows(:, 5), rows(:, 6), rows(:, 7), equation, isArithmetic, 'VariableNames', ...
        {'Stage', 'Coefficient', 'Role', 'Left', 'LeftShift', 'RightSign', ...
         'Right', 'RightShift', 'PostShift', 'Equation', 'IsArithmetic'});
end

function nodes = clockDelays(nodes)
    % Keep operands of each registered arithmetic operation sample-aligned.
    arithmetic = nodes.IsArithmetic;
    nodes.LeftDelay = zeros(height(nodes), 1);
    nodes.RightDelay = zeros(height(nodes), 1);
    [~, leftIndex] = ismember(nodes.Left(arithmetic), nodes.Coefficient);
    [~, rightIndex] = ismember(nodes.Right(arithmetic), nodes.Coefficient);
    nodes.LeftDelay(arithmetic) = nodes.Stage(arithmetic) - 1 ...
        - nodes.Stage(leftIndex);
    nodes.RightDelay(arithmetic) = nodes.Stage(arithmetic) - 1 ...
        - nodes.Stage(rightIndex);
end

function stages = clockTable(schedule)
    stage = [0; unique(schedule.Stage)];
    coefficient = strings(numel(stage), 1);
    role = strings(numel(stage), 1);
    equation = strings(numel(stage), 1);
    coefficient(1) = "1";
    role(1) = "{'Input'}";
    equation(1) = "{'x'}";
    for k = 2:numel(stage)
        atStage = schedule.Stage == stage(k);
        coefficient(k) = strjoin(compose('%.0f', schedule.Coefficient(atStage)), ', ');
        role(k) = "{'" + strjoin(string(schedule.Role(atStage)), "', '") + "'}";
        expressions = "{'" + string(schedule.Equation(atStage)) + "'}";
        equation(k) = strjoin(expressions, ', ');
    end
    stages = table(stage, coefficient, role, equation, 'VariableNames', ...
        {'Stage', 'Coefficient', 'Role', 'Equation'});
end

function label = operand(value, shift)
    label = sprintf('%dx', value);
    if value == 1
        label = 'x';
    end
    if shift > 0
        label = sprintf('(%s << %d)', label, shift);
    end
end
