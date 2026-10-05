function moments = bbobNoisyAnalyticalObservationMoments( ...
        rawLandscape, boundaryPenalty, fopt, specification)
%BBOBNOISYANALYTICALOBSERVATIONMOMENTS Exact Gaussian/uniform moments.
%   MOMENTS = BBOBNOISYANALYTICALOBSERVATIONMOMENTS(R, P, FOPT, SPEC)
%   returns the population mean, variance, and standard deviation of the
%   historical Gaussian or uniform BBOB-Noisy observation at deterministic
%   raw landscape value R and boundary penalty P. The helper is intended
%   only for validation-precision design and reporting.

rawLandscape = localNonnegativeScalar(rawLandscape, 'RawLandscape');
boundaryPenalty = localNonnegativeScalar( ...
    boundaryPenalty, 'BoundaryPenalty');
fopt = localFiniteScalar(fopt, 'FOpt');
specification = localSpecification(specification);

threshold = 1e-8;
noisyOffset = 1.01e-8;
uniformGuard = 1e-99;

if rawLandscape < threshold
    exactMean = rawLandscape + boundaryPenalty + fopt;
    exactVariance = 0;
    branch = "below-threshold-deterministic";
else
    switch specification.NoiseModel
        case "gaussian"
            beta = specification.GaussianBeta;
            meanMultiplier = exp(0.5 * beta^2);
            exactMean = rawLandscape * meanMultiplier + ...
                noisyOffset + boundaryPenalty + fopt;
            exactVariance = rawLandscape^2 * ...
                (exp(2 * beta^2) - exp(beta^2));
            branch = "gaussian";

        case "uniform"
            alpha = specification.UniformAlpha;
            beta = specification.UniformBeta;
            cValue = max(1, 1e9 / (rawLandscape + uniformGuard));
            logC = log(cValue);
            firstMomentScale = localUniformScaleMoment(1, alpha, logC);
            secondMomentScale = localUniformScaleMoment(2, alpha, logC);
            transformedMean = rawLandscape * ...
                firstMomentScale / (beta + 1);
            transformedSecondMoment = rawLandscape^2 * ...
                secondMomentScale / (2 * beta + 1);
            exactMean = transformedMean + noisyOffset + ...
                boundaryPenalty + fopt;
            exactVariance = transformedSecondMoment - transformedMean^2;
            tolerance = 64 * eps(max( ...
                [transformedSecondMoment, transformedMean^2, 1]));
            if exactVariance < -tolerance
                error('SBSO:BBOBNoisyAnalyticalMoments:NegativeVariance', ...
                    ['The uniform-law analytical variance is materially ', ...
                     'negative.']);
            end
            exactVariance = max(0, exactVariance);
            branch = "uniform";

        otherwise
            error('SBSO:BBOBNoisyAnalyticalMoments:UnsupportedNoiseModel', ...
                ['Analytical validation moments are available only for ', ...
                 'Gaussian and uniform BBOB-Noisy laws.']);
    end
end

if ~(isfinite(exactMean) && isfinite(exactVariance))
    error('SBSO:BBOBNoisyAnalyticalMoments:NonFiniteMoment', ...
        'The analytical observation moments must be finite.');
end

moments = struct( ...
    'ExactMean', exactMean, ...
    'ExactVariance', exactVariance, ...
    'ExactSD', sqrt(exactVariance), ...
    'RawLandscape', rawLandscape, ...
    'BoundaryPenalty', boundaryPenalty, ...
    'FOpt', fopt, ...
    'NoiseModel', specification.NoiseModel, ...
    'NoiseStrength', specification.NoiseStrength, ...
    'Branch', branch, ...
    'Threshold', threshold, ...
    'NoisyOffset', noisyOffset);
end

function value = localUniformScaleMoment(order, alpha, logC)
argument = order * alpha * logC;
if argument == 0
    value = 1;
else
    value = expm1(argument) / argument;
end
end

function specification = localSpecification(value)
requiredFields = { ...
    'NoiseModel', 'NoiseStrength', 'GaussianBeta', ...
    'UniformAlpha', 'UniformBeta'};
if ~(isstruct(value) && isscalar(value) && ...
        all(isfield(value, requiredFields)))
    error('SBSO:BBOBNoisyAnalyticalMoments:InvalidSpecification', ...
        'specification must come from bbobNoisySpecification.');
end

value.NoiseModel = string(value.NoiseModel);
value.NoiseStrength = string(value.NoiseStrength);
if ~(isscalar(value.NoiseModel) && ...
        any(value.NoiseModel == ["gaussian", "uniform"]))
    error('SBSO:BBOBNoisyAnalyticalMoments:UnsupportedNoiseModel', ...
        ['Analytical validation moments are available only for ', ...
         'Gaussian and uniform BBOB-Noisy laws.']);
end

if value.NoiseModel == "gaussian"
    localPositiveScalar(value.GaussianBeta, 'GaussianBeta');
else
    localPositiveScalar(value.UniformAlpha, 'UniformAlpha');
    localPositiveScalar(value.UniformBeta, 'UniformBeta');
end
specification = value;
end

function value = localNonnegativeScalar(value, name)
value = localFiniteScalar(value, name);
if value < 0
    error(['SBSO:BBOBNoisyAnalyticalMoments:Invalid' name], ...
        '%s must be nonnegative.', name);
end
end

function value = localPositiveScalar(value, name)
value = localFiniteScalar(value, name);
if value <= 0
    error(['SBSO:BBOBNoisyAnalyticalMoments:Invalid' name], ...
        '%s must be positive.', name);
end
end

function value = localFiniteScalar(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value))
    error(['SBSO:BBOBNoisyAnalyticalMoments:Invalid' name], ...
        '%s must be a finite real numeric scalar.', name);
end
value = double(value);
end
