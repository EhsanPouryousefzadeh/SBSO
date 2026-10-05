function tests = testBBOBNoisyTierCValidationExecution
%TESTBBOBNOISYTIERCVALIDATIONEXECUTION Verify validation infrastructure.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
originalRng = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRng));
addpath(fullfile(repoRoot, 'scripts'));
setupPath();
addpath(fullfile(repoRoot, 'examples', 'bbobNoisy'));

sourceCommit = "43dc6c36856fe513ae0460b6f9bff734f82d42cb";
ledgerHash = ...
    "A714B659B51838B33B635E468ABB9222CCE5EAD9382BD1FD86ADBAEFD7900CB8";
manifest = localReadinessManifest(sourceCommit, ledgerHash);
optimisationManifest = ...
    bbobNoisyTierCOptimisationManifest(sourceCommit);
officialManifest = bbobNoisyTierCValidationManifest( ...
    localSyntheticRecommendations(optimisationManifest), ledgerHash);
testCase.TestData.SourceCommit = sourceCommit;
testCase.TestData.LedgerHash = ledgerHash;
testCase.TestData.Manifest = manifest;
testCase.TestData.OfficialManifest = officialManifest;
end

function testSingleRecordOracleExecutionAndReplay(testCase)
row = testCase.TestData.Manifest.Records(1, :);
rng(73519, 'twister');
rand(1, 7);
callerState = rng();
record = run_bbob_noisy_tier_c_validation_record(row);
stateAfter = rng();

verifyEqual(testCase, record.Status, "completed");
verifyEqual(testCase, stateAfter, callerState);
verifyEqual(testCase, record.RecommendationX, row.RecommendationX{1});
verifyEqual(testCase, record.RecommendationXKey, row.RecommendationXKey);
verifyEqual(testCase, record.EvaluationEvidence.X, ...
    row.RecommendationX{1});
verifyEqual(testCase, record.EvaluationEvidence.XKey, ...
    row.RecommendationXKey);
verifyEqual(testCase, record.EvaluationEvidence.NumReplications, ...
    row.ValidationDepth);
verifyEqual(testCase, record.ConsumedValidationReplications, ...
    row.ValidationDepth);
verifyEqual(testCase, record.ObservedRNGProvenance.FirstObservedSeed, ...
    row.ValidationExpectedFirstSeed);
verifyEqual(testCase, record.ObservedRNGProvenance.LastObservedSeed, ...
    row.ValidationExpectedLastSeed);
verifyFalse(testCase, record.SolverExecuted);
verifyFalse(testCase, record.ArchiveUpdated);
verifyFalse(testCase, record.RecommendationSelectionModified);
verifyFalse(testCase, record.OptimisationEvidenceModified);
verifyFalse(testCase, record.OptimisationRNGStateModified);
verifyFalse(testCase, record.OfficialValidationEvidence);
verifyFalse(testCase, isfield(record.EvaluationEvidence, 'RawOutputs'));
verifyFalse(testCase, isfield(record.EvaluationEvidence, 'MappedOutputs'));
verifyFalse(testCase, isfield(record.EvaluationEvidence, 'RNGMetadata'));
verifyFalse(testCase, ...
    isfield(record.ObservedRNGProvenance, 'Seeds'));

validated = validate_bbob_noisy_tier_c_validation_record(record, row);
replay = run_bbob_noisy_tier_c_validation_record(row);
verifyEqual(testCase, validated, record);
verifyEqual(testCase, replay, record);
verifyEqual(testCase, rng(), callerState);
end

