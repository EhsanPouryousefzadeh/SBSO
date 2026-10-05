function noisyRaw = applyBBOBNoisyLaw(rawLandscape, specification, stream)
%APPLYBBOBNOISYLAW Apply one historical BBOB-Noisy observation law.
%   NOISYRAW = APPLYBBOBNOISYLAW(RAW, SPECIFICATION, STREAM) consumes the
%   historical number and order of variates from the supplied SBSO stream.
%   The raw landscape is restored below the historical noise threshold.

if ~(isnumeric(rawLandscape) && isreal(rawLandscape) && ...
        isscalar(rawLandscape) && isfinite(rawLandscape) && ...
        rawLandscape >= 0)
    error('SBSO:BBOBNoisy:InvalidRawLandscape', ...
        'rawLandscape must be a finite nonnegative real scalar.');
end
if ~(isstruct(specification) && isscalar(specification) && ...
        isfield(specification, 'NoiseModel'))
    error('SBSO:BBOBNoisy:InvalidNoiseSpecification', ...
        'specification must come from bbobNoisySpecification.');
end
if ~isa(stream, 'RandStream')
    error('SBSO:BBOBNoisy:InvalidObservationStream', ...
        'stream must be a RandStream object.');
end

threshold = 1e-8;
noisyOffset = 1.01e-8;
uniformGuard = 1e-99;
cauchyGuard = 1e-199;

switch string(specification.NoiseModel)
    case "gaussian"
        gaussianDraw = randn(stream);
        transformed = rawLandscape * ...
            exp(specification.GaussianBeta * gaussianDraw);

    case "uniform"
        firstUniformDraw = rand(stream);
        secondUniformDraw = rand(stream);
        scale = max(1, (1e9 / (rawLandscape + uniformGuard)) ^ ...
            (specification.UniformAlpha * secondUniformDraw));
        transformed = firstUniformDraw ^ specification.UniformBeta * ...
            rawLandscape * scale;

    case "seldom-cauchy"
        indicatorDraw = rand(stream);
        numeratorDraw = randn(stream);
        denominatorDraw = randn(stream);
        ratio = numeratorDraw / (abs(denominatorDraw) + cauchyGuard);
        historicalNoise = max(0, 1000 + ...
            double(indicatorDraw < specification.CauchyProbability) * ratio);
        transformed = rawLandscape + ...
            specification.CauchyAlpha * historicalNoise;

    otherwise
        error('SBSO:BBOBNoisy:InvalidNoiseSpecification', ...
            'Unsupported BBOB-Noisy observation law.');
end

noisyRaw = transformed + noisyOffset;
if rawLandscape < threshold
    noisyRaw = rawLandscape;
end
end
