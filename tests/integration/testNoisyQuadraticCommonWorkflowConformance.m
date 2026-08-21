function tests = testNoisyQuadraticCommonWorkflowConformance
%TESTNOISYQUADRATICCOMMONWORKFLOWCONFORMANCE Common-workflow conformance integration tests.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
originalRNG = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRNG));
addpath(fullfile(repoRoot, 'scripts'));
setupPath();
addpath(fullfile(repoRoot, 'examples', 'noisyQuadratic'));

rngBeforeFirstRun = rng();
outputs1 = run_noisy_quadratic_common_workflow_conformance();
rngAfterFirstRun = rng();
outputs2 = run_noisy_quadratic_common_workflow_conformance();
rngAfterSecondRun = rng();

testCase.TestData.Outputs1 = outputs1;
testCase.TestData.Outputs2 = outputs2;
testCase.TestData.RNGBeforeFirstRun = rngBeforeFirstRun;
testCase.TestData.RNGAfterFirstRun = rngAfterFirstRun;
testCase.TestData.RNGAfterSecondRun = rngAfterSecondRun;
end

function testFrozenProtocolPlanAndSolverOrder(testCase)
outputs = testCase.TestData.Outputs1;

verifyTrue(testCase, isstruct(outputs));
verifyTrue(testCase, isscalar(outputs));
verifyEqual(testCase, fieldnames(outputs), { ...
    'protocolTable'; ...
    'solverContractTable'; ...
    'runTable'; ...
    'rawRuns'});

protocol = outputs.protocolTable;
contracts = outputs.solverContractTable;
runs = outputs.runTable;

verifyEqual(testCase, height(protocol), 1);
verifyEqual(testCase, height(contracts), 5);
verifyEqual(testCase, height(runs), 10);
verifyEqual(testCase, numel(outputs.rawRuns), 10);
verifyEqual(testCase, size(outputs.rawRuns), [10 1]);

expectedNames = [ ...
    "RandomSearch"; ...
    "ArchiveBandSearch"; ...
    "SPSA"; ...
    "GaussianProcessBO"; ...
    "UncertaintyAwareLipschitzBandSearch"];
expectedKeys = [ ...
    "random-search"; ...
    "archive-band-search"; ...
    "spsa"; ...
    "gaussian-process-bo"; ...
    "ualbs"];

verifyEqual(testCase, contracts.SolverName, expectedNames);
verifyEqual(testCase, contracts.SolverKey, expectedKeys);
verifyEqual(testCase, runs.SolverName, repelem(expectedNames, 2));
verifyEqual(testCase, runs.SolverKey, repelem(expectedKeys, 2));
verifyEqual(testCase, runs.ConformanceRunIndex, ...
    repmat([1; 2], 5, 1));
for solverIndex = 1:5
    verifyEqual(testCase, ...
        nnz(runs.SolverKey == expectedKeys(solverIndex)), 2);
end
verifyFalse(testCase, ...
    ismember('MacroReplication', runs.Properties.VariableNames));

verifyEqual(testCase, protocol.ExperimentProtocolId, ...
    "noisyQuadraticCommonWorkflowConformance_v1");
verifyEqual(testCase, protocol.Purpose, ...
    "COMMON SOLVER-WORKFLOW CONFORMANCE VERIFICATION");
verifyEqual(testCase, protocol.ProblemFactory, ...
    "makeNoisyQuadraticProblem");
verifyEqual(testCase, protocol.ProblemName, "noisyQuadratic");
verifyEqual(testCase, protocol.ProblemId, "noisyQuadratic_v1");
verifyEqual(testCase, protocol.ConfidenceLevel, 0.95, 'AbsTol', 0);
verifyEqual(testCase, protocol.ConfiguredOptimisationBudget, 25);
verifyEqual(testCase, protocol.CommonReplicationBatchSize, 5);
verifyEqual(testCase, protocol.NumConformanceRuns, 2);
verifyEqual(testCase, protocol.ValidationProtocolId, ...
    "noisyQuadraticCommonWorkflowValidation_v1");
verifyEqual(testCase, protocol.ValidationReplications, 10);
verifyEqual(testCase, protocol.ValidationCandidateSource, "incumbent");
verifyEqual(testCase, protocol.ValidationSelectionRule, "min-objective");
verifyFalse(testCase, protocol.ValidationAllowDiagnosticFallback);
verifyEqual(testCase, string(protocol.MATLABRelease), ...
    string(version('-release')));
