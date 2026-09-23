function schedule = makeInventorySSPublishedReferenceRNGSchedule()
%MAKEINVENTORYSSPUBLISHEDREFERENCERNGSCHEDULE Build the reference schedule.
%   SCHEDULE = MAKEINVENTORYSSPUBLISHEDREFERENCERNGSCHEDULE() returns the 30
%   planned independent contexts for the three published-reference policy
%   evaluations. It enumerates provenance only and performs no preflight,
%   random-number generation, simulation, optimisation, or validation.

protocol = makeInventorySSPublishedReferenceProtocol();
policies = protocol.Policies;
policyCount = height(policies);
replicationCount = protocol.NumReplicationsPerPolicy;
rowCount = policyCount * replicationCount;

StudyId = repmat(protocol.StudyId, rowCount, 1);
StudyVersion = repmat(protocol.StudyVersion, rowCount, 1);
ContextId = strings(rowCount, 1);
RunId = strings(rowCount, 1);
WorkflowId = repmat(protocol.WorkflowId, rowCount, 1);
MacroReplicationId = repmat("not-applicable", rowCount, 1);
Stage = repmat(protocol.Stage, rowCount, 1);
GlobalSeed = repmat(protocol.RNG.GlobalSeed, rowCount, 1);
RNGProtocolId = repmat(protocol.RNG.RNGProtocolId, rowCount, 1);
StreamType = repmat(protocol.RNG.StreamType, rowCount, 1);
UseStreams = repmat(protocol.RNG.UseStreams, rowCount, 1);
SeedMode = repmat(protocol.RNG.SeedMode, rowCount, 1);
SeedDerivationId = repmat(protocol.RNG.SeedDerivationId, rowCount, 1);
EvaluationId = zeros(rowCount, 1);
ReplicationIndex = zeros(rowCount, 1);
ScenarioKey = strings(rowCount, 1);
Relationship = repmat(protocol.RNG.Relationship, rowCount, 1);
SharingGroupId = repmat(protocol.RNG.SharingGroupId, rowCount, 1);
PolicyId = strings(rowCount, 1);
s = zeros(rowCount, 1);
Q = zeros(rowCount, 1);
S = zeros(rowCount, 1);
PublishedTC = zeros(rowCount, 1);
PublishedStockout = zeros(rowCount, 1);

row = 0;
for policyIndex = 1:policyCount
    for replicationIndex = 1:replicationCount
        row = row + 1;
        policyId = lower(policies.PolicyId(policyIndex));
        PolicyId(row) = policies.PolicyId(policyIndex);
        s(row) = policies.s(policyIndex);
        Q(row) = policies.Q(policyIndex);
        S(row) = policies.S(policyIndex);
        PublishedTC(row) = policies.PublishedTC(policyIndex);
        PublishedStockout(row) = policies.PublishedStockout(policyIndex);
        EvaluationId(row) = policyIndex;
        ReplicationIndex(row) = replicationIndex;
        ScenarioKey(row) = string(compose( ...
            'scenario_%08d', replicationIndex));
        ContextId(row) = "published-reference-" + policyId + ...
            "-rep-" + string(compose('%02d', replicationIndex));
        RunId(row) = protocol.StudyId + "-v" + ...
            protocol.StudyVersion + "-" + policyId;
    end
end

schedule = table( ...
    StudyId, StudyVersion, ContextId, RunId, WorkflowId, ...
    MacroReplicationId, Stage, GlobalSeed, RNGProtocolId, StreamType, ...
    UseStreams, SeedMode, SeedDerivationId, EvaluationId, ...
    ReplicationIndex, ScenarioKey, Relationship, SharingGroupId, ...
    PolicyId, s, Q, S, PublishedTC, PublishedStockout);
end
