function result = preflightFiniteStudyRNGBlocks(manifest, roleRegistry)
%PREFLIGHTFINITESTUDYRNGBLOCKS Audit compact finite-study RNG allocations.
%   RESULT = SBSO.RNG.PREFLIGHTFINITESTUDYRNGBLOCKS(MANIFEST, ROLEREGISTRY)
%   validates a table containing one row per simulation or solver-control
%   RNG block. ROLEREGISTRY defines the permitted seed interval and
%   allocation kind for each role. It must contain Role, AllocationKind,
%   RangeStart, and either RangeEnd or Capacity.
%
%   The audit reconstructs block boundaries and detects overlapping
%   independent (StreamType, Seed) intervals without materializing
%   individual stochastic contexts.
%
%   The supported schema version is "finite-study-rng-blocks-v1".
%   Intentional sharing is not supported by this independent allocation.

if nargin < 2
    error('SBSO:FiniteRNGPreflight:MissingRoleRegistry', ...
        'manifest and roleRegistry are required.');
end

manifest = localValidateManifest(manifest);
roleRegistry = localValidateRoleRegistry(roleRegistry);
rowCount = height(manifest);

intervalEnd = zeros(rowCount, 1);
roleRangeStart = zeros(rowCount, 1);
roleRangeEnd = zeros(rowCount, 1);
firstSeed = zeros(rowCount, 1);
lastSeed = zeros(rowCount, 1);

for row = 1:rowCount
    registryIndex = find( ...
        roleRegistry.Role == manifest.Role(row), 1, 'first');
    if isempty(registryIndex)
        error('SBSO:FiniteRNGPreflight:InvalidRole', ...
            'Unsupported finite-study RNG role: %s.', manifest.Role(row));
    end

    expectedKind = roleRegistry.AllocationKind(registryIndex);
    if manifest.AllocationKind(row) ~= expectedKind
        error('SBSO:FiniteRNGPreflight:RoleKindMismatch', ...
            'Block %s has an allocation kind incompatible with its role.', ...
            manifest.BlockId(row));
    end

    localValidateDerivationForKind(manifest, row);
    intervalEnd(row) = localCheckedIntervalEnd( ...
        manifest.BlockStart(row), manifest.BlockLength(row), ...
        manifest.BlockId(row));
    roleRangeStart(row) = roleRegistry.RangeStart(registryIndex);
    roleRangeEnd(row) = roleRegistry.RangeEnd(registryIndex);

    if manifest.BlockStart(row) < roleRangeStart(row) || ...
            intervalEnd(row) > roleRangeEnd(row)
        error('SBSO:FiniteRNGPreflight:RoleBoundaryCrossing', ...
            ['Block %s occupies [%.0f, %.0f], outside its role range ', ...
             '[%.0f, %.0f].'], ...
            manifest.BlockId(row), manifest.BlockStart(row), ...
            intervalEnd(row), roleRangeStart(row), roleRangeEnd(row));
    end

    if manifest.AllocationKind(row) == "simulation-block"
        [firstSeed(row), lastSeed(row)] = ...
            localValidateSimulationBlock(manifest, row);
    else
        localValidateControlBlock(manifest, row);
        firstSeed(row) = manifest.BlockStart(row);
        lastSeed(row) = intervalEnd(row);
    end

    if firstSeed(row) ~= manifest.BlockStart(row) || ...
            lastSeed(row) ~= intervalEnd(row)
        error('SBSO:FiniteRNGPreflight:BoundaryReconstructionFailed', ...
            'Block %s did not reconstruct its declared seed interval.', ...
            manifest.BlockId(row));
    end
end

blockTable = manifest;
blockTable.IntervalEnd = intervalEnd;
blockTable.RoleRangeStart = roleRangeStart;
blockTable.RoleRangeEnd = roleRangeEnd;
blockTable.FirstSeed = firstSeed;
blockTable.LastSeed = lastSeed;
blockTable = sortrows(blockTable, 'BlockId');

overlapTable = localOverlapTable(blockTable);

summary = struct();
summary.TotalBlocks = rowCount;
summary.SimulationBlocks = sum( ...
    blockTable.AllocationKind == "simulation-block");
summary.SolverControlBlocks = sum( ...
    blockTable.AllocationKind == "solver-control-block");
