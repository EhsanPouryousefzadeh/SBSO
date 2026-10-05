function tests = testBBOBNoisyRandomSearchSmoke
%TESTBBOBNOISYRANDOMSEARCHSMOKE Verify the frozen RandomSearch workflow.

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

function testFrozenWorkflowStructureAndAccounting(testCase)
outputs = run_bbob_noisy_random_search();
configuration = outputs.configuration;
problem = outputs.problem;
solver = outputs.solver;
result = outputs.solverResult;

verifyClass(testCase, result, 'sbso.core.SolverResult');
verifyClass(testCase, problem, 'sbso.core.Problem');
verifyClass(testCase, solver, 'sbso.algorithms.RandomSearch');
verifyEqual(testCase, configuration.FunctionId, 101);
verifyEqual(testCase, configuration.Dimension, 2);
verifyEqual(testCase, configuration.InstanceId, 1);
verifyEqual(testCase, configuration.NoiseModel, "gaussian");
verifyEqual(testCase, configuration.NoiseStrength, "moderate");
verifyEqual(testCase, configuration.GaussianBeta, 0.01, 'AbsTol', 0);
verifyEqual(testCase, configuration.ConfigurationPurpose, ...
    "integration-test configuration only");

verifyEqual(testCase, problem.Metadata.functionId, 101);
verifyEqual(testCase, problem.Metadata.dimension, 2);
verifyEqual(testCase, problem.Metadata.bbobInstanceId, 1);
verifyEqual(testCase, problem.Metadata.noiseStrength, "moderate");
verifyEqual(testCase, problem.Metadata.gaussianBeta, 0.01, 'AbsTol', 0);
verifyTrue(testCase, isfield(problem.Metadata, 'xopt'));
verifyTrue(testCase, isfield(problem.Metadata, 'fopt'));
verifyEqual(testCase, problem.DecisionSpace.LowerBound, [-5, -5], ...
    'AbsTol', 0);
verifyEqual(testCase, problem.DecisionSpace.UpperBound, [5, 5], ...
    'AbsTol', 0);

verifyEqual(testCase, solver.NumCandidates, 4);
verifyEqual(testCase, solver.NumReplicationsPerCandidate, 3);
verifyEqual(testCase, solver.MaxOptimisationReplications, 12);
verifyEqual(testCase, solver.MaxCandidateEvaluations, 4);
verifyEqual(testCase, solver.CandidateSeed, 101);
verifyEqual(testCase, result.Options.CandidateSeed, 101);

