function tests = testBBOBNoisyGaussianProcessBOSmoke
%TESTBBOBNOISYGAUSSIANPROCESSBOSMOKE Verify the frozen GPBO workflow.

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

requiredFunctions = localBackendFunctions();
dependencyPaths = strings(size(requiredFunctions));
for index = 1:numel(requiredFunctions)
    dependencyPaths(index) = string(which(requiredFunctions{index}));
end
testCase.TestData.DependencyPaths = dependencyPaths;
testCase.TestData.BackendAvailable = all(strlength(dependencyPaths) > 0);
testCase.TestData.ScientificExecutionPerformed = false;

if ~testCase.TestData.BackendAvailable
    return;
end

savedState = rng();
rngCleanup = onCleanup(@() rng(savedState));
rng(91701, 'twister');
rand(1, 7);
stateBefore = rng();
defaultFirst = run_bbob_noisy_gaussian_process_bo();
testCase.TestData.SuccessfulRunRestoredRng = isequal(rng(), stateBefore);

rng(91702, 'twister');
rand(1, 11);
stateBeforeReplay = rng();
defaultSecond = run_bbob_noisy_gaussian_process_bo();
testCase.TestData.ReplayRunRestoredRng = ...
    isequal(rng(), stateBeforeReplay);

configuration = defaultFirst.configuration;
searchConfiguration = configuration;
searchConfiguration.SearchSeed = configuration.SearchSeed + 1;
globalConfiguration = configuration;
globalConfiguration.GlobalSeed = configuration.GlobalSeed + 1;

testCase.TestData.DefaultFirst = defaultFirst;
testCase.TestData.DefaultSecond = defaultSecond;
testCase.TestData.SearchVariant = ...
    localRunConfiguration(searchConfiguration);
testCase.TestData.GlobalVariantFirst = ...
    localRunConfiguration(globalConfiguration);
testCase.TestData.GlobalVariantSecond = ...
    localRunConfiguration(globalConfiguration);
testCase.TestData.ScientificExecutionPerformed = true;
end

function testOptionalBackendDependencyContract(testCase)
paths = testCase.TestData.DependencyPaths;
verifySize(testCase, paths, [1, 3]);
verifyEqual(testCase, testCase.TestData.BackendAvailable, ...
    all(strlength(paths) > 0));

if testCase.TestData.BackendAvailable
    verifyTrue(testCase, all(strlength(paths) > 0));
    verifyTrue(testCase, ...
        testCase.TestData.ScientificExecutionPerformed);
    return;
end

verifyTrue(testCase, any(strlength(paths) == 0));
verifyFalse(testCase, testCase.TestData.ScientificExecutionPerformed);
problem = makeBBOBNoisyProblem(101, 2, 1, ...
    'GlobalSeed', 808, ...
    'RNGProtocolId', 'bbob-noisy-gaussian-process-bo-smoke-v1');
solver = sbso.algorithms.GaussianProcessBO( ...
    'NumReplicationsPerCandidate', 3, ...
    'MaxOptimisationReplications', 16, ...
    'SearchSeed', 707, ...
    'Verbose', false);

savedState = rng();
rngCleanup = onCleanup(@() rng(savedState));
rng(91700, 'twister');
rand(1, 5);
stateBefore = rng();

verifyError(testCase, @() solver.solve(problem), ...
    'SBSO:GaussianProcessBO:MissingBackendDependency');
verifyEqual(testCase, rng(), stateBefore);
end

function testFrozenWorkflowStructureSemanticsAndAccounting(testCase)
if localVerifyNoScientificExecutionWhenUnavailable(testCase)
    return;
end

outputs = testCase.TestData.DefaultFirst;
configuration = outputs.configuration;
problem = outputs.problem;
solver = outputs.solver;
result = outputs.solverResult;

verifyClass(testCase, problem, 'sbso.core.Problem');
verifyClass(testCase, solver, 'sbso.algorithms.GaussianProcessBO');
verifyClass(testCase, result, 'sbso.core.SolverResult');
verifyEqual(testCase, fieldnames(outputs), localExpectedOutputFields());
localVerifyFrozenConfiguration(testCase, configuration, problem, solver);