function testManifestFirstPersistenceResumeAndAudit(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
manifest = testCase.TestData.Manifest;
ledgerHash = testCase.TestData.LedgerHash;

rng(99231, 'twister');
rand(1, 5);
callerState = rng();
threadCountBefore = maxNumCompThreads;
partial = run_bbob_noisy_tier_c_validation( ...
    directory, table(), ledgerHash, ...
    'ExecutionManifest', manifest, 'MaxNewRecords', 1);
verifyEqual(testCase, rng(), callerState);
verifyEqual(testCase, maxNumCompThreads, threadCountBefore);
verifyTrue(testCase, isfile(fullfile( ...
    directory, 'validation-manifest.mat')));
verifyEqual(testCase, partial.StatusScope, "whole-manifest");
verifyTrue(testCase, partial.WholeStudyStatusAvailable);
verifyEqual(testCase, partial.CompletedRecords, 1);
verifyEqual(testCase, partial.FailedRecords, 0);
verifyEqual(testCase, partial.MissingRecords, 3);
verifyEqual(testCase, partial.NewRecords, 1);
verifyEqual(testCase, ...
    partial.ValidationRecordComputationalThreadCount, 1);
verifyFalse(testCase, partial.OfficialOptimisationExecuted);
verifyFalse(testCase, partial.OfficialValidationExecuted);

recordPath = partial.ResultPaths(1);
recordBefore = dir(recordPath);
resume = run_bbob_noisy_tier_c_validation( ...
    directory, table(), ledgerHash, ...
    'ExecutionManifest', manifest, 'MaxNewRecords', 0);
recordAfter = dir(recordPath);
verifyEqual(testCase, resume.NewRecords, 0);
verifyEqual(testCase, recordAfter.bytes, recordBefore.bytes);
verifyEqual(testCase, recordAfter.datenum, recordBefore.datenum);

partialAudit = audit_bbob_noisy_tier_c_validation( ...
    directory, 'RequireComplete', false);
verifyEqual(testCase, partialAudit.ExpectedRecordCount, 4);
verifyEqual(testCase, partialAudit.ResultFileCount, 1);
verifyEqual(testCase, partialAudit.CompletedRecordCount, 1);
verifyEqual(testCase, partialAudit.MissingRecordCount, 3);
verifyFalse(testCase, ...
    partialAudit.CompleteStudyWideIntegrityVerification);

completed = run_bbob_noisy_tier_c_validation( ...
    directory, table(), ledgerHash, ...
    'ExecutionManifest', manifest);
verifyEqual(testCase, completed.NewRecords, 3);
verifyEqual(testCase, completed.CompletedRecords, 4);
verifyEqual(testCase, completed.FailedRecords, 0);
verifyEqual(testCase, completed.MissingRecords, 0);
audit = audit_bbob_noisy_tier_c_validation(directory);
verifyEqual(testCase, audit.CompletedRecordCount, 4);
verifyEqual(testCase, audit.FailedRecordCount, 0);
verifyEqual(testCase, audit.MissingRecordCount, 0);
verifyEqual(testCase, audit.ConfiguredValidationReplications, 16);
verifyEqual(testCase, audit.CompletedValidationReplications, 16);
verifyTrue(testCase, audit.AllRecordsCompleted);
verifyTrue(testCase, audit.CompleteStudyWideIntegrityVerification);
verifyTrue(testCase, audit.ValidationPerformed);
verifyFalse(testCase, audit.OfficialValidationEvidence);
verifyFalse(testCase, audit.OfficialOptimisationExecuted);

spsaIndex = find(manifest.Records.SolverName == "SPSA", 1);
verifyNotEmpty(testCase, spsaIndex);
verifyFalse(testCase, manifest.Records.RecommendationEvaluated(spsaIndex));
spsaStored = load(fullfile(directory, 'records', char( ...
    manifest.Records.ValidationRecordId(spsaIndex) + ".mat")), ...
    'tierCValidationRecord');
verifyEqual(testCase, spsaStored.tierCValidationRecord.Status, ...
    "completed");
verifyEqual(testCase, spsaStored.tierCValidationRecord.SolverName, ...
    "SPSA");
verifyFalse(testCase, ...
    spsaStored.tierCValidationRecord.RecommendationEvaluated);

stored = load(fullfile(directory, 'validation-manifest.mat'), ...
    'validationManifest');
verifyEqual(testCase, stored.validationManifest, manifest);
verifyEqual(testCase, rng(), callerState);
end

function testSelectedShardCorruptionIsolationAndScope(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
manifest = testCase.TestData.Manifest;
ledgerHash = testCase.TestData.LedgerHash;
run_bbob_noisy_tier_c_validation( ...
    directory, table(), ledgerHash, 'ExecutionManifest', manifest);

corruptPath = fullfile(directory, 'records', char( ...
    manifest.Records.ValidationRecordId(1) + ".mat"));
stored = load(corruptPath, 'tierCValidationRecord');
tierCValidationRecord = stored.tierCValidationRecord;
tierCValidationRecord.ValidationRecordId = ...
    "corrupt-validation-record";
save(corruptPath, 'tierCValidationRecord', '-v7.3');

unselected = run_bbob_noisy_tier_c_validation( ...
    directory, table(), ledgerHash, ...
    'ExecutionManifest', manifest, ...
    'ShardCount', 2, 'ShardIndex', 2, 'MaxNewRecords', 0);
verifyEqual(testCase, unselected.StatusScope, "selected-records");
verifyFalse(testCase, unselected.WholeStudyStatusAvailable);
verifyTrue(testCase, isnan(unselected.CompletedRecords));
verifyTrue(testCase, isnan(unselected.FailedRecords));
verifyTrue(testCase, isnan(unselected.MissingRecords));
verifyEqual(testCase, unselected.InspectedRecordCount, 2);
verifyEqual(testCase, unselected.SelectedValidationOrdinals, [2; 4]);
verifyEqual(testCase, unselected.SelectedCompletedRecords, 2);
verifyEqual(testCase, unselected.SelectedFailedRecords, 0);
verifyEqual(testCase, unselected.SelectedMissingRecords, 0);

verifyError(testCase, @() run_bbob_noisy_tier_c_validation( ...
    directory, table(), ledgerHash, ...
    'ExecutionManifest', manifest, ...
    'ShardCount', 2, 'ShardIndex', 1, 'MaxNewRecords', 0), ...
    'SBSO:BBOBNoisyTierC:StoredValidationRecordMismatch');
verifyError(testCase, @() ...
    audit_bbob_noisy_tier_c_validation( ...
        directory, 'RequireComplete', false), ...
    'SBSO:BBOBNoisyTierC:StoredValidationRecordMismatch');
end

function testManifestAndLedgerMismatchesAreRejected(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
manifest = testCase.TestData.Manifest;
wrongLedger = repmat('B', 1, 64);
verifyError(testCase, @() run_bbob_noisy_tier_c_validation( ...
    directory, table(), wrongLedger, ...
    'ExecutionManifest', manifest, 'MaxNewRecords', 0), ...
    'SBSO:BBOBNoisyTierC:InvalidValidationExecutionManifest');

stale = manifest;
stale.RNGPreflight.Passed = false;
verifyError(testCase, @() run_bbob_noisy_tier_c_validation( ...
    directory, table(), testCase.TestData.LedgerHash, ...
    'ExecutionManifest', stale, 'MaxNewRecords', 0), ...
    'SBSO:BBOBNoisyTierC:InvalidValidationExecutionManifest');
end

function testOfficialManifestCanonicalProvenanceIsEnforced(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
manifest = testCase.TestData.OfficialManifest;
ledgerHash = testCase.TestData.LedgerHash;
wrongLedger = string(repmat('B', 1, 64));

wrongLedgerManifest = manifest;
wrongLedgerManifest.OptimisationLedgerSHA256 = wrongLedger;
wrongLedgerManifest.Records.OptimisationLedgerSHA256(:) = wrongLedger;
verifyError(testCase, @() run_bbob_noisy_tier_c_validation( ...
    directory, table(), wrongLedger, ...
    'ExecutionManifest', wrongLedgerManifest, 'MaxNewRecords', 0), ...
    'SBSO:BBOBNoisyTierC:InvalidValidationExecutionManifest');
localWriteManifestOnly(directory, wrongLedgerManifest);
verifyError(testCase, @() audit_bbob_noisy_tier_c_validation( ...
    directory, 'RequireComplete', false), ...
    'SBSO:BBOBNoisyTierC:CorruptValidationManifest');

corruptIdentity = manifest;
corruptIdentity.Records.RunId(1) = "noncanonical-run-identity";
verifyError(testCase, @() run_bbob_noisy_tier_c_validation( ...
    directory, table(), ledgerHash, ...
    'ExecutionManifest', corruptIdentity, 'MaxNewRecords', 0), ...
    'SBSO:BBOBNoisyTierC:InvalidValidationExecutionManifest');
localWriteManifestOnly(directory, corruptIdentity);
verifyError(testCase, @() audit_bbob_noisy_tier_c_validation( ...
    directory, 'RequireComplete', false), ...
    'SBSO:BBOBNoisyTierC:CorruptValidationManifest');
end

function testUnknownValidationRecordFileIsRejected(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
run_bbob_noisy_tier_c_validation( ...
    directory, table(), testCase.TestData.LedgerHash, ...
    'ExecutionManifest', testCase.TestData.Manifest, ...
    'MaxNewRecords', 0);
unexpectedPayload = true;
save(fullfile(directory, 'records', 'unknown-record.mat'), ...
    'unexpectedPayload', '-v7.3');

verifyError(testCase, @() audit_bbob_noisy_tier_c_validation( ...
    directory, 'RequireComplete', false), ...
    'SBSO:BBOBNoisyTierC:UnknownValidationRecordFile');
end

function testParallelPartitioningEquivalenceAndResume(testCase)
backendAvailable = ~isempty(ver('parallel')) && ...
    license('test', 'Distrib_Computing_Toolbox') && ...
    exist('parpool', 'file') == 2;
assumeTrue(testCase, backendAvailable, ...
    'Parallel Computing Toolbox is unavailable.');
cluster = parcluster('local');
assumeGreaterThanOrEqual(testCase, cluster.NumWorkers, 2, ...
    'At least two local workers are required.');
pool = gcp('nocreate');
if isempty(pool)
    pool = parpool(cluster, 2);
    addTeardown(testCase, @() delete(pool));
else
    assumeGreaterThanOrEqual(testCase, pool.NumWorkers, 2, ...
        'The existing pool is too small for the parallel test.');
end

sequentialDirectory = tempname();
parallelDirectory = tempname();
addTeardown(testCase, @() localRemoveDirectory(sequentialDirectory));
addTeardown(testCase, @() localRemoveDirectory(parallelDirectory));
manifest = testCase.TestData.Manifest;
ledgerHash = testCase.TestData.LedgerHash;

run_bbob_noisy_tier_c_validation( ...
    sequentialDirectory, table(), ledgerHash, ...
    'ExecutionManifest', manifest);
rng(51407, 'twister');
rand(1, 6);
callerState = rng();
parallel = run_bbob_noisy_tier_c_validation_parallel( ...
    parallelDirectory, table(), ledgerHash, 2, ...
    'ExecutionManifest', manifest);
verifyEqual(testCase, rng(), callerState);
verifyTrue(testCase, parallel.AllShardsSucceeded);
verifyTrue(testCase, parallel.AllSelectedRecordsCompleted);
verifyTrue(testCase, parallel.PartitionsDisjoint);
verifyTrue(testCase, parallel.PartitionsComplete);
verifyEqual(testCase, parallel.DuplicateValidationRecordIdCount, 0);
verifyEqual(testCase, parallel.TotalSelectedRecords, 4);
verifyEqual(testCase, parallel.TotalCompletedRecords, 4);
verifyEqual(testCase, parallel.TotalFailedRecords, 0);
verifyEqual(testCase, parallel.TotalMissingRecords, 0);
verifyEqual(testCase, parallel.ShardStatus.SelectedRecordCount, [2; 2]);
verifyEqual(testCase, ...
    parallel.Initialisation.SelectedShardRecordCount, 0);
verifyFalse(testCase, parallel.WorkerIndexEntersRNG);
verifyFalse(testCase, parallel.WorkerIndexEntersValidationRecordId);
verifyFalse(testCase, parallel.WorkerIndexEntersManifest);
verifyFalse(testCase, parallel.OfficialOptimisationExecuted);
verifyFalse(testCase, parallel.OfficialValidationExecuted);

sequentialRecords = localLoadRecords( ...
    sequentialDirectory, manifest.Records.ValidationRecordId);
parallelRecords = localLoadRecords( ...
    parallelDirectory, manifest.Records.ValidationRecordId);
for index = 1:numel(sequentialRecords)
    verifyEqual(testCase, parallelRecords{index}, ...
        sequentialRecords{index});
end

signatureBefore = localDirectorySignature(parallelDirectory);
resume = run_bbob_noisy_tier_c_validation_parallel( ...
    parallelDirectory, table(), ledgerHash, 2, ...
    'ExecutionManifest', manifest);
signatureAfter = localDirectorySignature(parallelDirectory);
verifyEqual(testCase, signatureAfter, signatureBefore);
verifyEqual(testCase, resume.TotalNewRecords, 0);
verifyTrue(testCase, resume.AllSelectedRecordsCompleted);
verifyTrue(testCase, resume.AllShardsSucceeded);
verifyEqual(testCase, rng(), callerState);
end

function manifest = localReadinessManifest(sourceCommit, ledgerHash)
protocol = bbobNoisyTierCProtocol();
optimisationManifest = ...
    bbobNoisyTierCOptimisationManifest(sourceCommit);
selected = optimisationManifest.Runs(1:4, :);
recordCount = height(selected);
studyId = "bbob-noisy-tier-c-validation-readiness";
manifestId = "bbob-noisy-tier-c-validation-readiness-v1";

SchemaVersion = repmat("1", recordCount, 1);
StudyId = repmat(studyId, recordCount, 1);
ProtocolId = repmat(protocol.ProtocolId, recordCount, 1);
SourceCommit = repmat(string(sourceCommit), recordCount, 1);
OptimisationManifestId = selected.ManifestId;
OptimisationLedgerSHA256 = repmat(string(ledgerHash), recordCount, 1);
ValidationManifestId = repmat(manifestId, recordCount, 1);
ValidationOrdinal = (1:recordCount).';
ValidationRecordId = "readiness-validation-" + selected.RunId;
ValidationRole = ["endpoint"; "endpoint"; "progress"; "progress"];
ValidationDepth = repmat(4, recordCount, 1);
RunOrdinal = selected.RunOrdinal;
RunId = selected.RunId;
FunctionId = selected.FunctionId;
Dimension = selected.Dimension;
InstanceId = selected.InstanceId;
MacroreplicationIndex = selected.MacroreplicationIndex;
SolverName = selected.SolverName;
CheckpointFraction = [1.00; 1.00; 0.25; 0.50];
CheckpointReplications = selected.BudgetReplications .* ...
    CheckpointFraction;
RecommendationX = cell(recordCount, 1);
RecommendationXKey = strings(recordCount, 1);
for rowIndex = 1:recordCount
    x = zeros(1, Dimension(rowIndex));
    problem = makeBBOBNoisyProblem( ...
        FunctionId(rowIndex), Dimension(rowIndex), InstanceId(rowIndex));
    RecommendationX{rowIndex} = x;
    RecommendationXKey(rowIndex) = problem.DecisionSpace.key(x);
end
RecommendationEvaluated = SolverName ~= "SPSA";
RecommendationCriterion = repmat( ...
    "readiness-manifest-recommendation", recordCount, 1);
RecommendationCriterionValue = zeros(recordCount, 1);
RecommendationEvaluationIndex = ones(recordCount, 1);
RecommendationOptimisationReplicationsUsed = CheckpointReplications;

roleRow = protocol.RNG.RoleRegistry.Role == ...
    "official-independent-validation";
rangeStart = protocol.RNG.RoleRegistry.RangeStart(roleRow);
ValidationRNGRole = repmat( ...
    "official-independent-validation", recordCount, 1);
ValidationRNGBlockId = "validation-sim-" + ValidationRecordId;
ValidationBlockStart = rangeStart + (0:(recordCount - 1)).' .* 4;
ValidationEvaluationIdBase = ones(recordCount, 1);
ValidationEvaluationCount = ones(recordCount, 1);
ValidationReplicationStride = ValidationDepth;
ValidationExpectedFirstSeed = ValidationBlockStart;
ValidationExpectedLastSeed = ValidationBlockStart + ValidationDepth - 1;
ValidationRNGProtocolId = repmat( ...
    protocol.ProtocolId + ...
    "-official-independent-validation-rng-v1", recordCount, 1);
ValidationSeedDerivationId = repmat( ...
    protocol.RNG.SeedDerivationId, recordCount, 1);

records = table( ...
    SchemaVersion, StudyId, ProtocolId, SourceCommit, ...
    OptimisationManifestId, OptimisationLedgerSHA256, ...
    ValidationManifestId, ValidationOrdinal, ValidationRecordId, ...
    ValidationRole, ValidationDepth, RunOrdinal, RunId, FunctionId, ...
    Dimension, InstanceId, MacroreplicationIndex, SolverName, ...
    CheckpointFraction, CheckpointReplications, RecommendationX, ...
    RecommendationXKey, RecommendationEvaluated, ...
    RecommendationCriterion, RecommendationCriterionValue, ...
    RecommendationEvaluationIndex, ...
    RecommendationOptimisationReplicationsUsed, ValidationRNGRole, ...
    ValidationRNGBlockId, ValidationBlockStart, ...
    ValidationEvaluationIdBase, ValidationEvaluationCount, ...
    ValidationReplicationStride, ValidationExpectedFirstSeed, ...
    ValidationExpectedLastSeed, ValidationRNGProtocolId, ...
    ValidationSeedDerivationId);
rngBlockManifest = localRNGBlockManifest(records, studyId);
rngPreflight = sbso.rng.preflightFiniteStudyRNGBlocks( ...
    rngBlockManifest, protocol.RNG.RoleRegistry);
assert(rngPreflight.Passed);

manifest = struct();
manifest.SchemaVersion = "1";
manifest.StudyId = studyId;
manifest.StudyVersion = ...
    "official-independent-validation-readiness-v1";
manifest.ProtocolId = protocol.ProtocolId;
manifest.SourceCommit = string(sourceCommit);
manifest.OptimisationManifestId = ...
    optimisationManifest.ManifestId;
manifest.OptimisationLedgerSHA256 = string(ledgerHash);
manifest.ManifestId = manifestId;
manifest.RecordOrdering = "readiness ValidationOrdinal";
manifest.EndpointRecordCount = 2;
manifest.ProgressRecordCount = 2;
manifest.RecordCount = recordCount;
manifest.TotalValidationReplications = sum(ValidationDepth);
manifest.Records = records;
manifest.RNGBlockManifest = rngBlockManifest;
manifest.RNGPreflight = rngPreflight;
manifest.RoleRegistry = protocol.RNG.RoleRegistry;
manifest.OfficialValidationExecuted = false;
end

function blockManifest = localRNGBlockManifest(records, studyId)
rowCount = height(records);
StudyId = repmat(studyId, rowCount, 1);
StudyVersion = repmat( ...
    "official-independent-validation-readiness-v1", rowCount, 1);
SchemaVersion = repmat("finite-study-rng-blocks-v1", rowCount, 1);
BlockId = records.ValidationRNGBlockId;
AllocationKind = repmat("simulation-block", rowCount, 1);
Role = records.ValidationRNGRole;
StreamType = repmat("mt19937ar", rowCount, 1);
SeedDerivationId = records.ValidationSeedDerivationId;
BlockStart = records.ValidationBlockStart;
BlockLength = records.ValidationDepth;
EvaluationIdBase = records.ValidationEvaluationIdBase;
EvaluationCount = records.ValidationEvaluationCount;
ReplicationStride = records.ValidationReplicationStride;
PlannedContextCount = records.ValidationDepth;
Relationship = repmat("independent", rowCount, 1);
blockManifest = table( ...
    StudyId, StudyVersion, SchemaVersion, BlockId, AllocationKind, ...
    Role, StreamType, SeedDerivationId, BlockStart, BlockLength, ...
    EvaluationIdBase, EvaluationCount, ReplicationStride, ...
    PlannedContextCount, Relationship);
end

function recommendations = localSyntheticRecommendations(manifest)
runs = manifest.Runs;
runRows = repelem((1:height(runs)).', 3);
rows = runs(runRows, :);
CheckpointFraction = repmat([0.25; 0.50; 1.00], height(runs), 1);
SchemaVersion = rows.SchemaVersion;
StudyId = rows.StudyId;
ProtocolId = rows.ProtocolId;
ManifestId = rows.ManifestId;
SourceCommit = rows.SourceCommit;
RunOrdinal = rows.RunOrdinal;
RunId = rows.RunId;
FunctionId = rows.FunctionId;
Dimension = rows.Dimension;
InstanceId = rows.InstanceId;
MacroreplicationIndex = rows.MacroreplicationIndex;
SolverName = rows.SolverName;
CheckpointReplications = rows.BudgetReplications .* CheckpointFraction;
RecommendationX = arrayfun( ...
    @(dimension) {zeros(1, dimension)}, Dimension);
RecommendationXKey = "synthetic-" + string((1:height(rows)).');
RecommendationEvaluated = SolverName ~= "SPSA";
RecommendationCriterion = repmat( ...
    "synthetic-readiness", height(rows), 1);
RecommendationCriterionValue = nan(height(rows), 1);
RecommendationEvaluationIndex = nan(height(rows), 1);
RecommendationOptimisationReplicationsUsed = CheckpointReplications;
recommendations = table( ...
    SchemaVersion, StudyId, ProtocolId, ManifestId, SourceCommit, ...
    RunOrdinal, RunId, FunctionId, Dimension, InstanceId, ...
    MacroreplicationIndex, SolverName, CheckpointFraction, ...
    CheckpointReplications, RecommendationX, RecommendationXKey, ...
    RecommendationEvaluated, RecommendationCriterion, ...
    RecommendationCriterionValue, RecommendationEvaluationIndex, ...
    RecommendationOptimisationReplicationsUsed);
end

function localWriteManifestOnly(directory, manifest)
if ~isfolder(directory)
    mkdir(directory);
end
recordDirectory = fullfile(directory, 'records');
if ~isfolder(recordDirectory)
    mkdir(recordDirectory);
end
validationManifest = manifest;
save(fullfile(directory, 'validation-manifest.mat'), ...
    'validationManifest', '-v7.3');
end

function records = localLoadRecords(directory, recordIds)
records = cell(numel(recordIds), 1);
for index = 1:numel(recordIds)
    stored = load(fullfile(directory, 'records', ...
        char(recordIds(index) + ".mat")), 'tierCValidationRecord');
    records{index} = stored.tierCValidationRecord;
end
end

function signature = localDirectorySignature(directory)
entries = dir(fullfile(directory, '**', '*'));
entries = entries(~[entries.isdir]);
root = string(char(java.io.File(directory).getCanonicalPath()));
FullPath = string(fullfile({entries.folder}, {entries.name})).';
RelativePath = extractAfter(FullPath, strlength(root) + 1);
Bytes = [entries.bytes].';
Modified = [entries.datenum].';
signature = sortrows(table(RelativePath, Bytes, Modified), ...
    'RelativePath');
end

function localRemoveDirectory(directory)
if isfolder(directory)
    rmdir(directory, 's');
end
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
