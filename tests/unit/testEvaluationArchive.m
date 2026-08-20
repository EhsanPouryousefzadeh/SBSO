function tests = testEvaluationArchive
%TESTEVALUATIONARCHIVE Unit tests for sbso.archive.EvaluationArchive.
%
%   These tests verify that the archive:
%   - stores new decision points;
%   - pools repeated compatible evaluations at the same decision;
%   - keeps different decision points in separate records;
%   - retrieves records and incumbents correctly;
%   - exports record-level and batch-level tables;
%   - rejects invalid update inputs.

tests = functiontests(localfunctions);
end

% -------------------------------------------------------------------------
% Constructor and empty archive
% -------------------------------------------------------------------------
function testConstructor(testCase)
    space = sbso.space.BoxSpace([-5 -5], [5 5]);

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);

    verifyEqual(testCase, height(archive.toTable()), 0);
    verifyEqual(testCase, height(archive.batchesTable()), 0);
end

function testEmptyArchiveTables(testCase)
    archive = sbso.archive.EvaluationArchive();

    recordTable = archive.toTable();
    batchTable = archive.batchesTable();

    verifyTrue(testCase, istable(recordTable));
    verifyTrue(testCase, istable(batchTable));
    verifyEqual(testCase, height(recordTable), 0);
    verifyEqual(testCase, height(batchTable), 0);
end

% -------------------------------------------------------------------------
% Insert and pooling behaviour
% -------------------------------------------------------------------------
function testUpdateNewRecord(testCase)
    [oracle, space] = makeOracle();

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);
    evalResult = oracle.evaluate([0.2 0.3], 10);

    archive.update(evalResult);

    T = archive.toTable();

    verifyEqual(testCase, height(T), 1);
    verifyEqual(testCase, T.NumBatches(1), 1);
    verifyEqual(testCase, T.TotalReplications(1), 10);
    verifyTrue(testCase, T.IsFeasible(1));
end

function testUpdateSingleReplicationOracleResult(testCase)
    space = sbso.space.BoxSpace([-1 -1], [1 1]);

    simulator = sbso.simulation.FunctionSimulator( ...
        @(x, context) struct('objective', sum(x.^2)), ...
        'Name', 'singletonArchiveSimulator');

    problem = sbso.core.Problem( ...
        'Name', 'singletonArchiveProblem', ...
        'DecisionSpace', space, ...
        'Simulator', simulator, ...
        'ObjectiveMap', @(out, x, context) out.objective, ...
        'Estimator', sbso.estimation.MeanEstimator(), ...
        'RNGManager', sbso.rng.RNGManager( ...
            2468, 'SeedMode', 'evaluation'));

    oracle = problem.createEvaluationOracle();
    evaluationResult = oracle.evaluate([0.25 -0.5], 1);
    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);

    archive.update(evaluationResult);

    recordTable = archive.toTable();
    batchTable = archive.batchesTable();

    verifyEqual(testCase, archive.numRecords(), 1);
    verifyEqual(testCase, archive.numBatches(), 1);
    verifyEqual(testCase, archive.totalReplications(), 1);
    verifyEqual(testCase, height(recordTable), 1);
    verifyEqual(testCase, recordTable.ObjectiveEstimate, 0.3125, ...
        'AbsTol', 1e-12);
    verifyTrue(testCase, isfinite(recordTable.ObjectiveEstimate));
    verifyTrue(testCase, isnan(recordTable.ObjectiveHalfWidth));
    verifyEqual(testCase, height(batchTable), 1);
    verifyEqual(testCase, batchTable.NumReplications, 1);
    verifyEqual(testCase, batchTable.ObjectiveEstimate, 0.3125, ...
        'AbsTol', 1e-12);
    verifyTrue(testCase, isnan(batchTable.ObjectiveHalfWidth));
end

function testUpdateSamePointPoolsCompatibleBatches(testCase)
    [oracle, space] = makeOracle();

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);

    archive.update(oracle.evaluate([0.2 0.3], 10));
    archive.update(oracle.evaluate([0.2 0.3], 10));

    T = archive.toTable();
    BT = archive.batchesTable();

    verifyEqual(testCase, height(T), 1);
    verifyEqual(testCase, T.NumBatches(1), 2);
    verifyEqual(testCase, T.TotalReplications(1), 20);
    verifyEqual(testCase, height(BT), 2);
end

