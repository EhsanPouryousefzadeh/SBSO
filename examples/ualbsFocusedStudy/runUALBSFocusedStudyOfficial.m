function audit = runUALBSFocusedStudyOfficial()
%RUNUALBSFOCUSEDSTUDYOFFICIAL Retain the historical official entry point.
%   New execution is disabled because this study used the legacy seed
%   derivation. Read-only audit and reconstruction functions remain
%   available for preserved evidence.

localRejectNewOfficialExecution();

repoRoot = localRepoRoot();
storeRoot = fullfile(repoRoot, 'results', 'ualbsFocusedStudy', ...
    'sbso-ualbs-abs-focused-empirical-v1');
protocol = makeUALBSFocusedStudyProtocol();
plan = planUALBSFocusedStudyRuns(protocol);
readiness = checkUALBSFocusedStudyReadiness();
if ~readiness.ReadyForOfficialStudy
    error('SBSO:runUALBSFocusedStudyOfficial:NotReady', ...
        'The frozen E1-E readiness gate is not satisfied.');
end

source = localRequireCleanSource();
[storeRoot, isNewStore] = localPrepareRoot(storeRoot);

existingAudit = [];
if ~isNewStore
    existingAudit = auditUALBSFocusedStudyOfficialStore(storeRoot);
    if existingAudit.StopRequired && ...
            ~existingAudit.NeedsDependencyStopReconciliation
        error('SBSO:runUALBSFocusedStudyOfficial:StoppedStore', ...
            'The existing store requires adjudication: %s.', ...
            existingAudit.StopReason);
    end
end

lockDirectory = fullfile(storeRoot, '.official-study.lock');
localAcquireLock(lockDirectory);
lockCleanup = onCleanup(@() localReleaseLock(lockDirectory));

if isNewStore
    localInitializeDirectories(storeRoot);
    manifest = localNewManifest( ...
        storeRoot, protocol, plan, readiness, source);
    [manifest, ~] = writeUALBSFocusedStudyAttempt(storeRoot, manifest);
else
    manifest = existingAudit.Manifest;
    localRequireMatchingSource(manifest, source);
    if existingAudit.NeedsDependencyStopReconciliation
        dependencyIndex = find( ...
            manifest.AttemptLedger.ExperimentStatus == ...
                "dependency-unavailable");
        manifest = localRecordDependencyStop( ...
            manifest, dependencyIndex, ...
            manifest.AttemptLedger.ErrorIdentifier(dependencyIndex), ...
            manifest.AttemptLedger.ErrorMessage(dependencyIndex));
            writeUALBSFocusedStudyAttempt(storeRoot, manifest);
        error( ...
            ['SBSO:runUALBSFocusedStudyOfficial:', ...
             'RequiredDependencyUnavailable'], ...
            ['The persisted dependency result was reconciled; official ', ...
             'execution remains stopped.']);
    end
    manifest = localApplyReconciliation( ...
        manifest, existingAudit.Reconciliation);
    if ~isempty(existingAudit.Reconciliation)
        dependencyRows = existingAudit.Reconciliation.IsDependency;
        if any(dependencyRows)
            if nnz(dependencyRows) ~= 1
                error( ...
                    ['SBSO:runUALBSFocusedStudyOfficial:', ...
                     'InvalidReconciliation'], ...
                    'At most one controlled dependency result is valid.');
            end
            dependency = existingAudit.Reconciliation(dependencyRows, :);
            manifest = localRecordDependencyStop( ...
                manifest, dependency.PlanIndex, ...
                dependency.ErrorIdentifier, dependency.ErrorMessage);
        end
        [manifest, ~] = writeUALBSFocusedStudyAttempt(storeRoot, manifest);
        if any(dependencyRows)
            error( ...
                ['SBSO:runUALBSFocusedStudyOfficial:', ...
                 'RequiredDependencyUnavailable'], ...
                ['The recovered attempt records an unavailable required ', ...
                 'dependency; official execution remains stopped.']);
        end
    end
end

