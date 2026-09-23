function tests = testInventorySSBenchmarkWorkflow
%TESTINVENTORYSSBENCHMARKWORKFLOW Inventory benchmark lifecycle tests.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repositoryRoot = localRepositoryRoot();
originalPath = path();
originalDirectory = pwd;
originalRNG = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() cd(originalDirectory));
addTeardown(testCase, @() rng(originalRNG));

restoredefaultpath;
cd(repositoryRoot);
addpath(fullfile(repositoryRoot, 'src'));
addpath(fullfile(repositoryRoot, 'examples', 'inventorySS'));

symbols = [ ...
    "sbso.algorithms.RandomSearch"; ...
    "sbso.algorithms.ArchiveBandSearch"; ...
    "sbso.validation.ValidationProtocol"; ...
    "sbso.validation.ValidationResult"; ...
    "sbso.rng.preflightRNGSchedule"; ...
    "makeInventorySSProblem"; ...
    "run_inventory_ss_benchmark"];
for k = 1:numel(symbols)
    resolved = string(which(symbols(k)));
    verifyTrue(testCase, startsWith(resolved, string(repositoryRoot)), ...
        symbols(k) + " resolved outside the authoritative repository.");
end
end

function testProductionPlanAndStudyWidePreflightOnly(testCase)
rng(918273, 'twister');
stateBefore = rng();
protocol = makeInventorySSBenchmarkProtocol();
plan = makeInventorySSBenchmarkPlan(protocol);
stateAfter = rng();

verifyEqual(testCase, protocol.StudyId, ...
    "inventorySS-rs-abs-benchmark");
verifyEqual(testCase, protocol.StudyVersion, "1");
verifyEqual(testCase, protocol.MacroReplications, 20);
verifyEqual(testCase, protocol.RandomSearch.NumCandidates, 25);
verifyEqual(testCase, ...
    protocol.RandomSearch.NumReplicationsPerCandidate, 10);
verifyEqual(testCase, ...
    protocol.RandomSearch.MaxOptimisationReplications, 250);
verifyEqual(testCase, ...
    protocol.RandomSearch.MaxCandidateEvaluations, 25);
verifyEqual(testCase, protocol.RandomSearch.IncumbentRule, ...
    "feasible-min-objective");
verifyFalse(testCase, protocol.RandomSearch.Verbose);

absConfig = protocol.ArchiveBandSearch;
verifyEqual(testCase, absConfig.NumCandidates, 25);
verifyEqual(testCase, absConfig.NumInitialCandidates, 10);
verifyEqual(testCase, absConfig.NumReplicationsPerCandidate, 10);
verifyEqual(testCase, absConfig.MaxOptimisationReplications, 250);
verifyEqual(testCase, absConfig.CandidatePoolSize, 20);
verifyEqual(testCase, absConfig.LocalCandidateProbability, 0.85);
verifyEqual(testCase, absConfig.InitialBandFraction, 0.25);
verifyEqual(testCase, absConfig.FinalBandFraction, 0.05);
verifyEqual(testCase, absConfig.EliteFraction, 0.25);
verifyEqual(testCase, absConfig.ExplorationWeight, 0.50);
verifyEqual(testCase, absConfig.ExplorationDecay, 0.98);
verifyEqual(testCase, absConfig.LipschitzInflation, 1.25);
verifyEqual(testCase, absConfig.MinimumLipschitz, 1e-12);
verifyFalse(testCase, absConfig.AllowReevaluation);
verifyEqual(testCase, absConfig.MaxReplicationsPerPoint, Inf);
verifyEqual(testCase, absConfig.DuplicateTolerance, 1e-10);
verifyEqual(testCase, absConfig.MaxCandidateGenerationAttempts, 200);
verifyEqual(testCase, absConfig.IncumbentRule, ...
    "feasible-min-objective");

