function tests = testArchiveEvidenceCompatibility
%TESTARCHIVEEVIDENCECOMPATIBILITY Mandatory archive evidence invariants.
    tests = functiontests(localfunctions);
end

function testCustomKeyCannotBypassMandatoryMetadata(testCase)
    localVerifyMandatoryMetadata(testCase, "key");
end

function testCustomMetadataCannotBypassMandatoryMetadata(testCase)
    localVerifyMandatoryMetadata(testCase, "metadata");
end

function testCustomKeyAndMetadataCannotBypassMandatoryMetadata(testCase)
    localVerifyMandatoryMetadata(testCase, "both");
end

function testDistinctDecisionsWithSameKeyAreRejected(testCase)
    p = localOptions();
    a = localBatch(p);
    p.X(1) = p.X(1) + eps(p.X(1));
    p.EvaluationId = 2;
    b = localBatch(p);
    verifyEqual(testCase, a.XKey, b.XKey);
    verifyFalse(testCase, a.isCompatibleWith(b));
    record = sbso.archive.ArchiveRecord(a);
    verifyFalse(testCase, record.canPool(b));
    verifyError(testCase, @() record.addBatch(b), ...
        'SBSO:ArchiveRecord:XKeyMismatch');
end

function testRoundoffScaleThresholdDifferencesAreIncompatible(testCase)
    p = localOptions();
    p.Tolerance = [0.2 0.4];
    a = localBatch(p);
    p.Tolerance(1) = p.Tolerance(1) + eps(p.Tolerance(1));
    p.EvaluationId = 2;
    localVerifyIncompatible(testCase, a, localBatch(p));
end

function testConstraintNameSerializationCollisionIsRejected(testCase)
    p = localOptions();
    p.Names = ["a,b" "c"];
    a = localBatch(p);
    p.Names = ["a" "b,c"];
    p.EvaluationId = 2;
    localVerifyIncompatible(testCase, a, localBatch(p));
end

function testMatchingCustomMetadataStillPools(testCase)
    p = localOptions();
    p.CustomMetadata = struct('callerProtocol', "same-protocol");
    a = localBatch(p);
    p.EvaluationId = 2;
    b = localBatch(p);
    record = sbso.archive.ArchiveRecord(a);
    verifyTrue(testCase, a.isCompatibleWith(b));
    verifyTrue(testCase, record.canPool(b));
    record = record.addBatch(b);
    verifyEqual(testCase, record.TotalReplications, 6);
    verifyEqual(testCase, a.CompatibilityMetadata, p.CustomMetadata);
end

function testDifferentCustomKeysRemainIncompatible(testCase)
    p = localOptions();
    p.CustomKey = "first";
    a = localBatch(p);
    p.CustomKey = "second";
    p.EvaluationId = 2;
    localVerifyIncompatible(testCase, a, localBatch(p));
end

function testUncertaintyAwarePoolingRetainsEffectiveThresholds(testCase)
    p = localOptions();
    p.Rule = "uncertainty-aware";
    p.Tolerance = [0.2 0.4];
    firstObservations = p.ConstraintObservations;
    a = localBatch(p);
    p.ConstraintObservations = [0.01 0.05; 0.03 0.09; 0.08 0.18];
    p.EvaluationId = 2;
    record = sbso.archive.ArchiveRecord(a);
    record = record.addBatch(localBatch(p));
    expectedEstimate = mean([firstObservations; p.ConstraintObservations], 1);
    expectedMargins = p.Tolerance - ...
        (expectedEstimate + record.constraintHalfWidths());
    verifyEqual(testCase, record.constraintEstimates(), expectedEstimate, ...
        'AbsTol', 1e-15);
    verifyEqual(testCase, record.FeasibilityResult.ConstraintMargins, ...
        expectedMargins, 'AbsTol', 1e-15);
    verifyTrue(testCase, isfield(record.FeasibilityResult.Diagnostics, 'tolerance'));
    if isfield(record.FeasibilityResult.Diagnostics, 'tolerance')
        verifyEqual(testCase, record.FeasibilityResult.Diagnostics.tolerance, p.Tolerance);
    end
end

function testMissingHistoricalThresholdsPreventPooling(testCase)
    p = localOptions();
    p.LegacyFeasibility = true;
    p.CustomKey = "caller-key";
    p.ConstraintObservations = repmat([1e16 1e16], 3, 1);
    p.Tolerance = [0.2 0.4];
    a = localBatch(p);
    p.Tolerance = [0.3 0.5];
    p.EvaluationId = 2;
    b = localBatch(p);
    verifyEqual(testCase, a.FeasibilityResult.ConstraintMargins, ...
        b.FeasibilityResult.ConstraintMargins);
    localVerifyIncompatible(testCase, a, b);
    archive = sbso.archive.EvaluationArchive();
    archive.update(a);
    before = archive.toStruct();
    verifyError(testCase, @() archive.update(b), ...
        'SBSO:ArchiveRecord:CompatibilityMismatch');
    verifyEqual(testCase, archive.toStruct(), before);
