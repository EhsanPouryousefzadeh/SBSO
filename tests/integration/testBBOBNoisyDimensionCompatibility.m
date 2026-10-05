function tests = testBBOBNoisyDimensionCompatibility
%TESTBBOBNOISYDIMENSIONCOMPATIBILITY Verify solver dimension compatibility.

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

dimensions = [2, 5, 10];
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

function testRandomSearchDimensions(testCase)
dimensions = testCase.TestData.Dimensions;
executions = testCase.TestData.Executions.RandomSearch;

for index = 1:numel(dimensions)
    dimension = dimensions(index);
    execution = executions{index};
    first = execution.First;
    result = first.solverResult;

    localVerifyCommonCell(testCase, execution, dimension, ...
        'sbso.algorithms.RandomSearch');
    verifyEqual(testCase, first.solver.NumCandidates, 2);
    verifyEqual(testCase, first.solver.NumReplicationsPerCandidate, 2);
    verifyEqual(testCase, first.solver.MaxOptimisationReplications, 4);
    verifyEqual(testCase, first.solver.MaxCandidateEvaluations, 2);
    verifyEqual(testCase, first.solver.CandidateSeed, 1201);
    verifyEqual(testCase, result.NumIterations, 2);
    verifyEqual(testCase, result.NumCandidateEvaluations, 2);
    verifyEqual(testCase, result.NumReplications, 4);
    localVerifyEvaluatedRecommendation(testCase, result);
end
end

function testArchiveBandSearchDimensions(testCase)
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
    verifyGreaterThan(testCase, result.NumIterations, ...
        result.Metadata.numInitialCandidates);
    verifyEqual(testCase, decisions(1:2, :), ...
        expectedUniform(1:2, :), 'AbsTol', 0);
    verifyNotEqual(testCase, decisions(3, :), ...
        expectedUniform(3, :));
    localVerifyEvaluatedRecommendation(testCase, result);
end
end

function testSPSADimensions(testCase)
dimensions = testCase.TestData.Dimensions;
executions = testCase.TestData.Executions.SPSA;

for index = 1:numel(dimensions)
    dimension = dimensions(index);
    execution = executions{index};
    first = execution.First;
    solver = first.solver;
    result = first.solverResult;
    trace = result.Trace;
    batches = localBatchesInEvaluationOrder(result.Archive);

    localVerifyCommonCell(testCase, execution, dimension, ...
        'sbso.algorithms.SPSA');
    verifyEqual(testCase, solver.InitialPoint, zeros(1, dimension), ...
        'AbsTol', 0);
    verifyEqual(testCase, solver.PerturbationScale, 0.10, 'AbsTol', 0);
    verifyLessThanOrEqual(testCase, ...
        solver.PerturbationScale * sqrt(dimension), 0.5);
    verifyEqual(testCase, solver.NumReplicationsPerPerturbation, 2);
    verifyEqual(testCase, solver.MaxOptimisationReplications, 4);
    verifyEqual(testCase, solver.PerturbationSeed, 1401);
    verifyEqual(testCase, result.NumIterations, 1);
    verifyEqual(testCase, result.NumCandidateEvaluations, 2);
    verifyEqual(testCase, result.NumReplications, 4);
    verifyEqual(testCase, result.Metadata.numCompletePairs, 1);
    verifyEqual(testCase, result.Metadata.pairReplicationCost, 4);
    verifySize(testCase, trace.PerturbationVector{1}, [1, dimension]);
    verifyTrue(testCase, all(ismember( ...
        trace.PerturbationVector{1}, [-1, 1])));
    verifyEqual(testCase, ...
        batches{1}.EvaluationResult.Metadata.perturbationSide, "plus");
    verifyEqual(testCase, ...
        batches{2}.EvaluationResult.Metadata.perturbationSide, "minus");
    verifyEmpty(testCase, result.IncumbentRecord);
    verifySize(testCase, result.IncumbentX, [1, dimension]);
    verifyTrue(testCase, first.problem.DecisionSpace.contains( ...
        result.IncumbentX));
    verifyFalse(testCase, result.Archive.contains(result.IncumbentX));
    verifyTrue(testCase, isnan(result.IncumbentObjectiveEstimate));
    verifyTrue(testCase, isnan(result.IncumbentObjectiveHalfWidth));
end
end

function testGaussianProcessBODimensionsOrDependencyContract(testCase)
dimensions = testCase.TestData.Dimensions;