summary.PlannedContexts = sum(blockTable.PlannedContextCount);
summary.OccupiedSeeds = sum(blockTable.BlockLength);
summary.IndependentIntervalOverlaps = height(overlapTable);
summary.Passed = isempty(overlapTable);

provenance = struct();
provenance.StudyId = unique(blockTable.StudyId, 'sorted');
provenance.StudyVersion = unique(blockTable.StudyVersion, 'sorted');
provenance.SchemaVersion = unique(blockTable.SchemaVersion, 'sorted');
provenance.SeedDerivationId = unique( ...
    blockTable.SeedDerivationId, 'sorted');
provenance.ImplementationId = ...
    "sbso.rng.preflightFiniteStudyRNGBlocks";
provenance.ImplementationVersion = "1";

result = struct();
result.Summary = summary;
result.BlockTable = blockTable;
result.OverlapTable = overlapTable;
result.RoleRegistry = roleRegistry;
result.Provenance = provenance;
result.Passed = summary.Passed;
end

function manifest = localValidateManifest(manifest)
if ~istable(manifest)
    error('SBSO:FiniteRNGPreflight:InvalidManifestType', ...
        'manifest must be a MATLAB table.');
end

requiredVariables = [ ...
    "StudyId", "StudyVersion", "SchemaVersion", "BlockId", ...
    "AllocationKind", "Role", "StreamType", "SeedDerivationId", ...
    "BlockStart", "BlockLength", "EvaluationIdBase", ...
    "EvaluationCount", "ReplicationStride", "PlannedContextCount", ...
    "Relationship"];
missingVariables = setdiff(requiredVariables, ...
    string(manifest.Properties.VariableNames), 'stable');
if ~isempty(missingVariables)
    error('SBSO:FiniteRNGPreflight:MissingRequiredVariable', ...
        'manifest is missing required variables: %s.', ...
        strjoin(missingVariables, ', '));
end

reservedVariables = intersect( ...
    ["IntervalEnd", "RoleRangeStart", "RoleRangeEnd", ...
     "FirstSeed", "LastSeed"], ...
    string(manifest.Properties.VariableNames), 'stable');
if ~isempty(reservedVariables)
    error('SBSO:FiniteRNGPreflight:ReservedVariable', ...
        'manifest contains derived variables: %s.', ...
        strjoin(reservedVariables, ', '));
end

rowCount = height(manifest);
if rowCount < 1
    error('SBSO:FiniteRNGPreflight:EmptyManifest', ...
        'manifest must contain at least one allocation block.');
end

textVariables = [ ...
    "StudyId", "StudyVersion", "SchemaVersion", "BlockId", ...
    "AllocationKind", "Role", "StreamType", "SeedDerivationId", ...
    "Relationship"];
for variable = textVariables
    manifest.(variable) = localTextColumn( ...
        manifest.(variable), variable, rowCount);
end

manifest.AllocationKind = lower(manifest.AllocationKind);
manifest.Role = lower(manifest.Role);
manifest.SeedDerivationId = lower(manifest.SeedDerivationId);
manifest.Relationship = lower(manifest.Relationship);

if any(manifest.SchemaVersion ~= "finite-study-rng-blocks-v1")
    error('SBSO:FiniteRNGPreflight:InvalidSchemaVersion', ...
        ['SchemaVersion must be "finite-study-rng-blocks-v1" ', ...
         'in every row.']);
end
if numel(unique(manifest.StudyId)) ~= 1 || ...
        numel(unique(manifest.StudyVersion)) ~= 1
    error('SBSO:FiniteRNGPreflight:MixedStudyIdentity', ...
        'All allocation blocks must share one StudyId and StudyVersion.');
end
if numel(unique(manifest.BlockId)) ~= rowCount
    error('SBSO:FiniteRNGPreflight:DuplicateBlockId', ...
        'BlockId values must be globally unique.');
end
if any(~ismember(manifest.AllocationKind, ...
        ["simulation-block", "solver-control-block"]))
    error('SBSO:FiniteRNGPreflight:InvalidAllocationKind', ...
        ['AllocationKind must be "simulation-block" or ', ...
         '"solver-control-block".']);
end
if any(manifest.Relationship ~= "independent")
    error('SBSO:FiniteRNGPreflight:UnsupportedRelationship', ...
        'The finite-study block schema supports independent allocations only.');
