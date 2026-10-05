function tests = testEvaluationBatch
%TESTEVALUATIONBATCH Unit tests for sbso.archive.EvaluationBatch.

tests = functiontests(localfunctions);

end

function testConstructorFromEvaluationResult(testCase)

batch = localCreateBatch( ...
    [1; 2; 3; 4], ...
    [-0.4; -0.3; -0.2; -0.1], ...
    'BatchId', "batch_001", ...
    'EvaluationId', 7);

verifyEqual(testCase, string(batch.BatchId), "batch_001");
verifyEqual(testCase, batch.EvaluationId, 7);
verifyEqual(testCase, batch.NumReplications, 4);
verifyEqual(testCase, batch.objectiveEstimate(), 2.5, 'AbsTol', 1e-12);
verifyEqual(testCase, batch.constraintEstimates(), -0.25, 'AbsTol', 1e-12);
verifyTrue(testCase, batch.isFeasible());
verifyEqual(testCase, batch.maxViolation(), 0, 'AbsTol', 1e-12);

end

function testSingleReplicationObjectiveUncertainty(testCase)

observation = 7.5;
objectiveResult = sbso.estimation.MeanEstimator().estimate(observation);

verifyTrue(testCase, isfinite(objectiveResult.Estimate));
verifyTrue(testCase, isnan(objectiveResult.HalfWidth));

feasibilityResult = sbso.constraints.FeasibilityAudit( ...
    'Rule', 'point-estimate').audit([]);

evaluationResult = sbso.core.EvaluationResult( ...
    'X', [0.2 0.3], ...
    'XKey', 'BoxSpace:0.2|0.3', ...
    'ObjectiveResult', objectiveResult, ...
    'FeasibilityResult', feasibilityResult, ...
    'EvaluationId', 1, ...
    'BatchId', 'singleton_objective');

batch = sbso.archive.EvaluationBatch(evaluationResult);
T = batch.toTable();

verifyEqual(testCase, batch.NumReplications, 1);
verifyEqual(testCase, batch.ObjectiveEstimate, observation);
verifyTrue(testCase, isnan(batch.ObjectiveHalfWidth));
verifyEqual(testCase, height(T), 1);
verifyEqual(testCase, T.ObjectiveEstimate, observation);
verifyTrue(testCase, isfinite(T.ObjectiveEstimate));
verifyTrue(testCase, isnan(T.ObjectiveHalfWidth));

end

function testMissingFeasibilityUsesUnconstrainedConvention(testCase)

objectiveResult = sbso.estimation.MeanEstimator().estimate([1; 2; 3]);
evaluationResult = sbso.core.EvaluationResult( ...
    'X', [0.2 0.3], ...
    'XKey', 'BoxSpace:0.2|0.3', ...
    'ObjectiveResult', objectiveResult, ...
    'EvaluationId', 3, ...
    'BatchId', 'missing_feasibility');

batch = sbso.archive.EvaluationBatch(evaluationResult);

verifyTrue(testCase, batch.isFeasible());
verifyEqual(testCase, batch.maxViolation(), 0, 'AbsTol', 0);

end

function testSingleReplicationConstraintUncertainty(testCase)

objectiveResult = sbso.estimation.MeanEstimator().estimate(4.25);
constraintResult = sbso.estimation.MeanEstimator().estimate(-0.3);

audit = sbso.constraints.FeasibilityAudit( ...
    'Rule', 'point-estimate', ...
    'Tolerance', 0, ...
    'ConstraintNames', "c1");
feasibilityResult = audit.audit(constraintResult.Estimate);

verifyTrue(testCase, isfinite(objectiveResult.Estimate));
verifyTrue(testCase, isfinite(constraintResult.Estimate));
verifyTrue(testCase, isnan(objectiveResult.HalfWidth));
verifyTrue(testCase, isnan(constraintResult.HalfWidth));

evaluationResult = sbso.core.EvaluationResult( ...
    'X', [0.2 0.3], ...
    'XKey', 'BoxSpace:0.2|0.3', ...
    'ObjectiveResult', objectiveResult, ...
    'ConstraintResult', constraintResult, ...
    'FeasibilityResult', feasibilityResult, ...
    'EvaluationId', 2, ...
    'BatchId', 'singleton_constraint');

