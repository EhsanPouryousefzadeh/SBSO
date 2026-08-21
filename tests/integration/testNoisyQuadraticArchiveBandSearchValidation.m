function tests = testNoisyQuadraticArchiveBandSearchValidation
%TESTNOISYQUADRATICARCHIVEBANDSEARCHVALIDATION ArchiveBandSearch validation integration tests.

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

function testIncumbentValidationStructureAndSeparation(testCase)
config = localIncumbentValidationConfig();
args = localConfigArgs(config);

outputs = run_noisy_quadratic_archive_band_search_validation(args{:});

verifyTrue(testCase, isstruct(outputs));
verifyTrue(testCase, isscalar(outputs));
verifyEqual(testCase, fieldnames(outputs), localExpectedOutputFields());

verifyClass(testCase, outputs.optimisation.solver, ...
    'sbso.algorithms.ArchiveBandSearch');
verifyClass(testCase, outputs.optimisation.solverResult, ...
    'sbso.core.SolverResult');
verifyClass(testCase, outputs.validationProblem, 'sbso.core.Problem');
verifyClass(testCase, outputs.validationProtocol, ...
    'sbso.validation.ValidationProtocol');
verifyClass(testCase, outputs.validationResult, ...
    'sbso.validation.ValidationResult');
verifyClass(testCase, outputs.validatedSolverResult, ...
    'sbso.core.SolverResult');

verifyFalse(testCase, outputs.optimisation.solverResult.hasValidationResult());
verifyTrue(testCase, outputs.validatedSolverResult.hasValidationResult());

summary = outputs.validationSummaryTable;
candidateTable = outputs.validationCandidateTable;
validatedTable = outputs.validatedSolverResultTable;
originalResultTable = outputs.optimisation.solverResult.toTable();

localVerifySummaryColumns(testCase, summary);
localVerifyCandidateColumns(testCase, candidateTable);

verifyEqual(testCase, string(summary.Status(1)), "completed");
verifyEqual(testCase, summary.NumCandidatesValidated(1), 1);
verifyEqual(testCase, ...
    summary.NumValidationReplicationsPerCandidate(1), 7);
verifyEqual(testCase, summary.TotalValidationReplications(1), 7);

verifyEqual(testCase, height(candidateTable), 1);
verifyEqual(testCase, candidateTable.ValidationReplications(1), 7);
verifyEqual(testCase, string(candidateTable.ValidationPhase(1)), ...
    "validation");
verifyEqual(testCase, string(candidateTable.XKey(1)), ...
    string(outputs.optimisation.incumbentTable.XKey(1)));

verifyFalse(testCase, originalResultTable.HasValidationResult(1));
verifyTrue(testCase, validatedTable.HasValidationResult(1));

localVerifyOptimisationStateUnchanged(testCase, outputs);
localVerifyRunnerSourceScope(testCase);
localVerifyRunnerHelpText(testCase);
end

function testArchiveTopKValidation(testCase)
config = localArchiveTopKValidationConfig();
args = localConfigArgs(config);

outputs = run_noisy_quadratic_archive_band_search_validation(args{:});

summary = outputs.validationSummaryTable;
candidateTable = outputs.validationCandidateTable;
archiveBefore = outputs.optimisation.archiveTable;

verifyEqual(testCase, string(summary.Status(1)), "completed");
verifyEqual(testCase, summary.NumCandidatesValidated(1), 2);
verifyEqual(testCase, ...
    summary.NumValidationReplicationsPerCandidate(1), 5);
verifyEqual(testCase, summary.TotalValidationReplications(1), 10);

verifyEqual(testCase, height(candidateTable), 2);
verifyTrue(testCase, all(candidateTable.ValidationReplications == 5));
verifyTrue(testCase, all(string(candidateTable.ValidationPhase) == ...
    "validation"));
verifyTrue(testCase, all(ismember(string(candidateTable.XKey), ...
    string(archiveBefore.XKey))));

verifyGreaterThanOrEqual(testCase, summary.SelectedCandidateIndex(1), 1);
verifyLessThanOrEqual(testCase, summary.SelectedCandidateIndex(1), 2);
verifyTrue(testCase, ismember(string(summary.SelectedXKey(1)), ...
    string(candidateTable.XKey)));

verifyFalse(testCase, outputs.optimisation.solverResult.hasValidationResult());
verifyTrue(testCase, outputs.validatedSolverResult.hasValidationResult());

localVerifyOptimisationStateUnchanged(testCase, outputs);
end

function testDeterministicReplay(testCase)
config = localIncumbentValidationConfig();
args = localConfigArgs(config);

outputs1 = run_noisy_quadratic_archive_band_search_validation(args{:});
outputs2 = run_noisy_quadratic_archive_band_search_validation(args{:});

tol = 1e-12;

