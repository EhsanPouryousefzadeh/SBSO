function tests = testUALBSFocusedStudyCellExecution
%TESTUALBSFOCUSEDSTUDYCELLEXECUTION Focused E1-C execution tests.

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
addpath(localFocusedStudyDir());

protocol = makeUALBSFocusedStudyProtocol();
plan = planUALBSFocusedStudyRuns(protocol);
absRun = localPlanRow(plan, "p1", "abs", "tight", 1);
ualbsRun = localPlanRow(plan, "p1", "ualbs", "tight", 1);

rng(97531, 'twister');
callerRngBefore = rng();
absOutputs = runUALBSFocusedStudyCell(protocol, absRun);
ualbsOutputs = runUALBSFocusedStudyCell(protocol, ualbsRun);
repeatedAbsOutputs = runUALBSFocusedStudyCell(protocol, absRun);
callerRngAfter = rng();

testCase.TestData.Protocol = protocol;
testCase.TestData.Plan = plan;
testCase.TestData.AbsRun = absRun;
testCase.TestData.UALBSRun = ualbsRun;
testCase.TestData.AbsOutputs = absOutputs;
testCase.TestData.UALBSOutputs = ualbsOutputs;
testCase.TestData.RepeatedAbsOutputs = repeatedAbsOutputs;
testCase.TestData.CallerRngBefore = callerRngBefore;
testCase.TestData.CallerRngAfter = callerRngAfter;
end

function testRequiredStudentTDependencyContract(testCase)
tinvFileType = exist('tinv', 'file');
studentTPathAvailable = tinvFileType == 2 || tinvFileType == 6;
verifyTrue(testCase, studentTPathAvailable, ...
    ['The frozen study requires the tinv-dependent Student-t path ', ...
     'implemented by MeanEstimator.']);