function testExactDuplicateStochasticEvidenceIsRejected(testCase)
    [oracle, space] = makeCompatibilityOracle();
    result = oracle.evaluate([0.2 0.3], 3);
    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);

    archive.update(result);

    verifyError(testCase, @() archive.update(result), ...
        'SBSO:ArchiveRecord:StochasticEvidenceOverlap');
    record = archive.getRecord(result.XKey);
    verifyEqual(testCase, record.NumBatches, 1);
    verifyEqual(testCase, record.TotalReplications, 3);
end

function testPartiallyOverlappingStochasticEvidenceIsRejected(testCase)
    [oracle, space] = makeCompatibilityOracle();
    first = oracle.evaluate([0.2 0.3], 3, ...
        'EvaluationId', 20, ...
        'ScenarioKeys', ["shared" "first-b" "first-c"]);
    second = oracle.evaluate([0.2 0.3], 3, ...
        'EvaluationId', 20, ...
        'ScenarioKeys', ["shared" "second-b" "second-c"]);
    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);

    archive.update(first);

    verifyError(testCase, @() archive.update(second), ...
        'SBSO:ArchiveRecord:StochasticEvidenceOverlap');
    record = archive.getRecord(first.XKey);
    verifyEqual(testCase, record.NumBatches, 1);
    verifyEqual(testCase, record.TotalReplications, 3);
end

function testScenarioModeOverlapAcrossEvaluationsIsRejected(testCase)
    [oracle, space] = makeCompatibilityOracle('SeedMode', 'scenario');
    scenarioKeys = ["scenario-a" "scenario-b" "scenario-c"];
    first = oracle.evaluate([0.2 0.3], 3, ...
        'ScenarioKeys', scenarioKeys);
    second = oracle.evaluate([0.2 0.3], 3, ...
        'ScenarioKeys', scenarioKeys);
    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);

    archive.update(first);

    verifyError(testCase, @() archive.update(second), ...
        'SBSO:ArchiveRecord:StochasticEvidenceOverlap');
end

function testIncompatibleSimulatorIdentityIsRejected(testCase)
    [firstOracle, space] = makeCompatibilityOracle( ...
        'SimulatorName', 'simulator-a');
    secondOracle = makeCompatibilityOracle( ...
        'SimulatorName', 'simulator-b');
    localVerifyCompatibilityMismatch( ...
        testCase, firstOracle, secondOracle, space);
end

function testIncompatibleSimulatorVersionIsRejected(testCase)
    [firstOracle, space] = makeCompatibilityOracle( ...
        'SimulatorVersion', 'v1');
    secondOracle = makeCompatibilityOracle( ...
        'SimulatorVersion', 'v2');
    localVerifyCompatibilityMismatch( ...
        testCase, firstOracle, secondOracle, space);
end

function testIncompatibleMappingIdentityIsRejected(testCase)
    [firstOracle, space] = makeCompatibilityOracle( ...
        'ObjectiveMap', @localCompatibilityObjectiveMapA);
    secondOracle = makeCompatibilityOracle( ...
        'ObjectiveMap', @localCompatibilityObjectiveMapB);
    localVerifyCompatibilityMismatch( ...
        testCase, firstOracle, secondOracle, space);
end

function testIncompatibleEstimatorIdentityIsRejected(testCase)
    [firstOracle, space] = makeCompatibilityOracle( ...
        'EstimatorName', 'estimator-a');
    secondOracle = makeCompatibilityOracle( ...
        'EstimatorName', 'estimator-b');
    localVerifyCompatibilityMismatch( ...
        testCase, firstOracle, secondOracle, space);
end

function testIncompatibleRNGProtocolIsRejected(testCase)
    [firstOracle, space] = makeCompatibilityOracle( ...
        'RNGProtocolId', 'protocol-a');
    secondOracle = makeCompatibilityOracle( ...
        'RNGProtocolId', 'protocol-b');
    localVerifyCompatibilityMismatch( ...
        testCase, firstOracle, secondOracle, space);
end

function testIncompatibleSeedModeIsRejected(testCase)
    [firstOracle, space] = makeCompatibilityOracle( ...
        'SeedMode', 'evaluation');
    secondOracle = makeCompatibilityOracle( ...
        'SeedMode', 'scenario');
    localVerifyCompatibilityMismatch( ...
        testCase, firstOracle, secondOracle, space);
end

function testUpdateDifferentPointsCreatesDifferentRecords(testCase)
    [oracle, space] = makeOracle();

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);

    archive.update(oracle.evaluate([0.2 0.3], 10));
    archive.update(oracle.evaluate([1.0 1.0], 10));

    T = archive.toTable();

    verifyEqual(testCase, height(T), 2);
    verifyEqual(testCase, sum(T.TotalReplications), 20);
