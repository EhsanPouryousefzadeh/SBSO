function tests = testRNGSchedulePreflight
%TESTRNGSCHEDULEPREFLIGHT Unit tests for finite-study RNG preflight.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
originalPath = path();
addTeardown(testCase, @() path(originalPath));
addpath(fullfile(repoRoot, 'src'));
end

function testCollisionFreeIndependentSchedulePasses(testCase)
schedule = localBaseSchedule(4);

result = sbso.rng.preflightRNGSchedule(schedule);

verifyTrue(testCase, result.Passed);
verifyEqual(testCase, result.Summary.TotalPlannedContexts, 4);
verifyEqual(testCase, result.Summary.IndependentContexts, 4);
verifyEqual(testCase, result.Summary.UniqueStreamSeedPairs, 4);
verifyEqual(testCase, result.Summary.AccidentalCollisionGroups, 0);
verifyEqual(testCase, result.Summary.AccidentalCollisionPairs, 0);
verifyEmpty(testCase, result.CollisionTable);
verifyEmpty(testCase, result.IntentionalReuseTable);
end

function testCorrectedKnownIndependentCollisionFails(testCase)
schedule = localKnownCorrectedCollision();

result = sbso.rng.preflightRNGSchedule(schedule);

verifyFalse(testCase, result.Passed);
verifyEqual(testCase, result.ContextTable.Seed, ...
    [2128239314; 2128239314]);
verifyEqual(testCase, result.Summary.UniqueStreamSeedPairs, 1);
verifyEqual(testCase, result.Summary.AccidentalCollisionGroups, 1);
verifyEqual(testCase, result.Summary.AccidentalCollisionPairs, 1);
verifyEqual(testCase, height(result.CollisionTable), 1);
end

function testValidScenarioSharingPasses(testCase)
schedule = localScenarioSharingSchedule(2);

result = sbso.rng.preflightRNGSchedule(schedule);

verifyTrue(testCase, result.Passed);
verifyEqual(testCase, result.Summary.IntentionalSharedContexts, 2);
verifyEqual(testCase, result.Summary.UniqueStreamSeedPairs, 1);
verifyEqual(testCase, result.Summary.IntentionalReuseGroups, 1);
verifyEqual(testCase, result.Summary.InvalidSharingGroups, 0);
verifyEmpty(testCase, result.CollisionTable);
verifyEqual(testCase, result.IntentionalReuseTable.ValidationStatus, "valid");
verifyEqual(testCase, result.IntentionalReuseTable.MemberCount, 2);
end

function testIndependentOutsiderInvalidatesIntentionalReuse(testCase)
schedule = localScenarioSharingSchedule(3);
schedule.Relationship(3) = "independent";
schedule.SharingGroupId(3) = "";

result = sbso.rng.preflightRNGSchedule(schedule);

verifyFalse(testCase, result.Passed);
verifyEqual(testCase, result.Summary.InvalidSharingGroups, 1);
verifyEqual(testCase, result.Summary.AccidentalCollisionGroups, 1);
verifyGreaterThan(testCase, result.Summary.AccidentalCollisionPairs, 0);
verifyTrue(testCase, contains( ...
    result.IntentionalReuseTable.ValidationStatus, "independent context"));
end

function testCollisionAcrossRunsAndWorkflowsIsDetected(testCase)
schedule = localKnownCorrectedCollision();
schedule.RunId = ["run-a"; "run-b"];
schedule.WorkflowId = ["workflow-a"; "workflow-b"];

result = sbso.rng.preflightRNGSchedule(schedule);

verifyFalse(testCase, result.Passed);
verifyEqual(testCase, result.CollisionTable.RunIdA, "run-a");
verifyEqual(testCase, result.CollisionTable.RunIdB, "run-b");
verifyEqual(testCase, result.CollisionTable.WorkflowIdA, "workflow-a");
verifyEqual(testCase, result.CollisionTable.WorkflowIdB, "workflow-b");
end

function testDifferentStreamTypesDoNotCollide(testCase)
schedule = localKnownCorrectedCollision();
schedule.StreamType(2) = "combRecursive";

