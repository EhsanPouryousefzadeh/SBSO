function tests = testBBOBNoisyAnalyticalObservationMoments
%TESTBBOBNOISYANALYTICALOBSERVATIONMOMENTS Verify exact noise-law moments.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
originalRng = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRng));
addpath(fullfile(repoRoot, 'examples', 'bbobNoisy'));
end

function testBelowThresholdBranch(testCase)
specification = bbobNoisySpecification(101, 2);
rawLandscape = 0.5e-8;
boundaryPenalty = 2.25;
fopt = -1.75;

moments = bbobNoisyAnalyticalObservationMoments( ...
    rawLandscape, boundaryPenalty, fopt, specification);

verifyEqual(testCase, moments.ExactMean, ...
    rawLandscape + boundaryPenalty + fopt, 'AbsTol', 0);
verifyEqual(testCase, moments.ExactVariance, 0, 'AbsTol', 0);
verifyEqual(testCase, moments.ExactSD, 0, 'AbsTol', 0);
verifyEqual(testCase, moments.Branch, ...
    "below-threshold-deterministic");
end

function testModerateGaussianMoments(testCase)
localVerifyGaussian(testCase, 101, 2, 3.5, 0.75, -2.25);
end

function testSevereGaussianMoments(testCase)
localVerifyGaussian(testCase, 113, 10, 0.125, 1.5, 4.25);
end

function testModerateUniformMoments(testCase)
localVerifyUniform(testCase, 105, 5, 17, 0.25, -3.5);
end

function testSevereUniformMoments(testCase)
localVerifyUniform(testCase, 117, 10, 2.75, 1.25, 6.5);
end

function testExactThresholdUsesNoiseBranch(testCase)
specification = bbobNoisySpecification(101, 2);
rawLandscape = 1e-8;
moments = bbobNoisyAnalyticalObservationMoments( ...
    rawLandscape, 0, 0, specification);
expectedMean = rawLandscape * exp(0.5 * ...
    specification.GaussianBeta^2) + 1.01e-8;

verifyEqual(testCase, moments.ExactMean, expectedMean, ...
    'RelTol', 4 * eps);
verifyGreaterThan(testCase, moments.ExactVariance, 0);
verifyEqual(testCase, moments.Branch, "gaussian");
end

function testUniformCEqualsOneBranch(testCase)
specification = bbobNoisySpecification(117, 2);
rawLandscape = 1e9;
moments = bbobNoisyAnalyticalObservationMoments( ...
    rawLandscape, 0.5, -3, specification);
expectedTransformedMean = rawLandscape / ...
    (specification.UniformBeta + 1);
expectedVariance = rawLandscape^2 * ( ...
    1 / (2 * specification.UniformBeta + 1) - ...
    1 / (specification.UniformBeta + 1)^2);

verifyEqual(testCase, moments.ExactMean, ...
    expectedTransformedMean + 1.01e-8 + 0.5 - 3, ...
    'RelTol', 8 * eps);
verifyEqual(testCase, moments.ExactVariance, expectedVariance, ...
    'RelTol', 16 * eps);
end

function testUniformNearCEqualsOneIsStable(testCase)
specification = bbobNoisySpecification(117, 2);
atLimit = bbobNoisyAnalyticalObservationMoments( ...
    1e9, 0, 0, specification);
nearLimit = bbobNoisyAnalyticalObservationMoments( ...
    1e9 / (1 + 1e-12), 0, 0, specification);

verifyTrue(testCase, isfinite(nearLimit.ExactMean));
verifyTrue(testCase, isfinite(nearLimit.ExactVariance));
verifyGreaterThanOrEqual(testCase, nearLimit.ExactVariance, 0);
verifyEqual(testCase, nearLimit.ExactMean, atLimit.ExactMean, ...
    'RelTol', 3e-12);
verifyEqual(testCase, nearLimit.ExactVariance, atLimit.ExactVariance, ...
    'RelTol', 8e-12);
end

function testFiniteNonnegativeVarianceAcrossBranches(testCase)
functionIds = [101, 105, 113, 117];
rawValues = [0, 1e-8, 1, 1e9, 1e12];
for functionId = functionIds
    specification = bbobNoisySpecification(functionId, 10);
    for rawLandscape = rawValues
        moments = bbobNoisyAnalyticalObservationMoments( ...
            rawLandscape, 0, 0, specification);
        verifyTrue(testCase, isfinite(moments.ExactMean));
        verifyTrue(testCase, isfinite(moments.ExactVariance));
        verifyGreaterThanOrEqual(testCase, moments.ExactVariance, 0);
    end
end
end

function testSeldomCauchyIsRejected(testCase)
specification = bbobNoisySpecification(103, 2);
verifyError(testCase, @() bbobNoisyAnalyticalObservationMoments( ...
    1, 0, 0, specification), ...
    'SBSO:BBOBNoisyAnalyticalMoments:UnsupportedNoiseModel');
