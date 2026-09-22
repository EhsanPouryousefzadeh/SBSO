function result = preflightRNGSchedule(schedule)
%PREFLIGHTRNGSCHEDULE Audit a finite planned RNG schedule for collisions.
%   RESULT = SBSO.RNG.PREFLIGHTRNGSCHEDULE(SCHEDULE) validates a table with
%   one row per planned stochastic context, derives each seed through
%   sbso.rng.RNGManager.seedFor, and detects undeclared duplicate
%   (StreamType, Seed) assignments. The function does not create random
%   streams, consume random numbers, or execute simulation.
%
%   Intentional reuse is permitted only for explicitly declared scenario-
%   mode sharing groups that satisfy the complete sharing contract. RESULT
%   contains canonical context, collision, and intentional-reuse tables.
%   Callers should not begin stochastic execution unless RESULT.Passed is
%   true.

schedule = localValidateSchedule(schedule);

legacyWarningId = 'SBSO:RNGManager:LegacySeedDerivation';
legacyWarningState = warning('off', legacyWarningId);
warningCleanup = onCleanup(@() warning(legacyWarningState));

rowCount = height(schedule);
seeds = zeros(rowCount, 1);

for row = 1:rowCount
    manager = sbso.rng.RNGManager( ...
        schedule.GlobalSeed(row), ...
        'RNGProtocolId', schedule.RNGProtocolId(row), ...
        'StreamType', schedule.StreamType(row), ...
        'UseStreams', schedule.UseStreams(row), ...
        'SeedMode', schedule.SeedMode(row), ...
        'SeedDerivationId', schedule.SeedDerivationId(row));

    seeds(row) = manager.seedFor( ...
        schedule.EvaluationId(row), ...
        schedule.ReplicationIndex(row), ...
        schedule.ScenarioKey(row));
end

contextTable = schedule;
contextTable.Seed = seeds;
contextTable.StreamSeedKey = contextTable.StreamType + "|" + ...
    string(compose('%.0f', contextTable.Seed));
contextTable.SharingValidationStatus = repmat("not-applicable", rowCount, 1);
contextTable = sortrows(contextTable, 'ContextId');

[pairGroup, ~, pairSeeds] = findgroups( ...
    contextTable.StreamType, contextTable.Seed);
pairCounts = accumarray(pairGroup, 1);

[intentionalReuseTable, sharingGroupValid, sharingPairPermitted, sharingGroupIds, ...
    sharingStatus] = localValidateSharingGroups( ...
    contextTable, pairGroup, pairSeeds);
contextTable.SharingValidationStatus = sharingStatus;

[collisionTable, accidentalCollisionGroups] = localCollisionTable( ...
    contextTable, pairGroup, pairCounts, sharingGroupIds, sharingPairPermitted);

summary = struct();
summary.TotalPlannedContexts = rowCount;
summary.IndependentContexts = sum(contextTable.Relationship == "independent");
summary.IntentionalSharedContexts = sum( ...
    contextTable.Relationship == "intentional-shared-scenario");
summary.UniqueStreamSeedPairs = numel(pairSeeds);
summary.AccidentalCollisionGroups = accidentalCollisionGroups;
summary.AccidentalCollisionPairs = height(collisionTable);
summary.IntentionalReuseGroups = sum(sharingGroupValid);
summary.InvalidSharingGroups = sum(~sharingGroupValid);
summary.Passed = summary.AccidentalCollisionGroups == 0 && ...
    summary.InvalidSharingGroups == 0;

provenance = struct();
provenance.StudyId = unique(contextTable.StudyId, 'sorted');
provenance.StudyVersion = unique(contextTable.StudyVersion, 'sorted');
provenance.SeedDerivationId = unique( ...
    contextTable.SeedDerivationId, 'sorted');
provenance.RNGProtocolId = unique(contextTable.RNGProtocolId, 'sorted');
provenance.ImplementationId = "sbso.rng.preflightRNGSchedule";
provenance.ImplementationVersion = "1";
provenance.ScheduleSchemaVersion = "1";

result = struct();
result.Summary = summary;
result.ContextTable = contextTable;
result.CollisionTable = collisionTable;
result.IntentionalReuseTable = intentionalReuseTable;
result.Provenance = provenance;
result.Passed = summary.Passed;
end

function schedule = localValidateSchedule(schedule)
if ~istable(schedule)
    error('SBSO:RNGPreflight:InvalidScheduleType', ...
        'schedule must be a MATLAB table.');
end

requiredVariables = [ ...
    "StudyId", "StudyVersion", "ContextId", "RunId", "WorkflowId", ...
    "MacroReplicationId", "Stage", "GlobalSeed", "RNGProtocolId", ...
    "StreamType", "UseStreams", "SeedMode", "SeedDerivationId", ...
    "EvaluationId", "ReplicationIndex", "ScenarioKey", ...
    "Relationship", "SharingGroupId"];

