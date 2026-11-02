function summary = run_bbob_noisy_tier_c_optimisation( ...
        outputDirectory, sourceCommit, varargin)
%RUN_BBOB_NOISY_TIER_C_OPTIMISATION Run or resume Tier-C optimisation.
%   SUMMARY = RUN_BBOB_NOISY_TIER_C_OPTIMISATION(OUTPUTDIRECTORY,
%   SOURCECOMMIT) creates or verifies an immutable manifest and executes
%   incomplete manifest rows into write-once run files. OUTPUTDIRECTORY
%   must be an absolute path outside the repository.
%
%   Official execution requires SOURCECOMMIT to equal the full Git HEAD of
%   a clean checkout, including no staged, tracked, or untracked changes.
%   This source-state check is repeated when an official run is resumed.
%   The path checks used by this workflow currently support Windows paths.
%
%   'MaxNewRuns' limits one invocation to a nonnegative integer or Inf.
%   'ExecutionManifest' may supply a compatible readiness manifest; the
%   official manifest is constructed by default.
%   'SolverFilter' selects one solver family or, by default, all solvers.
%   'ShardCount' and 'ShardIndex' select a deterministic execution shard
%   using rank within the solver-filtered canonical RunOrdinal sequence.
%   Each trajectory uses one computational thread so that client and
%   process-worker numerical execution environments are equivalent.
%   Filtered or sharded invocations validate persisted results only for
%   selected rows. Their whole-study status fields are unavailable; the
%   Selected* fields report the validated execution scope.

options = localOptions(varargin{:});
sourceCommit = localSourceCommit(sourceCommit);
outputDirectory = localOutputDirectory(outputDirectory);
localRequireExternalDirectory(outputDirectory, localRepoRoot());

officialExecution = isempty(options.ExecutionManifest);
if officialExecution
    optimisationManifest = ...
        bbobNoisyTierCOptimisationManifest(sourceCommit);
else
    optimisationManifest = options.ExecutionManifest;
    localValidateExecutionManifest(optimisationManifest, sourceCommit);
end
runs = optimisationManifest.Runs;
[eligibleRowIndices, selectedRowIndices, selectedEligibleRanks] = ...
    localExecutionSelection(runs, options);
if officialExecution
    verifyBBOBNoisyOfficialSource(localRepoRoot(), sourceCommit);
end

if ~isfolder(outputDirectory)
    [created, message] = mkdir(outputDirectory);
    if ~created
        error('SBSO:BBOBNoisyTierC:CreateOutputDirectoryFailed', ...
            'Could not create the output directory: %s', message);
    end
end
runDirectory = fullfile(outputDirectory, 'runs');
if ~isfolder(runDirectory)
    [created, message] = mkdir(runDirectory);
    if ~created
        error('SBSO:BBOBNoisyTierC:CreateRunDirectoryFailed', ...
            'Could not create the run directory: %s', message);
    end
end

manifestPath = fullfile(outputDirectory, 'optimisation-manifest.mat');
if isfile(manifestPath)
    stored = load(manifestPath, 'optimisationManifest');
    if ~isfield(stored, 'optimisationManifest') || ...
            ~isequaln(stored.optimisationManifest, optimisationManifest)
        error('SBSO:BBOBNoisyTierC:ManifestMismatch', ...
            'The stored optimisation manifest is incompatible.');
    end
else
    localWriteOnce(manifestPath, 'optimisationManifest', ...
        optimisationManifest);
end

completed = false(height(runs), 1);
failed = false(height(runs), 1);
resultPaths = strings(height(runs), 1);
for rowIndex = 1:height(runs)
    resultPaths(rowIndex) = string( ...
        localRunPath(runDirectory, runs.RunId(rowIndex)));
end
for selectionIndex = 1:numel(selectedRowIndices)
    rowIndex = selectedRowIndices(selectionIndex);
    runPath = char(resultPaths(rowIndex));
    if ~isfile(runPath)
        continue;
    end
    stored = load(runPath, 'tierCRunRecord');
    if ~isfield(stored, 'tierCRunRecord')
        error('SBSO:BBOBNoisyTierC:StoredRunMismatch', ...
            'The stored run payload is missing: %s', runPath);
    end
    tierCRunRecord = validate_bbob_noisy_tier_c_run_record( ...
        stored.tierCRunRecord, runs(rowIndex, :));
    status = tierCRunRecord.Status;
    completed(rowIndex) = status == "completed";
    failed(rowIndex) = status == "failed";