for planIndex = 1:height(plan)
    state = manifest.AttemptLedger.PersistenceState(planIndex);
    if state == "persisted"
        continue;
    end
    if state ~= "pending"
        error('SBSO:runUALBSFocusedStudyOfficial:NonResumableState', ...
            'The next canonical row is not pending or persisted.');
    end

    localRequireMatchingSource(manifest, localRequireCleanSource());
    plannedRun = plan(planIndex, :);
    manifest.AttemptLedger.PersistenceState(planIndex) = "running";
    manifest.AttemptLedger.StartedAtUTC(planIndex) = localUTCNow();
    manifest.StudyState = "running";
    manifest.UpdatedAtUTC = localUTCNow();
    [manifest, ~] = writeUALBSFocusedStudyAttempt(storeRoot, manifest);

    try
        attemptEvidence = runUALBSFocusedStudyAttempt( ...
            protocol, plannedRun);
        localRequireMatchingSource( ...
            manifest, localRequireCleanSource());
    catch ME
        manifest = localRecordUnexpectedError( ...
            manifest, planIndex, plannedRun, ME);
        try
            writeUALBSFocusedStudyAttempt(storeRoot, manifest);
        catch manifestME
            warning( ...
                'SBSO:runUALBSFocusedStudyOfficial:ManifestUpdateFailed', ...
                'Could not persist unexpected-error state: %s', ...
                manifestME.message);
        end
        rethrow(ME);
    end

    [manifest, ~] = writeUALBSFocusedStudyAttempt( ...
        storeRoot, manifest, planIndex, attemptEvidence);

    if manifest.AttemptLedger.ExperimentStatus(planIndex) == ...
            "dependency-unavailable"
        manifest.StudyState = "stopped-dependency";
        manifest.StopRunId = string(plannedRun.RunId);
        manifest.StopAttemptId = string(plannedRun.AttemptId);
        manifest.StopErrorIdentifier = ...
            manifest.AttemptLedger.ErrorIdentifier(planIndex);
        manifest.StopErrorMessage = ...
            manifest.AttemptLedger.ErrorMessage(planIndex);
        manifest.UpdatedAtUTC = localUTCNow();
        writeUALBSFocusedStudyAttempt(storeRoot, manifest);
        error( ...
            'SBSO:runUALBSFocusedStudyOfficial:RequiredDependencyUnavailable', ...
            ['The controlled dependency failure was persisted; the ', ...
             'official study stopped without continuing.']);
    end
end

manifest.StudyState = "completed";
manifest.CompletedAtUTC = localUTCNow();
manifest.UpdatedAtUTC = manifest.CompletedAtUTC;
[manifest, ~] = writeUALBSFocusedStudyAttempt(storeRoot, manifest); %#ok<ASGLU>
clear lockCleanup;
audit = auditUALBSFocusedStudyOfficialStore(storeRoot);
if ~audit.IsComplete
    error('SBSO:runUALBSFocusedStudyOfficial:FinalAuditFailure', ...
        'The official store did not satisfy completed-store integrity.');
end
end

function localRejectNewOfficialExecution()
error( ...
    'SBSO:runUALBSFocusedStudyOfficial:LegacySeedDerivationDisabled', ...
    ['New official v1 execution is disabled because the study used the ', ...
     'legacy seed derivation. Preserved evidence remains read-only.']);
end

function [storeRoot, isNewStore] = localPrepareRoot(storeRoot)
if isfolder(storeRoot)
    isNewStore = localDirectoryIsEmpty(storeRoot);
elseif isfile(storeRoot)
    error('SBSO:runUALBSFocusedStudyOfficial:InvalidOfficialRoot', ...
        'The canonical official root identifies a file.');
else
    [created, message] = mkdir(storeRoot);
    if ~created
        error('SBSO:runUALBSFocusedStudyOfficial:CreateRootFailed', ...
            'Could not create the canonical official root: %s', message);
    end
    isNewStore = true;
end
storeRoot = char(java.io.File(storeRoot).getCanonicalPath());
end

function empty = localDirectoryIsEmpty(pathString)
listing = dir(pathString);
names = string({listing.name});
empty = all(ismember(names, [".", ".."]));
end