result = sbso.rng.preflightRNGSchedule(schedule);

verifyTrue(testCase, result.Passed);
verifyEqual(testCase, result.ContextTable.Seed, ...
    [2128239314; 2128239314]);
verifyEqual(testCase, result.Summary.UniqueStreamSeedPairs, 2);
verifyEmpty(testCase, result.CollisionTable);
end

function testCanonicalOutputDoesNotDependOnInputOrder(testCase)
schedule = localScenarioSharingSchedule(3);
schedule.Relationship(3) = "independent";
schedule.SharingGroupId(3) = "";
first = sbso.rng.preflightRNGSchedule(schedule);
second = sbso.rng.preflightRNGSchedule(schedule([3 1 2], :));

verifyEqual(testCase, second.ContextTable, first.ContextTable);
verifyEqual(testCase, second.CollisionTable, first.CollisionTable);
verifyEqual(testCase, second.IntentionalReuseTable, first.IntentionalReuseTable);
verifyEqual(testCase, second.Summary, first.Summary);
verifyEqual(testCase, second.Provenance, first.Provenance);
end

function testApplicableSeedInputsAffectSchedule(testCase)
baseline = localBaseSchedule(1);
baseline.ScenarioKey = "fixed-scenario";
baselineSeed = localOnlySeed(baseline);

changed = baseline;
changed.GlobalSeed = changed.GlobalSeed + 1;
verifyNotEqual(testCase, localOnlySeed(changed), baselineSeed);

changed = baseline;
changed.RNGProtocolId = "changed-protocol";
verifyNotEqual(testCase, localOnlySeed(changed), baselineSeed);

changed = baseline;
changed.EvaluationId = changed.EvaluationId + 1;
verifyNotEqual(testCase, localOnlySeed(changed), baselineSeed);

changed = baseline;
changed.ReplicationIndex = changed.ReplicationIndex + 1;
verifyNotEqual(testCase, localOnlySeed(changed), baselineSeed);

changed = baseline;
changed.ScenarioKey = "changed-scenario";
verifyNotEqual(testCase, localOnlySeed(changed), baselineSeed);
end

function testProvenanceOnlyFieldsDoNotAffectSeed(testCase)
baseline = localBaseSchedule(1);
baselineSeed = localOnlySeed(baseline);
fieldNames = [ ...
    "StudyId", "RunId", "WorkflowId", "Stage", "MacroReplicationId"];

for fieldName = fieldNames
    changed = baseline;
    changed.(fieldName) = "changed-provenance";
    verifyEqual(testCase, localOnlySeed(changed), baselineSeed);
end
end

function testGlobalRNGStateIsPreserved(testCase)
originalState = rng();
cleanup = onCleanup(@() rng(originalState));
rng(8675309, 'twister');
stateBefore = rng();

sbso.rng.preflightRNGSchedule(localBaseSchedule(8));

verifyEqual(testCase, rng(), stateBefore);
end

function testAdditionalColumnsArePreservedWithoutExecution(testCase)
schedule = localBaseSchedule(2);
trap = @() error('SBSO:RNGPreflightTest:UnexpectedExecution', ...
    'An execution hook was called.');
schedule.ExecutionTrap = {trap; trap};

result = sbso.rng.preflightRNGSchedule(schedule);

verifyTrue(testCase, result.Passed);
verifyTrue(testCase, ismember( ...
    'ExecutionTrap', result.ContextTable.Properties.VariableNames));
verifyEqual(testCase, result.ContextTable.ExecutionTrap, {trap; trap});
end

function testOneSharingGroupCannotMapToMultiplePairs(testCase)
schedule = localScenarioSharingSchedule(2);
schedule.ScenarioKey(2) = "different-scenario";

result = sbso.rng.preflightRNGSchedule(schedule);

verifyFalse(testCase, result.Passed);
verifyEqual(testCase, result.Summary.InvalidSharingGroups, 1);
verifyEqual(testCase, result.Summary.AccidentalCollisionGroups, 0);
verifyTrue(testCase, contains( ...
    result.IntentionalReuseTable.ValidationStatus, ...
    "does not map to exactly one stream/seed pair"));