archive1 = outputs1.optimisation.archiveTable;
archive2 = outputs2.optimisation.archiveTable;
verifyEqual(testCase, archive1.XKey, archive2.XKey);
verifyEqual(testCase, archive1.X, archive2.X);
verifyEqual(testCase, archive1.ObjectiveEstimate, ...
    archive2.ObjectiveEstimate, 'AbsTol', tol);
verifyEqual(testCase, archive1.ObjectiveHalfWidth, ...
    archive2.ObjectiveHalfWidth, 'AbsTol', tol);

trace1 = outputs1.optimisation.traceTable;
trace2 = outputs2.optimisation.traceTable;
verifyEqual(testCase, trace1.XKey, trace2.XKey);
verifyEqual(testCase, trace1.ObjectiveEstimate, ...
    trace2.ObjectiveEstimate, 'AbsTol', tol);
verifyEqual(testCase, trace1.ObjectiveHalfWidth, ...
    trace2.ObjectiveHalfWidth, 'AbsTol', tol);

incumbent1 = outputs1.optimisation.incumbentTable;
incumbent2 = outputs2.optimisation.incumbentTable;
verifyEqual(testCase, incumbent1.XKey, incumbent2.XKey);
verifyEqual(testCase, incumbent1.ObjectiveEstimate, ...
    incumbent2.ObjectiveEstimate, 'AbsTol', tol);
verifyEqual(testCase, incumbent1.ObjectiveHalfWidth, ...
    incumbent2.ObjectiveHalfWidth, 'AbsTol', tol);

result1 = outputs1.optimisation.resultTable;
result2 = outputs2.optimisation.resultTable;
verifyEqual(testCase, result1.NumReplications(1), ...
    result2.NumReplications(1));
verifyEqual(testCase, result1.NumCandidateEvaluations(1), ...
    result2.NumCandidateEvaluations(1));

candidate1 = outputs1.validationCandidateTable;
candidate2 = outputs2.validationCandidateTable;
verifyEqual(testCase, candidate1.XKey, candidate2.XKey);
verifyEqual(testCase, candidate1.ObjectiveEstimate, ...
    candidate2.ObjectiveEstimate, 'AbsTol', tol);
verifyEqual(testCase, candidate1.ObjectiveHalfWidth, ...
    candidate2.ObjectiveHalfWidth, 'AbsTol', tol);

summary1 = outputs1.validationSummaryTable;
summary2 = outputs2.validationSummaryTable;
verifyEqual(testCase, summary1.NumCandidatesValidated, ...
    summary2.NumCandidatesValidated);
verifyEqual(testCase, summary1.TotalValidationReplications, ...
    summary2.TotalValidationReplications);
verifyEqual(testCase, summary1.SelectedCandidateIndex, ...
    summary2.SelectedCandidateIndex);
verifyEqual(testCase, summary1.SelectedXKey, summary2.SelectedXKey);
verifyEqual(testCase, summary1.SelectedObjectiveEstimate, ...
    summary2.SelectedObjectiveEstimate, 'AbsTol', tol);
verifyEqual(testCase, summary1.SelectedObjectiveHalfWidth, ...
    summary2.SelectedObjectiveHalfWidth, 'AbsTol', tol);
end

function config = localIncumbentValidationConfig()
config = localBaseConfig();
config.OptimisationGlobalSeed = 404;
config.ValidationGlobalSeed = 505;
config.CandidateSeed = 303;
config.CandidateSource = "incumbent";
config.ShortlistSize = 1;
config.NumValidationReplications = 7;
config.MaxValidationReplications = 7;
end

function config = localArchiveTopKValidationConfig()
config = localBaseConfig();
config.OptimisationGlobalSeed = 414;
config.ValidationGlobalSeed = 515;
config.CandidateSeed = 313;
config.CandidateSource = "archive-top-k";
config.ShortlistSize = 2;
config.NumValidationReplications = 5;
config.MaxValidationReplications = 10;
end

function config = localBaseConfig()
config = struct();
config.OptimisationGlobalSeed = 404;
config.ValidationGlobalSeed = 505;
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
config.CandidateSource = "incumbent";
config.ShortlistSize = 1;
config.NumValidationReplications = 7;
config.MaxValidationReplications = 7;
end

function args = localConfigArgs(config)
args = { ...
    'OptimisationGlobalSeed', config.OptimisationGlobalSeed, ...
    'ValidationGlobalSeed', config.ValidationGlobalSeed, ...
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
    'MinimumLipschitz', config.MinimumLipschitz, ...
    'CandidateSource', config.CandidateSource, ...
    'ShortlistSize', config.ShortlistSize, ...
    'NumValidationReplications', config.NumValidationReplications, ...
    'MaxValidationReplications', config.MaxValidationReplications};
end

