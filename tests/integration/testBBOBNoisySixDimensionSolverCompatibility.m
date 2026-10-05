function tests = testBBOBNoisySixDimensionSolverCompatibility
%TESTBBOBNOISYSIXDIMENSIONSOLVERCOMPATIBILITY Verify solver interoperability.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
originalRng = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRng));
addpath(fullfile(repoRoot, 'scripts'));
setupPath();
addpath(fullfile(repoRoot, 'examples', 'bbobNoisy'));

dimensions = [2, 3, 5, 10, 20, 40];
backendFunctions = {'bayesopt', 'optimizableVariable', 'bestPoint'};
backendAvailable = all(cellfun( ...
    @(name) ~isempty(which(name)), backendFunctions));
executions = struct( ...
    'RandomSearch', {cell(size(dimensions))}, ...
    'ArchiveBandSearch', {cell(size(dimensions))}, ...
    'SPSA', {cell(size(dimensions))}, ...
    'GaussianProcessBO', {cell(size(dimensions))});

solverKeys = ["random-search", "archive-band-search", "spsa"];
solverFields = ["RandomSearch", "ArchiveBandSearch", "SPSA"];
for solverIndex = 1:numel(solverKeys)
    for dimensionIndex = 1:numel(dimensions)
        executions.(solverFields(solverIndex)){dimensionIndex} = ...
            localExecutePair( ...
            solverKeys(solverIndex), dimensions(dimensionIndex), ...
            solverIndex, dimensionIndex);
    end
end

if backendAvailable
    for dimensionIndex = 1:numel(dimensions)
        executions.GaussianProcessBO{dimensionIndex} = ...
            localExecutePair( ...
            "gaussian-process-bo", dimensions(dimensionIndex), ...
            4, dimensionIndex);
    end
end

testCase.TestData.Dimensions = dimensions;
testCase.TestData.BackendAvailable = backendAvailable;
testCase.TestData.Executions = executions;
end

function testRandomSearchSixDimensions(testCase)
dimensions = testCase.TestData.Dimensions;
executions = testCase.TestData.Executions.RandomSearch;

for index = 1:numel(dimensions)
    execution = executions{index};
    solver = execution.First.solver;
    result = execution.First.solverResult;
    localVerifyCommonCell(testCase, execution, dimensions(index), ...
        'sbso.algorithms.RandomSearch');
    verifyEqual(testCase, solver.NumCandidates, 2);
    verifyEqual(testCase, solver.NumReplicationsPerCandidate, 2);
    verifyEqual(testCase, solver.MaxOptimisationReplications, 4);
    verifyEqual(testCase, solver.MaxCandidateEvaluations, 2);
    verifyEqual(testCase, solver.CandidateSeed, 1201);
    verifyEqual(testCase, result.NumIterations, 2);
    verifyEqual(testCase, result.NumCandidateEvaluations, 2);
    verifyEqual(testCase, result.NumReplications, 4);
    localVerifyEvaluatedRecommendation(testCase, result);
end
end

function testArchiveBandSearchSixDimensions(testCase)
dimensions = testCase.TestData.Dimensions;
executions = testCase.TestData.Executions.ArchiveBandSearch;

for index = 1:numel(dimensions)
    dimension = dimensions(index);
    execution = executions{index};
    first = execution.First;
    solver = first.solver;
    result = first.solverResult;
    decisions = localBatchDecisions(result);
    expectedUniform = localExpectedUniformCandidates( ...
        first.problem.DecisionSpace, 3, solver.CandidateSeed);

    localVerifyCommonCell(testCase, execution, dimension, ...
        'sbso.algorithms.ArchiveBandSearch');
    verifyEqual(testCase, solver.NumCandidates, 3);
    verifyEqual(testCase, solver.NumInitialCandidates, 2);
    verifyEqual(testCase, solver.NumReplicationsPerCandidate, 2);
    verifyEqual(testCase, solver.MaxOptimisationReplications, 6);
    verifyEqual(testCase, solver.CandidateSeed, 1301);
    verifyEqual(testCase, solver.CandidatePoolSize, 4);
    verifyEqual(testCase, result.NumIterations, 3);
    verifyEqual(testCase, result.NumCandidateEvaluations, 3);
    verifyEqual(testCase, result.NumReplications, 6);
    verifyEqual(testCase, result.Metadata.numInitialCandidates, 2);
    verifyEqual(testCase, decisions(1:2, :), ...
        expectedUniform(1:2, :), 'AbsTol', 0);
    verifyNotEqual(testCase, decisions(3, :), expectedUniform(3, :));
    localVerifyEvaluatedRecommendation(testCase, result);
