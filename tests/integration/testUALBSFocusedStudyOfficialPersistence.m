function tests = testUALBSFocusedStudyOfficialPersistence
%TESTUALBSFOCUSEDSTUDYOFFICIALPERSISTENCE Focused E2-B dry tests.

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
addpath(localFocusedStudyDirectory());

resultsRoot = fullfile(repoRoot, 'results');
resultsRootExisted = isfolder(resultsRoot);
if ~resultsRootExisted
    mkdir(resultsRoot);
end
temporaryRoot = tempname(resultsRoot);
mkdir(temporaryRoot);
addTeardown(testCase, @() localRemoveTestArtifacts( ...
    temporaryRoot, resultsRoot, resultsRootExisted));

protocol = makeUALBSFocusedStudyProtocol();
plan = planUALBSFocusedStudyRuns(protocol);
readiness = checkUALBSFocusedStudyReadiness();
commit = localRepositoryCommit();
environment = localExecutionEnvironment();

baseStore = fullfile(temporaryRoot, 'base-store');
manifest = localInitializeTestStore( ...
    baseStore, protocol, plan, readiness, commit, environment);
planIndex = 1;
plannedRun = plan(planIndex, :);
attemptEvidence = runUALBSFocusedStudyAttempt(protocol, plannedRun);
manifest.AttemptLedger.PersistenceState(planIndex) = "running";
manifest.AttemptLedger.StartedAtUTC(planIndex) = localUTCNow();
manifest.StudyState = "running";
[manifest, ~] = writeUALBSFocusedStudyAttempt(baseStore, manifest);
[manifest, writeInfo] = writeUALBSFocusedStudyAttempt( ...
    baseStore, manifest, planIndex, attemptEvidence);
audit = auditUALBSFocusedStudyOfficialStore(baseStore);

testCase.TestData.Protocol = protocol;
testCase.TestData.Plan = plan;
testCase.TestData.Readiness = readiness;
testCase.TestData.Commit = commit;
testCase.TestData.Environment = environment;
testCase.TestData.TemporaryRoot = temporaryRoot;
testCase.TestData.BaseStore = baseStore;
testCase.TestData.Manifest = manifest;
testCase.TestData.PlanIndex = planIndex;
testCase.TestData.PlannedRun = plannedRun;
testCase.TestData.AttemptEvidence = attemptEvidence;
testCase.TestData.WriteInfo = writeInfo;
testCase.TestData.Audit = audit;
end

function testOfficialEntryPointIsDisabledBeforeStorePreparation(testCase)
verifyError(testCase, ...
    @() runUALBSFocusedStudyOfficial(), ...
    ['SBSO:runUALBSFocusedStudyOfficial:', ...
     'LegacySeedDerivationDisabled']);

source = lower(localExecutableSource(localOfficialRunnerPath()));
stopPosition = regexp( ...
    source, 'localrejectnewofficialexecution\s*\(', 'once');
storePosition = regexp(source, 'localprepareroot\s*\(', 'once');
verifyNotEmpty(testCase, stopPosition);
verifyNotEmpty(testCase, storePosition);
verifyLessThan(testCase, stopPosition, storePosition);
end

function testManifestAndAttemptMATRoundTrips(testCase)
baseStore = testCase.TestData.BaseStore;
manifestFile = fullfile(baseStore, 'manifest.mat');
attemptFile = testCase.TestData.WriteInfo.AttemptFile;