function fields = localExpectedOutputFields()
fields = { ...
    'optimisation'; ...
    'validationProblem'; ...
    'validationProtocol'; ...
    'validationResult'; ...
    'validatedSolverResult'; ...
    'validationProtocolTable'; ...
    'validationSummaryTable'; ...
    'validationCandidateTable'; ...
    'validatedSolverResultTable'};
end

function localVerifyOptimisationStateUnchanged(testCase, outputs)
archiveBefore = outputs.optimisation.archiveTable;
batchesBefore = outputs.optimisation.batchesTable;
traceBefore = outputs.optimisation.traceTable;
resultBefore = outputs.optimisation.resultTable;

archiveAfter = outputs.optimisation.solverResult.archiveTable();
batchesAfter = outputs.optimisation.solverResult.batchesTable();
traceAfter = outputs.optimisation.solverResult.traceTable();
resultAfter = outputs.optimisation.solverResult.toTable();

verifyEqual(testCase, archiveAfter, archiveBefore);
verifyEqual(testCase, batchesAfter, batchesBefore);
verifyEqual(testCase, traceAfter, traceBefore);
verifyEqual(testCase, resultAfter.NumReplications(1), ...
    resultBefore.NumReplications(1));
verifyEqual(testCase, resultAfter.NumCandidateEvaluations(1), ...
    resultBefore.NumCandidateEvaluations(1));
verifyEqual(testCase, height(archiveAfter), height(archiveBefore));
verifyEqual(testCase, height(batchesAfter), height(batchesBefore));
verifyEqual(testCase, height(traceAfter), height(traceBefore));
end

function localVerifyRunnerSourceScope(testCase)
source = localRunnerExecutableSource();

forbidden = [
    "noisyQuadraticSimulator"
    "createEvaluationOracle"
    "sbso.core.EvaluationOracle"
    "EvaluationArchive"
    "archive.update"
    "RandomSearch"
    "run_noisy_quadratic_random_search"
    "CRNManager"
    "IntegerBoxSpace"
    "ConstraintMap"
    "FeasibilityAudit"
    "writetable"
    "save("
    "export"
    "parfor"
    "parallel"
];

for k = 1:numel(forbidden)
    verifyFalse(testCase, contains(source, forbidden(k)), ...
        "Forbidden executable runner reference: " + forbidden(k));
end
end

function localVerifyRunnerHelpText(testCase)
source = fileread(localRunnerPath());
source = regexprep(source, '%', ' ');
source = regexprep(source, '\s+', ' ');

requiredText = [
    "ArchiveBandSearch optimisation occurs first"
    "is used as the archive-guided heuristic baseline"
    "Validation is a separate post-optimisation re-evaluation"
    "optimisation-time estimates are search information and are not validation-time estimates"
    "CandidateSource may be ""incumbent"" or ""archive-top-k"""
    "optimisation-time archive information screens the shortlist"
    "validation-time estimates determine the reported candidate within the validated shortlist according to ValidationProtocol"
    "Validation does not modify or continue ArchiveBandSearch"
    "No RandomSearch comparison is performed"
    "makes no convergence, global-optimality, or superiority claim"
    "does not remove all selection effects associated with optimisation-time shortlist screening"
];

for k = 1:numel(requiredText)
    verifyTrue(testCase, contains(source, requiredText(k)), ...
        "Missing runner help-text statement: " + requiredText(k));
end
end

function localVerifySummaryColumns(testCase, T)
expectedColumns = { ...
    'ProtocolName', ...
    'ProtocolId', ...
    'ProblemName', ...
    'ProblemId', ...
    'ObjectiveSense', ...
    'Status', ...
    'Reason', ...
    'NumCandidatesValidated', ...
    'NumValidationReplicationsPerCandidate', ...
    'TotalValidationReplications', ...
    'SelectedCandidateIndex', ...
    'SelectedXKey', ...
    'SelectedObjectiveEstimate', ...
    'SelectedObjectiveHalfWidth', ...
    'SelectedIsFeasible', ...
    'SelectedMaxViolation', ...
    'CreatedAt', ...
    'UpdatedAt'};

verifyTrue(testCase, all(ismember(expectedColumns, T.Properties.VariableNames)));
end

function localVerifyCandidateColumns(testCase, T)
expectedColumns = { ...
    'CandidateIndex', ...
    'ValidationReplications', ...
    'ValidationPhase', ...
    'XKey', ...
    'ObjectiveEstimate', ...
    'ObjectiveHalfWidth', ...
    'IsFeasible', ...
    'MaxViolation'};

verifyTrue(testCase, all(ismember(expectedColumns, T.Properties.VariableNames)));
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
    'run_noisy_quadratic_archive_band_search_validation.m');
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
integrationDir = fileparts(thisFile);
testsDir = fileparts(integrationDir);
repoRoot = fileparts(testsDir);
end