validation = protocol.Validation;
verifyEqual(testCase, validation.CandidateSource, "incumbent");
verifyEqual(testCase, validation.ShortlistSize, 1);
verifyEqual(testCase, validation.SelectionRule, ...
    "feasible-min-objective");
verifyTrue(testCase, validation.AllowDiagnosticFallback);
verifyEqual(testCase, validation.NumValidationReplications, 200);
verifyEqual(testCase, validation.MaxValidationReplications, 200);
verifyEqual(testCase, validation.ProtocolId, ...
    "inventorySS_rs_abs_incumbent_validation_v1");

verifyEqual(testCase, height(plan.RunPlanTable), 40);
verifyEqual(testCase, sum(plan.RNGContextTable.Stage == "optimisation"), ...
    10000);
verifyEqual(testCase, sum(plan.RNGContextTable.Stage == "validation"), ...
    8000);
verifyEqual(testCase, height(plan.RNGContextTable), 18000);
verifyTrue(testCase, plan.RNGPreflight.Passed);
verifyEqual(testCase, ...
    plan.RNGPreflight.Summary.AccidentalCollisionGroups, 0);
verifyEqual(testCase, ...
    plan.RNGPreflight.Summary.AccidentalCollisionPairs, 0);
verifyEqual(testCase, plan.RNGPreflight.Summary.InvalidSharingGroups, 0);

runPlan = plan.RunPlanTable;
for m = 1:20
    rs = runPlan.MacroReplicationIndex == m & ...
        runPlan.SolverName == "RandomSearch";
    absMask = runPlan.MacroReplicationIndex == m & ...
        runPlan.SolverName == "ArchiveBandSearch";
    verifyEqual(testCase, runPlan.CandidateSeed(rs), 10000000 + m);
    verifyEqual(testCase, runPlan.CandidateSeed(absMask), 20000000 + m);
    verifyEqual(testCase, runPlan.OptimisationGlobalSeed(rs), ...
        100000000 + m);
    verifyEqual(testCase, runPlan.OptimisationGlobalSeed(absMask), ...
        110000000 + m);
    verifyEqual(testCase, runPlan.ValidationGlobalSeed(rs), ...
        200000000 + m);
    verifyEqual(testCase, runPlan.ValidationGlobalSeed(absMask), ...
        210000000 + m);
end
verifyEqual(testCase, stateAfter, stateBefore);

plannerSource = lower(localExecutableSource(fullfile( ...
    localInventoryDirectory(), 'makeInventorySSBenchmarkPlan.m')));
for forbidden = ["makeinventoryssproblem("; ".solve("; ".validate("; ...
        "inventorysssimulator("]'
    verifyFalse(testCase, contains(plannerSource, forbidden));
end
end

function testSmokeEndToEndExportAndExactReplay(testCase)
protocol = localSmokeProtocol();
first = run_inventory_ss_benchmark(protocol);
second = run_inventory_ss_benchmark(protocol);

tableNames = localEvidenceTableNames();
for k = 1:numel(tableNames)
    verifyTrue(testCase, isfield(first, tableNames{k}));
    verifyTrue(testCase, istable(first.(tableNames{k})));
end
verifyEqual(testCase, first.studyStatus, "completed");
verifyEqual(testCase, height(first.RunPlanTable), 4);
verifyEqual(testCase, height(first.RNGContextTable), 48);
verifyEqual(testCase, height(first.OptimisationRunTable), 4);
verifyEqual(testCase, height(first.RecommendationTable), 4);
verifyEqual(testCase, height(first.ValidationTable), 4);
verifyEqual(testCase, height(first.PairwiseComparisonTable), 2);
verifyEqual(testCase, height(first.AggregateSolverTable), 4);
verifyEqual(testCase, height(first.AggregatePairwiseTable), 1);
verifyEqual(testCase, height(first.EvaluationEvidenceTable), 20);
verifyEqual(testCase, height(first.ObservationEvidenceTable), 48);

