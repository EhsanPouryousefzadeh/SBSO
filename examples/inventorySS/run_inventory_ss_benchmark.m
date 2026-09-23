function outputs = run_inventory_ss_benchmark(protocol)
%RUN_INVENTORY_SS_BENCHMARK Execute an inventory benchmark protocol.
%   OUTPUTS = RUN_INVENTORY_SS_BENCHMARK(PROTOCOL) validates and preflights
%   the complete protocol before executing any stochastic work. Each solver
%   recommendation is then validated with a separately constructed problem.
%   The returned evidence tables keep optimisation and validation results
%   distinct and retain one row per executed stochastic observation.

if nargin ~= 1
    error('SBSO:InventorySSBenchmark:ProtocolRequired', ...
        'An explicit benchmark protocol is required.');
end

plan = makeInventorySSBenchmarkPlan(protocol);
protocol = plan.Protocol;
if ~plan.RNGPreflight.Passed
    error('SBSO:InventorySSBenchmark:PreflightFailed', ...
        'The complete benchmark RNG schedule did not pass preflight.');
end

runPlan = plan.RunPlanTable;
plannedContexts = plan.RNGContextTable;
runCount = height(runPlan);
matchedPlannedRows = false(height(plannedContexts), 1);

[optimisationRuns, recommendations, validations] = ...
    localInitialRunTables(runPlan);
evaluationEvidence = table();
observationEvidence = table();
rawRuns = repmat(localEmptyRawRun(), runCount, 1);

for runIndex = 1:runCount
    run = runPlan(runIndex, :);
    metadata = localProblemMetadata(protocol, run, "optimisation");
    optimisationProblem = makeInventorySSProblem( ...
        'GlobalSeed', run.OptimisationGlobalSeed, ...
        'ConfidenceLevel', protocol.ConfidenceLevel, ...
        'Metadata', metadata);
    solver = localSolver(protocol, run);
    rawRuns(runIndex).OptimisationProblemSummary = ...
        optimisationProblem.toStruct();
    rawRuns(runIndex).SolverSummary = solver.toStruct();

    timer = tic;
    try
        solverResult = solver.solve(optimisationProblem);
        elapsed = toc(timer);
    catch err
        elapsed = toc(timer);
        optimisationRuns.ExecutionStatus(runIndex) = "failed";
        optimisationRuns.RuntimeSeconds(runIndex) = elapsed;
        optimisationRuns.ErrorIdentifier(runIndex) = string(err.identifier);
        optimisationRuns.ErrorMessage(runIndex) = string(err.message);
        validations.Status(runIndex) = "not-performed";
        validations.Reason(runIndex) = ...
            "Optimisation failed before a recommendation was available.";
        continue;
    end

    rawRuns(runIndex).SolverResult = solverResult;
    optimisationRuns = localRecordOptimisationRun( ...
        optimisationRuns, runIndex, solverResult, elapsed, protocol, run);

    batches = localBatchesInEvaluationOrder(solverResult);
    for batchIndex = 1:numel(batches)
        evaluationResult = batches{batchIndex}.EvaluationResult;
        [evaluationRow, observationRows, matchedPlannedRows] = ...
            localEvidenceRows(protocol, run, "optimisation", ...
            evaluationResult, plannedContexts, matchedPlannedRows);
        evaluationEvidence = localAppendTable( ...
            evaluationEvidence, evaluationRow);
        observationEvidence = localAppendTable( ...
            observationEvidence, observationRows);
    end

    if ~solverResult.hasIncumbent()
        validations.Status(runIndex) = "not-performed";
        validations.Reason(runIndex) = ...
            "No nonempty optimisation recommendation was returned.";
        continue;
    end

    recommendations = localRecordRecommendation( ...
        recommendations, runIndex, solverResult);
    validations = localRecordValidationTarget( ...
        validations, runIndex, recommendations);
    archiveSnapshot = localArchiveSnapshot(solverResult);

    validationMetadata = localProblemMetadata(protocol, run, "validation");
    validationProblem = makeInventorySSProblem( ...
        'GlobalSeed', run.ValidationGlobalSeed, ...
        'ConfidenceLevel', protocol.ConfidenceLevel, ...
        'Metadata', validationMetadata);
    validationProtocol = localValidationProtocol(protocol, run);
    rawRuns(runIndex).ValidationProblemSummary = validationProblem.toStruct();
    rawRuns(runIndex).ValidationProtocolSummary = validationProtocol.toStruct();

    try
        validationResult = validationProtocol.validate( ...
            validationProblem, solverResult);
    catch err
        validations.Status(runIndex) = "failed";
        validations.Reason(runIndex) = "Validation raised an error.";
        validations.ErrorIdentifier(runIndex) = string(err.identifier);
        validations.ErrorMessage(runIndex) = string(err.message);
        localRequireUnchangedArchive(solverResult, archiveSnapshot);
        continue;
    end

    localRequireUnchangedArchive(solverResult, archiveSnapshot);
    rawRuns(runIndex).ValidationResult = validationResult;
    validationEvaluation = validationResult.evaluationResult(1);
    [evaluationRow, observationRows, matchedPlannedRows] = ...
        localEvidenceRows(protocol, run, "validation", ...
        validationEvaluation, plannedContexts, matchedPlannedRows);
    evaluationEvidence = localAppendTable(evaluationEvidence, evaluationRow);
    observationEvidence = localAppendTable( ...
        observationEvidence, observationRows);
    validations = localRecordValidation(validations, runIndex, ...
        recommendations, validationResult, validationEvaluation);
end

rngExecutionAudit = localRNGExecutionAudit( ...
    runPlan, plannedContexts, matchedPlannedRows, optimisationRuns, ...
    validations, observationEvidence);
if ~rngExecutionAudit.MatchingPassed || ...
        ~rngExecutionAudit.AllUnusedContextsExplained
    error('SBSO:InventorySSBenchmark:RNGExecutionMismatch', ...
        'Executed RNG contexts do not match the preflighted study schedule.');
end