end

% -------------------------------------------------------------------------
% Contains and record retrieval
% -------------------------------------------------------------------------
function testContains(testCase)
    [oracle, space] = makeOracle();

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);
    archive.update(oracle.evaluate([0.2 0.3], 10));

    verifyTrue(testCase, archive.contains([0.2 0.3]));
    verifyFalse(testCase, archive.contains([1.0 1.0]));
end

function testGetRecord(testCase)
    [oracle, space] = makeOracle();

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);
    archive.update(oracle.evaluate([0.2 0.3], 10));

    record = archive.getRecord([0.2 0.3]);

    verifyClass(testCase, record, 'sbso.archive.ArchiveRecord');
    verifyEqual(testCase, record.TotalReplications, 10);
    verifyTrue(testCase, record.isFeasible());
end

function testGetRecordMissingPointThrows(testCase)
    [~, space] = makeOracle();

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);

    verifyError(testCase, ...
        @() archive.getRecord([0.2 0.3]), ...
        'SBSO:EvaluationArchive:RecordNotFound');
end

% -------------------------------------------------------------------------
% Incumbent selection
% -------------------------------------------------------------------------
function testGetFeasibleMinObjectiveIncumbent(testCase)
    [oracle, space] = makeOracle();

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);

    archive.update(oracle.evaluate([0.2 0.3], 10));  % feasible
    archive.update(oracle.evaluate([1.0 1.0], 10));  % infeasible

    incumbent = archive.getIncumbent("feasible-min-objective");

    verifyClass(testCase, incumbent, 'sbso.archive.ArchiveRecord');
    verifyTrue(testCase, incumbent.isFeasible());
    verifyEqual(testCase, incumbent.X, [0.2 0.3], 'AbsTol', 1e-12);
end

function testGetIncumbentNoFeasibleRecordThrows(testCase)
    [oracle, space] = makeOracle();

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);

    archive.update(oracle.evaluate([1.0 1.0], 10));
    archive.update(oracle.evaluate([2.0 0.5], 10));

    verifyError(testCase, ...
        @() archive.getIncumbent("feasible-min-objective"), ...
        'SBSO:EvaluationArchive:NoFeasibleIncumbent');
end

function testGetIncumbentEmptyArchiveThrows(testCase)
    archive = sbso.archive.EvaluationArchive();

    verifyError(testCase, ...
        @() archive.getIncumbent("feasible-min-objective"), ...
        'SBSO:EvaluationArchive:EmptyArchive');
end

function testUnknownIncumbentRuleThrows(testCase)
    [oracle, space] = makeOracle();

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);
    archive.update(oracle.evaluate([0.2 0.3], 10));

    verifyError(testCase, ...
        @() archive.getIncumbent("unknown-rule"), ...
        'SBSO:EvaluationArchive:InvalidIncumbentRule');
end

% -------------------------------------------------------------------------
% Export behaviour
% -------------------------------------------------------------------------
function testToTableColumns(testCase)
    [oracle, space] = makeOracle();

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);
    archive.update(oracle.evaluate([0.2 0.3], 10));

    T = archive.toTable();

    requiredColumns = [
        "XKey"
        "X"
        "NumBatches"
        "TotalReplications"
        "ObjectiveEstimate"
        "ObjectiveHalfWidth"
        "IsFeasible"
        "MaxViolation"
        "CompatibilityKey"
        "CreatedAt"
        "UpdatedAt"
    ];

    verifyTrue(testCase, all(ismember(requiredColumns, string(T.Properties.VariableNames))));
end

function testBatchesTableColumns(testCase)
    [oracle, space] = makeOracle();

    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);
    archive.update(oracle.evaluate([0.2 0.3], 10));

    T = archive.batchesTable();

    requiredColumns = [
        "BatchId"
        "EvaluationId"
        "XKey"
        "X"
        "NumReplications"
        "ObjectiveEstimate"
        "ObjectiveHalfWidth"
        "IsFeasible"
        "MaxViolation"
        "CompatibilityKey"
        "Timestamp"
    ];

    verifyTrue(testCase, all(ismember(requiredColumns, string(T.Properties.VariableNames))));
end

