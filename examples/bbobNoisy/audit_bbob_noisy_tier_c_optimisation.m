function audit = audit_bbob_noisy_tier_c_optimisation( ...
        evidenceDirectory, varargin)
%AUDIT_BBOB_NOISY_TIER_C_OPTIMISATION Audit persisted run completeness.
%   AUDIT = AUDIT_BBOB_NOISY_TIER_C_OPTIMISATION(EVIDENCEDIRECTORY)
%   verifies manifest identity, result-file identity, RNG provenance, and
%   optimisation accounting without invoking a solver or simulator.
%
%   'RequireComplete' defaults to true. Set it to false when auditing a
%   deliberately partial readiness directory.

options = localOptions(varargin{:});
evidenceDirectory = localExistingDirectory(evidenceDirectory);
manifestPath = fullfile(evidenceDirectory, 'optimisation-manifest.mat');
if ~isfile(manifestPath)
    error('SBSO:BBOBNoisyTierC:MissingManifest', ...
        'The optimisation manifest is missing.');
end
stored = load(manifestPath, 'optimisationManifest');
if ~isfield(stored, 'optimisationManifest')
    error('SBSO:BBOBNoisyTierC:CorruptManifest', ...
        'The optimisation manifest payload is missing.');
end
manifest = stored.optimisationManifest;
localValidateManifest(manifest);

runDirectory = fullfile(evidenceDirectory, 'runs');
if ~isfolder(runDirectory)
    error('SBSO:BBOBNoisyTierC:MissingRunDirectory', ...
        'The optimisation run directory is missing.');
end
entries = dir(runDirectory);
entries = entries(~[entries.isdir]);
fileNames = string({entries.name}).';
expectedFileNames = manifest.Runs.RunId + ".mat";
unknown = setdiff(fileNames, expectedFileNames, 'stable');
if ~isempty(unknown)
    error('SBSO:BBOBNoisyTierC:UnknownResultFile', ...
        'The run directory contains unknown files: %s.', ...
        strjoin(unknown, ', '));
end

runCount = height(manifest.Runs);
Status = repmat("missing", runCount, 1);
ConsumedOptimisationReplications = nan(runCount, 1);
ResidualOptimisationReplications = nan(runCount, 1);
FailureIdentifier = strings(runCount, 1);
ResultPath = strings(runCount, 1);
for rowIndex = 1:runCount
    expectedRow = manifest.Runs(rowIndex, :);
    runPath = fullfile(runDirectory, ...
        char(expectedRow.RunId + ".mat"));
    ResultPath(rowIndex) = string(runPath);
    if ~isfile(runPath)
        continue;
    end
    record = localLoadAndValidateRun(runPath, expectedRow);
    Status(rowIndex) = record.Status;
    ConsumedOptimisationReplications(rowIndex) = ...
        record.ConsumedOptimisationReplications;
    ResidualOptimisationReplications(rowIndex) = ...
        record.ResidualOptimisationReplications;
    FailureIdentifier(rowIndex) = record.FailureIdentifier;
end

RunOrdinal = manifest.Runs.RunOrdinal;
RunId = manifest.Runs.RunId;
FunctionId = manifest.Runs.FunctionId;
Dimension = manifest.Runs.Dimension;
InstanceId = manifest.Runs.InstanceId;
MacroreplicationIndex = manifest.Runs.MacroreplicationIndex;
SolverName = manifest.Runs.SolverName;
RunStatus = table(RunOrdinal, RunId, FunctionId, Dimension, InstanceId, ...
    MacroreplicationIndex, SolverName, Status, ...
    ConsumedOptimisationReplications, ...
    ResidualOptimisationReplications, FailureIdentifier, ResultPath);

if options.RequireComplete && any(Status == "missing")
    error('SBSO:BBOBNoisyTierC:IncompleteEvidence', ...
        'The optimisation evidence is missing %.0f expected run files.', ...
        sum(Status == "missing"));
end

