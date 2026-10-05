function summary = run_bbob_noisy_tier_c_optimisation_parallel( ...
        outputDirectory, sourceCommit, solverFilter, workerCount, varargin)
%RUN_BBOB_NOISY_TIER_C_OPTIMISATION_PARALLEL Run independent row shards.
%   SUMMARY = RUN_BBOB_NOISY_TIER_C_OPTIMISATION_PARALLEL(OUTPUTDIRECTORY,
%   SOURCECOMMIT, SOLVERFILTER, WORKERCOUNT) initializes or verifies the
%   complete optimisation manifest sequentially, then dispatches one
%   deterministic execution shard per worker. SOLVERFILTER must identify
%   exactly one configured solver family. Parallelism is only across
%   manifest rows; every solver trajectory remains sequential.
%
%   'MaxNewRunsPerShard' limits new runs in each shard and defaults to Inf.
%   'ExecutionManifest' may supply a compatible non-official readiness
%   manifest. The orchestration summary is returned in memory and is not
%   stored with scientific run evidence.

options = localOptions(varargin{:});
solverFilter = localSolverFilter(solverFilter);
workerCount = localWorkerCount(workerCount);
[cluster, existingPool] = localParallelBackend(workerCount);

runnerArguments = { ...
    'SolverFilter', solverFilter, ...
    'MaxNewRuns', 0};
if ~isempty(options.ExecutionManifest)
    runnerArguments = [runnerArguments, ...
        {'ExecutionManifest', options.ExecutionManifest}];
end
initialisation = run_bbob_noisy_tier_c_optimisation( ...
    outputDirectory, sourceCommit, runnerArguments{:});

poolCreated = isempty(existingPool);
if poolCreated
    pool = parpool(cluster, workerCount);
    poolCleanup = onCleanup(@() delete(pool));
else
    pool = existingPool;
    poolCleanup = onCleanup(@() []);
end
repoRoot = localRepoRoot();
workerPathState = parallel.pool.Constant( ...
    @() localConfigureWorkerPath(repoRoot), ...
    @localRestoreWorkerPath);
workerPathCleanup = onCleanup(@() delete(workerPathState));

shardResults = cell(workerCount, 1);
parfor (shardIndex = 1:workerCount, workerCount)
    workerPathState.Value;
    shardResults{shardIndex} = localRunShard( ...
        outputDirectory, sourceCommit, solverFilter, workerCount, ...
        shardIndex, options);
end

summary = localSummary( ...
    initialisation, solverFilter, workerCount, pool, poolCreated, ...
    options.MaxNewRunsPerShard, shardResults);
clear workerPathCleanup;
clear poolCleanup;
end

function result = localRunShard(outputDirectory, sourceCommit, ...
        solverFilter, workerCount, shardIndex, options)
result = struct( ...
    'ShardIndex', shardIndex, ...
    'SelectedRunCount', nan, ...
    'SelectedRunIds', strings(0, 1), ...
    'NewRunCount', 0, ...
    'CompletedRunCount', 0, ...
    'FailedRunCount', 0, ...
    'MissingRunCount', nan, ...
    'Succeeded', false, ...
    'State', "not-started", ...
    'ErrorIdentifier', "", ...
    'ErrorMessage', "", ...
    'OfficialOptimisationExecuted', false);
runnerArguments = { ...
    'SolverFilter', solverFilter, ...
    'ShardCount', workerCount, ...
    'ShardIndex', shardIndex};
if ~isempty(options.ExecutionManifest)
    runnerArguments = [runnerArguments, ...
        {'ExecutionManifest', options.ExecutionManifest}];
end

