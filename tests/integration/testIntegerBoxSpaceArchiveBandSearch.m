function tests = testIntegerBoxSpaceArchiveBandSearch
%TESTINTEGERBOXSPACEARCHIVEBANDSEARCH Integer-space ABS integration tests.

tests = functiontests(localfunctions);
end

function testBasicIntegerRunProducesValidArchive(testCase)
space = sbso.space.IntegerBoxSpace([-2 7 -1], [2 7 2]);
problem = makeUnconstrainedProblem( ...
    space, @basicIntegerOutput, 1201, 'integerABSBasicProblem');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', 6, ...
    'NumInitialCandidates', 2, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidatePoolSize', 3, ...
    'AllowReevaluation', true, ...
    'CandidateSeed', 101);

result = solver.solve(problem);
trace = result.traceTable();

testCase.verifyClass(result, 'sbso.core.SolverResult');
testCase.verifyEqual(string(result.TerminationStatus), "completed");
testCase.verifyEqual(result.NumIterations, 6);
testCase.verifyEqual(result.NumCandidateEvaluations, 6);
testCase.verifyEqual(result.NumReplications, 12);
testCase.verifyEqual(result.Archive.totalReplications(), 12);
testCase.verifyEqual(height(trace), 6);
testCase.verifyTrue(all(isfinite(trace.ObjectiveEstimate)));
testCase.verifyTrue(all(isfinite(trace.MaxViolation)));

verifyIntegerArchive(testCase, result.Archive, space);
end

function testGlobalSamplingMatchesIntegerBoxSpaceStream(testCase)
numCandidates = 20;
seed = 2202;
space = sbso.space.IntegerBoxSpace(0, 4);
problem = makeUnconstrainedProblem( ...
    space, @scalarQuadraticOutput, 1202, 'integerABSGlobalProblem');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', numCandidates, ...
    'NumInitialCandidates', numCandidates, ...
    'NumReplicationsPerCandidate', 1, ...
    'AllowReevaluation', true, ...
    'CandidateSeed', seed);

result = solver.solve(problem);
actualKeys = string(result.traceTable().XKey);

expectedStream = RandStream('mt19937ar', 'Seed', seed);
expected = zeros(numCandidates, 1);
for i = 1:numCandidates
    expected(i, :) = space.sample(1, expectedStream);
end
expectedKeys = arrayfun( ...
    @(i) string(space.key(expected(i, :))), ...
    (1:numCandidates).');

continuousStream = RandStream('mt19937ar', 'Seed', seed);
continuousProjected = zeros(numCandidates, 1);
for i = 1:numCandidates
    continuousCandidate = space.LowerBound + ...
        rand(continuousStream, size(space.LowerBound)) .* space.Range;
    continuousProjected(i, :) = space.project(continuousCandidate);
end
continuousKeys = arrayfun( ...
    @(i) string(space.key(continuousProjected(i, :))), ...
    (1:numCandidates).');

testCase.verifyEqual(actualKeys, expectedKeys);
testCase.verifyNotEqual(actualKeys, continuousKeys);
end

function testLocalCandidateUsesExactIntersectedIntegerBand(testCase)
space = sbso.space.IntegerBoxSpace(0, 10);
seed = 1;
bandFraction = 0.2;
problem = makeUnconstrainedProblem( ...
    space, @linearOutput, 1203, 'integerABSLocalProblem');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', 2, ...
    'NumInitialCandidates', 1, ...
    'NumReplicationsPerCandidate', 1, ...
    'CandidatePoolSize', 1, ...
    'LocalCandidateProbability', 1, ...
    'InitialBandFraction', bandFraction, ...
    'FinalBandFraction', bandFraction, ...
    'AllowReevaluation', false, ...
    'CandidateSeed', seed);

result = solver.solve(problem);
trace = result.traceTable();

expectedStream = RandStream('mt19937ar', 'Seed', seed);
center = space.sample(1, expectedStream);
rand(expectedStream);
randi(expectedStream, 1);
bandWidth = bandFraction .* space.Range;
localLower = max(space.LowerBound, ceil(center - bandWidth));
localUpper = min(space.UpperBound, floor(center + bandWidth));
localSpace = sbso.space.IntegerBoxSpace(localLower, localUpper);
localCandidate = localSpace.sample(1, expectedStream);

testCase.verifyEqual(center, 4);
testCase.verifyEqual(localLower, 2);
testCase.verifyEqual(localUpper, 6);
testCase.verifyEqual(localCandidate, 3);
testCase.verifyEqual(string(trace.XKey), [ ...
    string(space.key(center)); ...
    string(space.key(localCandidate))]);
testCase.verifyEqual(trace.ObjectiveEstimate, [4; 3], 'AbsTol', 0);
testCase.verifyTrue(localSpace.contains(localCandidate));
end

function testSingletonCoordinateGuidedSearchRemainsFinite(testCase)
space = sbso.space.IntegerBoxSpace([0 7], [2 7]);
problem = makeUnconstrainedProblem( ...
    space, @scalarQuadraticOutput, 1204, 'integerABSSingletonCoordinate');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', 3, ...
    'NumInitialCandidates', 2, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidatePoolSize', 1, ...
    'AllowReevaluation', true, ...
    'CandidateSeed', 1);