verifyTrue(testCase, first.rngPreflight.Passed);
verifyTrue(testCase, first.rngExecutionAudit.Passed);
verifyEqual(testCase, first.rngExecutionAudit.ActualContexts, 48);
verifyEqual(testCase, first.rngExecutionAudit.MatchedContexts, 48);
verifyEqual(testCase, first.rngExecutionAudit.UnusedReservedContexts, 0);
verifyEqual(testCase, numel(unique( ...
    first.ObservationEvidenceTable.ContextId)), 48);
verifyTrue(testCase, all(ismember( ...
    first.ObservationEvidenceTable.ContextId, ...
    first.RNGContextTable.ContextId)));

optimisation = first.OptimisationRunTable;
verifyTrue(testCase, all(optimisation.ExecutionStatus == "completed"));
verifyTrue(testCase, all(optimisation.TerminationStatus == "completed"));
verifyEqual(testCase, optimisation.NumCandidateEvaluations, ...
    repmat(4, 4, 1));
verifyEqual(testCase, optimisation.NumOptimisationReplications, ...
    repmat(8, 4, 1));
absRows = optimisation.SolverName == "ArchiveBandSearch";
verifyTrue(testCase, all(optimisation.GuidedPhaseReached(absRows)));
verifyGreaterThanOrEqual(testCase, ...
    optimisation.GuidedCandidateCount(absRows), ones(2, 1));

recommendations = first.RecommendationTable;
verifyTrue(testCase, all(recommendations.RecommendationExists));
verifyTrue(testCase, all(ismember(recommendations.RecommendationType, ...
    ["estimated-feasible-incumbent", ...
     "least-violating-diagnostic"])));
verifyTrue(testCase, all(recommendations.s == floor(recommendations.s)));
verifyTrue(testCase, all(recommendations.Q == floor(recommendations.Q)));
verifyGreaterThanOrEqual(testCase, recommendations.s, repmat(900, 4, 1));
verifyLessThanOrEqual(testCase, recommendations.s, repmat(1250, 4, 1));
verifyGreaterThanOrEqual(testCase, recommendations.Q, ones(4, 1));
verifyLessThanOrEqual(testCase, recommendations.Q, repmat(500, 4, 1));
verifyEqual(testCase, recommendations.S, ...
    recommendations.s + recommendations.Q);

validations = first.ValidationTable;
verifyTrue(testCase, all(validations.Status == "completed"));
verifyEqual(testCase, validations.ValidationReplicationCount, ...
    repmat(4, 4, 1));
verifyEqual(testCase, validations.DeltaEstimate, ...
    validations.ConstraintEstimate + 0.10, 'AbsTol', 1e-15);
verifyTrue(testCase, all(isfinite(validations.ObjectiveEstimate)));
verifyTrue(testCase, all(isfinite(validations.ConstraintEstimate)));