manifestVariables = whos('-file', manifestFile);
attemptVariables = whos('-file', char(attemptFile));
verifyEqual(testCase, string({manifestVariables.name})', "manifest");
verifyEqual(testCase, string({attemptVariables.name})', "attemptBundle");

loadedManifest = load(manifestFile, 'manifest');
loadedAttempt = load(char(attemptFile), 'attemptBundle');
verifyTrue(testCase, isequaln( ...
    loadedManifest.manifest, testCase.TestData.Manifest));
verifyTrue(testCase, isequaln( ...
    loadedAttempt.attemptBundle.AttemptEvidence, ...
    testCase.TestData.AttemptEvidence));
verifyEqual(testCase, fieldnames(loadedAttempt.attemptBundle), { ...
    'PersistenceSchemaVersion'; 'ProtocolId'; 'ProtocolVersion'; ...
    'EvidenceSchemaVersion'; 'PlanIndex'; 'RunId'; 'PairId'; ...
    'AttemptId'; 'PlannedRun'; 'RepositoryCommit'; ...
    'ExecutionEnvironment'; 'PersistedAtUTC'; 'AttemptEvidence'});
end

function testImmediatePersistenceHashAndByteCount(testCase)
info = testCase.TestData.WriteInfo;
manifest = testCase.TestData.Manifest;
planIndex = testCase.TestData.PlanIndex;
[bytes, sha256] = localFileFingerprint(info.AttemptFile);

verifyTrue(testCase, isfile(info.AttemptFile));
verifyEqual(testCase, info.FileBytes, bytes);
verifyEqual(testCase, info.FileSHA256, sha256);
verifyEqual(testCase, manifest.AttemptLedger.FileBytes(planIndex), bytes);
verifyEqual(testCase, ...
    manifest.AttemptLedger.FileSHA256(planIndex), sha256);
verifyEqual(testCase, ...
    manifest.AttemptLedger.PersistenceState(planIndex), "persisted");
end

function testValidPersistedResumeIsVerifiedAndSkipped(testCase)
audit = testCase.TestData.Audit;
verifyTrue(testCase, audit.IntegrityVerified);
verifyEqual(testCase, audit.NumAttemptFiles, 1);
verifyEqual(testCase, audit.NumPersisted, 1);
verifyEqual(testCase, audit.NumPending, 359);
verifyEqual(testCase, audit.NumRunning, 0);
verifyEmpty(testCase, audit.Reconciliation);
verifyFalse(testCase, audit.StopRequired);
verifyFalse(testCase, audit.IsComplete);
end

function testAppendOnlyAttemptCannotBeOverwritten(testCase)
manifest = testCase.TestData.Manifest;
planIndex = testCase.TestData.PlanIndex;
manifest.AttemptLedger.PersistenceState(planIndex) = "running";
verifyError(testCase, @() writeUALBSFocusedStudyAttempt( ...
    testCase.TestData.BaseStore, manifest, planIndex, ...
    testCase.TestData.AttemptEvidence), ...
    'SBSO:writeUALBSFocusedStudyAttempt:AttemptAlreadyExists');
end

function testRunningWithValidFinalIsReconciled(testCase)
store = localCloneStore(testCase, 'running-valid');
manifest = localLoadManifest(store);
row = testCase.TestData.PlanIndex;
manifest.AttemptLedger.PersistenceState(row) = "running";
manifest.AttemptLedger.ExperimentStatus(row) = "";
manifest.AttemptLedger.ErrorIdentifier(row) = "";
manifest.AttemptLedger.ErrorMessage(row) = "";
manifest.AttemptLedger.PersistedAtUTC(row) = "";
manifest.AttemptLedger.FileBytes(row) = NaN;
manifest.AttemptLedger.FileSHA256(row) = "";
writeUALBSFocusedStudyAttempt(store, manifest);

audit = auditUALBSFocusedStudyOfficialStore(store);
verifyEqual(testCase, height(audit.Reconciliation), 1);
verifyEqual(testCase, audit.Reconciliation.PlanIndex, row);
verifyEqual(testCase, audit.NumRunning, 1);
end

function testRunningWithMissingFinalStops(testCase)
store = localFreshStore(testCase, 'running-missing');
manifest = localLoadManifest(store);
manifest.AttemptLedger.PersistenceState(1) = "running";
manifest.AttemptLedger.StartedAtUTC(1) = localUTCNow();
manifest.StudyState = "running";
writeUALBSFocusedStudyAttempt(store, manifest);
verifyError(testCase, ...
    @() auditUALBSFocusedStudyOfficialStore(store), ...
    ['SBSO:auditUALBSFocusedStudyOfficialStore:', ...
     'RunningAttemptIncomplete']);
end

function testStagingArtifactStops(testCase)
store = localCloneStore(testCase, 'staging-artifact');
artifact = fullfile(store, 'attempts', '.staging', 'partial.tmp.mat');
localWriteBytes(artifact, uint8([1 2 3]));
verifyError(testCase, ...
    @() auditUALBSFocusedStudyOfficialStore(store), ...
    'SBSO:auditUALBSFocusedStudyOfficialStore:StagingArtifact');
end

function testExistingLockStops(testCase)
store = localCloneStore(testCase, 'locked-store');
mkdir(fullfile(store, '.official-study.lock'));
verifyError(testCase, ...
    @() auditUALBSFocusedStudyOfficialStore(store), ...
    'SBSO:auditUALBSFocusedStudyOfficialStore:LockPresent');
end

function testCorruptMATStops(testCase)
store = localCloneStore(testCase, 'corrupt-mat');
attemptFile = localFirstAttemptFile(store, testCase.TestData.PlannedRun);
localWriteBytes(attemptFile, uint8('not a MAT file'));
verifyError(testCase, ...
    @() auditUALBSFocusedStudyOfficialStore(store), ...
    'SBSO:auditUALBSFocusedStudyOfficialStore:CorruptAttempt');
end

function testHashMismatchStops(testCase)
store = localCloneStore(testCase, 'hash-mismatch');
manifest = localLoadManifest(store);
manifest.AttemptLedger.FileSHA256(1) = string(repmat('0', 1, 64));
writeUALBSFocusedStudyAttempt(store, manifest);
verifyError(testCase, ...
    @() auditUALBSFocusedStudyOfficialStore(store), ...
    'SBSO:auditUALBSFocusedStudyOfficialStore:HashMismatch');
end

function testIdentitySeedAndConfigurationMismatchAreRejected(testCase)
store = localFreshStore(testCase, 'identity-mismatch');
manifest = localLoadManifest(store);
manifest.AttemptLedger.PersistenceState(1) = "running";
manifest.AttemptLedger.StartedAtUTC(1) = localUTCNow();
writeUALBSFocusedStudyAttempt(store, manifest);

modified = testCase.TestData.AttemptEvidence;
modified.RunRecord.CandidateSeed = modified.RunRecord.CandidateSeed + 1;
verifyError(testCase, @() writeUALBSFocusedStudyAttempt( ...
    store, manifest, 1, modified), ...
    'SBSO:writeUALBSFocusedStudyAttempt:ScientificIdentityMismatch');

modified = testCase.TestData.AttemptEvidence;
modified.SolverConfigurationRecord.NumCandidates = ...
    modified.SolverConfigurationRecord.NumCandidates + 1;
verifyError(testCase, @() writeUALBSFocusedStudyAttempt( ...
    store, manifest, 1, modified), ...
    'SBSO:writeUALBSFocusedStudyAttempt:ScientificIdentityMismatch');
end

function testExtraUnplannedFileStops(testCase)
store = localCloneStore(testCase, 'extra-file');
extra = fullfile(store, 'attempts', 'unplanned.mat');
value = 1;
save(extra, 'value');
verifyError(testCase, ...
    @() auditUALBSFocusedStudyOfficialStore(store), ...
    'SBSO:auditUALBSFocusedStudyOfficialStore:ExtraAttemptFile');
end

function testProvenanceMismatchStops(testCase)
store = localCloneStore(testCase, 'provenance-mismatch');
manifest = localLoadManifest(store);
manifest.RepositoryCommit = string(repmat('0', 1, 40));
writeUALBSFocusedStudyAttempt(store, manifest);
verifyError(testCase, ...
    @() auditUALBSFocusedStudyOfficialStore(store), ...
    'SBSO:auditUALBSFocusedStudyOfficialStore:ProvenanceMismatch');
end

function testControlledDependencyEvidencePersistsAndStops(testCase)
store = localFreshStore(testCase, 'dependency-stop');
manifest = localLoadManifest(store);
plannedRun = testCase.TestData.Plan(1, :);
manifest.AttemptLedger.PersistenceState(1) = "running";
manifest.AttemptLedger.StartedAtUTC(1) = localUTCNow();
manifest.StudyState = "running";
writeUALBSFocusedStudyAttempt(store, manifest);

evidence = struct();
evidence.RunRecord = table();
evidence.AttemptRecord = table( ...
    plannedRun.AttemptId, plannedRun.RunId, plannedRun.PairId, 1, ...
    "dependency-unavailable", ...
    "SBSO:runUALBSFocusedStudyCell:RequiredDependencyUnavailable", ...
    "Controlled test dependency message.", false, ...
    'VariableNames', { ...
        'AttemptId', 'RunId', 'PairId', 'AttemptIndex', ...
        'ExperimentStatus', 'ErrorIdentifier', 'ErrorMessage', 'IsRetry'});
[manifest, ~] = writeUALBSFocusedStudyAttempt( ...
    store, manifest, 1, evidence);
interruptedAudit = auditUALBSFocusedStudyOfficialStore(store);
verifyTrue(testCase, interruptedAudit.StopRequired);
verifyTrue(testCase, ...
    interruptedAudit.NeedsDependencyStopReconciliation);
manifest.StudyState = "stopped-dependency";
manifest.StopRunId = plannedRun.RunId;
manifest.StopAttemptId = plannedRun.AttemptId;
manifest.StopErrorIdentifier = ...
    evidence.AttemptRecord.ErrorIdentifier;
manifest.StopErrorMessage = evidence.AttemptRecord.ErrorMessage;
writeUALBSFocusedStudyAttempt(store, manifest);

audit = auditUALBSFocusedStudyOfficialStore(store);
verifyTrue(testCase, audit.StopRequired);
verifyEqual(testCase, audit.StopReason, "dependency-unavailable");
verifyEqual(testCase, audit.NumDependencyUnavailable, 1);
verifyFalse(testCase, audit.NeedsDependencyStopReconciliation);
end

function testUnexpectedErrorStateStopsWithoutScientificEvidence(testCase)
store = localFreshStore(testCase, 'unexpected-stop');
manifest = localLoadManifest(store);
plannedRun = testCase.TestData.Plan(1, :);
manifest.AttemptLedger.PersistenceState(1) = "unexpected-error";
manifest.AttemptLedger.StartedAtUTC(1) = localUTCNow();
manifest.AttemptLedger.ErrorIdentifier(1) = "SBSO:test:Unexpected";
manifest.AttemptLedger.ErrorMessage(1) = "Controlled unexpected error";
manifest.AttemptLedger.ErrorStack{1} = struct( ...
    'file', "test", 'name', "test", 'line', 1);
manifest.StudyState = "stopped-unexpected-error";
manifest.StopRunId = plannedRun.RunId;
manifest.StopAttemptId = plannedRun.AttemptId;
manifest.StopErrorIdentifier = manifest.AttemptLedger.ErrorIdentifier(1);
manifest.StopErrorMessage = manifest.AttemptLedger.ErrorMessage(1);
writeUALBSFocusedStudyAttempt(store, manifest);

audit = auditUALBSFocusedStudyOfficialStore(store);
verifyTrue(testCase, audit.StopRequired);
verifyEqual(testCase, audit.StopReason, "unexpected-error");
verifyEqual(testCase, audit.NumUnexpectedErrors, 1);
verifyEqual(testCase, audit.NumAttemptFiles, 0);

outOfOrderStore = localFreshStore(testCase, 'out-of-order-stop');
outOfOrder = localLoadManifest(outOfOrderStore);
outOfOrder.AttemptLedger.PersistenceState(2) = "unexpected-error";
outOfOrder.AttemptLedger.StartedAtUTC(2) = localUTCNow();
outOfOrder.AttemptLedger.ErrorMessage(2) = "Out-of-order fixture";
outOfOrder.AttemptLedger.ErrorStack{2} = struct( ...
    'file', "test", 'name', "test", 'line', 1);
outOfOrder.StudyState = "stopped-unexpected-error";
outOfOrder.StopRunId = outOfOrder.AttemptLedger.RunId(2);
outOfOrder.StopAttemptId = outOfOrder.AttemptLedger.AttemptId(2);
outOfOrder.StopErrorMessage = outOfOrder.AttemptLedger.ErrorMessage(2);
writeUALBSFocusedStudyAttempt(outOfOrderStore, outOfOrder);
verifyError(testCase, ...
    @() auditUALBSFocusedStudyOfficialStore(outOfOrderStore), ...
    'SBSO:auditUALBSFocusedStudyOfficialStore:LedgerOrderMismatch');

source = localExecutableSource(localOfficialRunnerPath());
verifyTrue(testCase, contains(source, 'catch ME'));
verifyTrue(testCase, contains(source, 'rethrow(ME)'));
verifyTrue(testCase, contains(source, '"unexpected-error"'));
end

function testOfficialEntryPointAndStaticPolicyBoundaries(testCase)
verifyEqual(testCase, nargin('runUALBSFocusedStudyOfficial'), 0);
source = lower(localExecutableSource(localOfficialRunnerPath()));
verifyTrue(testCase, contains(source, ...
    "results', 'ualbsfocusedstudy'"));
verifyTrue(testCase, contains(source, ...
    "'sbso-ualbs-abs-focused-empirical-v1'"));
verifyEqual(testCase, numel(regexp(source, ...
    'runualbsfocusedstudyattempt\s*\(', 'match')), 1);
verifyTrue(testCase, contains(source, ...
    'status --porcelain --untracked-files=all'));
verifyTrue(testCase, contains(source, ...
    'manifest.attemptledger.persistencestate(planindex) = "running"'));

forbidden = [ ...
    "attemptindex\s*=\s*2"; ...
    "-a02"; ...
    "reseed"; ...
    "retry\s*\("; ...
    "aggregate"; ...
    "ranking"; ...
    "tuning"; ...
    "superiority"; ...
    "writetable\s*\("; ...
    "jsonencode\s*\("];
productionSource = [source, newline, ...
    lower(localExecutableSource(localWriterPath())), newline, ...
    lower(localExecutableSource(localAuditorPath()))];
for k = 1:numel(forbidden)
    verifyEmpty(testCase, regexp(productionSource, forbidden(k), 'once'), ...
        forbidden(k));
end
end

function testTemporaryStoreUsesRepositoryResultsFilesystem(testCase)
repoResults = string(java.io.File(fullfile( ...
    localRepoRoot(), 'results')).getCanonicalPath());
testRoot = string(java.io.File( ...
    testCase.TestData.TemporaryRoot).getCanonicalPath());
canonicalOfficial = fullfile(repoResults, 'ualbsFocusedStudy', ...
    'sbso-ualbs-abs-focused-empirical-v1');
verifyTrue(testCase, startsWith(testRoot, repoResults));
verifyNotEqual(testCase, testRoot, string(canonicalOfficial));
end

function store = localCloneStore(testCase, name)
store = fullfile(testCase.TestData.TemporaryRoot, name);
[copied, message] = copyfile(testCase.TestData.BaseStore, store);
if ~copied
    error('SBSO:testE2B:CopyFailed', '%s', message);
end
manifest = localLoadManifest(store);
manifest.OfficialOutputRoot = ...
    string(java.io.File(store).getCanonicalPath());
writeUALBSFocusedStudyAttempt(store, manifest);
end

function store = localFreshStore(testCase, name)
store = fullfile(testCase.TestData.TemporaryRoot, name);
localInitializeTestStore( ...
    store, testCase.TestData.Protocol, testCase.TestData.Plan, ...
    testCase.TestData.Readiness, testCase.TestData.Commit, ...
    testCase.TestData.Environment);
end

function manifest = localInitializeTestStore( ...
        store, protocol, plan, readiness, commit, environment)
mkdir(fullfile(store, 'attempts', '.staging'));
store = char(java.io.File(store).getCanonicalPath());
timestamp = localUTCNow();
manifest = struct();
manifest.PersistenceSchemaVersion = ...
    "sbso-ualbs-abs-focused-official-persistence-v1";
manifest.ProtocolId = protocol.ProtocolId;
manifest.ProtocolVersion = protocol.ProtocolVersion;
manifest.EvidenceSchemaVersion = protocol.SchemaVersion;
manifest.RepositoryCommit = commit;
manifest.RepositoryStatus = "clean";
manifest.ExecutionEnvironment = environment;
manifest.OfficialOutputRoot = string(store);
manifest.CreatedAtUTC = timestamp;
manifest.UpdatedAtUTC = timestamp;
manifest.CompletedAtUTC = "";
manifest.StudyState = "initialized";
manifest.StopRunId = "";
manifest.StopAttemptId = "";
manifest.StopErrorIdentifier = "";
manifest.StopErrorMessage = "";
manifest.Protocol = protocol;
manifest.Plan = plan;
manifest.Readiness = readiness;
manifest.AttemptLedger = localAttemptLedger(plan);
writeUALBSFocusedStudyAttempt(store, manifest);
end

function ledger = localAttemptLedger(plan)
n = height(plan);
ledger = table( ...
    (1:n)', plan.RunId, plan.PairId, plan.AttemptId, ...
    "attempts/" + plan.AttemptId + ".mat", ...
    repmat("pending", n, 1), strings(n, 1), strings(n, 1), ...
    strings(n, 1), repmat({struct([])}, n, 1), strings(n, 1), ...
    strings(n, 1), nan(n, 1), strings(n, 1), ...
    'VariableNames', { ...
        'PlanIndex', 'RunId', 'PairId', 'AttemptId', ...
        'RelativeEvidenceFile', 'PersistenceState', ...
        'ExperimentStatus', 'ErrorIdentifier', 'ErrorMessage', ...
        'ErrorStack', 'StartedAtUTC', 'PersistedAtUTC', ...
        'FileBytes', 'FileSHA256'});
end

function manifest = localLoadManifest(store)
loaded = load(fullfile(store, 'manifest.mat'), 'manifest');
manifest = loaded.manifest;
end

function pathString = localFirstAttemptFile(store, plannedRun)
pathString = fullfile(store, 'attempts', ...
    char(plannedRun.AttemptId + ".mat"));
end

function localWriteBytes(pathString, bytes)
fid = fopen(pathString, 'wb');
if fid < 0
    error('SBSO:testE2B:WriteFailed', ...
        'Could not write controlled test artifact.');
end
cleanup = onCleanup(@() fclose(fid));
fwrite(fid, bytes, 'uint8');
clear cleanup;
end

function [bytes, sha256] = localFileFingerprint(filePath)
listing = dir(char(filePath));
bytes = double(listing.bytes);
fid = fopen(char(filePath), 'rb');
cleanup = onCleanup(@() fclose(fid));
data = fread(fid, Inf, '*uint8');
clear cleanup;
digest = java.security.MessageDigest.getInstance('SHA-256');
digest.update(typecast(data, 'int8'));
digestBytes = typecast(digest.digest(), 'uint8');
sha256 = lower(string(reshape(dec2hex(digestBytes, 2).', 1, [])));
end

function commit = localRepositoryCommit()
command = sprintf('git -C "%s" rev-parse --verify HEAD', localRepoRoot());
[status, output] = system(command);
if status ~= 0
    error('SBSO:testE2B:GitUnavailable', ...
        'Could not resolve repository commit.');
end
commit = lower(string(strtrim(output)));
end

function environment = localExecutionEnvironment()
environment = struct();
environment.MATLABVersion = string(version);
environment.MATLABRelease = string(version('-release'));
environment.Computer = string(computer);
environment.Architecture = string(computer('arch'));
environment.ToolboxInventory = ver;
environment.TinvExistType = double(exist('tinv', 'file'));
environment.StudentTPathAvailable = ...
    environment.TinvExistType == 2 || environment.TinvExistType == 6;
environment.JavaAvailable = usejava('jvm');
end

function value = localUTCNow()
value = string(datetime('now', 'TimeZone', 'UTC', ...
    'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
end

function source = localExecutableSource(pathString)
text = fileread(pathString);
lines = regexp(text, '\r\n|\n|\r', 'split');
keep = true(size(lines));
for k = 1:numel(lines)
    keep(k) = ~startsWith(strtrim(lines{k}), '%');
end
source = strjoin(lines(keep), newline);
end

function pathString = localOfficialRunnerPath()
pathString = fullfile(localFocusedStudyDirectory(), ...
    'runUALBSFocusedStudyOfficial.m');
end

function pathString = localWriterPath()
pathString = fullfile(localFocusedStudyDirectory(), ...
    'writeUALBSFocusedStudyAttempt.m');
end

function pathString = localAuditorPath()
pathString = fullfile(localFocusedStudyDirectory(), ...
    'auditUALBSFocusedStudyOfficialStore.m');
end

function directory = localFocusedStudyDirectory()
directory = fullfile(localRepoRoot(), 'examples', 'ualbsFocusedStudy');
end

function localRemoveTestArtifacts(temporaryRoot, resultsRoot, existed)
if isfolder(temporaryRoot)
    rmdir(temporaryRoot, 's');
end
if ~existed && isfolder(resultsRoot)
    listing = dir(resultsRoot);
    names = string({listing.name});
    if all(ismember(names, [".", ".."]))
        rmdir(resultsRoot);
    end
end
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
integrationDirectory = fileparts(thisFile);
testsDirectory = fileparts(integrationDirectory);
repoRoot = fileparts(testsDirectory);
end
