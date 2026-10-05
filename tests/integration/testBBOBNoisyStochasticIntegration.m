function tests = testBBOBNoisyStochasticIntegration
%TESTBBOBNOISYSTOCHASTICINTEGRATION Verify BBOB stochastic integration.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
addTeardown(testCase, @() path(originalPath));

addpath(fullfile(repoRoot, 'src'));
addpath(fullfile(repoRoot, 'examples', 'bbobNoisy'));
end

function testCanonicalNoiseSpecification(testCase)
functionIds = 101:130;
models = repmat(["gaussian", "uniform", "seldom-cauchy"], 1, 10);

for index = 1:numel(functionIds)
    functionId = functionIds(index);
    specification = bbobNoisySpecification(functionId, 5);
    verifyEqual(testCase, specification.FunctionId, functionId);
    verifyEqual(testCase, specification.NoiseModel, models(index));
    if functionId <= 106
        verifyEqual(testCase, specification.NoiseStrength, "moderate");
    else
        verifyEqual(testCase, specification.NoiseStrength, "severe");
    end
end

moderateGaussian = bbobNoisySpecification(101, 5);
severeGaussian = bbobNoisySpecification(107, 5);
moderateUniform = bbobNoisySpecification(102, 5);
severeUniform = bbobNoisySpecification(108, 5);
moderateCauchy = bbobNoisySpecification(103, 5);
severeCauchy = bbobNoisySpecification(109, 5);
verifyEqual(testCase, moderateGaussian.GaussianBeta, 0.01, 'AbsTol', 0);
verifyEqual(testCase, severeGaussian.GaussianBeta, 1, 'AbsTol', 0);
verifyEqual(testCase, moderateUniform.UniformAlpha, ...
    0.01 * (0.49 + 1 / 5), 'AbsTol', 0);
verifyEqual(testCase, moderateUniform.UniformBeta, 0.01, 'AbsTol', 0);
verifyEqual(testCase, severeUniform.UniformAlpha, ...
    0.49 + 1 / 5, 'AbsTol', 0);
verifyEqual(testCase, severeUniform.UniformBeta, 1, 'AbsTol', 0);
verifyEqual(testCase, moderateCauchy.CauchyAlpha, 0.01, 'AbsTol', 0);
verifyEqual(testCase, moderateCauchy.CauchyProbability, 0.05, 'AbsTol', 0);
verifyEqual(testCase, severeCauchy.CauchyAlpha, 1, 'AbsTol', 0);
verifyEqual(testCase, severeCauchy.CauchyProbability, 0.2, 'AbsTol', 0);

verifyError(testCase, @() bbobNoisySpecification(102), ...
    'SBSO:BBOBNoisy:DimensionRequired');
verifyError(testCase, @() bbobNoisySpecification(131, 2), ...
    'SBSO:BBOBNoisy:InvalidFunctionId');
end

function testGaussianObservationUsesDeterministicComponents(testCase)
instance = makeBBOBNoisyInstance(101, 2, 1);
x = [6, -4];
components = evaluateBBOBNoisyDeterministic(instance, x);
actualStream = RandStream('mt19937ar', 'Seed', 731);
expectedStream = RandStream('mt19937ar', 'Seed', 731);
context = struct('Stream', actualStream);

gaussianDraw = randn(expectedStream);
expectedNoisyRaw = components.rawLandscape * exp(0.01 * gaussianDraw) + ...
    1.01e-8;
expectedObjective = expectedNoisyRaw + components.boundaryPenalty + ...
    components.fopt;
output = bbobNoisySimulator(x, context, instance);

verifyEqual(testCase, output.rawLandscape, components.rawLandscape, ...
    'AbsTol', 0);
verifyEqual(testCase, output.boundaryPenalty, components.boundaryPenalty, ...
    'AbsTol', 0);
verifyEqual(testCase, output.fopt, components.fopt, 'AbsTol', 0);
verifyEqual(testCase, output.noisyRaw, expectedNoisyRaw, 'AbsTol', 0);
verifyEqual(testCase, output.objective, expectedObjective, 'AbsTol', 0);
verifyEqual(testCase, randn(actualStream), randn(expectedStream), 'AbsTol', 0);
end

function testOptimumIsUndisturbedAndConsumesGaussianDraw(testCase)
functionIds = [101, 104, 125];

