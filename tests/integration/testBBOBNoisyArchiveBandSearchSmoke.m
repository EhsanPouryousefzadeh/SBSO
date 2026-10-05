function tests = testBBOBNoisyArchiveBandSearchSmoke
%TESTBBOBNOISYARCHIVEBANDSEARCHSMOKE Verify the frozen ABS workflow.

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

function testFrozenWorkflowStructureAccountingAndGuidedSearch(testCase)
outputs = run_bbob_noisy_archive_band_search();
configuration = outputs.configuration;
problem = outputs.problem;
solver = outputs.solver;
result = outputs.solverResult;

verifyClass(testCase, result, 'sbso.core.SolverResult');
verifyClass(testCase, problem, 'sbso.core.Problem');
verifyClass(testCase, solver, 'sbso.algorithms.ArchiveBandSearch');
localVerifyFrozenConfiguration(testCase, configuration, problem, solver);

archive = outputs.archiveTable;
batches = outputs.batchesTable;
trace = outputs.traceTable;

verifyEqual(testCase, result.TerminationStatus, "completed");
verifyEqual(testCase, result.NumIterations, 6);
verifyEqual(testCase, result.NumCandidateEvaluations, 6);
verifyEqual(testCase, result.NumReplications, 18);
verifyEqual(testCase, height(archive), 6);
verifyEqual(testCase, height(batches), 6);
verifyEqual(testCase, height(trace), 6);
verifyEqual(testCase, numel(unique(string(archive.XKey))), 6);

