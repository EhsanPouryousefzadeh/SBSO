function plan = makeInventorySSBenchmarkPlan(protocol)
%MAKEINVENTORYSSBENCHMARKPLAN Build and preflight a benchmark run plan.
%   PLAN = MAKEINVENTORYSSBENCHMARKPLAN(PROTOCOL) validates the protocol,
%   builds every optimisation and validation RNG context, and runs the
%   deterministic study-wide RNG preflight. It performs no simulation,
%   optimisation, or validation.

protocol = localValidateProtocol(protocol);
runPlan = localRunPlan(protocol);
rngSchedule = localRNGSchedule(protocol, runPlan);
rngPreflight = sbso.rng.preflightRNGSchedule(rngSchedule);

plan = struct();
plan.Protocol = protocol;
plan.RunPlanTable = runPlan;
plan.RNGSchedule = rngSchedule;
plan.RNGPreflight = rngPreflight;
plan.RNGContextTable = rngPreflight.ContextTable;
plan.StudyPlanTable = localStudyPlanTable(protocol, runPlan, rngPreflight);
end

function protocol = localValidateProtocol(protocol)
if ~(isstruct(protocol) && isscalar(protocol))
    localInvalidProtocol('Protocol must be a scalar struct.');
end

required = { ...
    'StudyId', 'StudyVersion', 'SchemaVersion', 'MacroReplications', ...
    'ConfidenceLevel', 'RNG', 'RandomSearch', 'ArchiveBandSearch', ...
    'Validation', 'SeedSchedule'};
localRequireFields(protocol, required, 'protocol');

protocol.StudyId = localText(protocol.StudyId, 'StudyId');
protocol.StudyVersion = localText(protocol.StudyVersion, 'StudyVersion');
protocol.SchemaVersion = localText(protocol.SchemaVersion, 'SchemaVersion');
protocol.MacroReplications = localPositiveInteger( ...
    protocol.MacroReplications, 'MacroReplications');
protocol.ConfidenceLevel = localProbability( ...
    protocol.ConfidenceLevel, 'ConfidenceLevel');

protocol.RNG = localValidateRNG(protocol.RNG);
protocol.RandomSearch = localValidateRandomSearch(protocol.RandomSearch);
protocol.ArchiveBandSearch = localValidateArchiveBandSearch( ...
    protocol.ArchiveBandSearch);
protocol.Validation = localValidateValidation(protocol.Validation);
protocol.SeedSchedule = localValidateSeedSchedule(protocol.SeedSchedule);
end

function value = localValidateRNG(value)
localRequireScalarStruct(value, 'RNG');
localRequireFields(value, { ...
    'RNGProtocolId', 'StreamType', 'UseStreams', 'SeedMode', ...
    'SeedDerivationId'}, 'RNG');
value.RNGProtocolId = localText(value.RNGProtocolId, 'RNGProtocolId');
value.StreamType = localText(value.StreamType, 'StreamType');
value.UseStreams = localLogical(value.UseStreams, 'UseStreams');
value.SeedMode = localText(value.SeedMode, 'SeedMode');
value.SeedDerivationId = localText( ...
    value.SeedDerivationId, 'SeedDerivationId');

if value.SeedMode ~= "evaluation"
    localInvalidProtocol('The inventory benchmark requires evaluation seed mode.');
end
if value.SeedDerivationId ~= "corrected-exact-v2"
    localInvalidProtocol( ...
        'The inventory benchmark requires corrected-exact-v2 seed derivation.');
end
if ~value.UseStreams
    localInvalidProtocol('The inventory benchmark requires RandStream contexts.');
end
end

function value = localValidateRandomSearch(value)
localRequireScalarStruct(value, 'RandomSearch');
fields = { ...
    'SolverName', 'SolverId', 'WorkflowId', 'NumCandidates', ...
    'NumReplicationsPerCandidate', 'MaxOptimisationReplications', ...
    'MaxCandidateEvaluations', 'IncumbentRule', 'Verbose'};
localRequireFields(value, fields, 'RandomSearch');
value.SolverName = localText(value.SolverName, 'RandomSearch.SolverName');
value.SolverId = localText(value.SolverId, 'RandomSearch.SolverId');
value.WorkflowId = localText(value.WorkflowId, 'RandomSearch.WorkflowId');
value.NumCandidates = localPositiveInteger( ...
    value.NumCandidates, 'RandomSearch.NumCandidates');
value.NumReplicationsPerCandidate = localPositiveInteger( ...
    value.NumReplicationsPerCandidate, ...
    'RandomSearch.NumReplicationsPerCandidate');