for functionId = functionIds
    instance = makeBBOBNoisyInstance(functionId, 5, 1);
    actualStream = RandStream('mt19937ar', 'Seed', 1901 + functionId);
    referenceStream = RandStream('mt19937ar', 'Seed', 1901 + functionId);
    output = bbobNoisySimulator( ...
        instance.XOpt, struct('Stream', actualStream), instance);
    randn(referenceStream);

    verifyEqual(testCase, output.rawLandscape, 0, 'AbsTol', 0);
    verifyEqual(testCase, output.noisyRaw, 0, 'AbsTol', 0);
    verifyEqual(testCase, output.boundaryPenalty, 0, 'AbsTol', 0);
    verifyEqual(testCase, output.objective, instance.FOpt, 'AbsTol', 0);
    verifyEqual(testCase, randn(actualStream), randn(referenceStream), ...
        'AbsTol', 0);
end
end

function testSimulatorRequiresExplicitStream(testCase)
instance = makeBBOBNoisyInstance(101, 2, 1);

verifyError(testCase, ...
    @() bbobNoisySimulator(instance.XOpt, struct(), instance), ...
    'SBSO:bbobNoisySimulator:MissingStreamContext');
verifyError(testCase, ...
    @() bbobNoisySimulator(instance.XOpt, [], instance), ...
    'SBSO:bbobNoisySimulator:MissingStreamContext');
end

function testSimulatorDoesNotChangeCallerGlobalRng(testCase)
originalState = rng();
cleanup = onCleanup(@() rng(originalState));
rng(98321, 'twister');
stateBefore = rng();
instance = makeBBOBNoisyInstance(110, 2, 1);
stream = RandStream('mt19937ar', 'Seed', 42);

bbobNoisySimulator([0.25, -0.75], struct('Stream', stream), instance);

verifyEqual(testCase, rng(), stateBefore);
end

function testExactReplayForSameProblemConfiguration(testCase)
firstProblem = makeBBOBNoisyProblem(107, 2, 1, ...
    'GlobalSeed', 5501, 'RNGProtocolId', 'bbob-replay-test');
secondProblem = makeBBOBNoisyProblem(107, 2, 1, ...
    'GlobalSeed', 5501, 'RNGProtocolId', 'bbob-replay-test');
firstOracle = firstProblem.createEvaluationOracle();
secondOracle = secondProblem.createEvaluationOracle();
x = [0.5, -0.5];

first = firstOracle.evaluate(x, 4, 'EvaluationId', 17);
second = secondOracle.evaluate(x, 4, 'EvaluationId', 17);

verifyEqual(testCase, first.MappedOutputs.objective, ...
    second.MappedOutputs.objective, 'AbsTol', 0);
verifyEqual(testCase, first.RNGMetadata.seeds, second.RNGMetadata.seeds, ...
    'AbsTol', 0);
verifyEqual(testCase, first.objectiveEstimate(), second.objectiveEstimate(), ...
    'AbsTol', 0);
end

function testDifferentControlledContextsMatchExplicitStreams(testCase)
instance = makeBBOBNoisyInstance(125, 2, 1);
specification = bbobNoisySpecification(125);
x = [0.25, -0.5];
components = evaluateBBOBNoisyDeterministic(instance, x);
seeds = [84, 1204];

for seed = seeds
    actualStream = RandStream('mt19937ar', 'Seed', seed);
    expectedStream = RandStream('mt19937ar', 'Seed', seed);
    gaussianDraw = randn(expectedStream);
    expected = components.rawLandscape * ...
        exp(specification.GaussianBeta * gaussianDraw) + 1.01e-8 + ...
        components.boundaryPenalty + components.fopt;

    output = bbobNoisySimulator( ...
        x, struct('Stream', actualStream), instance);

    verifyEqual(testCase, output.objective, expected, 'AbsTol', 0);
    verifyEqual(testCase, randn(actualStream), randn(expectedStream), ...
        'AbsTol', 0);
end
end

function testProblemFactorySupportsSelectedIdsAndDimensions(testCase)
functionIds = 101:130;
dimensions = [2, 3, 5, 10, 20, 40];

for functionId = functionIds
    for dimension = dimensions
        problem = makeBBOBNoisyProblem(functionId, dimension, 1);
        verifyClass(testCase, problem, 'sbso.core.Problem');
        verifyEqual(testCase, problem.Metadata.functionId, functionId);
        verifyEqual(testCase, problem.Metadata.dimension, dimension);
    end
