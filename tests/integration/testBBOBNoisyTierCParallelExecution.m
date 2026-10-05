function tests = testBBOBNoisyTierCParallelExecution
%TESTBBOBNOISYTIERCPARALLELEXECUTION Verify row-level parallel execution.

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

sourceCommit = "966299b9c1cc29915bf4feadaf9a8208d1d909b1";
baseManifest = bbobNoisyTierCOptimisationManifest(sourceCommit);
runs = baseManifest.Runs;
selected = runs.FunctionId == 101 & ...
    ismember(runs.Dimension, [2, 40]) & ...
    runs.InstanceId == 1 & runs.MacroreplicationIndex == 1;
readinessManifest = localReadinessManifest( ...
    baseManifest, find(selected), ...
    "bbob-noisy-tier-c-readiness-parallel-v1");

sequentialDirectory = tempname();
parallelDirectory = tempname();
addTeardown(testCase, @() localRemoveDirectory(sequentialDirectory));
addTeardown(testCase, @() localRemoveDirectory(parallelDirectory));
clientThreadCountBefore = maxNumCompThreads;
sequentialSummary = run_bbob_noisy_tier_c_optimisation( ...
    sequentialDirectory, sourceCommit, ...
    'ExecutionManifest', readinessManifest);
clientThreadCountAfter = maxNumCompThreads;

randomRows = readinessManifest.Runs.SolverName == "RandomSearch";
precreated = run_bbob_noisy_tier_c_optimisation( ...
    parallelDirectory, sourceCommit, ...
    'ExecutionManifest', readinessManifest, ...
    'SolverFilter', "RandomSearch", ...
    'ShardCount', 2, 'ShardIndex', 1, 'MaxNewRuns', 1);
precreatedRunId = precreated.SelectedRunIds;
precreatedPath = fullfile(parallelDirectory, 'runs', ...
    char(precreatedRunId + ".mat"));
precreatedInfo = dir(precreatedPath);

solverNames = [ ...
    "RandomSearch"; ...
    "ArchiveBandSearch"; ...
    "SPSA"; ...
    "GaussianProcessBO"];
parallelSummaries = cell(numel(solverNames), 1);
for solverIndex = 1:numel(solverNames)
    parallelSummaries{solverIndex} = ...
        run_bbob_noisy_tier_c_optimisation_parallel( ...
        parallelDirectory, sourceCommit, solverNames(solverIndex), 2, ...
        'ExecutionManifest', readinessManifest);
    localRequireSuccessfulShards(parallelSummaries{solverIndex});
end
precreatedInfoAfter = dir(precreatedPath);

directoryBeforeResume = localDirectorySignature(parallelDirectory);
resumeSummaries = cell(numel(solverNames), 1);
for solverIndex = 1:numel(solverNames)
    resumeSummaries{solverIndex} = ...
        run_bbob_noisy_tier_c_optimisation_parallel( ...
        parallelDirectory, sourceCommit, solverNames(solverIndex), 2, ...
        'ExecutionManifest', readinessManifest);
    localRequireSuccessfulShards(resumeSummaries{solverIndex});
end
directoryAfterResume = localDirectorySignature(parallelDirectory);

runIds = readinessManifest.Runs.RunId;
sequentialRecords = localLoadRecords(sequentialDirectory, runIds);
parallelRecords = localLoadRecords(parallelDirectory, runIds);

testCase.TestData.SourceCommit = sourceCommit;
testCase.TestData.ReadinessManifest = readinessManifest;
testCase.TestData.SolverNames = solverNames;
testCase.TestData.SequentialSummary = sequentialSummary;
testCase.TestData.ClientThreadCountBefore = clientThreadCountBefore;
testCase.TestData.ClientThreadCountAfter = clientThreadCountAfter;
testCase.TestData.ParallelSummaries = parallelSummaries;
testCase.TestData.ResumeSummaries = resumeSummaries;
testCase.TestData.SequentialRecords = sequentialRecords;
testCase.TestData.ParallelRecords = parallelRecords;
testCase.TestData.ParallelDirectory = parallelDirectory;
testCase.TestData.PrecreatedRunId = precreatedRunId;
testCase.TestData.PrecreatedInfo = precreatedInfo;
testCase.TestData.PrecreatedInfoAfter = precreatedInfoAfter;
testCase.TestData.DirectoryBeforeResume = directoryBeforeResume;
testCase.TestData.DirectoryAfterResume = directoryAfterResume;
testCase.TestData.RandomRunIds = ...
    readinessManifest.Runs.RunId(randomRows);
