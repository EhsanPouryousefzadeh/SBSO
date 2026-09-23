function tests = testInventorySSFixedPolicyRNGPreflight
%TESTINVENTORYSSFIXEDPOLICYRNGPREFLIGHT Verify the fixed-policy schedule.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
originalPath = path();
originalRng = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRng));
addpath(fullfile(repoRoot, 'src'));
addpath(fullfile(repoRoot, 'examples', 'inventorySS'));
end

function testFrozenScheduleContents(testCase)
schedule = makeInventorySSFixedPolicyRNGSchedule();

verifyEqual(testCase, height(schedule), 50);
verifyEqual(testCase, numel(unique(schedule.ContextId)), 50);
verifyEqual(testCase, unique(schedule.GlobalSeed), 271828);
verifyEqual(testCase, unique(schedule.RNGProtocolId), ...
    "inventorySS_independent_rng_v1");
verifyEqual(testCase, unique(schedule.SeedDerivationId), ...
    "corrected-exact-v2");
verifyEqual(testCase, unique(schedule.StreamType), "mt19937ar");
verifyTrue(testCase, all(schedule.UseStreams));
verifyEqual(testCase, unique(schedule.SeedMode), "evaluation");
verifyEqual(testCase, unique(schedule.Stage), ...
    "fixed-policy-verification");
verifyTrue(testCase, all(schedule.Relationship == "independent"));
verifyTrue(testCase, all(strlength(schedule.SharingGroupId) == 0));

expectedPolicyIds = [ ...
    "policy-01"; "policy-02"; "policy-03"; "policy-04"; "policy-05"];
expectedS = [1043; 900; 1250; 1043; 1043];
expectedQ = [70; 70; 70; 20; 300];
expectedEvaluationIds = (1001:1005).';

for policyIndex = 1:5
    rows = schedule.PolicyId == expectedPolicyIds(policyIndex);
    verifyEqual(testCase, sum(rows), 10);
    verifyEqual(testCase, unique(schedule.s(rows)), expectedS(policyIndex));
    verifyEqual(testCase, unique(schedule.Q(rows)), expectedQ(policyIndex));
    verifyEqual(testCase, unique(schedule.EvaluationId(rows)), ...
        expectedEvaluationIds(policyIndex));
    verifyEqual(testCase, schedule.ReplicationIndex(rows), (1:10).');
    verifyEqual(testCase, schedule.ScenarioKey(rows), ...
        string(compose('scenario_%08d', (1:10).')));
end
end

function testFrozenSchedulePreflightPasses(testCase)
originalState = rng();
cleanup = onCleanup(@() rng(originalState));
rng(314159, 'twister');
stateBefore = rng();

schedule = makeInventorySSFixedPolicyRNGSchedule();
result = sbso.rng.preflightRNGSchedule(schedule);

verifyTrue(testCase, result.Passed);
verifyEqual(testCase, result.Summary.TotalPlannedContexts, 50);
verifyEqual(testCase, result.Summary.IndependentContexts, 50);
verifyEqual(testCase, result.Summary.IntentionalSharedContexts, 0);
verifyEqual(testCase, result.Summary.UniqueStreamSeedPairs, 50);
verifyEqual(testCase, result.Summary.AccidentalCollisionGroups, 0);
verifyEqual(testCase, result.Summary.AccidentalCollisionPairs, 0);
verifyEqual(testCase, result.Summary.IntentionalReuseGroups, 0);
verifyEqual(testCase, result.Summary.InvalidSharingGroups, 0);
verifyTrue(testCase, result.Summary.Passed);
verifyEmpty(testCase, result.CollisionTable);
verifyEmpty(testCase, result.IntentionalReuseTable);

verifyGreaterThanOrEqual(testCase, min(result.ContextTable.Seed), 0);
verifyLessThanOrEqual(testCase, max(result.ContextTable.Seed), 2^32 - 1);
verifyEqual(testCase, numel(unique(result.ContextTable.Seed)), 50);

firstPolicyFirstReplication = ...
    result.ContextTable.PolicyId == "policy-01" & ...
    result.ContextTable.ReplicationIndex == 1;
secondPolicyFirstReplication = ...
    result.ContextTable.PolicyId == "policy-02" & ...
    result.ContextTable.ReplicationIndex == 1;
verifyEqual(testCase, ...
    result.ContextTable.Seed(firstPolicyFirstReplication), 3265935904);
verifyEqual(testCase, ...
    result.ContextTable.Seed(secondPolicyFirstReplication), 318669107);
verifyEqual(testCase, rng(), stateBefore);
end