pairwise = localPairwiseTable(protocol, runPlan, recommendations, validations);
aggregateSolver = localAggregateSolverTable( ...
    protocol, runPlan, optimisationRuns, recommendations, validations);
aggregatePairwise = localAggregatePairwiseTable(protocol, pairwise);
studyStatus = localStudyStatus(optimisationRuns, validations);

outputs = struct();
outputs.protocol = protocol;
outputs.plan = plan;
outputs.rngPreflight = plan.RNGPreflight;
outputs.rngExecutionAudit = rngExecutionAudit;
outputs.StudyPlanTable = plan.StudyPlanTable;
outputs.RunPlanTable = runPlan;
outputs.RNGContextTable = plannedContexts;
outputs.OptimisationRunTable = optimisationRuns;
outputs.RecommendationTable = recommendations;
outputs.EvaluationEvidenceTable = evaluationEvidence;
outputs.ObservationEvidenceTable = observationEvidence;
outputs.ValidationTable = validations;
outputs.PairwiseComparisonTable = pairwise;
outputs.AggregateSolverTable = aggregateSolver;
outputs.AggregatePairwiseTable = aggregatePairwise;
outputs.studyStatus = studyStatus;
outputs.rawRuns = rawRuns;
end

function metadata = localProblemMetadata(protocol, run, stage)
metadata = struct();
metadata.studyId = protocol.StudyId;
metadata.studyVersion = protocol.StudyVersion;
metadata.runId = run.RunId;
metadata.workflowId = run.WorkflowId;
metadata.macroReplicationId = run.MacroReplicationId;
metadata.solverName = run.SolverName;
metadata.solverId = run.SolverId;
metadata.stage = stage;
end

function solver = localSolver(protocol, run)
metadata = struct( ...
    'studyId', protocol.StudyId, ...
    'studyVersion', protocol.StudyVersion, ...
    'runId', run.RunId, ...
    'macroReplicationId', run.MacroReplicationId, ...
    'workflowId', run.WorkflowId);

if run.SolverName == protocol.RandomSearch.SolverName
    config = protocol.RandomSearch;
    solver = sbso.algorithms.RandomSearch( ...
        'Name', 'inventorySSBenchmarkRandomSearch', ...
        'SolverId', run.SolverId, ...
        'NumCandidates', config.NumCandidates, ...
        'NumReplicationsPerCandidate', ...
            config.NumReplicationsPerCandidate, ...
        'MaxOptimisationReplications', ...
            config.MaxOptimisationReplications, ...
        'MaxCandidateEvaluations', config.MaxCandidateEvaluations, ...
        'CandidateSeed', run.CandidateSeed, ...
        'IncumbentRule', config.IncumbentRule, ...
        'Verbose', config.Verbose, ...
        'Metadata', metadata);
    return;
end

config = protocol.ArchiveBandSearch;
solver = sbso.algorithms.ArchiveBandSearch( ...
    'Name', 'inventorySSBenchmarkArchiveBandSearch', ...
    'SolverId', run.SolverId, ...
    'NumCandidates', config.NumCandidates, ...
    'NumInitialCandidates', config.NumInitialCandidates, ...
    'NumReplicationsPerCandidate', config.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', config.MaxOptimisationReplications, ...
    'CandidateSeed', run.CandidateSeed, ...
    'CandidatePoolSize', config.CandidatePoolSize, ...
    'LocalCandidateProbability', config.LocalCandidateProbability, ...
    'InitialBandFraction', config.InitialBandFraction, ...
    'FinalBandFraction', config.FinalBandFraction, ...
    'EliteFraction', config.EliteFraction, ...
    'ExplorationWeight', config.ExplorationWeight, ...
    'ExplorationDecay', config.ExplorationDecay, ...
    'LipschitzInflation', config.LipschitzInflation, ...
    'MinimumLipschitz', config.MinimumLipschitz, ...
    'AllowReevaluation', config.AllowReevaluation, ...
    'MaxReplicationsPerPoint', config.MaxReplicationsPerPoint, ...
    'DuplicateTolerance', config.DuplicateTolerance, ...
    'MaxCandidateGenerationAttempts', ...
        config.MaxCandidateGenerationAttempts, ...
    'IncumbentRule', config.IncumbentRule, ...
    'Metadata', metadata);
end

function validationProtocol = localValidationProtocol(protocol, run)
config = protocol.Validation;
metadata = struct( ...
    'studyId', protocol.StudyId, ...
    'studyVersion', protocol.StudyVersion, ...
    'runId', run.RunId, ...
    'macroReplicationId', run.MacroReplicationId, ...
    'solverName', run.SolverName, ...
    'stage', "validation");
validationProtocol = sbso.validation.ValidationProtocol( ...
    'Name', config.ProtocolName, ...
    'ProtocolId', config.ProtocolId, ...
    'NumValidationReplications', config.NumValidationReplications, ...
    'MaxValidationReplications', config.MaxValidationReplications, ...
    'ShortlistSize', config.ShortlistSize, ...
    'CandidateSource', config.CandidateSource, ...
    'SelectionRule', config.SelectionRule, ...
    'AllowDiagnosticFallback', config.AllowDiagnosticFallback, ...
    'Metadata', metadata);
end

function [optimisationRuns, recommendations, validations] = ...
        localInitialRunTables(runPlan)
n = height(runPlan);
StudyId = runPlan.StudyId;
StudyVersion = runPlan.StudyVersion;
RunId = runPlan.RunId;
MacroReplicationId = runPlan.MacroReplicationId;
SolverName = runPlan.SolverName;
SolverId = runPlan.SolverId;

ExecutionStatus = repmat("not-started", n, 1);
TerminationStatus = strings(n, 1);
TerminationReason = strings(n, 1);
RuntimeSeconds = nan(n, 1);
NumIterations = zeros(n, 1);
NumCandidateEvaluations = zeros(n, 1);
NumOptimisationReplications = zeros(n, 1);
ArchiveRecordCount = zeros(n, 1);
ArchiveBatchCount = zeros(n, 1);
GuidedCandidateCount = zeros(n, 1);
GuidedPhaseReached = false(n, 1);
ErrorIdentifier = strings(n, 1);
ErrorMessage = strings(n, 1);
optimisationRuns = table(StudyId, StudyVersion, RunId, ...
    MacroReplicationId, SolverName, SolverId, ExecutionStatus, ...
    TerminationStatus, TerminationReason, RuntimeSeconds, NumIterations, ...
    NumCandidateEvaluations, NumOptimisationReplications, ...
    ArchiveRecordCount, ArchiveBatchCount, GuidedCandidateCount, ...
    GuidedPhaseReached, ErrorIdentifier, ErrorMessage);