if ~testCase.TestData.BackendAvailable
    verifyEqual(testCase, ...
        nnz(~cellfun(@isempty, ...
            testCase.TestData.Executions.GaussianProcessBO)), 0);
    for index = 1:numel(dimensions)
        configuration = localConfiguration( ...
            "gaussian-process-bo", dimensions(index));
        [problem, solver] = localBuildCell(configuration);
        savedState = rng();
        rngCleanup = onCleanup(@() rng(savedState));
        rng(950000 + dimensions(index), 'twister');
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
verifyEqual(testCase, nnz(~cellfun(@isempty, executions)), 3);
for index = 1:numel(dimensions)
    dimension = dimensions(index);
    execution = executions{index};
    first = execution.First;
    solver = first.solver;
    result = first.solverResult;
    trace = result.Trace;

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
    verifyTrue(testCase, all(trace.IsSeedPoint(1:4)));
    verifyFalse(testCase, trace.IsSeedPoint(5));
    verifyTrue(testCase, all(cellfun( ...
        @(x) isequal(size(x), [1, dimension]), trace.X)));
    localVerifyEvaluatedRecommendation(testCase, result);
end
end

function testSolverSourceBoundaries(testCase)
repoRoot = localRepoRoot();
solverNames = { ...
    'RandomSearch.m', ...
    'ArchiveBandSearch.m', ...
    'SPSA.m', ...
    'GaussianProcessBO.m'};

for index = 1:numel(solverNames)
    sourcePath = fullfile(repoRoot, 'src', '+sbso', '+algorithms', ...
        solverNames{index});
    source = lower(localExecutableSource(sourcePath));
    verifyTrue(testCase, contains( ...
        source, 'problem.createevaluationoracle'));
    verifyTrue(testCase, contains(source, 'oracle.evaluate'));
    verifyEmpty(testCase, regexp(source, '\.simulate\s*\(', 'once'));
    verifyFalse(testCase, contains(source, 'bbobnoisysimulator'));
end
end

function execution = localExecutePair(solverKey, dimension, ...
        solverIndex, dimensionIndex)
baseCallerSeed = 900000 + 1000 * solverIndex + 10 * dimensionIndex;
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
outputs = localRunCell(solverKey, dimension);
rngPreserved = isequal(rng(), stateBefore);
end

