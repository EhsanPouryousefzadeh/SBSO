function tests = testNoisyQuadraticArchiveBandSearchSmoke
%TESTNOISYQUADRATICARCHIVEBANDSEARCHSMOKE ArchiveBandSearch integration smoke tests.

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

function testCompleteOptimisationTimeWorkflow(testCase)
config = localCompleteWorkflowConfig();
args = localConfigArgs(config);
outputs = run_noisy_quadratic_archive_band_search(args{:});

verifyTrue(testCase, isstruct(outputs));
verifyTrue(testCase, isscalar(outputs));
verifyEqual(testCase, fieldnames(outputs), localExpectedOutputFields());

verifyClass(testCase, outputs.problem, 'sbso.core.Problem');
verifyClass(testCase, outputs.solver, ...
    'sbso.algorithms.ArchiveBandSearch');
verifyClass(testCase, outputs.solverResult, 'sbso.core.SolverResult');

localVerifySolverConfiguration(testCase, outputs.solver, config);
verifyFalse(testCase, outputs.solver.AllowReevaluation);

resultTable = outputs.resultTable;
archiveTable = outputs.archiveTable;
batchesTable = outputs.batchesTable;
traceTable = outputs.traceTable;
incumbentTable = outputs.incumbentTable;

verifyEqual(testCase, height(resultTable), 1);
verifyEqual(testCase, string(resultTable.SolverName(1)), ...
    "ArchiveBandSearch");
verifyEqual(testCase, string(resultTable.ProblemName(1)), ...
    "noisyQuadratic");
verifyEqual(testCase, string(resultTable.ProblemId(1)), ...
    "noisyQuadratic_v1");
verifyEqual(testCase, string(resultTable.ObjectiveSense(1)), "minimize");
verifyEqual(testCase, string(resultTable.TerminationStatus(1)), ...
    "completed");
verifyEqual(testCase, resultTable.NumIterations(1), 6);
verifyEqual(testCase, resultTable.NumCandidateEvaluations(1), 6);
verifyEqual(testCase, resultTable.NumReplications(1), 18);
verifyTrue(testCase, resultTable.HasArchive(1));
verifyTrue(testCase, resultTable.HasIncumbent(1));
verifyFalse(testCase, resultTable.HasValidationResult(1));

verifyEqual(testCase, height(archiveTable), 6);
verifyEqual(testCase, height(batchesTable), 6);
verifyEqual(testCase, height(traceTable), 6);
verifyEqual(testCase, height(incumbentTable), 1);

