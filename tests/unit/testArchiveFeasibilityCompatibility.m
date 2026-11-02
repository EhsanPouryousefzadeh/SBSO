function tests = testArchiveFeasibilityCompatibility
%TESTARCHIVEFEASIBILITYCOMPATIBILITY Test archive feasibility semantics.
%   Verify compatibility of constraint definitions, feasibility
%   thresholds, and pooled evaluation evidence.
%
    tests = functiontests(localfunctions);
end

function testDefaultDifferentThresholdsMustNotShareKey(testCase)
    a = localBatch(localOptions());
    p = localOptions();
    p.Tolerance = [0.20 0.40];
    p.EvaluationId = 2;
    b = localBatch(p);

    verifyNotEqual(testCase, a.CompatibilityKey, b.CompatibilityKey);
    localVerifyIncompatible(testCase, a, b);
end

function testDefaultOrderedConstraintNamesMustNotShareKey(testCase)
    a = localBatch(localOptions());
    p = localOptions();
    p.Names = ["budget" "service"];
    p.EvaluationId = 2;
    b = localBatch(p);

    verifyNotEqual(testCase, a.CompatibilityKey, b.CompatibilityKey);
    localVerifyIncompatible(testCase, a, b);
end

function testEquivalentScalarAndExpandedThresholdsRemainCompatible(testCase)
    p = localOptions();
    p.Tolerance = 0.20;
    a = localBatch(p);
    p.Tolerance = [0.20 0.20];
    p.EvaluationId = 2;
    b = localBatch(p);

    verifyEqual(testCase, a.CompatibilityKey, b.CompatibilityKey);
    record = sbso.archive.ArchiveRecord(a);
    verifyTrue(testCase, record.canPool(b));
    record = record.addBatch(b);
    verifyEqual(testCase, record.TotalReplications, 6);
end

function testCompatiblePoolingKeepsFeasibilityInterpretation(testCase)
    p = localOptions();
    p.Tolerance = [0.20 0.40];
    a = localBatch(p);
    p.EvaluationId = 2;
    b = localBatch(p);

    record = sbso.archive.ArchiveRecord(a);
    record = record.addBatch(b);
    pooled = record.FeasibilityResult;
    expectedThresholds = [0.20 0.40];

    verifyEqual(testCase, record.NumBatches, 2);
    verifyEqual(testCase, record.TotalReplications, 6);
    verifyEqual(testCase, pooled.ConstraintNames, ["service" "budget"]);
    verifyEqual(testCase, pooled.ConstraintMargins, ...
        expectedThresholds - record.constraintEstimates(), 'AbsTol', 1e-12);
    verifyTrue(testCase, isfield(pooled.Diagnostics, 'tolerance'));
    if isfield(pooled.Diagnostics, 'tolerance')
        verifyEqual(testCase, pooled.Diagnostics.tolerance, ...
            expectedThresholds, 'AbsTol', 1e-12);
    end
end

function testCustomKeyDoesNotBypassThresholdMismatch(testCase)
    p = localOptions();
    p.CustomKey = "caller-key";
    a = localBatch(p);
    p.Tolerance = [0.20 0.40];
    p.EvaluationId = 2;
    b = localBatch(p);

    verifyEqual(testCase, a.CompatibilityKey, b.CompatibilityKey);
    localVerifyIncompatible(testCase, a, b);
end

function testCustomKeyDoesNotBypassConstraintOrderMismatch(testCase)
    p = localOptions();
    p.CustomKey = "caller-key";
    a = localBatch(p);
    p.Names = ["budget" "service"];
    p.EvaluationId = 2;
    b = localBatch(p);

    localVerifyIncompatible(testCase, a, b);
end

function testCustomMetadataDoesNotBypassThresholdMismatch(testCase)
    p = localOptions();
    p.CustomMetadata = struct('callerProtocol', "same-protocol");
    a = localBatch(p);
    p.Tolerance = [0.20 0.40];
    p.EvaluationId = 2;
    b = localBatch(p);

    localVerifyIncompatible(testCase, a, b);
end

function testCustomKeyDoesNotBypassFeasibilityRule(testCase)
    p = localOptions();
    p.CustomKey = "caller-key";
    a = localBatch(p);
    p.Rule = "uncertainty-aware";
    p.EvaluationId = 2;
    b = localBatch(p);

    localVerifyIncompatible(testCase, a, b);
end