batch = sbso.archive.EvaluationBatch(evaluationResult);

verifyEqual(testCase, batch.NumReplications, 1);
verifyEqual(testCase, batch.ObjectiveEstimate, 4.25);
verifyEqual(testCase, batch.ConstraintEstimates, -0.3);
verifyTrue(testCase, isnan(batch.ObjectiveHalfWidth));
verifyTrue(testCase, isnan(batch.ConstraintHalfWidth));
verifyTrue(testCase, batch.isFeasible());

end

function testObjectiveConstraintAccessors(testCase)

constraintObs = [
    -0.10  0.20
    -0.20  0.10
    -0.30  0.00
    -0.40 -0.10
];

batch = localCreateBatch( ...
    [10; 20; 30; 40], ...
    constraintObs, ...
    'ConstraintNames', ["c1" "c2"]);

verifyEqual(testCase, batch.objectiveEstimate(), 25, 'AbsTol', 1e-12);
verifyEqual(testCase, batch.constraintEstimates(), [-0.25 0.05], 'AbsTol', 1e-12);
verifyFalse(testCase, batch.isFeasible());
verifyEqual(testCase, batch.maxViolation(), 0.05, 'AbsTol', 1e-12);

end

function testCompatibilityKeyIsPresent(testCase)

batch = localCreateBatch([1; 2; 3], [-0.1; -0.2; -0.3]);

verifyTrue(testCase, isstring(batch.CompatibilityKey) || ischar(batch.CompatibilityKey));
verifyTrue(testCase, strlength(string(batch.CompatibilityKey)) > 0);
verifyTrue(testCase, contains(string(batch.CompatibilityKey), "compatibility"));

end

function testOracleCompatibilityMetadataIsWired(testCase)

space = sbso.space.BoxSpace([-1 -1], [1 1]);
simulator = sbso.simulation.FunctionSimulator( ...
    @localMetadataSimulator, ...
    'Name', 'metadataSimulator', ...
    'Metadata', struct('version', "sim-v1"));
estimator = sbso.estimation.MeanEstimator('Name', 'wiredMean');
rngManager = sbso.rng.RNGManager(31415, ...
    'RNGProtocolId', 'wired-protocol', ...
    'SeedMode', 'scenario');
audit = sbso.constraints.FeasibilityAudit( ...
    'Rule', 'point-estimate', ...
    'ConstraintNames', "c1");

oracle = sbso.core.EvaluationOracle( ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @localMetadataObjectiveMap, ...
    'ConstraintMap', @localMetadataConstraintMap, ...
    'Estimator', estimator, ...
    'RNGManager', rngManager, ...
    'FeasibilityAudit', audit);

batch = sbso.archive.EvaluationBatch( ...
    oracle.evaluate([0.2 0.3], 3));
metadata = batch.CompatibilityMetadata;

verifyEqual(testCase, metadata.simulatorName, "metadataSimulator");
verifyEqual(testCase, metadata.simulatorClass, ...
    "sbso.simulation.FunctionSimulator");
verifyEqual(testCase, metadata.simulatorVersion, "sim-v1");
verifyEqual(testCase, metadata.objectiveMapId, ...
    "localMetadataObjectiveMap");
verifyEqual(testCase, metadata.constraintMapId, ...
    "localMetadataConstraintMap");
verifyTrue(testCase, isstruct(metadata.objectiveEstimator));
verifyEqual(testCase, ...
    metadata.objectiveEstimator.configuration.name, "wiredMean");
verifyTrue(testCase, contains(metadata.estimatorId, "wiredMean"));
verifyEqual(testCase, metadata.feasibilityRule, "point-estimate");
verifyEqual(testCase, metadata.constraintDimension, 1);
verifyEqual(testCase, metadata.rngProtocolId, "wired-protocol");
verifyEqual(testCase, metadata.seedMode, "scenario");
verifyEqual(testCase, metadata.seedDerivationId, "corrected-exact-v2");
verifyEqual(testCase, metadata.streamType, "mt19937ar");
verifyTrue(testCase, metadata.useStreams);

end

function testSeedDerivationSeparatesCompatibility(testCase)

