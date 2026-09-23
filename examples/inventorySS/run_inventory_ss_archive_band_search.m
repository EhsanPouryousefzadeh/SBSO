function outputs = run_inventory_ss_archive_band_search()
%RUN_INVENTORY_SS_ARCHIVE_BAND_SEARCH Run one reproducible search workflow.
%   OUTPUTS = RUN_INVENTORY_SS_ARCHIVE_BAND_SEARCH() preflights the complete
%   finite RNG schedule, runs ArchiveBandSearch on the inventorySS problem,
%   verifies the consumed RNG contexts, and returns optimisation-time output.
%   The incumbent is provisional and is not a validation result.

configuration = localConfiguration();
problemMetadata = struct( ...
    'workflowId', configuration.WorkflowId, ...
    'studyVersion', configuration.StudyVersion);
problem = makeInventorySSProblem( ...
    'GlobalSeed', configuration.GlobalSeed, ...
    'Metadata', problemMetadata);

schedule = localRNGSchedule(configuration, problem.RNGManager);
rngPreflight = sbso.rng.preflightRNGSchedule(schedule);

if ~rngPreflight.Passed
    error('SBSO:InventorySSArchiveBandSearch:PreflightFailed', ...
        ['The planned optimisation RNG schedule contains an accidental ', ...
         'collision or invalid intentional-sharing declaration.']);
end

solver = sbso.algorithms.ArchiveBandSearch( ...
    'Name', 'inventorySSArchiveBandSearch', ...
    'SolverId', configuration.SolverId, ...
    'NumCandidates', configuration.NumCandidates, ...
    'NumInitialCandidates', configuration.NumInitialCandidates, ...
    'NumReplicationsPerCandidate', ...
        configuration.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', ...
        configuration.MaxOptimisationReplications, ...
    'CandidateSeed', configuration.CandidateSeed, ...
    'CandidatePoolSize', configuration.CandidatePoolSize, ...
    'LocalCandidateProbability', ...
        configuration.LocalCandidateProbability, ...
    'InitialBandFraction', configuration.InitialBandFraction, ...
    'FinalBandFraction', configuration.FinalBandFraction, ...
    'EliteFraction', configuration.EliteFraction, ...
    'ExplorationWeight', configuration.ExplorationWeight, ...
    'ExplorationDecay', configuration.ExplorationDecay, ...
    'LipschitzInflation', configuration.LipschitzInflation, ...
    'MinimumLipschitz', configuration.MinimumLipschitz, ...
    'AllowReevaluation', configuration.AllowReevaluation, ...
    'MaxReplicationsPerPoint', ...
        configuration.MaxReplicationsPerPoint, ...
    'DuplicateTolerance', configuration.DuplicateTolerance, ...
    'MaxCandidateGenerationAttempts', ...
        configuration.MaxCandidateGenerationAttempts, ...
    'IncumbentRule', configuration.IncumbentRule, ...
    'Metadata', struct( ...
        'workflowId', configuration.WorkflowId, ...
        'studyVersion', configuration.StudyVersion));

solverResult = solver.solve(problem);
rngExecutionAudit = localAuditRNGExecution( ...
    solverResult, rngPreflight, problem.RNGManager);

if ~rngExecutionAudit.Passed
    error('SBSO:InventorySSArchiveBandSearch:RNGExecutionMismatch', ...
        'Executed RNG contexts do not match the preflighted schedule.');
end

outputs = struct();
outputs.configuration = configuration;
outputs.problemSummary = problem.toStruct();
outputs.solverSummary = solver.toStruct();
outputs.solverResult = solverResult;
outputs.provisionalIncumbent = solverResult.incumbentTable();
outputs.archive = solverResult.Archive;
outputs.trace = solverResult.traceTable();
outputs.budgetSummary = localBudgetSummary(configuration, solverResult);
outputs.guidedSearchSummary = localGuidedSearchSummary( ...
    configuration, solverResult);
outputs.rngPreflight = rngPreflight;
outputs.rngExecutionAudit = rngExecutionAudit;
end

function configuration = localConfiguration()
configuration = struct();
configuration.StudyId = "inventorySS-archive-band-search-single-run";
configuration.StudyVersion = "1";
configuration.RunId = "inventorySS-archive-band-search-single-run-v1";
configuration.WorkflowId = "inventorySS-archive-band-search";
configuration.SolverId = "inventorySS_archive_band_search_single_run_v1";
configuration.GlobalSeed = 314159;
configuration.NumCandidates = 4;
configuration.NumInitialCandidates = 2;
configuration.NumReplicationsPerCandidate = 2;
configuration.MaxOptimisationReplications = 8;
configuration.CandidateSeed = 202;
configuration.CandidatePoolSize = 4;
configuration.LocalCandidateProbability = 1;
configuration.InitialBandFraction = 0.25;
configuration.FinalBandFraction = 0.05;
configuration.EliteFraction = 0.50;
configuration.ExplorationWeight = 0.50;
configuration.ExplorationDecay = 0.98;
configuration.LipschitzInflation = 1.25;
configuration.MinimumLipschitz = 1e-12;
configuration.AllowReevaluation = false;
configuration.MaxReplicationsPerPoint = Inf;
configuration.DuplicateTolerance = 1e-10;
configuration.MaxCandidateGenerationAttempts = 200;
configuration.IncumbentRule = "feasible-min-objective";
end

function schedule = localRNGSchedule(configuration, rngManager)
replicationsPerEvaluation = configuration.NumReplicationsPerCandidate;
maximumByReplicationBudget = floor( ...
    configuration.MaxOptimisationReplications / ...
    replicationsPerEvaluation);
maximumEvaluations = min( ...
    configuration.NumCandidates, maximumByReplicationBudget);