verifyEqual(testCase, archive.NumBatches, ones(6, 1));
verifyEqual(testCase, archive.TotalReplications, 3 * ones(6, 1));
verifyEqual(testCase, batches.NumReplications, 3 * ones(6, 1));
verifyEqual(testCase, batches.EvaluationId, (1:6).');
verifyEqual(testCase, sum(batches.NumReplications), result.NumReplications);

records = result.Archive.records();
verifyEqual(testCase, numel(records), 6);
for index = 1:numel(records)
    verifyTrue(testCase, problem.contains(records{index}.X));
    verifyEqual(testCase, records{index}.NumBatches, 1);
    verifyEqual(testCase, records{index}.TotalReplications, 3);
end

expectedTraceVariables = { ...
    'Iteration', 'CandidateEvaluationsUsed', ...
    'OptimisationReplicationsUsed', 'XKey', 'ObjectiveEstimate', ...
    'ObjectiveHalfWidth', 'IsFeasible', 'MaxViolation'};
verifyEqual(testCase, trace.Properties.VariableNames, expectedTraceVariables);
verifyEqual(testCase, trace.Iteration, (1:6).');
verifyEqual(testCase, trace.CandidateEvaluationsUsed, (1:6).');
verifyEqual(testCase, trace.OptimisationReplicationsUsed, (3:3:18).');
verifyEqual(testCase, trace.XKey, archive.XKey);

decisions = localArchiveDecisions(result);
uniformPrefix = localExpectedUniformCandidates( ...
    problem.DecisionSpace, 3, configuration.CandidateSeed);
verifyEqual(testCase, decisions(1:2, :), uniformPrefix(1:2, :), ...
    'AbsTol', 0);
verifyNotEqual(testCase, decisions(3, :), uniformPrefix(3, :));

metadata = result.Metadata;
verifyEqual(testCase, metadata.numInitialCandidates, 2);
verifyEqual(testCase, metadata.numCandidates, 6);
verifyEqual(testCase, metadata.candidatePoolSize, 8);
verifyEqual(testCase, metadata.candidateSeed, 303);
verifyEqual(testCase, metadata.workflowName, ...
    "bbob-noisy-archive-band-search-smoke-v1");
verifyGreaterThan(testCase, result.NumIterations, ...
    metadata.numInitialCandidates);
verifyEqual(testCase, result.NumIterations - metadata.numInitialCandidates, 4);

budget = outputs.effortSummary;
verifyEqual(testCase, budget.maxOptimisationReplications, 18);
verifyEqual(testCase, budget.optimisationReplicationsUsed, 18);
verifyEqual(testCase, budget.optimisationReplicationsRemaining, 0);
verifyEqual(testCase, budget.maxCandidateEvaluations, 6);
verifyEqual(testCase, budget.candidateEvaluationsUsed, 6);
verifyEqual(testCase, budget.candidateEvaluationsRemaining, 0);
end

function testProvisionalRecommendationUsesOptimisationEvidence(testCase)
outputs = run_bbob_noisy_archive_band_search();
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
verifyEqual(testCase, recommendation.NumBatches, 1);
verifyEqual(testCase, recommendation.TotalReplications, 3);
end

function testSimulationRngProvenance(testCase)
outputs = run_bbob_noisy_archive_band_search();
problem = outputs.problem;
records = outputs.solverResult.Archive.records();

verifyEqual(testCase, problem.RNGManager.GlobalSeed, 404);
verifyEqual(testCase, problem.RNGManager.RNGProtocolId, ...
    "bbob-noisy-archive-band-search-smoke-v1");
verifyEqual(testCase, problem.RNGManager.SeedMode, "evaluation");
verifyTrue(testCase, problem.RNGManager.UseStreams);
verifyEqual(testCase, problem.RNGManager.SeedDerivationId, ...
    "corrected-exact-v2");

for index = 1:numel(records)
    metadata = records{index}.Batches{1}.RNGMetadata;
    verifyEqual(testCase, metadata.seedMode, "evaluation");
    verifyTrue(testCase, metadata.useStreams);
    verifyEqual(testCase, metadata.rngProtocolId, ...
        "bbob-noisy-archive-band-search-smoke-v1");
    verifyEqual(testCase, metadata.seedDerivationId, "corrected-exact-v2");
end
end

function testExactDeterministicReplay(testCase)
first = run_bbob_noisy_archive_band_search();
second = run_bbob_noisy_archive_band_search();

localVerifyReplay(testCase, first, second);
end

function testCandidateSeedPerturbsCandidateGeneration(testCase)
first = localRunWithSeeds(303, 404);
second = localRunWithSeeds(304, 404);
firstDecisions = localArchiveDecisions(first.solverResult);
secondDecisions = localArchiveDecisions(second.solverResult);

verifyEqual(testCase, firstDecisions(1:2, :), ...
    localExpectedUniformCandidates(first.problem.DecisionSpace, 2, 303), ...
    'AbsTol', 0);
verifyEqual(testCase, secondDecisions(1:2, :), ...
    localExpectedUniformCandidates(second.problem.DecisionSpace, 2, 304), ...
    'AbsTol', 0);
verifyNotEqual(testCase, firstDecisions(1:2, :), secondDecisions(1:2, :));
verifyEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localSimulationSeeds(second.solverResult), 'AbsTol', 0);
verifyEqual(testCase, first.solverResult.Metadata.candidateSeed, 303);
verifyEqual(testCase, second.solverResult.Metadata.candidateSeed, 304);
localVerifyStructuralEquality(testCase, first.problem, second.problem);
localVerifyEqualEffort(testCase, first.solverResult, second.solverResult);
end

function testSimulationSeedPerturbationUsesAdaptiveSemantics(testCase)
first = localRunWithSeeds(303, 404);
firstReplay = localRunWithSeeds(303, 404);
second = localRunWithSeeds(303, 405);
secondReplay = localRunWithSeeds(303, 405);
firstDecisions = localArchiveDecisions(first.solverResult);
secondDecisions = localArchiveDecisions(second.solverResult);

verifyEqual(testCase, first.solver.CandidateSeed, second.solver.CandidateSeed);
verifyEqual(testCase, firstDecisions(1:2, :), secondDecisions(1:2, :), ...
    'AbsTol', 0);
verifyNotEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localSimulationSeeds(second.solverResult));
verifyEqual(testCase, localSimulationSeeds(first.solverResult), ...
    localExpectedSimulationSeeds(first.problem, 6, 3), 'AbsTol', 0);
verifyEqual(testCase, localSimulationSeeds(second.solverResult), ...
    localExpectedSimulationSeeds(second.problem, 6, 3), 'AbsTol', 0);
localVerifyStructuralEquality(testCase, first.problem, second.problem);
localVerifyReplay(testCase, first, firstReplay);
localVerifyReplay(testCase, second, secondReplay);
end

function testCallerGlobalRngStateIsUnchanged(testCase)
savedState = rng();
cleanup = onCleanup(@() rng(savedState));
rng(61984, 'twister');
stateBefore = rng();

run_bbob_noisy_archive_band_search();

verifyEqual(testCase, rng(), stateBefore);
end

function testSourceBoundary(testCase)
repoRoot = localRepoRoot();
runnerPath = fullfile(repoRoot, 'examples', 'bbobNoisy', ...
    'run_bbob_noisy_archive_band_search.m');
solverPath = fullfile(repoRoot, 'src', '+sbso', '+algorithms', ...
    'ArchiveBandSearch.m');
runnerSource = lower(localExecutableSource(runnerPath));
solverSource = lower(localExecutableSource(solverPath));

verifyTrue(testCase, contains(runnerSource, 'makebbobnoisyproblem'));
verifyTrue(testCase, contains( ...
    runnerSource, 'sbso.algorithms.archivebandsearch'));
verifyFalse(testCase, contains(runnerSource, 'bbobnoisysimulator'));
verifyEmpty(testCase, regexp(runnerSource, '\.simulate\s*\(', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<rand\s*\(', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<randn\s*\(', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<rng\s*\(', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<xopt\>', 'once'));
verifyEmpty(testCase, regexp(runnerSource, '\<fopt\>', 'once'));
verifyFalse(testCase, contains(runnerSource, 'acquisitionscores'));
verifyFalse(testCase, contains(runnerSource, 'decisiondistances'));
verifyFalse(testCase, contains(runnerSource, 'estimatelipschitzparameter'));
verifyFalse(testCase, contains(runnerSource, 'lowerband'));
verifyFalse(testCase, contains(runnerSource, 'upperband'));
verifyFalse(testCase, contains(runnerSource, 'validationprotocol'));
verifyFalse(testCase, contains(runnerSource, 'randomsearch'));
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
verifyTrue(testCase, contains( ...
    solverSource, 'iteration <= obj.numinitialcandidates'));
verifyTrue(testCase, contains(solverSource, 'obj.buildcandidateset'));
verifyTrue(testCase, contains(solverSource, 'obj.acquisitionscores'));
verifyTrue(testCase, contains(solverSource, 'obj.decisiondistances'));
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

verifyEqual(testCase, problem.Metadata.functionId, 101);
verifyEqual(testCase, problem.Metadata.dimension, 2);
verifyEqual(testCase, problem.Metadata.bbobInstanceId, 1);
verifyEqual(testCase, problem.Metadata.noiseStrength, "moderate");
verifyEqual(testCase, problem.Metadata.gaussianBeta, 0.01, 'AbsTol', 0);
verifyEqual(testCase, problem.DecisionSpace.LowerBound, [-5, -5], ...
    'AbsTol', 0);
verifyEqual(testCase, problem.DecisionSpace.UpperBound, [5, 5], ...
    'AbsTol', 0);

verifyEqual(testCase, solver.NumCandidates, 6);
verifyEqual(testCase, solver.NumInitialCandidates, 2);
verifyEqual(testCase, solver.NumReplicationsPerCandidate, 3);
verifyEqual(testCase, solver.MaxOptimisationReplications, 18);
verifyEqual(testCase, solver.CandidateSeed, 303);
verifyEqual(testCase, solver.CandidatePoolSize, 8);
verifyEqual(testCase, solver.LocalCandidateProbability, 0.75, ...
    'AbsTol', 0);
verifyEqual(testCase, solver.InitialBandFraction, 0.30, 'AbsTol', 0);
verifyEqual(testCase, solver.FinalBandFraction, 0.10, 'AbsTol', 0);
verifyEqual(testCase, solver.EliteFraction, 0.50, 'AbsTol', 0);
verifyEqual(testCase, solver.ExplorationWeight, 0.50, 'AbsTol', 0);
verifyEqual(testCase, solver.ExplorationDecay, 0.95, 'AbsTol', 0);
verifyEqual(testCase, solver.LipschitzInflation, 1.25, 'AbsTol', 0);
verifyEqual(testCase, solver.MinimumLipschitz, 1e-12, 'AbsTol', 0);
verifyFalse(testCase, solver.AllowReevaluation);
verifyEqual(testCase, solver.MaxReplicationsPerPoint, Inf);
verifyEqual(testCase, solver.DuplicateTolerance, 1e-10, 'AbsTol', 0);
verifyEqual(testCase, solver.MaxCandidateGenerationAttempts, 200);
verifyEqual(testCase, solver.IncumbentRule, "feasible-min-objective");
end

function outputs = localRunWithSeeds(candidateSeed, globalSeed)
problem = makeBBOBNoisyProblem(101, 2, 1, ...
    'GlobalSeed', globalSeed, ...
    'RNGProtocolId', 'bbob-noisy-archive-band-search-separation-test-v1');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'SolverId', 'bbob-noisy-archive-band-search-separation-test-v1', ...
    'NumCandidates', 6, ...
    'NumInitialCandidates', 2, ...
    'NumReplicationsPerCandidate', 3, ...
    'MaxOptimisationReplications', 18, ...
    'CandidateSeed', candidateSeed, ...
    'CandidatePoolSize', 8, ...
    'LocalCandidateProbability', 0.75, ...
    'InitialBandFraction', 0.30, ...
    'FinalBandFraction', 0.10, ...
    'EliteFraction', 0.50, ...
    'ExplorationWeight', 0.50, ...
    'ExplorationDecay', 0.95, ...
    'LipschitzInflation', 1.25, ...
    'MinimumLipschitz', 1e-12, ...
    'AllowReevaluation', false, ...
    'IncumbentRule', 'feasible-min-objective');

result = solver.solve(problem);
outputs = struct();
outputs.problem = problem;
outputs.solver = solver;
outputs.solverResult = result;
outputs.archiveTable = result.archiveTable();
outputs.batchesTable = result.batchesTable();
outputs.traceTable = result.traceTable();
outputs.incumbentTable = result.incumbentTable();
outputs.effortSummary = localStableBudget(result);
end

function localVerifyReplay(testCase, first, second)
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
localVerifyEqualEffort(testCase, first.solverResult, second.solverResult);
verifyEqual(testCase, first.solverResult.TerminationStatus, ...
    second.solverResult.TerminationStatus);
verifyEqual(testCase, first.effortSummary, second.effortSummary);
end

function localVerifyEqualEffort(testCase, first, second)
verifyEqual(testCase, first.NumIterations, second.NumIterations);
verifyEqual(testCase, first.NumCandidateEvaluations, ...
    second.NumCandidateEvaluations);
verifyEqual(testCase, first.NumReplications, second.NumReplications);
end

function decisions = localArchiveDecisions(result)
records = result.Archive.records();
decisions = zeros(numel(records), 2);
for index = 1:numel(records)
    decisions(index, :) = records{index}.X;
end
end

function candidates = localExpectedUniformCandidates(space, count, candidateSeed)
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

function seeds = localExpectedSimulationSeeds(problem, numCandidates, batchSize)
seeds = zeros(numCandidates, batchSize);
for evaluationId = 1:numCandidates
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

function budget = localStableBudget(result)
budget = [ ...
    result.NumIterations, ...
    result.NumCandidateEvaluations, ...
    result.NumReplications];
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