end
end

function testSPSASixDimensions(testCase)
dimensions = testCase.TestData.Dimensions;
executions = testCase.TestData.Executions.SPSA;

for index = 1:numel(dimensions)
    dimension = dimensions(index);
    execution = executions{index};
    solver = execution.First.solver;
    result = execution.First.solverResult;
    trace = result.Trace;
    batches = localBatchesInEvaluationOrder(result.Archive);
    expectedScale = min(0.10, 0.5 / sqrt(dimension));

    localVerifyCommonCell(testCase, execution, dimension, ...
        'sbso.algorithms.SPSA');
    verifyEqual(testCase, solver.InitialPoint, zeros(1, dimension), ...
        'AbsTol', 0);
    verifyEqual(testCase, solver.GainScale, 0.20, 'AbsTol', 0);
    verifyEqual(testCase, solver.StabilityConstant, 0, 'AbsTol', 0);
    verifyEqual(testCase, solver.PerturbationScale, expectedScale, ...
        'AbsTol', 1e-15);
    verifyLessThanOrEqual(testCase, ...
        solver.PerturbationScale * sqrt(dimension), 0.5);
    verifyEqual(testCase, solver.GainExponent, 0.602, 'AbsTol', 0);
    verifyEqual(testCase, solver.PerturbationExponent, 0.101, ...
        'AbsTol', 0);
    verifyEqual(testCase, solver.NumReplicationsPerPerturbation, 2);
    verifyEqual(testCase, solver.MaxOptimisationReplications, 4);
    verifyEqual(testCase, solver.PerturbationSeed, 1401);
    verifyEqual(testCase, result.NumIterations, 1);
    verifyEqual(testCase, result.NumCandidateEvaluations, 2);
    verifyEqual(testCase, result.NumReplications, 4);
    verifyEqual(testCase, result.Metadata.numCompletePairs, 1);
    verifyEqual(testCase, result.Metadata.pairReplicationCost, 4);
    verifySize(testCase, trace.X{1}, [1, dimension]);
    verifySize(testCase, trace.PreviousX{1}, [1, dimension]);
    verifySize(testCase, trace.GradientCentreX{1}, [1, dimension]);
    verifySize(testCase, trace.PerturbationVector{1}, [1, dimension]);
    verifySize(testCase, trace.GradientEstimate{1}, [1, dimension]);
    verifyTrue(testCase, all(ismember( ...
        trace.PerturbationVector{1}, [-1, 1])));
    verifyEqual(testCase, ...
        batches{1}.EvaluationResult.Metadata.perturbationSide, "plus");
    verifyEqual(testCase, ...
        batches{2}.EvaluationResult.Metadata.perturbationSide, "minus");
    verifyEmpty(testCase, result.IncumbentRecord);
    verifySize(testCase, result.IncumbentX, [1, dimension]);
    verifyTrue(testCase, execution.First.problem.DecisionSpace.contains( ...
        result.IncumbentX));
    verifyTrue(testCase, isnan(result.IncumbentObjectiveEstimate));
    verifyTrue(testCase, isnan(result.IncumbentObjectiveHalfWidth));
end
end

function testGaussianProcessBOSixDimensionsOrDependencyContract(testCase)
dimensions = testCase.TestData.Dimensions;

if ~testCase.TestData.BackendAvailable
    verifyEqual(testCase, nnz(~cellfun(@isempty, ...
        testCase.TestData.Executions.GaussianProcessBO)), 0);
    for index = 1:numel(dimensions)
        configuration = localConfiguration( ...
            "gaussian-process-bo", dimensions(index));
        [problem, solver] = localBuildCell(configuration);
        savedState = rng();
        rngCleanup = onCleanup(@() rng(savedState));
        rng(970000 + dimensions(index), 'twister');
        rand(1, dimensions(index));
        stateBefore = rng();
        verifyError(testCase, @() solver.solve(problem), ...
            'SBSO:GaussianProcessBO:MissingBackendDependency');
        verifyEqual(testCase, rng(), stateBefore);
        clear rngCleanup;
    end
    return;
end