result = solver.solve(problem);
records = result.Archive.records();

testCase.verifyEqual(string(result.TerminationStatus), "completed");
testCase.verifyTrue(all(isfinite(result.traceTable().ObjectiveEstimate)));
for i = 1:numel(records)
    testCase.verifyEqual(records{i}.X(2), 7);
end
verifyIntegerArchive(testCase, result.Archive, space);
end

function testLargeDuplicateToleranceDoesNotMergeIntegerPoints(testCase)
space = sbso.space.IntegerBoxSpace(0, 2);
problem = makeUnconstrainedProblem( ...
    space, @linearOutput, 1205, 'integerABSDuplicateIdentity');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', 3, ...
    'NumInitialCandidates', 3, ...
    'NumReplicationsPerCandidate', 1, ...
    'AllowReevaluation', false, ...
    'DuplicateTolerance', 10, ...
    'MaxCandidateGenerationAttempts', 10, ...
    'CandidateSeed', 1);

result = solver.solve(problem);

testCase.verifyEqual(string(result.TerminationStatus), "completed");
testCase.verifyEqual(result.Archive.numRecords(), 3);
testCase.verifyEqual(string(result.traceTable().XKey), [ ...
    string(space.key(1)); ...
    string(space.key(2)); ...
    string(space.key(0))]);
end

function testExactIdentityNearFlintmax(testCase)
F = flintmax;
space = sbso.space.IntegerBoxSpace(F - 2, F);
problem = makeUnconstrainedProblem( ...
    space, @extremeIntegerOutput, 1206, 'integerABSExtremeIdentity');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', 3, ...
    'NumInitialCandidates', 3, ...
    'NumReplicationsPerCandidate', 1, ...
    'AllowReevaluation', false, ...
    'DuplicateTolerance', 0, ...
    'MaxCandidateGenerationAttempts', 10, ...
    'CandidateSeed', 1);

result = solver.solve(problem);

testCase.verifyEqual(string(result.TerminationStatus), "completed");
testCase.verifyEqual(result.Archive.numRecords(), 3);
testCase.verifyEqual(string(result.traceTable().XKey), [ ...
    string(space.key(F - 1)); ...
    string(space.key(F)); ...
    string(space.key(F - 2))]);
end

function testSingletonLatticeTerminatesBoundedly(testCase)
space = sbso.space.IntegerBoxSpace([2 -1], [2 -1]);
problem = makeUnconstrainedProblem( ...
    space, @scalarQuadraticOutput, 1207, 'integerABSSingletonLattice');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', 3, ...
    'NumInitialCandidates', 1, ...
    'NumReplicationsPerCandidate', 2, ...
    'AllowReevaluation', false, ...
    'MaxCandidateGenerationAttempts', 5, ...
    'CandidateSeed', 5505);

result = solver.solve(problem);

testCase.verifyEqual(string(result.TerminationStatus), ...
    "no-eligible-candidate");
testCase.verifyEqual(result.NumIterations, 1);
testCase.verifyEqual(result.NumCandidateEvaluations, 1);
testCase.verifyEqual(result.NumReplications, 2);
testCase.verifyEqual(result.Archive.numRecords(), 1);
end

function testTwoPointLatticeTerminatesAfterBothPoints(testCase)
space = sbso.space.IntegerBoxSpace(0, 1);
problem = makeUnconstrainedProblem( ...
    space, @linearOutput, 1208, 'integerABSTwoPointLattice');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', 3, ...
    'NumInitialCandidates', 3, ...
    'NumReplicationsPerCandidate', 1, ...
    'AllowReevaluation', false, ...
    'MaxCandidateGenerationAttempts', 5, ...
    'CandidateSeed', 1);

