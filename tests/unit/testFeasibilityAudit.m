function tests = testFeasibilityAudit
    tests = functiontests(localfunctions);
end

function testDefaultConstructor(testCase)
    audit = sbso.constraints.FeasibilityAudit();

    verifyEqual(testCase, audit.Rule, "point-estimate");
    verifyEqual(testCase, audit.Tolerance, 0);
    verifyEqual(testCase, audit.Name, "FeasibilityAudit");
    verifyTrue(testCase, isstruct(audit.Metadata));
end

function testPointEstimateFeasible(testCase)
    audit = sbso.constraints.FeasibilityAudit( ...
        'Rule', 'point-estimate', ...
        'Tolerance', 0);

    result = audit.audit([-0.1 -0.2]);

    verifyTrue(testCase, result.IsFeasible);
    verifyEqual(testCase, result.ConstraintMargins, [0.1 0.2], 'AbsTol', 1e-12);
    verifyEqual(testCase, result.ViolationAmounts, [0 0], 'AbsTol', 1e-12);
end

function testPointEstimateInfeasible(testCase)
    audit = sbso.constraints.FeasibilityAudit( ...
        'Rule', 'point-estimate', ...
        'Tolerance', [0 0], ...
        'ConstraintNames', ["service" "budget"]);

    result = audit.audit([0.1 -0.2]);

    verifyFalse(testCase, result.IsFeasible);
    verifyEqual(testCase, result.ConstraintMargins, [-0.1 0.2], 'AbsTol', 1e-12);
    verifyEqual(testCase, result.ViolationAmounts, [0.1 0], 'AbsTol', 1e-12);
    verifyEqual(testCase, result.ConstraintNames, ["service" "budget"]);
end

function testUncertaintyAwareFeasibility(testCase)
    audit = sbso.constraints.FeasibilityAudit( ...
        'Rule', 'uncertainty-aware', ...
        'Tolerance', 0);

    result = audit.audit([-0.05 -0.20], ...
        'HalfWidth', [0.10 0.05], ...
        'ConstraintNames', ["c1" "c2"]);

    verifyFalse(testCase, result.IsFeasible);
    verifyEqual(testCase, result.ConstraintMargins, [-0.05 0.15], 'AbsTol', 1e-12);
    verifyEqual(testCase, result.ViolationAmounts, [0.05 0], 'AbsTol', 1e-12);
    verifyEqual(testCase, result.Diagnostics.adjustedConstraintEstimates, [0.05 -0.15], 'AbsTol', 1e-12);
end

function testAuditOverrides(testCase)
    audit = sbso.constraints.FeasibilityAudit( ...
        'Rule', 'point-estimate', ...
        'Tolerance', 0);

    result = audit.audit([-0.05], ...
        'Rule', 'uncertainty-aware', ...
        'HalfWidth', 0.10, ...
        'Tolerance', 0, ...
        'ConstraintNames', "c1");

    verifyFalse(testCase, result.IsFeasible);
    verifyEqual(testCase, result.ViolationAmounts, 0.05, 'AbsTol', 1e-12);
    verifyEqual(testCase, result.FeasibilityRule, "uncertainty-aware");
end

function testScalarToleranceExpansion(testCase)
    audit = sbso.constraints.FeasibilityAudit( ...
        'Tolerance', 0.1);

    result = audit.audit([0.05 0.2]);

    verifyFalse(testCase, result.IsFeasible);
    verifyEqual(testCase, result.ConstraintMargins, [0.05 -0.1], 'AbsTol', 1e-12);
    verifyEqual(testCase, result.ViolationAmounts, [0 0.1], 'AbsTol', 1e-12);
end

function testEmptyConstraints(testCase)
    audit = sbso.constraints.FeasibilityAudit();

    result = audit.audit([]);

    verifyTrue(testCase, result.IsFeasible);
    verifyEqual(testCase, result.numConstraints(), 0);
    verifyEqual(testCase, result.maxViolation(), 0);
end

function testMissingHalfWidth(testCase)
    audit = sbso.constraints.FeasibilityAudit( ...
        'Rule', 'uncertainty-aware');

    verifyError(testCase, ...
        @() audit.audit([-0.1 0.2]), ...
        'SBSO:FeasibilityAudit:MissingHalfWidth');
end

function testInvalidRule(testCase)
    verifyError(testCase, ...
        @() sbso.constraints.FeasibilityAudit('Rule', 'bad'), ...
        'SBSO:FeasibilityAudit:InvalidRule');
end

function testToleranceSizeMismatch(testCase)
    audit = sbso.constraints.FeasibilityAudit( ...
        'Tolerance', [0 0 0]);

    verifyError(testCase, ...
        @() audit.audit([0.1 0.2]), ...
        'SBSO:FeasibilityAudit:ToleranceSizeMismatch');
end

function testConstraintNameSizeMismatch(testCase)
    audit = sbso.constraints.FeasibilityAudit( ...
        'ConstraintNames', ["a" "b" "c"]);

    verifyError(testCase, ...
        @() audit.audit([0.1 0.2]), ...
        'SBSO:FeasibilityAudit:ConstraintNameSizeMismatch');
end

function testToStruct(testCase)
    audit = sbso.constraints.FeasibilityAudit( ...
        'Rule', 'point-estimate', ...
        'Tolerance', [0 0], ...
        'ConstraintNames', ["a" "b"], ...
        'Metadata', struct('source', 'unit-test'));

    s = audit.toStruct();

    verifyEqual(testCase, s.rule, "point-estimate");
    verifyEqual(testCase, s.tolerance, [0 0]);
    verifyEqual(testCase, s.constraintNames, ["a" "b"]);
    verifyEqual(testCase, s.metadata.source, 'unit-test');
end

function testComplexConstraintEstimatesAreRejected(testCase)
    audit = sbso.constraints.FeasibilityAudit();

    verifyError(testCase, ...
        @() audit.audit([-0.1 + 0.2i]), ...
        'SBSO:FeasibilityAudit:InvalidConstraintEstimates');
end

function testComplexToleranceIsRejected(testCase)
    verifyError(testCase, ...
        @() sbso.constraints.FeasibilityAudit( ...
            'Tolerance', 0.1 + 0.2i), ...
        'SBSO:FeasibilityAudit:InvalidTolerance');
end

function testComplexHalfWidthIsRejected(testCase)
    audit = sbso.constraints.FeasibilityAudit( ...
        'Rule', 'uncertainty-aware');

    verifyError(testCase, ...
        @() audit.audit(-0.1, 'HalfWidth', 0.1 + 0.2i), ...
        'SBSO:FeasibilityAudit:InvalidHalfWidth');
end