baseMetadata = struct( ...
    'globalSeed', 12345, ...
    'rngProtocolId', "independent", ...
    'seedMode', "evaluation");
correctedMetadata = baseMetadata;
correctedMetadata.seedDerivationId = "corrected-exact-v2";
legacyMetadata = baseMetadata;
legacyMetadata.seedDerivationId = "legacy-double-v1";

corrected = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', correctedMetadata);
legacy = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', legacyMetadata);
historical = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', baseMetadata);

verifyEqual(testCase, ...
    corrected.CompatibilityMetadata.seedDerivationId, ...
    "corrected-exact-v2");
verifyEqual(testCase, ...
    legacy.CompatibilityMetadata.seedDerivationId, ...
    "legacy-double-v1");
verifyEqual(testCase, ...
    historical.CompatibilityMetadata.seedDerivationId, "");
verifyNotEqual(testCase, ...
    corrected.CompatibilityKey, legacy.CompatibilityKey);
verifyNotEqual(testCase, ...
    corrected.CompatibilityKey, historical.CompatibilityKey);
verifyNotEqual(testCase, ...
    legacy.CompatibilityKey, historical.CompatibilityKey);

end

function testStreamTypeSeparatesCompatibility(testCase)

firstMetadata = localCompatibilityRNGMetadata();
firstMetadata.streamType = "mt19937ar";
firstMetadata.useStreams = true;
secondMetadata = firstMetadata;
secondMetadata.streamType = "mrg32k3a";

first = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', firstMetadata);
second = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', secondMetadata);

verifyNotEqual(testCase, first.CompatibilityKey, second.CompatibilityKey);

end

function testUseStreamsSeparatesCompatibility(testCase)

firstMetadata = localCompatibilityRNGMetadata();
firstMetadata.streamType = "mt19937ar";
firstMetadata.useStreams = true;
secondMetadata = firstMetadata;
secondMetadata.useStreams = false;

first = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', firstMetadata);
second = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', secondMetadata);

verifyNotEqual(testCase, first.CompatibilityKey, second.CompatibilityKey);

end

function testHistoricalRNGExecutionMetadataHandling(testCase)

explicitMetadata = localCompatibilityRNGMetadata();
explicitMetadata.streamType = "mt19937ar";
explicitMetadata.useStreams = true;

nestedMetadata = localCompatibilityRNGMetadata();
nestedMetadata.rngManager = struct( ...
    'streamType', "mt19937ar", ...
    'useStreams', true);

missingStreamTypeMetadata = localCompatibilityRNGMetadata();
missingStreamTypeMetadata.useStreams = true;

missingUseStreamsMetadata = localCompatibilityRNGMetadata();
missingUseStreamsMetadata.streamType = "mt19937ar";

explicit = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', explicitMetadata);
nested = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', nestedMetadata);
missingStreamType = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', missingStreamTypeMetadata);
missingUseStreams = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', missingUseStreamsMetadata);

verifyEqual(testCase, nested.CompatibilityMetadata.streamType, ...
    "mt19937ar");
verifyTrue(testCase, nested.CompatibilityMetadata.useStreams);
verifyEqual(testCase, explicit.CompatibilityKey, nested.CompatibilityKey);

verifyEqual(testCase, ...
    missingStreamType.CompatibilityMetadata.streamType, "");
verifyNotEqual(testCase, ...
    explicit.CompatibilityKey, missingStreamType.CompatibilityKey);

verifyEqual(testCase, ...
    missingUseStreams.CompatibilityMetadata.useStreams, "");
verifyNotEqual(testCase, ...
    explicit.CompatibilityKey, missingUseStreams.CompatibilityKey);

end

function testGlobalSeedDoesNotDefineCompatibility(testCase)

firstMetadata = localCompatibilityRNGMetadata();
firstMetadata.globalSeed = 12345;
firstMetadata.streamType = "mt19937ar";
firstMetadata.useStreams = true;
secondMetadata = firstMetadata;
secondMetadata.globalSeed = 54321;

first = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', firstMetadata);
second = localCreateBatch( ...
    [1; 2; 3], [-0.1; -0.2; -0.3], ...
    'RNGMetadata', secondMetadata);

