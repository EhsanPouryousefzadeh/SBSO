function summary = run_bbob_noisy_tier_c_validation_parallel( ...
        outputDirectory, recommendations, optimisationLedgerSHA256, ...
        workerCount, varargin)
%RUN_BBOB_NOISY_TIER_C_VALIDATION_PARALLEL Run independent record shards.
%   SUMMARY = RUN_BBOB_NOISY_TIER_C_VALIDATION_PARALLEL(OUTPUTDIRECTORY,
%   RECOMMENDATIONS, LEDGERSHA256, WORKERCOUNT) initializes the immutable
%   validation manifest without executing a record, then dispatches one
%   deterministic manifest shard per worker. Parallelism is only across
%   independent validation records.
%
%   'MaxNewRecordsPerShard' limits new records in each shard and defaults
%   to Inf. 'ExecutionManifest' may supply a compatible readiness manifest.

options = localOptions(varargin{:});
workerCount = localWorkerCount(workerCount);
if isempty(options.ExecutionManifest)
    validationManifest = bbobNoisyTierCValidationManifest( ...
        recommendations, optimisationLedgerSHA256);
else
    validationManifest = options.ExecutionManifest;
end
[cluster, existingPool] = localParallelBackend(workerCount);

emptyShardCount = validationManifest.RecordCount + 1;
initialisation = run_bbob_noisy_tier_c_validation( ...
    outputDirectory, table(), optimisationLedgerSHA256, ...
    'ExecutionManifest', validationManifest, ...
    'ShardCount', emptyShardCount, ...
    'ShardIndex', emptyShardCount, ...
    'MaxNewRecords', 0);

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
        outputDirectory, optimisationLedgerSHA256, ...
        validationManifest, workerCount, shardIndex, options);
end

summary = localSummary( ...
    initialisation, workerCount, pool, poolCreated, ...
    options.MaxNewRecordsPerShard, shardResults);
clear workerPathCleanup;
clear poolCleanup;
end

function result = localRunShard(outputDirectory, ledgerHash, manifest, ...
        workerCount, shardIndex, options)
result = struct( ...
    'ShardIndex', shardIndex, ...
    'SelectedRecordCount', nan, ...
    'SelectedValidationRecordIds', strings(0, 1), ...
    'NewRecordCount', 0, ...
    'CompletedRecordCount', 0, ...
    'FailedRecordCount', 0, ...
    'MissingRecordCount', nan, ...
    'Succeeded', false, ...
    'State', "not-started", ...
    'ErrorIdentifier', "", ...
    'ErrorMessage', "", ...
    'OfficialValidationExecuted', false);
try
    execution = run_bbob_noisy_tier_c_validation( ...
        outputDirectory, table(), ledgerHash, ...
        'ExecutionManifest', manifest, ...
        'ShardCount', workerCount, ...
        'ShardIndex', shardIndex, ...
        'MaxNewRecords', options.MaxNewRecordsPerShard);
    result.SelectedRecordCount = execution.SelectedShardRecordCount;
    result.SelectedValidationRecordIds = ...
        execution.SelectedValidationRecordIds;
    result.NewRecordCount = execution.SelectedNewRecords;
    result.CompletedRecordCount = execution.SelectedCompletedRecords;
    result.FailedRecordCount = execution.SelectedFailedRecords;
    result.MissingRecordCount = execution.SelectedMissingRecords;
    result.OfficialValidationExecuted = ...
        execution.OfficialValidationExecuted;
    result.Succeeded = result.FailedRecordCount == 0;
    if result.FailedRecordCount > 0
        result.State = "scientific-record-failure";
    elseif result.MissingRecordCount > 0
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

function summary = localSummary(initialisation, workerCount, pool, ...
        poolCreated, maxNewRecordsPerShard, shardResults)
ShardIndex = zeros(workerCount, 1);
SelectedRecordCount = zeros(workerCount, 1);
SelectedValidationRecordIds = cell(workerCount, 1);
NewRecordCount = zeros(workerCount, 1);
CompletedRecordCount = zeros(workerCount, 1);
FailedRecordCount = zeros(workerCount, 1);
MissingRecordCount = zeros(workerCount, 1);
Succeeded = false(workerCount, 1);
State = strings(workerCount, 1);
ErrorIdentifier = strings(workerCount, 1);
ErrorMessage = strings(workerCount, 1);
OfficialValidationExecuted = false(workerCount, 1);