executions = testCase.TestData.Executions.GaussianProcessBO;
verifyEqual(testCase, nnz(~cellfun(@isempty, executions)), 6);
for index = 1:numel(dimensions)
    dimension = dimensions(index);
    execution = executions{index};
    solver = execution.First.solver;
    result = execution.First.solverResult;

    localVerifyCommonCell(testCase, execution, dimension, ...
        'sbso.algorithms.GaussianProcessBO');
    verifyEqual(testCase, solver.NumReplicationsPerCandidate, 2);
    verifyEqual(testCase, solver.MaxOptimisationReplications, 10);
    verifyEqual(testCase, solver.MaxObjectiveEvaluations, 5);
    verifyEqual(testCase, solver.SearchSeed, 1501);
    verifyEqual(testCase, result.NumIterations, 5);
    verifyEqual(testCase, result.NumCandidateEvaluations, 5);
    verifyEqual(testCase, result.NumReplications, 10);
    verifyEqual(testCase, result.Metadata.numSeedEvaluations, 4);
    verifyEqual(testCase, result.Metadata.numModelGuidedEvaluations, 1);
    verifyTrue(testCase, all(result.Trace.IsSeedPoint(1:4)));
    verifyFalse(testCase, result.Trace.IsSeedPoint(5));
    verifyTrue(testCase, all(cellfun( ...
        @(x) isequal(size(x), [1, dimension]), result.Trace.X)));
    localVerifyEvaluatedRecommendation(testCase, result);
end
end

function testMechanicalSPSAScaleRule(testCase)
dimensions = testCase.TestData.Dimensions;
scales = min(0.10, 0.5 ./ sqrt(dimensions));
verifyEqual(testCase, scales(1:5), 0.10 * ones(1, 5), 'AbsTol', 0);
verifyEqual(testCase, scales(6), 0.5 / sqrt(40), 'AbsTol', 0);
verifyLessThanOrEqual(testCase, scales .* sqrt(dimensions), ...
    0.5 * ones(size(dimensions)));
end

function execution = localExecutePair(solverKey, dimension, ...
        solverIndex, dimensionIndex)
baseCallerSeed = 960000 + 1000 * solverIndex + 10 * dimensionIndex;
[first, firstRngPreserved] = localExecuteOnce( ...
    solverKey, dimension, baseCallerSeed);
[replay, replayRngPreserved] = localExecuteOnce( ...
    solverKey, dimension, baseCallerSeed + 1);
execution = struct( ...
    'First', first, ...
    'Replay', replay, ...
    'FirstRngPreserved', firstRngPreserved, ...
    'ReplayRngPreserved', replayRngPreserved);
end

function [outputs, rngPreserved] = localExecuteOnce( ...
        solverKey, dimension, callerSeed)
rng(callerSeed, 'twister');
rand(1, dimension + 3);
stateBefore = rng();
configuration = localConfiguration(solverKey, dimension);
[problem, solver] = localBuildCell(configuration);
solverResult = solver.solve(problem);
rngPreserved = isequal(rng(), stateBefore);
outputs = struct( ...
    'configuration', configuration, ...
    'problem', problem, ...
    'solver', solver, ...
    'solverResult', solverResult);
end

function [problem, solver] = localBuildCell(configuration)
problem = makeBBOBNoisyProblem(101, configuration.Dimension, 1, ...
    'GlobalSeed', configuration.GlobalSeed, ...
    'RNGProtocolId', configuration.RNGProtocolId);
metadata = struct( ...
    'workflowName', configuration.RNGProtocolId, ...
    'configurationPurpose', "integration-test configuration only");

switch configuration.SolverKey
    case "random-search"
        solver = sbso.algorithms.RandomSearch( ...
            'SolverId', configuration.SolverId, ...
            'NumCandidates', 2, ...
            'NumReplicationsPerCandidate', 2, ...
            'MaxOptimisationReplications', 4, ...
            'MaxCandidateEvaluations', 2, ...
            'CandidateSeed', 1201, ...
            'IncumbentRule', 'feasible-min-objective', ...
            'Verbose', false, ...
            'Metadata', metadata);

    case "archive-band-search"
        solver = sbso.algorithms.ArchiveBandSearch( ...
            'SolverId', configuration.SolverId, ...
            'NumCandidates', 3, ...
            'NumInitialCandidates', 2, ...
            'NumReplicationsPerCandidate', 2, ...
            'MaxOptimisationReplications', 6, ...
            'CandidateSeed', 1301, ...
            'CandidatePoolSize', 4, ...
            'LocalCandidateProbability', 0.75, ...
            'InitialBandFraction', 0.30, ...
            'FinalBandFraction', 0.10, ...
            'EliteFraction', 0.50, ...
            'ExplorationWeight', 0.50, ...
            'ExplorationDecay', 0.95, ...
            'LipschitzInflation', 1.25, ...
            'MinimumLipschitz', 1e-12, ...
            'AllowReevaluation', false, ...
            'MaxReplicationsPerPoint', Inf, ...
            'DuplicateTolerance', 1e-10, ...
            'MaxCandidateGenerationAttempts', 200, ...
            'IncumbentRule', 'feasible-min-objective', ...
            'Metadata', metadata);

    case "spsa"
        scale = min(0.10, 0.5 / sqrt(configuration.Dimension));
        solver = sbso.algorithms.SPSA( ...
            'SolverId', configuration.SolverId, ...
            'InitialPoint', zeros(1, configuration.Dimension), ...
            'GainScale', 0.20, ...
            'StabilityConstant', 0, ...
            'PerturbationScale', scale, ...
            'GainExponent', 0.602, ...
            'PerturbationExponent', 0.101, ...
            'NumReplicationsPerPerturbation', 2, ...
            'MaxOptimisationReplications', 4, ...
            'PerturbationSeed', 1401, ...
            'Verbose', false, ...
            'Metadata', metadata);

    case "gaussian-process-bo"
        solver = sbso.algorithms.GaussianProcessBO( ...
            'SolverId', configuration.SolverId, ...
            'NumReplicationsPerCandidate', 2, ...
            'MaxOptimisationReplications', 10, ...
            'SearchSeed', 1501, ...
            'Verbose', false, ...
            'Metadata', metadata);