audit = struct();
audit.SchemaVersion = "1";
audit.StudyId = manifest.StudyId;
audit.ProtocolId = manifest.ProtocolId;
audit.ManifestId = manifest.ManifestId;
audit.SourceCommit = manifest.SourceCommit;
audit.ExpectedRunCount = runCount;
audit.ResultFileCount = numel(fileNames);
audit.CompletedRunCount = sum(Status == "completed");
audit.FailedRunCount = sum(Status == "failed");
audit.MissingRunCount = sum(Status == "missing");
audit.AllRowsHaveStatus = all(Status ~= "missing");
audit.AllRunsCompleted = all(Status == "completed");
audit.RNGPreflightPassed = manifest.RNGPreflight.Passed;
audit.RunStatus = RunStatus;
audit.ObjectiveValuesReadForIntegrityValidation = true;
audit.ObjectiveQualityUsedForScientificJudgement = false;
audit.ValidationPerformed = false;
end

function localValidateManifest(manifest)
required = { ...
    'SchemaVersion', 'StudyId', 'StudyVersion', 'ProtocolId', ...
    'SourceCommit', 'ManifestId', 'RunCount', ...
    'TotalOptimisationReplications', 'Runs', 'RNGBlockManifest', ...
    'RNGPreflight', 'RoleRegistry'};
if ~(isstruct(manifest) && isscalar(manifest) && ...
        all(isfield(manifest, required))) || ...
        manifest.SchemaVersion ~= "1" || ...
        ~istable(manifest.Runs) || ...
        manifest.RunCount ~= height(manifest.Runs) || ...
        numel(unique(manifest.Runs.RunId)) ~= height(manifest.Runs) || ...
        numel(unique(manifest.Runs.RunOrdinal)) ~= height(manifest.Runs) || ...
        any(manifest.Runs.ManifestId ~= manifest.ManifestId) || ...
        any(manifest.Runs.SourceCommit ~= manifest.SourceCommit) || ...
        any(manifest.Runs.ProtocolId ~= manifest.ProtocolId)
    error('SBSO:BBOBNoisyTierC:CorruptManifest', ...
        'The stored optimisation manifest is internally inconsistent.');
end
preflight = sbso.rng.preflightFiniteStudyRNGBlocks( ...
    manifest.RNGBlockManifest, manifest.RoleRegistry);
if ~isequaln(preflight, manifest.RNGPreflight) || ~preflight.Passed
    error('SBSO:BBOBNoisyTierC:CorruptManifest', ...
        'The stored optimisation RNG preflight is stale or invalid.');
end
if manifest.StudyId == "bbob-noisy-tier-c"
    expected = bbobNoisyTierCOptimisationManifest(manifest.SourceCommit);
    if ~isequaln(manifest, expected)
        error('SBSO:BBOBNoisyTierC:CorruptManifest', ...
            'The official optimisation manifest is not canonical.');
    end
elseif manifest.StudyId ~= "bbob-noisy-tier-c-readiness"
    error('SBSO:BBOBNoisyTierC:CorruptManifest', ...
        'The manifest has an unsupported study identity.');
end
end

function record = localLoadAndValidateRun(pathValue, row)
stored = load(pathValue, 'tierCRunRecord');
if ~isfield(stored, 'tierCRunRecord')
    error('SBSO:BBOBNoisyTierC:StoredRunMismatch', ...
        'The stored run payload is missing: %s', pathValue);
end
record = validate_bbob_noisy_tier_c_run_record( ...
    stored.tierCRunRecord, row);
end

function options = localOptions(varargin)
options = struct('RequireComplete', true);
if mod(numel(varargin), 2) ~= 0
    error('SBSO:BBOBNoisyTierC:InvalidNameValuePairs', ...
        'Options must be supplied as name-value pairs.');
end
for index = 1:2:numel(varargin)
    name = lower(strtrim(string(varargin{index})));
    value = varargin{index + 1};
    switch name
        case "requirecomplete"
            if ~(islogical(value) && isscalar(value))
                error('SBSO:BBOBNoisyTierC:InvalidRequireComplete', ...
                    'RequireComplete must be a logical scalar.');
            end
            options.RequireComplete = value;
        otherwise
            error('SBSO:BBOBNoisyTierC:UnknownOption', ...
                'Unknown option: %s.', name);
    end
end
end

function value = localExistingDirectory(value)
if isstring(value) && isscalar(value)
    value = char(value);
end
if ~(ischar(value) && isfolder(value))
    error('SBSO:BBOBNoisyTierC:InvalidEvidenceDirectory', ...
        'evidenceDirectory must identify an existing directory.');
end
value = char(java.io.File(value).getCanonicalPath());
end