value.MaxOptimisationReplications = localPositiveInteger( ...
    value.MaxOptimisationReplications, ...
    'RandomSearch.MaxOptimisationReplications');
value.MaxCandidateEvaluations = localPositiveInteger( ...
    value.MaxCandidateEvaluations, 'RandomSearch.MaxCandidateEvaluations');
value.IncumbentRule = localText( ...
    value.IncumbentRule, 'RandomSearch.IncumbentRule');
value.Verbose = localLogical(value.Verbose, 'RandomSearch.Verbose');
localValidateEvaluationCapacity(value.NumCandidates, ...
    value.MaxCandidateEvaluations, value.NumReplicationsPerCandidate, ...
    value.MaxOptimisationReplications, 'RandomSearch');
end

function value = localValidateArchiveBandSearch(value)
localRequireScalarStruct(value, 'ArchiveBandSearch');
fields = { ...
    'SolverName', 'SolverId', 'WorkflowId', 'NumCandidates', ...
    'NumInitialCandidates', 'NumReplicationsPerCandidate', ...
    'MaxOptimisationReplications', 'CandidatePoolSize', ...
    'LocalCandidateProbability', 'InitialBandFraction', ...
    'FinalBandFraction', 'EliteFraction', 'ExplorationWeight', ...
    'ExplorationDecay', 'LipschitzInflation', 'MinimumLipschitz', ...
    'AllowReevaluation', 'MaxReplicationsPerPoint', ...
    'DuplicateTolerance', 'MaxCandidateGenerationAttempts', ...
    'IncumbentRule'};
localRequireFields(value, fields, 'ArchiveBandSearch');
textFields = {'SolverName', 'SolverId', 'WorkflowId', 'IncumbentRule'};
for k = 1:numel(textFields)
    field = textFields{k};
    value.(field) = localText(value.(field), ...
        ['ArchiveBandSearch.' field]);
end
integerFields = { ...
    'NumCandidates', 'NumInitialCandidates', ...
    'NumReplicationsPerCandidate', 'MaxOptimisationReplications', ...
    'CandidatePoolSize', 'MaxCandidateGenerationAttempts'};
for k = 1:numel(integerFields)
    field = integerFields{k};
    value.(field) = localPositiveInteger(value.(field), ...
        ['ArchiveBandSearch.' field]);
end
if value.NumInitialCandidates > value.NumCandidates
    localInvalidProtocol( ...
        'ArchiveBandSearch.NumInitialCandidates exceeds NumCandidates.');
end
probabilityFields = { ...
    'LocalCandidateProbability', 'InitialBandFraction', ...
    'FinalBandFraction', 'EliteFraction', 'ExplorationDecay'};
for k = 1:numel(probabilityFields)
    field = probabilityFields{k};
    value.(field) = localClosedProbability(value.(field), ...
        ['ArchiveBandSearch.' field]);
end
value.ExplorationWeight = localNonnegativeFinite( ...
    value.ExplorationWeight, 'ArchiveBandSearch.ExplorationWeight');
value.LipschitzInflation = localPositiveFinite( ...
    value.LipschitzInflation, 'ArchiveBandSearch.LipschitzInflation');
value.MinimumLipschitz = localPositiveFinite( ...
    value.MinimumLipschitz, 'ArchiveBandSearch.MinimumLipschitz');
value.DuplicateTolerance = localNonnegativeFinite( ...
    value.DuplicateTolerance, 'ArchiveBandSearch.DuplicateTolerance');
value.AllowReevaluation = localLogical( ...
    value.AllowReevaluation, 'ArchiveBandSearch.AllowReevaluation');
if ~(isnumeric(value.MaxReplicationsPerPoint) && ...
        isreal(value.MaxReplicationsPerPoint) && ...
        isscalar(value.MaxReplicationsPerPoint) && ...
        (isinf(value.MaxReplicationsPerPoint) || ...
         (isfinite(value.MaxReplicationsPerPoint) && ...
          value.MaxReplicationsPerPoint >= 1 && ...
          value.MaxReplicationsPerPoint == floor(value.MaxReplicationsPerPoint))))
    localInvalidProtocol( ...
        'ArchiveBandSearch.MaxReplicationsPerPoint is invalid.');
end
localValidateEvaluationCapacity(value.NumCandidates, value.NumCandidates, ...
    value.NumReplicationsPerCandidate, ...
    value.MaxOptimisationReplications, 'ArchiveBandSearch');
