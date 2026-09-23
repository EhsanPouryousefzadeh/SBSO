function tests = testInventorySSRandomVariates
%TESTINVENTORYSSRANDOMVARIATES Unit tests for inventory random variates.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
originalRng = rng;
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRng));
addpath(fullfile(repoRoot, 'examples', 'inventorySS'));
end

function testExponentialDeterministicReplay(testCase)
seed = 1729;
meanValue = 100;
sampleStream = RandStream('mt19937ar', 'Seed', seed);
referenceStream = RandStream('mt19937ar', 'Seed', seed);

actual = inventorySSSampleExponential(sampleStream, meanValue);
expected = -meanValue * log1p(-rand(referenceStream));

verifyEqual(testCase, actual, expected, 'AbsTol', 2 * eps(expected));
end

function testExponentialSamplesAreNonnegative(testCase)
stream = RandStream('mt19937ar', 'Seed', 91);
samples = zeros(40, 1);
for index = 1:numel(samples)
    samples(index) = inventorySSSampleExponential(stream, 100);
end

verifyTrue(testCase, all(isfinite(samples)));
verifyGreaterThanOrEqual(testCase, samples, zeros(size(samples)));
end

function testExponentialRejectsInvalidMean(testCase)
invalidMeans = {0, -1, NaN, Inf, 1 + 1i, [1 2], 'invalid'};
for index = 1:numel(invalidMeans)
    stream = RandStream('mt19937ar', 'Seed', index);
    verifyError(testCase, ...
        @() inventorySSSampleExponential(stream, invalidMeans{index}), ...
        'SBSO:InventorySS:InvalidDemandMean');
end
end

function testExponentialRejectsInvalidStream(testCase)
verifyError(testCase, ...
    @() inventorySSSampleExponential(struct(), 100), ...
    'SBSO:InventorySS:InvalidStream');
end

function testPoissonDeterministicReplay(testCase)
seed = 31415;
lambda = 6;
sampleStream = RandStream('mt19937ar', 'Seed', seed);
referenceStream = RandStream('mt19937ar', 'Seed', seed);

actual = inventorySSSamplePoisson(sampleStream, lambda);
expected = localDirectPoisson(referenceStream, lambda);

verifyEqual(testCase, actual, expected, 'AbsTol', 0);
verifyEqual(testCase, actual, floor(actual), 'AbsTol', 0);
verifyGreaterThanOrEqual(testCase, actual, 0);
end

function testPoissonLambdaZeroUsesNoRandomDraw(testCase)
sampleStream = RandStream('mt19937ar', 'Seed', 27);
referenceStream = RandStream('mt19937ar', 'Seed', 27);

actual = inventorySSSamplePoisson(sampleStream, 0);

verifyEqual(testCase, actual, 0, 'AbsTol', 0);
verifyEqual(testCase, rand(sampleStream), rand(referenceStream), 'AbsTol', 0);
end

function testPoissonRejectsInvalidLambda(testCase)
invalidLambdas = {-1, NaN, Inf, 1 + 1i, [1 2], 'invalid'};
for index = 1:numel(invalidLambdas)
    stream = RandStream('mt19937ar', 'Seed', index);
    verifyError(testCase, ...
        @() inventorySSSamplePoisson(stream, invalidLambdas{index}), ...
        'SBSO:InventorySS:InvalidLeadMean');
end
end

function testPoissonRejectsInvalidStream(testCase)
verifyError(testCase, ...
    @() inventorySSSamplePoisson([], 6), ...
    'SBSO:InventorySS:InvalidStream');
end

function testExplicitStreamsDoNotChangeGlobalRng(testCase)
originalRng = rng;
cleanup = onCleanup(@() rng(originalRng));
rng(806, 'twister');
stateBefore = rng;

stream = RandStream('mt19937ar', 'Seed', 2048);
inventorySSSampleExponential(stream, 100);
inventorySSSamplePoisson(stream, 6);

verifyEqual(testCase, rng, stateBefore);
end

function value = localDirectPoisson(stream, lambda)
threshold = exp(-lambda);
product = 1;
k = 0;
while product > threshold
    k = k + 1;
    product = product * rand(stream);
end
value = k - 1;
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