for index = 1:workerCount
    result = shardResults{index};
    ShardIndex(index) = result.ShardIndex;
    SelectedRecordCount(index) = result.SelectedRecordCount;
    SelectedValidationRecordIds{index} = ...
        result.SelectedValidationRecordIds;
    NewRecordCount(index) = result.NewRecordCount;
    CompletedRecordCount(index) = result.CompletedRecordCount;
    FailedRecordCount(index) = result.FailedRecordCount;
    MissingRecordCount(index) = result.MissingRecordCount;
    Succeeded(index) = result.Succeeded;
    State(index) = result.State;
    ErrorIdentifier(index) = result.ErrorIdentifier;
    ErrorMessage(index) = result.ErrorMessage;
    OfficialValidationExecuted(index) = ...
        result.OfficialValidationExecuted;
end
shardStatus = table( ...
    ShardIndex, SelectedRecordCount, SelectedValidationRecordIds, ...
    NewRecordCount, CompletedRecordCount, FailedRecordCount, ...
    MissingRecordCount, Succeeded, State, ErrorIdentifier, ...
    ErrorMessage, OfficialValidationExecuted);

allSelectedIds = vertcat(SelectedValidationRecordIds{:});
uniqueSelectedIds = unique(allSelectedIds, 'stable');
duplicateRecordIdCount = numel(allSelectedIds) - ...
    numel(uniqueSelectedIds);

summary = struct();
summary.SchemaVersion = "1";
summary.ExecutionMode = "parallel-independent-validation-records";
summary.ParallelisationLevel = ...
    "independent canonical validation manifest rows";
summary.ScientificValidationRecordSequential = true;
summary.WorkerCount = workerCount;
summary.MaximumWorkerCount = 16;
summary.PoolSize = pool.NumWorkers;
summary.PoolClass = string(class(pool));
summary.PoolCreatedByOrchestrator = poolCreated;
summary.MaxNewRecordsPerShard = maxNewRecordsPerShard;
summary.Initialisation = initialisation;
summary.ShardStatus = shardStatus;
summary.AllShardsSucceeded = all(Succeeded);
summary.HasShardErrors = any(State == "orchestration-error");
summary.ErrorShardIndices = ShardIndex(State == "orchestration-error");
summary.AllSelectedRecordsCompleted = ...
    all(CompletedRecordCount == SelectedRecordCount & ...
    FailedRecordCount == 0 & MissingRecordCount == 0);
summary.TotalSelectedRecords = sum(SelectedRecordCount);
summary.TotalNewRecords = sum(NewRecordCount);
summary.TotalCompletedRecords = sum(CompletedRecordCount);
summary.TotalFailedRecords = sum(FailedRecordCount);
summary.TotalMissingRecords = sum(MissingRecordCount);
summary.DuplicateValidationRecordIdCount = duplicateRecordIdCount;
summary.PartitionsDisjoint = duplicateRecordIdCount == 0;
summary.PartitionsComplete = ...
    numel(uniqueSelectedIds) == initialisation.EligibleRecordCount;
summary.WorkerIndexEntersRNG = false;
summary.WorkerIndexEntersValidationRecordId = false;
summary.WorkerIndexEntersManifest = false;
summary.OfficialOptimisationExecuted = false;
summary.OfficialValidationExecuted = ...
    any(OfficialValidationExecuted);
end

function [cluster, pool] = localParallelBackend(workerCount)
if isempty(ver('parallel')) || ...
        ~license('test', 'Distrib_Computing_Toolbox') || ...
        exist('parpool', 'file') ~= 2
    error('SBSO:BBOBNoisyTierC:ParallelBackendUnavailable', ...
        'Parallel Computing Toolbox is required for parallel validation.');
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
    'MaxNewRecordsPerShard', inf, ...
    'ExecutionManifest', []);
if mod(numel(varargin), 2) ~= 0
    error('SBSO:BBOBNoisyTierC:InvalidNameValuePairs', ...
        'Options must be supplied as name-value pairs.');
end
for index = 1:2:numel(varargin)
    name = lower(strtrim(string(varargin{index})));
    value = varargin{index + 1};
    switch name
        case "maxnewrecordspershard"
            if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
                    (value == inf || (isfinite(value) && value >= 0 && ...
                    value == floor(value))))
                error( ...
                    'SBSO:BBOBNoisyTierC:InvalidMaxNewRecordsPerShard', ...
                    ['MaxNewRecordsPerShard must be a nonnegative ', ...
                     'integer or Inf.']);
            end
            options.MaxNewRecordsPerShard = double(value);
        case "executionmanifest"
            options.ExecutionManifest = value;
        otherwise
            error('SBSO:BBOBNoisyTierC:UnknownOption', ...
                'Unknown option: %s.', name);
    end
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
