function instance = makeBBOBNoisyInstance(functionId, dimension, instanceId)
%MAKEBBOBNOISYINSTANCE Construct a deterministic historical BBOB instance.
%   INSTANCE = MAKEBBOBNOISYINSTANCE(FUNCTIONID, DIMENSION, INSTANCEID)
%   supports function IDs 101 through 130 in dimensions
%   2, 3, 5, 10, 20, and 40. Structural values reproduce the generators
%   in the historical bboball15.03 implementation without using MATLAB's
%   global random-number state.

functionId = localFunctionId(functionId);
dimension = localDimension(dimension);
instanceId = localInstanceId(instanceId);

switch functionId
    case {101, 102, 103, 107, 108, 109}
        family = "sphere";
        baseSeed = 1;
    case {104, 105, 106, 110, 111, 112}
        family = "rosenbrock";
        baseSeed = 8;
    case {113, 114, 115}
        family = "step-ellipsoid";
        baseSeed = 7;
    case {116, 117, 118}
        family = "rotated-ellipsoid";
        baseSeed = 10;
    case {119, 120, 121}
        family = "different-powers";
        baseSeed = 14;
    case {122, 123, 124}
        family = "schaffer-f7";
        baseSeed = 17;
    case {125, 126, 127}
        family = "f8f2";
        baseSeed = 19;
    case {128, 129, 130}
        family = "gallagher-101";
        baseSeed = 21;
end

structuralSeed = baseSeed + 10000 * instanceId;
if structuralSeed > 2147483646
    error('SBSO:BBOBNoisy:InvalidInstanceId', ...
        'instanceId produces a seed outside the legacy generator range.');
end

structure = buildBBOBNoisyStructure(family, structuralSeed, dimension);

instance = struct( ...
    'FunctionId', functionId, ...
    'Family', family, ...
    'Dimension', dimension, ...
    'InstanceId', instanceId, ...
    'StructuralSeed', structuralSeed, ...
    'XOpt', structure.XOpt, ...
    'FOpt', structure.FOpt, ...
    'Scale', structure.Scale, ...
    'Rotation', structure.Rotation, ...
    'LinearTransform', structure.LinearTransform, ...
    'FamilyData', structure.FamilyData, ...
    'LowerBound', -5 * ones(1, dimension), ...
    'UpperBound', 5 * ones(1, dimension));
end

function value = localFunctionId(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value == floor(value) && ...
        any(value == 101:130))
    error('SBSO:BBOBNoisy:InvalidFunctionId', ...
        'functionId must be an integer from 101 through 130.');
end
value = double(value);
end

function value = localDimension(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && any(value == [2, 3, 5, 10, 20, 40]))
    error('SBSO:BBOBNoisy:InvalidDimension', ...
        'dimension must be 2, 3, 5, 10, 20, or 40.');
end
value = double(value);
end

function value = localInstanceId(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 1 && value == floor(value))
    error('SBSO:BBOBNoisy:InvalidInstanceId', ...
        'instanceId must be a positive integer scalar.');
end
value = double(value);
end
