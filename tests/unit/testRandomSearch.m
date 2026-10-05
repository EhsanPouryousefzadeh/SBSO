function tests = testRandomSearch
%TESTRANDOMSEARCH Unit tests for sbso.algorithms.RandomSearch.
%
%   These tests verify that RandomSearch:
%   - constructs with valid options,
%   - evaluates candidates only through the Problem/EvaluationOracle stack,
%   - updates archive and trace outputs,
%   - respects configured candidate/replication counts,
%   - returns a SolverResult with a feasible incumbent when available,
%   - is reproducible under a fixed candidate seed,
%   - rejects invalid configuration inputs.
%
%   The tests intentionally use small deterministic toy problems so that
%   failures are attributable to solver logic rather than Monte Carlo noise.

tests = functiontests(localfunctions);
end

function testConstructorDefaults(testCase)
solver = sbso.algorithms.RandomSearch();

testCase.verifyClass(solver, 'sbso.algorithms.RandomSearch');

T = solver.toTable();

testCase.verifyEqual(height(T), 1);
testCase.verifyTrue(any(strcmp(T.Properties.VariableNames, 'Name')));
testCase.verifyTrue(any(strcmp(T.Properties.VariableNames, 'SolverId')));
testCase.verifyTrue(strlength(string(T.Name(1))) > 0);
testCase.verifyTrue(strlength(string(T.SolverId(1))) > 0);
end

function testConstructorNameValueArguments(testCase)
solver = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 7, ...
    'NumReplicationsPerCandidate', 3, ...
    'CandidateSeed', 101, ...
    'IncumbentRule', 'feasible-min-objective', ...
    'Metadata', struct('purpose', 'unit-test'));

testCase.verifyEqual(solver.getOption('NumCandidates'), 7);
testCase.verifyEqual(solver.getOption('NumReplicationsPerCandidate'), 3);
testCase.verifyEqual(solver.getOption('CandidateSeed'), 101);
testCase.verifyEqual(string(solver.getOption('IncumbentRule')), ...
    "feasible-min-objective");
end

function testSolveReturnsSolverResult(testCase)
problem = makeUnconstrainedProblem();

solver = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 5, ...
    'NumReplicationsPerCandidate', 4, ...
    'CandidateSeed', 11);

result = solver.solve(problem);

testCase.verifyClass(result, 'sbso.core.SolverResult');

T = result.toTable();

testCase.verifyEqual(height(T), 1);
testCase.verifyEqual(string(T.SolverName(1)), "RandomSearch");
testCase.verifyEqual(string(T.ProblemName(1)), string(problem.Name));
testCase.verifyEqual(string(T.TerminationStatus(1)), "completed");
testCase.verifyEqual(T.NumIterations(1), 5);
testCase.verifyEqual(T.NumCandidateEvaluations(1), 5);
testCase.verifyEqual(T.NumReplications(1), 20);
testCase.verifyTrue(T.HasArchive(1));
testCase.verifyTrue(T.HasIncumbent(1));
end

function testArchiveAndTraceHaveExpectedSize(testCase)
problem = makeUnconstrainedProblem();

numCandidates = 6;
numReplications = 3;

solver = sbso.algorithms.RandomSearch( ...
    'NumCandidates', numCandidates, ...
    'NumReplicationsPerCandidate', numReplications, ...
    'CandidateSeed', 22);

result = solver.solve(problem);

archiveTable = result.archiveTable();
traceTable = result.traceTable();

testCase.verifyEqual(height(archiveTable), numCandidates);
testCase.verifyEqual(height(traceTable), numCandidates);