end

function testSequentialAndParallelScientificEquivalence(testCase)
sequential = testCase.TestData.SequentialRecords;
parallel = testCase.TestData.ParallelRecords;
manifest = testCase.TestData.ReadinessManifest;

verifyEqual(testCase, testCase.TestData.SequentialSummary.CompletedRuns, 8);
verifyEqual(testCase, testCase.TestData.SequentialSummary.FailedRuns, 0);
verifyEqual(testCase, ...
    testCase.TestData.SequentialSummary.TrajectoryComputationalThreadCount, 1);
verifyEqual(testCase, testCase.TestData.ClientThreadCountAfter, ...
    testCase.TestData.ClientThreadCountBefore);
for index = 1:numel(sequential)
    verifyEqual(testCase, ...
        localScientificRecord(parallel{index}), ...
        localScientificRecord(sequential{index}));
    verifyEqual(testCase, parallel{index}.RunId, ...
        manifest.Runs.RunId(index));
    verifyEqual(testCase, parallel{index}.RunOrdinal, ...
        manifest.Runs.RunOrdinal(index));
    verifyEqual(testCase, parallel{index}.ConfiguredBudgetReplications, ...
        sequential{index}.ConfiguredBudgetReplications);
    verifyEqual(testCase, ...
        parallel{index}.ConsumedOptimisationReplications, ...
        sequential{index}.ConsumedOptimisationReplications);
    verifyEqual(testCase, ...
        parallel{index}.ResidualOptimisationReplications, ...
        sequential{index}.ResidualOptimisationReplications);
    verifyEqual(testCase, parallel{index}.SimulationRNGProvenance, ...
        sequential{index}.SimulationRNGProvenance);
    verifyEqual(testCase, parallel{index}.SolverControlRNGProvenance, ...
        sequential{index}.SolverControlRNGProvenance);
    verifyEqual(testCase, parallel{index}.SolverResult.trace, ...
        sequential{index}.SolverResult.trace);
    verifyEqual(testCase, ...
        localScientificArchive(parallel{index}.ArchiveEvidence), ...
        localScientificArchive(sequential{index}.ArchiveEvidence));
    verifyEqual(testCase, parallel{index}.CheckpointRecommendations, ...
        sequential{index}.CheckpointRecommendations);
    verifyEqual(testCase, parallel{index}.OfficialValidationPerformed, ...
        sequential{index}.OfficialValidationPerformed);
    verifyEqual(testCase, parallel{index}.ValidationResult, ...
        sequential{index}.ValidationResult);
end
end

function testParallelPartitionsAndResultFiles(testCase)
manifest = testCase.TestData.ReadinessManifest;
summaries = testCase.TestData.ParallelSummaries;
solverNames = testCase.TestData.SolverNames;
selectedRunIds = strings(0, 1);

for solverIndex = 1:numel(solverNames)
    summary = summaries{solverIndex};
    verifyTrue(testCase, summary.AllShardsSucceeded);
    verifyTrue(testCase, summary.AllSelectedRunsCompleted);
    verifyTrue(testCase, summary.PartitionsDisjoint);
    verifyTrue(testCase, summary.PartitionsComplete);
    verifyEqual(testCase, summary.DuplicateRunIdCount, 0);
    verifyEqual(testCase, summary.TotalSelectedRuns, 2);
    verifyEqual(testCase, summary.ShardStatus.SelectedRunCount, [1; 1]);
    verifyEqual(testCase, summary.ShardStatus.CompletedRunCount, [1; 1]);
    verifyEqual(testCase, summary.ShardStatus.FailedRunCount, [0; 0]);
    verifyEqual(testCase, summary.ShardStatus.MissingRunCount, [0; 0]);
    selectedRunIds = [selectedRunIds; ...
        vertcat(summary.ShardStatus.SelectedRunIds{:})]; %#ok<AGROW>
    verifyFalse(testCase, summary.WorkerIndexEntersRNG);
    verifyFalse(testCase, summary.WorkerIndexEntersRunId);
    verifyFalse(testCase, summary.WorkerIndexEntersManifest);
    verifyFalse(testCase, summary.OfficialValidationExecuted);
end

verifyEqual(testCase, sort(selectedRunIds), sort(manifest.Runs.RunId));
verifyEqual(testCase, numel(unique(selectedRunIds)), 8);
runFiles = dir(fullfile( ...
    testCase.TestData.ParallelDirectory, 'runs', '*.mat'));