end

manifest.BlockStart = localIntegerColumn( ...
    manifest.BlockStart, 'BlockStart', 0, 2^32 - 1, rowCount);
manifest.BlockLength = localIntegerColumn( ...
    manifest.BlockLength, 'BlockLength', 1, 2^32, rowCount);
manifest.EvaluationIdBase = localIntegerColumn( ...
    manifest.EvaluationIdBase, 'EvaluationIdBase', 0, flintmax, rowCount);
manifest.EvaluationCount = localIntegerColumn( ...
    manifest.EvaluationCount, 'EvaluationCount', 0, flintmax, rowCount);
manifest.ReplicationStride = localIntegerColumn( ...
    manifest.ReplicationStride, 'ReplicationStride', 0, flintmax, rowCount);
manifest.PlannedContextCount = localIntegerColumn( ...
    manifest.PlannedContextCount, 'PlannedContextCount', ...
    1, flintmax, rowCount);
end

function localValidateDerivationForKind(manifest, row)
if manifest.AllocationKind(row) == "simulation-block"
    expected = "finite-study-block-v1";
else
    expected = "direct-seed-v1";
end

if manifest.SeedDerivationId(row) ~= expected
    error('SBSO:FiniteRNGPreflight:InvalidSeedDerivationId', ...
        'Block %s requires SeedDerivationId %s.', ...
        manifest.BlockId(row), expected);
end
end

function intervalEnd = localCheckedIntervalEnd(blockStart, blockLength, blockId)
availableSeeds = 2^32 - blockStart;
if blockLength > availableSeeds
    error('SBSO:FiniteRNGPreflight:IntervalOverflow', ...
        'Block %s extends beyond the supported 32-bit seed domain.', blockId);
end
intervalEnd = blockStart + blockLength - 1;
end

function [firstSeed, lastSeed] = localValidateSimulationBlock(manifest, row)
evaluationCount = manifest.EvaluationCount(row);
replicationStride = manifest.ReplicationStride(row);
evaluationIdBase = manifest.EvaluationIdBase(row);

if evaluationCount < 1 || replicationStride < 1
    error('SBSO:FiniteRNGPreflight:InvalidSimulationDimensions', ...
        ['Simulation block %s requires positive EvaluationCount and ', ...
         'ReplicationStride.'], manifest.BlockId(row));
end
if evaluationCount - 1 > flintmax - evaluationIdBase
    error('SBSO:FiniteRNGPreflight:EvaluationRangeOverflow', ...
        'Simulation block %s has an evaluation range above flintmax.', ...
        manifest.BlockId(row));
end

availableSeeds = 2^32 - manifest.BlockStart(row);
if evaluationCount > floor(availableSeeds / replicationStride)
    error('SBSO:FiniteRNGPreflight:IntervalOverflow', ...
        'Simulation block %s exceeds the 32-bit seed domain.', ...
        manifest.BlockId(row));
end
expectedLength = evaluationCount * replicationStride;
if manifest.BlockLength(row) ~= expectedLength
    error('SBSO:FiniteRNGPreflight:IncorrectBlockLength', ...
        'Simulation block %s has an incorrect BlockLength.', ...
        manifest.BlockId(row));
end
if manifest.PlannedContextCount(row) ~= expectedLength
    error('SBSO:FiniteRNGPreflight:IncorrectPlannedContextCount', ...
        'Simulation block %s has an incorrect PlannedContextCount.', ...
        manifest.BlockId(row));
end

manager = sbso.rng.RNGManager(0, ...
    'RNGProtocolId', 'finite-study-preflight', ...
    'StreamType', manifest.StreamType(row), ...
    'UseStreams', false, ...
    'SeedMode', 'evaluation', ...
    'SeedDerivationId', 'finite-study-block-v1', ...
    'BlockStart', manifest.BlockStart(row), ...
    'EvaluationIdBase', evaluationIdBase, ...
    'EvaluationCount', evaluationCount, ...
    'ReplicationStride', replicationStride);
firstSeed = manager.seedFor(evaluationIdBase, 1);
lastSeed = manager.seedFor( ...
    evaluationIdBase + evaluationCount - 1, replicationStride);
end