end

function testOnePairCannotBelongToMultipleSharingGroups(testCase)
schedule = localScenarioSharingSchedule(4);
schedule.SharingGroupId = ["group-a"; "group-a"; "group-b"; "group-b"];

result = sbso.rng.preflightRNGSchedule(schedule);

verifyFalse(testCase, result.Passed);
verifyEqual(testCase, result.Summary.InvalidSharingGroups, 2);
verifyEqual(testCase, result.Summary.AccidentalCollisionGroups, 1);
verifyTrue(testCase, all(contains( ...
    result.IntentionalReuseTable.ValidationStatus, ...
    "multiple sharing groups")));
end

function testProtocolDoesNotPartitionCollisionKey(testCase)
schedule = localBaseSchedule(2);
schedule.GlobalSeed(:) = 12345;
schedule.EvaluationId(:) = 91;
schedule.ReplicationIndex(:) = 1;
schedule.ScenarioKey(:) = "protocol-collision";
schedule.RNGProtocolId = [ ...
    "p-db90b5a2c7f8b899"; "p-d9aa147a0e249991"];

result = sbso.rng.preflightRNGSchedule(schedule);

verifyFalse(testCase, result.Passed);
verifyEqual(testCase, result.ContextTable.Seed, ...
    [3859808103; 3859808103]);
verifyEqual(testCase, result.Summary.AccidentalCollisionPairs, 1);
end

function testSeedDerivationDoesNotPartitionCollisionKey(testCase)
schedule = localBaseSchedule(2);
schedule.GlobalSeed(:) = 12345;
schedule.RNGProtocolId(:) = "derivation-collision";
schedule.EvaluationId(:) = 92;
schedule.ReplicationIndex(:) = 1;
schedule.SeedDerivationId = [ ...
    "corrected-exact-v2"; "legacy-double-v1"];
schedule.ScenarioKey = [ ...
    "x-68034836e0a5221d"; "y-9c675e9c9a9ce94b"];

result = sbso.rng.preflightRNGSchedule(schedule);

verifyFalse(testCase, result.Passed);
verifyEqual(testCase, result.ContextTable.Seed, ...
    [1838931072; 1838931072]);
verifyEqual(testCase, result.Summary.AccidentalCollisionPairs, 1);
end

function testUseStreamsDoesNotPartitionCollisionKey(testCase)
schedule = localKnownCorrectedCollision();
schedule.UseStreams = [true; false];

result = sbso.rng.preflightRNGSchedule(schedule);

verifyFalse(testCase, result.Passed);
verifyEqual(testCase, result.Summary.AccidentalCollisionPairs, 1);
end

function testMalformedRelationshipsAreRejected(testCase)
schedule = localBaseSchedule(1);
schedule.Relationship = "shared";
verifyError(testCase, ...
    @() sbso.rng.preflightRNGSchedule(schedule), ...
    'SBSO:RNGPreflight:InvalidRelationship');

schedule = localBaseSchedule(1);
schedule.Relationship = "intentional-shared-scenario";
verifyError(testCase, ...
    @() sbso.rng.preflightRNGSchedule(schedule), ...
    'SBSO:RNGPreflight:MissingSharingGroupId');

schedule = localBaseSchedule(1);
schedule.SharingGroupId = "unexpected";
verifyError(testCase, ...
    @() sbso.rng.preflightRNGSchedule(schedule), ...
    'SBSO:RNGPreflight:UnexpectedSharingGroupId');
end

function testDuplicateContextIdIsRejected(testCase)
schedule = localBaseSchedule(2);
schedule.ContextId(2) = schedule.ContextId(1);

verifyError(testCase, ...
    @() sbso.rng.preflightRNGSchedule(schedule), ...
    'SBSO:RNGPreflight:DuplicateContextId');
end