end

function value = localValidateValidation(value)
localRequireScalarStruct(value, 'Validation');
fields = { ...
    'ProtocolName', 'ProtocolId', 'CandidateSource', 'ShortlistSize', ...
    'SelectionRule', 'AllowDiagnosticFallback', ...
    'NumValidationReplications', 'MaxValidationReplications'};
localRequireFields(value, fields, 'Validation');
textFields = {'ProtocolName', 'ProtocolId', 'CandidateSource', 'SelectionRule'};
for k = 1:numel(textFields)
    field = textFields{k};
    value.(field) = localText(value.(field), ['Validation.' field]);
end
value.ShortlistSize = localPositiveInteger( ...
    value.ShortlistSize, 'Validation.ShortlistSize');
value.NumValidationReplications = localPositiveInteger( ...
    value.NumValidationReplications, 'Validation.NumValidationReplications');
value.MaxValidationReplications = localPositiveInteger( ...
    value.MaxValidationReplications, 'Validation.MaxValidationReplications');
value.AllowDiagnosticFallback = localLogical( ...
    value.AllowDiagnosticFallback, 'Validation.AllowDiagnosticFallback');
if value.CandidateSource ~= "incumbent" || value.ShortlistSize ~= 1 || ...
        value.MaxValidationReplications < value.NumValidationReplications
    localInvalidProtocol('The validation configuration is inconsistent.');
end
end

function value = localValidateSeedSchedule(value)
localRequireScalarStruct(value, 'SeedSchedule');
fields = { ...
    'RandomSearchCandidateSeedBase', ...
    'ArchiveBandSearchCandidateSeedBase', ...
    'RandomSearchOptimisationGlobalSeedBase', ...
    'ArchiveBandSearchOptimisationGlobalSeedBase', ...
    'RandomSearchValidationGlobalSeedBase', ...
    'ArchiveBandSearchValidationGlobalSeedBase'};
localRequireFields(value, fields, 'SeedSchedule');
for k = 1:numel(fields)
    field = fields{k};
    value.(field) = localSeed(value.(field), ['SeedSchedule.' field]);
end
end

function localValidateEvaluationCapacity(numCandidates, maxEvaluations, ...
        replications, maxReplications, name)
planned = min([numCandidates, maxEvaluations, ...
    floor(maxReplications / replications)]);
if planned < 1
    localInvalidProtocol([name ' has no executable candidate evaluation.']);
end
end

function T = localRunPlan(protocol)
runCount = 2 * protocol.MacroReplications;
StudyId = repmat(protocol.StudyId, runCount, 1);
StudyVersion = repmat(protocol.StudyVersion, runCount, 1);
RunId = strings(runCount, 1);
MacroReplicationId = strings(runCount, 1);
MacroReplicationIndex = zeros(runCount, 1);
SolverName = strings(runCount, 1);
SolverId = strings(runCount, 1);
WorkflowId = strings(runCount, 1);
CandidateSeed = zeros(runCount, 1);
OptimisationGlobalSeed = zeros(runCount, 1);
ValidationGlobalSeed = zeros(runCount, 1);
PlannedCandidateEvaluations = zeros(runCount, 1);
PlannedOptimisationReplications = zeros(runCount, 1);
PlannedValidationReplications = repmat( ...
    protocol.Validation.NumValidationReplications, runCount, 1);
PlannedStatus = repmat("planned", runCount, 1);