verifyEqual(testCase, result.TerminationStatus, "completed");
verifyEqual(testCase, result.NumIterations, 5);
verifyEqual(testCase, result.NumCandidateEvaluations, 5);
verifyEqual(testCase, result.NumReplications, 15);
verifyEqual(testCase, result.Metadata.maxObjectiveEvaluations, 5);
verifyEqual(testCase, result.Metadata.numObjectiveEvaluations, 5);
verifyEqual(testCase, result.Metadata.numSeedPoints, 4);
verifyEqual(testCase, result.Metadata.numSeedEvaluations, 4);
verifyEqual(testCase, result.Metadata.numModelGuidedEvaluations, 1);
verifyEqual(testCase, result.Metadata.unusedOptimisationReplications, 1);
verifyEqual(testCase, result.Metadata.backendName, "MathWorks bayesopt");
verifyEqual(testCase, result.Metadata.acquisitionFunctionName, ...
    "expected-improvement-plus");
verifyFalse(testCase, result.Metadata.isObjectiveDeterministic);
verifyFalse(testCase, result.Metadata.useParallel);
verifyEqual(testCase, result.Metadata.variableTransform, "none");
verifyEqual(testCase, result.Metadata.observationPolicy, ...
    "current-evaluation-batch-sample-mean");
verifyEqual(testCase, result.Metadata.noiseModelScope, "backend-only");
verifyFalse(testCase, ...
    result.Metadata.usesCandidateSpecificObservationVariance);
verifyTrue(testCase, result.Metadata.backendHistoryVerified);

budget = outputs.budgetSummary;
verifyEqual(testCase, budget.maxOptimisationReplications, 16);
verifyEqual(testCase, budget.optimisationReplicationsUsed, 15);
verifyEqual(testCase, budget.optimisationReplicationsRemaining, 1);
verifyEqual(testCase, budget.maxCandidateEvaluations, 5);
verifyEqual(testCase, budget.candidateEvaluationsUsed, 5);
verifyEqual(testCase, budget.candidateEvaluationsRemaining, 0);

batches = localBatchesInEvaluationOrder(result.Archive);
verifyEqual(testCase, result.Archive.numBatches(), 5);
verifyEqual(testCase, numel(batches), 5);
verifyEqual(testCase, height(outputs.batchesTable), 5);
verifyEqual(testCase, ...
    cellfun(@(batch) batch.EvaluationId, batches), 1:5);