function testMalformedScheduleFieldsUseControlledIdentifiers(testCase)
verifyError(testCase, ...
    @() sbso.rng.preflightRNGSchedule(struct()), ...
    'SBSO:RNGPreflight:InvalidScheduleType');

schedule = localBaseSchedule(1);
schedule.StudyId = "";
verifyError(testCase, ...
    @() sbso.rng.preflightRNGSchedule(schedule), ...
    'SBSO:RNGPreflight:InvalidTextField');

schedule = localBaseSchedule(1);
schedule.UseStreams = 1;
verifyError(testCase, ...
    @() sbso.rng.preflightRNGSchedule(schedule), ...
    'SBSO:RNGPreflight:InvalidUseStreams');

schedule = localBaseSchedule(1);
schedule.SeedMode = "unsupported";
verifyError(testCase, ...
    @() sbso.rng.preflightRNGSchedule(schedule), ...
    'SBSO:RNGPreflight:InvalidSeedMode');

schedule = localBaseSchedule(1);
schedule.SeedDerivationId = "unsupported";
verifyError(testCase, ...
    @() sbso.rng.preflightRNGSchedule(schedule), ...
    'SBSO:RNGPreflight:InvalidSeedDerivationId');

schedule = localBaseSchedule(1);
schedule.Seed = 1;
verifyError(testCase, ...
    @() sbso.rng.preflightRNGSchedule(schedule), ...
    'SBSO:RNGPreflight:ReservedVariable');

schedule = removevars(localBaseSchedule(1), 'Stage');
verifyError(testCase, ...
    @() sbso.rng.preflightRNGSchedule(schedule), ...
    'SBSO:RNGPreflight:MissingRequiredVariable');
end

function schedule = localBaseSchedule(rowCount)
StudyId = repmat("study", rowCount, 1);
StudyVersion = repmat("1", rowCount, 1);
ContextId = "context-" + string(compose('%03d', (1:rowCount).'));
RunId = repmat("run", rowCount, 1);
WorkflowId = repmat("workflow", rowCount, 1);
MacroReplicationId = repmat("macro-1", rowCount, 1);
Stage = repmat("optimization", rowCount, 1);
GlobalSeed = repmat(12345, rowCount, 1);
RNGProtocolId = repmat("test-protocol", rowCount, 1);
StreamType = repmat("mt19937ar", rowCount, 1);
UseStreams = true(rowCount, 1);
SeedMode = repmat("evaluation", rowCount, 1);
SeedDerivationId = repmat("corrected-exact-v2", rowCount, 1);
EvaluationId = (1:rowCount).';
ReplicationIndex = ones(rowCount, 1);
ScenarioKey = "scenario-" + string(compose('%03d', (1:rowCount).'));
Relationship = repmat("independent", rowCount, 1);
SharingGroupId = strings(rowCount, 1);

schedule = table( ...
    StudyId, StudyVersion, ContextId, RunId, WorkflowId, ...
    MacroReplicationId, Stage, GlobalSeed, RNGProtocolId, StreamType, ...
    UseStreams, SeedMode, SeedDerivationId, EvaluationId, ...
    ReplicationIndex, ScenarioKey, Relationship, SharingGroupId);
end

function schedule = localKnownCorrectedCollision()
schedule = localBaseSchedule(2);
schedule.RNGProtocolId(:) = "collision-test";
schedule.EvaluationId(:) = 77;
schedule.ReplicationIndex = [1; 2];
schedule.ScenarioKey = [ ...
    "ae4353d4e30074c80"; ...
    "b22e41f0681957f04"];
end

function schedule = localScenarioSharingSchedule(rowCount)
schedule = localBaseSchedule(rowCount);
schedule.SeedMode(:) = "scenario";
schedule.EvaluationId = (1:rowCount).';
schedule.ReplicationIndex(:) = 1;
schedule.ScenarioKey(:) = "shared-scenario";
schedule.Relationship(:) = "intentional-shared-scenario";
schedule.SharingGroupId(:) = "sharing-group";
end

function seed = localOnlySeed(schedule)
result = sbso.rng.preflightRNGSchedule(schedule);
seed = result.ContextTable.Seed;
end