verifyGreaterThan(testCase, strlength(protocol.RepositoryCommit), 0);

verifyEqual(testCase, runs.ConfiguredOptimisationBudget, ...
    25 * ones(10, 1));
verifyEqual(testCase, contracts.AtomicSimulationCost, [5; 5; 10; 5; 5]);
verifyEqual(testCase, contracts.InitialDesignSimulationCost, ...
    [0; 20; 0; 20; 20]);
verifyEqual(testCase, contracts.ExpectedConformanceIterations, ...
    [5; 5; 2; 5; 5]);
verifyEqual(testCase, ...
    contracts.ExpectedConformanceCandidateEvaluations, ...
    [5; 5; 4; 5; 5]);
verifyEqual(testCase, ...
    contracts.ExpectedConformanceReplicationsUsed, ...
    [25; 25; 20; 25; 25]);
verifyEqual(testCase, ...
    contracts.ExpectedConformanceUnusedReplications, ...
    [0; 0; 5; 0; 0]);
end

function testFrozenSeedScheduleConfigurationAndRNGProvenance(testCase)
outputs = testCase.TestData.Outputs1;
runs = outputs.runTable;
contracts = outputs.solverContractTable;
solverIndices = repelem((1:5)', 2);
runIndices = repmat([1; 2], 5, 1);

verifyEqual(testCase, runs.OptimisationGlobalSeed, ...
    1000000 + 10000 * solverIndices + runIndices);
verifyEqual(testCase, runs.AlgorithmSeed, ...
    2000000 + 10000 * solverIndices + runIndices);
verifyEqual(testCase, runs.ValidationGlobalSeed, ...
    3000000 + 10000 * solverIndices + runIndices);
verifyEqual(testCase, runs.AlgorithmRNGRole, ...
    repelem(contracts.AlgorithmRNGRole, 2));

verifyTrue(testCase, iscell(runs.SolverConfiguration));
verifyFalse(testCase, ...
    ismember('SolverOptionsJSON', runs.Properties.VariableNames));

for rowIndex = 1:height(runs)
    raw = outputs.rawRuns(rowIndex);
    configuredProblem = raw.ConfiguredProblem;
    manager = configuredProblem.RNGManager;

    verifyClass(testCase, configuredProblem, 'sbso.core.Problem');
    verifyEqual(testCase, manager.GlobalSeed, ...
        runs.OptimisationGlobalSeed(rowIndex));
    verifyEqual(testCase, string(manager.RNGProtocolId), ...
        runs.OptimisationRNGProtocolId(rowIndex));
    verifyEqual(testCase, runs.OptimisationRNGProtocolId(rowIndex), ...
        outputs.protocolTable.SimulationRNGProtocolId);
    verifyEqual(testCase, runs.ValidationRNGProtocolId(rowIndex), ...
        outputs.protocolTable.SimulationRNGProtocolId);
    verifyEqual(testCase, string(manager.SeedMode), ...
        outputs.protocolTable.SimulationSeedMode);
    verifyEqual(testCase, manager.UseStreams, ...
        outputs.protocolTable.SimulationUseStreams);
    verifyEqual(testCase, string(manager.StreamType), ...
        outputs.protocolTable.SimulationStreamType);

    if isempty(raw.Optimisation)
        continue;
    end

    options = runs.SolverConfiguration{rowIndex};
    verifyTrue(testCase, isstruct(options));
    verifyTrue(testCase, isscalar(options));
    expectedOptions = localCompletedSolverOptions(raw.Optimisation);
    verifyEqual(testCase, options, expectedOptions);

    solverIndex = solverIndices(rowIndex);
    seedOption = char(contracts.AlgorithmSeedOption(solverIndex));
    verifyTrue(testCase, isfield(options, seedOption));
    verifyEqual(testCase, options.(seedOption), ...
        runs.AlgorithmSeed(rowIndex));
end

localVerifySolverSpecificFrozenOptions(testCase, outputs);
end

function testEffortCountsStatusesAndRecommendations(testCase)
outputs = testCase.TestData.Outputs1;
runs = outputs.runTable;
contracts = outputs.solverContractTable;

for solverIndex = 1:5
    rows = find(runs.SolverKey == contracts.SolverKey(solverIndex));

    if solverIndex == 4 && all(runs.RunStatus(rows) == ...
            "dependency-unavailable")
        continue;
    end

    verifyFalse(testCase, any(runs.RunStatus(rows) == "error"));
    verifyTrue(testCase, all(runs.HasProvisionalRecommendation(rows)));
    verifyEqual(testCase, runs.NumIterations(rows), ...
        repmat(contracts.ExpectedConformanceIterations(solverIndex), 2, 1));
    verifyEqual(testCase, runs.NumCandidateEvaluations(rows), ...
        repmat( ...
            contracts.ExpectedConformanceCandidateEvaluations(solverIndex), ...
            2, 1));
    verifyEqual(testCase, runs.OptimisationReplicationsUsed(rows), ...
        repmat( ...
            contracts.ExpectedConformanceReplicationsUsed(solverIndex), ...
            2, 1));
    verifyEqual(testCase, runs.UnusedOptimisationReplications(rows), ...
        repmat( ...
            contracts.ExpectedConformanceUnusedReplications(solverIndex), ...
            2, 1));
    verifyEqual(testCase, runs.ValidationStatus(rows), ...
        repmat("completed", 2, 1));
    verifyEqual(testCase, runs.ValidationReplications(rows), 10 * ones(2, 1));
    verifyTrue(testCase, ...
        all(runs.ValidationMatchesProvisionalRecommendation(rows)));
    verifyTrue(testCase, all(runs.OptimisationValidationSeparated(rows)));

    if solverIndex == 3
        verifyEqual(testCase, runs.SolverTerminationStatus(rows), ...
            repmat("budget-exhausted", 2, 1));
        verifyEqual(testCase, runs.RunStatus(rows), ...
            repmat("budget-exhausted-with-recommendation", 2, 1));
    else
        verifyEqual(testCase, runs.SolverTerminationStatus(rows), ...
            repmat("completed", 2, 1));
        verifyEqual(testCase, runs.RunStatus(rows), ...
            repmat("completed", 2, 1));
    end
end

spsaRows = runs.SolverKey == "spsa";
verifyEqual(testCase, runs.OptimisationReplicationsUsed(spsaRows), ...
    20 * ones(2, 1));
verifyEqual(testCase, runs.UnusedOptimisationReplications(spsaRows), ...
    5 * ones(2, 1));
verifyEqual(testCase, runs.NumCandidateEvaluations(spsaRows), ...
    4 * ones(2, 1));
verifyEqual(testCase, runs.NumIterations(spsaRows), 2 * ones(2, 1));
end

function testValidationSeparationAndSPSAFinalIterateSemantics(testCase)
outputs = testCase.TestData.Outputs1;
runs = outputs.runTable;
completedRows = find(ismember(runs.RunStatus, [ ...
    "completed", ...
    "budget-exhausted-with-recommendation", ...
    "terminated-with-recommendation"]));

for rowIndex = reshape(completedRows, 1, [])
    raw = outputs.rawRuns(rowIndex);
    original = raw.OriginalSolverResult;
    validated = raw.ValidatedSolverResult;

    verifyClass(testCase, original, 'sbso.core.SolverResult');
    verifyClass(testCase, validated, 'sbso.core.SolverResult');
    verifyFalse(testCase, original.hasValidationResult());
    verifyTrue(testCase, validated.hasValidationResult());
    verifyEqual(testCase, ...
        raw.OptimisationSnapshotBeforeValidation, ...
        raw.OriginalSnapshotAfterValidation);
    verifyEqual(testCase, ...
        raw.OptimisationSnapshotBeforeValidation, ...
        raw.ValidatedSnapshotAfterValidation);

    protocol = raw.ValidationProtocol;
    verifyEqual(testCase, string(protocol.ProtocolId), ...
        "noisyQuadraticCommonWorkflowValidation_v1");
    verifyEqual(testCase, string(protocol.CandidateSource), "incumbent");
    verifyEqual(testCase, protocol.ShortlistSize, 1);
    verifyEqual(testCase, string(protocol.SelectionRule), "min-objective");
    verifyFalse(testCase, protocol.AllowDiagnosticFallback);
    verifyEqual(testCase, protocol.NumValidationReplications, 10);
    verifyEqual(testCase, protocol.MaxValidationReplications, 10);

    verifyEqual(testCase, runs.ProvisionalX{rowIndex}, ...
        original.IncumbentX, 'AbsTol', 0);
    verifyEqual(testCase, runs.ValidationX{rowIndex}, ...
        original.IncumbentX, 'AbsTol', 0);
    verifyEqual(testCase, runs.ProvisionalXKey(rowIndex), ...
        string(original.IncumbentXKey));
    verifyEqual(testCase, runs.ValidationXKey(rowIndex), ...
        string(original.IncumbentXKey));
    verifyEqual(testCase, raw.ValidationResult.SelectedXKey, ...
        original.IncumbentXKey);
end

spsaRows = find(runs.SolverKey == "spsa");
for rowIndex = reshape(spsaRows, 1, [])
    raw = outputs.rawRuns(rowIndex);
    original = raw.OriginalSolverResult;
    trace = original.traceTable();

    verifyEmpty(testCase, original.IncumbentRecord);
    verifyEqual(testCase, original.IncumbentX, trace.X{end}, 'AbsTol', 0);
    verifyTrue(testCase, isnan(original.IncumbentObjectiveEstimate));
    verifyTrue(testCase, isnan(original.IncumbentObjectiveHalfWidth));
    verifyTrue(testCase, ...
        isnan(runs.OptimisationObjectiveEstimate(rowIndex)));
    verifyTrue(testCase, ...
        isnan(runs.OptimisationObjectiveHalfWidth(rowIndex)));
    verifyEqual(testCase, runs.ValidationX{rowIndex}, ...
        original.IncumbentX, 'AbsTol', 0);
    verifyFalse(testCase, any( ...
        string(original.archiveTable().XKey) == ...
        string(original.IncumbentXKey)));
    verifyTrue(testCase, ...
        isfinite(runs.ValidationObjectiveEstimate(rowIndex)));
    verifyTrue(testCase, ...
        isfinite(runs.ValidationObjectiveHalfWidth(rowIndex)));
end
end

function testDeterministicSemanticReplay(testCase)
outputs1 = testCase.TestData.Outputs1;
outputs2 = testCase.TestData.Outputs2;

verifyEqual(testCase, outputs1.protocolTable, outputs2.protocolTable);
verifyEqual(testCase, ...
    outputs1.solverContractTable, outputs2.solverContractTable);
verifyTrue(testCase, isequaln( ...
    localSemanticRunTable(outputs1.runTable), ...
    localSemanticRunTable(outputs2.runTable)));

for rowIndex = 1:height(outputs1.runTable)
    raw1 = outputs1.rawRuns(rowIndex);
    raw2 = outputs2.rawRuns(rowIndex);
    verifyEqual(testCase, raw1.RunId, raw2.RunId);
    verifyEqual(testCase, raw1.OptimisationGlobalSeed, ...
        raw2.OptimisationGlobalSeed);
    verifyEqual(testCase, raw1.AlgorithmSeed, raw2.AlgorithmSeed);
    verifyEqual(testCase, raw1.ValidationGlobalSeed, ...
        raw2.ValidationGlobalSeed);
    verifyEqual(testCase, raw1.ErrorIdentifier, raw2.ErrorIdentifier);
    verifyEqual(testCase, raw1.ErrorMessage, raw2.ErrorMessage);

    if isempty(raw1.Optimisation) || isempty(raw2.Optimisation)
        continue;
    end

    result1 = raw1.OriginalSolverResult;
    result2 = raw2.OriginalSolverResult;
    verifyEqual(testCase, ...
        localSemanticSolverOptions( ...
            localCompletedSolverOptions(raw1.Optimisation)), ...
        localSemanticSolverOptions( ...
            localCompletedSolverOptions(raw2.Optimisation)));
    verifyEqual(testCase, localSemanticArchiveTable(result1), ...
        localSemanticArchiveTable(result2));
    verifyEqual(testCase, localSemanticBatchesTable(result1), ...
        localSemanticBatchesTable(result2));
    verifyTrue(testCase, isequaln(result1.traceTable(), result2.traceTable()));
    verifyEqual(testCase, result1.IncumbentX, result2.IncumbentX);
    verifyEqual(testCase, result1.IncumbentXKey, result2.IncumbentXKey);
    verifyTrue(testCase, isequaln( ...
        result1.IncumbentObjectiveEstimate, ...
        result2.IncumbentObjectiveEstimate));
    verifyTrue(testCase, isequaln( ...
        result1.IncumbentObjectiveHalfWidth, ...
        result2.IncumbentObjectiveHalfWidth));

    if isempty(raw1.ValidationResult) || isempty(raw2.ValidationResult)
        continue;
    end

    verifyEqual(testCase, ...
        localSemanticValidationTable(raw1.ValidationResult), ...
        localSemanticValidationTable(raw2.ValidationResult));
end
end

function testCallerGlobalRNGStateIsNotContaminated(testCase)
verifyEqual(testCase, testCase.TestData.RNGBeforeFirstRun, ...
    testCase.TestData.RNGAfterFirstRun);
verifyEqual(testCase, testCase.TestData.RNGBeforeFirstRun, ...
    testCase.TestData.RNGAfterSecondRun);
end

function testOptionalDependencyHandling(testCase)
outputs = testCase.TestData.Outputs1;
runs = outputs.runTable;
gpRows = runs.SolverKey == "gaussian-process-bo";
otherRows = ~gpRows;
dependencyIdentifier = ...
    "SBSO:GaussianProcessBO:MissingBackendDependency";
backendFunctions = {'bayesopt', 'optimizableVariable', 'bestPoint'};
backendAvailable = all(cellfun( ...
    @(name) ~isempty(which(name)), backendFunctions));

verifyFalse(testCase, any( ...
    runs.RunStatus(otherRows) == "dependency-unavailable"));
verifyFalse(testCase, any(runs.RunStatus(otherRows) == "error"));

if backendAvailable
    verifyEqual(testCase, runs.RunStatus(gpRows), ...
        repmat("completed", 2, 1));
    verifyEqual(testCase, runs.ErrorIdentifier(gpRows), strings(2, 1));
else
    verifyEqual(testCase, runs.RunStatus(gpRows), ...
        repmat("dependency-unavailable", 2, 1));
    verifyEqual(testCase, runs.ErrorIdentifier(gpRows), ...
        repmat(dependencyIdentifier, 2, 1));
    verifyEqual(testCase, runs.ValidationReplications(gpRows), zeros(2, 1));
    verifyFalse(testCase, any(runs.HasProvisionalRecommendation(gpRows)));
end

dependencyRows = runs.RunStatus == "dependency-unavailable";
verifyTrue(testCase, all(runs.SolverKey(dependencyRows) == ...
    "gaussian-process-bo"));
verifyTrue(testCase, all(runs.ErrorIdentifier(dependencyRows) == ...
    dependencyIdentifier));
end

function testInMemoryConformanceBoundary(testCase)
outputs = testCase.TestData.Outputs1;
outputNames = string(fieldnames(outputs));

for forbidden = ["rank", "aggregate", "hypothesis", "league"]
    verifyFalse(testCase, any(contains(lower(outputNames), forbidden)));
end

source = fileread(localRunnerPath());
requiredCalls = [ ...
    "run_noisy_quadratic_random_search("; ...
    "run_noisy_quadratic_archive_band_search("; ...
    "run_noisy_quadratic_spsa("; ...
    "run_noisy_quadratic_gaussian_process_bo("; ...
    "run_noisy_quadratic_uncertainty_aware_lipschitz_band_search("; ...
    "validationProtocol.validate("; ...
    "withValidationResult("];

for k = 1:numel(requiredCalls)
    verifyTrue(testCase, contains(source, requiredCalls(k)), ...
        "Missing required common-workflow call: " + requiredCalls(k));
end

forbiddenSource = [ ...
    "MacroReplication"; ...
    "SolverOptionsJSON"; ...
    "jsonencode("; ...
    "writetable("; ...
    "writecell("; ...
    "save("; ...
    "validateCandidates("; ...
    "sbso.algorithms.RandomSearch("; ...
    "sbso.algorithms.ArchiveBandSearch("; ...
    "sbso.algorithms.SPSA("; ...
    "sbso.algorithms.GaussianProcessBO("; ...
    "sbso.algorithms.UncertaintyAwareLipschitzBandSearch("];

for k = 1:numel(forbiddenSource)
    verifyFalse(testCase, contains(source, forbiddenSource(k)), ...
        "Forbidden B1-A source reference: " + forbiddenSource(k));
end
end

function localVerifySolverSpecificFrozenOptions(testCase, outputs)
runs = outputs.runTable;

for rowIndex = 1:height(runs)
    options = runs.SolverConfiguration{rowIndex};
    if isempty(fieldnames(options))
        continue;
    end

    switch runs.SolverKey(rowIndex)
        case "random-search"
            verifyEqual(testCase, options.NumCandidates, 5);
            verifyEqual(testCase, options.NumReplicationsPerCandidate, 5);

        case "archive-band-search"
            verifyEqual(testCase, options.NumCandidates, 5);
            verifyEqual(testCase, options.NumInitialCandidates, 4);
            verifyEqual(testCase, options.NumReplicationsPerCandidate, 5);
            verifyEqual(testCase, options.MaxOptimisationReplications, 25);
            verifyFalse(testCase, options.AllowReevaluation);

        case "spsa"
            verifyEqual(testCase, options.InitialPoint, [0 0], 'AbsTol', 0);
            verifyEqual(testCase, options.GainScale, 0.20, 'AbsTol', 0);
            verifyEqual(testCase, options.StabilityConstant, 0, 'AbsTol', 0);
            verifyEqual(testCase, options.PerturbationScale, 0.10, ...
                'AbsTol', 0);
            verifyEqual(testCase, options.GainExponent, 0.602, 'AbsTol', 0);
            verifyEqual(testCase, options.PerturbationExponent, 0.101, ...
                'AbsTol', 0);
            verifyEqual(testCase, ...
                options.NumReplicationsPerPerturbation, 5);
            verifyEqual(testCase, options.MaxOptimisationReplications, 25);

        case "gaussian-process-bo"
            verifyEqual(testCase, options.NumReplicationsPerCandidate, 5);
            verifyEqual(testCase, options.MaxOptimisationReplications, 25);

        case "ualbs"
            verifyEqual(testCase, options.NumCandidates, 5);
            verifyEqual(testCase, options.NumInitialCandidates, 4);
            verifyEqual(testCase, options.NumReplicationsPerCandidate, 5);
            verifyEqual(testCase, options.MaxOptimisationReplications, 25);
            verifyEqual(testCase, options.UncertaintyMultiplier, 1, ...
                'AbsTol', 0);
            verifyFalse(testCase, options.AllowReevaluation);
    end
end
end

function options = localCompletedSolverOptions(optimisation)
options = optimisation.solverResult.Options;
if isempty(fieldnames(options))
    options = optimisation.solver.Options;
end
end

function T = localSemanticRunTable(T)
for rowIndex = 1:height(T)
    T.SolverConfiguration{rowIndex} = localSemanticSolverOptions( ...
        T.SolverConfiguration{rowIndex});
end
end

function options = localSemanticSolverOptions(options)
if isfield(options, 'SolverId')
    options = rmfield(options, 'SolverId');
end
end

function T = localSemanticArchiveTable(result)
T = result.archiveTable();
names = { ...
    'XKey', ...
    'X', ...
    'NumBatches', ...
    'TotalReplications', ...
    'ObjectiveEstimate', ...
    'ObjectiveHalfWidth', ...
    'IsFeasible', ...
    'MaxViolation', ...
    'CompatibilityKey'};
T = T(:, intersect(names, T.Properties.VariableNames, 'stable'));
end

function T = localSemanticBatchesTable(result)
T = result.batchesTable();
names = { ...
    'BatchId', ...
    'EvaluationId', ...
    'XKey', ...
    'NumReplications', ...
    'ObjectiveEstimate', ...
    'ObjectiveHalfWidth', ...
    'IsFeasible', ...
    'MaxViolation'};
T = T(:, intersect(names, T.Properties.VariableNames, 'stable'));
end

function T = localSemanticValidationTable(validationResult)
T = validationResult.candidateTable();
names = setdiff(T.Properties.VariableNames, {'Timestamp'}, 'stable');
T = T(:, names);
end

function pathString = localRunnerPath()
pathString = fullfile(localRepoRoot(), ...
    'examples', ...
    'noisyQuadratic', ...
    'run_noisy_quadratic_common_workflow_conformance.m');
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
integrationDir = fileparts(thisFile);
testsDir = fileparts(integrationDir);
repoRoot = fileparts(testsDir);
end
