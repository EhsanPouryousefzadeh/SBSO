function tests = testArchiveRecord
%TESTARCHIVERECORD Unit tests for sbso.archive.ArchiveRecord.

tests = functiontests(localfunctions);

end

function testConstructor(testCase)

batch = localCreateBatch( ...
    [1; 2; 3; 4], ...
    [-0.4; -0.3; -0.2; -0.1], ...
    'BatchId', "batch_001", ...
    'EvaluationId', 1);

record = sbso.archive.ArchiveRecord(batch);

verifyEqual(testCase, string(record.XKey), string(batch.XKey));
verifyEqual(testCase, record.NumBatches, 1);
verifyEqual(testCase, record.TotalReplications, 4);
verifyEqual(testCase, record.objectiveEstimate(), 2.5, 'AbsTol', 1e-12);
verifyEqual(testCase, record.constraintEstimates(), -0.25, 'AbsTol', 1e-12);
verifyTrue(testCase, record.isFeasible());
verifyEqual(testCase, record.maxViolation(), 0, 'AbsTol', 1e-12);

end

function testAddCompatibleBatchPoolsObjectiveAndConstraint(testCase)

batch1 = localCreateBatch( ...
    [1; 2; 3], ...
    [-0.30; -0.20; -0.10], ...
    'BatchId', "batch_001", ...
    'EvaluationId', 1);

batch2 = localCreateBatch( ...
    [4; 5], ...
    [-0.50; -0.40], ...
    'BatchId', "batch_002", ...
    'EvaluationId', 2);

record = sbso.archive.ArchiveRecord(batch1);
record = record.addBatch(batch2);

expectedObjective = mean([1; 2; 3; 4; 5]);
expectedConstraint = mean([-0.30; -0.20; -0.10; -0.50; -0.40]);

verifyEqual(testCase, record.NumBatches, 2);
verifyEqual(testCase, record.TotalReplications, 5);
verifyEqual(testCase, record.objectiveEstimate(), expectedObjective, 'AbsTol', 1e-12);
verifyEqual(testCase, record.constraintEstimates(), expectedConstraint, 'AbsTol', 1e-12);
verifyTrue(testCase, record.isFeasible());
verifyEqual(testCase, record.maxViolation(), 0, 'AbsTol', 1e-12);

end

function testAddCompatibleBatchPoolsVariance(testCase)

batch1 = localCreateBatch( ...
    [1; 2; 3], ...
    [-1; -1; -1], ...
    'BatchId', "batch_001", ...
    'EvaluationId', 1);

batch2 = localCreateBatch( ...
    [4; 5], ...
    [-1; -1], ...
    'BatchId', "batch_002", ...
    'EvaluationId', 2);

record = sbso.archive.ArchiveRecord(batch1);
record = record.addBatch(batch2);

expectedVariance = var([1; 2; 3; 4; 5], 0);

verifyEqual(testCase, record.PooledObjectiveResult.Variance, expectedVariance, ...
    'AbsTol', 1e-12);

end

function testPoolTwoCompatibleSingletonBatches(testCase)

firstObservation = 2;
secondObservation = 6;

batch1 = localCreateBatch( ...
    firstObservation, ...
    -1, ...
    'BatchId', "singleton_001", ...
    'EvaluationId', 1);

batch2 = localCreateBatch( ...
    secondObservation, ...
    -1, ...
    'BatchId', "singleton_002", ...
    'EvaluationId', 2);

record = sbso.archive.ArchiveRecord(batch1);

verifyEqual(testCase, record.NumBatches, 1);
verifyEqual(testCase, record.TotalReplications, 1);
verifyEqual(testCase, record.objectiveEstimate(), firstObservation);
verifyTrue(testCase, isnan(record.objectiveHalfWidth()));

record = record.addBatch(batch2);

expectedMean = mean([firstObservation; secondObservation]);
expectedVariance = var([firstObservation; secondObservation], 0);
expectedStandardError = sqrt(expectedVariance / 2);
expectedStudentTQuantile = 12.706204736174696;
expectedHalfWidth = expectedStudentTQuantile * expectedStandardError;

verifyEqual(testCase, record.NumBatches, 2);
verifyEqual(testCase, record.TotalReplications, 2);
verifyEqual(testCase, record.PooledObjectiveResult.DegreesFreedom, ...
    record.TotalReplications - 1);