result = solver.solve(problem);

testCase.verifyEqual(string(result.TerminationStatus), ...
    "no-eligible-candidate");
testCase.verifyEqual(result.NumIterations, 2);
testCase.verifyEqual(result.NumCandidateEvaluations, 2);
testCase.verifyEqual(result.NumReplications, 2);
testCase.verifyEqual(result.Archive.numRecords(), 2);
testCase.verifyEqual(string(result.traceTable().XKey), [ ...
    string(space.key(0)); ...
    string(space.key(1))]);
end

function testReevaluationPoolsFullBatches(testCase)
space = sbso.space.IntegerBoxSpace([2 -1], [2 -1]);
problem = makeUnconstrainedProblem( ...
    space, @scalarQuadraticOutput, 1209, 'integerABSReevaluation');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', 3, ...
    'NumInitialCandidates', 1, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidatePoolSize', 1, ...
    'AllowReevaluation', true, ...
    'CandidateSeed', 6606);

result = solver.solve(problem);
records = result.Archive.records();
record = records{1};

testCase.verifyEqual(string(result.TerminationStatus), "completed");
testCase.verifyEqual(result.NumIterations, 3);
testCase.verifyEqual(result.NumCandidateEvaluations, 3);
testCase.verifyEqual(result.NumReplications, 6);
testCase.verifyEqual(result.Archive.numRecords(), 1);
testCase.verifyEqual(record.NumBatches, 3);
testCase.verifyEqual(record.TotalReplications, 6);
end

function testReplicationCapUsesExactIntegerIdentity(testCase)
space = sbso.space.IntegerBoxSpace(0, 1);
problem = makeUnconstrainedProblem( ...
    space, @constantOutput, 1210, 'integerABSReplicationCap');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', 4, ...
    'NumInitialCandidates', 2, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidatePoolSize', 2, ...
    'AllowReevaluation', true, ...
    'MaxReplicationsPerPoint', 4, ...
    'DuplicateTolerance', 10, ...
    'CandidateSeed', 1);

result = solver.solve(problem);
records = result.Archive.records();

testCase.verifyEqual(string(result.TerminationStatus), "completed");
testCase.verifyEqual(result.NumIterations, 4);
testCase.verifyEqual(result.NumReplications, 8);
testCase.verifyEqual(result.Archive.numRecords(), 2);
for i = 1:numel(records)
    testCase.verifyEqual(records{i}.NumBatches, 2);
    testCase.verifyEqual(records{i}.TotalReplications, 4);
end
end

function testIntegerBudgetUsesOnlyFullBatches(testCase)
space = sbso.space.IntegerBoxSpace(4, 4);
problem = makeUnconstrainedProblem( ...
    space, @scalarQuadraticOutput, 1211, 'integerABSBudget');
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', 5, ...
    'NumInitialCandidates', 1, ...
    'NumReplicationsPerCandidate', 3, ...
    'MaxOptimisationReplications', 7, ...
    'CandidatePoolSize', 1, ...
    'AllowReevaluation', true, ...
    'CandidateSeed', 1);

result = solver.solve(problem);
records = result.Archive.records();
record = records{1};

testCase.verifyEqual(string(result.TerminationStatus), "budget-exhausted");
testCase.verifyEqual(result.NumIterations, 2);
testCase.verifyEqual(result.NumCandidateEvaluations, 2);
testCase.verifyEqual(result.NumReplications, 6);
testCase.verifyEqual(record.NumBatches, 2);
testCase.verifyEqual(record.TotalReplications, 6);
end

function testConstrainedIntegerWorkflowUsesExistingOraclePath(testCase)
space = sbso.space.IntegerBoxSpace(0, 2);
problem = makeConstrainedProblem( ...
    space, @feasibleIntegerOutput, 1301, 'integerABSConstrained');
solver = constrainedSolver();

result = solver.solve(problem);
records = result.Archive.records();

testCase.verifyEqual(string(result.TerminationStatus), "completed");
testCase.verifyEqual(result.NumIterations, 3);
testCase.verifyEqual(result.NumCandidateEvaluations, 3);
testCase.verifyEqual(result.NumReplications, 6);
testCase.verifyEqual(result.Archive.numRecords(), 3);
testCase.verifyEqual(string(result.traceTable().XKey), [ ...
    string(space.key(1)); ...
    string(space.key(2)); ...
    string(space.key(0))]);

