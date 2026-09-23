function tests = testInventorySSArchiveBandSearchSmoke
%TESTINVENTORYSSARCHIVEBANDSEARCHSMOKE Inventory search integration tests.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
addTeardown(testCase, @() path(originalPath));
addpath(fullfile(repoRoot, 'src'));
addpath(fullfile(repoRoot, 'examples', 'inventorySS'));
end

function testWorkflowAndExactReplay(testCase)
first = run_inventory_ss_archive_band_search();
second = run_inventory_ss_archive_band_search();

localVerifyRun(testCase, first);
localVerifyRun(testCase, second);
localVerifyExactReplay(testCase, first, second);
end

function testWorkflowAndSolverRetainArchitecturalBoundaries(testCase)
repoRoot = localRepoRoot();
workflowSource = fileread(fullfile(repoRoot, 'examples', 'inventorySS', ...
    'run_inventory_ss_archive_band_search.m'));
solverSource = fileread(fullfile(repoRoot, 'src', '+sbso', ...
    '+algorithms', 'ArchiveBandSearch.m'));

preflightPosition = strfind(workflowSource, ...
    'sbso.rng.preflightRNGSchedule');
solvePosition = strfind(workflowSource, 'solver.solve(problem)');

verifyNotEmpty(testCase, preflightPosition);
verifyNotEmpty(testCase, solvePosition);
verifyLessThan(testCase, preflightPosition(1), solvePosition(1));
verifyFalse(testCase, contains(workflowSource, 'inventorySSSimulator'));
verifyTrue(testCase, contains(solverSource, ...
    'problem.createEvaluationOracle'));
verifyTrue(testCase, contains(solverSource, 'oracle.evaluate'));
verifyFalse(testCase, contains(solverSource, 'Simulator.simulate'));
verifyFalse(testCase, contains(solverSource, ...
    'problem.Simulator.simulate'));
verifyTrue(testCase, contains(solverSource, ...
    'iteration <= obj.NumInitialCandidates'));
verifyTrue(testCase, contains(solverSource, 'buildCandidateSet'));
verifyTrue(testCase, contains(solverSource, 'acquisitionScores'));
verifyTrue(testCase, contains(solverSource, 'createBudgetController'));
verifyTrue(testCase, contains(solverSource, 'budget.canEvaluate'));
verifyTrue(testCase, contains(solverSource, 'budget.consume'));
end

function localVerifyRun(testCase, outputs)
verifyTrue(testCase, isstruct(outputs) && isscalar(outputs));
verifyClass(testCase, outputs.solverResult, 'sbso.core.SolverResult');
verifyClass(testCase, outputs.archive, 'sbso.archive.EvaluationArchive');
verifyTrue(testCase, istable(outputs.trace));
verifyTrue(testCase, isstruct(outputs.budgetSummary));
verifyTrue(testCase, isstruct(outputs.guidedSearchSummary));
verifyTrue(testCase, isstruct(outputs.rngPreflight));
verifyTrue(testCase, isstruct(outputs.rngExecutionAudit));

configuration = outputs.configuration;
verifyEqual(testCase, configuration.GlobalSeed, 314159);
verifyEqual(testCase, configuration.NumCandidates, 4);
verifyEqual(testCase, configuration.NumInitialCandidates, 2);
verifyEqual(testCase, configuration.NumReplicationsPerCandidate, 2);
verifyEqual(testCase, configuration.MaxOptimisationReplications, 8);
verifyEqual(testCase, configuration.CandidateSeed, 202);
verifyEqual(testCase, configuration.CandidatePoolSize, 4);
verifyEqual(testCase, configuration.LocalCandidateProbability, 1);
verifyFalse(testCase, configuration.AllowReevaluation);
verifyEqual(testCase, string(configuration.IncumbentRule), ...
    "feasible-min-objective");