missingVariables = setdiff(requiredVariables, ...
    string(schedule.Properties.VariableNames), 'stable');
if ~isempty(missingVariables)
    error('SBSO:RNGPreflight:MissingRequiredVariable', ...
        'schedule is missing required variables: %s.', ...
        strjoin(missingVariables, ', '));
end

reservedVariables = intersect( ...
    ["Seed", "StreamSeedKey", "SharingValidationStatus"], ...
    string(schedule.Properties.VariableNames), 'stable');
if ~isempty(reservedVariables)
    error('SBSO:RNGPreflight:ReservedVariable', ...
        'schedule contains derived or reserved variables: %s.', ...
        strjoin(reservedVariables, ', '));
end

if height(schedule) < 1
    error('SBSO:RNGPreflight:EmptySchedule', ...
        'schedule must contain at least one planned context.');
end

nonemptyTextVariables = [ ...
    "StudyId", "StudyVersion", "ContextId", "RunId", "WorkflowId", ...
    "Stage", "RNGProtocolId", "StreamType", "SeedMode", ...
    "SeedDerivationId", "ScenarioKey", "Relationship"];
for name = nonemptyTextVariables
    schedule.(name) = localTextColumn(schedule.(name), name, false, height(schedule));
end

schedule.MacroReplicationId = localTextColumn( ...
    schedule.MacroReplicationId, "MacroReplicationId", true, height(schedule));
schedule.SharingGroupId = localTextColumn( ...
    schedule.SharingGroupId, "SharingGroupId", true, height(schedule));

if numel(unique(schedule.ContextId)) ~= height(schedule)
    error('SBSO:RNGPreflight:DuplicateContextId', ...
        'ContextId values must be globally unique.');
end

schedule.GlobalSeed = localIntegerColumn( ...
    schedule.GlobalSeed, "GlobalSeed", 0, 2^32 - 1, height(schedule));
schedule.EvaluationId = localIntegerColumn( ...
    schedule.EvaluationId, "EvaluationId", 0, flintmax, height(schedule));
schedule.ReplicationIndex = localIntegerColumn( ...
    schedule.ReplicationIndex, "ReplicationIndex", 1, flintmax, height(schedule));

if ~(islogical(schedule.UseStreams) && isvector(schedule.UseStreams) && ...
        numel(schedule.UseStreams) == height(schedule))
    error('SBSO:RNGPreflight:InvalidUseStreams', ...
        'UseStreams must contain one logical scalar per schedule row.');
end
schedule.UseStreams = reshape(schedule.UseStreams, [], 1);

schedule.SeedMode = lower(schedule.SeedMode);
if any(~ismember(schedule.SeedMode, ["evaluation", "scenario"]))
    error('SBSO:RNGPreflight:InvalidSeedMode', ...
        'SeedMode must be "evaluation" or "scenario" in every row.');
end

schedule.SeedDerivationId = lower(schedule.SeedDerivationId);
if any(~ismember(schedule.SeedDerivationId, ...
        ["corrected-exact-v2", "legacy-double-v1"]))
    error('SBSO:RNGPreflight:InvalidSeedDerivationId', ...
        ['SeedDerivationId must be "corrected-exact-v2" or ', ...
         '"legacy-double-v1" in every row.']);
end

validRelationships = ["independent", "intentional-shared-scenario"];
if any(~ismember(schedule.Relationship, validRelationships))
    error('SBSO:RNGPreflight:InvalidRelationship', ...
        ['Relationship must be "independent" or ', ...
         '"intentional-shared-scenario" in every row.']);
end

independentRows = schedule.Relationship == "independent";
intentionalRows = schedule.Relationship == "intentional-shared-scenario";
if any(independentRows & strlength(schedule.SharingGroupId) ~= 0)
    error('SBSO:RNGPreflight:UnexpectedSharingGroupId', ...
        'Independent rows must have an empty SharingGroupId.');
end
if any(intentionalRows & strlength(schedule.SharingGroupId) == 0)
    error('SBSO:RNGPreflight:MissingSharingGroupId', ...
        ['Intentional-shared-scenario rows must have a nonempty ', ...
         'SharingGroupId.']);
end
end

function values = localTextColumn(values, name, allowEmpty, expectedRows)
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
if any(ismissing(values)) || (~allowEmpty && any(strlength(values) == 0))
    error('SBSO:RNGPreflight:InvalidTextField', ...
        '%s must contain nonmissing%s text values.', name, ...
        localEmptyQualifier(allowEmpty));
end
end

function localInvalidTextColumn(name)
error('SBSO:RNGPreflight:InvalidTextField', ...
    '%s must contain one text value per schedule row.', name);