end
wholeStudyStatusAvailable = ...
    numel(selectedRowIndices) == height(runs);

newRunCount = 0;
originalThreadCount = maxNumCompThreads(1);
threadCleanup = onCleanup( ...
    @() maxNumCompThreads(originalThreadCount));
for selectionIndex = 1:numel(selectedRowIndices)
    rowIndex = selectedRowIndices(selectionIndex);
    if completed(rowIndex) || failed(rowIndex)
        continue;
    end
    if newRunCount >= options.MaxNewRuns
        break;
    end

    runPath = char(resultPaths(rowIndex));
    tierCRunRecord = run_bbob_noisy_tier_c_optimisation_run( ...
        runs(rowIndex, :));
    tierCRunRecord = validate_bbob_noisy_tier_c_run_record( ...
        tierCRunRecord, runs(rowIndex, :));
    localWriteOnce(runPath, 'tierCRunRecord', tierCRunRecord);
    newRunCount = newRunCount + 1;
    completed(rowIndex) = tierCRunRecord.Status == "completed";
    failed(rowIndex) = tierCRunRecord.Status == "failed";
end
clear threadCleanup;

summary = struct();
summary.SchemaVersion = optimisationManifest.SchemaVersion;
summary.StudyId = optimisationManifest.StudyId;
summary.ProtocolId = optimisationManifest.ProtocolId;
summary.ManifestId = optimisationManifest.ManifestId;
summary.SourceCommit = optimisationManifest.SourceCommit;
summary.OutputDirectory = string(outputDirectory);
summary.TotalRuns = height(runs);
summary.NewRuns = newRunCount;
summary.StatusScope = "selected-rows";
if wholeStudyStatusAvailable
    summary.StatusScope = "whole-manifest";
    summary.CompletedRuns = sum(completed);
    summary.FailedRuns = sum(failed);
    summary.RemainingRuns = height(runs) - sum(completed | failed);
    summary.AllRowsHaveStatus = all(completed | failed);
    summary.AllRunsCompleted = all(completed);
else
    summary.CompletedRuns = NaN;
    summary.FailedRuns = NaN;
    summary.RemainingRuns = NaN;
    summary.AllRowsHaveStatus = NaN;
    summary.AllRunsCompleted = NaN;
end
summary.WholeStudyStatusAvailable = wholeStudyStatusAvailable;
summary.InspectedRunCount = numel(selectedRowIndices);
summary.SolverFilter = options.SolverFilter;
summary.ShardCount = options.ShardCount;
summary.ShardIndex = options.ShardIndex;
summary.EligibleRunCount = numel(eligibleRowIndices);
summary.SelectedShardRunCount = numel(selectedRowIndices);
summary.SelectedRunOrdinals = runs.RunOrdinal(selectedRowIndices);
summary.SelectedRunIds = runs.RunId(selectedRowIndices);
summary.SelectedEligibleRanks = selectedEligibleRanks;
summary.SelectedCompletedRuns = sum(completed(selectedRowIndices));
summary.SelectedFailedRuns = sum(failed(selectedRowIndices));
summary.SelectedMissingRuns = numel(selectedRowIndices) - ...
    sum(completed(selectedRowIndices) | failed(selectedRowIndices));
summary.SelectedNewRuns = newRunCount;
selectedHasStatus = completed(selectedRowIndices) | ...
    failed(selectedRowIndices);
summary.SelectedResultPaths = ...
    resultPaths(selectedRowIndices(selectedHasStatus));
summary.TrajectoryComputationalThreadCount = 1;
summary.ManifestPath = string(manifestPath);
summary.ResultPaths = summary.SelectedResultPaths;
summary.ResultPathScope = summary.StatusScope;
summary.OfficialOptimisationExecuted = false;
if optimisationManifest.StudyId == "bbob-noisy-tier-c" && newRunCount > 0
    summary.OfficialOptimisationExecuted = true;