for k = 1:numel(first.rawRuns)
    raw = first.rawRuns(k);
    verifyClass(testCase, raw.SolverResult, 'sbso.core.SolverResult');
    verifyFalse(testCase, raw.SolverResult.hasValidationResult());
    verifyClass(testCase, raw.ValidationResult, ...
        'sbso.validation.ValidationResult');
    verifyEqual(testCase, raw.SolverResult.Archive.totalReplications(), 8);
    verifyEqual(testCase, raw.SolverResult.Archive.numBatches(), 4);
    verifyEqual(testCase, numel(raw.ValidationResult.EvaluationResults), 1);
    evaluation = raw.ValidationResult.evaluationResult(1);
    verifyClass(testCase, evaluation, 'sbso.core.EvaluationResult');
    verifyEqual(testCase, validations.ObjectiveEstimate(k), ...
        evaluation.ObjectiveResult.Estimate);
    verifyEqual(testCase, validations.ObjectiveVariance(k), ...
        evaluation.ObjectiveResult.Variance);
    verifyEqual(testCase, validations.ObjectiveStandardError(k), ...
        evaluation.ObjectiveResult.StandardError);
    verifyEqual(testCase, validations.ObjectiveHalfWidth(k), ...
        evaluation.ObjectiveResult.HalfWidth);
    verifyEqual(testCase, validations.ConstraintEstimate(k), ...
        evaluation.ConstraintResult.Estimate);
    verifyEqual(testCase, validations.ConstraintVariance(k), ...
        evaluation.ConstraintResult.Variance);
    verifyEqual(testCase, validations.ConstraintStandardError(k), ...
        evaluation.ConstraintResult.StandardError);
    verifyEqual(testCase, validations.ConstraintHalfWidth(k), ...
        evaluation.ConstraintResult.HalfWidth);
    verifyEqual(testCase, validations.ValidationIsFeasible(k), ...
        evaluation.FeasibilityResult.IsFeasible);
    verifyEqual(testCase, validations.ValidationEvaluationId(k), ...
        evaluation.EvaluationId);
    verifyEqual(testCase, evaluation.NumReplications, 4);
    verifyEqual(testCase, evaluation.RNGMetadata.rngManager.globalSeed, ...
        first.RunPlanTable.ValidationGlobalSeed(k));
end

observations = first.ObservationEvidenceTable;
verifyEqual(testCase, observations.DeltaObservation, ...
    observations.ConstraintObservation + 0.10, 'AbsTol', 1e-15);
verifyEqual(testCase, sum(observations.Stage == "optimisation"), 32);
verifyEqual(testCase, sum(observations.Stage == "validation"), 16);
verifyEqual(testCase, height(observations), ...
    sum(optimisation.NumOptimisationReplications) + ...
    sum(validations.ValidationReplicationCount));

localVerifyPairwiseRules(testCase, first);
localVerifyAggregates(testCase, first);
localVerifyScientificReplay(testCase, first, second);

temporaryParent = tempname;
[created, message] = mkdir(temporaryParent);
assert(created, message);
cleanup = onCleanup(@() localRemoveDirectory(temporaryParent));
destination = fullfile(temporaryParent, 'smoke-evidence-v1');
exportInfo = export_inventory_ss_benchmark(first, destination);
verifyTrue(testCase, isfolder(destination));
verifyEqual(testCase, numel(exportInfo.CSVFiles), 11);
verifyTrue(testCase, all(arrayfun(@isfile, exportInfo.CSVFiles)));
verifyTrue(testCase, isfile(exportInfo.EvidenceBundleFile));
loaded = load(exportInfo.EvidenceBundleFile, 'evidenceBundle');
verifyEqual(testCase, loaded.evidenceBundle.StudyId, protocol.StudyId);
for k = 1:numel(tableNames)
    verifyTrue(testCase, isfield(loaded.evidenceBundle, tableNames{k}));
end
verifyError(testCase, ...
    @() export_inventory_ss_benchmark(first, destination), ...
    'SBSO:InventorySSBenchmarkExport:OutputExists');
end

function testSourceBoundaries(testCase)
inventoryDirectory = localInventoryDirectory();
runnerPath = fullfile(inventoryDirectory, 'run_inventory_ss_benchmark.m');
plannerPath = fullfile(inventoryDirectory, 'makeInventorySSBenchmarkPlan.m');
runnerSource = lower(localExecutableSource(runnerPath));
plannerSource = lower(localExecutableSource(plannerPath));
verifyFalse(testCase, contains(runnerSource, 'inventorysssimulator('));
verifyFalse(testCase, contains(plannerSource, 'inventorysssimulator('));
verifyTrue(testCase, contains(runnerSource, 'solver.solve('));
verifyTrue(testCase, contains(runnerSource, ...
    'validationprotocol.validate('));
verifyTrue(testCase, contains(plannerSource, ...
    'sbso.rng.preflightrngschedule('));