end

function qualifier = localEmptyQualifier(allowEmpty)
if allowEmpty
    qualifier = "";
else
    qualifier = ", nonempty";
end
end

function values = localIntegerColumn(values, name, lowerBound, upperBound, expectedRows)
if ~(isnumeric(values) && isreal(values) && isvector(values) && ...
        numel(values) == expectedRows)
    error('SBSO:RNGPreflight:InvalidNumericField', ...
        '%s must contain one real numeric value per schedule row.', name);
end

values = reshape(double(values), [], 1);
if any(~isfinite(values) | values < lowerBound | values > upperBound | ...
        values ~= floor(values))
    error('SBSO:RNGPreflight:InvalidNumericField', ...
        '%s contains a value outside its supported integer domain.', name);
end
end

function [reuseTable, groupValid, groupPairPermitted, groupIds, contextStatus] = ...
        localValidateSharingGroups(contextTable, pairGroup, pairSeeds)
intentionalRows = contextTable.Relationship == "intentional-shared-scenario";
groupIds = unique(contextTable.SharingGroupId(intentionalRows), 'sorted');
groupCount = numel(groupIds);
groupValid = false(groupCount, 1);
groupPairPermitted = false(groupCount, 1);
contextStatus = repmat("not-applicable", height(contextTable), 1);

streamTypes = strings(groupCount, 1);
seeds = nan(groupCount, 1);
memberCounts = zeros(groupCount, 1);
memberContextIds = cell(groupCount, 1);
validationStatuses = strings(groupCount, 1);

for groupIndex = 1:groupCount
    groupId = groupIds(groupIndex);
    members = find(intentionalRows & contextTable.SharingGroupId == groupId);
    memberCounts(groupIndex) = numel(members);
    memberContextIds{groupIndex} = contextTable.ContextId(members).';

    memberPairGroups = unique(pairGroup(members));
    memberStreamTypes = unique(contextTable.StreamType(members), 'sorted');
    streamTypes(groupIndex) = strjoin(memberStreamTypes, ";");
    if isscalar(memberPairGroups)
        seeds(groupIndex) = pairSeeds(memberPairGroups);
    end

    issues = strings(0, 1);
    if numel(members) < 2
        issues(end + 1) = "group has fewer than two members"; %#ok<AGROW>
    end
    if any(contextTable.SeedMode(members) ~= "scenario")
        issues(end + 1) = "members are not all in scenario seed mode"; %#ok<AGROW>
    end

    identicalFields = [ ...
        "GlobalSeed", "RNGProtocolId", "StreamType", "UseStreams", ...
        "SeedDerivationId", "ReplicationIndex", "ScenarioKey"];
    for field = identicalFields
        if ~localAllEqual(contextTable.(field)(members))
            issues(end + 1) = "members differ in " + field; %#ok<AGROW>
        end
    end

    if numel(memberPairGroups) ~= 1
        issues(end + 1) = ...
            "group does not map to exactly one stream/seed pair"; %#ok<AGROW>
    else
        groupPairPermitted(groupIndex) = isempty(issues);
        pairMembers = find(pairGroup == memberPairGroups);
        outsideMembers = setdiff(pairMembers, members);
        if any(contextTable.Relationship(outsideMembers) == "independent")
            issues(end + 1) = ...
                "stream/seed pair is reused by an independent context"; %#ok<AGROW>
        end
        if any(contextTable.Relationship(outsideMembers) == ...
                "intentional-shared-scenario")
            issues(end + 1) = ...
                "stream/seed pair is assigned to multiple sharing groups"; %#ok<AGROW>
        end
    end

    if isempty(issues)
        groupValid(groupIndex) = true;
        validationStatuses(groupIndex) = "valid";
    else
        validationStatuses(groupIndex) = "invalid: " + strjoin(issues, "; ");
    end
    contextStatus(members) = validationStatuses(groupIndex);
end

reuseTable = table( ...
    groupIds, streamTypes, seeds, memberCounts, memberContextIds, ...
    validationStatuses, ...
    'VariableNames', { ...
        'SharingGroupId', 'StreamType', 'Seed', 'MemberCount', ...
        'MemberContextIds', 'ValidationStatus'});
end

function tf = localAllEqual(values)
if isempty(values)
    tf = true;
else
    tf = all(values == values(1));
end
end

function [collisionTable, collisionGroupCount] = localCollisionTable( ...
        contextTable, pairGroup, pairCounts, sharingGroupIds, groupPairPermitted)
contextIdA = strings(0, 1);
contextIdB = strings(0, 1);
runIdA = strings(0, 1);
runIdB = strings(0, 1);
workflowIdA = strings(0, 1);
workflowIdB = strings(0, 1);
stageA = strings(0, 1);
stageB = strings(0, 1);
relationshipA = strings(0, 1);
relationshipB = strings(0, 1);
sharingGroupIdA = strings(0, 1);
sharingGroupIdB = strings(0, 1);
streamType = strings(0, 1);
seed = zeros(0, 1);
failureReason = strings(0, 1);
collisionGroupCount = 0;

