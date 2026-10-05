function tests = testBBOBNoisyTierCExecutionInfrastructure
%TESTBBOBNOISYTIERCEXECUTIONINFRASTRUCTURE Verify Tier-C readiness.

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

sourceCommit = "966299b9c1cc29915bf4feadaf9a8208d1d909b1";
manifest = bbobNoisyTierCOptimisationManifest(sourceCommit);
readinessManifest = localReadinessManifest( ...
    manifest, 1:4, "bbob-noisy-tier-c-readiness-four-solver-v1");
readinessRows = readinessManifest.Runs;
readinessRecords = cell(4, 1);
for index = 1:4
    readinessRecords{index} = ...
        run_bbob_noisy_tier_c_optimisation_run( ...
        readinessRows(index, :));
end

testCase.TestData.SourceCommit = sourceCommit;
testCase.TestData.Manifest = manifest;
testCase.TestData.ReadinessManifest = readinessManifest;
testCase.TestData.ReadinessRows = readinessRows;
testCase.TestData.ReadinessRecords = readinessRecords;
end

function testStrictValidatorAcceptsAllFourSolvers(testCase)
rows = testCase.TestData.ReadinessRows;
records = testCase.TestData.ReadinessRecords;
callerRng = rng();
for index = 1:numel(records)
    validated = validate_bbob_noisy_tier_c_run_record( ...
        records{index}, rows(index, :));
    verifyEqual(testCase, validated, records{index});
end
verifyEqual(testCase, rng(), callerRng);
end

function testManifestCardinalityOrderingAndDeterminism(testCase)
manifest = testCase.TestData.Manifest;
runs = manifest.Runs;
callerRng = rng();
repeated = bbobNoisyTierCOptimisationManifest( ...
    testCase.TestData.SourceCommit);

