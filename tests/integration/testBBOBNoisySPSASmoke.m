function tests = testBBOBNoisySPSASmoke
%TESTBBOBNOISYSPSASMOKE Verify the frozen SPSA workflow.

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
end

function testFrozenWorkflowStructureSemanticsAndAccounting(testCase)
outputs = run_bbob_noisy_spsa();
configuration = outputs.configuration;
problem = outputs.problem;
solver = outputs.solver;
result = outputs.solverResult;

verifyClass(testCase, problem, 'sbso.core.Problem');
verifyClass(testCase, solver, 'sbso.algorithms.SPSA');
verifyClass(testCase, result, 'sbso.core.SolverResult');
localVerifyFrozenConfiguration(testCase, configuration, problem, solver);

verifyEqual(testCase, result.TerminationStatus, "budget-exhausted");
verifyEqual(testCase, result.NumIterations, 4);
verifyEqual(testCase, result.NumCandidateEvaluations, 8);
verifyEqual(testCase, result.NumReplications, 24);
verifyEqual(testCase, result.Metadata.numCompletePairs, 4);
verifyEqual(testCase, result.Metadata.maxCompletePairs, 4);
verifyEqual(testCase, result.Metadata.pairReplicationCost, 6);
verifyEqual(testCase, result.Metadata.unusedOptimisationReplications, 0);
verifyEqual(testCase, result.Metadata.recommendationRule, "final-iterate");

budget = outputs.budgetSummary;
verifyEqual(testCase, budget.maxOptimisationReplications, 24);
verifyEqual(testCase, budget.optimisationReplicationsUsed, 24);
verifyEqual(testCase, budget.optimisationReplicationsRemaining, 0);
verifyEqual(testCase, budget.maxCandidateEvaluations, 8);
verifyEqual(testCase, budget.candidateEvaluationsUsed, 8);
verifyEqual(testCase, budget.candidateEvaluationsRemaining, 0);

batches = localBatchesInEvaluationOrder(result.Archive);
verifyEqual(testCase, numel(batches), 8);
verifyEqual(testCase, height(outputs.batchesTable), 8);
verifyGreaterThanOrEqual(testCase, height(outputs.archiveTable), 1);
verifyLessThanOrEqual(testCase, height(outputs.archiveTable), 8);
verifyEqual(testCase, cellfun(@(batch) batch.EvaluationId, batches), 1:8);
verifyEqual(testCase, localBatchIds(batches), localExpectedBatchIds(4));
verifyEqual(testCase, cellfun(@(batch) batch.NumReplications, batches), ...
    3 * ones(1, 8));
verifyEqual(testCase, sum(cellfun( ...
    @(batch) batch.NumReplications, batches)), 24);

for index = 1:numel(batches)
    verifyTrue(testCase, problem.DecisionSpace.contains(batches{index}.X));
    metadata = batches{index}.EvaluationResult.Metadata;
    pairIndex = ceil(index / 2);
    if mod(index, 2) == 1
        expectedSide = "plus";
    else
        expectedSide = "minus";
    end
    verifyEqual(testCase, metadata.algorithm, "SPSA");
    verifyEqual(testCase, metadata.spsaIteration, pairIndex);
    verifyEqual(testCase, metadata.spsaIterationZeroBased, pairIndex - 1);
    verifyEqual(testCase, metadata.perturbationSide, expectedSide);
end

trace = outputs.traceTable;
verifyEqual(testCase, trace.Properties.VariableNames, ...
    localExpectedTraceVariables());
