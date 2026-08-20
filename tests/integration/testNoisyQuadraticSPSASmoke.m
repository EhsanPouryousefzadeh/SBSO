function tests = testNoisyQuadraticSPSASmoke
%TESTNOISYQUADRATICSPSASMOKE Batch S2 SPSA integration smoke tests.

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
addpath(fullfile(repoRoot, 'examples', 'noisyQuadratic'));
end

function testCompleteSPSAWorkflow(testCase)
config = localCompleteWorkflowConfig();
args = localConfigArgs(config);
outputs = run_noisy_quadratic_spsa(args{:});

verifyTrue(testCase, isstruct(outputs));
verifyTrue(testCase, isscalar(outputs));
verifyEqual(testCase, fieldnames(outputs), localExpectedOutputFields());

verifyClass(testCase, outputs.problem, 'sbso.core.Problem');
verifyClass(testCase, outputs.solver, 'sbso.algorithms.SPSA');
verifyClass(testCase, outputs.solverResult, 'sbso.core.SolverResult');
localVerifyConfiguration(testCase, outputs, config);

result = outputs.solverResult;
verifyEqual(testCase, string(result.TerminationStatus), "budget-exhausted");
verifyEqual(testCase, result.NumIterations, 5);
verifyEqual(testCase, result.NumCandidateEvaluations, 10);
verifyEqual(testCase, result.NumReplications, 30);
verifyEqual(testCase, ...
    result.BudgetSummary.optimisationReplicationsUsed, 30);
verifyEqual(testCase, result.BudgetSummary.candidateEvaluationsUsed, 10);
verifyEqual(testCase, result.Metadata.numCompletePairs, 5);
verifyEqual(testCase, result.Metadata.pairReplicationCost, 6);
verifyEqual(testCase, result.Metadata.unusedOptimisationReplications, 0);

verifyEqual(testCase, height(outputs.solverTable), 1);
verifyEqual(testCase, height(outputs.resultTable), 1);
verifyEqual(testCase, height(outputs.traceTable), 5);
verifyEqual(testCase, height(outputs.batchesTable), 10);
verifyEqual(testCase, height(outputs.incumbentTable), 1);
verifyGreaterThanOrEqual(testCase, height(outputs.archiveTable), 1);
verifyLessThanOrEqual(testCase, height(outputs.archiveTable), 10);

batches = localBatchesInEvaluationOrder(result.Archive);
verifyEqual(testCase, numel(batches), 10);
batchReplications = cellfun(@(batch) batch.NumReplications, batches);
verifyEqual(testCase, batchReplications(:), 3 * ones(10, 1));
verifyEqual(testCase, sum(batchReplications), 30);
verifyTrue(testCase, all(outputs.batchesTable.NumReplications == 3));
verifyEqual(testCase, sum(outputs.batchesTable.NumReplications), 30);