try
    execution = run_bbob_noisy_tier_c_optimisation( ...
        outputDirectory, sourceCommit, runnerArguments{:}, ...
        'MaxNewRuns', options.MaxNewRunsPerShard);
    result.SelectedRunCount = execution.SelectedShardRunCount;
    result.SelectedRunIds = execution.SelectedRunIds;
    result.NewRunCount = execution.SelectedNewRuns;
    result.CompletedRunCount = execution.SelectedCompletedRuns;
    result.FailedRunCount = execution.SelectedFailedRuns;
    result.MissingRunCount = execution.SelectedMissingRuns;
    result.OfficialOptimisationExecuted = ...
        execution.OfficialOptimisationExecuted;
    result.Succeeded = result.FailedRunCount == 0;
    if result.FailedRunCount > 0
        result.State = "scientific-run-failure";
    elseif result.MissingRunCount > 0
        result.State = "incomplete";
    else
        result.State = "completed";
    end
catch exception
    result.State = "orchestration-error";
    result.ErrorIdentifier = string(exception.identifier);
    result.ErrorMessage = string(exception.message);
end
end

function summary = localSummary(initialisation, solverFilter, ...
        workerCount, pool, poolCreated, maxNewRunsPerShard, shardResults)
ShardIndex = zeros(workerCount, 1);
SelectedRunCount = zeros(workerCount, 1);
SelectedRunIds = cell(workerCount, 1);
NewRunCount = zeros(workerCount, 1);
CompletedRunCount = zeros(workerCount, 1);
FailedRunCount = zeros(workerCount, 1);
MissingRunCount = zeros(workerCount, 1);
Succeeded = false(workerCount, 1);
State = strings(workerCount, 1);
ErrorIdentifier = strings(workerCount, 1);
ErrorMessage = strings(workerCount, 1);
OfficialOptimisationExecuted = false(workerCount, 1);

for index = 1:workerCount
    result = shardResults{index};
    ShardIndex(index) = result.ShardIndex;
    SelectedRunCount(index) = result.SelectedRunCount;
    SelectedRunIds{index} = result.SelectedRunIds;
    NewRunCount(index) = result.NewRunCount;
    CompletedRunCount(index) = result.CompletedRunCount;
    FailedRunCount(index) = result.FailedRunCount;
    MissingRunCount(index) = result.MissingRunCount;
    Succeeded(index) = result.Succeeded;
    State(index) = result.State;
    ErrorIdentifier(index) = result.ErrorIdentifier;
    ErrorMessage(index) = result.ErrorMessage;
    OfficialOptimisationExecuted(index) = ...
        result.OfficialOptimisationExecuted;
end
shardStatus = table( ...
    ShardIndex, SelectedRunCount, SelectedRunIds, NewRunCount, ...
    CompletedRunCount, FailedRunCount, MissingRunCount, Succeeded, ...
    State, ErrorIdentifier, ErrorMessage, ...
    OfficialOptimisationExecuted);

allSelectedRunIds = vertcat(SelectedRunIds{:});
uniqueSelectedRunIds = unique(allSelectedRunIds, 'stable');
duplicateRunIdCount = numel(allSelectedRunIds) - ...
    numel(uniqueSelectedRunIds);

summary = struct();
summary.SchemaVersion = "1";
summary.ExecutionMode = "parallel-independent-manifest-rows";
summary.ParallelisationLevel = "independent canonical manifest rows";
summary.ScientificTrajectorySequential = true;
summary.SolverFilter = solverFilter;
summary.WorkerCount = workerCount;
summary.MaximumWorkerCount = 16;
summary.PoolSize = pool.NumWorkers;
summary.PoolClass = string(class(pool));
summary.PoolCreatedByOrchestrator = poolCreated;
summary.MaxNewRunsPerShard = maxNewRunsPerShard;
summary.Initialisation = initialisation;
summary.ShardStatus = shardStatus;
summary.AllShardsSucceeded = all(Succeeded);
summary.HasShardErrors = any(State == "orchestration-error");
summary.ErrorShardIndices = ShardIndex(State == "orchestration-error");
summary.AllSelectedRunsCompleted = ...
    all(CompletedRunCount == SelectedRunCount & ...
    FailedRunCount == 0 & MissingRunCount == 0);