for m = 1:protocol.MacroReplications
    macroId = string(compose('macro-%02d', m));
    rsRow = 2 * m - 1;
    absRow = 2 * m;

    MacroReplicationId([rsRow absRow]) = macroId;
    MacroReplicationIndex([rsRow absRow]) = m;

    if protocol.StudyId == "inventorySS-rs-abs-benchmark" && ...
            protocol.StudyVersion == "1"
        runPrefix = "inventorySS-rs-abs-v1";
    else
        runPrefix = protocol.StudyId + "-v" + protocol.StudyVersion;
    end
    RunId(rsRow) = runPrefix + string(compose('-m%02d-rs', m));
    SolverName(rsRow) = protocol.RandomSearch.SolverName;
    SolverId(rsRow) = protocol.RandomSearch.SolverId;
    WorkflowId(rsRow) = protocol.RandomSearch.WorkflowId;
    CandidateSeed(rsRow) = ...
        protocol.SeedSchedule.RandomSearchCandidateSeedBase + m;
    OptimisationGlobalSeed(rsRow) = ...
        protocol.SeedSchedule.RandomSearchOptimisationGlobalSeedBase + m;
    ValidationGlobalSeed(rsRow) = ...
        protocol.SeedSchedule.RandomSearchValidationGlobalSeedBase + m;
    PlannedCandidateEvaluations(rsRow) = min([ ...
        protocol.RandomSearch.NumCandidates, ...
        protocol.RandomSearch.MaxCandidateEvaluations, ...
        floor(protocol.RandomSearch.MaxOptimisationReplications / ...
            protocol.RandomSearch.NumReplicationsPerCandidate)]);
    PlannedOptimisationReplications(rsRow) = ...
        PlannedCandidateEvaluations(rsRow) * ...
        protocol.RandomSearch.NumReplicationsPerCandidate;

    RunId(absRow) = runPrefix + string(compose('-m%02d-abs', m));
    SolverName(absRow) = protocol.ArchiveBandSearch.SolverName;
    SolverId(absRow) = protocol.ArchiveBandSearch.SolverId;
    WorkflowId(absRow) = protocol.ArchiveBandSearch.WorkflowId;
    CandidateSeed(absRow) = ...
        protocol.SeedSchedule.ArchiveBandSearchCandidateSeedBase + m;
    OptimisationGlobalSeed(absRow) = ...
        protocol.SeedSchedule.ArchiveBandSearchOptimisationGlobalSeedBase + m;
    ValidationGlobalSeed(absRow) = ...
        protocol.SeedSchedule.ArchiveBandSearchValidationGlobalSeedBase + m;
    PlannedCandidateEvaluations(absRow) = min( ...
        protocol.ArchiveBandSearch.NumCandidates, ...
        floor(protocol.ArchiveBandSearch.MaxOptimisationReplications / ...
            protocol.ArchiveBandSearch.NumReplicationsPerCandidate));
    PlannedOptimisationReplications(absRow) = ...
        PlannedCandidateEvaluations(absRow) * ...
        protocol.ArchiveBandSearch.NumReplicationsPerCandidate;
end

T = table(StudyId, StudyVersion, RunId, MacroReplicationId, ...
    MacroReplicationIndex, SolverName, SolverId, WorkflowId, ...
    CandidateSeed, OptimisationGlobalSeed, ValidationGlobalSeed, ...
    PlannedCandidateEvaluations, PlannedOptimisationReplications, ...
    PlannedValidationReplications, PlannedStatus);
end

function schedule = localRNGSchedule(protocol, runPlan)
rowCount = sum(runPlan.PlannedOptimisationReplications) + ...
    sum(runPlan.PlannedValidationReplications);
StudyId = strings(rowCount, 1);
StudyVersion = strings(rowCount, 1);
ContextId = strings(rowCount, 1);
RunId = strings(rowCount, 1);
WorkflowId = strings(rowCount, 1);
MacroReplicationId = strings(rowCount, 1);
Stage = strings(rowCount, 1);
GlobalSeed = zeros(rowCount, 1);
RNGProtocolId = strings(rowCount, 1);
StreamType = strings(rowCount, 1);
UseStreams = false(rowCount, 1);
SeedMode = strings(rowCount, 1);
SeedDerivationId = strings(rowCount, 1);
EvaluationId = zeros(rowCount, 1);
ReplicationIndex = zeros(rowCount, 1);
ScenarioKey = strings(rowCount, 1);
Relationship = repmat("independent", rowCount, 1);
SharingGroupId = strings(rowCount, 1);