mainRunner = extractBefore(runnerSource, ...
    'function metadata = localproblemmetadata');
planCall = strfind(mainRunner, 'makeinventoryssbenchmarkplan(');
solveCall = strfind(mainRunner, 'solver.solve(');
verifyNotEmpty(testCase, planCall);
verifyNotEmpty(testCase, solveCall);
verifyLessThan(testCase, planCall(1), solveCall(1));

repositoryRoot = localRepositoryRoot();
randomSearchSource = lower(localExecutableSource(fullfile(repositoryRoot, ...
    'src', '+sbso', '+algorithms', 'RandomSearch.m')));
archiveBandSource = lower(localExecutableSource(fullfile(repositoryRoot, ...
    'src', '+sbso', '+algorithms', 'ArchiveBandSearch.m')));
validationSource = lower(localExecutableSource(fullfile(repositoryRoot, ...
    'src', '+sbso', '+validation', 'ValidationProtocol.m')));
verifyTrue(testCase, contains(randomSearchSource, ...
    'createevaluationoracle('));
verifyTrue(testCase, contains(archiveBandSource, ...
    'createevaluationoracle('));
verifyTrue(testCase, contains(validationSource, ...
    'createevaluationoracle('));
verifyFalse(testCase, contains(randomSearchSource, '.simulate('));
verifyFalse(testCase, contains(archiveBandSource, '.simulate('));
verifyFalse(testCase, contains(validationSource, '.simulate('));
end

function protocol = localSmokeProtocol()
protocol = makeInventorySSBenchmarkProtocol();
protocol.StudyId = "inventorySS-rs-abs-benchmark-smoke";
protocol.StudyVersion = "smoke-1";
protocol.SchemaVersion = "inventorySS-rs-abs-benchmark-smoke-evidence-v1";
protocol.MacroReplications = 2;

protocol.RandomSearch.NumCandidates = 4;
protocol.RandomSearch.NumReplicationsPerCandidate = 2;
protocol.RandomSearch.MaxOptimisationReplications = 8;
protocol.RandomSearch.MaxCandidateEvaluations = 4;

protocol.ArchiveBandSearch.NumCandidates = 4;
protocol.ArchiveBandSearch.NumInitialCandidates = 2;
protocol.ArchiveBandSearch.NumReplicationsPerCandidate = 2;
protocol.ArchiveBandSearch.MaxOptimisationReplications = 8;
protocol.ArchiveBandSearch.CandidatePoolSize = 4;

protocol.Validation.NumValidationReplications = 4;
protocol.Validation.MaxValidationReplications = 4;

protocol.SeedSchedule.RandomSearchCandidateSeedBase = 30000000;
protocol.SeedSchedule.ArchiveBandSearchCandidateSeedBase = 40000000;
protocol.SeedSchedule.RandomSearchOptimisationGlobalSeedBase = 300000000;
protocol.SeedSchedule.ArchiveBandSearchOptimisationGlobalSeedBase = 310000000;
protocol.SeedSchedule.RandomSearchValidationGlobalSeedBase = 400000000;
protocol.SeedSchedule.ArchiveBandSearchValidationGlobalSeedBase = 410000000;
end

function localVerifyPairwiseRules(testCase, outputs)
pairs = outputs.PairwiseComparisonTable;
for k = 1:height(pairs)
    expectedEligible = ...
        pairs.RandomSearchRecommendationExists(k) && ...
        pairs.ArchiveBandSearchRecommendationExists(k) && ...
        pairs.RandomSearchValidationStatus(k) == "completed" && ...
        pairs.ArchiveBandSearchValidationStatus(k) == "completed" && ...
        pairs.RandomSearchValidationIsFeasible(k) && ...
        pairs.ArchiveBandSearchValidationIsFeasible(k);
    verifyEqual(testCase, pairs.Eligible(k), expectedEligible);
    if expectedEligible
        expectedDelta = pairs.ArchiveBandSearchValidationObjective(k) - ...
            pairs.RandomSearchValidationObjective(k);
        verifyEqual(testCase, pairs.DeltaObjective(k), expectedDelta);
        verifyEqual(testCase, pairs.IneligibilityReason(k), "eligible");
    else
        verifyTrue(testCase, isnan(pairs.DeltaObjective(k)));
        verifyNotEqual(testCase, pairs.IneligibilityReason(k), "eligible");
    end