function localInitializeDirectories(storeRoot)
attemptDirectory = fullfile(storeRoot, 'attempts');
stagingDirectory = fullfile(attemptDirectory, '.staging');
if ~isfolder(attemptDirectory)
    [created, message] = mkdir(attemptDirectory);
    if ~created
        error('SBSO:runUALBSFocusedStudyOfficial:CreateStoreFailed', ...
            'Could not create attempts directory: %s', message);
    end
end
if ~isfolder(stagingDirectory)
    [created, message] = mkdir(stagingDirectory);
    if ~created
        error('SBSO:runUALBSFocusedStudyOfficial:CreateStoreFailed', ...
            'Could not create staging directory: %s', message);
    end
end
end

function localAcquireLock(lockDirectory)
if isfolder(lockDirectory) || isfile(lockDirectory)
    error('SBSO:runUALBSFocusedStudyOfficial:LockPresent', ...
        'An active or stale official-study lock already exists.');
end
[created, message, messageId] = mkdir(lockDirectory);
if ~created || strlength(string(messageId)) > 0
    error('SBSO:runUALBSFocusedStudyOfficial:LockAcquisitionFailed', ...
        'Could not acquire official-study lock: %s', message);
end
end

function localReleaseLock(lockDirectory)
if isfolder(lockDirectory)
    rmdir(lockDirectory);
end
end

function manifest = localNewManifest( ...
        storeRoot, protocol, plan, readiness, source)
timestamp = localUTCNow();
manifest = struct();
manifest.PersistenceSchemaVersion = ...
    "sbso-ualbs-abs-focused-official-persistence-v1";
manifest.ProtocolId = string(protocol.ProtocolId);
manifest.ProtocolVersion = string(protocol.ProtocolVersion);
manifest.EvidenceSchemaVersion = string(protocol.SchemaVersion);
manifest.RepositoryCommit = source.RepositoryCommit;
manifest.RepositoryStatus = "clean";
manifest.ExecutionEnvironment = source.ExecutionEnvironment;
manifest.OfficialOutputRoot = string(storeRoot);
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
end

function ledger = localAttemptLedger(plan)
n = height(plan);
planIndex = (1:n)';
runId = plan.RunId;
pairId = plan.PairId;
attemptId = plan.AttemptId;
relativeEvidenceFile = "attempts/" + attemptId + ".mat";
persistenceState = repmat("pending", n, 1);
experimentStatus = strings(n, 1);
errorIdentifier = strings(n, 1);
errorMessage = strings(n, 1);
errorStack = repmat({struct([])}, n, 1);
startedAtUTC = strings(n, 1);
persistedAtUTC = strings(n, 1);
fileBytes = nan(n, 1);
fileSHA256 = strings(n, 1);

ledger = table( ...
    planIndex, runId, pairId, attemptId, relativeEvidenceFile, ...
    persistenceState, experimentStatus, errorIdentifier, errorMessage, ...
    errorStack, startedAtUTC, persistedAtUTC, fileBytes, fileSHA256, ...
    'VariableNames', { ...
        'PlanIndex', 'RunId', 'PairId', 'AttemptId', ...
        'RelativeEvidenceFile', 'PersistenceState', ...
        'ExperimentStatus', 'ErrorIdentifier', 'ErrorMessage', ...
        'ErrorStack', 'StartedAtUTC', 'PersistedAtUTC', ...
        'FileBytes', 'FileSHA256'});
end

function manifest = localApplyReconciliation(manifest, reconciliation)
for k = 1:height(reconciliation)
    planIndex = reconciliation.PlanIndex(k);
    if manifest.AttemptLedger.PersistenceState(planIndex) ~= "running"
        error('SBSO:runUALBSFocusedStudyOfficial:InvalidReconciliation', ...
            'Only running rows may be reconciled to persisted.');
    end
    manifest.AttemptLedger.PersistenceState(planIndex) = "persisted";
    manifest.AttemptLedger.ExperimentStatus(planIndex) = ...
        reconciliation.ExperimentStatus(k);
    manifest.AttemptLedger.ErrorIdentifier(planIndex) = ...
        reconciliation.ErrorIdentifier(k);
    manifest.AttemptLedger.ErrorMessage(planIndex) = ...
        reconciliation.ErrorMessage(k);
    manifest.AttemptLedger.PersistedAtUTC(planIndex) = ...
        reconciliation.PersistedAtUTC(k);
    manifest.AttemptLedger.FileBytes(planIndex) = ...
        reconciliation.FileBytes(k);
    manifest.AttemptLedger.FileSHA256(planIndex) = ...
        reconciliation.FileSHA256(k);