summary.TotalSelectedRuns = sum(SelectedRunCount);
summary.TotalNewRuns = sum(NewRunCount);
summary.TotalCompletedRuns = sum(CompletedRunCount);
summary.TotalFailedRuns = sum(FailedRunCount);
summary.TotalMissingRuns = sum(MissingRunCount);
summary.DuplicateRunIdCount = duplicateRunIdCount;
summary.PartitionsDisjoint = duplicateRunIdCount == 0;
summary.PartitionsComplete = ...
    numel(uniqueSelectedRunIds) == initialisation.EligibleRunCount;
summary.WorkerIndexEntersRNG = false;
summary.WorkerIndexEntersRunId = false;
summary.WorkerIndexEntersManifest = false;
summary.ScientificRecordExcludedFields = strings(0, 1);
summary.OfficialOptimisationExecuted = ...
    any(OfficialOptimisationExecuted);
summary.OfficialValidationExecuted = false;
end

function [cluster, pool] = localParallelBackend(workerCount)
if isempty(ver('parallel')) || ...
        ~license('test', 'Distrib_Computing_Toolbox') || ...
        exist('parpool', 'file') ~= 2
    error('SBSO:BBOBNoisyTierC:ParallelBackendUnavailable', ...
        'Parallel Computing Toolbox is required for parallel execution.');
end
cluster = parcluster('local');
if workerCount > cluster.NumWorkers
    error('SBSO:BBOBNoisyTierC:WorkerCountUnavailable', ...
        ['WorkerCount %d exceeds the local cluster capacity of %d ', ...
         'workers.'], workerCount, cluster.NumWorkers);
end
pool = gcp('nocreate');
if ~isempty(pool) && pool.NumWorkers < workerCount
    error('SBSO:BBOBNoisyTierC:ExistingPoolTooSmall', ...
        ['The existing pool has %d workers but WorkerCount is %d. ', ...
         'The orchestration function does not replace caller-owned pools.'], ...
        pool.NumWorkers, workerCount);
end
end

function options = localOptions(varargin)
options = struct( ...
    'MaxNewRunsPerShard', inf, ...
    'ExecutionManifest', []);
if mod(numel(varargin), 2) ~= 0
    error('SBSO:BBOBNoisyTierC:InvalidNameValuePairs', ...
        'Options must be supplied as name-value pairs.');
end
for index = 1:2:numel(varargin)
    name = lower(strtrim(string(varargin{index})));
    value = varargin{index + 1};
    switch name
        case "maxnewrunspershard"
            if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
                    (value == inf || (isfinite(value) && value >= 0 && ...
                    value == floor(value))))
                error( ...
                    'SBSO:BBOBNoisyTierC:InvalidMaxNewRunsPerShard', ...
                    ['MaxNewRunsPerShard must be a nonnegative integer ', ...
                     'or Inf.']);
            end
            options.MaxNewRunsPerShard = double(value);
        case "executionmanifest"
            options.ExecutionManifest = value;
        otherwise
            error('SBSO:BBOBNoisyTierC:UnknownOption', ...
                'Unknown option: %s.', name);
    end
end
end

function value = localSolverFilter(value)
if ischar(value)
    value = string(value);
end
supported = [ ...
    "RandomSearch", ...
    "ArchiveBandSearch", ...
    "SPSA", ...
    "GaussianProcessBO"];
if ~(isstring(value) && isscalar(value) && ~ismissing(value) && ...
        ismember(value, supported))
    error('SBSO:BBOBNoisyTierC:InvalidSolverFilter', ...
        'SolverFilter must identify exactly one supported solver family.');
end
end

function value = localWorkerCount(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 1 && value <= 16 && ...
        value == floor(value))
    error('SBSO:BBOBNoisyTierC:InvalidWorkerCount', ...
        'WorkerCount must be a positive integer not exceeding 16.');
end
value = double(value);
end

function originalPath = localConfigureWorkerPath(repoRoot)
originalPath = path();
path(fullfile(repoRoot, 'scripts'), path());
path(fullfile(repoRoot, 'examples', 'bbobNoisy'), path());
path(fullfile(repoRoot, 'src'), path());
end

function localRestoreWorkerPath(originalPath)
path(originalPath);
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
