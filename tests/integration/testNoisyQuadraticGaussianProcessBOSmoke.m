function tests = testNoisyQuadraticGaussianProcessBOSmoke
%TESTNOISYQUADRATICGAUSSIANPROCESSBOSMOKE GaussianProcessBO integration smoke tests.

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

function testCompleteWorkflow(testCase)
config = localDefaultG2Config();
args = localConfigArgs(config);
outputs = run_noisy_quadratic_gaussian_process_bo(args{:});

verifyTrue(testCase, isstruct(outputs));
verifyTrue(testCase, isscalar(outputs));
verifyEqual(testCase, fieldnames(outputs), localExpectedOutputFields());
verifyClass(testCase, outputs.problem, 'sbso.core.Problem');
verifyEqual(testCase, string(outputs.problem.Name), "noisyQuadratic");
verifyEqual(testCase, string(outputs.problem.ProblemId), ...
    "noisyQuadratic_v1");
verifyEqual(testCase, string(outputs.problem.ObjectiveSense), "minimize");
verifyFalse(testCase, outputs.problem.hasConstraints());
verifyEqual(testCase, outputs.problem.RNGManager.GlobalSeed, ...
    config.GlobalSeed);
verifyEqual(testCase, outputs.problem.Estimator.ConfidenceLevel, ...
    config.ConfidenceLevel, 'AbsTol', 0);

verifyClass(testCase, outputs.solver, ...
    'sbso.algorithms.GaussianProcessBO');
verifyClass(testCase, outputs.solverResult, 'sbso.core.SolverResult');
localVerifySolverConfiguration(testCase, outputs.solver, config);

result = outputs.solverResult;
verifyEqual(testCase, string(result.TerminationStatus), "completed");
verifyEqual(testCase, result.NumIterations, 10);
verifyEqual(testCase, result.NumCandidateEvaluations, 10);
verifyEqual(testCase, result.NumReplications, 50);
verifyEqual(testCase, height(result.Trace), 10);
verifyEqual(testCase, result.Archive.numBatches(), 10);

batches = localBatchesInEvaluationOrder(result.Archive);
verifyEqual(testCase, numel(batches), 10);
verifyEqual(testCase, cellfun(@(batch) batch.EvaluationId, batches), 1:10);
verifyEqual(testCase, ...
    cellfun(@(batch) batch.NumReplications, batches), ...
    5 * ones(1, 10));