end

function testGaussianMonteCarloSanity(testCase)
specification = bbobNoisySpecification(113, 10);
rawLandscape = 4;
boundaryPenalty = 0.75;
fopt = -3;
moments = bbobNoisyAnalyticalObservationMoments( ...
    rawLandscape, boundaryPenalty, fopt, specification);
stream = RandStream('mt19937ar', 'Seed', 7181);
sampleSize = 200000;
observations = rawLandscape * exp( ...
    specification.GaussianBeta * randn(stream, sampleSize, 1)) + ...
    1.01e-8 + boundaryPenalty + fopt;

verifyLessThanOrEqual(testCase, abs(mean(observations) - ...
    moments.ExactMean), 8 * sqrt(moments.ExactVariance / sampleSize));
verifyLessThanOrEqual(testCase, abs(var(observations) / ...
    moments.ExactVariance - 1), 0.12);
end

function testUniformMonteCarloSanity(testCase)
specification = bbobNoisySpecification(117, 10);
rawLandscape = 2;
boundaryPenalty = 0.5;
fopt = 2.5;
moments = bbobNoisyAnalyticalObservationMoments( ...
    rawLandscape, boundaryPenalty, fopt, specification);
stream = RandStream('mt19937ar', 'Seed', 9187);
sampleSize = 200000;
firstDraw = rand(stream, sampleSize, 1);
secondDraw = rand(stream, sampleSize, 1);
cValue = max(1, 1e9 / (rawLandscape + 1e-99));
observations = firstDraw .^ specification.UniformBeta .* ...
    rawLandscape .* cValue .^ ...
    (specification.UniformAlpha * secondDraw) + ...
    1.01e-8 + boundaryPenalty + fopt;

verifyLessThanOrEqual(testCase, abs(mean(observations) - ...
    moments.ExactMean), 8 * sqrt(moments.ExactVariance / sampleSize));
verifyLessThanOrEqual(testCase, abs(var(observations) / ...
    moments.ExactVariance - 1), 0.08);
end

function testCallerGlobalRngStateIsUnchanged(testCase)
savedState = rng();
cleanup = onCleanup(@() rng(savedState));
rng(48291, 'twister');
stateBefore = rng();
specification = bbobNoisySpecification(105, 5);

bbobNoisyAnalyticalObservationMoments(1.25, 0, -4, specification);

verifyEqual(testCase, rng(), stateBefore);
end

function localVerifyGaussian( ...
        testCase, functionId, dimension, rawLandscape, boundaryPenalty, fopt)
specification = bbobNoisySpecification(functionId, dimension);
beta = specification.GaussianBeta;
expectedMean = rawLandscape * exp(beta^2 / 2) + ...
    1.01e-8 + boundaryPenalty + fopt;
expectedVariance = rawLandscape^2 * ...
    (exp(2 * beta^2) - exp(beta^2));
moments = bbobNoisyAnalyticalObservationMoments( ...
    rawLandscape, boundaryPenalty, fopt, specification);

verifyEqual(testCase, moments.ExactMean, expectedMean, ...
    'RelTol', 8 * eps);
verifyEqual(testCase, moments.ExactVariance, expectedVariance, ...
    'RelTol', 8 * eps);
verifyEqual(testCase, moments.Branch, "gaussian");
end

function localVerifyUniform( ...
        testCase, functionId, dimension, rawLandscape, boundaryPenalty, fopt)
specification = bbobNoisySpecification(functionId, dimension);
alpha = specification.UniformAlpha;
beta = specification.UniformBeta;
cValue = max(1, 1e9 / (rawLandscape + 1e-99));
if cValue == 1
    firstScaleMoment = 1;
    secondScaleMoment = 1;
else
    firstScaleMoment = (cValue^alpha - 1) / (alpha * log(cValue));
    secondScaleMoment = (cValue^(2 * alpha) - 1) / ...
        (2 * alpha * log(cValue));
end
expectedTransformedMean = rawLandscape * firstScaleMoment / (beta + 1);
expectedMean = expectedTransformedMean + ...
    1.01e-8 + boundaryPenalty + fopt;
expectedVariance = rawLandscape^2 * ( ...
    secondScaleMoment / (2 * beta + 1) - ...
    (firstScaleMoment / (beta + 1))^2);
moments = bbobNoisyAnalyticalObservationMoments( ...
    rawLandscape, boundaryPenalty, fopt, specification);

verifyEqual(testCase, moments.ExactMean, expectedMean, ...
    'RelTol', 32 * eps);
verifyEqual(testCase, moments.ExactVariance, expectedVariance, ...
    'RelTol', 2e-12);
verifyEqual(testCase, moments.Branch, "uniform");
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