EvaluationId = repelem((1:maximumEvaluations).', ...
    replicationsPerEvaluation);
ReplicationIndex = repmat((1:replicationsPerEvaluation).', ...
    maximumEvaluations, 1);
rowCount = numel(EvaluationId);

StudyId = repmat(configuration.StudyId, rowCount, 1);
StudyVersion = repmat(configuration.StudyVersion, rowCount, 1);
ContextId = configuration.RunId + "-eval-" + ...
    string(compose('%04d', EvaluationId)) + "-rep-" + ...
    string(compose('%04d', ReplicationIndex));
RunId = repmat(configuration.RunId, rowCount, 1);
WorkflowId = repmat(configuration.WorkflowId, rowCount, 1);
MacroReplicationId = repmat("single-run", rowCount, 1);
Stage = repmat("optimisation", rowCount, 1);
GlobalSeed = repmat(rngManager.GlobalSeed, rowCount, 1);
RNGProtocolId = repmat(string(rngManager.RNGProtocolId), rowCount, 1);
StreamType = repmat(string(rngManager.StreamType), rowCount, 1);
UseStreams = repmat(logical(rngManager.UseStreams), rowCount, 1);
SeedMode = repmat(string(rngManager.SeedMode), rowCount, 1);
SeedDerivationId = repmat( ...
    string(rngManager.SeedDerivationId), rowCount, 1);
ScenarioKey = string(compose( ...
    'scenario_%08d', ReplicationIndex));
Relationship = repmat("independent", rowCount, 1);
SharingGroupId = strings(rowCount, 1);

schedule = table( ...
    StudyId, StudyVersion, ContextId, RunId, WorkflowId, ...
    MacroReplicationId, Stage, GlobalSeed, RNGProtocolId, StreamType, ...
    UseStreams, SeedMode, SeedDerivationId, EvaluationId, ...
    ReplicationIndex, ScenarioKey, Relationship, SharingGroupId);
end

function audit = localAuditRNGExecution(result, preflight, rngManager)
batches = localBatchesInEvaluationOrder(result);
planned = preflight.ContextTable;
matchedRows = false(height(planned), 1);
actualContexts = 0;

for batchIndex = 1:numel(batches)
    batch = batches{batchIndex};
    metadata = batch.RNGMetadata;

    localRequireTextMatch(metadata, 'rngProtocolId', ...
        rngManager.RNGProtocolId);
    localRequireTextMatch(metadata, 'streamType', rngManager.StreamType);
    localRequireTextMatch(metadata, 'seedMode', rngManager.SeedMode);
    localRequireTextMatch(metadata, 'seedDerivationId', ...
        rngManager.SeedDerivationId);

    if ~isfield(metadata, 'useStreams') || ...
            ~isequal(logical(metadata.useStreams), ...
                logical(rngManager.UseStreams))
        localRNGMismatch();
    end

    contexts = metadata.contexts;
    for contextIndex = 1:numel(contexts)
        context = contexts{contextIndex};
        matching = planned.EvaluationId == context.evaluationId & ...
            planned.ReplicationIndex == context.replicationIndex & ...
            planned.ScenarioKey == string(context.scenarioKey);

        if sum(matching) ~= 1 || ...
                planned.Seed(matching) ~= context.seed || ...
                matchedRows(matching)
            localRNGMismatch();
        end

        if string(context.rngProtocolId) ~= ...
                string(rngManager.RNGProtocolId)
            localRNGMismatch();
        end

        matchedRows(matching) = true;
        actualContexts = actualContexts + 1;
    end
end

audit = struct();
audit.PlannedContexts = height(planned);
audit.ActualContexts = actualContexts;
audit.MatchedContexts = sum(matchedRows);
audit.UnusedReservedContexts = sum(~matchedRows);
audit.Passed = actualContexts == sum(matchedRows) && ...
    actualContexts <= height(planned);
end

function localRequireTextMatch(metadata, fieldName, expected)
if ~isfield(metadata, fieldName) || ...
        string(metadata.(fieldName)) ~= string(expected)
    localRNGMismatch();
end
end

function localRNGMismatch()
error('SBSO:InventorySSArchiveBandSearch:RNGExecutionMismatch', ...
    'Executed RNG contexts do not match the preflighted schedule.');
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

function summary = localBudgetSummary(configuration, result)
summary = struct();
summary.maxOptimisationReplications = ...
    configuration.MaxOptimisationReplications;
summary.optimisationReplicationsUsed = result.NumReplications;
summary.optimisationReplicationsRemaining = ...
    configuration.MaxOptimisationReplications - result.NumReplications;
summary.maxCandidateEvaluations = configuration.NumCandidates;
summary.candidateEvaluationsUsed = result.NumCandidateEvaluations;
summary.candidateEvaluationsRemaining = ...
    configuration.NumCandidates - result.NumCandidateEvaluations;
summary.archiveBatches = result.Archive.numBatches();
summary.archiveTotalReplications = result.Archive.totalReplications();
summary.terminationStatus = string(result.TerminationStatus);
summary.terminationReason = string(result.TerminationReason);
end

function summary = localGuidedSearchSummary(configuration, result)
summary = struct();
summary.configuredInitialCandidates = ...
    configuration.NumInitialCandidates;
summary.completedInitialCandidates = min( ...
    result.NumIterations, configuration.NumInitialCandidates);
summary.completedGuidedCandidates = max( ...
    0, result.NumIterations - configuration.NumInitialCandidates);
summary.initialisationCompleted = ...
    result.NumIterations >= configuration.NumInitialCandidates;
summary.guidedPhaseReached = summary.completedGuidedCandidates > 0;
summary.traceExposesSelectionDiagnostics = false;
end