% -------------------------------------------------------------------------
% Invalid inputs
% -------------------------------------------------------------------------
function testInvalidDecisionSpaceThrows(testCase)
    verifyError(testCase, ...
        @() sbso.archive.EvaluationArchive('DecisionSpace', struct()), ...
        'SBSO:EvaluationArchive:InvalidDecisionSpace');
end

function testInvalidUpdateInputThrows(testCase)
    archive = sbso.archive.EvaluationArchive();

    verifyError(testCase, ...
        @() archive.update(struct()), ...
        'SBSO:EvaluationArchive:InvalidEvaluationInput');
end

% -------------------------------------------------------------------------
% Local helper
% -------------------------------------------------------------------------
function [oracle, space] = makeOracle()
    space = sbso.space.BoxSpace([-5 -5], [5 5]);

    sim = sbso.simulation.FunctionSimulator(@(x, ctx) struct( ...
        'objective', sum(x.^2) + randn(ctx.Stream), ...
        'constraint', x(1) + x(2) - 1), ...
        'Name', 'toySimulator');

    audit = sbso.constraints.FeasibilityAudit( ...
        'Rule', 'point-estimate', ...
        'Tolerance', 0, ...
        'ConstraintNames', "linearConstraint");

    oracle = sbso.core.EvaluationOracle( ...
        'DecisionSpace', space, ...
        'Simulator', sim, ...
        'ObjectiveMap', @(out, x, ctx) out.objective, ...
        'ConstraintMap', @(out, x, ctx) out.constraint, ...
        'RNGManager', sbso.rng.RNGManager(12345), ...
        'FeasibilityAudit', audit);
end

function [oracle, space] = makeCompatibilityOracle(varargin)
    options = struct( ...
        'SimulatorName', "compatibilitySimulator", ...
        'SimulatorVersion', "v1", ...
        'ObjectiveMap', @localCompatibilityObjectiveMapA, ...
        'EstimatorName', "compatibilityEstimator", ...
        'RNGProtocolId', "compatibility-protocol", ...
        'SeedMode', "evaluation");

    if mod(numel(varargin), 2) ~= 0
        error('testEvaluationArchive:InvalidCompatibilityOptions', ...
            'Compatibility helper options must be name-value pairs.');
    end

    for k = 1:2:numel(varargin)
        name = char(string(varargin{k}));
        if ~isfield(options, name)
            error('testEvaluationArchive:UnknownCompatibilityOption', ...
                'Unknown compatibility helper option: %s.', name);
        end
        options.(name) = varargin{k + 1};
    end

    space = sbso.space.BoxSpace([-5 -5], [5 5]);
    simulator = sbso.simulation.FunctionSimulator( ...
        @localCompatibilitySimulator, ...
        'Name', options.SimulatorName, ...
        'Metadata', struct('version', options.SimulatorVersion));
    estimator = sbso.estimation.MeanEstimator( ...
        'Name', options.EstimatorName);
    rngManager = sbso.rng.RNGManager(12345, ...
        'RNGProtocolId', options.RNGProtocolId, ...
        'SeedMode', options.SeedMode);
    audit = sbso.constraints.FeasibilityAudit( ...
        'Rule', 'point-estimate', ...
        'ConstraintNames', "linearConstraint");

    oracle = sbso.core.EvaluationOracle( ...
        'DecisionSpace', space, ...
        'Simulator', simulator, ...
        'ObjectiveMap', options.ObjectiveMap, ...
        'ConstraintMap', @localCompatibilityConstraintMap, ...
        'Estimator', estimator, ...
        'RNGManager', rngManager, ...
        'FeasibilityAudit', audit);
end

function output = localCompatibilitySimulator(x, context)
    output = struct( ...
        'objective', sum(x.^2) + randn(context.Stream), ...
        'constraint', x(1) + x(2) - 1);
end

function value = localCompatibilityObjectiveMapA(output, x, context) %#ok<INUSD>
    value = output.objective;
end

function value = localCompatibilityObjectiveMapB(output, x, context) %#ok<INUSD>
    value = output.objective + 0;
end

function value = localCompatibilityConstraintMap(output, x, context) %#ok<INUSD>
    value = output.constraint;
end

function localVerifyCompatibilityMismatch( ...
        testCase, firstOracle, secondOracle, space)
    first = firstOracle.evaluate([0.2 0.3], 3);
    second = secondOracle.evaluate([0.2 0.3], 3);
    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);
    archive.update(first);

    verifyError(testCase, @() archive.update(second), ...
        'SBSO:ArchiveRecord:CompatibilityMismatch');
end