duplicateGroups = find(pairCounts > 1).';
for group = duplicateGroups
    members = find(pairGroup == group);
    if localWholeGroupIsDeclaredReuse( ...
            contextTable, members, sharingGroupIds, groupPairPermitted)
        continue;
    end
    groupHasCollision = false;

    for firstPosition = 1:(numel(members) - 1)
        for secondPosition = (firstPosition + 1):numel(members)
            first = members(firstPosition);
            second = members(secondPosition);
            if localPermittedPair(contextTable, first, second, ...
                    sharingGroupIds, groupPairPermitted)
                continue;
            end

            groupHasCollision = true;
            contextIdA(end + 1, 1) = contextTable.ContextId(first); %#ok<AGROW>
            contextIdB(end + 1, 1) = contextTable.ContextId(second); %#ok<AGROW>
            runIdA(end + 1, 1) = contextTable.RunId(first); %#ok<AGROW>
            runIdB(end + 1, 1) = contextTable.RunId(second); %#ok<AGROW>
            workflowIdA(end + 1, 1) = contextTable.WorkflowId(first); %#ok<AGROW>
            workflowIdB(end + 1, 1) = contextTable.WorkflowId(second); %#ok<AGROW>
            stageA(end + 1, 1) = contextTable.Stage(first); %#ok<AGROW>
            stageB(end + 1, 1) = contextTable.Stage(second); %#ok<AGROW>
            relationshipA(end + 1, 1) = contextTable.Relationship(first); %#ok<AGROW>
            relationshipB(end + 1, 1) = contextTable.Relationship(second); %#ok<AGROW>
            sharingGroupIdA(end + 1, 1) = contextTable.SharingGroupId(first); %#ok<AGROW>
            sharingGroupIdB(end + 1, 1) = contextTable.SharingGroupId(second); %#ok<AGROW>
            streamType(end + 1, 1) = contextTable.StreamType(first); %#ok<AGROW>
            seed(end + 1, 1) = contextTable.Seed(first); %#ok<AGROW>
            failureReason(end + 1, 1) = localCollisionReason( ...
                contextTable, first, second); %#ok<AGROW>
        end
    end

    collisionGroupCount = collisionGroupCount + double(groupHasCollision);
end

collisionTable = table( ...
    contextIdA, contextIdB, runIdA, runIdB, workflowIdA, workflowIdB, ...
    stageA, stageB, relationshipA, relationshipB, sharingGroupIdA, ...
    sharingGroupIdB, streamType, seed, failureReason, ...
    'VariableNames', { ...
        'ContextIdA', 'ContextIdB', 'RunIdA', 'RunIdB', ...
        'WorkflowIdA', 'WorkflowIdB', 'StageA', 'StageB', ...
        'RelationshipA', 'RelationshipB', 'SharingGroupIdA', ...
        'SharingGroupIdB', 'StreamType', 'Seed', 'FailureReason'});
end

function permitted = localWholeGroupIsDeclaredReuse( ...
        contextTable, members, sharingGroupIds, groupPairPermitted)
if any(contextTable.Relationship(members) ~= "intentional-shared-scenario") || ...
        ~localAllEqual(contextTable.SharingGroupId(members))
    permitted = false;
    return;
end

groupIndex = find( ...
    sharingGroupIds == contextTable.SharingGroupId(members(1)), 1);
permitted = ~isempty(groupIndex) && groupPairPermitted(groupIndex);
end

function permitted = localPermittedPair(contextTable, first, second, ...
        sharingGroupIds, groupPairPermitted)
sameIntentionalGroup = ...
    contextTable.Relationship(first) == "intentional-shared-scenario" && ...
    contextTable.Relationship(second) == "intentional-shared-scenario" && ...
    contextTable.SharingGroupId(first) == contextTable.SharingGroupId(second);

if ~sameIntentionalGroup
    permitted = false;
    return;
end

groupIndex = find(sharingGroupIds == contextTable.SharingGroupId(first), 1);
permitted = ~isempty(groupIndex) && groupPairPermitted(groupIndex);
end

function reason = localCollisionReason(contextTable, first, second)
if contextTable.Relationship(first) == "independent" || ...
        contextTable.Relationship(second) == "independent"
    reason = "duplicate stream/seed assignment includes independent context";
elseif contextTable.SharingGroupId(first) ~= contextTable.SharingGroupId(second)
    reason = "duplicate stream/seed assignment spans sharing groups";
else
    reason = "intentional-sharing group is invalid";
end
end
