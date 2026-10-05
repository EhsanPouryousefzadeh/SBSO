function structure = buildBBOBNoisyStructure(family, seed, dimension)
%BUILDBBOBNOISYSTRUCTURE Generate deterministic BBOB instance structure.
%   The generators reproduce the bboball15.03 structural sequences without
%   using MATLAB's global random-number state.

scale = max(1, sqrt(dimension) / 8);
rotation = [];
linearTransform = [];
familyData = struct();
fopt = localFOpt(seed);

switch family
    case "sphere"
        xopt = localXOpt(seed, dimension);

    case "rosenbrock"
        xopt = 0.75 * localXOpt(seed, dimension);

    case "step-ellipsoid"
        condition = 100;
        xopt = localXOpt(seed, dimension);
        rotation = localRotation(seed + 1e6, dimension);
        linearTransform = diag((sqrt(condition / 10)).^ ...
            linspace(0, 1, dimension)) * localRotation(seed, dimension);
        familyData.Scales = condition.^linspace(0, 1, dimension).';
        familyData.StepAlpha = 10;

    case "rotated-ellipsoid"
        condition = 1e4;
        xopt = localXOpt(seed, dimension);
        rotation = localRotation(seed + 1e6, dimension);
        familyData.Scales = condition.^linspace(0, 1, dimension).';

    case "different-powers"
        xopt = localXOpt(seed, dimension);
        rotation = localRotation(seed + 1e6, dimension);
        familyData.Exponents = 2 + 4 * linspace(0, 1, dimension).';

    case "schaffer-f7"
        condition = 10;
        xopt = localXOpt(seed, dimension);
        rotation = localRotation(seed + 1e6, dimension);
        scales = sqrt(condition).^linspace(0, 1, dimension).';
        linearTransform = diag(scales) * localRotation(seed, dimension);
        familyData.AsymmetryExponents = ...
            0.5 * linspace(0, 1, dimension).';

    case "f8f2"
        rotation = localRotation(seed, dimension);
        linearTransform = scale * rotation;
        xopt = linearTransform' * 0.5 * ones(dimension, 1) / scale^2;

    case "gallagher-101"
        [xopt, rotation, familyData] = ...
            localGallagherStructure(seed, dimension);

    otherwise
        error('SBSO:BBOBNoisy:InvalidFunctionFamily', ...
            'Unsupported deterministic function family.');
end

structure = struct( ...
    'XOpt', xopt, ...
    'FOpt', fopt, ...
    'Scale', scale, ...
    'Rotation', rotation, ...
    'LinearTransform', linearTransform, ...
    'FamilyData', familyData);
end

function [xopt, rotation, familyData] = ...
        localGallagherStructure(seed, dimension)
numPeaks = 101;
maxCondition = 1000;
rotation = localRotation(seed, dimension);

conditionNumbers = maxCondition.^linspace(0, 1, numPeaks - 1);
[~, conditionPermutation] = sort(localUniform(numPeaks - 1, seed));
conditionNumbers = [sqrt(maxCondition), ...
    conditionNumbers(conditionPermutation)];

peakScales = zeros(numPeaks, dimension);
axisPermutations = zeros(numPeaks, dimension);
for peakIndex = 1:numPeaks
    scales = conditionNumbers(peakIndex).^ ...
        linspace(-0.5, 0.5, dimension);
    [~, permutation] = sort(localUniform( ...
        dimension, seed + 1e3 * (peakIndex - 1)));
    axisPermutations(peakIndex, :) = permutation;
    peakScales(peakIndex, :) = scales(permutation);
end

peakValues = [10, linspace(1.1, 9.1, numPeaks - 1)];
localPeakLocations = rotation * reshape( ...
    10 * localUniform(dimension * numPeaks, seed) - 5, ...
    dimension, numPeaks);
localPeakLocations(:, 1) = 0.8 * localPeakLocations(:, 1);
xopt = rotation' * localPeakLocations(:, 1);

familyData = struct( ...
    'ConditionNumbers', conditionNumbers, ...
    'ConditionPermutation', conditionPermutation, ...
    'AxisPermutations', axisPermutations, ...
    'PeakScales', peakScales, ...
    'PeakValues', peakValues, ...
    'LocalPeakLocations', localPeakLocations);
end

function fopt = localFOpt(seed)
numerator = localGaussian(1, seed);
denominator = localGaussian(1, seed + 1);
fopt = round(100 * 100 * numerator / denominator) / 100;
fopt = min(1000, max(-1000, fopt));
end

function xopt = localXOpt(seed, dimension)
xopt = 8 * floor(1e4 * localUniform(dimension, seed).') / 1e4 - 4;
xopt(xopt == 0) = -1e-5;
end

function rotation = localRotation(seed, dimension)
rotation = reshape( ...
    localGaussian(dimension * dimension, seed), dimension, dimension);
for column = 1:dimension
    for previous = 1:(column - 1)
        projection = rotation(:, column)' * rotation(:, previous);
        rotation(:, column) = rotation(:, column) - ...
            projection * rotation(:, previous);
    end
    rotation(:, column) = rotation(:, column) / ...
        sqrt(sum(rotation(:, column).^2));
end
end

function values = localGaussian(count, seed)
uniformValues = localUniform(2 * count, seed);
values = sqrt(-2 * log(uniformValues(1:count))) .* ...
    cos(2 * pi * uniformValues((count + 1):(2 * count)));
values(values == 0) = 1e-99;
end

function values = localUniform(count, inputSeed)
activeSeed = abs(inputSeed);
if activeSeed < 1
    activeSeed = 1;
end

shuffle = zeros(1, 32);
for index = 39:-1:0
    quotient = floor(activeSeed / 127773);
    activeSeed = 16807 * (activeSeed - quotient * 127773) - ...
        2836 * quotient;
    if activeSeed < 0
        activeSeed = activeSeed + 2147483647;
    end
    if index < 32
        shuffle(index + 1) = activeSeed;
    end
end
shuffledSeed = shuffle(1);

values = zeros(1, count);
for index = 1:count
    quotient = floor(activeSeed / 127773);
    activeSeed = 16807 * (activeSeed - quotient * 127773) - ...
        2836 * quotient;
    if activeSeed < 0
        activeSeed = activeSeed + 2147483647;
    end
    slot = floor(shuffledSeed / 67108865) + 1;
    shuffledSeed = shuffle(slot);
    shuffle(slot) = activeSeed;
    values(index) = shuffledSeed / 2.147483647e9;
end
values(values == 0) = 1e-99;
end