evaluationIds = cellfun(@(batch) batch.EvaluationId, batches);
verifyEqual(testCase, evaluationIds(:), (1:10)');
actualBatchIds = string(cellfun( ...
    @(batch) batch.BatchId, batches, 'UniformOutput', false));
verifyEqual(testCase, actualBatchIds(:), localExpectedBatchIds(5));

trace = outputs.traceTable;
verifyEqual(testCase, trace.Iteration, (1:5)');
verifyEqual(testCase, trace.CandidateEvaluationsUsed, [2; 4; 6; 8; 10]);
verifyEqual(testCase, ...
    trace.OptimisationReplicationsUsed, [6; 12; 18; 24; 30]);
verifyTrue(testCase, all(isnan(trace.ObjectiveEstimate)));
verifyTrue(testCase, all(isnan(trace.ObjectiveHalfWidth)));
verifyTrue(testCase, all(cellfun( ...
    @(x) outputs.problem.DecisionSpace.contains(x), trace.X)));
verifyTrue(testCase, all(cellfun( ...
    @(x) isnumeric(x) && all(isfinite(x(:))), ...
    trace.GradientCentreX)));
verifyTrue(testCase, all(cellfun( ...
    @(delta) all(ismember(delta(:), [-1 1])), ...
    trace.PerturbationVector)));
verifyTrue(testCase, all(cellfun( ...
    @(gradient) isnumeric(gradient) && all(isfinite(gradient(:))), ...
    trace.GradientEstimate)));
verifyTrue(testCase, all(isfinite(trace.PlusObjectiveEstimate)));
verifyTrue(testCase, all(isfinite(trace.MinusObjectiveEstimate)));

for k = 1:numel(batches)
    verifyTrue(testCase, ...
        outputs.problem.DecisionSpace.contains(batches{k}.X));
end

verifyTrue(testCase, result.hasIncumbent());
verifyFalse(testCase, result.hasValidationResult());
verifyEmpty(testCase, result.IncumbentRecord);
verifyTrue(testCase, ...
    outputs.problem.DecisionSpace.contains(result.IncumbentX));
verifyEqual(testCase, string(result.IncumbentXKey), ...
    string(outputs.problem.DecisionSpace.key(result.IncumbentX)));
verifyTrue(testCase, isnan(result.IncumbentObjectiveEstimate));
verifyTrue(testCase, isnan(result.IncumbentObjectiveHalfWidth));
verifyEqual(testCase, string(outputs.incumbentTable.XKey(1)), ...
    string(result.IncumbentXKey));
verifyTrue(testCase, isnan(outputs.incumbentTable.ObjectiveEstimate(1)));
verifyTrue(testCase, isnan(outputs.incumbentTable.ObjectiveHalfWidth(1)));

localVerifyRunnerArchitecture(testCase);
localVerifyRunnerHelpText(testCase);
end

function testResidualBudgetPairAtomicity(testCase)
config = localCompleteWorkflowConfig();
config.GlobalSeed = 414;
config.MaxOptimisationReplications = 14;
config.PerturbationSeed = 313;
args = localConfigArgs(config);
outputs = run_noisy_quadratic_spsa(args{:});

result = outputs.solverResult;
verifyEqual(testCase, string(result.TerminationStatus), "budget-exhausted");
verifyEqual(testCase, result.NumIterations, 2);
verifyEqual(testCase, result.NumCandidateEvaluations, 4);
verifyEqual(testCase, result.NumReplications, 12);
verifyEqual(testCase, result.Metadata.unusedOptimisationReplications, 2);
verifyEqual(testCase, result.Metadata.numCompletePairs, 2);
verifyEqual(testCase, result.Metadata.pairReplicationCost, 6);
verifyEqual(testCase, height(outputs.traceTable), 2);
verifyEqual(testCase, height(outputs.batchesTable), 4);

batches = localBatchesInEvaluationOrder(result.Archive);
verifyEqual(testCase, numel(batches), 4);
batchReplications = cellfun(@(batch) batch.NumReplications, batches);
verifyEqual(testCase, batchReplications(:), 3 * ones(4, 1));
verifyEqual(testCase, sum(batchReplications), 12);
verifyEqual(testCase, cellfun(@(batch) batch.EvaluationId, batches), 1:4);

verifyTrue(testCase, result.hasIncumbent());
verifyTrue(testCase, isnan(result.IncumbentObjectiveEstimate));
verifyTrue(testCase, isnan(result.IncumbentObjectiveHalfWidth));
verifyFalse(testCase, result.hasValidationResult());
end

function testDeterministicReplay(testCase)
config = localCompleteWorkflowConfig();
args = localConfigArgs(config);
outputs1 = run_noisy_quadratic_spsa(args{:});
outputs2 = run_noisy_quadratic_spsa(args{:});
tol = 1e-12;

localVerifyConfiguration(testCase, outputs1, config);
localVerifyConfiguration(testCase, outputs2, config);

batches1 = localBatchesInEvaluationOrder(outputs1.solverResult.Archive);
batches2 = localBatchesInEvaluationOrder(outputs2.solverResult.Archive);
verifyEqual(testCase, numel(batches1), numel(batches2));

for k = 1:numel(batches1)
    verifyEqual(testCase, batches1{k}.EvaluationId, batches2{k}.EvaluationId);
    verifyEqual(testCase, string(batches1{k}.BatchId), ...
        string(batches2{k}.BatchId));
    verifyEqual(testCase, string(batches1{k}.XKey), ...
        string(batches2{k}.XKey));
    verifyEqual(testCase, batches1{k}.X, batches2{k}.X, 'AbsTol', tol);
    verifyEqual(testCase, batches1{k}.ObjectiveEstimate, ...
        batches2{k}.ObjectiveEstimate, 'AbsTol', tol);
    verifyEqual(testCase, batches1{k}.ObjectiveHalfWidth, ...
        batches2{k}.ObjectiveHalfWidth, 'AbsTol', tol);
    verifyEqual(testCase, batches1{k}.NumReplications, ...
        batches2{k}.NumReplications);
end

trace1 = outputs1.traceTable;
trace2 = outputs2.traceTable;
localVerifyExactTraceColumns(testCase, trace1, trace2, { ...
    'Iteration', ...
    'CandidateEvaluationsUsed', ...
    'OptimisationReplicationsUsed', ...
    'XKey', ...
    'PlusXKey', ...
    'MinusXKey'});
localVerifyNumericTraceColumns(testCase, trace1, trace2, { ...
    'PlusObjectiveEstimate', ...
    'MinusObjectiveEstimate', ...
    'PlusObjectiveHalfWidth', ...
    'MinusObjectiveHalfWidth', ...
    'GradientNorm', ...
    'GainValue', ...
    'PerturbationScaleValue', ...
    'StepNorm'}, tol);
localVerifyNumericCellTraceColumns(testCase, trace1, trace2, { ...
    'X', ...
    'PreviousX', ...
    'GradientCentreX', ...
    'PerturbationVector', ...
    'GradientEstimate'}, tol);

result1 = outputs1.solverResult;
result2 = outputs2.solverResult;
verifyEqual(testCase, result1.IncumbentX, result2.IncumbentX, ...
    'AbsTol', tol);
verifyEqual(testCase, string(result1.IncumbentXKey), ...
    string(result2.IncumbentXKey));
verifyTrue(testCase, isnan(result1.IncumbentObjectiveEstimate));
verifyTrue(testCase, isnan(result2.IncumbentObjectiveEstimate));
verifyTrue(testCase, isnan(result1.IncumbentObjectiveHalfWidth));
verifyTrue(testCase, isnan(result2.IncumbentObjectiveHalfWidth));
verifyEqual(testCase, result1.NumIterations, result2.NumIterations);
verifyEqual(testCase, result1.NumCandidateEvaluations, ...
    result2.NumCandidateEvaluations);
verifyEqual(testCase, result1.NumReplications, result2.NumReplications);
verifyEqual(testCase, string(result1.TerminationStatus), ...
    string(result2.TerminationStatus));
end

function config = localCompleteWorkflowConfig()
config = struct();
config.GlobalSeed = 404;
config.ConfidenceLevel = 0.95;
config.InitialPoint = [0 0];
config.GainScale = 0.20;
config.StabilityConstant = 0;
config.PerturbationScale = 0.10;
config.GainExponent = 0.602;
config.PerturbationExponent = 0.101;
config.NumReplicationsPerPerturbation = 3;
config.MaxOptimisationReplications = 30;
config.PerturbationSeed = 303;
config.Verbose = false;
end

function args = localConfigArgs(config)
args = { ...
    'GlobalSeed', config.GlobalSeed, ...
    'ConfidenceLevel', config.ConfidenceLevel, ...
    'InitialPoint', config.InitialPoint, ...
    'GainScale', config.GainScale, ...
    'StabilityConstant', config.StabilityConstant, ...
    'PerturbationScale', config.PerturbationScale, ...
    'GainExponent', config.GainExponent, ...
    'PerturbationExponent', config.PerturbationExponent, ...
    'NumReplicationsPerPerturbation', ...
        config.NumReplicationsPerPerturbation, ...
    'MaxOptimisationReplications', config.MaxOptimisationReplications, ...
    'PerturbationSeed', config.PerturbationSeed, ...
    'Verbose', config.Verbose};
end

function fields = localExpectedOutputFields()
fields = { ...
    'problem'; ...
    'solver'; ...
    'solverResult'; ...
    'solverTable'; ...
    'resultTable'; ...
    'incumbentTable'; ...
    'archiveTable'; ...
    'batchesTable'; ...
    'traceTable'};
end

function localVerifyConfiguration(testCase, outputs, config)
tol = 1e-12;
solver = outputs.solver;

verifyEqual(testCase, outputs.problem.RNGManager.GlobalSeed, ...
    config.GlobalSeed);
verifyEqual(testCase, outputs.problem.Estimator.ConfidenceLevel, ...
    config.ConfidenceLevel, 'AbsTol', tol);
verifyEqual(testCase, solver.InitialPoint, config.InitialPoint, ...
    'AbsTol', tol);
verifyEqual(testCase, solver.GainScale, config.GainScale, 'AbsTol', tol);
verifyEqual(testCase, solver.StabilityConstant, ...
    config.StabilityConstant, 'AbsTol', tol);
verifyEqual(testCase, solver.PerturbationScale, ...
    config.PerturbationScale, 'AbsTol', tol);
verifyEqual(testCase, solver.GainExponent, ...
    config.GainExponent, 'AbsTol', tol);
verifyEqual(testCase, solver.PerturbationExponent, ...
    config.PerturbationExponent, 'AbsTol', tol);
verifyEqual(testCase, solver.NumReplicationsPerPerturbation, ...
    config.NumReplicationsPerPerturbation);
verifyEqual(testCase, solver.MaxOptimisationReplications, ...
    config.MaxOptimisationReplications);
verifyEqual(testCase, solver.PerturbationSeed, config.PerturbationSeed);
verifyEqual(testCase, solver.Verbose, config.Verbose);
end

function ids = localExpectedBatchIds(numPairs)
ids = strings(2 * numPairs, 1);

for iteration = 1:numPairs
    ids(2 * iteration - 1) = string(sprintf( ...
        'spsa_iter_%06d_plus', iteration));
    ids(2 * iteration) = string(sprintf( ...
        'spsa_iter_%06d_minus', iteration));
end
end

function batches = localBatchesInEvaluationOrder(archive)
records = archive.records();
batches = cell(1, 0);

for recordIndex = 1:numel(records)
    batches = [batches, records{recordIndex}.Batches]; %#ok<AGROW>
end

evaluationIds = cellfun(@(batch) batch.EvaluationId, batches);
[~, order] = sort(evaluationIds);
batches = batches(order);
end

function localVerifyExactTraceColumns(testCase, trace1, trace2, names)
for k = 1:numel(names)
    verifyEqual(testCase, trace1.(names{k}), trace2.(names{k}));
end
end

function localVerifyNumericTraceColumns( ...
        testCase, trace1, trace2, names, tolerance)

for k = 1:numel(names)
    verifyEqual(testCase, trace1.(names{k}), trace2.(names{k}), ...
        'AbsTol', tolerance);
end
end

function localVerifyNumericCellTraceColumns( ...
        testCase, trace1, trace2, names, tolerance)

for nameIndex = 1:numel(names)
    values1 = trace1.(names{nameIndex});
    values2 = trace2.(names{nameIndex});
    verifyEqual(testCase, numel(values1), numel(values2));

    for rowIndex = 1:numel(values1)
        verifyEqual(testCase, values1{rowIndex}, values2{rowIndex}, ...
            'AbsTol', tolerance);
    end
end
end

function localVerifyRunnerArchitecture(testCase)
source = localRunnerExecutableSource();
required = [ ...
    "makeNoisyQuadraticProblem("; ...
    "sbso.algorithms.SPSA("; ...
    "solver.solve(problem)"];

for k = 1:numel(required)
    verifyTrue(testCase, contains(source, required(k)), ...
        "Missing required executable runner reference: " + required(k));
end

forbidden = [ ...
    "noisyQuadraticSimulator"; ...
    "createEvaluationOracle"; ...
    "EvaluationOracle"; ...
    "EvaluationArchive"; ...
    "archive.update"; ...
    "RandomSearch"; ...
    "run_noisy_quadratic_random_search"; ...
    "ArchiveBandSearch"; ...
    "run_noisy_quadratic_archive_band_search"; ...
    "ValidationProtocol"; ...
    "ValidationResult"; ...
    "withValidationResult"; ...
    "CRNManager"; ...
    "ScenarioKeys"; ...
    "IntegerBoxSpace"; ...
    "ConstraintMap"; ...
    "FeasibilityAudit"; ...
    "writetable"; ...
    "save("; ...
    "export"; ...
    "parfor"; ...
    "parallel"];

for k = 1:numel(forbidden)
    verifyFalse(testCase, contains(source, forbidden(k)), ...
        "Forbidden executable runner reference: " + forbidden(k));
end
end

function localVerifyRunnerHelpText(testCase)
source = fileread(localRunnerPath());
source = regexprep(source, '%', ' ');
source = regexprep(source, '\s+', ' ');
requiredText = [ ...
    "committed first-order two-sided stochastic-approximation reference solver"; ...
    "workflow is optimisation-time only"; ...
    "noisyQuadratic objective observations are Monte Carlo/noisy simulation observations"; ...
    "final SPSA iterate is the provisional recommendation"; ...
    "intentionally not evaluated during optimisation"; ...
    "optimisation-time objective estimate and confidence half-width are unavailable and reported as NaN"; ...
    "separate post-optimisation validation stage, which is not part of Batch S2"; ...
    "no convergence, global-optimality, optimum-recovery, or superiority claim"; ...
    "example configuration values, not claimed optimal tuning"];

for k = 1:numel(requiredText)
    verifyTrue(testCase, contains(source, requiredText(k)), ...
        "Missing runner help-text statement: " + requiredText(k));
end
end

function source = localRunnerExecutableSource()
text = fileread(localRunnerPath());
lines = regexp(text, '\r\n|\n|\r', 'split');
keep = true(size(lines));

for k = 1:numel(lines)
    keep(k) = ~startsWith(strtrim(lines{k}), '%');
end

source = strjoin(lines(keep), newline);
end

function pathString = localRunnerPath()
pathString = fullfile(localRepoRoot(), ...
    'examples', ...
    'noisyQuadratic', ...
    'run_noisy_quadratic_spsa.m');
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
integrationDir = fileparts(thisFile);
testsDir = fileparts(integrationDir);
repoRoot = fileparts(testsDir);
end
