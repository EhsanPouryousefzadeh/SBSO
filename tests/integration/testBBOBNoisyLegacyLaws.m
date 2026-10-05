function tests = testBBOBNoisyLegacyLaws
%TESTBBOBNOISYLEGACYLAWS Verify historical stochastic-law compatibility.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
originalRng = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRng));
addpath(fullfile(repoRoot, 'src'));
addpath(fullfile(repoRoot, 'examples', 'bbobNoisy'));
end

function testGaussianFormulaAndDrawConsumption(testCase)
localVerifyObservation(testCase, 101, 2, [6, -4], 731);
localVerifyObservation(testCase, 107, 2, [6, -4], 947);
end

function testUniformFormulaAndDrawConsumption(testCase)
localVerifyObservation(testCase, 102, 2, [6, -4], 1231);
localVerifyObservation(testCase, 108, 2, [6, -4], 1871);
end

function testSeldomCauchyFormulaAndDrawConsumption(testCase)
localVerifyObservation(testCase, 103, 2, [6, -4], 2039);
localVerifyObservation(testCase, 109, 2, [6, -4], 2459);
end

function testSeldomCauchyConsumesGaussianDrawsWhenIndicatorIsFalse(testCase)
instance = makeBBOBNoisyInstance(109, 2, 1);
specification = bbobNoisySpecification(109, 2);
components = evaluateBBOBNoisyDeterministic(instance, [0.5, -0.75]);
actualStream = RandStream('mt19937ar', 'Seed', 0);
expectedStream = RandStream('mt19937ar', 'Seed', 0);

indicatorDraw = rand(expectedStream);
verifyGreaterThanOrEqual(testCase, indicatorDraw, ...
    specification.CauchyProbability);
randn(expectedStream);
randn(expectedStream);

output = bbobNoisySimulator( ...
    [0.5, -0.75], struct('Stream', actualStream), instance);
expectedNoisyRaw = components.rawLandscape + ...
    specification.CauchyAlpha * 1000 + 1.01e-8;

verifyEqual(testCase, output.noisyRaw, expectedNoisyRaw, 'AbsTol', 0);
localVerifyStreamAlignment(testCase, actualStream, expectedStream);
end

function testSeldomCauchyClippingBranch(testCase)
instance = makeBBOBNoisyInstance(109, 2, 1);
specification = bbobNoisySpecification(109, 2);
x = [0.5, -0.75];
components = evaluateBBOBNoisyDeterministic(instance, x);
actualStream = RandStream('mt19937ar', 'Seed', 58685);
expectedStream = RandStream('mt19937ar', 'Seed', 58685);

indicatorDraw = rand(expectedStream);
numeratorDraw = randn(expectedStream);
denominatorDraw = randn(expectedStream);
unclipped = 1000 + numeratorDraw / ...
    (abs(denominatorDraw) + 1e-199);
verifyLessThan(testCase, indicatorDraw, ...
    specification.CauchyProbability);
verifyLessThan(testCase, unclipped, 0);

output = bbobNoisySimulator(x, struct('Stream', actualStream), instance);
verifyEqual(testCase, output.noisyRaw, ...
    components.rawLandscape + 1.01e-8, 'AbsTol', 0);
localVerifyStreamAlignment(testCase, actualStream, expectedStream);
end

function testAllRequiredDrawsOccurBelowThreshold(testCase)
functionIds = 101:130;

for functionId = functionIds
    instance = makeBBOBNoisyInstance(functionId, 5, 1);
    specification = bbobNoisySpecification(functionId, 5);
    actualStream = RandStream('mt19937ar', 'Seed', 3000 + functionId);
    expectedStream = RandStream('mt19937ar', 'Seed', 3000 + functionId);

    expectedNoisyRaw = localExpectedNoisyRaw( ...
        0, specification, expectedStream);
    output = bbobNoisySimulator( ...
        instance.XOpt, struct('Stream', actualStream), instance);

    verifyEqual(testCase, expectedNoisyRaw, 0, 'AbsTol', 0);
    verifyEqual(testCase, output.rawLandscape, 0, 'AbsTol', 0);
    verifyEqual(testCase, output.noisyRaw, 0, 'AbsTol', 0);
    verifyEqual(testCase, output.boundaryPenalty, 0, 'AbsTol', 0);
    verifyEqual(testCase, output.objective, instance.FOpt, 'AbsTol', 0);
    localVerifyStreamAlignment(testCase, actualStream, expectedStream);
end
end

function testPositiveBelowThresholdAndExactThresholdSemantics(testCase)
for functionId = [101, 102, 103, 107, 108, 109]
    specification = bbobNoisySpecification(functionId, 2);
    for rawLandscape = [5e-9, 1e-8]
        actualStream = RandStream( ...
            'mt19937ar', 'Seed', 3500 + functionId);
        expectedStream = RandStream( ...
            'mt19937ar', 'Seed', 3500 + functionId);
        expected = localExpectedNoisyRaw( ...
            rawLandscape, specification, expectedStream);
        actual = applyBBOBNoisyLaw( ...
            rawLandscape, specification, actualStream);

        verifyEqual(testCase, actual, expected, 'AbsTol', 0);
        if rawLandscape < 1e-8
            verifyEqual(testCase, actual, rawLandscape, 'AbsTol', 0);
        else
            verifyNotEqual(testCase, actual, rawLandscape);
        end
        localVerifyStreamAlignment(testCase, actualStream, expectedStream);
    end
end
end