end
end

function localVerifyAggregates(testCase, outputs)
aggregates = outputs.AggregateSolverTable;
validations = outputs.ValidationTable;
optimisation = outputs.OptimisationRunTable;
recommendations = outputs.RecommendationTable;
for k = 1:height(aggregates)
    solverMask = validations.SolverName == aggregates.SolverName(k);
    completedValidation = solverMask & validations.Status == "completed";
    feasibleValidation = completedValidation & ...
        validations.ValidationIsFeasible;
    if aggregates.Population(k) == "all-validation-completed"
        population = completedValidation;
    else
        population = feasibleValidation;
    end
    values = validations.ObjectiveEstimate(population);
    expected = localIndependentSummary(values);
    verifyEqual(testCase, aggregates.PlannedRunCount(k), sum(solverMask));
    verifyEqual(testCase, aggregates.CompletedRunCount(k), sum( ...
        solverMask & optimisation.ExecutionStatus == "completed"));
    verifyEqual(testCase, aggregates.RecommendationCount(k), sum( ...
        recommendations.RecommendationExists(solverMask)));
    verifyEqual(testCase, aggregates.ValidationCompletedCount(k), ...
        sum(completedValidation));
    verifyEqual(testCase, aggregates.ValidationFeasibleCount(k), ...
        sum(feasibleValidation));
    verifyEqual(testCase, aggregates.ObjectiveCount(k), expected.Count);
    localVerifyEqualOrNaN(testCase, aggregates.ObjectiveMean(k), ...
        expected.Mean);
    localVerifyEqualOrNaN(testCase, aggregates.ObjectiveMedian(k), ...
        expected.Median);
    localVerifyEqualOrNaN(testCase, aggregates.ObjectiveSampleSD(k), ...
        expected.SampleSD);
    localVerifyEqualOrNaN(testCase, aggregates.ObjectiveSE(k), expected.SE);
    localVerifyEqualOrNaN(testCase, aggregates.ObjectiveQ10(k), expected.Q10);
    localVerifyEqualOrNaN(testCase, aggregates.ObjectiveQ25(k), expected.Q25);
    localVerifyEqualOrNaN(testCase, aggregates.ObjectiveQ50(k), expected.Q50);
    localVerifyEqualOrNaN(testCase, aggregates.ObjectiveQ75(k), expected.Q75);
    localVerifyEqualOrNaN(testCase, aggregates.ObjectiveQ90(k), expected.Q90);
end

pairAggregate = outputs.AggregatePairwiseTable;
eligibleValues = outputs.PairwiseComparisonTable.DeltaObjective( ...
    outputs.PairwiseComparisonTable.Eligible);
expected = localIndependentSummary(eligibleValues);
verifyEqual(testCase, pairAggregate.DeltaObjectiveCount, expected.Count);
localVerifyEqualOrNaN(testCase, pairAggregate.DeltaObjectiveMean, ...
    expected.Mean);
localVerifyEqualOrNaN(testCase, pairAggregate.DeltaObjectiveSampleSD, ...
    expected.SampleSD);
localVerifyEqualOrNaN(testCase, pairAggregate.DeltaObjectiveQ90, ...
    expected.Q90);
end

