function recommendations = ...
        extract_bbob_noisy_tier_c_recommendations( ...
        evidenceDirectory, varargin)
%EXTRACT_BBOB_NOISY_TIER_C_RECOMMENDATIONS Read frozen checkpoints.
%   RECOMMENDATIONS = EXTRACT_BBOB_NOISY_TIER_C_RECOMMENDATIONS(DIR)
%   returns one row per completed RunId and checkpoint. The extraction is
%   read-only and performs no optimisation, simulation, or validation.
%
%   'RequireComplete' defaults to true. Set it to false for deliberately
%   partial readiness evidence.
%
%   'VerificationMode' defaults to 'full-audit'. Use 'frozen-ledger' with
%   'OptimisationLedgerSHA256' to extract the official study after its
%   manifest and evidence ledger have been frozen independently.
%
%   'OutputDirectory' optionally saves the final recommendation table.
%   'Resume' defaults to false. When true, one compact checkpoint is
%   overwritten in OutputDirectory. 'CheckpointEvery' defaults to 100.

options = localOptions(varargin{:});
if options.VerificationMode == "full-audit"
    [runPaths, metadata] = localFullAuditPlan( ...
        evidenceDirectory, options.RequireComplete);
    canonicalRows = table();
else
    [runPaths, metadata, canonicalRows] = localFrozenLedgerRecords( ...
        evidenceDirectory, options.OptimisationLedgerSHA256);
end

recommendations = localStreamRecommendations( ...
    runPaths, metadata, canonicalRows, options);
if options.VerificationMode == "frozen-ledger"
    localValidateOfficialRecommendations(recommendations, canonicalRows);
end
localFinalizeRecommendations(recommendations, options);
end

function [runPaths, metadata] = localFullAuditPlan( ...
        evidenceDirectory, requireComplete)
audit = audit_bbob_noisy_tier_c_optimisation( ...
    evidenceDirectory, 'RequireComplete', requireComplete);
completed = audit.RunStatus(audit.RunStatus.Status == "completed", :);
runPaths = completed.ResultPath;
metadata = struct( ...
    'StudyId', audit.StudyId, ...
    'ProtocolId', audit.ProtocolId, ...
    'ManifestId', audit.ManifestId, ...
    'SourceCommit', audit.SourceCommit, ...
    'RunIds', completed.RunId);
end

function [runPaths, metadata, canonicalRows] = ...
        localFrozenLedgerRecords(evidenceDirectory, ledgerSHA256)
officialSourceCommit = ...
    "43dc6c36856fe513ae0460b6f9bff734f82d42cb";
officialLedgerSHA256 = ...
    "A714B659B51838B33B635E468ABB9222CCE5EAD9382BD1FD86ADBAEFD7900CB8";
if ledgerSHA256 ~= officialLedgerSHA256
    error('SBSO:BBOBNoisyTierC:InvalidFrozenLedgerSHA256', ...
        'The supplied ledger SHA-256 is not the frozen optimisation-evidence binding.');
end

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
if ~(isstruct(manifest) && isscalar(manifest) && ...
        isfield(manifest, 'StudyId') && ...
        isfield(manifest, 'SourceCommit')) || ...
        manifest.StudyId ~= "bbob-noisy-tier-c" || ...
        manifest.SourceCommit ~= officialSourceCommit
    error('SBSO:BBOBNoisyTierC:FrozenManifestMismatch', ...
        'Frozen-ledger extraction requires the official source identity.');
end
canonicalManifest = bbobNoisyTierCOptimisationManifest( ...
    officialSourceCommit);
if ~isequaln(manifest, canonicalManifest)
    error('SBSO:BBOBNoisyTierC:FrozenManifestMismatch', ...
        'The stored optimisation manifest is not the canonical manifest.');
end
canonicalRows = canonicalManifest.Runs;

ledgerPath = fullfile(evidenceDirectory, ...
    'D2.14_FINAL_optimisation_evidence_ledger.csv');
ledgerHashPath = fullfile(evidenceDirectory, ...
    'D2.14_FINAL_optimisation_evidence_ledger.sha256.txt');
if ~isfile(ledgerPath) || ~isfile(ledgerHashPath)
    error('SBSO:BBOBNoisyTierC:MissingFrozenLedger', ...
        'The frozen optimisation evidence ledger files are missing.');
end
ledger = localReadFrozenLedger(ledgerPath, canonicalRows);