RecommendationExists = false(n, 1);
RecommendationType = repmat("no-recommendation", n, 1);
XKey = strings(n, 1);
s = nan(n, 1);
Q = nan(n, 1);
S = nan(n, 1);
OptimisationObjectiveEstimate = nan(n, 1);
OptimisationObjectiveHalfWidth = nan(n, 1);
OptimisationIsFeasible = false(n, 1);
OptimisationMaxViolation = nan(n, 1);
recommendations = table(StudyId, StudyVersion, RunId, ...
    MacroReplicationId, SolverName, SolverId, RecommendationExists, ...
    RecommendationType, XKey, s, Q, S, ...
    OptimisationObjectiveEstimate, OptimisationObjectiveHalfWidth, ...
    OptimisationIsFeasible, OptimisationMaxViolation);

Status = repmat("not-started", n, 1);
Reason = strings(n, 1);
ValidationProtocolId = strings(n, 1);
ValidationReplicationCount = zeros(n, 1);
ValidationEvaluationId = nan(n, 1);
ObjectiveEstimate = nan(n, 1);
ObjectiveVariance = nan(n, 1);
ObjectiveStandardError = nan(n, 1);
ObjectiveHalfWidth = nan(n, 1);
ConstraintEstimate = nan(n, 1);
ConstraintVariance = nan(n, 1);
ConstraintStandardError = nan(n, 1);
ConstraintHalfWidth = nan(n, 1);
DeltaEstimate = nan(n, 1);
ValidationIsFeasible = false(n, 1);
ValidationMaxViolation = nan(n, 1);
RNGProtocolId = strings(n, 1);
StreamType = strings(n, 1);
UseStreams = false(n, 1);
SeedMode = strings(n, 1);
SeedDerivationId = strings(n, 1);
GlobalSeed = nan(n, 1);
ErrorIdentifier = strings(n, 1);
ErrorMessage = strings(n, 1);
validations = table(StudyId, StudyVersion, RunId, ...
    MacroReplicationId, SolverName, SolverId, RecommendationExists, ...
    RecommendationType, XKey, s, Q, S, Status, Reason, ...
    ValidationProtocolId, ValidationReplicationCount, ...
    ValidationEvaluationId, ObjectiveEstimate, ObjectiveVariance, ...
    ObjectiveStandardError, ObjectiveHalfWidth, ConstraintEstimate, ...
    ConstraintVariance, ConstraintStandardError, ConstraintHalfWidth, ...
    DeltaEstimate, ValidationIsFeasible, ValidationMaxViolation, ...
    RNGProtocolId, StreamType, UseStreams, SeedMode, SeedDerivationId, ...
    GlobalSeed, ErrorIdentifier, ErrorMessage);
end

function T = localRecordOptimisationRun( ...
        T, rowIndex, result, elapsed, protocol, run)
T.ExecutionStatus(rowIndex) = "completed";
T.TerminationStatus(rowIndex) = string(result.TerminationStatus);
T.TerminationReason(rowIndex) = string(result.TerminationReason);
T.RuntimeSeconds(rowIndex) = elapsed;
T.NumIterations(rowIndex) = result.NumIterations;
T.NumCandidateEvaluations(rowIndex) = result.NumCandidateEvaluations;
T.NumOptimisationReplications(rowIndex) = result.NumReplications;
T.ArchiveRecordCount(rowIndex) = result.Archive.numRecords();
T.ArchiveBatchCount(rowIndex) = result.Archive.numBatches();
if run.SolverName == protocol.ArchiveBandSearch.SolverName
    T.GuidedCandidateCount(rowIndex) = max(0, ...
        result.NumIterations - ...
        protocol.ArchiveBandSearch.NumInitialCandidates);
    T.GuidedPhaseReached(rowIndex) = ...
        T.GuidedCandidateCount(rowIndex) > 0;
end
end

