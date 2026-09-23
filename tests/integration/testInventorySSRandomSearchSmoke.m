function tests = testInventorySSRandomSearchSmoke
%TESTINVENTORYSSRANDOMSEARCHSMOKE Integration tests for inventory search.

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
first = run_inventory_ss_random_search();
second = run_inventory_ss_random_search();

localVerifyRun(testCase, first);
localVerifyRun(testCase, second);
localVerifyExactReplay(testCase, first, second);
end

function testWorkflowAndSolverRetainOracleMediation(testCase)
repoRoot = localRepoRoot();
workflowSource = fileread(fullfile(repoRoot, 'examples', 'inventorySS', ...
    'run_inventory_ss_random_search.m'));
solverSource = fileread(fullfile(repoRoot, 'src', '+sbso', ...
    '+algorithms', 'RandomSearch.m'));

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
end

function localVerifyRun(testCase, outputs)
verifyTrue(testCase, isstruct(outputs) && isscalar(outputs));
verifyClass(testCase, outputs.solverResult, 'sbso.core.SolverResult');
verifyClass(testCase, outputs.archive, 'sbso.archive.EvaluationArchive');
verifyTrue(testCase, istable(outputs.trace));
verifyTrue(testCase, isstruct(outputs.budgetSummary));
verifyTrue(testCase, isstruct(outputs.rngPreflight));

configuration = outputs.configuration;
verifyEqual(testCase, configuration.NumCandidates, 4);
verifyEqual(testCase, configuration.NumReplicationsPerCandidate, 3);
verifyEqual(testCase, configuration.MaxOptimisationReplications, 12);
verifyEqual(testCase, configuration.MaxCandidateEvaluations, 4);
verifyEqual(testCase, configuration.CandidateSeed, 101);

preflight = outputs.rngPreflight;
verifyTrue(testCase, preflight.Passed);
verifyEqual(testCase, preflight.Summary.TotalPlannedContexts, 12);
verifyEqual(testCase, preflight.Summary.IndependentContexts, 12);
verifyEqual(testCase, preflight.Summary.UniqueStreamSeedPairs, 12);
verifyEqual(testCase, preflight.Summary.AccidentalCollisionGroups, 0);
verifyEqual(testCase, preflight.Summary.AccidentalCollisionPairs, 0);
verifyEqual(testCase, preflight.Summary.InvalidSharingGroups, 0);

result = outputs.solverResult;
verifyEqual(testCase, string(result.TerminationStatus), "completed");
verifyEqual(testCase, result.NumIterations, 4);
verifyEqual(testCase, result.NumCandidateEvaluations, 4);
verifyEqual(testCase, result.NumReplications, 12);
verifyFalse(testCase, result.hasValidationResult());
verifyTrue(testCase, result.hasArchive());
verifyTrue(testCase, result.hasIncumbent());

budget = outputs.budgetSummary;
verifyEqual(testCase, budget.maxOptimisationReplications, 12);
verifyEqual(testCase, budget.optimisationReplicationsUsed, 12);
verifyEqual(testCase, budget.optimisationReplicationsRemaining, 0);
verifyEqual(testCase, budget.maxCandidateEvaluations, 4);
verifyEqual(testCase, budget.candidateEvaluationsUsed, 4);
verifyEqual(testCase, budget.candidateEvaluationsRemaining, 0);

archive = outputs.archive;
verifyGreaterThan(testCase, archive.numRecords(), 0);
verifyEqual(testCase, archive.numBatches(), 4);
verifyEqual(testCase, archive.totalReplications(), 12);
verifyEqual(testCase, archive.totalReplications(), ...
    budget.optimisationReplicationsUsed);