end
end

function testProblemFactoryRejectsUnsupportedInputs(testCase)
verifyError(testCase, @() makeBBOBNoisyProblem(131, 2, 1), ...
    'SBSO:BBOBNoisy:InvalidFunctionId');
verifyError(testCase, @() makeBBOBNoisyProblem(101, 4, 1), ...
    'SBSO:BBOBNoisy:InvalidDimension');
verifyError(testCase, @() makeBBOBNoisyProblem(101, 2, 0), ...
    'SBSO:BBOBNoisy:InvalidInstanceId');
verifyError(testCase, ...
    @() makeBBOBNoisyProblem(101, 2, 1, 'GlobalSeed', -1), ...
    'SBSO:makeBBOBNoisyProblem:InvalidGlobalSeed');
end

function testProblemContractAndRngConfiguration(testCase)
problem = makeBBOBNoisyProblem(104, 10, 41, ...
    'GlobalSeed', 7654, 'RNGProtocolId', 'bbob-test-protocol');

verifyClass(testCase, problem.DecisionSpace, 'sbso.space.BoxSpace');
verifyEqual(testCase, problem.DecisionSpace.LowerBound, -5 * ones(1, 10), ...
    'AbsTol', 0);
verifyEqual(testCase, problem.DecisionSpace.UpperBound, 5 * ones(1, 10), ...
    'AbsTol', 0);
verifyEqual(testCase, problem.ObjectiveSense, "minimize");
verifyFalse(testCase, problem.hasConstraints());
verifyClass(testCase, problem.Estimator, 'sbso.estimation.MeanEstimator');
verifyEqual(testCase, problem.Estimator.Name, "bbobNoisyMeanEstimator");
verifyClass(testCase, problem.RNGManager, 'sbso.rng.RNGManager');
verifyEqual(testCase, problem.RNGManager.GlobalSeed, 7654, 'AbsTol', 0);
verifyEqual(testCase, problem.RNGManager.RNGProtocolId, ...
    "bbob-test-protocol");
verifyEqual(testCase, problem.RNGManager.SeedMode, "evaluation");
verifyTrue(testCase, problem.RNGManager.UseStreams);
verifyEqual(testCase, problem.RNGManager.SeedDerivationId, ...
    "corrected-exact-v2");
end

function testProblemIdsAreStableAndDistinct(testCase)
problems = { ...
    makeBBOBNoisyProblem(101, 2, 1), ...
    makeBBOBNoisyProblem(107, 2, 1), ...
    makeBBOBNoisyProblem(101, 5, 1), ...
    makeBBOBNoisyProblem(101, 2, 41)};
problemIds = strings(1, numel(problems));

for index = 1:numel(problems)
    problemIds(index) = problems{index}.ProblemId;
end

sameConfiguration = makeBBOBNoisyProblem(101, 2, 1, 'GlobalSeed', 999);
verifyEqual(testCase, numel(unique(problemIds)), numel(problemIds));
verifyEqual(testCase, problems{1}.ProblemId, sameConfiguration.ProblemId);
verifyEqual(testCase, problems{1}.ProblemId, ...
    "bbob-noisy-f101-d2-i1-gaussian-moderate-v2");
end

function testSimulatorIdentitiesDistinguishObservationLaws(testCase)
problems = { ...
    makeBBOBNoisyProblem(101, 2, 1), ...
    makeBBOBNoisyProblem(102, 2, 1), ...
    makeBBOBNoisyProblem(103, 2, 1), ...
    makeBBOBNoisyProblem(107, 2, 1), ...
    makeBBOBNoisyProblem(101, 5, 1), ...
    makeBBOBNoisyProblem(101, 2, 41)};
identities = strings(1, numel(problems));

for index = 1:numel(problems)
    simulator = problems{index}.Simulator;
    identities(index) = string(simulator.Name) + "|" + ...
        string(simulator.Metadata.simulatorVersion);
end

verifyEqual(testCase, numel(unique(identities)), numel(identities));
verifyEqual(testCase, problems{1}.Simulator.Metadata.gaussianBeta, 0.01, ...
    'AbsTol', 0);
verifyEqual(testCase, problems{4}.Simulator.Metadata.gaussianBeta, 1, ...
    'AbsTol', 0);
verifyNotEqual(testCase, problems{1}.Simulator.Name, ...
    problems{2}.Simulator.Name);
end