verifyEqual(testCase, height(trace), 4);
verifyEqual(testCase, trace.Iteration, (1:4).');
verifyEqual(testCase, trace.CandidateEvaluationsUsed, [2; 4; 6; 8]);
verifyEqual(testCase, trace.OptimisationReplicationsUsed, [6; 12; 18; 24]);
verifyTrue(testCase, all(isnan(trace.ObjectiveEstimate)));
verifyTrue(testCase, all(isnan(trace.ObjectiveHalfWidth)));
verifyTrue(testCase, all(isfinite(trace.PlusObjectiveEstimate)));
verifyTrue(testCase, all(isfinite(trace.MinusObjectiveEstimate)));

k = (0:3).';
expectedGain = configuration.GainScale ./ ...
    (configuration.StabilityConstant + k + 1).^configuration.GainExponent;
expectedScale = configuration.PerturbationScale ./ ...
    (k + 1).^configuration.PerturbationExponent;
verifyEqual(testCase, trace.GainValue, expectedGain, 'AbsTol', 1e-14);
verifyEqual(testCase, trace.PerturbationScaleValue, expectedScale, ...
    'AbsTol', 1e-14);
verifyEqual(testCase, cell2mat(trace.PerturbationVector), ...
    localExpectedPerturbations(4, 2, configuration.PerturbationSeed));

finalIterate = trace.X{end};
verifyTrue(testCase, result.hasIncumbent());
verifyEmpty(testCase, result.IncumbentRecord);
verifyEqual(testCase, result.IncumbentX, finalIterate, 'AbsTol', 0);
verifyEqual(testCase, outputs.provisionalRecommendation, finalIterate, ...
    'AbsTol', 0);
verifyTrue(testCase, problem.DecisionSpace.contains(finalIterate));
verifyFalse(testCase, result.Archive.contains(finalIterate));
verifyTrue(testCase, isnan(result.IncumbentObjectiveEstimate));
verifyTrue(testCase, isnan(result.IncumbentObjectiveHalfWidth));
verifyFalse(testCase, result.hasValidationResult());
verifyEmpty(testCase, result.ValidationResult);
end

function testResidualBudgetPreservesPairAtomicity(testCase)
outputs = localRunWithSeeds(505, 606, 26);
result = outputs.solverResult;
budget = outputs.budgetSummary;
batches = localBatchesInEvaluationOrder(result.Archive);

verifyEqual(testCase, result.NumIterations, 4);
verifyEqual(testCase, result.NumCandidateEvaluations, 8);
verifyEqual(testCase, result.NumReplications, 24);
verifyEqual(testCase, result.Metadata.pairReplicationCost, 6);
verifyEqual(testCase, result.Metadata.unusedOptimisationReplications, 2);
verifyEqual(testCase, budget.maxOptimisationReplications, 26);
verifyEqual(testCase, budget.optimisationReplicationsUsed, 24);
verifyEqual(testCase, budget.optimisationReplicationsRemaining, 2);
verifyEqual(testCase, numel(batches), 8);
verifyEqual(testCase, cellfun(@(batch) batch.NumReplications, batches), ...
    3 * ones(1, 8));
verifyEqual(testCase, height(outputs.traceTable), 4);
end

function testSimulationRngProvenance(testCase)
outputs = run_bbob_noisy_spsa();
problem = outputs.problem;
batches = localBatchesInEvaluationOrder(outputs.solverResult.Archive);

verifyEqual(testCase, problem.RNGManager.GlobalSeed, 606);
verifyEqual(testCase, problem.RNGManager.RNGProtocolId, ...
    "bbob-noisy-spsa-smoke-v1");
verifyEqual(testCase, problem.RNGManager.SeedMode, "evaluation");
verifyTrue(testCase, problem.RNGManager.UseStreams);
verifyEqual(testCase, problem.RNGManager.SeedDerivationId, ...
    "corrected-exact-v2");
verifyEqual(testCase, localSimulationSeeds(outputs.solverResult), ...
    localExpectedSimulationSeeds(problem, 8, 3), 'AbsTol', 0);

for index = 1:numel(batches)
    metadata = batches{index}.RNGMetadata;
    verifyEqual(testCase, metadata.seedMode, "evaluation");
    verifyTrue(testCase, metadata.useStreams);
    verifyEqual(testCase, metadata.rngProtocolId, ...
        "bbob-noisy-spsa-smoke-v1");
    verifyEqual(testCase, metadata.seedDerivationId, "corrected-exact-v2");
end
end

function testExactDeterministicReplay(testCase)
first = run_bbob_noisy_spsa();
second = run_bbob_noisy_spsa();

localVerifyReplay(testCase, first, second);
end

function testPerturbationSeedChangesPerturbationPath(testCase)
first = localRunWithSeeds(505, 606, 24);
second = localRunWithSeeds(506, 606, 24);
firstPerturbations = cell2mat(first.traceTable.PerturbationVector);
secondPerturbations = cell2mat(second.traceTable.PerturbationVector);

verifyEqual(testCase, firstPerturbations, ...
    localExpectedPerturbations(4, 2, 505));
verifyEqual(testCase, secondPerturbations, ...
    localExpectedPerturbations(4, 2, 506));
verifyNotEqual(testCase, firstPerturbations, secondPerturbations);
verifyEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localSimulationSeeds(second.solverResult), 'AbsTol', 0);
verifyEqual(testCase, first.solver.InitialPoint, second.solver.InitialPoint, ...
    'AbsTol', 0);
localVerifyStructuralEquality(testCase, first.problem, second.problem);
end

function testSimulationSeedPerturbationUsesAdaptiveSemantics(testCase)
first = localRunWithSeeds(505, 606, 24);
firstReplay = localRunWithSeeds(505, 606, 24);
second = localRunWithSeeds(505, 607, 24);
secondReplay = localRunWithSeeds(505, 607, 24);
firstBatches = localBatchesInEvaluationOrder(first.solverResult.Archive);
secondBatches = localBatchesInEvaluationOrder(second.solverResult.Archive);

