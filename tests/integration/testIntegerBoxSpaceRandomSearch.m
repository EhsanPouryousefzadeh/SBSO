function tests = testIntegerBoxSpaceRandomSearch
%TESTINTEGERBOXSPACERANDOMSEARCH Integer-space RandomSearch integration.

tests = functiontests(localfunctions);
end

function testIntegerProblemRunsThroughOracleArchiveAndBudget(testCase)
[problem, space] = makeIntegerProblem();
solver = makeSolver();

testCase.verifyClass(problem.DecisionSpace, ...
    'sbso.space.IntegerBoxSpace');

result = solver.solve(problem);
trace = result.traceTable();
records = result.Archive.records();

testCase.verifyEqual(string(result.TerminationStatus), "completed");
testCase.verifyEqual(result.NumIterations, 8);
testCase.verifyEqual(result.NumCandidateEvaluations, 8);
testCase.verifyEqual(result.NumReplications, 24);
testCase.verifyEqual(result.Archive.totalReplications(), 24);
testCase.verifyEqual(height(trace), 8);

numBatches = 0;
for i = 1:numel(records)
    record = records{i};
    testCase.verifyEqual(char(record.XKey), space.key(record.X));
    testCase.verifyTrue(startsWith( ...
        string(record.XKey), "IntegerBoxSpace:"));
    numBatches = numBatches + record.NumBatches;

    for j = 1:record.NumBatches
        batch = record.Batches{j};
        testCase.verifyClass(batch.EvaluationResult, ...
            'sbso.core.EvaluationResult');
        testCase.verifyEqual(batch.NumReplications, 3);
        testCase.verifyFalse(isempty(batch.RNGMetadata));
        testCase.verifyEqual(batch.X, round(batch.X));
        testCase.verifyTrue(space.contains(batch.X));
    end
end
testCase.verifyEqual(numBatches, 8);
end

function testSeededIntegerRunIsReproducible(testCase)
[problem1, ~] = makeIntegerProblem();
[problem2, ~] = makeIntegerProblem();
solver1 = makeSolver();
solver2 = makeSolver();

result1 = solver1.solve(problem1);
result2 = solver2.solve(problem2);
trace1 = result1.traceTable();
trace2 = result2.traceTable();
batches1 = result1.Archive.batchesTable();
batches2 = result2.Archive.batchesTable();

testCase.verifyEqual(trace1.XKey, trace2.XKey);
testCase.verifyEqual(batches1.X, batches2.X);
testCase.verifyEqual( ...
    trace1.ObjectiveEstimate, trace2.ObjectiveEstimate, 'AbsTol', 0);
end

function testRandomSearchSourceRetainsOracleOnlyEvaluationPath(testCase)
integrationDirectory = fileparts(mfilename('fullpath'));
repoRoot = fileparts(fileparts(integrationDirectory));
sourcePath = fullfile(repoRoot, 'src', '+sbso', '+algorithms', ...
    'RandomSearch.m');
source = fileread(sourcePath);

testCase.verifyTrue(contains(source, 'problem.createEvaluationOracle'));
testCase.verifyTrue(contains(source, 'oracle.evaluate'));
testCase.verifyTrue(contains(source, 'decisionSpace.sample(1, stream)'));
testCase.verifyFalse(contains(source, 'Simulator.simulate'));
testCase.verifyFalse(contains(source, 'problem.Simulator.simulate'));
end

function testConstrainedIntegerWorkflowIsOracleMediatedAndReproducible( ...
        testCase)

[problem1, space] = makeConstrainedIntegerProblem();
[problem2, ~] = makeConstrainedIntegerProblem();
solver1 = makeConstrainedSolver();
solver2 = makeConstrainedSolver();

result1 = solver1.solve(problem1);
result2 = solver2.solve(problem2);
trace1 = result1.traceTable();
trace2 = result2.traceTable();
records = result1.Archive.records();
archive1 = result1.Archive.toTable();
archive2 = result2.Archive.toTable();

testCase.verifyClass(problem1.DecisionSpace, ...
    'sbso.space.IntegerBoxSpace');
testCase.verifyEqual(string(result1.TerminationStatus), "completed");
testCase.verifyEqual(result1.NumIterations, 10);
testCase.verifyEqual(result1.NumCandidateEvaluations, 10);
testCase.verifyEqual(result1.NumReplications, 20);
testCase.verifyEqual(result1.Archive.totalReplications(), 20);
testCase.verifyTrue(any(trace1.IsFeasible));
testCase.verifyTrue(any(~trace1.IsFeasible));