function testStructuralInstanceIsIndependentOfSimulationSeed(testCase)
first = makeBBOBNoisyProblem(125, 10, 41, 'GlobalSeed', 1);
second = makeBBOBNoisyProblem(125, 10, 41, 'GlobalSeed', 987654);
structuralFields = { ...
    'structuralSeed', 'xopt', 'fopt', 'scale', 'rotation', 'linearTransform'};

for index = 1:numel(structuralFields)
    fieldName = structuralFields{index};
    verifyEqual(testCase, first.Metadata.(fieldName), ...
        second.Metadata.(fieldName), 'AbsTol', 0);
end

differentInstance = makeBBOBNoisyProblem(125, 10, 1, 'GlobalSeed', 1);
verifyNotEqual(testCase, first.Metadata.structuralSeed, ...
    differentInstance.Metadata.structuralSeed);
end

function testProblemMetadataContainsPortableProvenance(testCase)
problem = makeBBOBNoisyProblem(110, 5, 41, ...
    'GlobalSeed', 904, 'RNGProtocolId', 'metadata-test');
metadata = problem.Metadata;
requiredFields = { ...
    'benchmarkFamily', 'functionId', 'functionFamily', 'functionName', ...
    'dimension', 'bbobInstanceId', 'structuralSeed', 'xopt', 'fopt', ...
    'noiseModel', 'gaussianBeta', 'uniformAlpha', 'uniformBeta', ...
    'cauchyAlpha', 'cauchyProbability', 'noiseStrength', 'decisionDomain', ...
    'historicalReference', 'historicalSourceFile', ...
    'historicalSourceFileSHA256', 'historicalArchiveSHA256', ...
    'observationProtocolVersion', 'implementationVersion', ...
    'simulatorVersion', 'simulationGlobalSeed', 'rngProtocolId'};

verifyTrue(testCase, all(isfield(metadata, requiredFields)));
verifyEqual(testCase, metadata.benchmarkFamily, "BBOB-Noisy");
verifyEqual(testCase, metadata.historicalReference, "bboball15.03");
verifyEqual(testCase, metadata.historicalSourceFile, ...
    "matlab/benchmarksnoisy.m");
verifyEqual(testCase, metadata.historicalSourceFileSHA256, ...
    "9852FDD3FDE0C6BBB39D269B2875D5E4B8523254389A68E282CB4E6428D18210");
verifyEqual(testCase, metadata.historicalArchiveSHA256, ...
    "79A271378EEC0DC30E8A467703F40B613A009CFEF4DC32A959B6EFDEF658CE04");
verifyEqual(testCase, metadata.decisionDomain.lowerBound, -5 * ones(1, 5), ...
    'AbsTol', 0);
verifyEqual(testCase, metadata.decisionDomain.upperBound, 5 * ones(1, 5), ...
    'AbsTol', 0);
end

function testOracleEvaluationMatchesIndependentReplay(testCase)
problem = makeBBOBNoisyProblem(104, 2, 1, ...
    'GlobalSeed', 20260924, 'RNGProtocolId', 'oracle-replay-test');
oracle = problem.createEvaluationOracle('StoreRawOutputs', true);
x = [0.2, -0.4];
numReplications = 4;
evaluationId = 29;
result = oracle.evaluate(x, numReplications, 'EvaluationId', evaluationId);
instance = makeBBOBNoisyInstance(104, 2, 1);
components = evaluateBBOBNoisyDeterministic(instance, x);
specification = bbobNoisySpecification(104);
expected = zeros(numReplications, 1);

for replication = 1:numReplications
    stream = RandStream( ...
        char(problem.RNGManager.StreamType), ...
        'Seed', result.RNGMetadata.seeds(replication));
    gaussianDraw = randn(stream);
    expected(replication) = components.rawLandscape * ...
        exp(specification.GaussianBeta * gaussianDraw) + 1.01e-8 + ...
        components.boundaryPenalty + components.fopt;
end

verifyClass(testCase, result, 'sbso.core.EvaluationResult');
verifyEqual(testCase, result.NumReplications, numReplications);
verifyEqual(testCase, result.MappedOutputs.objective, expected, 'AbsTol', 0);
verifyEqual(testCase, result.objectiveEstimate(), mean(expected), 'AbsTol', 0);
verifyTrue(testCase, isfinite(result.ObjectiveResult.Estimate));
verifyTrue(testCase, isfinite(result.ObjectiveResult.Variance));
verifyTrue(testCase, isfinite(result.ObjectiveResult.StandardError));
verifyTrue(testCase, isfinite(result.ObjectiveResult.HalfWidth));
verifyEqual(testCase, result.BatchMetadata.simulatorName, ...
    string(problem.Simulator.Name));