function T = localRecordRecommendation(T, rowIndex, result)
x = double(result.IncumbentX(:).');
if numel(x) ~= 2
    error('SBSO:InventorySSBenchmark:InvalidRecommendation', ...
        'An inventory recommendation must contain exactly two coordinates.');
end
T.RecommendationExists(rowIndex) = true;
if result.IncumbentIsFeasible
    T.RecommendationType(rowIndex) = "estimated-feasible-incumbent";
else
    T.RecommendationType(rowIndex) = "least-violating-diagnostic";
end
T.XKey(rowIndex) = string(result.IncumbentXKey);
T.s(rowIndex) = x(1);
T.Q(rowIndex) = x(2);
T.S(rowIndex) = sum(x);
T.OptimisationObjectiveEstimate(rowIndex) = ...
    result.IncumbentObjectiveEstimate;
T.OptimisationObjectiveHalfWidth(rowIndex) = ...
    result.IncumbentObjectiveHalfWidth;
T.OptimisationIsFeasible(rowIndex) = result.IncumbentIsFeasible;
T.OptimisationMaxViolation(rowIndex) = result.IncumbentMaxViolation;
end

function T = localRecordValidation( ...
        T, rowIndex, recommendations, result, evaluation)
T = localRecordValidationTarget(T, rowIndex, recommendations);
T.Status(rowIndex) = string(result.Status);
T.Reason(rowIndex) = string(result.Reason);
T.ValidationProtocolId(rowIndex) = string(result.ProtocolId);
T.ValidationReplicationCount(rowIndex) = evaluation.NumReplications;
T.ValidationEvaluationId(rowIndex) = evaluation.EvaluationId;
T.ObjectiveEstimate(rowIndex) = evaluation.ObjectiveResult.Estimate;
T.ObjectiveVariance(rowIndex) = evaluation.ObjectiveResult.Variance;
T.ObjectiveStandardError(rowIndex) = ...
    evaluation.ObjectiveResult.StandardError;
T.ObjectiveHalfWidth(rowIndex) = evaluation.ObjectiveResult.HalfWidth;
T.ConstraintEstimate(rowIndex) = evaluation.ConstraintResult.Estimate;
T.ConstraintVariance(rowIndex) = evaluation.ConstraintResult.Variance;
T.ConstraintStandardError(rowIndex) = ...
    evaluation.ConstraintResult.StandardError;
T.ConstraintHalfWidth(rowIndex) = evaluation.ConstraintResult.HalfWidth;
T.DeltaEstimate(rowIndex) = T.ConstraintEstimate(rowIndex) + 0.10;
T.ValidationIsFeasible(rowIndex) = ...
    evaluation.FeasibilityResult.IsFeasible;
T.ValidationMaxViolation(rowIndex) = ...
    evaluation.FeasibilityResult.maxViolation();
metadata = evaluation.RNGMetadata;
T.RNGProtocolId(rowIndex) = string(metadata.rngProtocolId);
T.StreamType(rowIndex) = string(metadata.streamType);
T.UseStreams(rowIndex) = logical(metadata.useStreams);
T.SeedMode(rowIndex) = string(metadata.seedMode);
T.SeedDerivationId(rowIndex) = string(metadata.seedDerivationId);
T.GlobalSeed(rowIndex) = metadata.rngManager.globalSeed;
end

function T = localRecordValidationTarget(T, rowIndex, recommendations)
T.RecommendationExists(rowIndex) = ...
    recommendations.RecommendationExists(rowIndex);
T.RecommendationType(rowIndex) = recommendations.RecommendationType(rowIndex);
T.XKey(rowIndex) = recommendations.XKey(rowIndex);
T.s(rowIndex) = recommendations.s(rowIndex);
T.Q(rowIndex) = recommendations.Q(rowIndex);
T.S(rowIndex) = recommendations.S(rowIndex);
end

function [evaluationRow, observationRows, matchedRows] = ...
        localEvidenceRows(protocol, run, stage, evaluation, planned, matchedRows)
localRequireScalarEstimates(evaluation);
x = double(evaluation.X(:).');
if numel(x) ~= 2
    error('SBSO:InventorySSBenchmark:InvalidEvaluationDecision', ...
        'Inventory evaluation evidence must have two decision coordinates.');
end
metadata = evaluation.RNGMetadata;
localRequireRNGMetadata(protocol, run, stage, metadata);

objective = evaluation.ObjectiveResult;
constraint = evaluation.ConstraintResult;
feasibility = evaluation.FeasibilityResult;
StudyId = protocol.StudyId;
StudyVersion = protocol.StudyVersion;
RunId = run.RunId;
MacroReplicationId = run.MacroReplicationId;
SolverName = run.SolverName;
SolverId = run.SolverId;
Stage = stage;
EvaluationId = evaluation.EvaluationId;
BatchId = string(evaluation.BatchId);
EvaluationIdentity = RunId + "|" + Stage + "|" + BatchId;
XKey = string(evaluation.XKey);
s = x(1);
Q = x(2);
S = sum(x);
NumReplications = evaluation.NumReplications;
ObjectiveEstimate = objective.Estimate;
ObjectiveVariance = objective.Variance;
ObjectiveStandardError = objective.StandardError;
ObjectiveHalfWidth = objective.HalfWidth;
ConstraintName = string(evaluation.MappedOutputs.constraintNames(1));
ConstraintEstimate = constraint.Estimate;
ConstraintVariance = constraint.Variance;
ConstraintStandardError = constraint.StandardError;
ConstraintHalfWidth = constraint.HalfWidth;
DeltaEstimate = ConstraintEstimate + 0.10;
ConstraintMargin = feasibility.ConstraintMargins(1);
ViolationAmount = feasibility.ViolationAmounts(1);
IsFeasible = logical(feasibility.IsFeasible);
MaxViolation = feasibility.maxViolation();
FeasibilityRule = string(feasibility.FeasibilityRule);
RNGProtocolId = string(metadata.rngProtocolId);
StreamType = string(metadata.streamType);
UseStreams = logical(metadata.useStreams);
SeedMode = string(metadata.seedMode);
SeedDerivationId = string(metadata.seedDerivationId);
GlobalSeed = metadata.rngManager.globalSeed;
evaluationRow = table(StudyId, StudyVersion, RunId, ...
    MacroReplicationId, SolverName, SolverId, Stage, EvaluationId, ...
    BatchId, EvaluationIdentity, XKey, s, Q, S, NumReplications, ...
    ObjectiveEstimate, ObjectiveVariance, ObjectiveStandardError, ...
    ObjectiveHalfWidth, ConstraintName, ConstraintEstimate, ...
    ConstraintVariance, ConstraintStandardError, ConstraintHalfWidth, ...
    DeltaEstimate, ConstraintMargin, ViolationAmount, IsFeasible, ...
    MaxViolation, FeasibilityRule, RNGProtocolId, StreamType, ...
    UseStreams, SeedMode, SeedDerivationId, GlobalSeed);

mappedObjective = evaluation.MappedOutputs.objective;
mappedConstraint = evaluation.MappedOutputs.constraints;
n = evaluation.NumReplications;
if ~isequal(size(mappedObjective), [n 1]) || ...
        ~isequal(size(mappedConstraint), [n 1]) || ...
        numel(metadata.contexts) ~= n
    error('SBSO:InventorySSBenchmark:MalformedEvaluationEvidence', ...
        'Mapped observations and RNG contexts must contain one row per replication.');
end

StudyId = repmat(protocol.StudyId, n, 1);
StudyVersion = repmat(protocol.StudyVersion, n, 1);
RunId = repmat(run.RunId, n, 1);
MacroReplicationId = repmat(run.MacroReplicationId, n, 1);
SolverName = repmat(run.SolverName, n, 1);
SolverId = repmat(run.SolverId, n, 1);
Stage = repmat(stage, n, 1);
EvaluationId = repmat(evaluation.EvaluationId, n, 1);
BatchId = repmat(string(evaluation.BatchId), n, 1);
XKey = repmat(string(evaluation.XKey), n, 1);
s = repmat(x(1), n, 1);
Q = repmat(x(2), n, 1);
S = repmat(sum(x), n, 1);
ReplicationIndex = zeros(n, 1);
ContextId = strings(n, 1);
Seed = zeros(n, 1);
ScenarioKey = strings(n, 1);
RNGProtocolId = strings(n, 1);
StreamType = repmat(string(metadata.streamType), n, 1);
UseStreams = repmat(logical(metadata.useStreams), n, 1);
SeedMode = repmat(string(metadata.seedMode), n, 1);
SeedDerivationId = repmat(string(metadata.seedDerivationId), n, 1);
GlobalSeed = repmat(metadata.rngManager.globalSeed, n, 1);

for replication = 1:n
    context = metadata.contexts{replication};
    plannedRow = localMatchPlannedContext( ...
        protocol, run, stage, metadata, context, planned, matchedRows);
    matchedRows(plannedRow) = true;
    ReplicationIndex(replication) = context.replicationIndex;
    ContextId(replication) = planned.ContextId(plannedRow);
    Seed(replication) = context.seed;
    ScenarioKey(replication) = string(context.scenarioKey);
    RNGProtocolId(replication) = string(context.rngProtocolId);
end

ObjectiveObservation = mappedObjective;
ConstraintObservation = mappedConstraint;
DeltaObservation = ConstraintObservation + 0.10;
observationRows = table(StudyId, StudyVersion, RunId, ...
    MacroReplicationId, SolverName, SolverId, Stage, EvaluationId, ...
    BatchId, ReplicationIndex, ContextId, XKey, s, Q, S, Seed, ...
    ScenarioKey, RNGProtocolId, StreamType, UseStreams, SeedMode, ...
    SeedDerivationId, GlobalSeed, ObjectiveObservation, ...
    ConstraintObservation, DeltaObservation);
end

function plannedRow = localMatchPlannedContext( ...
        protocol, run, stage, metadata, context, planned, matchedRows)
matching = planned.StudyId == protocol.StudyId & ...
    planned.StudyVersion == protocol.StudyVersion & ...
    planned.RunId == run.RunId & ...
    planned.WorkflowId == run.WorkflowId & ...
    planned.MacroReplicationId == run.MacroReplicationId & ...
    planned.Stage == stage & ...
    planned.GlobalSeed == context.metadata.globalSeed & ...
    planned.RNGProtocolId == string(context.rngProtocolId) & ...
    planned.StreamType == string(metadata.streamType) & ...
    planned.UseStreams == logical(metadata.useStreams) & ...
    planned.SeedMode == string(metadata.seedMode) & ...
    planned.SeedDerivationId == string(metadata.seedDerivationId) & ...
    planned.EvaluationId == context.evaluationId & ...
    planned.ReplicationIndex == context.replicationIndex & ...
    planned.ScenarioKey == string(context.scenarioKey) & ...
    planned.Seed == context.seed;

indices = find(matching);
if numel(indices) ~= 1 || matchedRows(indices)
    error('SBSO:InventorySSBenchmark:RNGExecutionMismatch', ...
        'An executed RNG context is unplanned, ambiguous, or duplicated.');
end
plannedRow = indices;
end

function localRequireRNGMetadata(protocol, run, stage, metadata)
required = { ...
    'contexts', 'rngProtocolId', 'streamType', 'useStreams', ...
    'seedMode', 'seedDerivationId', 'rngManager'};
if ~isstruct(metadata) || any(~isfield(metadata, required))
    error('SBSO:InventorySSBenchmark:RNGExecutionMismatch', ...
        'Evaluation RNG metadata is incomplete.');
end
manager = metadata.rngManager;
expectedSeed = run.OptimisationGlobalSeed;
if stage == "validation"
    expectedSeed = run.ValidationGlobalSeed;
end
if string(metadata.rngProtocolId) ~= protocol.RNG.RNGProtocolId || ...
        string(metadata.streamType) ~= protocol.RNG.StreamType || ...
        logical(metadata.useStreams) ~= protocol.RNG.UseStreams || ...
        string(metadata.seedMode) ~= protocol.RNG.SeedMode || ...
        string(metadata.seedDerivationId) ~= protocol.RNG.SeedDerivationId || ...
        manager.globalSeed ~= expectedSeed
    error('SBSO:InventorySSBenchmark:RNGExecutionMismatch', ...
        'Evaluation RNG metadata differs from the planned regime.');
end
end

function localRequireScalarEstimates(evaluation)
values = { ...
    evaluation.ObjectiveResult.Estimate, ...
    evaluation.ObjectiveResult.Variance, ...
    evaluation.ObjectiveResult.StandardError, ...
    evaluation.ObjectiveResult.HalfWidth, ...
    evaluation.ConstraintResult.Estimate, ...
    evaluation.ConstraintResult.Variance, ...
    evaluation.ConstraintResult.StandardError, ...
    evaluation.ConstraintResult.HalfWidth};
if any(cellfun(@numel, values) ~= 1) || ...
        numel(evaluation.FeasibilityResult.ConstraintMargins) ~= 1 || ...
        numel(evaluation.FeasibilityResult.ViolationAmounts) ~= 1
    error('SBSO:InventorySSBenchmark:MalformedEvaluationEvidence', ...
        'The inventory benchmark requires one objective and one constraint.');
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
if cursor ~= numel(batches)
    error('SBSO:InventorySSBenchmark:ArchiveEvidenceMismatch', ...
        'Archive batch enumeration is inconsistent.');
end
evaluationIds = cellfun(@(batch) batch.EvaluationId, batches);
[~, order] = sort(evaluationIds);
batches = batches(order);
end

function snapshot = localArchiveSnapshot(result)
snapshot = struct( ...
    'Records', result.Archive.numRecords(), ...
    'Batches', result.Archive.numBatches(), ...
    'Replications', result.Archive.totalReplications());
end

function localRequireUnchangedArchive(result, snapshot)
if result.Archive.numRecords() ~= snapshot.Records || ...
        result.Archive.numBatches() ~= snapshot.Batches || ...
        result.Archive.totalReplications() ~= snapshot.Replications
    error('SBSO:InventorySSBenchmark:ValidationModifiedOptimisationArchive', ...
        'Validation changed optimisation archive evidence.');
end
end

function audit = localRNGExecutionAudit( ...
        runPlan, planned, matched, optimisationRuns, validations, observations)
runCount = height(runPlan);
RunId = runPlan.RunId;
PlannedOptimisationContexts = zeros(runCount, 1);
ActualOptimisationContexts = zeros(runCount, 1);
MatchedOptimisationContexts = zeros(runCount, 1);
UnusedOptimisationContexts = zeros(runCount, 1);
PlannedValidationContexts = zeros(runCount, 1);
ActualValidationContexts = zeros(runCount, 1);
MatchedValidationContexts = zeros(runCount, 1);
UnusedValidationContexts = zeros(runCount, 1);
UnusedContextsExplained = true(runCount, 1);

for k = 1:runCount
    optPlan = planned.RunId == RunId(k) & planned.Stage == "optimisation";
    valPlan = planned.RunId == RunId(k) & planned.Stage == "validation";
    PlannedOptimisationContexts(k) = sum(optPlan);
    PlannedValidationContexts(k) = sum(valPlan);
    MatchedOptimisationContexts(k) = sum(matched & optPlan);
    MatchedValidationContexts(k) = sum(matched & valPlan);
    if isempty(observations)
        actualOpt = 0;
        actualVal = 0;
    else
        actualOpt = sum(observations.RunId == RunId(k) & ...
            observations.Stage == "optimisation");
        actualVal = sum(observations.RunId == RunId(k) & ...
            observations.Stage == "validation");
    end
    ActualOptimisationContexts(k) = actualOpt;
    ActualValidationContexts(k) = actualVal;
    UnusedOptimisationContexts(k) = ...
        PlannedOptimisationContexts(k) - MatchedOptimisationContexts(k);
    UnusedValidationContexts(k) = ...
        PlannedValidationContexts(k) - MatchedValidationContexts(k);

    optExplained = UnusedOptimisationContexts(k) == 0 || ...
        optimisationRuns.ExecutionStatus(k) == "failed" || ...
        strlength(optimisationRuns.TerminationStatus(k)) > 0;
    valExplained = UnusedValidationContexts(k) == 0 || ...
        ismember(validations.Status(k), ...
            ["not-performed", "failed", "no-valid-selected-candidate"]);
    UnusedContextsExplained(k) = optExplained && valExplained;
end

RunAuditTable = table(RunId, PlannedOptimisationContexts, ...
    ActualOptimisationContexts, MatchedOptimisationContexts, ...
    UnusedOptimisationContexts, PlannedValidationContexts, ...
    ActualValidationContexts, MatchedValidationContexts, ...
    UnusedValidationContexts, UnusedContextsExplained);

audit = struct();
audit.PlannedContexts = height(planned);
audit.ActualContexts = height(observations);
audit.MatchedContexts = sum(matched);
audit.UnusedReservedContexts = sum(~matched);
audit.PlannedOptimisationContexts = sum(PlannedOptimisationContexts);
audit.ActualOptimisationContexts = sum(ActualOptimisationContexts);
audit.PlannedValidationContexts = sum(PlannedValidationContexts);
audit.ActualValidationContexts = sum(ActualValidationContexts);
audit.AllUnusedContextsExplained = all(UnusedContextsExplained);
audit.RunAuditTable = RunAuditTable;
audit.MatchingPassed = audit.ActualContexts == audit.MatchedContexts && ...
    audit.ActualContexts <= audit.PlannedContexts;
audit.EvidenceComplete = ...
    all(optimisationRuns.ExecutionStatus ~= "failed") && ...
    all(validations.Status ~= "failed");
audit.Passed = audit.MatchingPassed && ...
    audit.AllUnusedContextsExplained && audit.EvidenceComplete;
end

function T = localPairwiseTable(protocol, runPlan, recommendations, validations)
mCount = protocol.MacroReplications;
StudyId = repmat(protocol.StudyId, mCount, 1);
StudyVersion = repmat(protocol.StudyVersion, mCount, 1);
MacroReplicationId = strings(mCount, 1);
RandomSearchRunId = strings(mCount, 1);
ArchiveBandSearchRunId = strings(mCount, 1);
RandomSearchRecommendationExists = false(mCount, 1);
ArchiveBandSearchRecommendationExists = false(mCount, 1);
RandomSearchValidationStatus = strings(mCount, 1);
ArchiveBandSearchValidationStatus = strings(mCount, 1);
RandomSearchValidationIsFeasible = false(mCount, 1);
ArchiveBandSearchValidationIsFeasible = false(mCount, 1);
RandomSearchMaxViolation = nan(mCount, 1);
ArchiveBandSearchMaxViolation = nan(mCount, 1);
RandomSearchValidationObjective = nan(mCount, 1);
ArchiveBandSearchValidationObjective = nan(mCount, 1);
Eligible = false(mCount, 1);
IneligibilityReason = strings(mCount, 1);
DeltaObjective = nan(mCount, 1);

for m = 1:mCount
    rs = runPlan.MacroReplicationIndex == m & ...
        runPlan.SolverName == protocol.RandomSearch.SolverName;
    absMask = runPlan.MacroReplicationIndex == m & ...
        runPlan.SolverName == protocol.ArchiveBandSearch.SolverName;
    if sum(rs) ~= 1 || sum(absMask) ~= 1
        error('SBSO:InventorySSBenchmark:InvalidPairing', ...
            'Each macro-replication must contain one run per solver.');
    end
    MacroReplicationId(m) = runPlan.MacroReplicationId(rs);
    RandomSearchRunId(m) = runPlan.RunId(rs);
    ArchiveBandSearchRunId(m) = runPlan.RunId(absMask);
    RandomSearchRecommendationExists(m) = ...
        recommendations.RecommendationExists(rs);
    ArchiveBandSearchRecommendationExists(m) = ...
        recommendations.RecommendationExists(absMask);
    RandomSearchValidationStatus(m) = validations.Status(rs);
    ArchiveBandSearchValidationStatus(m) = validations.Status(absMask);
    RandomSearchValidationIsFeasible(m) = ...
        validations.ValidationIsFeasible(rs);
    ArchiveBandSearchValidationIsFeasible(m) = ...
        validations.ValidationIsFeasible(absMask);
    RandomSearchMaxViolation(m) = validations.ValidationMaxViolation(rs);
    ArchiveBandSearchMaxViolation(m) = ...
        validations.ValidationMaxViolation(absMask);
    RandomSearchValidationObjective(m) = validations.ObjectiveEstimate(rs);
    ArchiveBandSearchValidationObjective(m) = ...
        validations.ObjectiveEstimate(absMask);

    [Eligible(m), IneligibilityReason(m)] = localPairEligibility( ...
        RandomSearchRecommendationExists(m), ...
        ArchiveBandSearchRecommendationExists(m), ...
        RandomSearchValidationStatus(m), ...
        ArchiveBandSearchValidationStatus(m), ...
        RandomSearchValidationIsFeasible(m), ...
        ArchiveBandSearchValidationIsFeasible(m));
    if Eligible(m)
        DeltaObjective(m) = ArchiveBandSearchValidationObjective(m) - ...
            RandomSearchValidationObjective(m);
    end
end

T = table(StudyId, StudyVersion, MacroReplicationId, ...
    RandomSearchRunId, ArchiveBandSearchRunId, ...
    RandomSearchRecommendationExists, ...
    ArchiveBandSearchRecommendationExists, RandomSearchValidationStatus, ...
    ArchiveBandSearchValidationStatus, RandomSearchValidationIsFeasible, ...
    ArchiveBandSearchValidationIsFeasible, RandomSearchMaxViolation, ...
    ArchiveBandSearchMaxViolation, RandomSearchValidationObjective, ...
    ArchiveBandSearchValidationObjective, Eligible, ...
    IneligibilityReason, DeltaObjective);
end

function [eligible, reason] = localPairEligibility( ...
        rsRecommendation, absRecommendation, rsStatus, absStatus, ...
        rsFeasible, absFeasible)
eligible = false;
if ~rsRecommendation && ~absRecommendation
    reason = "missing-both-recommendations";
elseif ~rsRecommendation
    reason = "missing-rs-recommendation";
elseif ~absRecommendation
    reason = "missing-abs-recommendation";
elseif rsStatus ~= "completed" || absStatus ~= "completed"
    reason = "validation-not-completed";
elseif ~rsFeasible || ~absFeasible
    reason = "validation-infeasible";
else
    eligible = true;
    reason = "eligible";
end
end

function T = localAggregateSolverTable( ...
        protocol, runPlan, optimisationRuns, recommendations, validations)
solverNames = [ ...
    protocol.RandomSearch.SolverName; ...
    protocol.ArchiveBandSearch.SolverName];
populations = ["all-validation-completed"; "validation-feasible"];
rowCount = numel(solverNames) * numel(populations);
StudyId = repmat(protocol.StudyId, rowCount, 1);
StudyVersion = repmat(protocol.StudyVersion, rowCount, 1);
SolverName = strings(rowCount, 1);
Population = strings(rowCount, 1);
PlannedRunCount = zeros(rowCount, 1);
CompletedRunCount = zeros(rowCount, 1);
RecommendationCount = zeros(rowCount, 1);
ValidationCompletedCount = zeros(rowCount, 1);
ValidationFeasibleCount = zeros(rowCount, 1);
ValidationFeasibleFraction = nan(rowCount, 1);
ObjectiveCount = zeros(rowCount, 1);
ObjectiveMean = nan(rowCount, 1);
ObjectiveMedian = nan(rowCount, 1);
ObjectiveSampleSD = nan(rowCount, 1);
ObjectiveSE = nan(rowCount, 1);
ObjectiveQ10 = nan(rowCount, 1);
ObjectiveQ25 = nan(rowCount, 1);
ObjectiveQ50 = nan(rowCount, 1);
ObjectiveQ75 = nan(rowCount, 1);
ObjectiveQ90 = nan(rowCount, 1);
MeanMaxViolation = nan(rowCount, 1);
MedianMaxViolation = nan(rowCount, 1);
MeanOptimisationReplications = nan(rowCount, 1);
MeanCandidateEvaluations = nan(rowCount, 1);

cursor = 0;
for solverIndex = 1:numel(solverNames)
    solverMask = runPlan.SolverName == solverNames(solverIndex);
    completedMask = solverMask & ...
        optimisationRuns.ExecutionStatus == "completed";
    validationCompletedMask = solverMask & validations.Status == "completed";
    feasibleMask = validationCompletedMask & ...
        validations.ValidationIsFeasible;
    for populationIndex = 1:numel(populations)
        cursor = cursor + 1;
        SolverName(cursor) = solverNames(solverIndex);
        Population(cursor) = populations(populationIndex);
        PlannedRunCount(cursor) = sum(solverMask);
        CompletedRunCount(cursor) = sum(completedMask);
        RecommendationCount(cursor) = sum( ...
            recommendations.RecommendationExists(solverMask));
        ValidationCompletedCount(cursor) = sum(validationCompletedMask);
        ValidationFeasibleCount(cursor) = sum(feasibleMask);
        if ValidationCompletedCount(cursor) > 0
            ValidationFeasibleFraction(cursor) = ...
                ValidationFeasibleCount(cursor) / ...
                ValidationCompletedCount(cursor);
        end
        if populations(populationIndex) == "all-validation-completed"
            populationMask = validationCompletedMask;
        else
            populationMask = feasibleMask;
        end
        objectiveValues = validations.ObjectiveEstimate(populationMask);
        violationValues = validations.ValidationMaxViolation(populationMask);
        summary = localNumericSummary(objectiveValues);
        ObjectiveCount(cursor) = summary.Count;
        ObjectiveMean(cursor) = summary.Mean;
        ObjectiveMedian(cursor) = summary.Median;
        ObjectiveSampleSD(cursor) = summary.SampleSD;
        ObjectiveSE(cursor) = summary.SE;
        ObjectiveQ10(cursor) = summary.Q10;
        ObjectiveQ25(cursor) = summary.Q25;
        ObjectiveQ50(cursor) = summary.Q50;
        ObjectiveQ75(cursor) = summary.Q75;
        ObjectiveQ90(cursor) = summary.Q90;
        if ~isempty(violationValues)
            MeanMaxViolation(cursor) = mean(violationValues);
            MedianMaxViolation(cursor) = median(violationValues);
        end
        effortReplications = optimisationRuns.NumOptimisationReplications( ...
            completedMask);
        effortEvaluations = optimisationRuns.NumCandidateEvaluations( ...
            completedMask);
        if ~isempty(effortReplications)
            MeanOptimisationReplications(cursor) = mean(effortReplications);
            MeanCandidateEvaluations(cursor) = mean(effortEvaluations);
        end
    end
end

T = table(StudyId, StudyVersion, SolverName, Population, ...
    PlannedRunCount, CompletedRunCount, RecommendationCount, ...
    ValidationCompletedCount, ValidationFeasibleCount, ...
    ValidationFeasibleFraction, ObjectiveCount, ObjectiveMean, ...
    ObjectiveMedian, ObjectiveSampleSD, ObjectiveSE, ObjectiveQ10, ...
    ObjectiveQ25, ObjectiveQ50, ObjectiveQ75, ObjectiveQ90, ...
    MeanMaxViolation, MedianMaxViolation, ...
    MeanOptimisationReplications, MeanCandidateEvaluations);
end

function T = localAggregatePairwiseTable(protocol, pairwise)
StudyId = protocol.StudyId;
StudyVersion = protocol.StudyVersion;
PlannedPairCount = height(pairwise);
EligiblePairCount = sum(pairwise.Eligible);
MissingRecommendationCount = sum(ismember( ...
    pairwise.IneligibilityReason, [ ...
    "missing-both-recommendations", "missing-rs-recommendation", ...
    "missing-abs-recommendation"]));
ValidationNotCompletedCount = sum( ...
    pairwise.IneligibilityReason == "validation-not-completed");
ValidationInfeasibleCount = sum( ...
    pairwise.IneligibilityReason == "validation-infeasible");
OtherIneligibleCount = PlannedPairCount - EligiblePairCount - ...
    MissingRecommendationCount - ValidationNotCompletedCount - ...
    ValidationInfeasibleCount;
summary = localNumericSummary(pairwise.DeltaObjective(pairwise.Eligible));
DeltaObjectiveCount = summary.Count;
DeltaObjectiveMean = summary.Mean;
DeltaObjectiveMedian = summary.Median;
DeltaObjectiveSampleSD = summary.SampleSD;
DeltaObjectiveSE = summary.SE;
DeltaObjectiveQ10 = summary.Q10;
DeltaObjectiveQ25 = summary.Q25;
DeltaObjectiveQ50 = summary.Q50;
DeltaObjectiveQ75 = summary.Q75;
DeltaObjectiveQ90 = summary.Q90;
T = table(StudyId, StudyVersion, PlannedPairCount, EligiblePairCount, ...
    MissingRecommendationCount, ValidationNotCompletedCount, ...
    ValidationInfeasibleCount, OtherIneligibleCount, ...
    DeltaObjectiveCount, DeltaObjectiveMean, DeltaObjectiveMedian, ...
    DeltaObjectiveSampleSD, DeltaObjectiveSE, DeltaObjectiveQ10, ...
    DeltaObjectiveQ25, DeltaObjectiveQ50, DeltaObjectiveQ75, ...
    DeltaObjectiveQ90);
end

function summary = localNumericSummary(values)
values = sort(double(values(:)));
values = values(isfinite(values));
n = numel(values);
summary = struct( ...
    'Count', n, 'Mean', NaN, 'Median', NaN, 'SampleSD', NaN, ...
    'SE', NaN, 'Q10', NaN, 'Q25', NaN, 'Q50', NaN, ...
    'Q75', NaN, 'Q90', NaN);
if n == 0
    return;
end
summary.Mean = mean(values);
summary.Median = localLinearQuantile(values, 0.50);
if n >= 2
    summary.SampleSD = std(values, 0);
    summary.SE = summary.SampleSD / sqrt(n);
end
summary.Q10 = localLinearQuantile(values, 0.10);
summary.Q25 = localLinearQuantile(values, 0.25);
summary.Q50 = localLinearQuantile(values, 0.50);
summary.Q75 = localLinearQuantile(values, 0.75);
summary.Q90 = localLinearQuantile(values, 0.90);
end

function q = localLinearQuantile(sortedValues, probability)
n = numel(sortedValues);
if n == 0
    q = NaN;
    return;
end
h = 1 + (n - 1) * probability;
lowerIndex = floor(h);
upperIndex = ceil(h);
if lowerIndex == upperIndex
    q = sortedValues(lowerIndex);
else
    fraction = h - lowerIndex;
    q = sortedValues(lowerIndex) + fraction * ...
        (sortedValues(upperIndex) - sortedValues(lowerIndex));
end
end

function status = localStudyStatus(optimisationRuns, validations)
if all(optimisationRuns.ExecutionStatus == "completed") && ...
        all(ismember(validations.Status, ...
            ["completed", "not-performed", "no-valid-selected-candidate"]))
    status = "completed";
else
    status = "completed-with-failures";
end
end

function output = localAppendTable(output, rows)
if isempty(output) && width(output) == 0
    output = rows;
else
    output = [output; rows];
end
end

function raw = localEmptyRawRun()
raw = struct();
raw.OptimisationProblemSummary = struct();
raw.SolverSummary = struct();
raw.SolverResult = [];
raw.ValidationProblemSummary = struct();
raw.ValidationProtocolSummary = struct();
raw.ValidationResult = [];
end