numBatches = 0;
for i = 1:numel(records)
    record = records{i};
    testCase.verifyEqual(record.X, round(record.X));
    testCase.verifyTrue(space.contains(record.X));
    testCase.verifyClass(record.PooledConstraintResult, ...
        'sbso.estimation.EstimationResult');
    testCase.verifyEqual( ...
        record.constraintEstimates(), record.X(1), 'AbsTol', 1e-12);
    testCase.verifyEqual( ...
        record.isFeasible(), record.X(1) <= 0);

    for j = 1:record.NumBatches
        batch = record.Batches{j};
        testCase.verifyClass(batch.EvaluationResult, ...
            'sbso.core.EvaluationResult');
        testCase.verifyClass(batch.ConstraintResult, ...
            'sbso.estimation.EstimationResult');
        testCase.verifyEqual(batch.NumReplications, 2);
        numBatches = numBatches + 1;
    end
end

testCase.verifyEqual(numBatches, 10);
testCase.verifyTrue(result1.IncumbentIsFeasible);
testCase.verifyEqual(result1.IncumbentMaxViolation, 0, 'AbsTol', 0);
testCase.verifyEqual(result1.IncumbentX, 0);
testCase.verifyEqual( ...
    result1.IncumbentRecord.constraintEstimates(), 0, 'AbsTol', 1e-12);

testCase.verifyEqual(trace1.XKey, trace2.XKey);
testCase.verifyEqual(trace1.IsFeasible, trace2.IsFeasible);
testCase.verifyEqual( ...
    trace1.ObjectiveEstimate, trace2.ObjectiveEstimate, 'AbsTol', 0);
testCase.verifyEqual(archive1.XKey, archive2.XKey);
end

function solver = makeSolver()
solver = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 8, ...
    'NumReplicationsPerCandidate', 3, ...
    'CandidateSeed', 31415);
end

function [problem, space] = makeIntegerProblem()
space = sbso.space.IntegerBoxSpace([-3 2 5], [4 2 8]);
simulator = sbso.simulation.FunctionSimulator( ...
    @integerObjective, 'Name', 'integerRandomSearchSimulator');

problem = sbso.core.Problem( ...
    'Name', 'integerRandomSearchProblem', ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(out, x, ctx) out.objective, ...
    'ObjectiveSense', 'minimize', ...
    'Estimator', sbso.estimation.MeanEstimator(), ...
    'RNGManager', sbso.rng.RNGManager(27182));
end

function solver = makeConstrainedSolver()
solver = sbso.algorithms.RandomSearch( ...
    'NumCandidates', 10, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidateSeed', 24680, ...
    'IncumbentRule', 'feasible-min-objective');
end

function [problem, space] = makeConstrainedIntegerProblem()
space = sbso.space.IntegerBoxSpace(0, 1);
simulator = sbso.simulation.FunctionSimulator( ...
    @constrainedIntegerObjective, ...
    'Name', 'constrainedIntegerRandomSearchSimulator');
audit = sbso.constraints.FeasibilityAudit( ...
    'Rule', 'point-estimate', ...
    'Tolerance', 0, ...
    'ConstraintNames', "integerConstraint");

problem = sbso.core.Problem( ...
    'Name', 'constrainedIntegerRandomSearchProblem', ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(out, x, ctx) out.objective, ...
    'ConstraintMap', @(out, x, ctx) out.constraint, ...
    'ObjectiveSense', 'minimize', ...
    'Estimator', sbso.estimation.MeanEstimator(), ...
    'RNGManager', sbso.rng.RNGManager(13579), ...
    'FeasibilityAudit', audit);
end

function output = integerObjective(x, context)
if ~isa(context, 'sbso.rng.ReplicationContext')
    error('SBSO:Test:MissingReplicationContext', ...
        'The simulator must be invoked with oracle replication context.');
end

output = struct('objective', ...
    sum((x - [1 2 6]).^2) + 0 * context.ReplicationIndex);
end

function output = constrainedIntegerObjective(x, context)
signValue = 1 - 2 * mod(context.ReplicationIndex, 2);
output = struct( ...
    'objective', (x(1) - 1).^2 + 0.1 * signValue, ...
    'constraint', x(1));
end