function testMatchingCustomKeyAndEvidenceStillPool(testCase)
    p = localOptions();
    p.CustomKey = "caller-key";
    a = localBatch(p);
    p.EvaluationId = 2;
    b = localBatch(p);

    record = sbso.archive.ArchiveRecord(a);
    verifyTrue(testCase, record.canPool(b));
    record = record.addBatch(b);
    verifyEqual(testCase, record.NumBatches, 2);
    verifyEqual(testCase, record.TotalReplications, 6);
end

function testRejectedArchiveAdmissionDoesNotMutateEvidence(testCase)
    p = localOptions();
    p.CustomKey = "caller-key";
    a = localBatch(p);
    p.Tolerance = [0.20 0.40];
    p.EvaluationId = 2;
    b = localBatch(p);

    space = sbso.space.BoxSpace([-1 -1], [1 1]);
    archive = sbso.archive.EvaluationArchive('DecisionSpace', space);
    archive.update(a);
    recordBefore = archive.getRecord(a.XKey);
    beforeEstimate = recordBefore.objectiveEstimate();

    verifyError(testCase, @() archive.update(b), ...
        'SBSO:ArchiveRecord:CompatibilityMismatch');
    recordAfter = archive.getRecord(a.XKey);
    verifyEqual(testCase, archive.numRecords(), 1);
    verifyEqual(testCase, recordAfter.NumBatches, 1);
    verifyEqual(testCase, recordAfter.TotalReplications, 3);
    verifyEqual(testCase, recordAfter.objectiveEstimate(), ...
        beforeEstimate, 'AbsTol', 1e-12);
end

function localVerifyIncompatible(testCase, a, b)
    verifyFalse(testCase, a.isCompatibleWith(b));
    record = sbso.archive.ArchiveRecord(a);
    verifyFalse(testCase, record.canPool(b));
    verifyError(testCase, @() record.addBatch(b), ...
        'SBSO:ArchiveRecord:CompatibilityMismatch');
end

function p = localOptions()
    p = struct();
    p.EvaluationId = 1;
    p.Tolerance = [0.0 0.0];
    p.Names = ["service" "budget"];
    p.Rule = "point-estimate";
    p.SimulatorVersion = "v1";
    p.RNGProtocolId = "archive-test-protocol";
    p.CustomKey = "";
    p.CustomMetadata = [];
end

function batch = localBatch(p)
    estimator = sbso.estimation.MeanEstimator();
    objective = estimator.estimate([1.0; 2.0; 3.0]);
    constraintObservations = [ ...
        0.02 0.12; ...
        0.04 0.14; ...
        0.06 0.16];
    constraints = estimator.estimate(constraintObservations);
    audit = sbso.constraints.FeasibilityAudit( ...
        'Rule', p.Rule, ...
        'Tolerance', p.Tolerance, ...
        'ConstraintNames', p.Names);
    if p.Rule == "uncertainty-aware"
        feasibility = audit.audit(constraints.Estimate, ...
            'HalfWidth', constraints.HalfWidth);
    else
        feasibility = audit.audit(constraints.Estimate);
    end

    rngMetadata = struct( ...
        'rngProtocolId', p.RNGProtocolId, ...
        'seedMode', "evaluation", ...
        'seedDerivationId', "corrected-exact-v2");
    batchMetadata = struct( ...
        'simulatorName', "archiveUnitTestSimulator", ...
        'simulatorVersion', p.SimulatorVersion, ...
        'objectiveMapId', "archiveObjectiveMap", ...
        'constraintMapId', "archiveConstraintMap", ...
        'estimatorId', "MeanEstimator");
    result = sbso.core.EvaluationResult( ...
        'X', [0.2 0.3], ...
        'XKey', 'BoxSpace:0.2|0.3', ...
        'ObjectiveResult', objective, ...
        'ConstraintResult', constraints, ...
        'FeasibilityResult', feasibility, ...
        'EvaluationId', p.EvaluationId, ...
        'BatchId', "archive_batch_" + string(p.EvaluationId), ...
        'RNGMetadata', rngMetadata, ...
        'BatchMetadata', batchMetadata);

    nameValueArgs = {};
    if strlength(p.CustomKey) > 0
        nameValueArgs = [nameValueArgs, {'CompatibilityKey', p.CustomKey}];
    end
    if ~isempty(p.CustomMetadata)
        nameValueArgs = [nameValueArgs, {'CompatibilityMetadata', p.CustomMetadata}];
    end
    batch = sbso.archive.EvaluationBatch(result, nameValueArgs{:});
end