function localValidateControlBlock(manifest, row)
if manifest.EvaluationIdBase(row) ~= 0 || ...
        manifest.EvaluationCount(row) ~= 0 || ...
        manifest.ReplicationStride(row) ~= 0
    error('SBSO:FiniteRNGPreflight:UnexpectedControlDimensions', ...
        ['Solver-control block %s must use zero for EvaluationIdBase, ', ...
         'EvaluationCount, and ReplicationStride.'], manifest.BlockId(row));
end
if manifest.BlockLength(row) ~= manifest.PlannedContextCount(row)
    error('SBSO:FiniteRNGPreflight:IncorrectPlannedContextCount', ...
        'Solver-control block %s has an incorrect PlannedContextCount.', ...
        manifest.BlockId(row));
end
end

function overlapTable = localOverlapTable(blockTable)
ordered = sortrows( ...
    blockTable, ["StreamType", "BlockStart", "IntervalEnd", "BlockId"]);
maximumRows = max(height(ordered) - 1, 0);
streamType = strings(maximumRows, 1);
blockIdA = strings(maximumRows, 1);
blockIdB = strings(maximumRows, 1);
roleA = strings(maximumRows, 1);
roleB = strings(maximumRows, 1);
allocationKindA = strings(maximumRows, 1);
allocationKindB = strings(maximumRows, 1);
overlapStart = zeros(maximumRows, 1);
overlapEnd = zeros(maximumRows, 1);

overlapCount = 0;
activeIndex = 0;
activeEnd = -1;
activeStream = "";

for row = 1:height(ordered)
    if row == 1 || ordered.StreamType(row) ~= activeStream
        activeIndex = row;
        activeEnd = ordered.IntervalEnd(row);
        activeStream = ordered.StreamType(row);
        continue;
    end

    if ordered.BlockStart(row) <= activeEnd
        overlapCount = overlapCount + 1;
        streamType(overlapCount) = ordered.StreamType(row);
        blockIdA(overlapCount) = ordered.BlockId(activeIndex);
        blockIdB(overlapCount) = ordered.BlockId(row);
        roleA(overlapCount) = ordered.Role(activeIndex);
        roleB(overlapCount) = ordered.Role(row);
        allocationKindA(overlapCount) = ...
            ordered.AllocationKind(activeIndex);
        allocationKindB(overlapCount) = ordered.AllocationKind(row);
        overlapStart(overlapCount) = ordered.BlockStart(row);
        overlapEnd(overlapCount) = min(activeEnd, ordered.IntervalEnd(row));
    end

    if ordered.IntervalEnd(row) > activeEnd
        activeIndex = row;
        activeEnd = ordered.IntervalEnd(row);
    end
end

indices = (1:overlapCount).';
overlapTable = table( ...
    streamType(indices), blockIdA(indices), blockIdB(indices), ...
    roleA(indices), roleB(indices), allocationKindA(indices), ...
    allocationKindB(indices), overlapStart(indices), overlapEnd(indices), ...
    'VariableNames', { ...
        'StreamType', 'BlockIdA', 'BlockIdB', 'RoleA', 'RoleB', ...
        'AllocationKindA', 'AllocationKindB', ...
        'OverlapStart', 'OverlapEnd'});
end

function registry = localValidateRoleRegistry(registry)
if ~istable(registry)
    error('SBSO:FiniteRNGPreflight:InvalidRoleRegistryType', ...
        'roleRegistry must be a MATLAB table.');
end

requiredVariables = ["Role", "AllocationKind", "RangeStart"];
missingVariables = setdiff(requiredVariables, ...
    string(registry.Properties.VariableNames), 'stable');
if ~isempty(missingVariables)
    error('SBSO:FiniteRNGPreflight:MissingRoleRegistryVariable', ...
        'roleRegistry is missing required variables: %s.', ...
        strjoin(missingVariables, ', '));
end

hasRangeEnd = ismember('RangeEnd', registry.Properties.VariableNames);
hasCapacity = ismember('Capacity', registry.Properties.VariableNames);
if ~hasRangeEnd && ~hasCapacity
    error('SBSO:FiniteRNGPreflight:MissingRoleRangeDefinition', ...
        'roleRegistry must contain RangeEnd or Capacity.');
end

rowCount = height(registry);
if rowCount < 1
    error('SBSO:FiniteRNGPreflight:EmptyRoleRegistry', ...
        'roleRegistry must contain at least one role.');