for i = 1:numel(records)
    record = records{i};
    x = record.X(1);
    testCase.verifyEqual(record.constraintEstimates(), x - 1, 'AbsTol', 0);
    testCase.verifyEqual(record.isFeasible(), x <= 1);
    testCase.verifyEqual(record.maxViolation(), max(0, x - 1), 'AbsTol', 0);
    testCase.verifyEqual(string(record.XKey), string(space.key(record.X)));

    for j = 1:record.NumBatches
        batch = record.Batches{j};
        testCase.verifyClass(batch.EvaluationResult, ...
            'sbso.core.EvaluationResult');
        testCase.verifyEqual(batch.NumReplications, 2);
        testCase.verifyFalse(isempty(batch.RNGMetadata));
        testCase.verifyEqual(string(batch.XKey), string(space.key(batch.X)));
    end
end

testCase.verifyTrue(result.IncumbentIsFeasible);
testCase.verifyEqual(result.IncumbentX, 1);
testCase.verifyEqual(result.IncumbentObjectiveEstimate, 0, 'AbsTol', 0);
testCase.verifyEqual(result.IncumbentMaxViolation, 0, 'AbsTol', 0);
end

function testAllInfeasibleReturnsLeastViolatingDiagnostic(testCase)
space = sbso.space.IntegerBoxSpace(0, 2);
problem = makeConstrainedProblem( ...
    space, @infeasibleIntegerOutput, 1302, 'integerABSNoFeasible');
solver = constrainedSolver();

result = solver.solve(problem);
archiveTable = result.archiveTable();

testCase.verifyEqual(string(result.TerminationStatus), ...
    "no-feasible-incumbent");
testCase.verifyEqual(string(result.TerminationReason), ...
    "No feasible archive record was found; the least-violating record is returned as a diagnostic fallback.");
testCase.verifyEqual(result.NumIterations, 3);
testCase.verifyEqual(result.NumCandidateEvaluations, 3);
testCase.verifyEqual(result.NumReplications, 6);
testCase.verifyFalse(any(archiveTable.IsFeasible));
testCase.verifyFalse(result.IncumbentIsFeasible);
testCase.verifyEqual(result.IncumbentX, 0);
testCase.verifyEqual(result.IncumbentMaxViolation, 1, 'AbsTol', 0);
end

function testIntegerRunIsReproducible(testCase)
space1 = sbso.space.IntegerBoxSpace([-2 0], [2 2]);
space2 = sbso.space.IntegerBoxSpace([-2 0], [2 2]);
problem1 = makeUnconstrainedProblem( ...
    space1, @scalarQuadraticOutput, 1401, 'integerABSReplay');
problem2 = makeUnconstrainedProblem( ...
    space2, @scalarQuadraticOutput, 1401, 'integerABSReplay');
options = { ...
    'NumCandidates', 8, ...
    'NumInitialCandidates', 3, ...
    'NumReplicationsPerCandidate', 2, ...
    'CandidatePoolSize', 3, ...
    'AllowReevaluation', true, ...
    'CandidateSeed', 31415};

result1 = sbso.algorithms.ArchiveBandSearch(options{:}).solve(problem1);
result2 = sbso.algorithms.ArchiveBandSearch(options{:}).solve(problem2);
trace1 = result1.traceTable();
trace2 = result2.traceTable();
archive1 = result1.archiveTable();
archive2 = result2.archiveTable();

testCase.verifyEqual(trace1.XKey, trace2.XKey);
testCase.verifyEqual(trace1.ObjectiveEstimate, trace2.ObjectiveEstimate, ...
    'AbsTol', 0);
testCase.verifyEqual(trace1.IsFeasible, trace2.IsFeasible);
testCase.verifyEqual(trace1.MaxViolation, trace2.MaxViolation, 'AbsTol', 0);
testCase.verifyEqual(archive1.XKey, archive2.XKey);
testCase.verifyEqual( ...
    archive1.TotalReplications, archive2.TotalReplications);
end

function testSourceRetainsOracleOnlyEvaluationPath(testCase)
integrationDirectory = fileparts(mfilename('fullpath'));
repoRoot = fileparts(fileparts(integrationDirectory));
sourcePath = fullfile(repoRoot, 'src', '+sbso', '+algorithms', ...
    'ArchiveBandSearch.m');