verifyFalse(testCase, isfield(first.CompatibilityMetadata, 'globalSeed'));
verifyEqual(testCase, first.CompatibilityKey, second.CompatibilityKey);

end

function testToTable(testCase)

batch = localCreateBatch( ...
    [1; 2; 3; 4], ...
    [-0.4; -0.3; -0.2; -0.1], ...
    'BatchId', "batch_table", ...
    'EvaluationId', 11);

T = batch.toTable();

verifyEqual(testCase, height(T), 1);
verifyTrue(testCase, ismember("BatchId", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("EvaluationId", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("XKey", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("NumReplications", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("ObjectiveEstimate", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("ObjectiveHalfWidth", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("IsFeasible", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("MaxViolation", string(T.Properties.VariableNames)));
verifyTrue(testCase, ismember("CompatibilityKey", string(T.Properties.VariableNames)));

verifyEqual(testCase, string(T.BatchId(1)), "batch_table");
verifyEqual(testCase, T.EvaluationId(1), 11);
verifyEqual(testCase, T.NumReplications(1), 4);
verifyEqual(testCase, T.ObjectiveEstimate(1), 2.5, 'AbsTol', 1e-12);
verifyTrue(testCase, T.IsFeasible(1));

end

function testToStructIfAvailable(testCase)

batch = localCreateBatch([1; 2; 3], [-0.1; -0.2; -0.3]);

if ismethod(batch, 'toStruct')
    s = batch.toStruct();

    verifyTrue(testCase, isstruct(s));
    verifyTrue(testCase, isfield(s, 'batchId') || isfield(s, 'BatchId'));
    verifyTrue(testCase, isfield(s, 'evaluationId') || isfield(s, 'EvaluationId'));
    verifyTrue(testCase, isfield(s, 'numReplications') || isfield(s, 'NumReplications'));
else
    verifyTrue(testCase, true);
end

end

function testInfeasibleBatch(testCase)

batch = localCreateBatch( ...
    [1; 2; 3], ...
    [0.10; 0.20; 0.30], ...
    'ConstraintNames', "positiveConstraint");

verifyFalse(testCase, batch.isFeasible());
verifyEqual(testCase, batch.constraintEstimates(), 0.20, 'AbsTol', 1e-12);
verifyEqual(testCase, batch.maxViolation(), 0.20, 'AbsTol', 1e-12);

end

function testInvalidEvaluationResultInput(testCase)

localVerifyThrows(testCase, @() sbso.archive.EvaluationBatch(struct()));

end

function testBatchPreservesEvaluationIdentity(testCase)

batch = localCreateBatch( ...
    [1; 2; 3], ...
    [-1; -1; -1], ...
    'BatchId', "eval_identity_test", ...
    'EvaluationId', 123);

verifyEqual(testCase, string(batch.BatchId), "eval_identity_test");
verifyEqual(testCase, batch.EvaluationId, 123);
verifyEqual(testCase, batch.NumReplications, 3);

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
    'seedMode', "evaluation", ...
    'seedDerivationId', "corrected-exact-v2");
params.BatchMetadata = struct( ...
    'simulatorName', "unitTestSimulator", ...
    'simulatorVersion', "test", ...
    'objectiveMapId', "objectiveMap", ...
    'constraintMapId', "constraintMap", ...
    'estimatorId', "MeanEstimator");

if mod(numel(varargin), 2) ~= 0
    error('testEvaluationBatch:InvalidOptions', ...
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
            error('testEvaluationBatch:UnknownOption', ...
                'Unknown local test option: %s.', name);
    end
end

end

function metadata = localCompatibilityRNGMetadata()

metadata = struct( ...
    'rngProtocolId', "independent", ...
    'seedMode', "evaluation", ...
    'seedDerivationId', "corrected-exact-v2");

end

function output = localMetadataSimulator(x, context) %#ok<INUSD>
output = struct( ...
    'objective', sum(x.^2), ...
    'constraint', x(1) + x(2) - 1);
end

function value = localMetadataObjectiveMap(output, x, context) %#ok<INUSD>
value = output.objective;
end

function value = localMetadataConstraintMap(output, x, context) %#ok<INUSD>
value = output.constraint;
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