function testNoiseThenPenaltyThenFoptOrdering(testCase)
for functionId = [101, 102, 103, 107, 108, 109]
    instance = makeBBOBNoisyInstance(functionId, 2, 41);
    x = [6, -5.5];
    components = evaluateBBOBNoisyDeterministic(instance, x);
    actualStream = RandStream('mt19937ar', 'Seed', 4100 + functionId);
    expectedStream = RandStream('mt19937ar', 'Seed', 4100 + functionId);
    specification = bbobNoisySpecification(functionId, 2);
    expectedNoisyRaw = localExpectedNoisyRaw( ...
        components.rawLandscape, specification, expectedStream);

    output = bbobNoisySimulator(x, struct('Stream', actualStream), instance);

    verifyEqual(testCase, components.boundaryPenalty, 125, 'AbsTol', 0);
    verifyEqual(testCase, output.noisyRaw, expectedNoisyRaw, 'AbsTol', 0);
    verifyEqual(testCase, output.objective, ...
        expectedNoisyRaw + 125 + instance.FOpt, 'AbsTol', 0);
    localVerifyStreamAlignment(testCase, actualStream, expectedStream);
end
end

function testControlledReplayAndCallerGlobalRngIsolation(testCase)
rng(92031, 'twister');
stateBefore = rng();

for functionId = [101, 102, 103, 107, 108, 109, 125, 126, 127]
    firstProblem = makeBBOBNoisyProblem(functionId, 3, 41, ...
        'GlobalSeed', 8123, 'RNGProtocolId', 'legacy-law-replay');
    secondProblem = makeBBOBNoisyProblem(functionId, 3, 41, ...
        'GlobalSeed', 8123, 'RNGProtocolId', 'legacy-law-replay');
    first = firstProblem.createEvaluationOracle().evaluate( ...
        [0.25, -0.5, 0.75], 3, 'EvaluationId', 7);
    second = secondProblem.createEvaluationOracle().evaluate( ...
        [0.25, -0.5, 0.75], 3, 'EvaluationId', 7);

    verifyEqual(testCase, first.MappedOutputs.objective, ...
        second.MappedOutputs.objective, 'AbsTol', 0);
    verifyEqual(testCase, first.RNGMetadata.seeds, ...
        second.RNGMetadata.seeds, 'AbsTol', 0);
end

verifyEqual(testCase, rng(), stateBefore);
end

function testRngProvenanceAndUnsupportedFamilyBoundary(testCase)
for functionId = 101:130
    problem = makeBBOBNoisyProblem(functionId, 3, 1);
    verifyEqual(testCase, problem.RNGManager.SeedMode, "evaluation");
    verifyTrue(testCase, problem.RNGManager.UseStreams);
    verifyEqual(testCase, problem.RNGManager.SeedDerivationId, ...
        "corrected-exact-v2");
    verifyEqual(testCase, problem.Metadata.observationProtocolVersion, ...
        "rr-6869-three-law-v2");
    verifyEqual(testCase, problem.Metadata.simulatorVersion, ...
        "sbso-bbob-noisy-v2");
end

for functionId = [100, 131]
    verifyError(testCase, @() makeBBOBNoisyProblem(functionId, 2, 1), ...
        'SBSO:BBOBNoisy:InvalidFunctionId');
end
end

function localVerifyObservation(testCase, functionId, dimension, x, seed)
instance = makeBBOBNoisyInstance(functionId, dimension, 1);
specification = bbobNoisySpecification(functionId, dimension);
components = evaluateBBOBNoisyDeterministic(instance, x);
actualStream = RandStream('mt19937ar', 'Seed', seed);
expectedStream = RandStream('mt19937ar', 'Seed', seed);
expectedNoisyRaw = localExpectedNoisyRaw( ...
    components.rawLandscape, specification, expectedStream);

output = bbobNoisySimulator(x, struct('Stream', actualStream), instance);

verifyEqual(testCase, output.noisyRaw, expectedNoisyRaw, 'AbsTol', 0);
verifyEqual(testCase, output.objective, ...
    expectedNoisyRaw + components.boundaryPenalty + components.fopt, ...
    'AbsTol', 0);
localVerifyStreamAlignment(testCase, actualStream, expectedStream);
end

function noisyRaw = localExpectedNoisyRaw(rawLandscape, specification, stream)
switch specification.NoiseModel
    case "gaussian"
        draw = randn(stream);
        transformed = rawLandscape * exp(specification.GaussianBeta * draw);
    case "uniform"
        firstDraw = rand(stream);
        secondDraw = rand(stream);
        transformed = rawLandscape * firstDraw ^ specification.UniformBeta * ...
            max(1, (1e9 / (rawLandscape + 1e-99)) ^ ...
            (specification.UniformAlpha * secondDraw));
    case "seldom-cauchy"
        indicatorDraw = rand(stream);
        numeratorDraw = randn(stream);
        denominatorDraw = randn(stream);
        transformed = rawLandscape + specification.CauchyAlpha * max(0, ...
            1000 + double(indicatorDraw < ...
            specification.CauchyProbability) * numeratorDraw / ...
            (abs(denominatorDraw) + 1e-199));
end

noisyRaw = transformed + 1.01e-8;
if rawLandscape < 1e-8
    noisyRaw = rawLandscape;
end
end

function localVerifyStreamAlignment(testCase, actualStream, expectedStream)
verifyEqual(testCase, actualStream.State, expectedStream.State, 'AbsTol', 0);
verifyEqual(testCase, rand(actualStream), rand(expectedStream), 'AbsTol', 0);
verifyEqual(testCase, randn(actualStream), randn(expectedStream), 'AbsTol', 0);
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