runDirectory = fullfile(evidenceDirectory, 'runs');
if ~isfolder(runDirectory)
    error('SBSO:BBOBNoisyTierC:MissingRunDirectory', ...
        'The optimisation run directory is missing.');
end
temporaryFiles = dir(fullfile(evidenceDirectory, '**', 'tp*.mat'));
temporaryFiles = temporaryFiles(~[temporaryFiles.isdir]);
if ~isempty(temporaryFiles)
    error('SBSO:BBOBNoisyTierC:TemporaryResultFile', ...
        'The frozen evidence contains temporary MAT files.');
end

runCount = height(canonicalRows);
runPaths = strings(runCount, 1);
for runIndex = 1:runCount
    runPaths(runIndex) = string(fullfile( ...
        runDirectory, char(canonicalRows.RunId(runIndex) + ".mat")));
end
runEntries = dir(fullfile(runDirectory, '**', '*'));
runEntries = runEntries(~[runEntries.isdir]);
actualRunPaths = string(fullfile( ...
    {runEntries.folder}, {runEntries.name})).';
unknownRunPaths = setdiff(actualRunPaths, runPaths, 'stable');
if ~isempty(unknownRunPaths)
    error('SBSO:BBOBNoisyTierC:UnknownResultFile', ...
        'The run directory contains unknown files: %s.', ...
        strjoin(unknownRunPaths, ', '));
end

missing = false(runCount, 1);
for runIndex = 1:runCount
    if ~isfile(runPaths(runIndex))
        missing(runIndex) = true;
    end
end
if any(missing)
    existingIndices = find(~missing);
    for existingIndex = existingIndices.'
        record = localLoadRecord(runPaths(existingIndex));
        localValidateFrozenRecord( ...
            record, canonicalRows(existingIndex, :));
        clear record;
    end
    error('SBSO:BBOBNoisyTierC:IncompleteFrozenEvidence', ...
        'The frozen evidence is missing %.0f canonical run files.', ...
        sum(missing));
end

actualLedgerSHA256 = localFileSHA256(ledgerPath);
if actualLedgerSHA256 ~= ledgerSHA256
    error('SBSO:BBOBNoisyTierC:FrozenLedgerMismatch', ...
        'The frozen ledger CSV differs from its supplied SHA-256.');
end
localValidateLedgerHashFile(ledgerHashPath, ledgerSHA256);
localValidateLedgerLengths(ledger, manifestPath, runPaths, canonicalRows);

metadata = struct( ...
    'StudyId', canonicalManifest.StudyId, ...
    'ProtocolId', canonicalManifest.ProtocolId, ...
    'ManifestId', canonicalManifest.ManifestId, ...
    'SourceCommit', canonicalManifest.SourceCommit, ...
    'RunIds', canonicalRows.RunId);
end

function localValidateFrozenRecord(record, row)
identityFields = [ ...
    "SchemaVersion", "StudyId", "ProtocolId", "ManifestId", ...
    "SourceCommit", "RunOrdinal", "RunId", "FunctionId", ...
    "Dimension", "InstanceId", "MacroreplicationIndex", ...
    "SolverName"];
requiredFields = [identityFields, "Status", ...
    "CheckpointRecommendations", "SolverControlRNGProvenance", ...
    "SimulationRNGProvenance"];
if ~(isstruct(record) && isscalar(record) && ...
        all(isfield(record, cellstr(requiredFields))))
    error('SBSO:BBOBNoisyTierC:FrozenRunMismatch', ...
        'A frozen run record lacks required identity fields.');
end
for fieldIndex = 1:numel(identityFields)
    fieldName = identityFields(fieldIndex);
    if ~isequaln(record.(fieldName), row.(fieldName))
        error('SBSO:BBOBNoisyTierC:FrozenRunMismatch', ...
            'A frozen run record does not match its canonical row.');
    end
end
if record.Status ~= "completed"
    error('SBSO:BBOBNoisyTierC:FrozenRunMismatch', ...
        'Every frozen run record must have completed status.');
end

checkpoints = record.CheckpointRecommendations;
checkpointFields = [ ...
    "CheckpointFraction", "CheckpointReplications", ...
    "RecommendationX", "RecommendationXKey", ...
    "RecommendationEvaluated", "ObjectiveEstimate", ...
    "ObjectiveHalfWidth", "RecommendationCriterion", ...
    "RecommendationCriterionValue", ...
    "RecommendationEvaluationIndex", ...
    "RecommendationOptimisationReplicationsUsed"];
