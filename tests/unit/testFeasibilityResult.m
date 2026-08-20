function tests = testFeasibilityResult
    tests = functiontests(localfunctions);
end

function testConstructor(testCase)
    result = sbso.constraints.FeasibilityResult( ...
        'IsFeasible', false, ...
        'ConstraintEstimates', [0.1 -0.2], ...
        'ConstraintMargins', [-0.1 0.2], ...
        'ViolationAmounts', [0.1 0], ...
        'FeasibilityRule', 'point-estimate', ...
        'ConstraintNames', ["service" "budget"]);

    verifyFalse(testCase, result.IsFeasible);
    verifyEqual(testCase, result.ConstraintEstimates, [0.1 -0.2]);
    verifyEqual(testCase, result.ConstraintMargins, [-0.1 0.2]);
    verifyEqual(testCase, result.ViolationAmounts, [0.1 0]);
    verifyEqual(testCase, result.FeasibilityRule, "point-estimate");
    verifyEqual(testCase, result.ConstraintNames, ["service" "budget"]);
end

function testNumConstraints(testCase)
    result = sbso.constraints.FeasibilityResult( ...
        'ConstraintEstimates', [0.1 -0.2 0.0]);

    verifyEqual(testCase, result.numConstraints(), 3);
    verifyTrue(testCase, result.hasConstraints());
end

function testMaxViolation(testCase)
    result = sbso.constraints.FeasibilityResult( ...
        'ViolationAmounts', [0 0.3 0.1]);

    verifyEqual(testCase, result.maxViolation(), 0.3);
end

function testEmptyMaxViolation(testCase)
    result = sbso.constraints.FeasibilityResult();

    verifyEqual(testCase, result.maxViolation(), 0);
    verifyFalse(testCase, result.hasConstraints());
end

function testToStruct(testCase)
    result = sbso.constraints.FeasibilityResult( ...
        'IsFeasible', true, ...
        'ConstraintEstimates', [-0.1], ...
        'ConstraintMargins', [0.1], ...
        'ViolationAmounts', [0], ...
        'FeasibilityRule', 'point-estimate', ...
        'ConstraintNames', "c1");

    s = result.toStruct();

    verifyTrue(testCase, s.isFeasible);
    verifyEqual(testCase, s.constraintEstimates, -0.1);
    verifyEqual(testCase, s.constraintMargins, 0.1);
    verifyEqual(testCase, s.violationAmounts, 0);
    verifyEqual(testCase, s.feasibilityRule, "point-estimate");
    verifyEqual(testCase, s.constraintNames, "c1");
end

function testToTable(testCase)
    result = sbso.constraints.FeasibilityResult( ...
        'ConstraintEstimates', [0.1 -0.2], ...
        'ConstraintMargins', [-0.1 0.2], ...
        'ViolationAmounts', [0.1 0], ...
        'ConstraintNames', ["service" "budget"]);

    T = result.toTable();

    verifyEqual(testCase, height(T), 2);
    verifyEqual(testCase, T.ConstraintName(1), "service");
    verifyEqual(testCase, T.ConstraintEstimate(1), 0.1);
    verifyEqual(testCase, T.ConstraintMargin(2), 0.2);
    verifyEqual(testCase, T.ViolationAmount(1), 0.1);
end

function testInvalidViolationAmounts(testCase)
    verifyError(testCase, ...
        @() sbso.constraints.FeasibilityResult( ...
            'ViolationAmounts', [-0.1 0]), ...
        'SBSO:FeasibilityResult:NegativeViolationAmounts');
end

function testSizeMismatch(testCase)
    verifyError(testCase, ...
        @() sbso.constraints.FeasibilityResult( ...
            'ConstraintEstimates', [0.1 0.2], ...
            'ViolationAmounts', [0.1]), ...
        'SBSO:FeasibilityResult:SizeMismatch');
end