verifyEqual(testCase, first.solver.PerturbationSeed, ...
    second.solver.PerturbationSeed);
verifyEqual(testCase, first.solver.InitialPoint, second.solver.InitialPoint, ...
    'AbsTol', 0);
verifyEqual(testCase, first.traceTable.PerturbationVector, ...
    second.traceTable.PerturbationVector);
verifyEqual(testCase, firstBatches{1}.X, secondBatches{1}.X, 'AbsTol', 0);
verifyEqual(testCase, firstBatches{2}.X, secondBatches{2}.X, 'AbsTol', 0);
verifyNotEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localSimulationSeeds(second.solverResult));
verifyEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localExpectedSimulationSeeds(first.problem, 8, 3), 'AbsTol', 0);
verifyEqual(testCase, localSimulationSeeds(second.solverResult), ...
    localExpectedSimulationSeeds(second.problem, 8, 3), 'AbsTol', 0);
verifyNotEqual(testCase, localBatchObjectives(first.solverResult), ...
    localBatchObjectives(second.solverResult));
localVerifyStructuralEquality(testCase, first.problem, second.problem);
localVerifyReplay(testCase, first, firstReplay);
localVerifyReplay(testCase, second, secondReplay);
end

function testCallerGlobalRngStateIsUnchanged(testCase)
savedState = rng();
cleanup = onCleanup(@() rng(savedState));
rng(61984, 'twister');
stateBefore = rng();

run_bbob_noisy_spsa();

verifyEqual(testCase, rng(), stateBefore);
end

function testSourceBoundary(testCase)
repoRoot = localRepoRoot();
runnerPath = fullfile(repoRoot, 'examples', 'bbobNoisy', ...
    'run_bbob_noisy_spsa.m');
solverPath = fullfile(repoRoot, 'src', '+sbso', '+algorithms', 'SPSA.m');
runnerSource = lower(localExecutableSource(runnerPath));
solverSource = lower(localExecutableSource(solverPath));

verifyTrue(testCase, contains(runnerSource, 'makebbobnoisyproblem'));
verifyTrue(testCase, contains(runnerSource, 'sbso.algorithms.spsa'));
verifyTrue(testCase, contains(runnerSource, 'solver.solve(problem)'));
verifyFalse(testCase, contains(runnerSource, 'bbobnoisysimulator'));
verifyEmpty(testCase, regexp(runnerSource, '\.simulate\s*\(', 'once'));
verifyFalse(testCase, contains(runnerSource, 'evaluationoracle'));
verifyFalse(testCase, contains(runnerSource, 'gradientestimate'));
verifyFalse(testCase, contains(runnerSource, 'perturbationvector'));
verifyFalse(testCase, contains(runnerSource, 'randstream'));
verifyEmpty(testCase, regexp(runnerSource, '\<rand\s*\(', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<randn\s*\(', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<rng\s*\(', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<xopt\>', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<fopt\>', 'once'));
verifyFalse(testCase, contains(runnerSource, 'validationprotocol'));
verifyFalse(testCase, contains(runnerSource, 'randomsearch'));
verifyFalse(testCase, contains(runnerSource, 'archivebandsearch'));
verifyFalse(testCase, contains(runnerSource, 'gaussianprocessbo'));
verifyFalse(testCase, contains(runnerSource, 'writetable'));
verifyFalse(testCase, contains(runnerSource, 'fopen'));
verifyFalse(testCase, contains(runnerSource, 'sbso_public'));
verifyFalse(testCase, contains(runnerSource, 'bbob.v15.03'));
verifyEmpty(testCase, regexp(runnerSource, '[a-z]:[\\/]', 'once'));

verifyTrue(testCase, contains( ...
    solverSource, 'problem.createevaluationoracle'));
verifyTrue(testCase, contains(solverSource, 'oracle.evaluate'));
verifyTrue(testCase, contains(solverSource, '2 * obj.numreplicationsperperturbation'));
verifyTrue(testCase, contains(solverSource, 'rand(perturbationstream'));
verifyTrue(testCase, contains(solverSource, 'incumbentobjectiveestimate'));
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

verifyEqual(testCase, solver.InitialPoint, [0, 0], 'AbsTol', 0);
verifyTrue(testCase, problem.DecisionSpace.contains(solver.InitialPoint));
verifyEqual(testCase, solver.GainScale, 0.20, 'AbsTol', 0);
verifyEqual(testCase, solver.StabilityConstant, 0, 'AbsTol', 0);
verifyEqual(testCase, solver.PerturbationScale, 0.10, 'AbsTol', 0);
verifyLessThanOrEqual(testCase, ...
    solver.PerturbationScale * sqrt(problem.DecisionSpace.Dimension), 0.5);
verifyEqual(testCase, solver.GainExponent, 0.602, 'AbsTol', 0);
verifyEqual(testCase, solver.PerturbationExponent, 0.101, 'AbsTol', 0);
verifyGreaterThan(testCase, ...
    solver.GainExponent - solver.PerturbationExponent, 0.5);
verifyEqual(testCase, solver.NumReplicationsPerPerturbation, 3);
verifyEqual(testCase, solver.MaxOptimisationReplications, 24);
verifyEqual(testCase, solver.PerturbationSeed, 505);
verifyFalse(testCase, solver.Verbose);
end

function outputs = localRunWithSeeds(perturbationSeed, globalSeed, budget)
problem = makeBBOBNoisyProblem(101, 2, 1, ...
    'GlobalSeed', globalSeed, ...
    'RNGProtocolId', 'bbob-noisy-spsa-separation-test-v1');
solver = sbso.algorithms.SPSA( ...
    'SolverId', 'bbob-noisy-spsa-separation-test-v1', ...
    'InitialPoint', [0, 0], ...
    'GainScale', 0.20, ...
    'StabilityConstant', 0, ...
    'PerturbationScale', 0.10, ...
    'GainExponent', 0.602, ...
    'PerturbationExponent', 0.101, ...
    'NumReplicationsPerPerturbation', 3, ...
    'MaxOptimisationReplications', budget, ...
    'PerturbationSeed', perturbationSeed, ...
    'Verbose', false);

result = solver.solve(problem);
outputs = struct();
outputs.problem = problem;
outputs.solver = solver;
outputs.solverResult = result;
outputs.provisionalRecommendation = result.IncumbentX;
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
    verifyEqual(testCase, firstBatches{index}.X, secondBatches{index}.X, ...
        'AbsTol', 0);
    verifyEqual(testCase, firstBatches{index}.ObjectiveEstimate, ...
        secondBatches{index}.ObjectiveEstimate, 'AbsTol', 0);
    verifyEqual(testCase, firstBatches{index}.ObjectiveHalfWidth, ...
        secondBatches{index}.ObjectiveHalfWidth, 'AbsTol', 0);
end

verifyEqual(testCase, first.archiveTable(:, archiveVariables), ...
    second.archiveTable(:, archiveVariables));
verifyEqual(testCase, first.traceTable, second.traceTable);
verifyEqual(testCase, first.incumbentTable, second.incumbentTable);
verifyEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localSimulationSeeds(second.solverResult), 'AbsTol', 0);
verifyEqual(testCase, first.provisionalRecommendation, ...
    second.provisionalRecommendation, 'AbsTol', 0);