trace = outputs.trace;
verifyEqual(testCase, height(trace), 4);
verifyEqual(testCase, trace.Iteration, (1:4).');
verifyEqual(testCase, trace.CandidateEvaluationsUsed, (1:4).');
verifyEqual(testCase, trace.OptimisationReplicationsUsed, (3:3:12).');

space = sbso.space.IntegerBoxSpace([900 1], [1250 500]);
records = archive.records();
for recordIndex = 1:numel(records)
    record = records{recordIndex};
    verifyTrue(testCase, space.contains(record.X));
    verifyEqual(testCase, record.X, round(record.X), 'AbsTol', 0);
    verifyTrue(testCase, all(isfinite(record.objectiveEstimate())));
    verifyTrue(testCase, all(isfinite(record.constraintEstimates())));
    verifyEqual(testCase, record.isFeasible(), ...
        all(record.constraintEstimates() <= 0));
end

orderedBatches = localBatchesInEvaluationOrder(result);
verifyEqual(testCase, numel(orderedBatches), 4);
actualSeeds = zeros(12, 1);
seedCursor = 0;

for batchIndex = 1:numel(orderedBatches)
    batch = orderedBatches{batchIndex};
    verifyClass(testCase, batch.EvaluationResult, ...
        'sbso.core.EvaluationResult');
    verifyEqual(testCase, batch.EvaluationId, batchIndex);
    verifyEqual(testCase, batch.NumReplications, 3);
    verifyEqual(testCase, string(batch.RNGMetadata.seedDerivationId), ...
        "corrected-exact-v2");
    verifyEqual(testCase, string(batch.RNGMetadata.rngProtocolId), ...
        "inventorySS_independent_rng_v1");
    verifyEqual(testCase, string(batch.RNGMetadata.streamType), ...
        "mt19937ar");
    verifyTrue(testCase, batch.RNGMetadata.useStreams);
    verifyEqual(testCase, string(batch.RNGMetadata.seedMode), ...
        "evaluation");

    verifyTrue(testCase, all(isfinite( ...
        batch.EvaluationResult.MappedOutputs.objective)));
    verifyTrue(testCase, all(isfinite( ...
        batch.EvaluationResult.MappedOutputs.constraints), 'all'));
    verifyTrue(testCase, all(isfinite(batch.ObjectiveEstimate)));
    verifyTrue(testCase, all(isfinite(batch.ConstraintEstimates)));

    contexts = batch.RNGMetadata.contexts;
    verifyEqual(testCase, numel(contexts), 3);
    for replicationIndex = 1:3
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

verifyEqual(testCase, seedCursor, 12);
verifyEqual(testCase, numel(unique(actualSeeds)), 12);
verifyTrue(testCase, archive.contains(result.IncumbentXKey));
verifyEqual(testCase, height(outputs.provisionalIncumbent), 1);
verifyEqual(testCase, outputs.provisionalIncumbent.XKey, ...
    string(result.IncumbentXKey));
end

function localVerifyExactReplay(testCase, first, second)
firstResult = first.solverResult;
secondResult = second.solverResult;

verifyEqual(testCase, first.trace, second.trace);
verifyEqual(testCase, firstResult.IncumbentX, secondResult.IncumbentX, ...
    'AbsTol', 0);
verifyEqual(testCase, string(firstResult.IncumbentXKey), ...
    string(secondResult.IncumbentXKey));
verifyEqual(testCase, firstResult.IncumbentObjectiveEstimate, ...
    secondResult.IncumbentObjectiveEstimate, 'AbsTol', 0);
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

budgetFields = { ...
    'maxOptimisationReplications', ...
    'optimisationReplicationsUsed', ...
    'optimisationReplicationsRemaining', ...
    'maxCandidateEvaluations', ...
    'candidateEvaluationsUsed', ...
    'candidateEvaluationsRemaining'};
for fieldIndex = 1:numel(budgetFields)
    fieldName = budgetFields{fieldIndex};
    verifyEqual(testCase, first.budgetSummary.(fieldName), ...
        second.budgetSummary.(fieldName));
end

firstBatches = localBatchesInEvaluationOrder(firstResult);
secondBatches = localBatchesInEvaluationOrder(secondResult);
verifyEqual(testCase, numel(firstBatches), numel(secondBatches));

for batchIndex = 1:numel(firstBatches)
    firstBatch = firstBatches{batchIndex};
    secondBatch = secondBatches{batchIndex};
    verifyEqual(testCase, firstBatch.EvaluationId, secondBatch.EvaluationId);
    verifyEqual(testCase, firstBatch.X, secondBatch.X, 'AbsTol', 0);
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
    verifyEqual(testCase, firstBatch.ObjectiveResult.Estimate, ...
        secondBatch.ObjectiveResult.Estimate, 'AbsTol', 0);
    verifyEqual(testCase, firstBatch.ObjectiveResult.Variance, ...
        secondBatch.ObjectiveResult.Variance, 'AbsTol', 0);
    verifyEqual(testCase, firstBatch.ObjectiveResult.StandardError, ...
        secondBatch.ObjectiveResult.StandardError, 'AbsTol', 0);
    verifyEqual(testCase, firstBatch.ObjectiveResult.HalfWidth, ...
        secondBatch.ObjectiveResult.HalfWidth, 'AbsTol', 0);
    verifyEqual(testCase, firstBatch.ConstraintResult.Estimate, ...
        secondBatch.ConstraintResult.Estimate, 'AbsTol', 0);
    verifyEqual(testCase, firstBatch.ConstraintResult.Variance, ...
        secondBatch.ConstraintResult.Variance, 'AbsTol', 0);
    verifyEqual(testCase, firstBatch.ConstraintResult.StandardError, ...
        secondBatch.ConstraintResult.StandardError, 'AbsTol', 0);
    verifyEqual(testCase, firstBatch.ConstraintResult.HalfWidth, ...
        secondBatch.ConstraintResult.HalfWidth, 'AbsTol', 0);
    verifyEqual(testCase, firstBatch.IsFeasible, secondBatch.IsFeasible);
end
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