end
summary.OfficialValidationExecuted = false;
end

function [eligibleRowIndices, selectedRowIndices, selectedRanks] = ...
        localExecutionSelection(runs, options)
eligible = true(height(runs), 1);
if strlength(options.SolverFilter) > 0
    eligible = runs.SolverName == options.SolverFilter;
end
eligibleRowIndices = find(eligible);
[~, canonicalOrder] = sort(runs.RunOrdinal(eligibleRowIndices));
eligibleRowIndices = eligibleRowIndices(canonicalOrder);
eligibleRanks = (1:numel(eligibleRowIndices)).';
shardForEligibleRow = 1 + mod(eligibleRanks - 1, options.ShardCount);
selected = shardForEligibleRow == options.ShardIndex;
selectedRowIndices = eligibleRowIndices(selected);
selectedRanks = eligibleRanks(selected);
end

function localValidateExecutionManifest(manifest, sourceCommit)
required = { ...
    'SchemaVersion', 'StudyId', 'StudyVersion', 'ProtocolId', ...
    'SourceCommit', 'ManifestId', 'RunCount', ...
    'TotalOptimisationReplications', 'Runs', 'RNGBlockManifest', ...
    'RNGPreflight', 'RoleRegistry'};
if ~(isstruct(manifest) && isscalar(manifest) && ...
        all(isfield(manifest, required))) || ...
        manifest.SchemaVersion ~= "1" || ...
        manifest.SourceCommit ~= sourceCommit || ...
        manifest.ProtocolId ~= bbobNoisyTierCProtocol().ProtocolId || ...
        manifest.StudyId ~= "bbob-noisy-tier-c-readiness" || ...
        ~istable(manifest.Runs) || isempty(manifest.Runs) || ...
        manifest.RunCount ~= height(manifest.Runs) || ...
        ~manifest.RNGPreflight.Passed
    error('SBSO:BBOBNoisyTierC:InvalidExecutionManifest', ...
        'ExecutionManifest must be a compatible readiness manifest.');
end
if any(manifest.Runs.StudyId ~= manifest.StudyId) || ...
        any(manifest.Runs.ProtocolId ~= manifest.ProtocolId) || ...
        any(manifest.Runs.SourceCommit ~= sourceCommit) || ...
        any(manifest.Runs.ManifestId ~= manifest.ManifestId) || ...
        numel(unique(manifest.Runs.RunId)) ~= height(manifest.Runs) || ...
        numel(unique(manifest.Runs.RunOrdinal)) ~= height(manifest.Runs)
    error('SBSO:BBOBNoisyTierC:InvalidExecutionManifest', ...
        'ExecutionManifest run identities are inconsistent.');
end
currentPreflight = sbso.rng.preflightFiniteStudyRNGBlocks( ...
    manifest.RNGBlockManifest, manifest.RoleRegistry);
if ~isequaln(currentPreflight, manifest.RNGPreflight)
    error('SBSO:BBOBNoisyTierC:InvalidExecutionManifest', ...
        'ExecutionManifest RNG preflight evidence is stale.');
end
end

function localWriteOnce(finalPath, variableName, value)
if isfile(finalPath)
    error('SBSO:BBOBNoisyTierC:AppendOnlyConflict', ...
        'The append-only path already exists: %s', finalPath);
end
temporaryPath = [tempname(fileparts(finalPath)), '.mat'];
temporaryCleanup = onCleanup(@() localDeleteTemporary(temporaryPath));
payload = struct();
payload.(variableName) = value;
save(temporaryPath, '-struct', 'payload', '-v7.3');
if isfile(finalPath)
    error('SBSO:BBOBNoisyTierC:AppendOnlyConflict', ...
        'The append-only path appeared before finalization.');
end
[moved, message] = movefile(temporaryPath, finalPath);
if ~moved
    error('SBSO:BBOBNoisyTierC:AppendOnlyMoveFailed', ...
        'Could not finalize the evidence file: %s', message);
end
clear temporaryCleanup;
end

function localDeleteTemporary(pathValue)
if isfile(pathValue)
    delete(pathValue);
