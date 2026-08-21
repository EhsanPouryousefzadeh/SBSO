function tests = testNoisyQuadraticRandomSearchSmoke
%TESTNOISYQUADRATICRANDOMSEARCHSMOKE RandomSearch integration smoke tests.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
addTeardown(testCase, @() path(originalPath));
addpath(fullfile(repoRoot, 'scripts'));
setupPath();
addpath(fullfile(repoRoot, 'examples', 'noisyQuadratic'));
end

function testFactoryReturnsFrozenUnconstrainedProblem(testCase)
problem = makeNoisyQuadraticProblem( ...
    'GlobalSeed', 202, ...
    'ConfidenceLevel', 0.95);

verifyClass(testCase, problem, 'sbso.core.Problem');
verifyEqual(testCase, string(problem.Name), "noisyQuadratic");
verifyEqual(testCase, string(problem.ProblemId), "noisyQuadratic_v1");
verifyEqual(testCase, string(problem.ObjectiveSense), "minimize");
verifyFalse(testCase, problem.hasConstraints());

space = problem.DecisionSpace;
verifyClass(testCase, space, 'sbso.space.BoxSpace');
verifyEqual(testCase, space.Dimension, 2);
verifyEqual(testCase, space.LowerBound, [-5 -5], 'AbsTol', 0);
verifyEqual(testCase, space.UpperBound, [5 5], 'AbsTol', 0);
end

function testRandomSearchSmokeStructure(testCase)
args = localSmokeArgs();
outputs = run_noisy_quadratic_random_search(args{:});

verifyTrue(testCase, isstruct(outputs));
verifyTrue(testCase, isscalar(outputs));
verifyClass(testCase, outputs.problem, 'sbso.core.Problem');
verifyClass(testCase, outputs.solver, 'sbso.algorithms.RandomSearch');
verifyClass(testCase, outputs.solverResult, 'sbso.core.SolverResult');

resultTable = outputs.resultTable;
archiveTable = outputs.archiveTable;
batchesTable = outputs.batchesTable;
traceTable = outputs.traceTable;
incumbentTable = outputs.incumbentTable;

verifyEqual(testCase, height(resultTable), 1);
verifyGreaterThan(testCase, resultTable.NumReplications(1), 0);
verifyLessThanOrEqual(testCase, resultTable.NumReplications(1), 12);
verifyGreaterThan(testCase, resultTable.NumCandidateEvaluations(1), 0);
verifyLessThanOrEqual(testCase, ...
    resultTable.NumCandidateEvaluations(1), 4);

verifyGreaterThan(testCase, height(archiveTable), 0);
verifyGreaterThan(testCase, height(batchesTable), 0);
verifyGreaterThan(testCase, height(traceTable), 0);
verifyGreaterThan(testCase, height(incumbentTable), 0);
verifyEqual(testCase, height(traceTable), resultTable.NumIterations(1));

verifyTrue(testCase, resultTable.HasArchive(1));
verifyTrue(testCase, resultTable.HasIncumbent(1));
verifyFalse(testCase, resultTable.HasValidationResult(1));

verifyArchivedDecisionsInsideSpace(testCase, outputs);
end

function testRandomSearchSmokeReproducibility(testCase)
args = localSmokeArgs();

outputs1 = run_noisy_quadratic_random_search(args{:});
outputs2 = run_noisy_quadratic_random_search(args{:});

verifyEqual(testCase, outputs1.archiveTable.XKey, ...
    outputs2.archiveTable.XKey);
verifyEqual(testCase, outputs1.archiveTable.X, ...
    outputs2.archiveTable.X);
verifyEqual(testCase, outputs1.archiveTable.ObjectiveEstimate, ...
    outputs2.archiveTable.ObjectiveEstimate, 'AbsTol', 1e-12);

verifyEqual(testCase, outputs1.traceTable.XKey, ...
    outputs2.traceTable.XKey);
verifyEqual(testCase, outputs1.traceTable.ObjectiveEstimate, ...
    outputs2.traceTable.ObjectiveEstimate, 'AbsTol', 1e-12);

verifyEqual(testCase, ...
    outputs1.resultTable.NumCandidateEvaluations(1), ...
    outputs2.resultTable.NumCandidateEvaluations(1));
verifyEqual(testCase, outputs1.resultTable.NumReplications(1), ...
    outputs2.resultTable.NumReplications(1));
verifyEqual(testCase, outputs1.resultTable.NumIterations(1), ...
    outputs2.resultTable.NumIterations(1));

verifyEqual(testCase, outputs1.incumbentTable.XKey, ...
    outputs2.incumbentTable.XKey);
verifyEqual(testCase, outputs1.incumbentTable.ObjectiveEstimate, ...
    outputs2.incumbentTable.ObjectiveEstimate, 'AbsTol', 1e-12);
end

function verifyArchivedDecisionsInsideSpace(testCase, outputs)
records = outputs.solverResult.Archive.records();

for k = 1:numel(records)
    verifyTrue(testCase, outputs.problem.contains(records{k}.X));
end
end

function args = localSmokeArgs()
args = { ...
    'GlobalSeed', 202, ...
    'ConfidenceLevel', 0.95, ...
    'NumCandidates', 4, ...
    'NumReplicationsPerCandidate', 3, ...
    'CandidateSeed', 101, ...
    'Verbose', false};
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
integrationDir = fileparts(thisFile);
testsDir = fileparts(integrationDir);
repoRoot = fileparts(testsDir);
end
