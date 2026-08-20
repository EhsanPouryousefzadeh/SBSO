function tests = testEstimationResult
    tests = functiontests(localfunctions);
end

function testConstructor(testCase)
    r = sbso.estimation.EstimationResult( ...
        'Estimate', [1 2], ...
        'Variance', [0.1 0.2], ...
        'StandardError', [0.05 0.10], ...
        'HalfWidth', [0.12 0.24], ...
        'NumReplications', 10, ...
        'ConfidenceLevel', 0.95, ...
        'DegreesFreedom', 9);

    verifyEqual(testCase, r.Estimate, [1 2]);
    verifyEqual(testCase, r.Variance, [0.1 0.2]);
    verifyEqual(testCase, r.StandardError, [0.05 0.10]);
    verifyEqual(testCase, r.HalfWidth, [0.12 0.24]);
    verifyEqual(testCase, r.NumReplications, 10);
    verifyEqual(testCase, r.ConfidenceLevel, 0.95);
    verifyEqual(testCase, r.DegreesFreedom, 9);
end

function testNumOutputs(testCase)
    r = sbso.estimation.EstimationResult('Estimate', [1 2 3]);

    verifyEqual(testCase, r.numOutputs(), 3);
    verifyFalse(testCase, r.isScalarOutput());
end

function testScalarOutput(testCase)
    r = sbso.estimation.EstimationResult('Estimate', 5);

    verifyEqual(testCase, r.numOutputs(), 1);
    verifyTrue(testCase, r.isScalarOutput());
end

function testToStruct(testCase)
    r = sbso.estimation.EstimationResult( ...
        'Estimate', 2.5, ...
        'Variance', 1.0, ...
        'StandardError', 0.5, ...
        'HalfWidth', 1.1, ...
        'NumReplications', 4, ...
        'ConfidenceLevel', 0.95, ...
        'DegreesFreedom', 3);

    s = r.toStruct();

    verifyEqual(testCase, s.estimate, 2.5);
    verifyEqual(testCase, s.variance, 1.0);
    verifyEqual(testCase, s.standardError, 0.5);
    verifyEqual(testCase, s.halfWidth, 1.1);
    verifyEqual(testCase, s.numReplications, 4);
    verifyEqual(testCase, s.confidenceLevel, 0.95);
    verifyEqual(testCase, s.degreesFreedom, 3);
end

function testInvalidEstimate(testCase)
    verifyError(testCase, ...
        @() sbso.estimation.EstimationResult('Estimate', []), ...
        'SBSO:EstimationResult:InvalidEstimate');
end

function testVarianceSizeMismatch(testCase)
    verifyError(testCase, ...
        @() sbso.estimation.EstimationResult( ...
            'Estimate', [1 2], ...
            'Variance', [0.1 0.2 0.3]), ...
        'SBSO:EstimationResult:VarianceSizeMismatch');
end

function testInvalidConfidenceLevel(testCase)
    verifyError(testCase, ...
        @() sbso.estimation.EstimationResult('ConfidenceLevel', 1.2), ...
        'SBSO:EstimationResult:InvalidConfidenceLevel');
end

function testInvalidNumReplications(testCase)
    verifyError(testCase, ...
        @() sbso.estimation.EstimationResult('NumReplications', 0), ...
        'SBSO:EstimationResult:InvalidNumReplications');
end