verifyEqual(testCase, localBatchIds(batches), ...
    "gpbo_eval_" + compose("%06d", (1:5).'));
verifyEqual(testCase, ...
    cellfun(@(batch) batch.NumReplications, batches), ...
    3 * ones(1, 5));
verifyEqual(testCase, sum(cellfun( ...
    @(batch) batch.NumReplications, batches)), 15);

for index = 1:numel(batches)
    batch = batches{index};
    verifyTrue(testCase, problem.DecisionSpace.contains(batch.X));
    verifySize(testCase, batch.X, [1, 2]);
    verifyEqual(testCase, batch.EvaluationResult.Metadata.algorithm, ...
        "GaussianProcessBO");
    verifyEqual(testCase, ...
        batch.EvaluationResult.Metadata.backendEvaluationIndex, index);
    verifyEqual(testCase, ...
        batch.EvaluationResult.Metadata.isSeedPoint, index <= 4);
    verifyEqual(testCase, ...
        batch.EvaluationResult.Metadata.observationPolicy, ...
        "current-evaluation-batch-sample-mean");
end

trace = outputs.traceTable;
verifyEqual(testCase, trace.Properties.VariableNames, ...
    localExpectedTraceVariables());
verifyEqual(testCase, height(trace), 5);
verifyEqual(testCase, trace.Iteration, (1:5).');
verifyEqual(testCase, trace.CandidateEvaluationsUsed, (1:5).');
verifyEqual(testCase, trace.OptimisationReplicationsUsed, (3:3:15).');
verifyTrue(testCase, all(trace.IsSeedPoint(1:4)));
verifyFalse(testCase, trace.IsSeedPoint(5));
verifyEqual(testCase, trace.BackendEvaluationIndex, (1:5).');

for index = 1:5
    verifyEqual(testCase, trace.X{index}, batches{index}.X, 'AbsTol', 0);
    verifyEqual(testCase, trace.XKey(index), batches{index}.XKey);
    verifyEqual(testCase, trace.ObjectiveEstimate(index), ...
        batches{index}.ObjectiveEstimate, 'AbsTol', 0);
    verifyTrue(testCase, isequaln(trace.ObjectiveHalfWidth(index), ...
        batches{index}.ObjectiveHalfWidth));

    recommendationIndex = trace.RecommendationEvaluationIndex(index);
    verifyLessThanOrEqual(testCase, recommendationIndex, index);
    verifyEqual(testCase, trace.RecommendationX{index}, ...
        trace.X{recommendationIndex}, 'AbsTol', 0);
    verifyEqual(testCase, trace.RecommendationXKey(index), ...
        trace.XKey(recommendationIndex));
    verifyTrue(testCase, result.Archive.contains( ...
        trace.RecommendationX{index}));
end
verifyEqual(testCase, ...
    trace.RecommendationOptimisationReplicationsUsed, ...
    trace.OptimisationReplicationsUsed);
verifyEqual(testCase, trace.RecommendationCriterion, ...
    repmat("min-visited-upper-confidence-interval", height(trace), 1));
verifyTrue(testCase, all(isfinite( ...
    trace.RecommendationCriterionValue)));

verifyTrue(testCase, result.hasIncumbent());
verifyClass(testCase, outputs.provisionalRecommendation, ...
    'sbso.archive.ArchiveRecord');
verifyEqual(testCase, outputs.provisionalRecommendation.XKey, ...
    result.IncumbentRecord.XKey);
verifyEqual(testCase, result.Metadata.recommendationCriterion, ...
    "min-visited-upper-confidence-interval");
verifyGreaterThanOrEqual(testCase, ...
    result.Metadata.recommendationIteration, 1);
verifyLessThanOrEqual(testCase, ...
    result.Metadata.recommendationIteration, 5);
verifyEqual(testCase, ...
    trace.X{result.Metadata.recommendationIteration}, ...
    result.IncumbentX, 'AbsTol', 0);
verifyEqual(testCase, trace.RecommendationX{end}, ...
    result.IncumbentX, 'AbsTol', 0);
verifyEqual(testCase, trace.RecommendationXKey(end), ...
    result.IncumbentXKey);
verifyEqual(testCase, trace.RecommendationEvaluationIndex(end), ...
    result.Metadata.recommendationIteration);
verifyEqual(testCase, trace.RecommendationCriterion(end), ...
    result.Metadata.recommendationCriterion);
verifyEqual(testCase, trace.RecommendationCriterionValue(end), ...
    result.Metadata.recommendationCriterionValue);
verifyEqual(testCase, ...
    trace.RecommendationOptimisationReplicationsUsed(end), ...
    result.NumReplications);
verifyTrue(testCase, result.Archive.contains(result.IncumbentX));
verifyTrue(testCase, any(trace.XKey == result.IncumbentXKey));
verifyFalse(testCase, result.hasValidationResult());
verifyEmpty(testCase, result.ValidationResult);
end

function testSimulationRngProvenance(testCase)
if localVerifyNoScientificExecutionWhenUnavailable(testCase)
    return;
end

outputs = testCase.TestData.DefaultFirst;
problem = outputs.problem;
batches = localBatchesInEvaluationOrder(outputs.solverResult.Archive);

verifyEqual(testCase, problem.RNGManager.GlobalSeed, 808);
verifyEqual(testCase, problem.RNGManager.RNGProtocolId, ...
    "bbob-noisy-gaussian-process-bo-smoke-v1");
verifyEqual(testCase, problem.RNGManager.SeedMode, "evaluation");
verifyTrue(testCase, problem.RNGManager.UseStreams);
verifyEqual(testCase, problem.RNGManager.SeedDerivationId, ...
    "corrected-exact-v2");
verifyEqual(testCase, localSimulationSeeds(outputs.solverResult), ...
    localExpectedSimulationSeeds(problem, 5, 3), 'AbsTol', 0);

for index = 1:numel(batches)
    metadata = batches{index}.RNGMetadata;
    verifyEqual(testCase, metadata.seedMode, "evaluation");
    verifyTrue(testCase, metadata.useStreams);
    verifyEqual(testCase, metadata.rngProtocolId, ...
        "bbob-noisy-gaussian-process-bo-smoke-v1");
    verifyEqual(testCase, metadata.seedDerivationId, ...
        "corrected-exact-v2");
end
end

function testExactReplayAndSuccessfulRngRestoration(testCase)
if localVerifyNoScientificExecutionWhenUnavailable(testCase)
    return;
end

verifyTrue(testCase, testCase.TestData.SuccessfulRunRestoredRng);
verifyTrue(testCase, testCase.TestData.ReplayRunRestoredRng);
localVerifyReplay(testCase, testCase.TestData.DefaultFirst, ...
    testCase.TestData.DefaultSecond);
end

function testSearchSeedChangesBackendSearchOnly(testCase)
if localVerifyNoScientificExecutionWhenUnavailable(testCase)
    return;
end

first = testCase.TestData.DefaultFirst;
second = testCase.TestData.SearchVariant;
firstX = vertcat(first.traceTable.X{:});
secondX = vertcat(second.traceTable.X{:});

verifyEqual(testCase, first.solver.SearchSeed, 707);
verifyEqual(testCase, second.solver.SearchSeed, 708);
verifyFalse(testCase, isequal(firstX(1:4, :), secondX(1:4, :)));
verifyEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localSimulationSeeds(second.solverResult), 'AbsTol', 0);
verifyEqual(testCase, first.problem.RNGManager.GlobalSeed, ...
    second.problem.RNGManager.GlobalSeed);
verifyEqual(testCase, first.problem.RNGManager.RNGProtocolId, ...
    second.problem.RNGManager.RNGProtocolId);
localVerifyStructuralEquality(testCase, first.problem, second.problem);
end

function testSimulationSeedPerturbationUsesAdaptiveSemantics(testCase)
if localVerifyNoScientificExecutionWhenUnavailable(testCase)
    return;
end

first = testCase.TestData.DefaultFirst;
firstReplay = testCase.TestData.DefaultSecond;
second = testCase.TestData.GlobalVariantFirst;
secondReplay = testCase.TestData.GlobalVariantSecond;
firstX = vertcat(first.traceTable.X{:});
secondX = vertcat(second.traceTable.X{:});

verifyEqual(testCase, first.solver.SearchSeed, second.solver.SearchSeed);
verifyEqual(testCase, firstX(1:4, :), secondX(1:4, :), 'AbsTol', 0);
verifyNotEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localSimulationSeeds(second.solverResult));
verifyNotEqual(testCase, localBatchObjectives(first.solverResult), ...
    localBatchObjectives(second.solverResult));
verifyEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localExpectedSimulationSeeds(first.problem, 5, 3), 'AbsTol', 0);
verifyEqual(testCase, localSimulationSeeds(second.solverResult), ...
    localExpectedSimulationSeeds(second.problem, 5, 3), 'AbsTol', 0);
localVerifyStructuralEquality(testCase, first.problem, second.problem);
localVerifyReplay(testCase, first, firstReplay);
localVerifyReplay(testCase, second, secondReplay);
end

function testObjectiveFailureRestoresCallerRng(testCase)
if localVerifyNoScientificExecutionWhenUnavailable(testCase)
    return;
end

space = sbso.space.BoxSpace([-1, -1], [1, 1]);
simulator = sbso.simulation.FunctionSimulator( ...
    @localIntentionalFailure, 'Name', 'gpboFailureSimulator');
problem = sbso.core.Problem( ...
    'Name', 'gpboFailureProblem', ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(output, x, context) output.objective, ...
    'ObjectiveSense', 'minimize', ...
    'Estimator', sbso.estimation.MeanEstimator(), ...
    'RNGManager', sbso.rng.RNGManager(9201, ...
        'SeedMode', 'evaluation', 'UseStreams', true));
solver = sbso.algorithms.GaussianProcessBO( ...
    'NumReplicationsPerCandidate', 1, ...
    'MaxOptimisationReplications', 4, ...
    'SearchSeed', 9202, ...
    'Verbose', false);

savedState = rng();
rngCleanup = onCleanup(@() rng(savedState));
rng(9203, 'twister');
rand(1, 13);
stateBefore = rng();
caughtError = [];
try
    solver.solve(problem);
catch errorObject
    caughtError = errorObject;
end

verifyNotEmpty(testCase, caughtError);
verifyEqual(testCase, caughtError.identifier, ...
    'SBSO:GaussianProcessBO:BackendObjectiveEvaluationFailed');
verifyEqual(testCase, rng(), stateBefore);
end

function testSourceBoundary(testCase)
repoRoot = localRepoRoot();
runnerPath = fullfile(repoRoot, 'examples', 'bbobNoisy', ...
    'run_bbob_noisy_gaussian_process_bo.m');
solverPath = fullfile(repoRoot, 'src', '+sbso', '+algorithms', ...
    'GaussianProcessBO.m');
runnerSource = lower(localExecutableSource(runnerPath));
solverSource = lower(localExecutableSource(solverPath));

verifyTrue(testCase, contains(runnerSource, 'makebbobnoisyproblem'));
verifyTrue(testCase, contains( ...
    runnerSource, 'sbso.algorithms.gaussianprocessbo'));
verifyTrue(testCase, contains(runnerSource, 'solver.solve(problem)'));
verifyFalse(testCase, contains(runnerSource, 'bbobnoisysimulator'));
verifyEmpty(testCase, regexp(runnerSource, '\.simulate\s*\(', 'once'));
verifyFalse(testCase, contains(runnerSource, 'evaluationoracle'));
verifyFalse(testCase, contains(runnerSource, 'bayesopt'));
verifyFalse(testCase, contains(runnerSource, 'optimizablevariable'));
verifyFalse(testCase, contains(runnerSource, 'bestpoint'));
verifyFalse(testCase, contains(runnerSource, 'fitrgp'));
verifyFalse(testCase, contains(runnerSource, 'acquisitionfunction'));
verifyFalse(testCase, contains(runnerSource, 'objectivehalfwidth'));
verifyFalse(testCase, contains(runnerSource, 'validationprotocol'));
verifyEmpty(testCase, regexp(runnerSource, '\<xopt\>', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<fopt\>', 'once'));
verifyFalse(testCase, contains(runnerSource, 'writetable'));
verifyFalse(testCase, contains(runnerSource, 'fopen'));
verifyFalse(testCase, contains(runnerSource, 'sbso_public'));
verifyFalse(testCase, contains(runnerSource, 'bbob.v15.03'));
verifyEmpty(testCase, regexp(runnerSource, '[a-z]:[\\/]', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<rng\s*\(', 'once'));

verifyTrue(testCase, contains( ...
    solverSource, 'problem.createevaluationoracle'));
verifyTrue(testCase, contains(solverSource, 'oracle.evaluate'));
verifyTrue(testCase, contains(solverSource, 'optimizablevariable'));
verifyTrue(testCase, contains(solverSource, ...
    'space.lowerbound(index), space.upperbound(index)'));
verifyEmpty(testCase, regexp(solverSource, '\.simulate\s*\(', 'once'));
verifyFalse(testCase, contains(solverSource, 'bbobnoisysimulator'));
end

function localVerifyFrozenConfiguration(testCase, configuration, problem, solver)
verifyEqual(testCase, configuration.ConfigurationPurpose, ...
    "integration-test configuration only");
verifyEqual(testCase, configuration.FunctionId, 101);
verifyEqual(testCase, configuration.Dimension, 2);
verifyEqual(testCase, configuration.InstanceId, 1);
verifyEqual(testCase, configuration.NoiseModel, "gaussian");
verifyEqual(testCase, configuration.NoiseStrength, "moderate");
verifyEqual(testCase, configuration.GaussianBeta, 0.01, 'AbsTol', 0);

verifyClass(testCase, problem.DecisionSpace, 'sbso.space.BoxSpace');
verifyEqual(testCase, problem.Metadata.functionId, 101);
verifyEqual(testCase, problem.Metadata.dimension, 2);
verifyEqual(testCase, problem.Metadata.bbobInstanceId, 1);
verifyEqual(testCase, problem.Metadata.gaussianBeta, 0.01, 'AbsTol', 0);
verifyEqual(testCase, problem.DecisionSpace.LowerBound, [-5, -5], ...
    'AbsTol', 0);
verifyEqual(testCase, problem.DecisionSpace.UpperBound, [5, 5], ...
    'AbsTol', 0);
verifyEqual(testCase, problem.ObjectiveSense, "minimize");
verifyFalse(testCase, problem.hasConstraints());
verifyEqual(testCase, problem.RNGManager.SeedMode, "evaluation");
verifyTrue(testCase, problem.RNGManager.UseStreams);

verifyEqual(testCase, solver.NumReplicationsPerCandidate, 3);
verifyEqual(testCase, solver.MaxOptimisationReplications, 16);
verifyEqual(testCase, solver.MaxObjectiveEvaluations, 5);
verifyEqual(testCase, solver.SearchSeed, 707);
verifyFalse(testCase, solver.Verbose);
end

function outputs = localRunConfiguration(configuration)
problem = makeBBOBNoisyProblem( ...
    configuration.FunctionId, ...
    configuration.Dimension, ...
    configuration.InstanceId, ...
    'GlobalSeed', configuration.GlobalSeed, ...
    'RNGProtocolId', configuration.RNGProtocolId);
solver = sbso.algorithms.GaussianProcessBO( ...
    'SolverId', configuration.SolverId, ...
    'NumReplicationsPerCandidate', ...
        configuration.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', ...
        configuration.MaxOptimisationReplications, ...
    'SearchSeed', configuration.SearchSeed, ...
    'Verbose', false);
result = solver.solve(problem);

outputs = struct();
outputs.configuration = configuration;
outputs.problem = problem;
outputs.solver = solver;
outputs.solverResult = result;
outputs.provisionalRecommendation = result.incumbentRecord();
outputs.archiveTable = result.archiveTable();
outputs.batchesTable = result.batchesTable();
outputs.traceTable = result.traceTable();
outputs.incumbentTable = result.incumbentTable();
outputs.budgetSummary = result.BudgetSummary;
end

function localVerifyReplay(testCase, first, second)
firstBatches = localBatchesInEvaluationOrder(first.solverResult.Archive);
secondBatches = localBatchesInEvaluationOrder(second.solverResult.Archive);
archiveVariables = { ...
    'XKey', 'X', 'NumBatches', 'TotalReplications', ...
    'ObjectiveEstimate', 'ObjectiveHalfWidth', 'IsFeasible', ...
    'MaxViolation', 'CompatibilityKey'};

verifyEqual(testCase, numel(firstBatches), numel(secondBatches));
for index = 1:numel(firstBatches)
    verifyEqual(testCase, firstBatches{index}.EvaluationId, ...
        secondBatches{index}.EvaluationId);
    verifyEqual(testCase, firstBatches{index}.BatchId, ...
        secondBatches{index}.BatchId);
    verifyEqual(testCase, firstBatches{index}.XKey, ...
        secondBatches{index}.XKey);
    verifyEqual(testCase, firstBatches{index}.X, ...
        secondBatches{index}.X, 'AbsTol', 0);
    verifyEqual(testCase, firstBatches{index}.RNGMetadata.seeds, ...
        secondBatches{index}.RNGMetadata.seeds, 'AbsTol', 0);
    verifyEqual(testCase, firstBatches{index}.ObjectiveEstimate, ...
        secondBatches{index}.ObjectiveEstimate, 'AbsTol', 0);
    verifyTrue(testCase, isequaln( ...
        firstBatches{index}.ObjectiveHalfWidth, ...
        secondBatches{index}.ObjectiveHalfWidth));
end

verifyEqual(testCase, first.archiveTable(:, archiveVariables), ...
    second.archiveTable(:, archiveVariables));
verifyEqual(testCase, first.traceTable, second.traceTable);
verifyEqual(testCase, first.incumbentTable(:, archiveVariables), ...
    second.incumbentTable(:, archiveVariables));
verifyEqual(testCase, first.provisionalRecommendation.XKey, ...
    second.provisionalRecommendation.XKey);
verifyEqual(testCase, first.solverResult.Metadata.recommendationIteration, ...
    second.solverResult.Metadata.recommendationIteration);
verifyEqual(testCase, ...
    first.solverResult.Metadata.recommendationCriterionValue, ...
    second.solverResult.Metadata.recommendationCriterionValue, ...
    'AbsTol', 0);
verifyEqual(testCase, localStableBudget(first.budgetSummary), ...
    localStableBudget(second.budgetSummary));
end

function values = localStableBudget(summary)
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

function ids = localBatchIds(batches)
ids = string(cellfun( ...
    @(batch) batch.BatchId, batches, 'UniformOutput', false));
ids = ids(:);
end

function seeds = localSimulationSeeds(result)
batches = localBatchesInEvaluationOrder(result.Archive);
numReplications = batches{1}.NumReplications;
seeds = zeros(numel(batches), numReplications);
for index = 1:numel(batches)
    seeds(index, :) = batches{index}.RNGMetadata.seeds;
end
end

function objectives = localBatchObjectives(result)
batches = localBatchesInEvaluationOrder(result.Archive);
objectives = cellfun(@(batch) batch.ObjectiveEstimate, batches).';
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

function localVerifyStructuralEquality(testCase, firstProblem, secondProblem)
fields = {'structuralSeed', 'scale', 'rotation', 'linearTransform'};
for index = 1:numel(fields)
    fieldName = fields{index};
    verifyEqual(testCase, firstProblem.Metadata.(fieldName), ...
        secondProblem.Metadata.(fieldName), 'AbsTol', 0);
end
verifyEqual(testCase, firstProblem.Metadata.functionId, ...
    secondProblem.Metadata.functionId);
verifyEqual(testCase, firstProblem.Metadata.dimension, ...
    secondProblem.Metadata.dimension);
verifyEqual(testCase, firstProblem.Metadata.bbobInstanceId, ...
    secondProblem.Metadata.bbobInstanceId);
verifyEqual(testCase, firstProblem.Metadata.gaussianBeta, ...
    secondProblem.Metadata.gaussianBeta, 'AbsTol', 0);
end

function fields = localExpectedOutputFields()
fields = { ...
    'configuration'; ...
    'problem'; ...
    'solver'; ...
    'solverResult'; ...
    'provisionalRecommendation'; ...
    'solverTable'; ...
    'resultTable'; ...
    'incumbentTable'; ...
    'archiveTable'; ...
    'batchesTable'; ...
    'traceTable'; ...
    'budgetSummary'};
end

function names = localExpectedTraceVariables()
names = { ...
    'Iteration', ...
    'CandidateEvaluationsUsed', ...
    'OptimisationReplicationsUsed', ...
    'XKey', ...
    'ObjectiveEstimate', ...
    'ObjectiveHalfWidth', ...
    'IsFeasible', ...
    'MaxViolation', ...
    'X', ...
    'BackendEvaluationIndex', ...
    'IsSeedPoint', ...
    'RecommendationX', ...
    'RecommendationXKey', ...
    'RecommendationEvaluationIndex', ...
    'RecommendationOptimisationReplicationsUsed', ...
    'RecommendationCriterion', ...
    'RecommendationCriterionValue'};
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

function names = localBackendFunctions()
names = {'bayesopt', 'optimizableVariable', 'bestPoint'};
end

function tf = localVerifyNoScientificExecutionWhenUnavailable(testCase)
tf = ~testCase.TestData.BackendAvailable;

if tf
    verifyFalse(testCase, ...
        testCase.TestData.ScientificExecutionPerformed);
else
    verifyTrue(testCase, ...
        testCase.TestData.ScientificExecutionPerformed);
end
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end

function output = localIntentionalFailure(~, ~) %#ok<STOUT>
error('testBBOBNoisyGaussianProcessBO:IntentionalFailure', ...
    'Intentional simulator failure for RNG restoration testing.');
end