cursor = 0;
for runIndex = 1:height(runPlan)
    repetitions = localOptimisationReplicationCount( ...
        protocol, runPlan.SolverName(runIndex));
    evaluations = runPlan.PlannedCandidateEvaluations(runIndex);
    n = evaluations * repetitions;
    rows = cursor + (1:n);
    evalIds = repelem((1:evaluations).', repetitions);
    repIndices = repmat((1:repetitions).', evaluations, 1);
    [StudyId, StudyVersion, ContextId, RunId, WorkflowId, ...
        MacroReplicationId, Stage, GlobalSeed, RNGProtocolId, ...
        StreamType, UseStreams, SeedMode, SeedDerivationId, ...
        EvaluationId, ReplicationIndex, ScenarioKey] = ...
        localAssignScheduleRows(protocol, runPlan, runIndex, rows, ...
        "optimisation", runPlan.OptimisationGlobalSeed(runIndex), ...
        evalIds, repIndices, StudyId, StudyVersion, ContextId, RunId, ...
        WorkflowId, MacroReplicationId, Stage, GlobalSeed, ...
        RNGProtocolId, StreamType, UseStreams, SeedMode, ...
        SeedDerivationId, EvaluationId, ReplicationIndex, ScenarioKey);
    cursor = cursor + n;

    n = runPlan.PlannedValidationReplications(runIndex);
    rows = cursor + (1:n);
    evalIds = ones(n, 1);
    repIndices = (1:n).';
    [StudyId, StudyVersion, ContextId, RunId, WorkflowId, ...
        MacroReplicationId, Stage, GlobalSeed, RNGProtocolId, ...
        StreamType, UseStreams, SeedMode, SeedDerivationId, ...
        EvaluationId, ReplicationIndex, ScenarioKey] = ...
        localAssignScheduleRows(protocol, runPlan, runIndex, rows, ...
        "validation", runPlan.ValidationGlobalSeed(runIndex), ...
        evalIds, repIndices, StudyId, StudyVersion, ContextId, RunId, ...
        WorkflowId, MacroReplicationId, Stage, GlobalSeed, ...
        RNGProtocolId, StreamType, UseStreams, SeedMode, ...
        SeedDerivationId, EvaluationId, ReplicationIndex, ScenarioKey);
    cursor = cursor + n;
end

schedule = table(StudyId, StudyVersion, ContextId, RunId, WorkflowId, ...
    MacroReplicationId, Stage, GlobalSeed, RNGProtocolId, StreamType, ...
    UseStreams, SeedMode, SeedDerivationId, EvaluationId, ...
    ReplicationIndex, ScenarioKey, Relationship, SharingGroupId);
end

function count = localOptimisationReplicationCount(protocol, solverName)
if solverName == protocol.RandomSearch.SolverName
    count = protocol.RandomSearch.NumReplicationsPerCandidate;
else
    count = protocol.ArchiveBandSearch.NumReplicationsPerCandidate;
end
end

function varargout = localAssignScheduleRows(protocol, runPlan, runIndex, ...
        rows, stageValue, globalSeedValue, evalIds, repIndices, varargin)
[StudyId, StudyVersion, ContextId, RunId, WorkflowId, ...
    MacroReplicationId, Stage, GlobalSeed, RNGProtocolId, StreamType, ...
    UseStreams, SeedMode, SeedDerivationId, EvaluationId, ...
    ReplicationIndex, ScenarioKey] = varargin{:};

n = numel(rows);
StudyId(rows) = protocol.StudyId;
StudyVersion(rows) = protocol.StudyVersion;
RunId(rows) = runPlan.RunId(runIndex);
WorkflowId(rows) = runPlan.WorkflowId(runIndex);
MacroReplicationId(rows) = runPlan.MacroReplicationId(runIndex);
Stage(rows) = stageValue;
GlobalSeed(rows) = globalSeedValue;
RNGProtocolId(rows) = protocol.RNG.RNGProtocolId;
StreamType(rows) = protocol.RNG.StreamType;
UseStreams(rows) = protocol.RNG.UseStreams;
SeedMode(rows) = protocol.RNG.SeedMode;
SeedDerivationId(rows) = protocol.RNG.SeedDerivationId;
EvaluationId(rows) = evalIds;
ReplicationIndex(rows) = repIndices;
ScenarioKey(rows) = string(compose('scenario_%08d', repIndices));
ContextId(rows) = runPlan.RunId(runIndex) + "|" + stageValue + ...
    "|eval-" + string(compose('%04d', evalIds)) + ...
    "|rep-" + string(compose('%04d', repIndices));

varargout = {StudyId, StudyVersion, ContextId, RunId, WorkflowId, ...
    MacroReplicationId, Stage, GlobalSeed, RNGProtocolId, StreamType, ...
    UseStreams, SeedMode, SeedDerivationId, EvaluationId, ...
    ReplicationIndex, ScenarioKey};
if n == 0
    localInvalidProtocol('A planned schedule block is empty.');
end
end

function T = localStudyPlanTable(protocol, runPlan, preflight)
StudyId = protocol.StudyId;
StudyVersion = protocol.StudyVersion;
SchemaVersion = protocol.SchemaVersion;
RepositoryCommit = localRepositoryCommit();
MATLABVersion = string(version);
MATLABRelease = string(version('-release'));
MacroReplications = protocol.MacroReplications;
SolverCount = 2;
OptimisationBudgetPerRun = protocol.RandomSearch.MaxOptimisationReplications;
ValidationBudgetPerRun = protocol.Validation.MaxValidationReplications;
PlannedRunCount = height(runPlan);
PlannedOptimisationContexts = sum( ...
    runPlan.PlannedOptimisationReplications);
PlannedValidationContexts = sum(runPlan.PlannedValidationReplications);
PlannedTotalContexts = preflight.Summary.TotalPlannedContexts;
RNGProtocolId = protocol.RNG.RNGProtocolId;
StreamType = protocol.RNG.StreamType;
UseStreams = protocol.RNG.UseStreams;
SeedMode = protocol.RNG.SeedMode;
SeedDerivationId = protocol.RNG.SeedDerivationId;
PreflightStatus = string(localPassFail(preflight.Passed));
PreflightAccidentalCollisionGroups = ...
    preflight.Summary.AccidentalCollisionGroups;
PreflightAccidentalCollisionPairs = ...
    preflight.Summary.AccidentalCollisionPairs;
PreflightInvalidSharingGroups = preflight.Summary.InvalidSharingGroups;

T = table(StudyId, StudyVersion, SchemaVersion, RepositoryCommit, ...
    MATLABVersion, MATLABRelease, MacroReplications, SolverCount, ...
    OptimisationBudgetPerRun, ValidationBudgetPerRun, PlannedRunCount, ...
    PlannedOptimisationContexts, PlannedValidationContexts, ...
    PlannedTotalContexts, RNGProtocolId, StreamType, UseStreams, ...
    SeedMode, SeedDerivationId, PreflightStatus, ...
    PreflightAccidentalCollisionGroups, ...
    PreflightAccidentalCollisionPairs, PreflightInvalidSharingGroups);
end

function value = localPassFail(tf)
if tf
    value = "passed";
else
    value = "failed";
end
end

function commit = localRepositoryCommit()
commit = "";
try
    inventoryDirectory = fileparts(mfilename('fullpath'));
    repositoryRoot = fileparts(fileparts(inventoryDirectory));
    command = sprintf('git -C "%s" rev-parse HEAD', repositoryRoot);
    [status, output] = system(command);
    if status == 0
        candidate = string(strtrim(output));
        if isscalar(candidate) && strlength(candidate) > 0
            commit = candidate;
        end
    end
catch
    commit = "";
end
end

function localRequireFields(value, fields, name)
missing = fields(~isfield(value, fields));
if ~isempty(missing)
    localInvalidProtocol(sprintf('%s is missing field %s.', ...
        name, missing{1}));
end
end

function localRequireScalarStruct(value, name)
if ~(isstruct(value) && isscalar(value))
    localInvalidProtocol([name ' must be a scalar struct.']);
end
end

function value = localText(value, name)
if ischar(value)
    value = string(value);
end
if ~(isstring(value) && isscalar(value) && ~ismissing(value) && ...
        strlength(strtrim(value)) > 0)
    localInvalidProtocol([name ' must be nonempty scalar text.']);
end
value = strtrim(value);
end

function value = localPositiveInteger(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 1 && value == floor(value))
    localInvalidProtocol([name ' must be a positive integer scalar.']);
end
value = double(value);
end

function value = localSeed(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && value <= 2^32 - 1 && ...
        value == floor(value))
    localInvalidProtocol([name ' must be a valid RNG seed base.']);
end
value = double(value);
end

function value = localProbability(value, name)
value = localFiniteScalar(value, name);
if value <= 0 || value >= 1
    localInvalidProtocol([name ' must be strictly between zero and one.']);
end
end

function value = localClosedProbability(value, name)
value = localFiniteScalar(value, name);
if value < 0 || value > 1
    localInvalidProtocol([name ' must be between zero and one.']);
end
end

function value = localPositiveFinite(value, name)
value = localFiniteScalar(value, name);
if value <= 0
    localInvalidProtocol([name ' must be positive.']);
end
end

function value = localNonnegativeFinite(value, name)
value = localFiniteScalar(value, name);
if value < 0
    localInvalidProtocol([name ' must be nonnegative.']);
end
end

function value = localFiniteScalar(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value))
    localInvalidProtocol([name ' must be a finite real numeric scalar.']);
end
value = double(value);
end

function value = localLogical(value, name)
if islogical(value) && isscalar(value)
    return;
end
if isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && (value == 0 || value == 1)
    value = logical(value);
    return;
end
localInvalidProtocol([name ' must be a logical scalar.']);
end

function localInvalidProtocol(message)
error('SBSO:InventorySSBenchmark:InvalidProtocol', '%s', message);
end