end

function testMissingAndRecordedThresholdsAreIncompatible(testCase)
    p = localOptions();
    p.CustomKey = "caller-key";
    recorded = localBatch(p);
    p.LegacyFeasibility = true;
    p.EvaluationId = 2;
    historical = localBatch(p);
    localVerifyIncompatible(testCase, recorded, historical);
    localVerifyIncompatible(testCase, historical, recorded);
end

function testRecordedThresholdsSurviveCancellation(testCase)
    p = localOptions();
    p.Tolerance = [0.2 0.4];
    p.ConstraintObservations = repmat([1e16 1e16], 3, 1);
    a = localBatch(p);
    p.EvaluationId = 2;
    record = sbso.archive.ArchiveRecord(a);
    record = record.addBatch(localBatch(p));
    verifyEqual(testCase, record.FeasibilityResult.Diagnostics.tolerance, p.Tolerance);
    verifyEqual(testCase, record.NumBatches, 2);
end

function testCustomMetadataSerializationCollisionsCannotPool(testCase)
    metadataPairs = { ...
        struct('parameter', 0.2), struct('parameter', 0.2 + eps(0.2)); ...
        struct('labels', ["a,b" "c"]), struct('labels', ["a" "b,c"]); ...
        struct('parameter', 1), struct('parameter', "1")};
    for k = 1:size(metadataPairs, 1)
        p = localOptions();
        p.CustomMetadata = metadataPairs{k, 1};
        a = localBatch(p);
        p.CustomMetadata = metadataPairs{k, 2};
        p.EvaluationId = 2;
        localVerifyIncompatible(testCase, a, localBatch(p));
    end
end

function testNestedMetadataFieldOrderDoesNotChangeCompatibility(testCase)
    p = localOptions();
    p.CustomMetadata = struct('configuration', struct('a', 1, 'b', 2));
    a = localBatch(p);
    p.CustomMetadata.configuration = orderfields(p.CustomMetadata.configuration, {'b','a'});
    p.EvaluationId = 2;
    b = localBatch(p);
    verifyEqual(testCase, a.CompatibilityKey, b.CompatibilityKey);
    verifyTrue(testCase, a.isCompatibleWith(b));
    record = sbso.archive.ArchiveRecord(a);
    record = record.addBatch(b);
    verifyEqual(testCase, record.TotalReplications, 6);
end

function testNumericSimulatorVersionsRemainDistinctUnderCustomKey(testCase)
    p = localOptions();
    p.CustomKey = "caller-key";
    p.BatchOverrides.simulatorVersion = 0.2;
    a = localBatch(p);
    p.BatchOverrides.simulatorVersion = 0.2 + eps(0.2);
    p.EvaluationId = 2;
    localVerifyIncompatible(testCase, a, localBatch(p));
end

function testRejectedAdmissionPreservesEntireArchive(testCase)
    p = localOptions();
    p.CustomKey = "caller-key";
    a = localBatch(p);
    archive = sbso.archive.EvaluationArchive();
    archive.update(a);
    before = archive.toStruct();
    p.EvaluationId = 2;
    p.Names = ["budget" "service"];
    verifyError(testCase, @() archive.update(localBatch(p)), ...
        'SBSO:ArchiveRecord:CompatibilityMismatch');
    verifyEqual(testCase, archive.toStruct(), before);
    verifyEqual(testCase, archive.numBatches(), 1);
    verifyEqual(testCase, archive.totalReplications(), 3);
end

function testCustomKeyCannotOverrideDifferentCallerMetadata(testCase)
    p = localOptions();
    p.CustomKey = "caller-key";
    p.CustomMetadata = struct('protocol', "first");
    a = localBatch(p);
    p.CustomMetadata.protocol = "second";
    p.EvaluationId = 2;
    localVerifyIncompatible(testCase, a, localBatch(p));
end

function testEquivalentCharacterAndStringIdentifiersRemainCompatible(testCase)
    p = localOptions();
    p.BatchOverrides.simulatorVersion = 'v1';
    a = localBatch(p);
    p.BatchOverrides.simulatorVersion = "v1";
    p.EvaluationId = 2;
    b = localBatch(p);
    verifyEqual(testCase, a.CompatibilityKey, b.CompatibilityKey);
    verifyTrue(testCase, a.isCompatibleWith(b));
end