estimator = sbso.estimation.MeanEstimator('ConfidenceLevel', 0.95);
estimationResult = estimator.estimate((1:10)');
verifyEqual(testCase, estimationResult.EstimatorMetadata.quantile, ...
    tinv(0.975, 9), 'AbsTol', 0);

source = fileread(localRunnerPath());
verifyTrue(testCase, contains(source, "exist('tinv', 'file') == 2"));
verifyTrue(testCase, contains(source, "exist('tinv', 'file') == 6"));
verifyTrue(testCase, contains(source, ...
    'SBSO:runUALBSFocusedStudyCell:RequiredDependencyUnavailable'));
end

function testAcceptsExactlyOneUnchangedPlannedRow(testCase)
protocol = testCase.TestData.Protocol;
plan = testCase.TestData.Plan;
absRun = testCase.TestData.AbsRun;
outputs = testCase.TestData.AbsOutputs;

verifyEqual(testCase, outputs.protocol, protocol);
verifyEqual(testCase, outputs.plannedRun, absRun);
verifyError(testCase, ...
    @() runUALBSFocusedStudyCell(protocol, plan([], :)), ...
    'SBSO:runUALBSFocusedStudyCell:InvalidPlannedRun');
verifyError(testCase, ...
    @() runUALBSFocusedStudyCell(protocol, plan(1:2, :)), ...
    'SBSO:runUALBSFocusedStudyCell:InvalidPlannedRun');

modifiedRun = absRun;
modifiedRun.CandidateSeed = modifiedRun.CandidateSeed + 1;
verifyError(testCase, ...
    @() runUALBSFocusedStudyCell(protocol, modifiedRun), ...
    'SBSO:runUALBSFocusedStudyCell:ModifiedPlannedRun');
end

function testSolverDispatchAndFrozenConfiguration(testCase)
outputsList = { ...
    testCase.TestData.AbsOutputs, ...
    testCase.TestData.UALBSOutputs};

for k = 1:numel(outputsList)
    outputs = outputsList{k};
    plannedRun = outputs.plannedRun;
    config = plannedRun.SolverConfiguration{1};
    solver = outputs.solver;

    verifyEqual(testCase, string(class(solver)), ...
        plannedRun.SolverClass);
    verifyEqual(testCase, string(solver.SolverId), ...
        plannedRun.RunId + "-solver");
    verifyEqual(testCase, string(outputs.solverResult.SolverId), ...
        plannedRun.RunId + "-solver");
    verifyEqual(testCase, solver.CandidateSeed, ...
        plannedRun.CandidateSeed);
    verifyFalse(testCase, solver.AllowReevaluation);
    localVerifyConfiguration(testCase, solver, config, ...
        plannedRun.CandidateSeed);
end

absSolver = testCase.TestData.AbsOutputs.solver;
ualbsSolver = testCase.TestData.UALBSOutputs.solver;
verifyClass(testCase, absSolver, 'sbso.algorithms.ArchiveBandSearch');
verifyFalse(testCase, isprop(absSolver, 'UncertaintyMultiplier'));
verifyClass(testCase, ualbsSolver, ...
    'sbso.algorithms.UncertaintyAwareLipschitzBandSearch');
verifyEqual(testCase, ualbsSolver.UncertaintyMultiplier, 1);
end

function testOptimisationProblemAndEvidenceContracts(testCase)
outputsList = { ...
    testCase.TestData.AbsOutputs, ...
    testCase.TestData.UALBSOutputs};

for k = 1:numel(outputsList)
    outputs = outputsList{k};
    plannedRun = outputs.plannedRun;
    problem = outputs.optimisationProblem;
    result = outputs.solverResult;

    verifyClass(testCase, problem, 'sbso.core.Problem');
    verifyEqual(testCase, problem.RNGManager.GlobalSeed, ...
        plannedRun.OptimisationGlobalSeed);
    verifyEqual(testCase, string(problem.RNGManager.RNGProtocolId), ...
        plannedRun.OptimisationRNGProtocolId);
    verifyEqual(testCase, problem.Estimator.ConfidenceLevel, 0.95, ...
        'AbsTol', 0);
    verifyEqual(testCase, string(problem.Metadata.phase), ...
        "optimisation");
    verifyFalse(testCase, result.hasValidationResult());

    verifyEqual(testCase, outputs.solverTable, outputs.solver.toTable());
    verifyEqual(testCase, outputs.resultTable, result.toTable());
    verifyEqual(testCase, outputs.incumbentTable, ...
        result.incumbentTable());
    verifyEqual(testCase, outputs.archiveTable, result.archiveTable());
    verifyEqual(testCase, outputs.batchesTable, result.batchesTable());
    verifyEqual(testCase, outputs.traceTable, result.traceTable());

    batches = outputs.batchesTable;
    verifyNotEmpty(testCase, batches);
    verifyTrue(testCase, all(batches.NumReplications == 10));
    verifyEqual(testCase, sum(batches.NumReplications), ...
        result.NumReplications);
    verifyLessThanOrEqual(testCase, result.NumReplications, ...
        plannedRun.Bopt);
    verifyEqual(testCase, mod(result.NumReplications, 10), 0);
    verifyEqual(testCase, outputs.traceTable. ...
        OptimisationReplicationsUsed(end), result.NumReplications);
end
end

function testSeparateValidationContract(testCase)
outputsList = { ...
    testCase.TestData.AbsOutputs, ...
    testCase.TestData.UALBSOutputs};
protocolId = testCase.TestData.Protocol.ProtocolId + "-validation";

for k = 1:numel(outputsList)
    outputs = outputsList{k};
    plannedRun = outputs.plannedRun;
    validationProblem = outputs.validationProblem;
    validationProtocol = outputs.validationProtocol;
    validationResult = outputs.validationResult;

    verifyTrue(testCase, outputs.validationPerformed);
    verifyTrue(testCase, outputs.validationSeparationVerified);
    verifyClass(testCase, validationProblem, 'sbso.core.Problem');
    verifyFalse(testCase, isequaln( ...
        validationProblem, outputs.optimisationProblem));
    verifyEqual(testCase, validationProblem.RNGManager.GlobalSeed, ...
        plannedRun.ValidationGlobalSeed);
    verifyEqual(testCase, ...
        string(validationProblem.RNGManager.RNGProtocolId), ...
        plannedRun.ValidationRNGProtocolId);
    verifyEqual(testCase, validationProblem.Estimator.ConfidenceLevel, ...
        0.95, 'AbsTol', 0);
    verifyEqual(testCase, string(validationProblem.Metadata.phase), ...
        "validation");

    verifyClass(testCase, validationProtocol, ...
        'sbso.validation.ValidationProtocol');
    verifyEqual(testCase, string(validationProtocol.ProtocolId), ...
        protocolId);
    verifyEqual(testCase, ...
        validationProtocol.NumValidationReplications, 400);
    verifyEqual(testCase, ...
        validationProtocol.MaxValidationReplications, 400);
    verifyEqual(testCase, validationProtocol.ShortlistSize, 1);
    verifyEqual(testCase, string(validationProtocol.CandidateSource), ...
        "incumbent");
    verifyEqual(testCase, string(validationProtocol.SelectionRule), ...
        "min-objective");
    verifyFalse(testCase, validationProtocol.AllowDiagnosticFallback);

    verifyClass(testCase, validationResult, ...
        'sbso.validation.ValidationResult');
    verifyEqual(testCase, validationResult.NumCandidatesValidated, 1);
    verifyEqual(testCase, ...
        validationResult.NumValidationReplicationsPerCandidate, 400);
    verifyEqual(testCase, ...
        validationResult.TotalValidationReplications, 400);
    verifyEqual(testCase, height(outputs.validationCandidateTable), 1);
    verifyEqual(testCase, ...
        outputs.validationCandidateTable.ValidationReplications, 400);
    verifyFalse(testCase, outputs.solverResult.hasValidationResult());
    verifyTrue(testCase, ...
        outputs.validatedSolverResult.hasValidationResult());
    verifyTrue(testCase, isequaln( ...
        outputs.validatedSolverResult.ValidationResult, ...
        validationResult));
    verifyEqual(testCase, outputs.resultTable, ...
        outputs.solverResult.toTable());
    verifyEqual(testCase, outputs.incumbentTable, ...
        outputs.solverResult.incumbentTable());
    verifyEqual(testCase, outputs.archiveTable, ...
        outputs.solverResult.archiveTable());
    verifyEqual(testCase, outputs.batchesTable, ...
        outputs.solverResult.batchesTable());
    verifyEqual(testCase, outputs.traceTable, ...
        outputs.solverResult.traceTable());
    verifyEqual(testCase, outputs.validationProtocolTable, ...
        validationProtocol.toTable());
    verifyEqual(testCase, outputs.validationSummaryTable, ...
        validationResult.toTable());
end
end

function testProvenanceContainsNoPrivilegedInformation(testCase)
outputsList = { ...
    testCase.TestData.AbsOutputs, ...
    testCase.TestData.UALBSOutputs};
runnerFields = sort([ ...
    "attemptId"; ...
    "budgetKey"; ...
    "macroReplicationIndex"; ...
    "pairId"; ...
    "phase"; ...
    "problemKey"; ...
    "protocolId"; ...
    "protocolVersion"; ...
    "runId"; ...
    "schemaVersion"; ...
    "solverKey"]);
problemFields = sort([runnerFields; "definitionVersion"; "studyName"]);

for k = 1:numel(outputsList)
    outputs = outputsList{k};
    verifyEqual(testCase, ...
        sort(string(fieldnames(outputs.solver.Metadata))), ...
        runnerFields);
    verifyEqual(testCase, ...
        sort(string(fieldnames(outputs.validationProtocol.Metadata))), ...
        runnerFields);

    problems = {outputs.optimisationProblem, outputs.validationProblem};
    for j = 1:numel(problems)
        problem = problems{j};
        verifyEqual(testCase, ...
            sort(string(fieldnames(problem.Metadata))), problemFields);
        verifyEqual(testCase, ...
            sort(string(fieldnames(problem.Simulator.Metadata))), ...
            problemFields);
        verifyEqual(testCase, ...
            sort(string(fieldnames(problem.RNGManager.Metadata))), ...
            problemFields);
    end

    metadataList = { ...
        outputs.solver.Metadata, ...
        outputs.solverResult.Metadata, ...
        outputs.optimisationProblem.Metadata, ...
        outputs.validationProblem.Metadata, ...
        outputs.validationProtocol.Metadata, ...
        outputs.validationResult.Metadata};
    for j = 1:numel(metadataList)
        localVerifyNoPrivilegedFields(testCase, metadataList{j});
    end
end
end

function testRunnerArchitectureBoundaries(testCase)
source = lower(localExecutableSource(localRunnerPath()));
forbiddenCalls = [ ...
    "createevaluationoracle"; ...
    "evaluationoracle("; ...
    ".evaluate("; ...
    ".simulate("; ...
    "simulator.simulate("; ...
    "problem.simulator"];

for k = 1:numel(forbiddenCalls)
    verifyFalse(testCase, contains(source, forbiddenCalls(k)), ...
        forbiddenCalls(k));
end
verifyEqual(testCase, ...
    numel(regexp(source, '\.solve\s*\(', 'match')), 1);
end

function testCallerGlobalRNGIsUnchanged(testCase)
verifyEqual(testCase, testCase.TestData.CallerRngAfter, ...
    testCase.TestData.CallerRngBefore);
end

function testRepeatedRepresentativeCellIsDeterministic(testCase)
first = localDeterministicSnapshot(testCase.TestData.AbsOutputs);
second = localDeterministicSnapshot( ...
    testCase.TestData.RepeatedAbsOutputs);
verifyTrue(testCase, isequaln(first, second));
end

function localVerifyConfiguration(testCase, solver, config, candidateSeed)
configFields = fieldnames(config);
for k = 1:numel(configFields)
    field = configFields{k};
    verifyTrue(testCase, isprop(solver, field), field);
    verifyEqual(testCase, solver.(field), config.(field), field);
end

expectedOptionFields = sort([configFields; {'CandidateSeed'}]);
verifyEqual(testCase, sort(fieldnames(solver.Options)), ...
    expectedOptionFields);
verifyEqual(testCase, solver.Options.CandidateSeed, candidateSeed);
end

function localVerifyNoPrivilegedFields(testCase, metadata)
names = lower(string(fieldnames(metadata)));
forbiddenTokens = [ ...
    "center"; ...
    "centre"; ...
    "optimum"; ...
    "expectedobjective"; ...
    "truevariance"; ...
    "regret"];

for k = 1:numel(forbiddenTokens)
    verifyFalse(testCase, any(contains(names, forbiddenTokens(k))), ...
        forbiddenTokens(k));
end
end

function snapshot = localDeterministicSnapshot(outputs)
snapshot = struct();
snapshot.Protocol = outputs.protocol;
snapshot.PlannedRun = outputs.plannedRun;
snapshot.OptimisationSeed = ...
    outputs.optimisationProblem.RNGManager.GlobalSeed;
snapshot.OptimisationRNGProtocolId = ...
    outputs.optimisationProblem.RNGManager.RNGProtocolId;
snapshot.SolverId = outputs.solver.SolverId;
snapshot.SolverOptions = outputs.solver.Options;
snapshot.ResultTable = localStableTable(outputs.resultTable);
snapshot.IncumbentTable = localStableTable(outputs.incumbentTable);
snapshot.ArchiveTable = localStableTable(outputs.archiveTable);
snapshot.BatchesTable = localStableTable(outputs.batchesTable);
snapshot.TraceTable = localStableTable(outputs.traceTable);
snapshot.ValidationSeed = ...
    outputs.validationProblem.RNGManager.GlobalSeed;
snapshot.ValidationRNGProtocolId = ...
    outputs.validationProblem.RNGManager.RNGProtocolId;
snapshot.ValidationProtocolTable = ...
    localStableTable(outputs.validationProtocolTable);
snapshot.ValidationSummaryTable = ...
    localStableTable(outputs.validationSummaryTable);
snapshot.ValidationCandidateTable = ...
    localStableTable(outputs.validationCandidateTable);
snapshot.ValidationSeparationVerified = ...
    outputs.validationSeparationVerified;
end

function T = localStableTable(T)
unstableNames = { ...
    'BatchId', ...
    'CompatibilityKey', ...
    'CreatedAt', ...
    'RuntimeSeconds', ...
    'Timestamp', ...
    'UpdatedAt'};
removeNames = intersect( ...
    unstableNames, T.Properties.VariableNames, 'stable');
T(:, removeNames) = [];
end

function row = localPlanRow(plan, problemKey, solverKey, budgetKey, m)
mask = plan.ProblemKey == problemKey & ...
    plan.SolverKey == solverKey & ...
    plan.BudgetKey == budgetKey & ...
    plan.MacroReplicationIndex == m;
row = plan(mask, :);

if height(row) ~= 1
    error('SBSO:testUALBSFocusedStudyCellExecution:UnexpectedPlanCell', ...
        'Expected exactly one row for the requested plan coordinates.');
end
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

function pathString = localRunnerPath()
pathString = fullfile(localFocusedStudyDir(), ...
    'runUALBSFocusedStudyCell.m');
end

function directory = localFocusedStudyDir()
directory = fullfile(localRepoRoot(), 'examples', 'ualbsFocusedStudy');
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
integrationDir = fileparts(thisFile);
testsDir = fileparts(integrationDir);
repoRoot = fileparts(testsDir);
end