function outputs = localRunCell(solverKey, dimension)
configuration = localConfiguration(solverKey, dimension);
[problem, solver] = localBuildCell(configuration);
solverResult = solver.solve(problem);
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
        solver = sbso.algorithms.SPSA( ...
            'SolverId', configuration.SolverId, ...
            'InitialPoint', zeros(1, configuration.Dimension), ...
            'GainScale', 0.20, ...
            'StabilityConstant', 0, ...
            'PerturbationScale', 0.10, ...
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

    otherwise
        error('testBBOBNoisyDimensionCompatibility:UnknownSolver', ...
            'Unknown solver key: %s.', configuration.SolverKey);
end
end

function configuration = localConfiguration(solverKey, dimension)
tokens = struct( ...
    'random_search', "rs", ...
    'archive_band_search', "abs", ...
    'spsa', "spsa", ...
    'gaussian_process_bo', "gpbo");
fieldName = char(strrep(solverKey, '-', '_'));
token = tokens.(fieldName);
seedBases = struct( ...
    'random_search', 2100, ...
    'archive_band_search', 2200, ...
    'spsa', 2300, ...
    'gaussian_process_bo', 2400);
protocolId = string(sprintf( ...
    'bbob-noisy-dimension-compat-%s-d%d-v1', token, dimension));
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
verifyClass(testCase, space, 'sbso.space.BoxSpace');
verifyClass(testCase, first.solver, solverClass);
verifyClass(testCase, result, 'sbso.core.SolverResult');
verifyEqual(testCase, space.Dimension, dimension);
verifyEqual(testCase, space.LowerBound, -5 * ones(1, dimension), ...
    'AbsTol', 0);
verifyEqual(testCase, space.UpperBound, 5 * ones(1, dimension), ...
    'AbsTol', 0);
verifyEqual(testCase, problem.Metadata.functionId, 101);
verifyEqual(testCase, problem.Metadata.dimension, dimension);
verifyEqual(testCase, problem.Metadata.bbobInstanceId, 1);
verifyEqual(testCase, problem.Metadata.gaussianBeta, 0.01, 'AbsTol', 0);
verifyEqual(testCase, problem.ObjectiveSense, "minimize");
verifyFalse(testCase, problem.hasConstraints());
verifyEqual(testCase, problem.RNGManager.GlobalSeed, ...
    configuration.GlobalSeed);
verifyEqual(testCase, problem.RNGManager.RNGProtocolId, ...
    configuration.RNGProtocolId);
verifyEqual(testCase, problem.RNGManager.SeedMode, "evaluation");
verifyTrue(testCase, problem.RNGManager.UseStreams);
verifyEqual(testCase, problem.RNGManager.SeedDerivationId, ...
    "corrected-exact-v2");
verifyEqual(testCase, numel(batches), result.NumCandidateEvaluations);
verifyEqual(testCase, ...
    cellfun(@(batch) batch.EvaluationId, batches), ...
    1:result.NumCandidateEvaluations);
verifyEqual(testCase, ...
    cellfun(@(batch) batch.NumReplications, batches), ...
    configuration.BatchSize * ones(1, numel(batches)));
verifyEqual(testCase, sum(cellfun( ...
    @(batch) batch.NumReplications, batches)), result.NumReplications);

for index = 1:numel(batches)
    batch = batches{index};
    verifySize(testCase, batch.X, [1, dimension]);
    verifyTrue(testCase, space.contains(batch.X));
    verifyTrue(testCase, isfinite(batch.ObjectiveEstimate));
    verifyEqual(testCase, batch.RNGMetadata.seedMode, "evaluation");
    verifyTrue(testCase, batch.RNGMetadata.useStreams);
    verifyEqual(testCase, batch.RNGMetadata.rngProtocolId, ...
        configuration.RNGProtocolId);
    verifyEqual(testCase, batch.RNGMetadata.seedDerivationId, ...
        "corrected-exact-v2");
end

verifyEqual(testCase, localSimulationSeeds(result), ...
    localExpectedSimulationSeeds( ...
        problem, result.NumCandidateEvaluations, configuration.BatchSize), ...
    'AbsTol', 0);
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
stableArchiveVariables = { ...
    'XKey', 'X', 'NumBatches', 'TotalReplications', ...
    'ObjectiveEstimate', 'ObjectiveHalfWidth', 'IsFeasible', ...
    'MaxViolation', 'CompatibilityKey'};

verifyEqual(testCase, numel(firstBatches), numel(secondBatches));
for index = 1:numel(firstBatches)
    verifyEqual(testCase, firstBatches{index}.EvaluationId, ...
        secondBatches{index}.EvaluationId);
    verifyEqual(testCase, firstBatches{index}.BatchId, ...
        secondBatches{index}.BatchId);
    verifyEqual(testCase, firstBatches{index}.X, ...
        secondBatches{index}.X, 'AbsTol', 0);
    verifyEqual(testCase, firstBatches{index}.XKey, ...
        secondBatches{index}.XKey);
    verifyEqual(testCase, firstBatches{index}.RNGMetadata.seeds, ...
        secondBatches{index}.RNGMetadata.seeds, 'AbsTol', 0);
    verifyEqual(testCase, firstBatches{index}.ObjectiveEstimate, ...
        secondBatches{index}.ObjectiveEstimate, 'AbsTol', 0);
    verifyTrue(testCase, isequaln( ...
        firstBatches{index}.ObjectiveHalfWidth, ...
        secondBatches{index}.ObjectiveHalfWidth));
end

firstArchive = firstResult.archiveTable();
secondArchive = secondResult.archiveTable();
verifyEqual(testCase, firstArchive(:, stableArchiveVariables), ...
    secondArchive(:, stableArchiveVariables));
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
verifyTrue(testCase, isequaln(firstResult.IncumbentObjectiveEstimate, ...
    secondResult.IncumbentObjectiveEstimate));
verifyTrue(testCase, isequaln(firstResult.IncumbentObjectiveHalfWidth, ...
    secondResult.IncumbentObjectiveHalfWidth));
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

function seeds = localSimulationSeeds(result)
batches = localBatchesInEvaluationOrder(result.Archive);
numReplications = batches{1}.NumReplications;
seeds = zeros(numel(batches), numReplications);
for index = 1:numel(batches)
    seeds(index, :) = batches{index}.RNGMetadata.seeds;
end
end

function seeds = localExpectedSimulationSeeds(problem, numEvaluations, batchSize)
seeds = zeros(numEvaluations, batchSize);
for evaluationId = 1:numEvaluations
    for replication = 1:batchSize
        scenarioKey = string(sprintf('scenario_%08d', replication));
        seeds(evaluationId, replication) = problem.RNGManager.seedFor( ...
            evaluationId, replication, scenarioKey);
    end
end
end

function source = localExecutableSource(sourcePath)
text = fileread(sourcePath);
lines = regexp(text, '\r\n|\n|\r', 'split');
keep = true(size(lines));
for index = 1:numel(lines)
    keep(index) = ~startsWith(strtrim(lines{index}), '%');
end
source = strjoin(lines(keep), newline);
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
