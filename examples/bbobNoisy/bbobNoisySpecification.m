function specification = bbobNoisySpecification(functionId, dimension)
%BBOBNOISYSPECIFICATION Return a supported BBOB-Noisy definition.
%   SPECIFICATION = BBOBNOISYSPECIFICATION(FUNCTIONID, DIMENSION) returns
%   the deterministic family, noise law, strength, and historical law
%   parameters for one supported function identifier. DIMENSION is required
%   for the dimension-dependent uniform law.

if ~(isnumeric(functionId) && isreal(functionId) && ...
        isscalar(functionId) && isfinite(functionId) && ...
        functionId == floor(functionId) && ...
        any(functionId == 101:130))
    error('SBSO:BBOBNoisy:InvalidFunctionId', ...
        'functionId must be an integer from 101 through 130.');
end
functionId = double(functionId);

if nargin < 2 || isempty(dimension)
    dimension = [];
else
    dimension = localDimension(dimension);
end

if any(functionId == [101:103, 107:109])
    functionFamily = "sphere";
    functionName = "Sphere";
elseif any(functionId == [104:106, 110:112])
    functionFamily = "rosenbrock";
    functionName = "Rosenbrock";
elseif any(functionId == 113:115)
    functionFamily = "step-ellipsoid";
    functionName = "Step Ellipsoid";
elseif any(functionId == 116:118)
    functionFamily = "rotated-ellipsoid";
    functionName = "Rotated Ellipsoid";
elseif any(functionId == 119:121)
    functionFamily = "different-powers";
    functionName = "Different Powers";
elseif any(functionId == 122:124)
    functionFamily = "schaffer-f7";
    functionName = "Schaffer F7";
elseif any(functionId == 125:127)
    functionFamily = "f8f2";
    functionName = "Composite Griewank-Rosenbrock F8F2";
else
    functionFamily = "gallagher-101";
    functionName = "Gallagher 101 Peaks";
end

if functionId <= 106
    noiseStrength = "moderate";
else
    noiseStrength = "severe";
end

gaussianBeta = NaN;
uniformAlpha = NaN;
uniformBeta = NaN;
cauchyAlpha = NaN;
cauchyProbability = NaN;

if any(functionId == [101, 104, 107, 110, 113, 116, 119, 122, 125, 128])
    noiseModel = "gaussian";
    if noiseStrength == "moderate"
        gaussianBeta = 0.01;
    else
        gaussianBeta = 1;
    end
elseif any(functionId == [102, 105, 108, 111, 114, 117, 120, 123, 126, 129])
    noiseModel = "uniform";
    if isempty(dimension)
        error('SBSO:BBOBNoisy:DimensionRequired', ...
            'dimension is required for the uniform noise law.');
    end
    if noiseStrength == "moderate"
        uniformAlpha = 0.01 * (0.49 + 1 / dimension);
        uniformBeta = 0.01;
    else
        uniformAlpha = 0.49 + 1 / dimension;
        uniformBeta = 1;
    end
else
    noiseModel = "seldom-cauchy";
    if noiseStrength == "moderate"
        cauchyAlpha = 0.01;
        cauchyProbability = 0.05;
    else
        cauchyAlpha = 1;
        cauchyProbability = 0.2;
    end
end

specification = struct( ...
    'FunctionId', functionId, ...
    'FunctionFamily', functionFamily, ...
    'FunctionName', functionName, ...
    'Dimension', dimension, ...
    'NoiseModel', noiseModel, ...
    'NoiseStrength', noiseStrength, ...
    'GaussianBeta', gaussianBeta, ...
    'UniformAlpha', uniformAlpha, ...
    'UniformBeta', uniformBeta, ...
    'CauchyAlpha', cauchyAlpha, ...
    'CauchyProbability', cauchyProbability);
end

function value = localDimension(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && any(value == [2, 3, 5, 10, 20, 40]))
    error('SBSO:BBOBNoisy:InvalidDimension', ...
        'dimension must be 2, 3, 5, 10, 20, or 40.');
end
value = double(value);
end