testCase.verifyEqual(traceTable.Iteration(:), (1:numCandidates).');
testCase.verifyEqual(traceTable.CandidateEvaluationsUsed(:), ...
    (1:numCandidates).');
testCase.verifyEqual(traceTable.OptimisationReplicationsUsed(:), ...
    (numReplications:numReplications:numCandidates*numReplications).');
end

function testIncumbentMatchesMinimumObjectiveInUnconstrainedProblem(testCase)
problem = makeUnconstrainedProblem();

solver = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 12, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidateSeed', 33, ...
    'IncumbentRule', 'min-objective');

result = solver.solve(problem);

archiveTable = result.archiveTable();
incumbentTable = result.incumbentTable();

testCase.verifyEqual(height(incumbentTable), 1);

archiveObjectives = archiveTable.ObjectiveEstimate;
incumbentObjective = incumbentTable.ObjectiveEstimate(1);

testCase.verifyEqual(incumbentObjective, min(archiveObjectives), ...
    'AbsTol', 1e-12);
end

function testFeasibleIncumbentExcludesInfeasibleRecords(testCase)
problem = makeConstrainedProblem();

solver = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 20, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidateSeed', 44, ...
    'IncumbentRule', 'feasible-min-objective');

result = solver.solve(problem);

archiveTable = result.archiveTable();
incumbentTable = result.incumbentTable();

testCase.verifyTrue(any(archiveTable.IsFeasible), ...
    'The fixed test seed should produce at least one feasible point.');

testCase.verifyEqual(height(incumbentTable), 1);
testCase.verifyTrue(incumbentTable.IsFeasible(1));
testCase.verifyEqual(incumbentTable.MaxViolation(1), 0, 'AbsTol', 1e-12);

feasibleObjectives = archiveTable.ObjectiveEstimate(archiveTable.IsFeasible);
testCase.verifyEqual(incumbentTable.ObjectiveEstimate(1), ...
    min(feasibleObjectives), 'AbsTol', 1e-12);
end

function testDeterministicCandidateSeed(testCase)
problem1 = makeUnconstrainedProblem();
problem2 = makeUnconstrainedProblem();

solver1 = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 8, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidateSeed', 55);

solver2 = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 8, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidateSeed', 55);

result1 = solver1.solve(problem1);
result2 = solver2.solve(problem2);

A1 = result1.archiveTable();
A2 = result2.archiveTable();

testCase.verifyEqual(A1.XKey, A2.XKey);
testCase.verifyEqual(A1.ObjectiveEstimate, A2.ObjectiveEstimate, ...
    'AbsTol', 1e-12);

T1 = result1.traceTable();
T2 = result2.traceTable();

testCase.verifyEqual(T1.XKey, T2.XKey);
testCase.verifyEqual(T1.ObjectiveEstimate, T2.ObjectiveEstimate, ...
    'AbsTol', 1e-12);
end

function testDifferentCandidateSeedsChangeCandidateSequence(testCase)
problem1 = makeUnconstrainedProblem();
problem2 = makeUnconstrainedProblem();

solver1 = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 8, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidateSeed', 101);

solver2 = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 8, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidateSeed', 202);

result1 = solver1.solve(problem1);
result2 = solver2.solve(problem2);

A1 = result1.archiveTable();
A2 = result2.archiveTable();

testCase.verifyFalse(isequal(A1.XKey, A2.XKey), ...
    'Different candidate seeds should usually generate different candidates.');
end

function testSolveRejectsInvalidProblem(testCase)
solver = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 3, ...
    'NumReplicationsPerCandidate', 2);

expectAnyError(testCase, @() solver.solve(struct()));
end

function testInvalidConstructorArgumentsThrow(testCase)
expectAnyError(testCase, @() sbso.algorithms.RandomSearch( ...
    'NumCandidates', 0));

expectAnyError(testCase, @() sbso.algorithms.RandomSearch( ...
    'NumReplicationsPerCandidate', 0));

expectAnyError(testCase, @() sbso.algorithms.RandomSearch( ...
    'CandidateSeed', -1));

expectAnyError(testCase, @() sbso.algorithms.RandomSearch( ...
    'IncumbentRule', 'not-a-rule'));