preflight = outputs.rngPreflight;
verifyTrue(testCase, preflight.Passed);
verifyEqual(testCase, preflight.Summary.TotalPlannedContexts, 8);
verifyEqual(testCase, preflight.Summary.IndependentContexts, 8);
verifyEqual(testCase, preflight.Summary.UniqueStreamSeedPairs, 8);
verifyEqual(testCase, preflight.Summary.AccidentalCollisionGroups, 0);
verifyEqual(testCase, preflight.Summary.AccidentalCollisionPairs, 0);
verifyEqual(testCase, preflight.Summary.InvalidSharingGroups, 0);
verifyEqual(testCase, unique(preflight.ContextTable.EvaluationId), ...
    (1:4).');
verifyEqual(testCase, unique(preflight.ContextTable.ReplicationIndex), ...
    (1:2).');

executionAudit = outputs.rngExecutionAudit;
verifyTrue(testCase, executionAudit.Passed);
verifyEqual(testCase, executionAudit.PlannedContexts, 8);
verifyEqual(testCase, executionAudit.ActualContexts, 8);
verifyEqual(testCase, executionAudit.MatchedContexts, 8);
verifyEqual(testCase, executionAudit.UnusedReservedContexts, 0);

result = outputs.solverResult;
verifyEqual(testCase, string(result.TerminationStatus), "completed");
verifyEqual(testCase, result.NumIterations, 4);
verifyEqual(testCase, result.NumCandidateEvaluations, 4);
verifyEqual(testCase, result.NumReplications, 8);
verifyFalse(testCase, result.hasValidationResult());
verifyTrue(testCase, result.hasArchive());
verifyTrue(testCase, result.hasIncumbent());
verifyEqual(testCase, string(result.Metadata.algorithmClass), ...
    "sbso.algorithms.ArchiveBandSearch");
verifyEqual(testCase, result.Metadata.numInitialCandidates, 2);
verifyEqual(testCase, result.Metadata.allowReevaluation, false);

budget = outputs.budgetSummary;
verifyEqual(testCase, budget.maxOptimisationReplications, 8);
verifyEqual(testCase, budget.optimisationReplicationsUsed, 8);
verifyEqual(testCase, budget.optimisationReplicationsRemaining, 0);
verifyEqual(testCase, budget.maxCandidateEvaluations, 4);
verifyEqual(testCase, budget.candidateEvaluationsUsed, 4);
verifyEqual(testCase, budget.candidateEvaluationsRemaining, 0);

archive = outputs.archive;
verifyEqual(testCase, archive.numRecords(), 4);
verifyEqual(testCase, archive.numBatches(), 4);
verifyEqual(testCase, archive.totalReplications(), 8);
verifyEqual(testCase, archive.totalReplications(), ...
    budget.optimisationReplicationsUsed);
verifyEqual(testCase, archive.numBatches(), budget.archiveBatches);

trace = outputs.trace;
verifyEqual(testCase, height(trace), 4);
verifyEqual(testCase, trace.Iteration, (1:4).');
verifyEqual(testCase, trace.CandidateEvaluationsUsed, (1:4).');
verifyEqual(testCase, trace.OptimisationReplicationsUsed, (2:2:8).');
verifyTrue(testCase, all(isfinite(trace.ObjectiveEstimate)));
verifyTrue(testCase, all(isfinite(trace.MaxViolation)));

guided = outputs.guidedSearchSummary;
verifyTrue(testCase, guided.initialisationCompleted);
verifyTrue(testCase, guided.guidedPhaseReached);
verifyEqual(testCase, guided.completedInitialCandidates, 2);
verifyEqual(testCase, guided.completedGuidedCandidates, 2);
verifyFalse(testCase, guided.traceExposesSelectionDiagnostics);

space = sbso.space.IntegerBoxSpace([900 1], [1250 500]);
records = archive.records();
for recordIndex = 1:numel(records)
    record = records{recordIndex};
    verifyTrue(testCase, space.contains(record.X));
    verifyEqual(testCase, record.X, round(record.X), 'AbsTol', 0);
    verifyEqual(testCase, record.NumBatches, 1);
    verifyEqual(testCase, record.TotalReplications, 2);
    verifyTrue(testCase, isfinite(record.objectiveEstimate()));
    verifyTrue(testCase, isfinite(record.constraintEstimates()));
    verifyEqual(testCase, numel(record.constraintEstimates()), 1);
    verifyEqual(testCase, record.isFeasible(), ...
        record.constraintEstimates() <= 0);
    verifyEqual(testCase, record.maxViolation(), ...
        max(0, record.constraintEstimates()), 'AbsTol', 0);
    verifyGreaterThan(testCase, strlength(record.CompatibilityKey), 0);
end

localVerifyIncumbentRule(testCase, result);
localVerifyExecutedContexts(testCase, outputs);
end

function localVerifyExecutedContexts(testCase, outputs)
batches = localBatchesInEvaluationOrder(outputs.solverResult);
verifyEqual(testCase, numel(batches), 4);
actualSeeds = zeros(8, 1);
seedCursor = 0;

for batchIndex = 1:numel(batches)
    batch = batches{batchIndex};
    verifyClass(testCase, batch.EvaluationResult, ...
        'sbso.core.EvaluationResult');
    verifyEqual(testCase, batch.EvaluationId, batchIndex);
    verifyEqual(testCase, batch.NumReplications, 2);
    verifyEqual(testCase, string(batch.RNGMetadata.seedDerivationId), ...
        "corrected-exact-v2");
    verifyEqual(testCase, string(batch.RNGMetadata.rngProtocolId), ...
        "inventorySS_independent_rng_v1");
    verifyEqual(testCase, string(batch.RNGMetadata.streamType), ...
        "mt19937ar");
    verifyTrue(testCase, batch.RNGMetadata.useStreams);
    verifyEqual(testCase, string(batch.RNGMetadata.seedMode), ...
        "evaluation");

    result = batch.EvaluationResult;
    verifyTrue(testCase, all(isfinite(result.MappedOutputs.objective)));
    verifyTrue(testCase, all(isfinite( ...
        result.MappedOutputs.constraints), 'all'));
    verifyEqual(testCase, size(result.MappedOutputs.constraints, 2), 1);
    verifyTrue(testCase, all(isfinite(batch.ObjectiveResult.Estimate)));
    verifyTrue(testCase, all(isfinite(batch.ObjectiveResult.Variance)));
    verifyTrue(testCase, all(isfinite( ...
        batch.ObjectiveResult.StandardError)));
    verifyTrue(testCase, all(isfinite(batch.ObjectiveResult.HalfWidth)));
    verifyTrue(testCase, all(isfinite(batch.ConstraintResult.Estimate)));
    verifyTrue(testCase, all(isfinite(batch.ConstraintResult.Variance)));
    verifyTrue(testCase, all(isfinite( ...
        batch.ConstraintResult.StandardError)));
    verifyTrue(testCase, all(isfinite(batch.ConstraintResult.HalfWidth)));
    verifyTrue(testCase, all(isfinite( ...
        batch.FeasibilityResult.ConstraintEstimates)));
    verifyTrue(testCase, all(isfinite( ...
        batch.FeasibilityResult.ConstraintMargins)));
    verifyTrue(testCase, all(isfinite( ...
        batch.FeasibilityResult.ViolationAmounts)));

    contexts = batch.RNGMetadata.contexts;
    verifyEqual(testCase, numel(contexts), 2);
    for replicationIndex = 1:2
        context = contexts{replicationIndex};
        expected = outputs.rngPreflight.ContextTable.EvaluationId == ...
            context.evaluationId & ...
            outputs.rngPreflight.ContextTable.ReplicationIndex == ...
            context.replicationIndex & ...
            outputs.rngPreflight.ContextTable.ScenarioKey == ...
            string(context.scenarioKey);
        verifyEqual(testCase, sum(expected), 1);
        verifyEqual(testCase, context.seed, ...
            outputs.rngPreflight.ContextTable.Seed(expected), ...
            'AbsTol', 0);
        seedCursor = seedCursor + 1;
        actualSeeds(seedCursor) = context.seed;
    end
end

verifyEqual(testCase, seedCursor, 8);
verifyEqual(testCase, numel(unique(actualSeeds)), 8);
end

function localVerifyIncumbentRule(testCase, result)
archiveTable = result.archiveTable();
rowIndex = (1:height(archiveTable)).';

if any(archiveTable.IsFeasible)
    eligible = find(archiveTable.IsFeasible);
    ranking = [archiveTable.ObjectiveEstimate(eligible), ...
        archiveTable.MaxViolation(eligible), rowIndex(eligible)];
else
    eligible = rowIndex;
    ranking = [archiveTable.MaxViolation, ...
        archiveTable.ObjectiveEstimate, rowIndex];
end

[~, order] = sortrows(ranking, [1 2 3]);
expectedRow = eligible(order(1));
verifyEqual(testCase, string(result.IncumbentXKey), ...
    string(archiveTable.XKey(expectedRow)));
verifyTrue(testCase, result.Archive.contains(result.IncumbentXKey));
end

function localVerifyExactReplay(testCase, first, second)
firstResult = first.solverResult;
secondResult = second.solverResult;

verifyEqual(testCase, first.trace, second.trace);
verifyEqual(testCase, first.rngPreflight.ContextTable, ...
    second.rngPreflight.ContextTable);
verifyEqual(testCase, first.rngExecutionAudit, ...
    second.rngExecutionAudit);
verifyEqual(testCase, first.budgetSummary, second.budgetSummary);
verifyEqual(testCase, first.guidedSearchSummary, ...
    second.guidedSearchSummary);
verifyEqual(testCase, string(firstResult.TerminationStatus), ...
    string(secondResult.TerminationStatus));
verifyEqual(testCase, string(firstResult.TerminationReason), ...
    string(secondResult.TerminationReason));
verifyEqual(testCase, firstResult.IncumbentX, secondResult.IncumbentX, ...
    'AbsTol', 0);
verifyEqual(testCase, string(firstResult.IncumbentXKey), ...
    string(secondResult.IncumbentXKey));
verifyEqual(testCase, firstResult.IncumbentObjectiveEstimate, ...
    secondResult.IncumbentObjectiveEstimate, 'AbsTol', 0);
verifyEqual(testCase, firstResult.IncumbentObjectiveHalfWidth, ...
    secondResult.IncumbentObjectiveHalfWidth, 'AbsTol', 0);
verifyEqual(testCase, firstResult.IncumbentIsFeasible, ...
    secondResult.IncumbentIsFeasible);
verifyEqual(testCase, firstResult.IncumbentMaxViolation, ...
    secondResult.IncumbentMaxViolation, 'AbsTol', 0);

firstArchive = first.archive.toTable();
secondArchive = second.archive.toTable();
deterministicArchiveColumns = { ...
    'XKey', 'X', 'NumBatches', 'TotalReplications', ...
    'ObjectiveEstimate', 'ObjectiveHalfWidth', 'IsFeasible', ...
    'MaxViolation', 'CompatibilityKey'};
verifyEqual(testCase, firstArchive(:, deterministicArchiveColumns), ...
    secondArchive(:, deterministicArchiveColumns));

firstBatches = localBatchesInEvaluationOrder(firstResult);
secondBatches = localBatchesInEvaluationOrder(secondResult);
verifyEqual(testCase, numel(firstBatches), numel(secondBatches));

for batchIndex = 1:numel(firstBatches)
    firstBatch = firstBatches{batchIndex};
    secondBatch = secondBatches{batchIndex};
    verifyEqual(testCase, firstBatch.BatchId, secondBatch.BatchId);
    verifyEqual(testCase, firstBatch.EvaluationId, secondBatch.EvaluationId);
    verifyEqual(testCase, firstBatch.X, secondBatch.X, 'AbsTol', 0);
    verifyEqual(testCase, firstBatch.XKey, secondBatch.XKey);
    verifyEqual(testCase, firstBatch.NumReplications, ...
        secondBatch.NumReplications);
    verifyEqual(testCase, firstBatch.CompatibilityKey, ...
        secondBatch.CompatibilityKey);
    verifyEqual(testCase, firstBatch.RNGMetadata.seeds, ...
        secondBatch.RNGMetadata.seeds, 'AbsTol', 0);
    verifyEqual(testCase, firstBatch.RNGMetadata.scenarioKeys, ...
        secondBatch.RNGMetadata.scenarioKeys);
    verifyEqual(testCase, ...
        firstBatch.EvaluationResult.MappedOutputs.objective, ...
        secondBatch.EvaluationResult.MappedOutputs.objective, ...
        'AbsTol', 0);
    verifyEqual(testCase, ...
        firstBatch.EvaluationResult.MappedOutputs.constraints, ...
        secondBatch.EvaluationResult.MappedOutputs.constraints, ...
        'AbsTol', 0);
    verifyEqual(testCase, ...
        firstBatch.EvaluationResult.MappedOutputs.constraintNames, ...
        secondBatch.EvaluationResult.MappedOutputs.constraintNames);
    localVerifyEstimationReplay( ...
        testCase, firstBatch.ObjectiveResult, secondBatch.ObjectiveResult);
    localVerifyEstimationReplay( ...
        testCase, firstBatch.ConstraintResult, secondBatch.ConstraintResult);
    verifyEqual(testCase, ...
        firstBatch.FeasibilityResult.IsFeasible, ...
        secondBatch.FeasibilityResult.IsFeasible);
    verifyEqual(testCase, ...
        firstBatch.FeasibilityResult.ConstraintEstimates, ...
        secondBatch.FeasibilityResult.ConstraintEstimates, 'AbsTol', 0);
    verifyEqual(testCase, ...
        firstBatch.FeasibilityResult.ConstraintMargins, ...
        secondBatch.FeasibilityResult.ConstraintMargins, 'AbsTol', 0);
    verifyEqual(testCase, ...
        firstBatch.FeasibilityResult.ViolationAmounts, ...
        secondBatch.FeasibilityResult.ViolationAmounts, 'AbsTol', 0);
end
end

function localVerifyEstimationReplay(testCase, first, second)
verifyEqual(testCase, first.Estimate, second.Estimate, 'AbsTol', 0);
verifyEqual(testCase, first.Variance, second.Variance, 'AbsTol', 0);
verifyEqual(testCase, first.StandardError, second.StandardError, ...
    'AbsTol', 0);
verifyEqual(testCase, first.HalfWidth, second.HalfWidth, 'AbsTol', 0);
end

function batches = localBatchesInEvaluationOrder(result)
records = result.Archive.records();
batches = cell(1, result.Archive.numBatches());
cursor = 0;

for recordIndex = 1:numel(records)
    record = records{recordIndex};
    for batchIndex = 1:record.NumBatches
        cursor = cursor + 1;
        batches{cursor} = record.Batches{batchIndex};
    end
end

evaluationIds = cellfun(@(batch) batch.EvaluationId, batches);
[~, order] = sort(evaluationIds);
batches = batches(order);
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
integrationDirectory = fileparts(thisFile);
testsDirectory = fileparts(integrationDirectory);
repoRoot = fileparts(testsDirectory);
end