verifyEqual(testCase, height(runs), 2880);
verifyEqual(testCase, runs.RunOrdinal, (1:2880).');
verifyEqual(testCase, numel(unique(runs.RunId)), 2880);
verifyEqual(testCase, unique(runs.FunctionId, 'stable').', ...
    [101, 105, 113, 117, 119, 123, 125, 129]);
verifyEqual(testCase, unique(runs.Dimension, 'stable').', ...
    [2, 3, 5, 10, 20, 40]);
verifyEqual(testCase, unique(runs.InstanceId, 'stable').', 1:5);
verifyEqual(testCase, unique(runs.MacroreplicationIndex, 'stable').', ...
    1:3);
verifyEqual(testCase, unique(runs.SolverName, 'stable'), [ ...
    "RandomSearch"; "ArchiveBandSearch"; "SPSA"; ...
    "GaussianProcessBO"]);
verifyEqual(testCase, unique(runs.SourceCommit), ...
    testCase.TestData.SourceCommit);
verifyEqual(testCase, unique(runs.ProtocolId), ...
    "bbob-noisy-tier-c-protocol-v2");
verifyEqual(testCase, manifest.StudyVersion, "official-optimisation-v2");
verifyEqual(testCase, manifest.ManifestId, ...
    "bbob-noisy-tier-c-optimisation-manifest-v2-966299b9c1cc");
verifyEqual(testCase, repeated, manifest);
verifyEqual(testCase, rng(), callerRng);
verifyFalse(testCase, manifest.OfficialOptimisationExecuted);
verifyFalse(testCase, manifest.OfficialValidationExecuted);
end

function testBudgetsAndCheckpointArithmetic(testCase)
runs = testCase.TestData.Manifest.Runs;
dimensions = [2, 3, 5, 10, 20, 40];
budgets = [128, 192, 320, 640, 640, 640];
checkpoints = [ ...
    32, 64, 128; ...
    48, 96, 192; ...
    80, 160, 320; ...
    160, 320, 640; ...
    160, 320, 640; ...
    160, 320, 640];
for index = 1:numel(dimensions)
    rows = runs.Dimension == dimensions(index);
    verifyEqual(testCase, unique(runs.BudgetReplications(rows)), ...
        budgets(index));
    verifyEqual(testCase, ...
        unique(runs.Checkpoint25Replications(rows)), ...
        checkpoints(index, 1));
    verifyEqual(testCase, ...
        unique(runs.Checkpoint50Replications(rows)), ...
        checkpoints(index, 2));
    verifyEqual(testCase, ...
        unique(runs.Checkpoint100Replications(rows)), ...
        checkpoints(index, 3));
end
verifyEqual(testCase, sum(runs.BudgetReplications), 1228800);
verifyEqual(testCase, ...
    mod(runs.Checkpoint25Replications, ...
        runs.AtomicActionReplicationCost), zeros(height(runs), 1));
verifyEqual(testCase, ...
    mod(runs.Checkpoint50Replications, ...
        runs.AtomicActionReplicationCost), zeros(height(runs), 1));
end

function testRNGAllocationAndCompactPreflight(testCase)
manifest = testCase.TestData.Manifest;
runs = manifest.Runs;
simulationEnd = runs.SimulationBlockStart + ...
    runs.BudgetReplications - 1;

verifyTrue(testCase, manifest.RNGPreflight.Passed);
verifyEqual(testCase, ...
    manifest.RNGPreflight.Summary.IndependentIntervalOverlaps, 0);
verifyGreaterThanOrEqual(testCase, min(runs.SimulationBlockStart), 0);
verifyLessThanOrEqual(testCase, max(simulationEnd), 2^30 - 1);
verifyEqual(testCase, max(simulationEnd) + 1, 1228800);
verifyEqual(testCase, height(manifest.RNGBlockManifest), 2884);
verifyEqual(testCase, sum( ...
    manifest.RNGBlockManifest.AllocationKind == "simulation-block"), 2880);

allControlSeeds = zeros(0, 1);
for solverName = unique(runs.SolverName, 'stable').'
    rows = runs.SolverName == solverName;
    seeds = runs.SolverControlSeed(rows);
    verifyEqual(testCase, numel(seeds), 720);
    verifyEqual(testCase, numel(unique(seeds)), 720);
    allControlSeeds = [allControlSeeds; seeds]; %#ok<AGROW>
end
verifyEqual(testCase, numel(unique(allControlSeeds)), 2880);
verifyGreaterThanOrEqual(testCase, min(allControlSeeds), 3 * 2^30);
verifyLessThanOrEqual(testCase, max(allControlSeeds), 2^32 - 1);
end

function testSolverFamilyAndShardPartitions(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
runs = testCase.TestData.Manifest.Runs;
solverNames = [ ...
    "RandomSearch"; ...
    "ArchiveBandSearch"; ...
    "SPSA"; ...
    "GaussianProcessBO"];
allSelectedOrdinals = zeros(0, 1);

for solverIndex = 1:numel(solverNames)
    solverName = solverNames(solverIndex);
    familyRows = runs.SolverName == solverName;
    familyOrdinals = runs.RunOrdinal(familyRows);
    familySummary = run_bbob_noisy_tier_c_optimisation( ...
        directory, testCase.TestData.SourceCommit, ...
        'MaxNewRuns', 0, 'SolverFilter', solverName);
    verifyEqual(testCase, familySummary.EligibleRunCount, 720);
    verifyEqual(testCase, familySummary.SelectedShardRunCount, 720);
    verifyEqual(testCase, familySummary.SelectedRunOrdinals, ...
        familyOrdinals);
    verifyEqual(testCase, familySummary.SelectedEligibleRanks, ...
        (1:720).');

    shardOrdinals = zeros(0, 1);
    for shardIndex = 1:16
        shardSummary = run_bbob_noisy_tier_c_optimisation( ...
            directory, testCase.TestData.SourceCommit, ...
            'MaxNewRuns', 0, 'SolverFilter', solverName, ...
            'ShardCount', 16, 'ShardIndex', shardIndex);
        expectedRanks = (shardIndex:16:720).';
        verifyEqual(testCase, shardSummary.EligibleRunCount, 720);
        verifyEqual(testCase, shardSummary.SelectedShardRunCount, 45);
        verifyEqual(testCase, shardSummary.SelectedEligibleRanks, ...
            expectedRanks);
        verifyEqual(testCase, shardSummary.SelectedRunOrdinals, ...
            familyOrdinals(expectedRanks));
        verifyEqual(testCase, shardSummary.SelectedRunIds, ...
            runs.RunId(familyRows & ismember( ...
                runs.RunOrdinal, familyOrdinals(expectedRanks))));
        shardOrdinals = [ ...
            shardOrdinals; shardSummary.SelectedRunOrdinals]; %#ok<AGROW>
    end
    verifyEqual(testCase, numel(unique(shardOrdinals)), 720);
    verifyEqual(testCase, sort(shardOrdinals), sort(familyOrdinals));
    allSelectedOrdinals = [ ...
        allSelectedOrdinals; familyOrdinals]; %#ok<AGROW>
end

verifyEqual(testCase, numel(unique(allSelectedOrdinals)), 2880);
verifyEqual(testCase, sort(allSelectedOrdinals), (1:2880).');
end

function testScientificIdentityInvariantAcrossSelection(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
manifest = testCase.TestData.Manifest;
runs = manifest.Runs;

allSummary = run_bbob_noisy_tier_c_optimisation( ...
    directory, testCase.TestData.SourceCommit, 'MaxNewRuns', 0);
familySummary = run_bbob_noisy_tier_c_optimisation( ...
    directory, testCase.TestData.SourceCommit, ...
    'MaxNewRuns', 0, 'SolverFilter', "SPSA");
shardSummary = run_bbob_noisy_tier_c_optimisation( ...
    directory, testCase.TestData.SourceCommit, ...
    'MaxNewRuns', 0, 'SolverFilter', "SPSA", ...
    'ShardCount', 16, 'ShardIndex', 7);
stored = load(allSummary.ManifestPath, 'optimisationManifest');

verifyEqual(testCase, stored.optimisationManifest, manifest);
verifyEqual(testCase, allSummary.SelectedRunOrdinals, (1:2880).');
verifyEqual(testCase, familySummary.SelectedRunOrdinals, ...
    runs.RunOrdinal(runs.SolverName == "SPSA"));
selectedRows = ismember(runs.RunOrdinal, ...
    shardSummary.SelectedRunOrdinals);
scientificFields = { ...
    'RunOrdinal', 'RunId', 'FunctionId', 'Dimension', 'InstanceId', ...
    'MacroreplicationIndex', 'SolverName', 'BudgetReplications', ...
    'Checkpoint25Replications', 'Checkpoint50Replications', ...
    'Checkpoint100Replications', 'SimulationRNGRole', ...
    'SimulationRNGBlockId', 'SimulationBlockStart', ...
    'SimulationExpectedFirstSeed', 'SimulationExpectedLastSeed', ...
    'SimulationRNGProtocolId', 'SimulationSeedDerivationId', ...
    'SolverControlRole', 'SolverControlBlockId', 'SolverControlSeed', ...
    'SolverControlSeedDerivationId'};
verifyEqual(testCase, ...
    stored.optimisationManifest.Runs(selectedRows, scientificFields), ...
    runs(selectedRows, scientificFields));
verifyEqual(testCase, shardSummary.SelectedRunIds, ...
    runs.RunId(selectedRows));
verifyFalse(testCase, any(ismember( ...
    {'SolverFilter', 'ShardCount', 'ShardIndex', 'EligibleRank'}, ...
    runs.Properties.VariableNames)));
end

function testSelectedShardExecutionResumeAndWriteOnce(testCase)
baseManifest = testCase.TestData.Manifest;
readinessManifest = localReadinessManifest( ...
    baseManifest, [2, 5, 1], ...
    "bbob-noisy-tier-c-readiness-selection-v1");
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));

first = run_bbob_noisy_tier_c_optimisation( ...
    directory, testCase.TestData.SourceCommit, ...
    'ExecutionManifest', readinessManifest, ...
    'SolverFilter', "RandomSearch", ...
    'ShardCount', 2, 'ShardIndex', 1, 'MaxNewRuns', 1);
verifyEqual(testCase, first.TotalRuns, 3);
verifyEqual(testCase, first.EligibleRunCount, 2);
verifyEqual(testCase, first.SelectedShardRunCount, 1);
verifyEqual(testCase, first.SelectedRunOrdinals, 1);
verifyEqual(testCase, first.SelectedEligibleRanks, 1);
verifyEqual(testCase, first.SelectedNewRuns, 1);
verifyEqual(testCase, first.SelectedCompletedRuns, 1);
verifyEqual(testCase, first.SelectedMissingRuns, 0);
verifyEqual(testCase, first.StatusScope, "selected-rows");
verifyFalse(testCase, first.WholeStudyStatusAvailable);
verifyTrue(testCase, isnan(first.CompletedRuns));
verifyTrue(testCase, isnan(first.AllRunsCompleted));

firstRow = find(readinessManifest.Runs.RunOrdinal == 1);
secondRow = find(readinessManifest.Runs.RunOrdinal == 5);
unselectedRow = find(readinessManifest.Runs.RunOrdinal == 2);
firstPath = fullfile(directory, 'runs', char( ...
    readinessManifest.Runs.RunId(firstRow) + ".mat"));
secondPath = fullfile(directory, 'runs', char( ...
    readinessManifest.Runs.RunId(secondRow) + ".mat"));
unselectedPath = fullfile(directory, 'runs', char( ...
    readinessManifest.Runs.RunId(unselectedRow) + ".mat"));
verifyTrue(testCase, isfile(firstPath));
verifyFalse(testCase, isfile(secondPath));
verifyFalse(testCase, isfile(unselectedPath));
firstInfo = dir(firstPath);

resumed = run_bbob_noisy_tier_c_optimisation( ...
    directory, testCase.TestData.SourceCommit, ...
    'ExecutionManifest', readinessManifest, ...
    'SolverFilter', "RandomSearch", ...
    'ShardCount', 2, 'ShardIndex', 1, 'MaxNewRuns', 1);
resumedInfo = dir(firstPath);
verifyEqual(testCase, resumed.SelectedNewRuns, 0);
verifyEqual(testCase, resumedInfo.bytes, firstInfo.bytes);
verifyEqual(testCase, resumedInfo.datenum, firstInfo.datenum);
verifyFalse(testCase, isfile(secondPath));
verifyFalse(testCase, isfile(unselectedPath));

second = run_bbob_noisy_tier_c_optimisation( ...
    directory, testCase.TestData.SourceCommit, ...
    'ExecutionManifest', readinessManifest, ...
    'SolverFilter', "RandomSearch", ...
    'ShardCount', 2, 'ShardIndex', 2, 'MaxNewRuns', 1);
verifyEqual(testCase, second.SelectedRunOrdinals, 5);
verifyEqual(testCase, second.SelectedEligibleRanks, 2);
verifyEqual(testCase, second.SelectedNewRuns, 1);
verifyEqual(testCase, second.SelectedCompletedRuns, 1);
verifyTrue(testCase, isnan(second.CompletedRuns));
verifyTrue(testCase, isnan(second.AllRunsCompleted));
verifyTrue(testCase, isfile(secondPath));
verifyFalse(testCase, isfile(unselectedPath));

firstStored = load(firstPath, 'tierCRunRecord');
secondStored = load(secondPath, 'tierCRunRecord');
verifyEqual(testCase, validate_bbob_noisy_tier_c_run_record( ...
    firstStored.tierCRunRecord, readinessManifest.Runs(firstRow, :)), ...
    firstStored.tierCRunRecord);
verifyEqual(testCase, validate_bbob_noisy_tier_c_run_record( ...
    secondStored.tierCRunRecord, readinessManifest.Runs(secondRow, :)), ...
    secondStored.tierCRunRecord);
end

function testSelectedValidationScopeAndCorruptionIsolation(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
manifest = testCase.TestData.ReadinessManifest;
records = testCase.TestData.ReadinessRecords;
localWriteReadinessStore(directory, manifest, records);

fullSummary = run_bbob_noisy_tier_c_optimisation( ...
    directory, testCase.TestData.SourceCommit, ...
    'ExecutionManifest', manifest, 'MaxNewRuns', 0);
verifyEqual(testCase, fullSummary.StatusScope, "whole-manifest");
verifyTrue(testCase, fullSummary.WholeStudyStatusAvailable);
verifyEqual(testCase, fullSummary.InspectedRunCount, 4);
verifyEqual(testCase, fullSummary.CompletedRuns, 4);
verifyEqual(testCase, fullSummary.FailedRuns, 0);
verifyEqual(testCase, fullSummary.RemainingRuns, 0);
verifyTrue(testCase, fullSummary.AllRowsHaveStatus);
verifyTrue(testCase, fullSummary.AllRunsCompleted);

randomRow = find(manifest.Runs.SolverName == "RandomSearch", 1);
archiveBandRow = find( ...
    manifest.Runs.SolverName == "ArchiveBandSearch", 1);
randomPath = fullfile(directory, 'runs', char( ...
    manifest.Runs.RunId(randomRow) + ".mat"));
archiveBandPath = fullfile(directory, 'runs', char( ...
    manifest.Runs.RunId(archiveBandRow) + ".mat"));
archiveBandInfo = dir(archiveBandPath);
tierCRunRecord = records{randomRow};
tierCRunRecord.RunId = "corrupt-run-identity";
save(randomPath, 'tierCRunRecord', '-v7.3');

selectedSummary = run_bbob_noisy_tier_c_optimisation( ...
    directory, testCase.TestData.SourceCommit, ...
    'ExecutionManifest', manifest, ...
    'SolverFilter', "ArchiveBandSearch", 'MaxNewRuns', 0);
archiveBandInfoAfter = dir(archiveBandPath);
verifyEqual(testCase, selectedSummary.StatusScope, "selected-rows");
verifyFalse(testCase, selectedSummary.WholeStudyStatusAvailable);
verifyEqual(testCase, selectedSummary.InspectedRunCount, 1);
verifyEqual(testCase, selectedSummary.SelectedCompletedRuns, 1);
verifyEqual(testCase, selectedSummary.SelectedFailedRuns, 0);
verifyEqual(testCase, selectedSummary.SelectedMissingRuns, 0);
verifyEqual(testCase, selectedSummary.SelectedResultPaths, ...
    string(archiveBandPath));
verifyEqual(testCase, selectedSummary.ResultPathScope, "selected-rows");
verifyTrue(testCase, isnan(selectedSummary.CompletedRuns));
verifyTrue(testCase, isnan(selectedSummary.FailedRuns));
verifyTrue(testCase, isnan(selectedSummary.RemainingRuns));
verifyTrue(testCase, isnan(selectedSummary.AllRowsHaveStatus));
verifyTrue(testCase, isnan(selectedSummary.AllRunsCompleted));
verifyEqual(testCase, archiveBandInfoAfter.bytes, archiveBandInfo.bytes);
verifyEqual(testCase, archiveBandInfoAfter.datenum, ...
    archiveBandInfo.datenum);

verifyError(testCase, @() run_bbob_noisy_tier_c_optimisation( ...
    directory, testCase.TestData.SourceCommit, ...
    'ExecutionManifest', manifest, ...
    'SolverFilter', "RandomSearch", 'MaxNewRuns', 0), ...
    'SBSO:BBOBNoisyTierC:StoredRunMismatch');
verifyError(testCase, @() run_bbob_noisy_tier_c_optimisation( ...
    directory, testCase.TestData.SourceCommit, ...
    'ExecutionManifest', manifest, 'MaxNewRuns', 0), ...
    'SBSO:BBOBNoisyTierC:StoredRunMismatch');
end

function testParallelMetadataOnlyResume(testCase)
backendAvailable = ~isempty(ver('parallel')) && ...
    license('test', 'Distrib_Computing_Toolbox') && ...
    exist('parpool', 'file') == 2;
assumeTrue(testCase, backendAvailable, ...
    'Parallel Computing Toolbox is unavailable.');
cluster = parcluster('local');
assumeGreaterThanOrEqual(testCase, cluster.NumWorkers, 2, ...
    'At least two local workers are required.');
existingPool = gcp('nocreate');
assumeTrue(testCase, isempty(existingPool) || ...
    existingPool.NumWorkers >= 2, ...
    'The existing parallel pool has fewer than two workers.');

manifest = testCase.TestData.ReadinessManifest;
records = testCase.TestData.ReadinessRecords;
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
localWriteReadinessStore(directory, manifest, records);
randomRow = find(manifest.Runs.SolverName == "RandomSearch", 1);
runPath = fullfile(directory, 'runs', char( ...
    manifest.Runs.RunId(randomRow) + ".mat"));
before = dir(runPath);

summary = run_bbob_noisy_tier_c_optimisation_parallel( ...
    directory, testCase.TestData.SourceCommit, "RandomSearch", 2, ...
    'MaxNewRunsPerShard', 0, ...
    'ExecutionManifest', manifest);
after = dir(runPath);

verifyTrue(testCase, summary.AllShardsSucceeded);
verifyTrue(testCase, summary.AllSelectedRunsCompleted);
verifyTrue(testCase, summary.PartitionsDisjoint);
verifyTrue(testCase, summary.PartitionsComplete);
verifyEqual(testCase, summary.TotalSelectedRuns, 1);
verifyEqual(testCase, summary.TotalNewRuns, 0);
verifyEqual(testCase, summary.TotalCompletedRuns, 1);
verifyEqual(testCase, summary.TotalFailedRuns, 0);
verifyEqual(testCase, summary.TotalMissingRuns, 0);
verifyEqual(testCase, summary.ShardStatus.SelectedRunCount, [1; 0]);
verifyEqual(testCase, summary.ShardStatus.CompletedRunCount, [1; 0]);
verifyEqual(testCase, before.bytes, after.bytes);
verifyEqual(testCase, before.datenum, after.datenum);
end

function testInvalidExecutionSelectionOptions(testCase)
directory = tempname();
sourceCommit = testCase.TestData.SourceCommit;

verifyError(testCase, @() run_bbob_noisy_tier_c_optimisation( ...
    directory, sourceCommit, 'SolverFilter', "UnknownSolver"), ...
    'SBSO:BBOBNoisyTierC:InvalidSolverFilter');
verifyError(testCase, @() run_bbob_noisy_tier_c_optimisation( ...
    directory, sourceCommit, 'ShardCount', 0), ...
    'SBSO:BBOBNoisyTierC:InvalidShardCount');
verifyError(testCase, @() run_bbob_noisy_tier_c_optimisation( ...
    directory, sourceCommit, 'ShardCount', 1.5), ...
    'SBSO:BBOBNoisyTierC:InvalidShardCount');
verifyError(testCase, @() run_bbob_noisy_tier_c_optimisation( ...
    directory, sourceCommit, 'ShardIndex', 0), ...
    'SBSO:BBOBNoisyTierC:InvalidShardIndex');
verifyError(testCase, @() run_bbob_noisy_tier_c_optimisation( ...
    directory, sourceCommit, 'ShardCount', 2, 'ShardIndex', 3), ...
    'SBSO:BBOBNoisyTierC:InvalidShardIndex');
verifyError(testCase, @() run_bbob_noisy_tier_c_optimisation( ...
    directory, sourceCommit, 'ShardIndex', 1.5), ...
    'SBSO:BBOBNoisyTierC:InvalidShardIndex');
verifyFalse(testCase, isfolder(directory));
end

function testFourSolverDispatcherReadiness(testCase)
rows = testCase.TestData.ReadinessRows;
records = testCase.TestData.ReadinessRecords;
for index = 1:numel(records)
    record = records{index};
    verifyEqual(testCase, record.Status, "completed", ...
        sprintf('%s: %s', record.FailureIdentifier, ...
        record.FailureMessage));
    verifyEqual(testCase, record.RunId, rows.RunId(index));
    verifyEqual(testCase, record.SolverName, rows.SolverName(index));
    verifyEqual(testCase, record.FunctionId, 101);
    verifyEqual(testCase, record.Dimension, 2);
    verifyEqual(testCase, record.InstanceId, 1);
    verifyEqual(testCase, ...
        record.ConfiguredBudgetReplications, 128);
    verifyEqual(testCase, ...
        record.ConsumedOptimisationReplications, 128);
    verifyEqual(testCase, ...
        record.ResidualOptimisationReplications, 0);
    verifyEqual(testCase, ...
        record.SolverControlRNGProvenance.Seed, ...
        rows.SolverControlSeed(index));
    verifyEqual(testCase, ...
        record.SimulationRNGProvenance.FirstObservedSeed, ...
        rows.SimulationExpectedFirstSeed(index));
    verifyEqual(testCase, ...
        record.SimulationRNGProvenance.LastObservedSeed, ...
        rows.SimulationExpectedLastSeed(index));
    verifyEqual(testCase, ...
        record.CheckpointRecommendations.CheckpointFraction, ...
        [0.25; 0.50; 1.00]);
    verifyEqual(testCase, ...
        record.CheckpointRecommendations.CheckpointReplications, ...
        [32; 64; 128]);
    verifyFalse(testCase, record.OfficialValidationPerformed);
    verifyEmpty(testCase, record.ValidationResult);
end
verifyTrue(testCase, ...
    records{4}.Environment.StatisticsBackendAvailable);
end

function testSolverNativeCheckpointSemantics(testCase)
records = testCase.TestData.ReadinessRecords;
randomCheckpoints = records{1}.CheckpointRecommendations;
absCheckpoints = records{2}.CheckpointRecommendations;
spsaCheckpoints = records{3}.CheckpointRecommendations;
gpboCheckpoints = records{4}.CheckpointRecommendations;

verifyEqual(testCase, unique(randomCheckpoints.RecommendationCriterion), ...
    "feasible-min-objective-prefix");
verifyEqual(testCase, unique(absCheckpoints.RecommendationCriterion), ...
    "feasible-min-objective-prefix");
verifyFalse(testCase, any(spsaCheckpoints.RecommendationEvaluated));
verifyEqual(testCase, unique(spsaCheckpoints.RecommendationCriterion), ...
    "final-iterate-at-checkpoint");
verifyTrue(testCase, all(isnan(spsaCheckpoints.ObjectiveEstimate)));
verifyEqual(testCase, unique(gpboCheckpoints.RecommendationCriterion), ...
    "min-visited-upper-confidence-interval");
verifyEqual(testCase, ...
    gpboCheckpoints.RecommendationOptimisationReplicationsUsed, ...
    gpboCheckpoints.CheckpointReplications);
verifyTrue(testCase, all( ...
    gpboCheckpoints.RecommendationEvaluationIndex * 8 <= ...
    gpboCheckpoints. ...
        RecommendationOptimisationReplicationsUsed));
end

function testDefaultExtractionPreservesCheckpointEvidence(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
manifest = testCase.TestData.ReadinessManifest;
records = testCase.TestData.ReadinessRecords;
localWriteReadinessStore(directory, manifest, records);
directoryBefore = localDirectorySignature(directory);
rng(91827, 'twister');
rand(1, 6);
callerState = rng();

recommendations = extract_bbob_noisy_tier_c_recommendations(directory);

verifyEqual(testCase, rng(), callerState);
verifyEqual(testCase, localDirectorySignature(directory), directoryBefore);
verifyEqual(testCase, height(recommendations), 12);
for runIndex = 1:numel(records)
    extracted = recommendations( ...
        recommendations.RunId == records{runIndex}.RunId, :);
    checkpoints = records{runIndex}.CheckpointRecommendations;
    verifyEqual(testCase, extracted.CheckpointFraction, ...
        checkpoints.CheckpointFraction);
    verifyEqual(testCase, extracted.CheckpointReplications, ...
        checkpoints.CheckpointReplications);
    verifyEqual(testCase, extracted.RecommendationX, ...
        checkpoints.RecommendationX);
    verifyEqual(testCase, extracted.RecommendationXKey, ...
        checkpoints.RecommendationXKey);
    verifyEqual(testCase, extracted.RecommendationEvaluated, ...
        checkpoints.RecommendationEvaluated);
    verifyEqual(testCase, extracted.ObjectiveEstimate, ...
        checkpoints.ObjectiveEstimate);
    verifyEqual(testCase, extracted.ObjectiveHalfWidth, ...
        checkpoints.ObjectiveHalfWidth);
    verifyEqual(testCase, extracted.RecommendationCriterion, ...
        checkpoints.RecommendationCriterion);
    verifyEqual(testCase, extracted.RecommendationCriterionValue, ...
        checkpoints.RecommendationCriterionValue);
    verifyEqual(testCase, extracted.RecommendationEvaluationIndex, ...
        checkpoints.RecommendationEvaluationIndex);
    verifyEqual(testCase, ...
        extracted.RecommendationOptimisationReplicationsUsed, ...
        checkpoints.RecommendationOptimisationReplicationsUsed);
end
spsa = recommendations.SolverName == "SPSA";
verifyEqual(testCase, sum(spsa), 3);
verifyFalse(testCase, any(recommendations.RecommendationEvaluated(spsa)));
verifyEqual(testCase, ...
    unique(recommendations.RecommendationCriterion(spsa)), ...
    "final-iterate-at-checkpoint");
verifyTrue(testCase, all(isnan( ...
    recommendations.ObjectiveEstimate(spsa))));
end

function testStreamingCheckpointResumeEquivalent(testCase)
evidenceDirectory = tempname();
uninterruptedOutput = tempname();
resumedOutput = tempname();
directories = [string(evidenceDirectory), ...
    string(uninterruptedOutput), string(resumedOutput)];
for index = 1:numel(directories)
    addTeardown(testCase, @() localRemoveDirectory(directories(index)));
end
localWriteReadinessStore(evidenceDirectory, ...
    testCase.TestData.ReadinessManifest, ...
    testCase.TestData.ReadinessRecords);

uninterrupted = extract_bbob_noisy_tier_c_recommendations( ...
    evidenceDirectory, 'OutputDirectory', uninterruptedOutput, ...
    'CheckpointEvery', 2);
uninterruptedArtifact = fullfile(uninterruptedOutput, ...
    'bbob-noisy-tier-c-recommendations.mat');
verifyTrue(testCase, isfile(uninterruptedArtifact));
verifyFalse(testCase, isfile(fullfile(uninterruptedOutput, ...
    'bbob-noisy-tier-c-recommendations.checkpoint.mat')));

mkdir(resumedOutput);
blockingFinalPath = fullfile(resumedOutput, ...
    'bbob-noisy-tier-c-recommendations.mat');
mkdir(blockingFinalPath);
saveFailed = false;
try
    extract_bbob_noisy_tier_c_recommendations( ...
        evidenceDirectory, 'OutputDirectory', resumedOutput, ...
        'Resume', true, 'CheckpointEvery', 1);
catch exception
    saveFailed = true;
    verifyNotEmpty(testCase, exception.identifier);
end
verifyTrue(testCase, saveFailed, ...
    'The blocking final path should interrupt saving.');

checkpointPath = fullfile(resumedOutput, ...
    'bbob-noisy-tier-c-recommendations.checkpoint.mat');
verifyTrue(testCase, isfile(checkpointPath));
checkpointContents = whos('-file', checkpointPath);
variables = string({checkpointContents.name});
verifyEqual(testCase, variables, "extractionCheckpoint");
stored = load(checkpointPath, 'extractionCheckpoint');
checkpoint = stored.extractionCheckpoint;
verifyEqual(testCase, checkpoint.NextRunIndex, 5);
verifyEqual(testCase, checkpoint.CanonicalRunIds, ...
    testCase.TestData.ReadinessManifest.Runs.RunId);
verifyFalse(testCase, isfield(checkpoint, 'tierCRunRecord'));
verifyFalse(testCase, isfield(checkpoint.State, 'tierCRunRecord'));
verifyEqual(testCase, size(checkpoint.State.RunId, 1), 12);

extractorPath = fullfile(localRepoRoot(), 'examples', 'bbobNoisy', ...
    'extract_bbob_noisy_tier_c_recommendations.m');
source = string(fileread(extractorPath));
verifyFalse(testCase, contains(source, "records = cell("));
verifyTrue(testCase, contains(source, "clear record;"));

rmdir(blockingFinalPath);
resumed = extract_bbob_noisy_tier_c_recommendations( ...
    evidenceDirectory, 'OutputDirectory', resumedOutput, ...
    'Resume', true, 'CheckpointEvery', 1);
verifyEqual(testCase, resumed, uninterrupted);
verifyFalse(testCase, isfile(checkpointPath));
resumedArtifact = fullfile(resumedOutput, ...
    'bbob-noisy-tier-c-recommendations.mat');
verifyTrue(testCase, isfile(resumedArtifact));
saved = load(resumedArtifact, 'recommendations');
verifyEqual(testCase, saved.recommendations, uninterrupted);
end

function testFrozenLedgerModeIsOfficialOnlyAndBypassesAudit(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
localWriteReadinessStore(directory, ...
    testCase.TestData.ReadinessManifest, ...
    testCase.TestData.ReadinessRecords);
binding = ...
    "A714B659B51838B33B635E468ABB9222CCE5EAD9382BD1FD86ADBAEFD7900CB8";

verifyError(testCase, @() ...
    extract_bbob_noisy_tier_c_recommendations( ...
        directory, 'VerificationMode', 'frozen-ledger', ...
        'OptimisationLedgerSHA256', binding), ...
    'SBSO:BBOBNoisyTierC:FrozenManifestMismatch');
verifyError(testCase, @() ...
    extract_bbob_noisy_tier_c_recommendations( ...
        directory, 'VerificationMode', 'frozen-ledger', ...
        'OptimisationLedgerSHA256', repmat('B', 1, 64)), ...
    'SBSO:BBOBNoisyTierC:InvalidFrozenLedgerSHA256');

extractorPath = fullfile(localRepoRoot(), 'examples', 'bbobNoisy', ...
    'extract_bbob_noisy_tier_c_recommendations.m');
source = string(fileread(extractorPath));
verifyEqual(testCase, count(source, ...
    "audit_bbob_noisy_tier_c_optimisation("), 1);
verifyTrue(testCase, contains(source, ...
    "if options.VerificationMode == ""full-audit"""));
verifyTrue(testCase, contains(source, ...
    "localFrozenLedgerRecords( ..."));
end

function testFrozenLedgerRejectsManifestAndRunTopologyCorruption(testCase)
sourceCommit = "43dc6c36856fe513ae0460b6f9bff734f82d42cb";
binding = ...
    "A714B659B51838B33B635E468ABB9222CCE5EAD9382BD1FD86ADBAEFD7900CB8";
manifest = bbobNoisyTierCOptimisationManifest(sourceCommit);

modifiedDirectory = tempname();
missingDirectory = tempname();
extraDirectory = tempname();
identityDirectory = tempname();
directories = [string(modifiedDirectory), string(missingDirectory), ...
    string(extraDirectory), string(identityDirectory)];
for index = 1:numel(directories)
    addTeardown(testCase, @() localRemoveDirectory(directories(index)));
end

modifiedManifest = manifest;
modifiedManifest.ManifestId = "modified-manifest-identity";
modifiedManifest.Runs.ManifestId(:) = modifiedManifest.ManifestId;
localWriteManifestStore(modifiedDirectory, modifiedManifest);
verifyError(testCase, @() localFrozenExtraction( ...
    modifiedDirectory, binding), ...
    'SBSO:BBOBNoisyTierC:FrozenManifestMismatch');

localWriteManifestStore(missingDirectory, manifest);
localWriteSyntheticFrozenLedger( ...
    missingDirectory, manifest, "LengthBytes", false);
verifyError(testCase, @() localFrozenExtraction( ...
    missingDirectory, binding), ...
    'SBSO:BBOBNoisyTierC:IncompleteFrozenEvidence');

localWriteManifestStore(extraDirectory, manifest);
localWriteSyntheticFrozenLedger( ...
    extraDirectory, manifest, "LengthBytes", false);
unexpectedPayload = true;
save(fullfile(extraDirectory, 'runs', 'unexpected.mat'), ...
    'unexpectedPayload', '-v7.3');
verifyError(testCase, @() localFrozenExtraction( ...
    extraDirectory, binding), ...
    'SBSO:BBOBNoisyTierC:UnknownResultFile');

localWriteManifestStore(identityDirectory, manifest);
localWriteSyntheticFrozenLedger( ...
    identityDirectory, manifest, "LengthBytes", false);
tierCRunRecord = testCase.TestData.ReadinessRecords{1};
row = manifest.Runs(1, :);
identityFields = [ ...
    "SchemaVersion", "StudyId", "ProtocolId", "ManifestId", ...
    "SourceCommit", "RunOrdinal", "RunId", "FunctionId", ...
    "Dimension", "InstanceId", "MacroreplicationIndex", ...
    "SolverName"];
for fieldIndex = 1:numel(identityFields)
    fieldName = identityFields(fieldIndex);
    tierCRunRecord.(fieldName) = row.(fieldName);
end
tierCRunRecord.RunId = "wrong-run-identity";
save(fullfile(identityDirectory, 'runs', ...
    char(row.RunId + ".mat")), 'tierCRunRecord', '-v7.3');
verifyError(testCase, @() localFrozenExtraction( ...
    identityDirectory, binding), ...
    'SBSO:BBOBNoisyTierC:FrozenRunMismatch');
end

function testFrozenLedgerSchemaAndPathNormalization(testCase)
sourceCommit = "43dc6c36856fe513ae0460b6f9bff734f82d42cb";
binding = ...
    "A714B659B51838B33B635E468ABB9222CCE5EAD9382BD1FD86ADBAEFD7900CB8";
manifest = bbobNoisyTierCOptimisationManifest(sourceCommit);
slashDirectory = tempname();
backslashDirectory = tempname();
legacyDirectory = tempname();
directories = [string(slashDirectory), string(backslashDirectory), ...
    string(legacyDirectory)];
for index = 1:numel(directories)
    addTeardown(testCase, @() localRemoveDirectory(directories(index)));
end

localWriteManifestStore(slashDirectory, manifest);
localWriteSyntheticFrozenLedger( ...
    slashDirectory, manifest, "LengthBytes", false);
verifyError(testCase, @() localFrozenExtraction( ...
    slashDirectory, binding), ...
    'SBSO:BBOBNoisyTierC:IncompleteFrozenEvidence');

localWriteManifestStore(backslashDirectory, manifest);
localWriteSyntheticFrozenLedger( ...
    backslashDirectory, manifest, "LengthBytes", true);
verifyError(testCase, @() localFrozenExtraction( ...
    backslashDirectory, binding), ...
    'SBSO:BBOBNoisyTierC:IncompleteFrozenEvidence');

localWriteManifestStore(legacyDirectory, manifest);
localWriteSyntheticFrozenLedger( ...
    legacyDirectory, manifest, "Bytes", false);
verifyError(testCase, @() localFrozenExtraction( ...
    legacyDirectory, binding), ...
    'SBSO:BBOBNoisyTierC:FrozenLedgerMismatch');
end

function testManifestFirstPersistenceResumeAndExtraction(testCase)
baseManifest = testCase.TestData.Manifest;
readinessManifest = localReadinessManifest(baseManifest, 1);
partialDirectory = tempname();
uninterruptedDirectory = tempname();
addTeardown(testCase, @() localRemoveDirectory(partialDirectory));
addTeardown(testCase, @() localRemoveDirectory(uninterruptedDirectory));

initial = run_bbob_noisy_tier_c_optimisation( ...
    partialDirectory, testCase.TestData.SourceCommit, ...
    'MaxNewRuns', 0, ...
    'ExecutionManifest', readinessManifest);
verifyEqual(testCase, initial.TotalRuns, 1);
verifyEqual(testCase, initial.NewRuns, 0);
verifyEqual(testCase, initial.RemainingRuns, 1);
verifyTrue(testCase, isfile(initial.ManifestPath));

resumed = run_bbob_noisy_tier_c_optimisation( ...
    partialDirectory, testCase.TestData.SourceCommit, ...
    'MaxNewRuns', 1, ...
    'ExecutionManifest', readinessManifest);
verifyEqual(testCase, resumed.CompletedRuns, 1);
verifyEqual(testCase, resumed.NewRuns, 1);
verifyEqual(testCase, resumed.RemainingRuns, 0);
runPath = resumed.ResultPaths(1);
before = dir(runPath);
secondResume = run_bbob_noisy_tier_c_optimisation( ...
    partialDirectory, testCase.TestData.SourceCommit, ...
    'MaxNewRuns', 1, ...
    'ExecutionManifest', readinessManifest);
after = dir(runPath);
verifyEqual(testCase, secondResume.NewRuns, 0);
verifyEqual(testCase, after.bytes, before.bytes);
verifyEqual(testCase, after.datenum, before.datenum);

uninterrupted = run_bbob_noisy_tier_c_optimisation( ...
    uninterruptedDirectory, testCase.TestData.SourceCommit, ...
    'MaxNewRuns', Inf, ...
    'ExecutionManifest', readinessManifest);
verifyEqual(testCase, uninterrupted.CompletedRuns, 1);
resumedRecord = load(runPath, 'tierCRunRecord');
uninterruptedRecord = load( ...
    uninterrupted.ResultPaths(1), 'tierCRunRecord');
verifyEqual(testCase, ...
    resumedRecord.tierCRunRecord.RunId, ...
    uninterruptedRecord.tierCRunRecord.RunId);
verifyEqual(testCase, ...
    resumedRecord.tierCRunRecord.CheckpointRecommendations, ...
    uninterruptedRecord.tierCRunRecord.CheckpointRecommendations);
verifyEqual(testCase, ...
    resumedRecord.tierCRunRecord.SimulationRNGProvenance, ...
    uninterruptedRecord.tierCRunRecord.SimulationRNGProvenance);

audit = audit_bbob_noisy_tier_c_optimisation(partialDirectory);
verifyEqual(testCase, audit.CompletedRunCount, 1);
verifyEqual(testCase, audit.MissingRunCount, 0);
directoryBefore = localDirectorySignature(partialDirectory);
recommendations = extract_bbob_noisy_tier_c_recommendations( ...
    partialDirectory);
directoryAfter = localDirectorySignature(partialDirectory);
verifyEqual(testCase, height(recommendations), 3);
verifyEqual(testCase, recommendations.CheckpointFraction, ...
    [0.25; 0.50; 1.00]);
verifyEqual(testCase, unique(recommendations.RunId), ...
    readinessManifest.Runs.RunId);
verifyEqual(testCase, directoryAfter, directoryBefore);

verifyError(testCase, @() run_bbob_noisy_tier_c_optimisation( ...
    partialDirectory, repmat('0', 1, 40), ...
    'MaxNewRuns', 0, ...
    'ExecutionManifest', readinessManifest), ...
    'SBSO:BBOBNoisyTierC:InvalidExecutionManifest');
wrongProtocol = readinessManifest;
wrongProtocol.ProtocolId = "wrong-protocol";
verifyError(testCase, @() run_bbob_noisy_tier_c_optimisation( ...
    uninterruptedDirectory, testCase.TestData.SourceCommit, ...
    'MaxNewRuns', 0, 'ExecutionManifest', wrongProtocol), ...
    'SBSO:BBOBNoisyTierC:InvalidExecutionManifest');
wrongManifest = readinessManifest;
wrongManifest.ManifestId = "different-readiness-manifest";
wrongManifest.Runs.ManifestId(:) = wrongManifest.ManifestId;
verifyError(testCase, @() run_bbob_noisy_tier_c_optimisation( ...
    partialDirectory, testCase.TestData.SourceCommit, ...
    'MaxNewRuns', 0, 'ExecutionManifest', wrongManifest), ...
    'SBSO:BBOBNoisyTierC:ManifestMismatch');

corrupt = resumedRecord.tierCRunRecord;
corrupt.RunId = "corrupt-run-identity";
tierCRunRecord = corrupt;
save(runPath, 'tierCRunRecord', '-v7.3');
verifyError(testCase, @() ...
    audit_bbob_noisy_tier_c_optimisation(partialDirectory), ...
    'SBSO:BBOBNoisyTierC:StoredRunMismatch');
end

function testFutureValidationManifestArithmetic(testCase)
recommendations = localSyntheticRecommendations( ...
    testCase.TestData.Manifest);
callerRng = rng();
validationManifest = bbobNoisyTierCValidationManifest( ...
    recommendations, repmat('A', 1, 64));

verifyEqual(testCase, validationManifest.StudyVersion, ...
    "official-independent-validation-v2");
verifyEqual(testCase, validationManifest.ManifestId, ...
    "bbob-noisy-tier-c-validation-manifest-v2-966299b9c1cc-aaaaaaaaaaaa");
verifyTrue(testCase, all(validationManifest.RNGBlockManifest.StudyVersion == ...
    "official-independent-validation-v2"));
verifyEqual(testCase, validationManifest.EndpointRecordCount, 2880);
verifyEqual(testCase, validationManifest.ProgressRecordCount, 1440);
verifyEqual(testCase, validationManifest.RecordCount, 4320);
verifyEqual(testCase, ...
    validationManifest.TotalValidationReplications, 29491200);
verifyTrue(testCase, validationManifest.RNGPreflight.Passed);
verifyEqual(testCase, ...
    validationManifest.Records.ValidationDepth( ...
        validationManifest.Records.ValidationRole == "endpoint"), ...
    repmat(8192, 2880, 1));
verifyEqual(testCase, ...
    validationManifest.Records.ValidationDepth( ...
        validationManifest.Records.ValidationRole == "progress"), ...
    repmat(4096, 1440, 1));
progress = validationManifest.Records.ValidationRole == "progress";
verifyEqual(testCase, unique( ...
    validationManifest.Records.FunctionId(progress)).', ...
    [101, 105, 113, 129]);
verifyEqual(testCase, unique( ...
    validationManifest.Records.Dimension(progress)).', [2, 10, 40]);
verifyEqual(testCase, unique( ...
    validationManifest.Records.CheckpointFraction(progress)).', ...
    [0.25, 0.50]);
verifyFalse(testCase, validationManifest.OfficialValidationExecuted);
verifyEqual(testCase, rng(), callerRng);
end

function testCorruptedCheckpointDecisionIsRejected(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
manifest = testCase.TestData.ReadinessManifest;
records = testCase.TestData.ReadinessRecords;
localWriteReadinessStore(directory, manifest, records);
validAudit = audit_bbob_noisy_tier_c_optimisation(directory);
verifyEqual(testCase, validAudit.CompletedRunCount, 4);

runPath = fullfile(directory, 'runs', char( ...
    manifest.Runs.RunId(1) + ".mat"));
stored = load(runPath, 'tierCRunRecord');
tierCRunRecord = stored.tierCRunRecord;
tierCRunRecord.CheckpointRecommendations. ...
    RecommendationX{1}(1) = ...
    tierCRunRecord.CheckpointRecommendations. ...
    RecommendationX{1}(1) + 1;
save(runPath, 'tierCRunRecord', '-v7.3');

verifyError(testCase, @() ...
    audit_bbob_noisy_tier_c_optimisation(directory), ...
    'SBSO:BBOBNoisyTierC:StoredRunMismatch');
verifyError(testCase, @() ...
    extract_bbob_noisy_tier_c_recommendations(directory), ...
    'SBSO:BBOBNoisyTierC:StoredRunMismatch');
end

function testCorruptedGPBOCheckpointCriterionIsRejected(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
manifest = testCase.TestData.ReadinessManifest;
records = testCase.TestData.ReadinessRecords;
localWriteReadinessStore(directory, manifest, records);

gpboRow = find(manifest.Runs.SolverName == ...
    "GaussianProcessBO", 1, 'first');
runPath = fullfile(directory, 'runs', char( ...
    manifest.Runs.RunId(gpboRow) + ".mat"));
stored = load(runPath, 'tierCRunRecord');
tierCRunRecord = stored.tierCRunRecord;
tierCRunRecord.CheckpointRecommendations. ...
    RecommendationCriterion(2) = "corrupt-criterion";
save(runPath, 'tierCRunRecord', '-v7.3');

verifyError(testCase, @() ...
    audit_bbob_noisy_tier_c_optimisation(directory), ...
    'SBSO:BBOBNoisyTierC:StoredRunMismatch');
verifyError(testCase, @() ...
    extract_bbob_noisy_tier_c_recommendations(directory), ...
    'SBSO:BBOBNoisyTierC:StoredRunMismatch');
end

function testCorruptedInteriorRNGSeedIsRejected(testCase)
directory = tempname();
addTeardown(testCase, @() localRemoveDirectory(directory));
manifest = testCase.TestData.ReadinessManifest;
records = testCase.TestData.ReadinessRecords;
localWriteReadinessStore(directory, manifest, records);

runPath = fullfile(directory, 'runs', char( ...
    manifest.Runs.RunId(1) + ".mat"));
stored = load(runPath, 'tierCRunRecord');
tierCRunRecord = stored.tierCRunRecord;
batch = tierCRunRecord.ArchiveEvidence.records{1}.batches{1};
replacementSeed = batch.rngMetadata.seeds(3);
batch.rngMetadata.seeds(4) = replacementSeed;
batch.rngMetadata.contexts{4}.seed = replacementSeed;
batch.evaluationResult.rngMetadata.seeds(4) = replacementSeed;
batch.evaluationResult.rngMetadata.contexts{4}.seed = replacementSeed;
tierCRunRecord.ArchiveEvidence.records{1}.batches{1} = batch;
save(runPath, 'tierCRunRecord', '-v7.3');

verifyEqual(testCase, ...
    tierCRunRecord.SimulationRNGProvenance.FirstObservedSeed, ...
    manifest.Runs.SimulationExpectedFirstSeed(1));
verifyEqual(testCase, ...
    tierCRunRecord.SimulationRNGProvenance.LastObservedSeed, ...
    manifest.Runs.SimulationExpectedLastSeed(1));
verifyEqual(testCase, ...
    tierCRunRecord.SimulationRNGProvenance.ReplicationCount, 128);
verifyError(testCase, @() ...
    audit_bbob_noisy_tier_c_optimisation(directory), ...
    'SBSO:BBOBNoisyTierC:StoredRunMismatch');
verifyError(testCase, @() ...
    extract_bbob_noisy_tier_c_recommendations(directory), ...
    'SBSO:BBOBNoisyTierC:StoredRunMismatch');
end

function manifest = localReadinessManifest( ...
        baseManifest, rowIndices, manifestId)
if nargin < 3
    manifestId = "bbob-noisy-tier-c-readiness-persistence-v1";
end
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
blocks.StudyVersion(:) = "readiness-persistence-v1";
preflight = sbso.rng.preflightFiniteStudyRNGBlocks( ...
    blocks, baseManifest.RoleRegistry);

manifest = baseManifest;
manifest.StudyId = studyId;
manifest.StudyVersion = "readiness-persistence-v1";
manifest.ManifestId = manifestId;
manifest.RunCount = height(runs);
manifest.TotalOptimisationReplications = sum(runs.BudgetReplications);
manifest.Runs = runs;
manifest.RNGBlockManifest = blocks;
manifest.RNGPreflight = preflight;
end

function localWriteReadinessStore(directory, manifest, records)
mkdir(directory);
runDirectory = fullfile(directory, 'runs');
mkdir(runDirectory);
optimisationManifest = manifest;
save(fullfile(directory, 'optimisation-manifest.mat'), ...
    'optimisationManifest', '-v7.3');
for index = 1:numel(records)
    tierCRunRecord = records{index};
    runPath = fullfile(runDirectory, ...
        char(manifest.Runs.RunId(index) + ".mat"));
    save(runPath, 'tierCRunRecord', '-v7.3');
end
end

function localWriteManifestStore(directory, manifest)
mkdir(directory);
mkdir(fullfile(directory, 'runs'));
optimisationManifest = manifest;
save(fullfile(directory, 'optimisation-manifest.mat'), ...
    'optimisationManifest', '-v7.3');
end

function localWriteSyntheticFrozenLedger( ...
        directory, manifest, lengthHeader, useBackslashes)
separator = "/";
if useBackslashes
    separator = "\";
end
RelativePath = [ ...
    "optimisation-manifest.mat"; ...
    "runs" + separator + manifest.Runs.RunId + ".mat"];
lengthValues = zeros(numel(RelativePath), 1);
SHA256 = repmat(string(repmat('A', 1, 64)), ...
    numel(RelativePath), 1);
ledger = table(RelativePath, lengthValues, SHA256, ...
    'VariableNames', {'RelativePath', char(lengthHeader), 'SHA256'});
writetable(ledger, fullfile(directory, ...
    'D2.14_FINAL_optimisation_evidence_ledger.csv'));

hashPath = fullfile(directory, ...
    'D2.14_FINAL_optimisation_evidence_ledger.sha256.txt');
fileId = fopen(hashPath, 'wt');
assert(fileId >= 0);
cleanup = onCleanup(@() fclose(fileId));
fprintf(fileId, '%s\n', ...
    'A714B659B51838B33B635E468ABB9222CCE5EAD9382BD1FD86ADBAEFD7900CB8');
clear cleanup;
end

function recommendations = localFrozenExtraction(directory, ledgerHash)
recommendations = extract_bbob_noisy_tier_c_recommendations( ...
    directory, 'VerificationMode', 'frozen-ledger', ...
    'OptimisationLedgerSHA256', ledgerHash);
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

function signature = localDirectorySignature(root)
manifest = dir(fullfile(root, 'optimisation-manifest.mat'));
runs = dir(fullfile(root, 'runs', '*'));
runs = runs(~[runs.isdir]);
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