end
end

function pathValue = localRunPath(runDirectory, runId)
pathValue = fullfile(runDirectory, char(runId + ".mat"));
end

function options = localOptions(varargin)
options = struct( ...
    'MaxNewRuns', inf, ...
    'ExecutionManifest', [], ...
    'SolverFilter', "", ...
    'ShardCount', 1, ...
    'ShardIndex', 1);
if mod(numel(varargin), 2) ~= 0
    error('SBSO:BBOBNoisyTierC:InvalidNameValuePairs', ...
        'Options must be supplied as name-value pairs.');
end
for index = 1:2:numel(varargin)
    name = lower(strtrim(string(varargin{index})));
    value = varargin{index + 1};
    switch name
        case "maxnewruns"
            if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
                    (value == inf || (isfinite(value) && value >= 0 && ...
                    value == floor(value))))
                error('SBSO:BBOBNoisyTierC:InvalidMaxNewRuns', ...
                    'MaxNewRuns must be a nonnegative integer or Inf.');
            end
            options.MaxNewRuns = double(value);
        case "executionmanifest"
            options.ExecutionManifest = value;
        case "solverfilter"
            options.SolverFilter = localSolverFilter(value);
        case "shardcount"
            options.ShardCount = localPositiveInteger( ...
                value, 'ShardCount', ...
                'SBSO:BBOBNoisyTierC:InvalidShardCount');
        case "shardindex"
            options.ShardIndex = localPositiveInteger( ...
                value, 'ShardIndex', ...
                'SBSO:BBOBNoisyTierC:InvalidShardIndex');
        otherwise
            error('SBSO:BBOBNoisyTierC:UnknownOption', ...
                'Unknown option: %s.', name);
    end
end
if options.ShardIndex > options.ShardCount
    error('SBSO:BBOBNoisyTierC:InvalidShardIndex', ...
        'ShardIndex must not exceed ShardCount.');
end
end

function value = localSolverFilter(value)
if isempty(value)
    value = "";
elseif ischar(value)
    value = string(value);
end
if ~(isstring(value) && isscalar(value) && ~ismissing(value))
    error('SBSO:BBOBNoisyTierC:InvalidSolverFilter', ...
        'SolverFilter must be empty or a supported solver name.');
end
value = strtrim(value);
supported = [ ...
    "RandomSearch", ...
    "ArchiveBandSearch", ...
    "SPSA", ...
    "GaussianProcessBO"];
if strlength(value) > 0 && ~ismember(value, supported)
    error('SBSO:BBOBNoisyTierC:InvalidSolverFilter', ...
        'Unsupported SolverFilter: %s.', value);
end
end

function value = localPositiveInteger(value, label, identifier)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 1 && value == floor(value))
    error(identifier, '%s must be a positive integer.', label);
end
value = double(value);
end

function value = localSourceCommit(value)
if ischar(value)
    value = string(value);
end
if ~(isstring(value) && isscalar(value) && ...
        ~isempty(regexp(char(value), '^[0-9A-Fa-f]{40}$', 'once')))
    error('SBSO:BBOBNoisyTierC:InvalidSourceCommit', ...
        'SourceCommit must be a 40-character hexadecimal Git commit.');
end
value = lower(value);
end

function value = localOutputDirectory(value)
if isstring(value) && isscalar(value)
    value = char(value);
end
if ~(ischar(value) && ~isempty(strtrim(value)) && ...
        ~isempty(regexp(value, '^[A-Za-z]:[\\/]', 'once')))
    error('SBSO:BBOBNoisyTierC:InvalidOutputDirectory', ...
        'outputDirectory must be a nonempty absolute Windows path.');
end
value = char(java.io.File(value).getCanonicalPath());
end

function localRequireExternalDirectory(outputDirectory, repoRoot)
normalizedOutput = lower(strrep(outputDirectory, '/', '\'));
normalizedRoot = lower(strrep(repoRoot, '/', '\'));
if startsWith([normalizedOutput, '\'], [normalizedRoot, '\'])
    error('SBSO:BBOBNoisyTierC:OutputInsideRepository', ...
        'The optimisation output directory must be outside the repository.');
end
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