if ~istable(checkpoints) || height(checkpoints) ~= 3 || ...
        ~all(ismember(checkpointFields, ...
            string(checkpoints.Properties.VariableNames))) || ...
        ~isequal(checkpoints.CheckpointFraction, [0.25; 0.50; 1.00])
    error('SBSO:BBOBNoisyTierC:FrozenRunMismatch', ...
        'A frozen run record has invalid checkpoint evidence.');
end
if ~(isstruct(record.SolverControlRNGProvenance) && ...
        isfield(record.SolverControlRNGProvenance, 'Seed') && ...
        isstruct(record.SimulationRNGProvenance) && ...
        isfield(record.SimulationRNGProvenance, 'BlockId'))
    error('SBSO:BBOBNoisyTierC:FrozenRunMismatch', ...
        'A frozen run record lacks compact RNG provenance.');
end
end

function ledger = localReadFrozenLedger(ledgerPath, rows)
try
    importOptions = detectImportOptions(ledgerPath, ...
        'TextType', 'string', 'VariableNamingRule', 'preserve');
    ledger = readtable(ledgerPath, importOptions);
catch exception
    error('SBSO:BBOBNoisyTierC:FrozenLedgerMismatch', ...
        'The frozen ledger CSV cannot be parsed: %s', exception.message);
end
requiredVariables = ["RelativePath", "LengthBytes", "SHA256"];
if height(ledger) ~= 2881 || ...
        ~isequal(string(ledger.Properties.VariableNames), ...
            requiredVariables)
    error('SBSO:BBOBNoisyTierC:FrozenLedgerMismatch', ...
        'The frozen ledger must contain exactly 2881 canonical rows.');
end