verifyEqual(testCase, record.objectiveEstimate(), expectedMean, ...
    'AbsTol', 1e-12);
verifyEqual(testCase, record.PooledObjectiveResult.Variance, ...
    expectedVariance, 'AbsTol', 1e-12);
verifyEqual(testCase, record.PooledObjectiveResult.StandardError, ...
    expectedStandardError, 'AbsTol', 1e-12);
verifyEqual(testCase, record.PooledObjectiveResult.HalfWidth, ...
    expectedHalfWidth, 'AbsTol', 1e-12);

end

function testBatchesTable(testCase)

batch1 = localCreateBatch( ...
    [1; 2; 3], ...
    [-1; -1; -1], ...
    'BatchId', "batch_001", ...
    'EvaluationId', 1);

batch2 = localCreateBatch( ...
    [4; 5; 6], ...
    [-1; -1; -1], ...
    'BatchId', "batch_002", ...
    'EvaluationId', 2);

record = sbso.archive.ArchiveRecord(batch1);
record = record.addBatch(batch2);

T = record.batchesTable();

verifyEqual(testCase, height(T), 2);
verifyTrue(testCase, ismember("BatchId", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("EvaluationId", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("NumReplications", string(T.Properties.VariableNames)));
verifyEqual(testCase, string(T.BatchId(1)), "batch_001");
verifyEqual(testCase, string(T.BatchId(2)), "batch_002");

end

function testToTable(testCase)

batch1 = localCreateBatch( ...
    [1; 2; 3], ...
    [-1; -1; -1], ...
    'BatchId', "batch_001", ...
    'EvaluationId', 1);

batch2 = localCreateBatch( ...
    [4; 5], ...
    [-1; -1], ...
    'BatchId', "batch_002", ...
    'EvaluationId', 2);

record = sbso.archive.ArchiveRecord(batch1);
record = record.addBatch(batch2);

T = record.toTable();

verifyEqual(testCase, height(T), 1);
verifyTrue(testCase, ismember("XKey", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("NumBatches", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("TotalReplications", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("ObjectiveEstimate", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("ObjectiveHalfWidth", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("IsFeasible", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("MaxViolation", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("CompatibilityKey", string(T.Properties.VariableNames)));

verifyEqual(testCase, T.NumBatches(1), 2);
verifyEqual(testCase, T.TotalReplications(1), 5);
verifyEqual(testCase, T.ObjectiveEstimate(1), 3, 'AbsTol', 1e-12);
verifyTrue(testCase, T.IsFeasible(1));

end

function testInfeasiblePooledRecord(testCase)

batch1 = localCreateBatch( ...
    [1; 2; 3], ...
    [0.10; 0.20; 0.30], ...
    'BatchId', "batch_001", ...
    'EvaluationId', 1);

batch2 = localCreateBatch( ...
    [4; 5], ...
    [0.40; 0.50], ...
    'BatchId', "batch_002", ...
    'EvaluationId', 2);

record = sbso.archive.ArchiveRecord(batch1);
record = record.addBatch(batch2);

verifyFalse(testCase, record.isFeasible());
verifyEqual(testCase, record.constraintEstimates(), 0.30, 'AbsTol', 1e-12);
verifyEqual(testCase, record.maxViolation(), 0.30, 'AbsTol', 1e-12);

end

function testAddBatchWithDifferentDecisionThrows(testCase)

batch1 = localCreateBatch( ...
    [1; 2; 3], ...
    [-1; -1; -1], ...
    'X', [0.2 0.3], ...
    'XKey', 'BoxSpace:0.2|0.3', ...
    'BatchId', "batch_001", ...
    'EvaluationId', 1);

batch2 = localCreateBatch( ...
    [4; 5; 6], ...
    [-1; -1; -1], ...
    'X', [0.4 0.5], ...
    'XKey', 'BoxSpace:0.4|0.5', ...
    'BatchId', "batch_002", ...
    'EvaluationId', 2);

record = sbso.archive.ArchiveRecord(batch1);

localVerifyThrows(testCase, @() record.addBatch(batch2));

end

function testAddIncompatibleBatchThrows(testCase)

metadata1 = struct( ...
    'simulatorName', "unitTestSimulator", ...
    'simulatorVersion', "v1", ...
    'objectiveMapId', "objectiveMap", ...
    'constraintMapId', "constraintMap", ...
    'estimatorId', "MeanEstimator");

metadata2 = struct( ...
    'simulatorName', "unitTestSimulator", ...
    'simulatorVersion', "v2", ...
    'objectiveMapId', "objectiveMap", ...
    'constraintMapId', "constraintMap", ...
    'estimatorId', "MeanEstimator");

batch1 = localCreateBatch( ...
    [1; 2; 3], ...
    [-1; -1; -1], ...
    'BatchMetadata', metadata1, ...
    'BatchId', "batch_001", ...
    'EvaluationId', 1);

batch2 = localCreateBatch( ...
    [4; 5; 6], ...
    [-1; -1; -1], ...
    'BatchMetadata', metadata2, ...
    'BatchId', "batch_002", ...
    'EvaluationId', 2);

record = sbso.archive.ArchiveRecord(batch1);

localVerifyThrows(testCase, @() record.addBatch(batch2));

end

function testInvalidConstructorInput(testCase)

localVerifyThrows(testCase, @() sbso.archive.ArchiveRecord(struct()));

end

function testAddInvalidBatchInput(testCase)

batch = localCreateBatch([1; 2; 3], [-1; -1; -1]);
record = sbso.archive.ArchiveRecord(batch);

localVerifyThrows(testCase, @() record.addBatch(struct()));

end

function batch = localCreateBatch(objectiveObs, constraintObs, varargin)

params = localParseBatchOptions(varargin{:});

estimator = sbso.estimation.MeanEstimator();

objectiveResult = estimator.estimate(objectiveObs);

if isempty(constraintObs)
    constraintResult = [];
    feasibilityResult = [];
else
    constraintResult = estimator.estimate(constraintObs);

    audit = sbso.constraints.FeasibilityAudit( ...
        'Rule', 'point-estimate', ...
        'Tolerance', params.Tolerance, ...
        'ConstraintNames', params.ConstraintNames);

    feasibilityResult = audit.audit(constraintResult.Estimate);
end

evalResult = sbso.core.EvaluationResult( ...
    'X', params.X, ...
    'XKey', params.XKey, ...
    'ObjectiveResult', objectiveResult, ...
    'ConstraintResult', constraintResult, ...
    'FeasibilityResult', feasibilityResult, ...
    'EvaluationId', params.EvaluationId, ...
    'BatchId', params.BatchId, ...
    'RNGMetadata', params.RNGMetadata, ...
    'BatchMetadata', params.BatchMetadata);

batch = sbso.archive.EvaluationBatch(evalResult);

end

function params = localParseBatchOptions(varargin)

params = struct();
params.X = [0.2 0.3];
params.XKey = 'BoxSpace:0.2|0.3';
params.BatchId = "batch_001";
params.EvaluationId = 1;
params.ConstraintNames = "c1";
params.Tolerance = 0;
params.RNGMetadata = struct( ...
    'globalSeed', 12345, ...
    'rngProtocolId', "independent", ...
    'seedMode', "evaluation");
params.BatchMetadata = struct( ...
    'simulatorName', "unitTestSimulator", ...
    'simulatorVersion', "test", ...
    'objectiveMapId', "objectiveMap", ...
    'constraintMapId', "constraintMap", ...
    'estimatorId', "MeanEstimator");

if mod(numel(varargin), 2) ~= 0
    error('testArchiveRecord:InvalidOptions', ...
        'Options must be provided as name-value pairs.');
end

for k = 1:2:numel(varargin)
    name = string(varargin{k});
    value = varargin{k + 1};

    switch lower(name)
        case "x"
            params.X = value;
        case "xkey"
            params.XKey = value;
        case "batchid"
            params.BatchId = string(value);
        case "evaluationid"
            params.EvaluationId = value;
        case "constraintnames"
            params.ConstraintNames = value;
        case "tolerance"
            params.Tolerance = value;
        case "rngmetadata"
            params.RNGMetadata = value;
        case "batchmetadata"
            params.BatchMetadata = value;
        otherwise
            error('testArchiveRecord:UnknownOption', ...
                'Unknown local test option: %s.', name);
    end
end

end

function localVerifyThrows(testCase, fcn)

didThrow = false;

try
    fcn();
catch
    didThrow = true;
end

verifyTrue(testCase, didThrow, ...
    'Expected the supplied function to throw an error.');

end