verifyEqual(testCase, first.solverResult.NumIterations, ...
    second.solverResult.NumIterations);
verifyEqual(testCase, first.solverResult.NumCandidateEvaluations, ...
    second.solverResult.NumCandidateEvaluations);
verifyEqual(testCase, first.solverResult.NumReplications, ...
    second.solverResult.NumReplications);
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

function ids = localExpectedBatchIds(numPairs)
ids = strings(2 * numPairs, 1);
for iteration = 1:numPairs
    ids(2 * iteration - 1) = string(sprintf( ...
        'spsa_iter_%06d_plus', iteration));
    ids(2 * iteration) = string(sprintf( ...
        'spsa_iter_%06d_minus', iteration));
end
end

function perturbations = localExpectedPerturbations(numPairs, dimension, seed)
stream = RandStream('mt19937ar', 'Seed', seed);
perturbations = ones(numPairs, dimension);
for iteration = 1:numPairs
    u = rand(stream, 1, dimension);
    perturbations(iteration, u < 0.5) = -1;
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
fields = {'structuralSeed', 'xopt', 'fopt', 'scale', 'rotation', ...
    'linearTransform'};
for index = 1:numel(fields)
    fieldName = fields{index};
    verifyEqual(testCase, firstProblem.Metadata.(fieldName), ...
        secondProblem.Metadata.(fieldName), 'AbsTol', 0);
end
end

function names = localExpectedTraceVariables()
names = { ...
    'Iteration', 'CandidateEvaluationsUsed', ...
    'OptimisationReplicationsUsed', 'XKey', 'ObjectiveEstimate', ...
    'ObjectiveHalfWidth', 'IsFeasible', 'MaxViolation', 'X', ...
    'PreviousX', 'GradientCentreX', 'PerturbationVector', 'PlusXKey', ...
    'MinusXKey', 'PlusObjectiveEstimate', 'MinusObjectiveEstimate', ...
    'PlusObjectiveHalfWidth', 'MinusObjectiveHalfWidth', ...
    'GradientEstimate', 'GradientNorm', 'GainValue', ...
    'PerturbationScaleValue', 'StepNorm'};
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