relativePaths = replace(string(ledger.RelativePath), "\", "/");
storedLengthBytes = ledger.LengthBytes;
if ~isnumeric(storedLengthBytes)
    storedLengthBytes = str2double(string(storedLengthBytes));
end
storedSHA256 = upper(string(ledger.SHA256));
expectedRelativePaths = [ ...
    "optimisation-manifest.mat"; ...
    "runs/" + rows.RunId + ".mat"];
relativePaths = sort(relativePaths);
expectedRelativePaths = sort(expectedRelativePaths);
validStoredHashes = arrayfun(@(value) ~isempty(regexp(char(value), ...
    '^[0-9A-F]{64}$', 'once')), storedSHA256);
if numel(unique(relativePaths)) ~= 2881 || ...
        ~isequal(relativePaths, expectedRelativePaths) || ...
        any(~isfinite(storedLengthBytes)) || ...
        any(storedLengthBytes < 0 | ...
            storedLengthBytes ~= fix(storedLengthBytes)) || ...
        any(~validStoredHashes)
    error('SBSO:BBOBNoisyTierC:FrozenLedgerMismatch', ...
        'Frozen ledger paths, byte lengths, or hashes are invalid.');
end
ledger.RelativePath = replace(string(ledger.RelativePath), "\", "/");
ledger.LengthBytes = storedLengthBytes;
ledger.SHA256 = storedSHA256;
end

function localValidateLedgerLengths(ledger, manifestPath, runPaths, rows)
expectedRelativePaths = [ ...
    "optimisation-manifest.mat"; ...
    "runs/" + rows.RunId + ".mat"];
expectedPaths = [string(manifestPath); runPaths];
expectedLengthBytes = zeros(numel(expectedPaths), 1);
for fileIndex = 1:numel(expectedPaths)
    listing = dir(expectedPaths(fileIndex));
    if numel(listing) ~= 1 || listing.isdir
        error('SBSO:BBOBNoisyTierC:FrozenLedgerMismatch', ...
            'A ledger-bound evidence file is unavailable.');
    end
    expectedLengthBytes(fileIndex) = listing.bytes;
end

[relativePaths, order] = sort(ledger.RelativePath);
storedLengthBytes = ledger.LengthBytes(order);
[expectedRelativePaths, expectedOrder] = sort(expectedRelativePaths);
expectedLengthBytes = expectedLengthBytes(expectedOrder);
if ~isequal(relativePaths, expectedRelativePaths) || ...
        ~isequal(storedLengthBytes, expectedLengthBytes)
    error('SBSO:BBOBNoisyTierC:FrozenLedgerMismatch', ...
        'Frozen ledger paths or byte lengths differ from the evidence.');
end
end

function localValidateLedgerHashFile(pathValue, expectedSHA256)
content = fileread(pathValue);
tokens = regexp(content, ...
    '(?i)(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])', 'match');
if numel(tokens) ~= 1 || upper(string(tokens{1})) ~= expectedSHA256
    error('SBSO:BBOBNoisyTierC:FrozenLedgerMismatch', ...
        'The frozen ledger SHA-256 text file is inconsistent.');
end
end

function recommendations = localStreamRecommendations( ...
        runPaths, metadata, canonicalRows, options)
runCount = numel(runPaths);
rowCount = 3 * runCount;
outputDirectory = localPrepareOutputDirectory(options.OutputDirectory);
checkpointPath = localCheckpointPath(outputDirectory);
if options.Resume && isfile(checkpointPath)
    [state, nextRunIndex] = localLoadCheckpoint( ...
        checkpointPath, metadata, options, rowCount);
else
    state = localEmptyState(rowCount, metadata);
    nextRunIndex = 1;
end

for runIndex = nextRunIndex:runCount
    record = localLoadRecord(runPaths(runIndex));
    if options.VerificationMode == "frozen-ledger"
        localValidateFrozenRecord(record, canonicalRows(runIndex, :));
    end
    state = localStoreRecord(state, runIndex, record);
    clear record;

    isBoundary = mod(runIndex, options.CheckpointEvery) == 0;
    isComplete = runIndex == runCount;
    if options.Resume && (isBoundary || isComplete)
        localSaveCheckpoint(checkpointPath, state, runIndex + 1, ...
            metadata, options);
    end
    if outputDirectory ~= "" && isBoundary && ~isComplete
        fprintf('Extracted %d/%d canonical runs.\n', ...
            runIndex, runCount);
    end
end

recommendations = localStateTable(state);
end

function state = localEmptyState(rowCount, metadata)
state = struct();
state.SchemaVersion = repmat("1", rowCount, 1);
state.StudyId = repmat(metadata.StudyId, rowCount, 1);
state.ProtocolId = repmat(metadata.ProtocolId, rowCount, 1);
state.ManifestId = repmat(metadata.ManifestId, rowCount, 1);
state.SourceCommit = repmat(metadata.SourceCommit, rowCount, 1);
state.RunOrdinal = zeros(rowCount, 1);
state.RunId = strings(rowCount, 1);
state.FunctionId = zeros(rowCount, 1);
state.Dimension = zeros(rowCount, 1);
state.InstanceId = zeros(rowCount, 1);
state.MacroreplicationIndex = zeros(rowCount, 1);
state.SolverName = strings(rowCount, 1);
state.CheckpointFraction = zeros(rowCount, 1);
state.CheckpointReplications = zeros(rowCount, 1);
state.RecommendationX = cell(rowCount, 1);
state.RecommendationXKey = strings(rowCount, 1);
state.RecommendationEvaluated = false(rowCount, 1);
state.ObjectiveEstimate = nan(rowCount, 1);
state.ObjectiveHalfWidth = nan(rowCount, 1);
state.RecommendationCriterion = strings(rowCount, 1);
state.RecommendationCriterionValue = nan(rowCount, 1);
state.RecommendationEvaluationIndex = nan(rowCount, 1);
state.RecommendationOptimisationReplicationsUsed = zeros(rowCount, 1);
state.SolverControlSeed = zeros(rowCount, 1);
state.SimulationRNGBlockId = strings(rowCount, 1);
end

function state = localStoreRecord(state, runIndex, record)
rows = (3 * runIndex - 2):(3 * runIndex);
    checkpoints = record.CheckpointRecommendations;
state.RunOrdinal(rows) = record.RunOrdinal;
state.RunId(rows) = record.RunId;
state.FunctionId(rows) = record.FunctionId;
state.Dimension(rows) = record.Dimension;
state.InstanceId(rows) = record.InstanceId;
state.MacroreplicationIndex(rows) = record.MacroreplicationIndex;
state.SolverName(rows) = record.SolverName;
state.CheckpointFraction(rows) = checkpoints.CheckpointFraction;
state.CheckpointReplications(rows) = checkpoints.CheckpointReplications;
state.RecommendationX(rows) = checkpoints.RecommendationX;
state.RecommendationXKey(rows) = checkpoints.RecommendationXKey;
state.RecommendationEvaluated(rows) = ...
        checkpoints.RecommendationEvaluated;
state.ObjectiveEstimate(rows) = checkpoints.ObjectiveEstimate;
state.ObjectiveHalfWidth(rows) = checkpoints.ObjectiveHalfWidth;
state.RecommendationCriterion(rows) = ...
        checkpoints.RecommendationCriterion;
state.RecommendationCriterionValue(rows) = ...
        checkpoints.RecommendationCriterionValue;
state.RecommendationEvaluationIndex(rows) = ...
        checkpoints.RecommendationEvaluationIndex;
state.RecommendationOptimisationReplicationsUsed(rows) = ...
        checkpoints.RecommendationOptimisationReplicationsUsed;
state.SolverControlSeed(rows) = ...
        record.SolverControlRNGProvenance.Seed;
state.SimulationRNGBlockId(rows) = ...
        record.SimulationRNGProvenance.BlockId;
end

function recommendations = localStateTable(state)
SchemaVersion = state.SchemaVersion;
StudyId = state.StudyId;
ProtocolId = state.ProtocolId;
ManifestId = state.ManifestId;
SourceCommit = state.SourceCommit;
RunOrdinal = state.RunOrdinal;
RunId = state.RunId;
FunctionId = state.FunctionId;
Dimension = state.Dimension;
InstanceId = state.InstanceId;
MacroreplicationIndex = state.MacroreplicationIndex;
SolverName = state.SolverName;
CheckpointFraction = state.CheckpointFraction;
CheckpointReplications = state.CheckpointReplications;
RecommendationX = state.RecommendationX;
RecommendationXKey = state.RecommendationXKey;
RecommendationEvaluated = state.RecommendationEvaluated;
ObjectiveEstimate = state.ObjectiveEstimate;
ObjectiveHalfWidth = state.ObjectiveHalfWidth;
RecommendationCriterion = state.RecommendationCriterion;
RecommendationCriterionValue = state.RecommendationCriterionValue;
RecommendationEvaluationIndex = state.RecommendationEvaluationIndex;
RecommendationOptimisationReplicationsUsed = ...
    state.RecommendationOptimisationReplicationsUsed;
SolverControlSeed = state.SolverControlSeed;
SimulationRNGBlockId = state.SimulationRNGBlockId;
recommendations = table( ...
    SchemaVersion, StudyId, ProtocolId, ManifestId, SourceCommit, ...
    RunOrdinal, RunId, FunctionId, Dimension, InstanceId, ...
    MacroreplicationIndex, SolverName, CheckpointFraction, ...
    CheckpointReplications, RecommendationX, RecommendationXKey, ...
    RecommendationEvaluated, ObjectiveEstimate, ObjectiveHalfWidth, ...
    RecommendationCriterion, RecommendationCriterionValue, ...
    RecommendationEvaluationIndex, ...
    RecommendationOptimisationReplicationsUsed, SolverControlSeed, ...
    SimulationRNGBlockId);
end

function localSaveCheckpoint(pathValue, state, nextRunIndex, ...
        metadata, options)
extractionCheckpoint = struct();
extractionCheckpoint.SchemaVersion = "1";
extractionCheckpoint.VerificationMode = options.VerificationMode;
extractionCheckpoint.SourceCommit = metadata.SourceCommit;
extractionCheckpoint.ProtocolId = metadata.ProtocolId;
extractionCheckpoint.ManifestId = metadata.ManifestId;
extractionCheckpoint.OptimisationLedgerSHA256 = ...
    options.OptimisationLedgerSHA256;
extractionCheckpoint.CanonicalRunIds = metadata.RunIds;
extractionCheckpoint.CheckpointEvery = options.CheckpointEvery;
extractionCheckpoint.NextRunIndex = nextRunIndex;
extractionCheckpoint.State = state;
save(char(pathValue), 'extractionCheckpoint', '-v7.3');
end

function [state, nextRunIndex] = localLoadCheckpoint( ...
        pathValue, metadata, options, rowCount)
stored = load(pathValue, 'extractionCheckpoint');
if ~isfield(stored, 'extractionCheckpoint')
    error('SBSO:BBOBNoisyTierC:InvalidExtractionCheckpoint', ...
        'The extraction checkpoint payload is missing.');
end
checkpoint = stored.extractionCheckpoint;
required = { ...
    'SchemaVersion', 'VerificationMode', 'SourceCommit', ...
    'ProtocolId', 'ManifestId', 'OptimisationLedgerSHA256', ...
    'CanonicalRunIds', 'CheckpointEvery', 'NextRunIndex', 'State'};
runCount = numel(metadata.RunIds);
if ~(isstruct(checkpoint) && isscalar(checkpoint) && ...
        all(isfield(checkpoint, required))) || ...
        checkpoint.SchemaVersion ~= "1" || ...
        checkpoint.VerificationMode ~= options.VerificationMode || ...
        checkpoint.SourceCommit ~= metadata.SourceCommit || ...
        checkpoint.ProtocolId ~= metadata.ProtocolId || ...
        checkpoint.ManifestId ~= metadata.ManifestId || ...
        checkpoint.OptimisationLedgerSHA256 ~= ...
            options.OptimisationLedgerSHA256 || ...
        ~isequal(checkpoint.CanonicalRunIds, metadata.RunIds) || ...
        checkpoint.CheckpointEvery ~= options.CheckpointEvery || ...
        ~isscalar(checkpoint.NextRunIndex) || ...
        checkpoint.NextRunIndex < 1 || ...
        checkpoint.NextRunIndex > runCount + 1 || ...
        checkpoint.NextRunIndex ~= fix(checkpoint.NextRunIndex)
    error('SBSO:BBOBNoisyTierC:InvalidExtractionCheckpoint', ...
        'The extraction checkpoint does not match the current evidence.');
end
localValidateCheckpointState( ...
    checkpoint.State, rowCount, checkpoint.NextRunIndex, ...
    metadata.RunIds, metadata);
state = checkpoint.State;
nextRunIndex = checkpoint.NextRunIndex;
end

function localValidateCheckpointState(state, rowCount, ...
        nextRunIndex, runIds, metadata)
expected = localEmptyState(rowCount, metadata);
expectedFields = sort(string(fieldnames(expected)));
if ~(isstruct(state) && isscalar(state)) || ...
        ~isequal(sort(string(fieldnames(state))), expectedFields)
    error('SBSO:BBOBNoisyTierC:InvalidExtractionCheckpoint', ...
        'The compact extraction state has invalid fields.');
end
for fieldIndex = 1:numel(expectedFields)
    if size(state.(expectedFields(fieldIndex)), 1) ~= rowCount
        error('SBSO:BBOBNoisyTierC:InvalidExtractionCheckpoint', ...
            'The compact extraction state has invalid dimensions.');
    end
end
completedRunCount = nextRunIndex - 1;
completedRows = 3 * completedRunCount;
if completedRows > 0
    expectedRunIds = repelem(runIds(1:completedRunCount), 3);
    expectedCheckpoints = repmat( ...
        [0.25; 0.50; 1.00], completedRunCount, 1);
    if ~isequal(state.RunId(1:completedRows), expectedRunIds) || ...
            ~isequal(state.CheckpointFraction(1:completedRows), ...
                expectedCheckpoints)
        error('SBSO:BBOBNoisyTierC:InvalidExtractionCheckpoint', ...
            'The compact extraction state has invalid canonical ordering.');
    end
end
end

function localFinalizeRecommendations(recommendations, options)
outputDirectory = localPrepareOutputDirectory(options.OutputDirectory);
if outputDirectory == ""
    return;
end
finalPath = fullfile(outputDirectory, ...
    'bbob-noisy-tier-c-recommendations.mat');
save(char(finalPath), 'recommendations', '-v7.3');
checkpointPath = localCheckpointPath(outputDirectory);
if isfile(checkpointPath)
    delete(checkpointPath);
end
fprintf('Extracted %d/%d canonical runs.\n', ...
    height(recommendations) / 3, height(recommendations) / 3);
end

function outputDirectory = localPrepareOutputDirectory(value)
if value == ""
    outputDirectory = "";
    return;
end
if ~isfolder(value)
    [created, message] = mkdir(value);
    if ~created
        error('SBSO:BBOBNoisyTierC:OutputDirectoryCreationFailed', ...
            'Could not create OutputDirectory: %s', message);
    end
end
outputDirectory = string(char(java.io.File(char(value)).getCanonicalPath()));
end

function pathValue = localCheckpointPath(outputDirectory)
if outputDirectory == ""
    pathValue = "";
else
    pathValue = string(fullfile(outputDirectory, ...
        'bbob-noisy-tier-c-recommendations.checkpoint.mat'));
end
end

function localValidateOfficialRecommendations(recommendations, rows)
expectedRunOrdinals = repelem(rows.RunOrdinal, 3);
expectedRunIds = repelem(rows.RunId, 3);
expectedCheckpoints = repmat([0.25; 0.50; 1.00], height(rows), 1);
if height(recommendations) ~= 8640 || ...
        ~isequal(recommendations.RunOrdinal, expectedRunOrdinals) || ...
        ~isequal(recommendations.RunId, expectedRunIds) || ...
        ~isequal(recommendations.CheckpointFraction, expectedCheckpoints)
    error('SBSO:BBOBNoisyTierC:FrozenRecommendationMismatch', ...
        'Frozen extraction did not produce the canonical checkpoints.');
end
end

function record = localLoadRecord(pathValue)
stored = load(pathValue, 'tierCRunRecord');
if ~isfield(stored, 'tierCRunRecord')
    error('SBSO:BBOBNoisyTierC:FrozenRunMismatch', ...
        'A run evidence file lacks tierCRunRecord.');
end
record = stored.tierCRunRecord;
end

function sha256 = localFileSHA256(pathValue)
fid = fopen(pathValue, 'rb');
if fid < 0
    error('SBSO:BBOBNoisyTierC:FrozenLedgerMismatch', ...
        'The frozen ledger CSV cannot be read.');
end
cleanup = onCleanup(@() fclose(fid));
data = fread(fid, Inf, '*uint8');
digest = java.security.MessageDigest.getInstance('SHA-256');
digest.update(typecast(data, 'int8'));
digestBytes = typecast(digest.digest(), 'uint8');
sha256 = upper(string(reshape(dec2hex(digestBytes, 2).', 1, [])));
end

function options = localOptions(varargin)
options = struct( ...
    'RequireComplete', true, ...
    'VerificationMode', "full-audit", ...
    'OptimisationLedgerSHA256', "", ...
    'OutputDirectory', "", ...
    'Resume', false, ...
    'CheckpointEvery', 100);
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
        case "verificationmode"
            value = lower(strtrim(string(value)));
            if ~isscalar(value) || ...
                    ~ismember(value, ["full-audit", "frozen-ledger"])
                error('SBSO:BBOBNoisyTierC:InvalidVerificationMode', ...
                    ['VerificationMode must be ''full-audit'' or ', ...
                     '''frozen-ledger''.']);
            end
            options.VerificationMode = value;
        case "optimisationledgersha256"
            options.OptimisationLedgerSHA256 = localSHA256(value);
        case "outputdirectory"
            value = string(value);
            if ~isscalar(value)
                error('SBSO:BBOBNoisyTierC:InvalidOutputDirectory', ...
                    'OutputDirectory must be a text scalar.');
            end
            options.OutputDirectory = value;
        case "resume"
            if ~(islogical(value) && isscalar(value))
                error('SBSO:BBOBNoisyTierC:InvalidResume', ...
                    'Resume must be a logical scalar.');
            end
            options.Resume = value;
        case "checkpointevery"
            if ~(isnumeric(value) && isscalar(value) && ...
                    isfinite(value) && value > 0 && value == fix(value))
                error('SBSO:BBOBNoisyTierC:InvalidCheckpointEvery', ...
                    'CheckpointEvery must be a positive integer.');
            end
            options.CheckpointEvery = double(value);
        otherwise
            error('SBSO:BBOBNoisyTierC:UnknownOption', ...
                'Unknown option: %s.', name);
    end
end
if options.Resume && options.OutputDirectory == ""
    error('SBSO:BBOBNoisyTierC:InvalidOutputDirectory', ...
        'OutputDirectory is required when Resume is true.');
end
if options.VerificationMode == "frozen-ledger"
    if ~options.RequireComplete
        error('SBSO:BBOBNoisyTierC:InvalidRequireComplete', ...
            'Frozen-ledger extraction always requires complete evidence.');
    end
    if options.OptimisationLedgerSHA256 == ""
        error('SBSO:BBOBNoisyTierC:InvalidLedgerSHA256', ...
            'OptimisationLedgerSHA256 is required in frozen-ledger mode.');
    end
end
end

function value = localSHA256(value)
value = upper(strtrim(string(value)));
if ~isscalar(value) || ...
        isempty(regexp(char(value), '^[0-9A-F]{64}$', 'once'))
    error('SBSO:BBOBNoisyTierC:InvalidLedgerSHA256', ...
        'OptimisationLedgerSHA256 must be a 64-character hexadecimal hash.');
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