function localVerifyScientificReplay(testCase, first, second)
verifyEqual(testCase, first.protocol, second.protocol);
verifyEqual(testCase, first.StudyPlanTable, second.StudyPlanTable);
verifyEqual(testCase, first.RunPlanTable, second.RunPlanTable);
verifyEqual(testCase, first.RNGContextTable, second.RNGContextTable);
runtimeFreeVariables = setdiff( ...
    first.OptimisationRunTable.Properties.VariableNames, ...
    {'RuntimeSeconds'}, 'stable');
verifyEqual(testCase, ...
    first.OptimisationRunTable(:, runtimeFreeVariables), ...
    second.OptimisationRunTable(:, runtimeFreeVariables));
verifyEqual(testCase, first.RecommendationTable, second.RecommendationTable);
verifyEqual(testCase, first.EvaluationEvidenceTable, ...
    second.EvaluationEvidenceTable);
verifyEqual(testCase, first.ObservationEvidenceTable, ...
    second.ObservationEvidenceTable);
verifyEqual(testCase, first.ValidationTable, second.ValidationTable);
verifyEqual(testCase, first.PairwiseComparisonTable, ...
    second.PairwiseComparisonTable);
verifyEqual(testCase, first.AggregateSolverTable, ...
    second.AggregateSolverTable);
verifyEqual(testCase, first.AggregatePairwiseTable, ...
    second.AggregatePairwiseTable);
verifyEqual(testCase, first.rngExecutionAudit, second.rngExecutionAudit);
verifyEqual(testCase, first.studyStatus, second.studyStatus);
end

function summary = localIndependentSummary(values)
values = sort(double(values(:)));
values = values(isfinite(values));
n = numel(values);
summary = struct('Count', n, 'Mean', NaN, 'Median', NaN, ...
    'SampleSD', NaN, 'SE', NaN, 'Q10', NaN, 'Q25', NaN, ...
    'Q50', NaN, 'Q75', NaN, 'Q90', NaN);
if n == 0
    return;
end
summary.Mean = sum(values) / n;
if n >= 2
    summary.SampleSD = sqrt(sum((values - summary.Mean).^2) / (n - 1));
    summary.SE = summary.SampleSD / sqrt(n);
end
probabilities = [0.10 0.25 0.50 0.75 0.90];
quantiles = zeros(size(probabilities));
for k = 1:numel(probabilities)
    h = 1 + (n - 1) * probabilities(k);
    lowerIndex = floor(h);
    upperIndex = ceil(h);
    if lowerIndex == upperIndex
        quantiles(k) = values(lowerIndex);
    else
        quantiles(k) = values(lowerIndex) + (h - lowerIndex) * ...
            (values(upperIndex) - values(lowerIndex));
    end
end
summary.Median = quantiles(3);
summary.Q10 = quantiles(1);
summary.Q25 = quantiles(2);
summary.Q50 = quantiles(3);
summary.Q75 = quantiles(4);
summary.Q90 = quantiles(5);
end

function localVerifyEqualOrNaN(testCase, actual, expected)
if isnan(expected)
    verifyTrue(testCase, isnan(actual));
else
    verifyEqual(testCase, actual, expected, 'AbsTol', 1e-12);
end
end

function names = localEvidenceTableNames()
names = { ...
    'StudyPlanTable', ...
    'RunPlanTable', ...
    'RNGContextTable', ...
    'OptimisationRunTable', ...
    'RecommendationTable', ...
    'EvaluationEvidenceTable', ...
    'ObservationEvidenceTable', ...
    'ValidationTable', ...
    'PairwiseComparisonTable', ...
    'AggregateSolverTable', ...
    'AggregatePairwiseTable'};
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

function directory = localInventoryDirectory()
directory = fullfile(localRepositoryRoot(), 'examples', 'inventorySS');
end

function root = localRepositoryRoot()
thisFile = mfilename('fullpath');
integrationDirectory = fileparts(thisFile);
testsDirectory = fileparts(integrationDirectory);
root = fileparts(testsDirectory);
end

function localRemoveDirectory(directory)
if isfolder(directory)
    rmdir(directory, 's');
end
end