source = fileread(sourcePath);

testCase.verifyTrue(contains(source, 'problem.createEvaluationOracle'));
testCase.verifyTrue(contains(source, 'oracle.evaluate'));
testCase.verifyFalse(contains(source, 'Simulator.simulate'));
testCase.verifyFalse(contains(source, 'problem.Simulator.simulate'));
end

function solver = constrainedSolver()
solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', 3, ...
    'NumInitialCandidates', 3, ...
    'NumReplicationsPerCandidate', 2, ...
    'AllowReevaluation', false, ...
    'CandidateSeed', 1, ...
    'IncumbentRule', 'feasible-min-objective');
end

function problem = makeUnconstrainedProblem( ...
        space, simulatorFunction, rngSeed, problemName)

simulator = sbso.simulation.FunctionSimulator( ...
    simulatorFunction, 'Name', problemName + "Simulator");
problem = sbso.core.Problem( ...
    'Name', problemName, ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(out, x, ctx) out.objective, ...
    'ObjectiveSense', 'minimize', ...
    'Estimator', sbso.estimation.MeanEstimator(), ...
    'RNGManager', sbso.rng.RNGManager(rngSeed));
end

function problem = makeConstrainedProblem( ...
        space, simulatorFunction, rngSeed, problemName)

simulator = sbso.simulation.FunctionSimulator( ...
    simulatorFunction, 'Name', problemName + "Simulator");
audit = sbso.constraints.FeasibilityAudit( ...
    'Rule', 'point-estimate', ...
    'Tolerance', 0, ...
    'ConstraintNames', "integerConstraint");
problem = sbso.core.Problem( ...
    'Name', problemName, ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(out, x, ctx) out.objective, ...
    'ConstraintMap', @(out, x, ctx) out.constraint, ...
    'ObjectiveSense', 'minimize', ...
    'Estimator', sbso.estimation.MeanEstimator(), ...
    'RNGManager', sbso.rng.RNGManager(rngSeed), ...
    'FeasibilityAudit', audit);
end

function verifyIntegerArchive(testCase, archive, space)
records = archive.records();
for i = 1:numel(records)
    record = records{i};
    testCase.verifyEqual(record.X, round(record.X));
    testCase.verifyTrue(space.contains(record.X));
    testCase.verifyEqual(string(record.XKey), string(space.key(record.X)));
    testCase.verifyTrue(startsWith( ...
        string(record.XKey), "IntegerBoxSpace:"));

    for j = 1:record.NumBatches
        batch = record.Batches{j};
        testCase.verifyEqual(batch.X, round(batch.X));
        testCase.verifyTrue(space.contains(batch.X));
        testCase.verifyEqual(string(batch.XKey), string(space.key(batch.X)));
    end
end
end

function output = basicIntegerOutput(x, context)
requireReplicationContext(context);
output = struct('objective', ...
    sum((x - [1 7 0]).^2) + 0 * context.ReplicationIndex);
end

function output = scalarQuadraticOutput(x, context)
requireReplicationContext(context);
output = struct('objective', sum(x.^2) + 0 * context.ReplicationIndex);
end

function output = linearOutput(x, context)
requireReplicationContext(context);
output = struct('objective', x(1) + 0 * context.ReplicationIndex);
end

function output = constantOutput(~, context)
requireReplicationContext(context);
output = struct('objective', 0 * context.ReplicationIndex);
end

function output = extremeIntegerOutput(x, context)
requireReplicationContext(context);
output = struct('objective', ...
    x(1) - (flintmax - 2) + 0 * context.ReplicationIndex);
end

function output = feasibleIntegerOutput(x, context)
requireReplicationContext(context);
output = struct( ...
    'objective', (x(1) - 1).^2 + 0 * context.ReplicationIndex, ...
    'constraint', x(1) - 1);
end

function output = infeasibleIntegerOutput(x, context)
requireReplicationContext(context);
output = struct( ...
    'objective', (x(1) - 2).^2 + 0 * context.ReplicationIndex, ...
    'constraint', x(1) + 1);
end

function requireReplicationContext(context)
if ~isa(context, 'sbso.rng.ReplicationContext')
    error('SBSO:Test:MissingReplicationContext', ...
        'The simulator must be invoked with an oracle replication context.');
end
end
