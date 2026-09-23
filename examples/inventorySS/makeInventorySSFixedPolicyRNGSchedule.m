function schedule = makeInventorySSFixedPolicyRNGSchedule()
%MAKEINVENTORYSSFIXEDPOLICYRNGSCHEDULE Build the fixed-policy RNG schedule.
%   SCHEDULE = MAKEINVENTORYSSFIXEDPOLICYRNGSCHEDULE() returns the 50
%   planned independent stochastic contexts for the five fixed inventory
%   policies. The function enumerates provenance only and performs no
%   simulation or random-number generation.

policyIds = ["policy-01"; "policy-02"; "policy-03"; ...
    "policy-04"; "policy-05"];
policyS = [1043; 900; 1250; 1043; 1043];
policyQ = [70; 70; 70; 20; 300];
policyEvaluationIds = (1001:1005).';

policyCount = numel(policyIds);
replicationCount = 10;
rowCount = policyCount * replicationCount;

StudyId = repmat("inventorySS-fixed-policy-verification", rowCount, 1);
StudyVersion = repmat("1.0", rowCount, 1);
ContextId = strings(rowCount, 1);
RunId = strings(rowCount, 1);
WorkflowId = repmat("inventorySS-fixed-policy-verification", rowCount, 1);
MacroReplicationId = repmat("not-applicable", rowCount, 1);
Stage = repmat("fixed-policy-verification", rowCount, 1);
GlobalSeed = repmat(271828, rowCount, 1);
RNGProtocolId = repmat("inventorySS_independent_rng_v1", rowCount, 1);
StreamType = repmat("mt19937ar", rowCount, 1);
UseStreams = true(rowCount, 1);
SeedMode = repmat("evaluation", rowCount, 1);
SeedDerivationId = repmat("corrected-exact-v2", rowCount, 1);
EvaluationId = zeros(rowCount, 1);
ReplicationIndex = zeros(rowCount, 1);
ScenarioKey = strings(rowCount, 1);
Relationship = repmat("independent", rowCount, 1);
SharingGroupId = strings(rowCount, 1);
PolicyId = strings(rowCount, 1);
s = zeros(rowCount, 1);
Q = zeros(rowCount, 1);

row = 0;
for policyIndex = 1:policyCount
    for replicationIndex = 1:replicationCount
        row = row + 1;
        PolicyId(row) = policyIds(policyIndex);
        s(row) = policyS(policyIndex);
        Q(row) = policyQ(policyIndex);
        EvaluationId(row) = policyEvaluationIds(policyIndex);
        ReplicationIndex(row) = replicationIndex;
        ScenarioKey(row) = string(sprintf( ...
            'scenario_%08d', replicationIndex));
        ContextId(row) = policyIds(policyIndex) + "-rep-" + ...
            string(sprintf('%02d', replicationIndex));
        RunId(row) = "inventorySS-fixed-policy-v1-" + policyIds(policyIndex);
    end
end

schedule = table( ...
    StudyId, StudyVersion, ContextId, RunId, WorkflowId, ...
    MacroReplicationId, Stage, GlobalSeed, RNGProtocolId, StreamType, ...
    UseStreams, SeedMode, SeedDerivationId, EvaluationId, ...
    ReplicationIndex, ScenarioKey, Relationship, SharingGroupId, ...
    PolicyId, s, Q);
end