verifyEqual(testCase, height(outputs.archiveTable), 4);
verifyEqual(testCase, height(outputs.batchesTable), 4);
verifyEqual(testCase, outputs.archiveTable.NumBatches, ones(4, 1));
verifyEqual(testCase, outputs.archiveTable.TotalReplications, 3 * ones(4, 1));
verifyEqual(testCase, outputs.batchesTable.NumReplications, 3 * ones(4, 1));
verifyEqual(testCase, outputs.batchesTable.EvaluationId, (1:4).');
verifyEqual(testCase, result.NumCandidateEvaluations, 4);
verifyEqual(testCase, result.NumReplications, 12);
verifyEqual(testCase, result.NumIterations, 4);

budget = outputs.budgetSummary;
verifyEqual(testCase, budget.maxOptimisationReplications, 12);
verifyEqual(testCase, budget.optimisationReplicationsUsed, 12);
verifyEqual(testCase, budget.optimisationReplicationsRemaining, 0);
verifyEqual(testCase, budget.maxCandidateEvaluations, 4);
verifyEqual(testCase, budget.candidateEvaluationsUsed, 4);
verifyEqual(testCase, budget.candidateEvaluationsRemaining, 0);

records = result.Archive.records();
verifyEqual(testCase, numel(records), 4);
for index = 1:numel(records)
    verifyTrue(testCase, problem.contains(records{index}.X));
    verifyEqual(testCase, records{index}.NumBatches, 1);
    verifyEqual(testCase, records{index}.TotalReplications, 3);
end

trace = outputs.traceTable;
verifyEqual(testCase, height(trace), 4);
verifyEqual(testCase, trace.Iteration, (1:4).');
verifyEqual(testCase, trace.CandidateEvaluationsUsed, (1:4).');
verifyEqual(testCase, trace.OptimisationReplicationsUsed, (3:3:12).');
verifyEqual(testCase, trace.XKey, outputs.archiveTable.XKey);
end

function testProvisionalRecommendationUsesOptimisationEvidence(testCase)
outputs = run_bbob_noisy_random_search();
result = outputs.solverResult;
archive = outputs.archiveTable;
recommendation = outputs.provisionalRecommendation;

verifyTrue(testCase, result.hasIncumbent());
verifyFalse(testCase, result.hasValidationResult());
verifyEmpty(testCase, result.ValidationResult);
verifyEqual(testCase, height(outputs.incumbentTable), 1);
verifyTrue(testCase, any(archive.XKey == string(recommendation.XKey)));
verifyEqual(testCase, outputs.incumbentTable.XKey, ...
    string(recommendation.XKey));
verifyEqual(testCase, recommendation.objectiveEstimate(), ...
    min(archive.ObjectiveEstimate), 'AbsTol', 0);
verifyEqual(testCase, outputs.incumbentTable.ObjectiveEstimate, ...
    recommendation.objectiveEstimate(), 'AbsTol', 0);
verifyEqual(testCase, recommendation.NumBatches, 1);
verifyEqual(testCase, recommendation.TotalReplications, 3);
end

function testSimulationRngProvenance(testCase)
outputs = run_bbob_noisy_random_search();
problem = outputs.problem;
records = outputs.solverResult.Archive.records();

verifyEqual(testCase, problem.RNGManager.GlobalSeed, 202);
verifyEqual(testCase, problem.RNGManager.RNGProtocolId, ...
    "bbob-noisy-random-search-smoke-v1");
verifyEqual(testCase, problem.RNGManager.SeedMode, "evaluation");
verifyTrue(testCase, problem.RNGManager.UseStreams);
verifyEqual(testCase, problem.RNGManager.SeedDerivationId, ...
    "corrected-exact-v2");

for index = 1:numel(records)
    batch = records{index}.Batches{1};
    metadata = batch.RNGMetadata;
    verifyEqual(testCase, metadata.seedMode, "evaluation");
    verifyTrue(testCase, metadata.useStreams);
    verifyEqual(testCase, metadata.rngProtocolId, ...
        "bbob-noisy-random-search-smoke-v1");
    verifyEqual(testCase, metadata.seedDerivationId, ...
        "corrected-exact-v2");
end
end

function testExactDeterministicReplay(testCase)
first = run_bbob_noisy_random_search();
second = run_bbob_noisy_random_search();

archiveVariables = { ...
    'XKey', 'X', 'NumBatches', 'TotalReplications', ...
    'ObjectiveEstimate', 'ObjectiveHalfWidth', 'IsFeasible', ...
    'MaxViolation', 'CompatibilityKey'};
batchVariables = { ...
    'BatchId', 'EvaluationId', 'XKey', 'X', 'NumReplications', ...
    'ObjectiveEstimate', 'ObjectiveHalfWidth', 'IsFeasible', ...
    'MaxViolation', 'CompatibilityKey'};
incumbentVariables = { ...
    'XKey', 'X', 'NumBatches', 'TotalReplications', ...
    'ObjectiveEstimate', 'ObjectiveHalfWidth', 'IsFeasible', ...
    'MaxViolation', 'CompatibilityKey'};

verifyEqual(testCase, first.archiveTable(:, archiveVariables), ...
    second.archiveTable(:, archiveVariables));
verifyEqual(testCase, first.batchesTable(:, batchVariables), ...
    second.batchesTable(:, batchVariables));
verifyEqual(testCase, first.traceTable, second.traceTable);
verifyEqual(testCase, first.incumbentTable(:, incumbentVariables), ...
    second.incumbentTable(:, incumbentVariables));
verifyEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localSimulationSeeds(second.solverResult), 'AbsTol', 0);
verifyEqual(testCase, first.solverResult.NumCandidateEvaluations, ...
    second.solverResult.NumCandidateEvaluations);
verifyEqual(testCase, first.solverResult.NumReplications, ...
    second.solverResult.NumReplications);
verifyEqual(testCase, first.solverResult.TerminationStatus, ...
    second.solverResult.TerminationStatus);
verifyEqual(testCase, localStableBudget(first.budgetSummary), ...
    localStableBudget(second.budgetSummary));
end

function testCandidateSeedChangesOnlyCandidateGeneration(testCase)
first = localRunWithSeeds(101, 202);
second = localRunWithSeeds(102, 202);
firstDecisions = localArchiveDecisions(first.solverResult);
secondDecisions = localArchiveDecisions(second.solverResult);

verifyEqual(testCase, firstDecisions, ...
    localExpectedCandidates(first.problem.DecisionSpace, 4, 101), ...
    'AbsTol', 0);
verifyEqual(testCase, secondDecisions, ...
    localExpectedCandidates(second.problem.DecisionSpace, 4, 102), ...
    'AbsTol', 0);
verifyNotEqual(testCase, firstDecisions, secondDecisions);
verifyEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localSimulationSeeds(second.solverResult), 'AbsTol', 0);
localVerifyStructuralEquality(testCase, first.problem, second.problem);
end

function testSimulationSeedChangesOnlySimulationContexts(testCase)
first = localRunWithSeeds(101, 202);
second = localRunWithSeeds(101, 203);
firstSeeds = localSimulationSeeds(first.solverResult);
secondSeeds = localSimulationSeeds(second.solverResult);

verifyEqual(testCase, localArchiveDecisions(first.solverResult), ...
    localArchiveDecisions(second.solverResult), 'AbsTol', 0);
verifyEqual(testCase, firstSeeds, localExpectedSimulationSeeds(first.problem), ...
    'AbsTol', 0);
verifyEqual(testCase, secondSeeds, ...
    localExpectedSimulationSeeds(second.problem), 'AbsTol', 0);
verifyNotEqual(testCase, firstSeeds, secondSeeds);
localVerifyStructuralEquality(testCase, first.problem, second.problem);
end

function testCallerGlobalRngStateIsUnchanged(testCase)
savedState = rng();
cleanup = onCleanup(@() rng(savedState));
rng(61984, 'twister');
stateBefore = rng();

run_bbob_noisy_random_search();

verifyEqual(testCase, rng(), stateBefore);
end

function testSourceBoundary(testCase)
repoRoot = localRepoRoot();
runnerPath = fullfile( ...
    repoRoot, 'examples', 'bbobNoisy', 'run_bbob_noisy_random_search.m');
solverPath = fullfile( ...
    repoRoot, 'src', '+sbso', '+algorithms', 'RandomSearch.m');
runnerSource = lower(localExecutableSource(runnerPath));
solverSource = lower(localExecutableSource(solverPath));

verifyTrue(testCase, contains(runnerSource, 'makebbobnoisyproblem'));
verifyTrue(testCase, contains(runnerSource, 'sbso.algorithms.randomsearch'));
verifyFalse(testCase, contains(runnerSource, 'bbobnoisysimulator'));
verifyFalse(testCase, contains(runnerSource, 'evaluationoracle'));
verifyEmpty(testCase, regexp(runnerSource, '\<rand\s*\(', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<randn\s*\(', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<rng\s*\(', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<xopt\>', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<fopt\>', 'once'));
verifyFalse(testCase, contains(runnerSource, 'validationprotocol'));
verifyFalse(testCase, contains(runnerSource, 'archivebandsearch'));
verifyFalse(testCase, contains(runnerSource, 'gaussianprocessbo'));
verifyFalse(testCase, contains(runnerSource, 'spsa'));
verifyFalse(testCase, contains(runnerSource, 'writetable'));
verifyFalse(testCase, contains(runnerSource, 'fopen'));
verifyFalse(testCase, contains(runnerSource, 'sbso_public'));
verifyFalse(testCase, contains(runnerSource, 'bbob.v15.03'));
verifyEmpty(testCase, regexp(runnerSource, '[a-z]:[\\/]', 'once'));

verifyTrue(testCase, contains( ...
    solverSource, 'problem.createevaluationoracle'));
verifyTrue(testCase, contains(solverSource, 'oracle.evaluate'));
verifyEmpty(testCase, regexp(solverSource, '\.simulate\s*\(', 'once'));
verifyFalse(testCase, contains(solverSource, 'bbobnoisysimulator'));
end

function outputs = localRunWithSeeds(candidateSeed, globalSeed)
problem = makeBBOBNoisyProblem(101, 2, 1, ...
    'GlobalSeed', globalSeed, ...
    'RNGProtocolId', 'bbob-noisy-random-search-separation-test-v1');
solver = sbso.algorithms.RandomSearch( ...
    'SolverId', 'bbob-noisy-random-search-separation-test-v1', ...
    'NumCandidates', 4, ...
    'NumReplicationsPerCandidate', 3, ...
    'MaxOptimisationReplications', 12, ...
    'MaxCandidateEvaluations', 4, ...
    'CandidateSeed', candidateSeed, ...
    'IncumbentRule', 'feasible-min-objective', ...
    'Verbose', false);

outputs = struct();
outputs.problem = problem;
outputs.solverResult = solver.solve(problem);
end

function decisions = localArchiveDecisions(result)
records = result.Archive.records();
decisions = zeros(numel(records), 2);
for index = 1:numel(records)
    decisions(index, :) = records{index}.X;
end
end

function candidates = localExpectedCandidates(space, count, candidateSeed)
stream = RandStream('mt19937ar', 'Seed', candidateSeed);
candidates = zeros(count, space.Dimension);
for index = 1:count
    candidates(index, :) = space.sample(1, stream);
end
end

function seeds = localSimulationSeeds(result)
records = result.Archive.records();
numReplications = records{1}.Batches{1}.NumReplications;
seeds = zeros(numel(records), numReplications);
for index = 1:numel(records)
    seeds(index, :) = records{index}.Batches{1}.RNGMetadata.seeds;
end
end

function seeds = localExpectedSimulationSeeds(problem)
numCandidates = 4;
numReplications = 3;
seeds = zeros(numCandidates, numReplications);
for evaluationId = 1:numCandidates
    for replication = 1:numReplications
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

function values = localStableBudget(summary)
values = [ ...
    summary.maxOptimisationReplications, ...
    summary.maxCandidateEvaluations, ...
    summary.optimisationReplicationsUsed, ...
    summary.candidateEvaluationsUsed, ...
    summary.optimisationReplicationsRemaining, ...
    summary.candidateEvaluationsRemaining];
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