expectAnyError(testCase, @() sbso.algorithms.RandomSearch( ...
    'Metadata', 123));

expectAnyError(testCase, @() sbso.algorithms.RandomSearch( ...
    'UnknownOption', 1));
end

function testNoFeasibleCandidateProducesControlledTermination(testCase)
problem = makeAlwaysInfeasibleProblem();

solver = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 5, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidateSeed', 66, ...
    'IncumbentRule', 'feasible-min-objective');

result = solver.solve(problem);

T = result.toTable();
archiveTable = result.archiveTable();

testCase.verifyEqual(height(archiveTable), 5);
testCase.verifyFalse(any(archiveTable.IsFeasible));
testCase.verifyTrue(any(strcmp(T.Properties.VariableNames, 'TerminationStatus')));
testCase.verifyTrue(strlength(string(T.TerminationStatus(1))) > 0);
end

function problem = makeUnconstrainedProblem()
space = sbso.space.BoxSpace([-5 -5], [5 5]);

simulator = sbso.simulation.FunctionSimulator( ...
    @(x, ctx) deterministicSimulator(x, ctx), ...
    'Name', 'deterministicUnconstrainedToy');

problem = sbso.core.Problem( ...
    'Name', 'deterministicUnconstrainedToyProblem', ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(out, x, ctx) out.objective, ...
    'Estimator', sbso.estimation.MeanEstimator(), ...
    'RNGManager', sbso.rng.RNGManager(12345), ...
    'Metadata', struct('testProblem', true));
end

function problem = makeConstrainedProblem()
space = sbso.space.BoxSpace([-5 -5], [5 5]);

simulator = sbso.simulation.FunctionSimulator( ...
    @(x, ctx) deterministicSimulator(x, ctx), ...
    'Name', 'deterministicConstrainedToy');

audit = sbso.constraints.FeasibilityAudit( ...
    'Rule', 'point-estimate', ...
    'Tolerance', 0, ...
    'ConstraintNames', "linearConstraint");

problem = sbso.core.Problem( ...
    'Name', 'deterministicConstrainedToyProblem', ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(out, x, ctx) out.objective, ...
    'ConstraintMap', @(out, x, ctx) out.constraint, ...
    'Estimator', sbso.estimation.MeanEstimator(), ...
    'RNGManager', sbso.rng.RNGManager(12345), ...
    'FeasibilityAudit', audit, ...
    'Metadata', struct('testProblem', true));
end

function problem = makeAlwaysInfeasibleProblem()
space = sbso.space.BoxSpace([-5 -5], [5 5]);

simulator = sbso.simulation.FunctionSimulator( ...
    @(x, ctx) alwaysInfeasibleSimulator(x, ctx), ...
    'Name', 'alwaysInfeasibleToy');

audit = sbso.constraints.FeasibilityAudit( ...
    'Rule', 'point-estimate', ...
    'Tolerance', 0, ...
    'ConstraintNames', "alwaysPositiveConstraint");

problem = sbso.core.Problem( ...
    'Name', 'alwaysInfeasibleToyProblem', ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(out, x, ctx) out.objective, ...
    'ConstraintMap', @(out, x, ctx) out.constraint, ...
    'Estimator', sbso.estimation.MeanEstimator(), ...
    'RNGManager', sbso.rng.RNGManager(12345), ...
    'FeasibilityAudit', audit, ...
    'Metadata', struct('testProblem', true));
end

function out = deterministicSimulator(x, ~)
out = struct();
out.objective = sum(x.^2);
out.constraint = x(1) + x(2) - 1;
end

function out = alwaysInfeasibleSimulator(x, ~)
out = struct();
out.objective = sum(x.^2);
out.constraint = 1;
end

function expectAnyError(testCase, functionHandle)
didThrow = false;

try
    functionHandle();
catch
    didThrow = true;
end

testCase.verifyTrue(didThrow, 'Expected an error, but no error was thrown.');
end