end
end

function configuration = localConfiguration(solverKey, dimension)
tokens = struct( ...
    'random_search', "rs", ...
    'archive_band_search', "abs", ...
    'spsa', "spsa", ...
    'gaussian_process_bo', "gpbo");
seedBases = struct( ...
    'random_search', 3100, ...
    'archive_band_search', 3200, ...
    'spsa', 3300, ...
    'gaussian_process_bo', 3400);
fieldName = char(strrep(solverKey, '-', '_'));
protocolId = string(sprintf( ...
    'bbob-noisy-six-dim-compat-%s-d%d-v1', ...
    tokens.(fieldName), dimension));
configuration = struct( ...
    'SolverKey', solverKey, ...
    'Dimension', double(dimension), ...
    'BatchSize', 2, ...
    'GlobalSeed', seedBases.(fieldName) + double(dimension), ...
    'RNGProtocolId', protocolId, ...
    'SolverId', protocolId);
end

function localVerifyCommonCell(testCase, execution, dimension, solverClass)
first = execution.First;
problem = first.problem;
result = first.solverResult;
configuration = first.configuration;
space = problem.DecisionSpace;
batches = localBatchesInEvaluationOrder(result.Archive);

verifyClass(testCase, problem, 'sbso.core.Problem');
verifyClass(testCase, first.solver, solverClass);
verifyClass(testCase, result, 'sbso.core.SolverResult');
verifyEqual(testCase, space.Dimension, dimension);
verifyEqual(testCase, space.LowerBound, -5 * ones(1, dimension), ...
    'AbsTol', 0);
verifyEqual(testCase, space.UpperBound, 5 * ones(1, dimension), ...
    'AbsTol', 0);
verifyEqual(testCase, problem.Metadata.functionId, 101);
verifyEqual(testCase, problem.Metadata.functionFamily, "sphere");
verifyEqual(testCase, problem.Metadata.noiseModel, "gaussian");
verifyEqual(testCase, problem.Metadata.noiseStrength, "moderate");
verifyEqual(testCase, problem.Metadata.dimension, dimension);
verifyEqual(testCase, problem.Metadata.bbobInstanceId, 1);
verifyFalse(testCase, problem.hasConstraints());
verifyEqual(testCase, problem.RNGManager.GlobalSeed, ...
    configuration.GlobalSeed);
verifyEqual(testCase, problem.RNGManager.RNGProtocolId, ...
    configuration.RNGProtocolId);
verifyEqual(testCase, numel(batches), result.NumCandidateEvaluations);
verifyEqual(testCase, height(result.Trace), result.NumIterations);
verifyEqual(testCase, result.Trace.CandidateEvaluationsUsed(end), ...
    result.NumCandidateEvaluations);
verifyEqual(testCase, result.Trace.OptimisationReplicationsUsed(end), ...
    result.NumReplications);
verifyEqual(testCase, ...
    cellfun(@(batch) batch.EvaluationId, batches), ...
    1:result.NumCandidateEvaluations);
verifyEqual(testCase, ...
    cellfun(@(batch) batch.NumReplications, batches), ...
    configuration.BatchSize * ones(1, numel(batches)));
verifyEqual(testCase, sum(cellfun( ...
    @(batch) batch.NumReplications, batches)), result.NumReplications);