end
manifest.UpdatedAtUTC = localUTCNow();
end

function manifest = localRecordDependencyStop( ...
        manifest, planIndex, errorIdentifier, errorMessage)
manifest.StudyState = "stopped-dependency";
manifest.StopRunId = manifest.AttemptLedger.RunId(planIndex);
manifest.StopAttemptId = manifest.AttemptLedger.AttemptId(planIndex);
manifest.StopErrorIdentifier = errorIdentifier;
manifest.StopErrorMessage = errorMessage;
manifest.UpdatedAtUTC = localUTCNow();
end

function manifest = localRecordUnexpectedError( ...
        manifest, planIndex, plannedRun, exception)
if manifest.AttemptLedger.PersistenceState(planIndex) ~= "running"
    return;
end
manifest.AttemptLedger.PersistenceState(planIndex) = "unexpected-error";
manifest.AttemptLedger.ExperimentStatus(planIndex) = "";
manifest.AttemptLedger.ErrorIdentifier(planIndex) = ...
    string(exception.identifier);
manifest.AttemptLedger.ErrorMessage(planIndex) = string(exception.message);
manifest.AttemptLedger.ErrorStack{planIndex} = exception.stack;
manifest.StudyState = "stopped-unexpected-error";
manifest.StopRunId = string(plannedRun.RunId);
manifest.StopAttemptId = string(plannedRun.AttemptId);
manifest.StopErrorIdentifier = string(exception.identifier);
manifest.StopErrorMessage = string(exception.message);
manifest.UpdatedAtUTC = localUTCNow();
end

function source = localRequireCleanSource()
repoRoot = localRepoRoot();
commitCommand = sprintf( ...
    'git -C "%s" rev-parse --verify HEAD', repoRoot);
[commitStatus, commitOutput] = system(commitCommand);
commit = lower(string(strtrim(commitOutput)));
if commitStatus ~= 0 || ...
        isempty(regexp(commit, '^[0-9a-f]{40}$', 'once'))
    error('SBSO:runUALBSFocusedStudyOfficial:GitUnavailable', ...
        'A full 40-character Git commit is required.');
end

statusCommand = sprintf( ...
    'git -C "%s" status --porcelain --untracked-files=all', repoRoot);
[statusCode, statusOutput] = system(statusCommand);
if statusCode ~= 0 || strlength(string(strtrim(statusOutput))) > 0
    error('SBSO:runUALBSFocusedStudyOfficial:DirtySourceTree', ...
        'Official execution requires a clean source tree.');
end

source = struct();
source.RepositoryCommit = commit;
source.ExecutionEnvironment = localExecutionEnvironment();
end

function localRequireMatchingSource(manifest, source)
if source.RepositoryCommit ~= manifest.RepositoryCommit || ...
        ~isequaln(source.ExecutionEnvironment, ...
            manifest.ExecutionEnvironment)
    error('SBSO:runUALBSFocusedStudyOfficial:ProvenanceChanged', ...
        'Repository or execution environment changed during the study.');
end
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
if ~environment.StudentTPathAvailable || ~environment.JavaAvailable
    error('SBSO:runUALBSFocusedStudyOfficial:RequiredDependencyUnavailable', ...
        'Official execution requires the frozen Student-t path and JVM.');
end
end

function value = localUTCNow()
value = string(datetime('now', 'TimeZone', 'UTC', ...
    'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSSXXX'));
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
focusedDirectory = fileparts(thisFile);
examplesDirectory = fileparts(focusedDirectory);
repoRoot = fileparts(examplesDirectory);
end
