function manifest = bbobNoisyTierCOptimisationManifest(sourceCommit)
%BBOBNOISYTIERCOPTIMISATIONMANIFEST Build the official optimisation plan.
%   MANIFEST = BBOBNOISYTIERCOPTIMISATIONMANIFEST(SOURCECOMMIT) returns
%   the deterministic Tier-C run definitions and finite-study RNG
%   allocations. SOURCECOMMIT is retained as provenance and must be a
%   40-character hexadecimal Git commit. This function performs no
%   simulation, optimisation, validation, or file-system operations.

sourceCommit = localSourceCommit(sourceCommit);
protocol = bbobNoisyTierCProtocol();
design = protocol.Design;
studyId = "bbob-noisy-tier-c";
studyVersion = "official-optimisation-v2";
manifestId = "bbob-noisy-tier-c-optimisation-manifest-v2-" + ...
    extractBefore(sourceCommit, 13);
rngProtocolId = protocol.ProtocolId + "-official-optimisation-rng-v1";

functionIds = design.FunctionIds;
dimensions = design.Dimensions;
instanceIds = design.InstanceIds;
macroreplications = design.MacroreplicationsPerInstance;
solverNames = design.Solvers.SolverName;
batchSize = design.OptimisationBatchSize;
runCount = protocol.Optimisation.OfficialRunCount;

SchemaVersion = repmat("1", runCount, 1);
StudyId = repmat(studyId, runCount, 1);
ProtocolId = repmat(protocol.ProtocolId, runCount, 1);
SourceCommit = repmat(sourceCommit, runCount, 1);
ManifestId = repmat(manifestId, runCount, 1);
RunOrdinal = (1:runCount).';
RunId = strings(runCount, 1);
FunctionId = zeros(runCount, 1);
Dimension = zeros(runCount, 1);
InstanceId = zeros(runCount, 1);
MacroreplicationIndex = zeros(runCount, 1);
SolverName = strings(runCount, 1);
OptimisationBatchSize = repmat(batchSize, runCount, 1);
BudgetReplications = zeros(runCount, 1);
Checkpoint25Replications = zeros(runCount, 1);
Checkpoint50Replications = zeros(runCount, 1);
Checkpoint100Replications = zeros(runCount, 1);
PlannedCandidateEvaluations = zeros(runCount, 1);
AtomicActionReplicationCost = zeros(runCount, 1);
SimulationRNGRole = repmat( ...
    "official-optimisation-simulation", runCount, 1);
SimulationRNGBlockId = strings(runCount, 1);
SimulationBlockStart = zeros(runCount, 1);
SimulationEvaluationIdBase = ones(runCount, 1);
SimulationEvaluationCount = zeros(runCount, 1);
SimulationReplicationStride = repmat(batchSize, runCount, 1);
SimulationExpectedFirstSeed = zeros(runCount, 1);
SimulationExpectedLastSeed = zeros(runCount, 1);
SimulationRNGProtocolId = repmat(rngProtocolId, runCount, 1);
SimulationSeedDerivationId = repmat( ...
    protocol.RNG.SeedDerivationId, runCount, 1);
SolverControlRole = strings(runCount, 1);
SolverControlBlockId = strings(runCount, 1);
SolverControlSeed = zeros(runCount, 1);
SolverControlSeedDerivationId = repmat( ...
    "direct-seed-v1", runCount, 1);