batchKeys = strings(1, numel(batches));
for index = 1:numel(batches)
    batch = batches{index};
    batchKeys(index) = batch.XKey;
    verifySize(testCase, batch.X, [1, dimension]);
    verifyTrue(testCase, space.contains(batch.X));
    verifyEqual(testCase, numel(batch.RNGMetadata.seeds), ...
        configuration.BatchSize);
end
if isa(first.solver, 'sbso.algorithms.SPSA')
    verifyTrue(testCase, all(ismember(result.Trace.PlusXKey, batchKeys)));
    verifyTrue(testCase, all(ismember(result.Trace.MinusXKey, batchKeys)));
else
    verifyTrue(testCase, all(ismember(result.Trace.XKey, batchKeys)));
end

verifyFalse(testCase, result.hasValidationResult());
verifyEmpty(testCase, result.ValidationResult);
verifyTrue(testCase, execution.FirstRngPreserved);
verifyTrue(testCase, execution.ReplayRngPreserved);
localVerifyReplay(testCase, execution.First, execution.Replay);
end

function localVerifyEvaluatedRecommendation(testCase, result)
verifyTrue(testCase, result.hasIncumbent());
verifyClass(testCase, result.IncumbentRecord, ...
    'sbso.archive.ArchiveRecord');
verifyTrue(testCase, result.Archive.contains(result.IncumbentX));
verifyTrue(testCase, isfinite(result.IncumbentObjectiveEstimate));
verifyTrue(testCase, any(result.Trace.XKey == result.IncumbentXKey));
end

function localVerifyReplay(testCase, first, second)
firstResult = first.solverResult;
secondResult = second.solverResult;
firstBatches = localBatchesInEvaluationOrder(firstResult.Archive);
secondBatches = localBatchesInEvaluationOrder(secondResult.Archive);

verifyEqual(testCase, numel(firstBatches), numel(secondBatches));
for index = 1:numel(firstBatches)
    verifyEqual(testCase, firstBatches{index}.EvaluationId, ...
        secondBatches{index}.EvaluationId);
    verifyEqual(testCase, firstBatches{index}.X, ...
        secondBatches{index}.X, 'AbsTol', 0);
    verifyEqual(testCase, firstBatches{index}.XKey, ...
        secondBatches{index}.XKey);
    verifyEqual(testCase, firstBatches{index}.RNGMetadata.seeds, ...
        secondBatches{index}.RNGMetadata.seeds, 'AbsTol', 0);
    verifyEqual(testCase, firstBatches{index}.ObjectiveEstimate, ...
        secondBatches{index}.ObjectiveEstimate, 'AbsTol', 0);
end
verifyEqual(testCase, firstResult.Trace, secondResult.Trace);
verifyEqual(testCase, firstResult.NumIterations, secondResult.NumIterations);
verifyEqual(testCase, firstResult.NumCandidateEvaluations, ...
    secondResult.NumCandidateEvaluations);
verifyEqual(testCase, firstResult.NumReplications, ...
    secondResult.NumReplications);
verifyEqual(testCase, firstResult.IncumbentX, ...
    secondResult.IncumbentX, 'AbsTol', 0);
verifyEqual(testCase, firstResult.IncumbentXKey, ...
    secondResult.IncumbentXKey);
verifyEqual(testCase, localStableBudget(firstResult.BudgetSummary), ...
    localStableBudget(secondResult.BudgetSummary));
end

function values = localStableBudget(summary)
if isempty(fieldnames(summary))
    values = [];
    return;
end
values = [ ...
    summary.maxOptimisationReplications, ...
    summary.maxCandidateEvaluations, ...
    summary.optimisationReplicationsUsed, ...
    summary.candidateEvaluationsUsed, ...
    summary.optimisationReplicationsRemaining, ...
    summary.candidateEvaluationsRemaining];
end

function batches = localBatchesInEvaluationOrder(archive)
records = archive.records();
batches = cell(1, 0);
for recordIndex = 1:numel(records)
    batches = [batches, records{recordIndex}.Batches]; %#ok<AGROW>
end
evaluationIds = cellfun(@(batch) batch.EvaluationId, batches);
[~, order] = sort(evaluationIds);
batches = batches(order);
end

function decisions = localBatchDecisions(result)
batches = localBatchesInEvaluationOrder(result.Archive);
rows = cellfun(@(batch) batch.X, batches, 'UniformOutput', false);
decisions = vertcat(rows{:});
end

function candidates = localExpectedUniformCandidates(space, count, seed)
stream = RandStream('mt19937ar', 'Seed', seed);
candidates = zeros(count, space.Dimension);
for index = 1:count
    candidates(index, :) = space.sample(1, stream);
end
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