verifyEqual(testCase, numel(unique(string(archiveTable.XKey))), 6);
verifyEqual(testCase, traceTable.Iteration, (1:6)');
verifyEqual(testCase, traceTable.CandidateEvaluationsUsed, (1:6)');
verifyEqual(testCase, traceTable.OptimisationReplicationsUsed, (3:3:18)');

localVerifyArchivedDecisionsInsideSpace(testCase, outputs);

verifyTrue(testCase, all(archiveTable.NumBatches == 1));
verifyTrue(testCase, all(archiveTable.TotalReplications == 3));
verifyTrue(testCase, all(batchesTable.NumReplications == 3));
verifyTrue(testCase, all(isfinite(archiveTable.ObjectiveEstimate)));
verifyTrue(testCase, all(isfinite(traceTable.ObjectiveEstimate)));

localVerifyRunnerArchitecturalAudit(testCase);
localVerifyRunnerHelpTextAudit(testCase);
end

function testFullBatchBudgetExhaustion(testCase)
config = localCompleteWorkflowConfig();
config.GlobalSeed = 414;
config.CandidateSeed = 313;
config.MaxOptimisationReplications = 8;

args = localConfigArgs(config);
outputs = run_noisy_quadratic_archive_band_search(args{:});

resultTable = outputs.resultTable;
archiveTable = outputs.archiveTable;
batchesTable = outputs.batchesTable;
traceTable = outputs.traceTable;

verifyEqual(testCase, string(resultTable.TerminationStatus(1)), ...
    "budget-exhausted");
verifyEqual(testCase, resultTable.NumIterations(1), 2);
verifyEqual(testCase, resultTable.NumCandidateEvaluations(1), 2);
verifyEqual(testCase, resultTable.NumReplications(1), 6);
verifyLessThanOrEqual(testCase, resultTable.NumReplications(1), 8);
verifyEqual(testCase, 8 - resultTable.NumReplications(1), 2);

verifyEqual(testCase, height(archiveTable), 2);
verifyEqual(testCase, height(batchesTable), 2);
verifyEqual(testCase, height(traceTable), 2);
verifyTrue(testCase, all(batchesTable.NumReplications == 3));
verifyFalse(testCase, any(batchesTable.NumReplications ~= 3));
verifyTrue(testCase, resultTable.HasArchive(1));
verifyTrue(testCase, resultTable.HasIncumbent(1));
verifyFalse(testCase, resultTable.HasValidationResult(1));
end

function testDeterministicReplay(testCase)
config = localCompleteWorkflowConfig();

args = localConfigArgs(config);
outputs1 = run_noisy_quadratic_archive_band_search(args{:});
outputs2 = run_noisy_quadratic_archive_band_search(args{:});

tol = 1e-12;

localVerifySolverConfiguration(testCase, outputs1.solver, config);
localVerifySolverConfiguration(testCase, outputs2.solver, config);

archive1 = outputs1.archiveTable;
archive2 = outputs2.archiveTable;
verifyEqual(testCase, archive1.XKey, archive2.XKey);
verifyEqual(testCase, localArchivedDecisionMatrix(outputs1), ...
    localArchivedDecisionMatrix(outputs2), 'AbsTol', tol);
verifyEqual(testCase, archive1.ObjectiveEstimate, ...
    archive2.ObjectiveEstimate, 'AbsTol', tol);
verifyEqual(testCase, archive1.ObjectiveHalfWidth, ...
    archive2.ObjectiveHalfWidth, 'AbsTol', tol);

trace1 = outputs1.traceTable;
trace2 = outputs2.traceTable;
verifyEqual(testCase, trace1.XKey, trace2.XKey);
verifyEqual(testCase, trace1.ObjectiveEstimate, ...
    trace2.ObjectiveEstimate, 'AbsTol', tol);
verifyEqual(testCase, trace1.ObjectiveHalfWidth, ...
    trace2.ObjectiveHalfWidth, 'AbsTol', tol);

result1 = outputs1.resultTable;
result2 = outputs2.resultTable;
verifyEqual(testCase, result1.NumIterations(1), result2.NumIterations(1));
verifyEqual(testCase, result1.NumCandidateEvaluations(1), ...
    result2.NumCandidateEvaluations(1));
verifyEqual(testCase, result1.NumReplications(1), ...
    result2.NumReplications(1));

incumbent1 = outputs1.incumbentTable;
incumbent2 = outputs2.incumbentTable;
verifyEqual(testCase, incumbent1.XKey, incumbent2.XKey);
verifyEqual(testCase, incumbent1.ObjectiveEstimate, ...
    incumbent2.ObjectiveEstimate, 'AbsTol', tol);
verifyEqual(testCase, incumbent1.ObjectiveHalfWidth, ...
    incumbent2.ObjectiveHalfWidth, 'AbsTol', tol);
end

function config = localCompleteWorkflowConfig()
config = struct();
config.GlobalSeed = 404;
config.ConfidenceLevel = 0.95;
config.NumCandidates = 6;
config.NumInitialCandidates = 2;
config.NumReplicationsPerCandidate = 3;
config.MaxOptimisationReplications = 18;
config.CandidateSeed = 303;
config.CandidatePoolSize = 8;
config.LocalCandidateProbability = 0.75;
config.InitialBandFraction = 0.30;
config.FinalBandFraction = 0.10;
config.EliteFraction = 0.50;
config.ExplorationWeight = 0.50;
config.ExplorationDecay = 0.95;
config.LipschitzInflation = 1.25;
config.MinimumLipschitz = 1e-12;
end

function args = localConfigArgs(config)
args = { ...
    'GlobalSeed', config.GlobalSeed, ...
    'ConfidenceLevel', config.ConfidenceLevel, ...
    'NumCandidates', config.NumCandidates, ...
    'NumInitialCandidates', config.NumInitialCandidates, ...
    'NumReplicationsPerCandidate', config.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', config.MaxOptimisationReplications, ...
    'CandidateSeed', config.CandidateSeed, ...
    'CandidatePoolSize', config.CandidatePoolSize, ...
    'LocalCandidateProbability', config.LocalCandidateProbability, ...
    'InitialBandFraction', config.InitialBandFraction, ...
    'FinalBandFraction', config.FinalBandFraction, ...
    'EliteFraction', config.EliteFraction, ...
    'ExplorationWeight', config.ExplorationWeight, ...
    'ExplorationDecay', config.ExplorationDecay, ...
    'LipschitzInflation', config.LipschitzInflation, ...
    'MinimumLipschitz', config.MinimumLipschitz};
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
tol = 1e-12;

verifyEqual(testCase, solver.NumCandidates, config.NumCandidates);
verifyEqual(testCase, solver.NumInitialCandidates, ...
    config.NumInitialCandidates);
verifyEqual(testCase, solver.NumReplicationsPerCandidate, ...
    config.NumReplicationsPerCandidate);
verifyEqual(testCase, solver.MaxOptimisationReplications, ...
    config.MaxOptimisationReplications);
verifyEqual(testCase, solver.CandidateSeed, config.CandidateSeed);
verifyEqual(testCase, solver.CandidatePoolSize, config.CandidatePoolSize);
verifyEqual(testCase, solver.LocalCandidateProbability, ...
    config.LocalCandidateProbability, 'AbsTol', tol);
verifyEqual(testCase, solver.InitialBandFraction, ...
    config.InitialBandFraction, 'AbsTol', tol);
verifyEqual(testCase, solver.FinalBandFraction, ...
    config.FinalBandFraction, 'AbsTol', tol);
verifyEqual(testCase, solver.EliteFraction, config.EliteFraction, ...
    'AbsTol', tol);
verifyEqual(testCase, solver.ExplorationWeight, ...
    config.ExplorationWeight, 'AbsTol', tol);
verifyEqual(testCase, solver.ExplorationDecay, ...
    config.ExplorationDecay, 'AbsTol', tol);
verifyEqual(testCase, solver.LipschitzInflation, ...
    config.LipschitzInflation, 'AbsTol', tol);
verifyEqual(testCase, solver.MinimumLipschitz, ...
    config.MinimumLipschitz, 'AbsTol', tol);
verifyFalse(testCase, solver.AllowReevaluation);
end

function localVerifyArchivedDecisionsInsideSpace(testCase, outputs)
records = outputs.solverResult.Archive.records();

for k = 1:numel(records)
    verifyTrue(testCase, outputs.problem.contains(records{k}.X));
end
end

function X = localArchivedDecisionMatrix(outputs)
records = outputs.solverResult.Archive.records();

if isempty(records)
    X = zeros(0, 0);
    return;
end

dimension = numel(records{1}.X);
X = nan(numel(records), dimension);

for k = 1:numel(records)
    X(k, :) = records{k}.X;
end
end

function localVerifyRunnerArchitecturalAudit(testCase)
source = localRunnerExecutableSource();

forbidden = [
    "noisyQuadraticSimulator("
    "createEvaluationOracle("
    "sbso.core.EvaluationOracle"
    "EvaluationArchive"
    "archive.update"
    "run_noisy_quadratic_random_search("
    "sbso.algorithms.RandomSearch"
    "ValidationProtocol"
    "ValidationResult"
    "withValidationResult"
    "'IncumbentRule'"
];

for k = 1:numel(forbidden)
    verifyFalse(testCase, contains(source, forbidden(k)), ...
        "Forbidden executable runner reference: " + forbidden(k));
end
end

function localVerifyRunnerHelpTextAudit(testCase)
source = fileread(localRunnerPath());
source = regexprep(source, '%', ' ');
source = regexprep(source, '\s+', ' ');

requiredText = [
    "ArchiveBandSearch is an archive-guided heuristic baseline"
    "not a certified Lipschitz constant of the expected objective"
    "not deterministic objective bounds"
    "not statistical confidence intervals"
    "does not explicitly use Monte Carlo variance or confidence half-width"
    "optimisation-time search estimates"
    "No post-optimisation validation is performed"
    "does not compare against RandomSearch"
    "makes no convergence, global-optimality"
    "eligible-random fallback when finite candidate-set construction is empty"
];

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
    'run_noisy_quadratic_archive_band_search.m');
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
integrationDir = fileparts(thisFile);
testsDir = fileparts(integrationDir);
repoRoot = fileparts(testsDir);
end