solverCounters = zeros(numel(solverNames), 1);
simulationOffset = 0;
row = 0;
for functionId = functionIds
    for dimension = dimensions
        budget = localBudget(protocol, dimension);
        for instanceId = instanceIds
            for macroreplicationIndex = 1:macroreplications
                for solverIndex = 1:numel(solverNames)
                    row = row + 1;
                    solverName = solverNames(solverIndex);
                    solverCounters(solverIndex) = ...
                        solverCounters(solverIndex) + 1;
                    solverToken = localSolverToken(solverName);
                    runId = string(sprintf( ...
                        'tier-c-f%03d-d%02d-i%02d-m%02d-%s', ...
                        functionId, dimension, instanceId, ...
                        macroreplicationIndex, solverToken));

                    FunctionId(row) = functionId;
                    Dimension(row) = dimension;
                    InstanceId(row) = instanceId;
                    MacroreplicationIndex(row) = macroreplicationIndex;
                    SolverName(row) = solverName;
                    RunId(row) = runId;
                    BudgetReplications(row) = budget;
                    Checkpoint25Replications(row) = budget / 4;
                    Checkpoint50Replications(row) = budget / 2;
                    Checkpoint100Replications(row) = budget;
                    PlannedCandidateEvaluations(row) = budget / batchSize;
                    if solverName == "SPSA"
                        AtomicActionReplicationCost(row) = 2 * batchSize;
                    else
                        AtomicActionReplicationCost(row) = batchSize;
                    end

                    SimulationRNGBlockId(row) = "sim-" + runId;
                    SimulationBlockStart(row) = simulationOffset;
                    SimulationEvaluationCount(row) = budget / batchSize;
                    SimulationExpectedFirstSeed(row) = simulationOffset;
                    SimulationExpectedLastSeed(row) = ...
                        simulationOffset + budget - 1;
                    simulationOffset = simulationOffset + budget;

                    [controlRole, controlBlockStart] = ...
                        localControlRole(protocol, solverName);
                    SolverControlRole(row) = controlRole;
                    SolverControlBlockId(row) = ...
                        "control-" + solverToken;
                    SolverControlSeed(row) = controlBlockStart + ...
                        solverCounters(solverIndex) - 1;
                end
            end
        end
    end
end

runs = table( ...
    SchemaVersion, StudyId, ProtocolId, SourceCommit, ManifestId, ...
    RunOrdinal, RunId, FunctionId, Dimension, InstanceId, ...
    MacroreplicationIndex, SolverName, OptimisationBatchSize, ...
    BudgetReplications, Checkpoint25Replications, ...
    Checkpoint50Replications, Checkpoint100Replications, ...
    PlannedCandidateEvaluations, AtomicActionReplicationCost, ...
    SimulationRNGRole, SimulationRNGBlockId, SimulationBlockStart, ...
    SimulationEvaluationIdBase, SimulationEvaluationCount, ...
    SimulationReplicationStride, SimulationExpectedFirstSeed, ...
    SimulationExpectedLastSeed, SimulationRNGProtocolId, ...
    SimulationSeedDerivationId, SolverControlRole, ...
    SolverControlBlockId, SolverControlSeed, ...
    SolverControlSeedDerivationId);

rngBlockManifest = localRNGBlockManifest( ...
    runs, studyId, studyVersion, protocol, solverNames);
rngPreflight = sbso.rng.preflightFiniteStudyRNGBlocks( ...
    rngBlockManifest, protocol.RNG.RoleRegistry);
if ~rngPreflight.Passed
    error('SBSO:BBOBNoisyTierC:OptimisationRNGPreflightFailed', ...
        'The official optimisation RNG allocation failed preflight.');
end

manifest = struct();
manifest.SchemaVersion = "1";
manifest.StudyId = studyId;
manifest.StudyVersion = studyVersion;
manifest.ProtocolId = protocol.ProtocolId;
manifest.SourceCommit = sourceCommit;
manifest.ManifestId = manifestId;
manifest.RowOrdering = [ ...
    "FunctionId", "Dimension", "InstanceId", ...
    "MacroreplicationIndex", "SolverName"];
manifest.RunCount = height(runs);
manifest.TotalOptimisationReplications = sum(runs.BudgetReplications);
manifest.Runs = runs;
manifest.RNGBlockManifest = rngBlockManifest;
manifest.RNGPreflight = rngPreflight;
manifest.RoleRegistry = protocol.RNG.RoleRegistry;
manifest.OfficialOptimisationExecuted = false;
manifest.OfficialValidationExecuted = false;
end

function budget = localBudget(protocol, dimension)
row = protocol.Optimisation.BudgetByDimension.Dimension == dimension;
if sum(row) ~= 1
    error('SBSO:BBOBNoisyTierC:UnsupportedDimension', ...
        'Dimension %.0f is absent from the frozen Tier-C protocol.', ...
        dimension);
end
budget = protocol.Optimisation.BudgetByDimension.SimulationReplications(row);
end

function [role, rangeStart] = localControlRole(protocol, solverName)
switch solverName
    case "RandomSearch"
        role = "solver-control-random-search";
    case "ArchiveBandSearch"
        role = "solver-control-archive-band-search";
    case "SPSA"
        role = "solver-control-spsa";
    case "GaussianProcessBO"
        role = "solver-control-gaussian-process-bo";
    otherwise
        error('SBSO:BBOBNoisyTierC:UnsupportedSolver', ...
            'Unsupported Tier-C solver: %s.', solverName);