verifyEqual(testCase, result.BatchMetadata.simulatorVersion, ...
    "sbso-bbob-noisy-v2");
verifyEqual(testCase, ...
    result.BatchMetadata.oracleConfig.metadata.functionId, 104);
verifyEqual(testCase, result.RNGMetadata.seedMode, "evaluation");
verifyTrue(testCase, result.RNGMetadata.useStreams);
verifyEqual(testCase, numel(result.RawOutputs), numReplications);
end

function testSingleReplicationPreservesMeanEstimatorContract(testCase)
problem = makeBBOBNoisyProblem(101, 2, 1, 'GlobalSeed', 618);
result = problem.createEvaluationOracle().evaluate([0, 0], 1);

verifyTrue(testCase, isfinite(result.ObjectiveResult.Estimate));
verifyTrue(testCase, isnan(result.ObjectiveResult.Variance));
verifyTrue(testCase, isnan(result.ObjectiveResult.StandardError));
verifyTrue(testCase, isnan(result.ObjectiveResult.HalfWidth));
end

function testArchiveCompatibilityKeysDistinguishBBOBConfigurations(testCase)
base = localEvaluationBatch(makeBBOBNoisyProblem(101, 2, 1), [0, 0]);
differentNoise = localEvaluationBatch( ...
    makeBBOBNoisyProblem(107, 2, 1), [0, 0]);
differentDimension = localEvaluationBatch( ...
    makeBBOBNoisyProblem(101, 5, 1), zeros(1, 5));
differentInstance = localEvaluationBatch( ...
    makeBBOBNoisyProblem(101, 2, 41), [0, 0]);

verifyNotEqual(testCase, base.CompatibilityKey, ...
    differentNoise.CompatibilityKey);
verifyNotEqual(testCase, base.CompatibilityKey, ...
    differentDimension.CompatibilityKey);
verifyNotEqual(testCase, base.CompatibilityKey, ...
    differentInstance.CompatibilityKey);
verifyFalse(testCase, base.isCompatibleWith(differentNoise));
verifyFalse(testCase, base.isCompatibleWith(differentInstance));
end

function testProductionSourceUsesOnlyExplicitObservationStream(testCase)
repoRoot = localRepoRoot();
lawSource = fileread(fullfile( ...
    repoRoot, 'examples', 'bbobNoisy', 'applyBBOBNoisyLaw.m'));
productionFiles = { ...
    'bbobNoisySpecification.m', ...
    'applyBBOBNoisyLaw.m', ...
    'bbobNoisySimulator.m', ...
    'makeBBOBNoisyProblem.m'};
allSource = "";

for index = 1:numel(productionFiles)
    allSource = allSource + newline + string(fileread(fullfile( ...
        repoRoot, 'examples', 'bbobNoisy', productionFiles{index})));
end

explicitGaussianDraws = regexp(lawSource, ...
    '\<randn\s*\(\s*stream\s*\)', 'match');
explicitUniformDraws = regexp(lawSource, ...
    '\<rand\s*\(\s*stream\s*\)', 'match');
sourceWithoutExplicitDraws = regexprep(lawSource, ...
    '\<randn?\s*\(\s*stream\s*\)', '');

verifyEqual(testCase, numel(explicitGaussianDraws), 3);
verifyEqual(testCase, numel(explicitUniformDraws), 3);
verifyEmpty(testCase, regexp(sourceWithoutExplicitDraws, ...
    '\<randn?\s*\(', 'once'));
verifyEmpty(testCase, regexp(allSource, '\<rng\s*\(', 'once'));
verifyFalse(testCase, contains(allSource, 'addpath'));
verifyFalse(testCase, contains(allSource, 'bbob.v15.03'));
verifyFalse(testCase, contains(allSource, 'Test _Example'));
verifyEmpty(testCase, regexp(allSource, '[A-Za-z]:[\\/]', 'once'));
end

function batch = localEvaluationBatch(problem, x)
result = problem.createEvaluationOracle().evaluate(x, 2);
batch = sbso.archive.EvaluationBatch(result);
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