trace = result.Trace;
verifyTrue(testCase, all(trace.IsSeedPoint(1:4)));
verifyFalse(testCase, any(trace.IsSeedPoint(5:10)));
verifyEqual(testCase, trace.Iteration, (1:10)');
verifyEqual(testCase, trace.CandidateEvaluationsUsed, (1:10)');
verifyEqual(testCase, ...
    trace.OptimisationReplicationsUsed, (5:5:50)');

metadata = result.Metadata;
verifyEqual(testCase, metadata.numSeedEvaluations, 4);
verifyEqual(testCase, metadata.numModelGuidedEvaluations, 6);
verifyEqual(testCase, metadata.unusedOptimisationReplications, 0);
verifyEqual(testCase, metadata.backendName, "MathWorks bayesopt");
verifyEqual(testCase, metadata.acquisitionFunctionName, ...
    "expected-improvement-plus");
verifyEqual(testCase, metadata.observationPolicy, ...
    "current-evaluation-batch-sample-mean");
verifyEqual(testCase, metadata.noiseModelScope, "backend-only");
verifyFalse(testCase, ...
    metadata.usesCandidateSpecificObservationVariance);
verifyTrue(testCase, metadata.backendHistoryVerified);

verifyTrue(testCase, result.hasIncumbent());
verifyClass(testCase, result.IncumbentRecord, ...
    'sbso.archive.ArchiveRecord');
verifyTrue(testCase, result.Archive.contains(result.IncumbentRecord.X));
verifyTrue(testCase, any(trace.XKey == result.IncumbentRecord.XKey));
verifyFalse(testCase, result.hasValidationResult());
verifyEmpty(testCase, result.ValidationResult);

localVerifyOutputTables(testCase, outputs);
localVerifyRunnerArchitecture(testCase);
localVerifyRunnerHelpText(testCase);
end

function testResidualBudgetCompleteBatchAccounting(testCase)
config = localDefaultG2Config();
config.GlobalSeed = 22345;
config.NumReplicationsPerCandidate = 3;
config.MaxOptimisationReplications = 31;
config.SearchSeed = 6489;
args = localConfigArgs(config);
outputs = run_noisy_quadratic_gaussian_process_bo(args{:});

result = outputs.solverResult;
verifyEqual(testCase, result.NumIterations, 10);
verifyEqual(testCase, result.NumCandidateEvaluations, 10);
verifyEqual(testCase, result.NumReplications, 30);
verifyEqual(testCase, ...
    result.BudgetSummary.optimisationReplicationsUsed, 30);
verifyEqual(testCase, result.BudgetSummary.candidateEvaluationsUsed, 10);
verifyEqual(testCase, ...
    result.Metadata.unusedOptimisationReplications, 1);
verifyEqual(testCase, result.Archive.numBatches(), 10);
verifyEqual(testCase, height(result.Trace), 10);
verifyEqual(testCase, height(outputs.batchesTable), 10);
verifyTrue(testCase, all(outputs.batchesTable.NumReplications == 3));
verifyEqual(testCase, sum(outputs.batchesTable.NumReplications), 30);
verifyTrue(testCase, all(result.Trace.IsSeedPoint(1:4)));
verifyFalse(testCase, any(result.Trace.IsSeedPoint(5:10)));
verifyEqual(testCase, result.Metadata.numSeedEvaluations, 4);
verifyEqual(testCase, result.Metadata.numModelGuidedEvaluations, 6);
verifyEqual(testCase, result.Metadata.maxObjectiveEvaluations, 10);
verifyEqual(testCase, result.Metadata.numObjectiveEvaluations, 10);
end

function testDeterministicReplay(testCase)
config = localDefaultG2Config();
config.GlobalSeed = 32345;
config.SearchSeed = 7489;
args = localConfigArgs(config);

outputs1 = run_noisy_quadratic_gaussian_process_bo(args{:});
outputs2 = run_noisy_quadratic_gaussian_process_bo(args{:});

trace1 = outputs1.traceTable;
trace2 = outputs2.traceTable;
verifyEqual(testCase, trace1.X, trace2.X);
verifyEqual(testCase, trace1.XKey, trace2.XKey);
verifyEqual(testCase, trace1.ObjectiveEstimate, ...
    trace2.ObjectiveEstimate);
verifyTrue(testCase, isequaln(trace1.ObjectiveHalfWidth, ...
    trace2.ObjectiveHalfWidth));
verifyEqual(testCase, trace1, trace2);

batches1 = localBatchesInEvaluationOrder(outputs1.solverResult.Archive);
batches2 = localBatchesInEvaluationOrder(outputs2.solverResult.Archive);
verifyEqual(testCase, numel(batches1), numel(batches2));

for k = 1:numel(batches1)
    verifyEqual(testCase, batches1{k}.EvaluationId, ...
        batches2{k}.EvaluationId);
    verifyEqual(testCase, batches1{k}.BatchId, batches2{k}.BatchId);
    verifyEqual(testCase, batches1{k}.X, batches2{k}.X);
    verifyEqual(testCase, batches1{k}.XKey, batches2{k}.XKey);
    verifyEqual(testCase, batches1{k}.ObjectiveEstimate, ...
        batches2{k}.ObjectiveEstimate);
    verifyTrue(testCase, isequaln(batches1{k}.ObjectiveHalfWidth, ...
        batches2{k}.ObjectiveHalfWidth));
    verifyEqual(testCase, batches1{k}.NumReplications, ...
        batches2{k}.NumReplications);
end

result1 = outputs1.solverResult;
result2 = outputs2.solverResult;
verifyEqual(testCase, result1.NumIterations, result2.NumIterations);
verifyEqual(testCase, result1.NumCandidateEvaluations, ...
    result2.NumCandidateEvaluations);
verifyEqual(testCase, result1.NumReplications, result2.NumReplications);
verifyEqual(testCase, result1.IncumbentX, result2.IncumbentX);
verifyEqual(testCase, result1.IncumbentXKey, result2.IncumbentXKey);
verifyEqual(testCase, result1.Metadata.recommendationIteration, ...
    result2.Metadata.recommendationIteration);
verifyEqual(testCase, result1.Metadata.recommendationCriterionValue, ...
    result2.Metadata.recommendationCriterionValue);
verifyEqual(testCase, string(result1.TerminationStatus), ...
    string(result2.TerminationStatus));
localVerifyFixedPolicyMetadata(testCase, result1.Metadata, ...
    result2.Metadata);
end

function config = localDefaultG2Config()
config = struct();
config.GlobalSeed = 12345;
config.ConfidenceLevel = 0.95;
config.NumReplicationsPerCandidate = 5;
config.MaxOptimisationReplications = 50;
config.SearchSeed = 5489;
config.Verbose = false;
end

function args = localConfigArgs(config)
args = { ...
    'GlobalSeed', config.GlobalSeed, ...
    'ConfidenceLevel', config.ConfidenceLevel, ...
    'NumReplicationsPerCandidate', ...
        config.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', ...
        config.MaxOptimisationReplications, ...
    'SearchSeed', config.SearchSeed, ...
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

function localVerifySolverConfiguration(testCase, solver, config)
verifyEqual(testCase, solver.NumReplicationsPerCandidate, ...
    config.NumReplicationsPerCandidate);
verifyEqual(testCase, solver.MaxOptimisationReplications, ...
    config.MaxOptimisationReplications);
verifyEqual(testCase, solver.MaxObjectiveEvaluations, 10);
verifyEqual(testCase, solver.SearchSeed, config.SearchSeed);
verifyEqual(testCase, solver.Verbose, config.Verbose);
end

function localVerifyOutputTables(testCase, outputs)
verifyEqual(testCase, height(outputs.solverTable), 1);
verifyEqual(testCase, height(outputs.resultTable), 1);
verifyEqual(testCase, height(outputs.incumbentTable), 1);
verifyGreaterThanOrEqual(testCase, height(outputs.archiveTable), 1);
verifyEqual(testCase, height(outputs.batchesTable), 10);
verifyEqual(testCase, height(outputs.traceTable), 10);

verifyTrue(testCase, all(ismember( ...
    {'Name', 'SolverId', 'ClassName'}, ...
    outputs.solverTable.Properties.VariableNames)));
verifyTrue(testCase, all(ismember( ...
    {'SolverName', 'ProblemName', 'ProblemId', 'TerminationStatus', ...
     'NumIterations', 'NumCandidateEvaluations', 'NumReplications', ...
     'HasArchive', 'HasIncumbent', 'HasValidationResult'}, ...
    outputs.resultTable.Properties.VariableNames)));
verifyTrue(testCase, all(ismember( ...
    {'XKey', 'ObjectiveEstimate', 'ObjectiveHalfWidth'}, ...
    outputs.incumbentTable.Properties.VariableNames)));
verifyTrue(testCase, all(ismember( ...
    {'BatchId', 'EvaluationId', 'XKey', 'NumReplications', ...
     'ObjectiveEstimate', 'ObjectiveHalfWidth'}, ...
    outputs.batchesTable.Properties.VariableNames)));
verifyTrue(testCase, all(ismember( ...
    {'Iteration', 'XKey', 'ObjectiveEstimate', 'ObjectiveHalfWidth', ...
     'X', 'BackendEvaluationIndex', 'IsSeedPoint'}, ...
    outputs.traceTable.Properties.VariableNames)));

verifyEqual(testCase, outputs.resultTable.NumIterations(1), 10);
verifyEqual(testCase, outputs.resultTable.NumCandidateEvaluations(1), 10);
verifyEqual(testCase, outputs.resultTable.NumReplications(1), 50);
verifyTrue(testCase, outputs.resultTable.HasArchive(1));
verifyTrue(testCase, outputs.resultTable.HasIncumbent(1));
verifyFalse(testCase, outputs.resultTable.HasValidationResult(1));
verifyEqual(testCase, sum(outputs.archiveTable.NumBatches), 10);
verifyEqual(testCase, sum(outputs.archiveTable.TotalReplications), 50);
end

function localVerifyFixedPolicyMetadata(testCase, metadata1, metadata2)
fields = { ...
    'backendName', ...
    'acquisitionFunctionName', ...
    'isObjectiveDeterministic', ...
    'useParallel', ...
    'numSeedPoints', ...
    'numSeedEvaluations', ...
    'numModelGuidedEvaluations', ...
    'recommendationCriterion', ...
    'observationPolicy', ...
    'noiseModelScope', ...
    'usesCandidateSpecificObservationVariance', ...
    'backendHistoryVerified', ...
    'fixedNumReplicationsPerCandidate'};

for k = 1:numel(fields)
    verifyEqual(testCase, metadata1.(fields{k}), metadata2.(fields{k}));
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

function localVerifyRunnerArchitecture(testCase)
source = localRunnerExecutableSource();
required = [ ...
    "makeNoisyQuadraticProblem("; ...
    "sbso.algorithms.GaussianProcessBO("; ...
    "solver.solve(problem)"];

for k = 1:numel(required)
    verifyTrue(testCase, contains(source, required(k)), ...
        "Missing required executable runner reference: " + required(k));
end

forbidden = [ ...
    "bayesopt"; ...
    "optimizableVariable"; ...
    "bestPoint"; ...
    "problem.createEvaluationOracle"; ...
    "oracle.evaluate"; ...
    "Simulator.simulate"; ...
    "EvaluationArchive"; ...
    "BudgetController"; ...
    "ValidationProtocol"; ...
    "withValidationResult"; ...
    "NumSeedPoints"; ...
    "AcquisitionFunctionName"; ...
    "IsObjectiveDeterministic"; ...
    "UseParallel"; ...
    "RecommendationCriterion"; ...
    "InitialX"; ...
    "ExplorationRatio"; ...
    "GPActiveSetSize"];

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
    "standard MathWorks bayesopt reference backend through SBSO"; ...
    "Simulator evaluation remains EvaluationOracle-mediated inside GaussianProcessBO"; ...
    "each backend observation is one current fixed-replication Monte Carlo batch sample mean"; ...
    "specific to GaussianProcessBO, not assumptions of SBSO generally"; ...
    "SolverResult is optimisation-time only"; ...
    "Separate validation is not performed here"; ...
    "must not be treated as independently validated performance"];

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
    'run_noisy_quadratic_gaussian_process_bo.m');
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
integrationDir = fileparts(thisFile);
testsDir = fileparts(integrationDir);
repoRoot = fileparts(testsDir);
end