verifyEqual(testCase, numel(runFiles), 8);
verifyEqual(testCase, sort(string({runFiles.name}).'), ...
    sort(manifest.Runs.RunId + ".mat"));
end

function testParallelResumeAndWriteOnce(testCase)
verifyEqual(testCase, testCase.TestData.PrecreatedInfoAfter.bytes, ...
    testCase.TestData.PrecreatedInfo.bytes);
verifyEqual(testCase, testCase.TestData.PrecreatedInfoAfter.datenum, ...
    testCase.TestData.PrecreatedInfo.datenum);
verifyEqual(testCase, testCase.TestData.DirectoryAfterResume, ...
    testCase.TestData.DirectoryBeforeResume);
for index = 1:numel(testCase.TestData.ResumeSummaries)
    summary = testCase.TestData.ResumeSummaries{index};
    verifyEqual(testCase, summary.TotalNewRuns, 0);
    verifyTrue(testCase, summary.AllSelectedRunsCompleted);
    verifyTrue(testCase, summary.AllShardsSucceeded);
end
randomSummary = testCase.TestData.ParallelSummaries{1};
verifyEqual(testCase, randomSummary.TotalNewRuns, 1);
verifyTrue(testCase, ismember(testCase.TestData.PrecreatedRunId, ...
    testCase.TestData.RandomRunIds));
end

function testParallelOrchestrationRestoresCallerRNG(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
rng(84291, 'twister');
rand(1, 9);
stateBefore = rng();
summary = run_bbob_noisy_tier_c_optimisation_parallel( ...
    directory, testCase.TestData.SourceCommit, "RandomSearch", 2, ...
    'MaxNewRunsPerShard', 0, ...
    'ExecutionManifest', testCase.TestData.ReadinessManifest);
verifyEqual(testCase, rng(), stateBefore);
verifyEqual(testCase, summary.TotalNewRuns, 0);
verifyEqual(testCase, summary.TotalSelectedRuns, 2);
end

function testShardFailureIsReported(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
invalidManifest = localReadinessManifest( ...
    testCase.TestData.ReadinessManifest, 1, ...
    "bbob-noisy-tier-c-readiness-invalid-parallel-v1");
invalidManifest.Runs.Dimension(:) = 99;
summary = run_bbob_noisy_tier_c_optimisation_parallel( ...
    directory, testCase.TestData.SourceCommit, ...
    invalidManifest.Runs.SolverName, 2, ...
    'ExecutionManifest', invalidManifest);

verifyFalse(testCase, summary.AllShardsSucceeded);
verifyTrue(testCase, summary.HasShardErrors);
verifyEqual(testCase, summary.ErrorShardIndices, 1);
verifyEqual(testCase, summary.ShardStatus.State(1), ...
    "orchestration-error");
verifyEqual(testCase, summary.ShardStatus.ErrorIdentifier(1), ...
    "SBSO:BBOBNoisyTierC:ManifestConditionMismatch");
verifyEqual(testCase, summary.TotalNewRuns, 0);
verifyEmpty(testCase, dir(fullfile(directory, 'runs', '*.mat')));
end

function testInvalidParallelOptionsFailBeforePersistence(testCase)
sourceCommit = testCase.TestData.SourceCommit;
directory = tempname();
verifyError(testCase, @() ...
    run_bbob_noisy_tier_c_optimisation_parallel( ...
    directory, sourceCommit, "UnknownSolver", 2), ...
    'SBSO:BBOBNoisyTierC:InvalidSolverFilter');
verifyError(testCase, @() ...
    run_bbob_noisy_tier_c_optimisation_parallel( ...
    directory, sourceCommit, "RandomSearch", 0), ...
    'SBSO:BBOBNoisyTierC:InvalidWorkerCount');
verifyError(testCase, @() ...
    run_bbob_noisy_tier_c_optimisation_parallel( ...
    directory, sourceCommit, "RandomSearch", 17), ...
    'SBSO:BBOBNoisyTierC:InvalidWorkerCount');
verifyError(testCase, @() ...
    run_bbob_noisy_tier_c_optimisation_parallel( ...
    directory, sourceCommit, "RandomSearch", 2, ...
    'MaxNewRunsPerShard', -1), ...
    'SBSO:BBOBNoisyTierC:InvalidMaxNewRunsPerShard');
verifyFalse(testCase, isfolder(directory));
end

function record = localScientificRecord(record)
record = localRemoveEngineeringTiming(record);
end

function archive = localScientificArchive(archive)
archive = localRemoveEngineeringTiming(archive);
end

function value = localRemoveEngineeringTiming(value)
engineeringFields = {'runtimeSeconds', 'createdAt', 'updatedAt', 'timestamp'};
if isa(value, 'RandStream')
    value = localRandStreamState(value);
elseif isstruct(value)
    present = intersect(fieldnames(value), engineeringFields, 'stable');
    if ~isempty(present)
        value = rmfield(value, present);
    end
    for index = 1:numel(value)
        fields = fieldnames(value(index));
        for fieldIndex = 1:numel(fields)
            field = fields{fieldIndex};
            value(index).(field) = ...
                localRemoveEngineeringTiming(value(index).(field));
        end
    end
elseif iscell(value)
    for index = 1:numel(value)
        value{index} = localRemoveEngineeringTiming(value{index});
    end
end
end

function state = localRandStreamState(stream)
propertyNames = [ ...
    "Type", "Seed", "State", "Substream", "StreamIndex", ...
    "NumStreams", "NormalTransform", "Antithetic", "FullPrecision"];
state = struct();
for index = 1:numel(propertyNames)
    propertyName = propertyNames(index);
    if isprop(stream, propertyName)
        state.(propertyName) = stream.(propertyName);
    end
end
end

function localRequireSuccessfulShards(summary)
if summary.AllShardsSucceeded
    return;
end
failed = summary.ShardStatus(~summary.ShardStatus.Succeeded, :);
details = failed.State + ":" + failed.ErrorIdentifier + ":" + ...
    failed.ErrorMessage;
error('SBSO:BBOBNoisyTierC:ParallelReadinessFailed', ...
    'Parallel readiness shard failure: %s', strjoin(details, ' | '));
end

function records = localLoadRecords(directory, runIds)
records = cell(numel(runIds), 1);
for index = 1:numel(runIds)
    stored = load(fullfile(directory, 'runs', ...
        char(runIds(index) + ".mat")), 'tierCRunRecord');
    records{index} = stored.tierCRunRecord;
end
end

function manifest = localReadinessManifest( ...
        baseManifest, rowIndices, manifestId)
runs = baseManifest.Runs(rowIndices, :);
studyId = "bbob-noisy-tier-c-readiness";
runs.StudyId(:) = studyId;
runs.ManifestId(:) = manifestId;

simulationRows = ismember( ...
    baseManifest.RNGBlockManifest.BlockId, ...
    runs.SimulationRNGBlockId);
blocks = baseManifest.RNGBlockManifest(simulationRows, :);
controlBlocks = baseManifest.RNGBlockManifest( ...
    baseManifest.RNGBlockManifest.AllocationKind == ...
        "solver-control-block", :);
controlBlocks = controlBlocks(ismember( ...
    controlBlocks.Role, unique(runs.SolverControlRole)), :);
for index = 1:height(controlBlocks)
    solverRows = runs.SolverControlRole == controlBlocks.Role(index);
    controlBlocks.BlockStart(index) = ...
        min(runs.SolverControlSeed(solverRows));
    controlBlocks.BlockLength(index) = sum(solverRows);
    controlBlocks.PlannedContextCount(index) = sum(solverRows);
end
blocks = [blocks; controlBlocks];
blocks.StudyId(:) = studyId;
blocks.StudyVersion(:) = "parallel-readiness-v1";
preflight = sbso.rng.preflightFiniteStudyRNGBlocks( ...
    blocks, baseManifest.RoleRegistry);

manifest = baseManifest;
manifest.StudyId = studyId;
manifest.StudyVersion = "parallel-readiness-v1";
manifest.ManifestId = manifestId;
manifest.RunCount = height(runs);
manifest.TotalOptimisationReplications = sum(runs.BudgetReplications);
manifest.Runs = runs;
manifest.RNGBlockManifest = blocks;
manifest.RNGPreflight = preflight;
end

function signature = localDirectorySignature(root)
manifest = dir(fullfile(root, 'optimisation-manifest.mat'));
runs = dir(fullfile(root, 'runs', '*.mat'));
Name = ["optimisation-manifest.mat"; string({runs.name}).'];
Bytes = [manifest.bytes; [runs.bytes].'];
Modified = [manifest.datenum; [runs.datenum].'];
signature = table(Name, Bytes, Modified);
end

function localRemoveDirectory(pathValue)
if isfolder(pathValue)
    rmdir(pathValue, 's');
end
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