end
row = protocol.RNG.RoleRegistry.Role == role;
if sum(row) ~= 1
    error('SBSO:BBOBNoisyTierC:MissingControlRole', ...
        'The frozen role registry does not define %s.', role);
end
rangeStart = protocol.RNG.RoleRegistry.RangeStart(row);
end

function token = localSolverToken(solverName)
switch solverName
    case "RandomSearch"
        token = 'random-search';
    case "ArchiveBandSearch"
        token = 'archive-band-search';
    case "SPSA"
        token = 'spsa';
    case "GaussianProcessBO"
        token = 'gaussian-process-bo';
    otherwise
        error('SBSO:BBOBNoisyTierC:UnsupportedSolver', ...
            'Unsupported Tier-C solver: %s.', solverName);
end
end

function blockManifest = localRNGBlockManifest( ...
        runs, studyId, studyVersion, protocol, solverNames)
runCount = height(runs);
controlCount = numel(solverNames);
rowCount = runCount + controlCount;

StudyId = repmat(studyId, rowCount, 1);
StudyVersion = repmat(studyVersion, rowCount, 1);
SchemaVersion = repmat("finite-study-rng-blocks-v1", rowCount, 1);
BlockId = strings(rowCount, 1);
AllocationKind = strings(rowCount, 1);
Role = strings(rowCount, 1);
StreamType = repmat("mt19937ar", rowCount, 1);
SeedDerivationId = strings(rowCount, 1);
BlockStart = zeros(rowCount, 1);
BlockLength = zeros(rowCount, 1);
EvaluationIdBase = zeros(rowCount, 1);
EvaluationCount = zeros(rowCount, 1);
ReplicationStride = zeros(rowCount, 1);
PlannedContextCount = zeros(rowCount, 1);
Relationship = repmat("independent", rowCount, 1);

BlockId(1:runCount) = runs.SimulationRNGBlockId;
AllocationKind(1:runCount) = "simulation-block";
Role(1:runCount) = runs.SimulationRNGRole;
SeedDerivationId(1:runCount) = runs.SimulationSeedDerivationId;
BlockStart(1:runCount) = runs.SimulationBlockStart;
BlockLength(1:runCount) = runs.BudgetReplications;
EvaluationIdBase(1:runCount) = runs.SimulationEvaluationIdBase;
EvaluationCount(1:runCount) = runs.SimulationEvaluationCount;
ReplicationStride(1:runCount) = runs.SimulationReplicationStride;
PlannedContextCount(1:runCount) = runs.BudgetReplications;

for solverIndex = 1:controlCount
    row = runCount + solverIndex;
    solverName = solverNames(solverIndex);
    solverRows = runs.SolverName == solverName;
    controlRole = unique(runs.SolverControlRole(solverRows));
    controlStart = min(runs.SolverControlSeed(solverRows));
    BlockId(row) = unique(runs.SolverControlBlockId(solverRows));
    AllocationKind(row) = "solver-control-block";
    Role(row) = controlRole;
    SeedDerivationId(row) = "direct-seed-v1";
    BlockStart(row) = controlStart;
    BlockLength(row) = sum(solverRows);
    PlannedContextCount(row) = sum(solverRows);
end

blockManifest = table( ...
    StudyId, StudyVersion, SchemaVersion, BlockId, AllocationKind, Role, ...
    StreamType, SeedDerivationId, BlockStart, BlockLength, ...
    EvaluationIdBase, EvaluationCount, ReplicationStride, ...
    PlannedContextCount, Relationship);

if sum(runs.BudgetReplications) ~= ...
        protocol.Optimisation.OfficialReplicationCount
    error('SBSO:BBOBNoisyTierC:OptimisationAccountingMismatch', ...
        'The manifest replication total differs from the frozen protocol.');
end
end

function value = localSourceCommit(value)
if ischar(value)
    value = string(value);
end
if ~(isstring(value) && isscalar(value) && ...
        ~isempty(regexp(char(value), '^[0-9A-Fa-f]{40}$', 'once')))
    error('SBSO:BBOBNoisyTierC:InvalidSourceCommit', ...
        'SourceCommit must be a 40-character hexadecimal Git commit.');
end
value = lower(value);
end
