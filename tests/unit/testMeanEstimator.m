function tests = testMeanEstimator
    tests = functiontests(localfunctions);
end

function testConstructorDefaults(testCase)
    estimator = sbso.estimation.MeanEstimator();

    verifyEqual(testCase, estimator.ConfidenceLevel, 0.95);
    verifyEqual(testCase, estimator.Name, "MeanEstimator");
    verifyTrue(testCase, isstruct(estimator.Metadata));
end

function testScalarVectorEstimate(testCase)
    estimator = sbso.estimation.MeanEstimator();

    result = estimator.estimate([1; 2; 3; 4]);

    verifyEqual(testCase, result.Estimate, 2.5, 'AbsTol', 1e-12);
    verifyEqual(testCase, result.Variance, var([1; 2; 3; 4], 0), 'AbsTol', 1e-12);
    verifyEqual(testCase, result.StandardError, sqrt(var([1; 2; 3; 4], 0) / 4), 'AbsTol', 1e-12);
    verifyEqual(testCase, result.NumReplications, 4);
    verifyEqual(testCase, result.DegreesFreedom, 3);
    verifyEqual(testCase, result.ConfidenceLevel, 0.95);
end

function testMatrixEstimate(testCase)
    estimator = sbso.estimation.MeanEstimator();

    Y = [1 10; 2 20; 3 30; 4 40];
    result = estimator.estimate(Y);

    verifyEqual(testCase, result.Estimate, [2.5 25], 'AbsTol', 1e-12);
    verifyEqual(testCase, result.Variance, var(Y, 0, 1), 'AbsTol', 1e-12);
    verifyEqual(testCase, result.StandardError, sqrt(var(Y, 0, 1) / 4), 'AbsTol', 1e-12);
    verifyEqual(testCase, result.NumReplications, 4);
end

function testKnownStudentTConfidenceSummary(testCase)
    estimator = sbso.estimation.MeanEstimator('ConfidenceLevel', 0.50);

    result = estimator.estimate([1; 3]);

    expectedMean = 2;
    expectedSampleVariance = 2;
    expectedStandardError = 1;
    expectedStudentTQuantile = 1;
    expectedHalfWidth = expectedStudentTQuantile * expectedStandardError;

    verifyEqual(testCase, result.Estimate, expectedMean, 'AbsTol', 1e-12);
    verifyEqual(testCase, result.Variance, ...
        expectedSampleVariance, 'AbsTol', 1e-12);
    verifyEqual(testCase, result.StandardError, ...
        expectedStandardError, 'AbsTol', 1e-12);
    verifyEqual(testCase, result.HalfWidth, ...
        expectedHalfWidth, 'AbsTol', 1e-12);
    verifyEqual(testCase, ...
        result.EstimatorMetadata.quantile, ...
        expectedStudentTQuantile, 'AbsTol', 1e-12);
end

function testSingleReplication(testCase)
    estimator = sbso.estimation.MeanEstimator();

    result = estimator.estimate(7);

    verifyEqual(testCase, result.Estimate, 7);
    verifyTrue(testCase, isnan(result.Variance));
    verifyTrue(testCase, isnan(result.StandardError));
    verifyTrue(testCase, isnan(result.HalfWidth));
    verifyEqual(testCase, result.NumReplications, 1);
    verifyEqual(testCase, result.DegreesFreedom, 0);
end

function testSingleMultivariateReplication(testCase)
    observations = [1 4 10];
    result = sbso.estimation.MeanEstimator().estimate(observations);

    verifyEqual(testCase, result.Estimate, observations);
    verifyEqual(testCase, result.NumReplications, 1);
    verifyEqual(testCase, result.numOutputs(), 3);
    verifyEqual(testCase, result.DegreesFreedom, 0);
    verifyTrue(testCase, all(isnan(result.Variance)));
    verifyTrue(testCase, all(isnan(result.StandardError)));
    verifyTrue(testCase, all(isnan(result.HalfWidth)));
    verifyEqual(testCase, result.SufficientStatistics.sum, observations);
    verifyEqual(testCase, result.SufficientStatistics.sumSquares, [1 16 100]);
    verifyEqual(testCase, result.SufficientStatistics.numReplications, 1);
    verifyEqual(testCase, result.SufficientStatistics.numOutputs, 3);
end

function testCustomConfidenceLevel(testCase)
    estimator = sbso.estimation.MeanEstimator('ConfidenceLevel', 0.90);

    result = estimator.estimate([1; 2; 3; 4]);

    verifyEqual(testCase, result.ConfidenceLevel, 0.90);
end

function testToStruct(testCase)
    estimator = sbso.estimation.MeanEstimator( ...
        'ConfidenceLevel', 0.90, ...
        'Name', 'customMean', ...
        'Metadata', struct('source', 'unit-test'));

    s = estimator.toStruct();

    verifyEqual(testCase, s.name, "customMean");
    verifyEqual(testCase, s.confidenceLevel, 0.90);
    verifyEqual(testCase, s.metadata.source, 'unit-test');
end

function testInvalidObservations(testCase)
    estimator = sbso.estimation.MeanEstimator();

    verifyError(testCase, ...
        @() estimator.estimate([]), ...
        'SBSO:MeanEstimator:InvalidObservations');
end

function testNonFiniteObservations(testCase)
    estimator = sbso.estimation.MeanEstimator();

    verifyError(testCase, ...
        @() estimator.estimate([1; NaN]), ...
        'SBSO:MeanEstimator:NonFiniteObservations');
end

function testInfiniteObservations(testCase)
    estimator = sbso.estimation.MeanEstimator();

    verifyError(testCase, ...
        @() estimator.estimate([1; Inf]), ...
        'SBSO:MeanEstimator:NonFiniteObservations');
end

function testComplexObservations(testCase)
    estimator = sbso.estimation.MeanEstimator();

    verifyError(testCase, ...
        @() estimator.estimate([1 + 1i; 2]), ...
        'SBSO:MeanEstimator:InvalidObservations');
end

function testThreeDimensionalObservations(testCase)
    estimator = sbso.estimation.MeanEstimator();
    observations = reshape(1:8, [2 2 2]);

    verifyError(testCase, ...
        @() estimator.estimate(observations), ...
        'SBSO:MeanEstimator:InvalidObservationShape');
end

function testInvalidConfidenceLevel(testCase)
    verifyError(testCase, ...
        @() sbso.estimation.MeanEstimator('ConfidenceLevel', 1.0), ...
        'SBSO:MeanEstimator:InvalidConfidenceLevel');
end

function testInvalidMetadata(testCase)
    verifyError(testCase, ...
        @() sbso.estimation.MeanEstimator('Metadata', 12), ...
        'SBSO:MeanEstimator:InvalidMetadata');
end