end

registry.Role = localTextColumn(registry.Role, 'Role', rowCount);
registry.AllocationKind = localTextColumn( ...
    registry.AllocationKind, 'AllocationKind', rowCount);
registry.Role = lower(registry.Role);
registry.AllocationKind = lower(registry.AllocationKind);

if numel(unique(registry.Role)) ~= rowCount
    error('SBSO:FiniteRNGPreflight:DuplicateRole', ...
        'Role values must be unique.');
end
if any(~ismember(registry.AllocationKind, ...
        ["simulation-block", "solver-control-block"]))
    error('SBSO:FiniteRNGPreflight:InvalidRoleAllocationKind', ...
        ['Role AllocationKind must be "simulation-block" or ', ...
         '"solver-control-block".']);
end

registry.RangeStart = localIntegerColumn( ...
    registry.RangeStart, 'RangeStart', 0, 2^32 - 1, rowCount);
if hasRangeEnd
    registry.RangeEnd = localIntegerColumn( ...
        registry.RangeEnd, 'RangeEnd', 0, 2^32 - 1, rowCount);
    if any(registry.RangeEnd < registry.RangeStart)
        error('SBSO:FiniteRNGPreflight:InvalidRoleRange', ...
            'Each role RangeEnd must be greater than or equal to RangeStart.');
    end
end
if hasCapacity
    registry.Capacity = localIntegerColumn( ...
        registry.Capacity, 'Capacity', 1, 2^32, rowCount);
end

if hasRangeEnd && hasCapacity
    expectedCapacity = registry.RangeEnd - registry.RangeStart + 1;
    if any(registry.Capacity ~= expectedCapacity)
        error('SBSO:FiniteRNGPreflight:InconsistentRoleCapacity', ...
            'Role Capacity must equal RangeEnd - RangeStart + 1.');
    end
elseif hasRangeEnd
    registry.Capacity = registry.RangeEnd - registry.RangeStart + 1;
else
    availableSeeds = 2^32 - registry.RangeStart;
    if any(registry.Capacity > availableSeeds)
        error('SBSO:FiniteRNGPreflight:InvalidRoleRange', ...
            'A role range extends beyond the supported 32-bit seed domain.');
    end
    registry.RangeEnd = registry.RangeStart + registry.Capacity - 1;
end

ordered = sortrows(registry, ["RangeStart", "RangeEnd", "Role"]);
if height(ordered) > 1 && any( ...
        ordered.RangeStart(2:end) <= ordered.RangeEnd(1:end - 1))
    error('SBSO:FiniteRNGPreflight:OverlappingRoleRanges', ...
        'Independent role ranges must be mutually disjoint.');
end

registry = sortrows(registry, 'Role');
end

function values = localTextColumn(values, name, expectedRows)
if isstring(values)
    if ~isvector(values) || numel(values) ~= expectedRows
        localInvalidTextColumn(name);
    end
    values = reshape(values, [], 1);
elseif iscellstr(values)
    if ~isvector(values) || numel(values) ~= expectedRows
        localInvalidTextColumn(name);
    end
    values = reshape(string(values), [], 1);
elseif ischar(values) && expectedRows == 1
    values = string(values);
else
    localInvalidTextColumn(name);
end

values = strtrim(values);
if any(ismissing(values)) || any(strlength(values) == 0)
    error('SBSO:FiniteRNGPreflight:InvalidTextField', ...
        '%s must contain nonmissing, nonempty text values.', name);
end
end

function localInvalidTextColumn(name)
error('SBSO:FiniteRNGPreflight:InvalidTextField', ...
    '%s must contain one text value per manifest row.', name);
end

function values = localIntegerColumn( ...
        values, name, lowerBound, upperBound, expectedRows)
if ~(isnumeric(values) && isreal(values) && isvector(values) && ...
        numel(values) == expectedRows)
    error('SBSO:FiniteRNGPreflight:InvalidNumericField', ...
        '%s must contain one real numeric value per manifest row.', name);
end

values = reshape(double(values), [], 1);
if any(~isfinite(values) | values < lowerBound | values > upperBound | ...
        values ~= floor(values))
    error('SBSO:FiniteRNGPreflight:InvalidNumericField', ...
        '%s contains a value outside its supported integer domain.', name);
end
end