function localVerifyMandatoryMetadata(testCase, mode)
    batchFields = {'simulatorName', 'simulatorClass', 'simulatorVersion', ...
        'objectiveMapId', 'constraintMapId', 'estimatorId', ...
        'objectiveEstimator', 'constraintEstimator'};
    rngFields = {'rngProtocolId', 'seedMode', 'seedDerivationId', ...
        'streamType', 'useStreams'};
    p = localOptions();
    if mode == "key" || mode == "both"
        p.CustomKey = "caller-key";
    end
    if mode == "metadata" || mode == "both"
        p.CustomMetadata = struct('callerProtocol', "same-protocol");
    end
    a = localBatch(p);
    for k = 1:numel(batchFields)
        changed = p;
        changed.EvaluationId = 2;
        changed.BatchOverrides.(batchFields{k}) = "different";
        localVerifyIncompatible(testCase, a, localBatch(changed));
    end
    for k = 1:numel(rngFields)
        changed = p;
        changed.EvaluationId = 2;
        if strcmp(rngFields{k}, 'useStreams')
            changed.RNGOverrides.useStreams = false;
        else
            changed.RNGOverrides.(rngFields{k}) = "different";
        end
        localVerifyIncompatible(testCase, a, localBatch(changed));
    end
end

function localVerifyIncompatible(testCase, a, b)
    verifyFalse(testCase, a.isCompatibleWith(b));
    record = sbso.archive.ArchiveRecord(a);
    verifyFalse(testCase, record.canPool(b));
    verifyError(testCase, @() record.addBatch(b), ...
        'SBSO:ArchiveRecord:CompatibilityMismatch');
end

function p = localOptions()
    p = struct('X', [0.2 0.3], 'EvaluationId', 1, ...
        'Tolerance', [0 0], 'Names', ["service" "budget"], ...
        'Rule', "point-estimate", 'CustomKey', "", ...
        'CustomMetadata', [], 'LegacyFeasibility', false, ...
        'ConstraintObservations', [0.02 0.12; 0.04 0.14; 0.06 0.16], ...
        'BatchOverrides', struct(), 'RNGOverrides', struct());
end

function batch = localBatch(p)
    estimator = sbso.estimation.MeanEstimator();
    objective = estimator.estimate([1; 2; 3]);
    constraints = estimator.estimate(p.ConstraintObservations);
    audit = sbso.constraints.FeasibilityAudit('Rule', p.Rule, ...
        'Tolerance', p.Tolerance, 'ConstraintNames', p.Names);
    feasibility = audit.audit(constraints.Estimate, 'HalfWidth', constraints.HalfWidth);
    if p.LegacyFeasibility
        feasibility = sbso.constraints.FeasibilityResult( ...
            'IsFeasible', feasibility.IsFeasible, ...
            'ConstraintEstimates', feasibility.ConstraintEstimates, ...
            'ConstraintMargins', feasibility.ConstraintMargins, ...
            'ViolationAmounts', feasibility.ViolationAmounts, ...
            'FeasibilityRule', feasibility.FeasibilityRule, ...
            'ConstraintNames', feasibility.ConstraintNames);
    end
    rngMetadata = struct('rngProtocolId', "test-protocol", ...
        'seedMode', "evaluation", 'seedDerivationId', "corrected-exact-v2", ...
        'streamType', "mt19937ar", 'useStreams', true);
    batchMetadata = struct('simulatorName', "unitTestSimulator", ...
        'simulatorVersion', "v1", 'objectiveMapId', "objectiveMap", ...
        'constraintMapId', "constraintMap", 'estimatorId', "MeanEstimator");
    fields = fieldnames(p.BatchOverrides);
    for k = 1:numel(fields)
        batchMetadata.(fields{k}) = p.BatchOverrides.(fields{k});
    end
    fields = fieldnames(p.RNGOverrides);
    for k = 1:numel(fields)
        rngMetadata.(fields{k}) = p.RNGOverrides.(fields{k});
    end
    result = sbso.core.EvaluationResult('X', p.X, 'XKey', 'same-decision-key', ...
        'ObjectiveResult', objective, 'ConstraintResult', constraints, ...
        'FeasibilityResult', feasibility, 'EvaluationId', p.EvaluationId, ...
        'BatchId', "batch_" + string(p.EvaluationId), ...
        'RNGMetadata', rngMetadata, 'BatchMetadata', batchMetadata);
    args = {};
    if strlength(p.CustomKey) > 0
        args = [args {'CompatibilityKey', p.CustomKey}];
    end
    if ~isempty(p.CustomMetadata)
        args = [args {'CompatibilityMetadata', p.CustomMetadata}];
    end
    batch = sbso.archive.EvaluationBatch(result, args{:});
end
