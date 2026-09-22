
function tests = testBoxSpace
    tests = functiontests(localfunctions);
end

function testConstructor(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    verifyEqual(testCase, space.Dimension, 2);
    verifyEqual(testCase, space.LowerBound, [0 0]);
    verifyEqual(testCase, space.UpperBound, [1 2]);
    verifyEqual(testCase, space.Range, [1 2]);
end

function testContains(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    verifyTrue(testCase, space.contains([0.5 1.0]));
    verifyTrue(testCase, space.contains([0 0]));
    verifyTrue(testCase, space.contains([1 2]));
    verifyFalse(testCase, space.contains([-0.1 1.0]));
    verifyFalse(testCase, space.contains([0.5 2.5]));
    verifyFalse(testCase, space.contains([0.5 1.0 2.0]));
end

function testProject(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    xProjected = space.project([-1 3]);
    verifyEqual(testCase, xProjected, [0 2]);
end

function testEncodeDecode(testCase)
    space = sbso.space.BoxSpace([0 10], [2 20]);

    z = space.encode([1 15]);
    verifyEqual(testCase, z, [0.5 0.5], 'AbsTol', 1e-12);

    x = space.decode([0.5 0.5]);
    verifyEqual(testCase, x, [1 15], 'AbsTol', 1e-12);
end

function testSampleSizeAndBounds(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    X = space.sample(100, 123);
    verifySize(testCase, X, [100 2]);
    verifyTrue(testCase, all(X(:,1) >= 0 & X(:,1) <= 1));
    verifyTrue(testCase, all(X(:,2) >= 0 & X(:,2) <= 2));
end

function testSampleReproducibilityWithSeed(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    X1 = space.sample(5, 123);
    X2 = space.sample(5, 123);

    verifyEqual(testCase, X1, X2);
end

function testSampleZeroRows(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    X = space.sample(0, 0);

    verifySize(testCase, X, [0 2]);
end

function testSamplingSeedBoundaries(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    lowerSeedSample = space.sample(2, 0);
    upperSeedSample = space.sample(2, 2^32 - 1);

    verifySize(testCase, lowerSeedSample, [2 2]);
    verifySize(testCase, upperSeedSample, [2 2]);
    verifyTrue(testCase, all(lowerSeedSample(:, 1) >= 0 & ...
        lowerSeedSample(:, 1) <= 1));
    verifyTrue(testCase, all(upperSeedSample(:, 2) >= 0 & ...
        upperSeedSample(:, 2) <= 2));
end

function testSampleReproducibilityWithRandStream(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);
    firstStream = RandStream('mt19937ar', 'Seed', 123);
    secondStream = RandStream('mt19937ar', 'Seed', 123);

    X1 = space.sample(5, firstStream);
    X2 = space.sample(5, secondStream);

    verifyEqual(testCase, X1, X2);
end

function testExplicitSamplingRNGDoesNotMutateGlobalState(testCase)
    originalState = rng();
    cleanup = onCleanup(@() rng(originalState)); %#ok<NASGU>
    rng(314159, 'twister');
    stateBefore = rng();
    space = sbso.space.BoxSpace([0 0], [1 2]);

    space.sample(5, 123);
    verifyEqual(testCase, rng(), stateBefore);

    stream = RandStream('mt19937ar', 'Seed', 456);
    space.sample(5, stream);
    verifyEqual(testCase, rng(), stateBefore);
end

function testKey(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    key1 = space.key([0.5 1.0]);
    key2 = space.key([0.5 1.0]);

    verifyEqual(testCase, key1, key2);
    verifyTrue(testCase, startsWith(key1, 'BoxSpace:'));
end

function testDistinctDecisionsHaveDistinctKeys(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    firstKey = space.key([0.5 1.0]);
    secondKey = space.key([0.5 1.5]);

    verifyNotEqual(testCase, firstKey, secondKey);
end

function testInvalidBounds(testCase)
    verifyError(testCase, ...
        @() sbso.space.BoxSpace([0 0], [1]), ...
        'SBSO:BoxSpace:DimensionMismatch');

    verifyError(testCase, ...
        @() sbso.space.BoxSpace([0 0], [1 0]), ...
        'SBSO:BoxSpace:InvalidBounds');
end

function testComplexBoundsAreRejected(testCase)
    verifyError(testCase, ...
        @() sbso.space.BoxSpace([0 1i], [1 2]), ...
        'SBSO:BoxSpace:InvalidBoundVector');
    verifyError(testCase, ...
        @() sbso.space.BoxSpace([0 0], [1 2i]), ...
        'SBSO:BoxSpace:InvalidBoundVector');
end

function testComplexDecisionHandling(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);
    x = [0.5 + 0.1i 1];

    verifyFalse(testCase, space.contains(x));
    verifyError(testCase, ...
        @() space.project(x), ...
        'SBSO:BoxSpace:InvalidDecisionVector');
    verifyError(testCase, ...
        @() space.encode(x), ...
        'SBSO:BoxSpace:EncodeOutOfBounds');
    verifyError(testCase, ...
        @() space.decode(x), ...
        'SBSO:BoxSpace:InvalidDecisionVector');
    verifyError(testCase, ...
        @() space.key(x), ...
        'SBSO:BoxSpace:KeyOutOfBounds');
end

function testComplexToleranceIsRejected(testCase)
    verifyError(testCase, ...
        @() sbso.space.BoxSpace([0 0], [1 2], ...
            'Tolerance', 1e-10 + 1i), ...
        'SBSO:BoxSpace:InvalidTolerance');
end

function testNonfiniteBoundsAndDecisionsAreRejected(testCase)
    verifyError(testCase, ...
        @() sbso.space.BoxSpace([0 NaN], [1 2]), ...
        'SBSO:BoxSpace:NonFiniteBound');
    verifyError(testCase, ...
        @() sbso.space.BoxSpace([0 0], [1 Inf]), ...
        'SBSO:BoxSpace:NonFiniteBound');

    space = sbso.space.BoxSpace([0 0], [1 2]);
    verifyFalse(testCase, space.contains([0.5 NaN]));
    verifyFalse(testCase, space.contains([0.5 Inf]));
    verifyError(testCase, ...
        @() space.project([0.5 NaN]), ...
        'SBSO:BoxSpace:NonFiniteDecision');
    verifyError(testCase, ...
        @() space.project([0.5 Inf]), ...
        'SBSO:BoxSpace:NonFiniteDecision');
end

function testInvalidSampleCount(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);
    invalidCounts = {-1, 1.5, NaN, Inf, [1 2]};

    for k = 1:numel(invalidCounts)
        verifyError(testCase, ...
            @() space.sample(invalidCounts{k}, 123), ...
            'SBSO:BoxSpace:InvalidSampleCount');
    end
end

function testComplexSampleCountIsRejected(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    verifyError(testCase, ...
        @() space.sample(2 + 1i, 123), ...
        'SBSO:BoxSpace:InvalidSampleCount');
end

function testInvalidSamplingRNGInput(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);
    invalidSeeds = {-1, 1.5, 2^32, NaN, Inf};

    for k = 1:numel(invalidSeeds)
        verifyError(testCase, ...
            @() space.sample(2, invalidSeeds{k}), ...
            'SBSO:BoxSpace:InvalidSeed');
    end

    verifyError(testCase, ...
        @() space.sample(2, struct()), ...
        'SBSO:BoxSpace:UnsupportedRNGInput');
end

function testComplexScalarSeedIsRejected(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    verifyError(testCase, ...
        @() space.sample(2, 123 + 1i), ...
        'SBSO:BoxSpace:InvalidSeed');
end

function testEncodeOutOfBounds(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    verifyError(testCase, ...
        @() space.encode([2 1]), ...
        'SBSO:BoxSpace:EncodeOutOfBounds');
end

function testDecodeOutOfBounds(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    verifyError(testCase, ...
        @() space.decode([1.5 0.5]), ...
        'SBSO:BoxSpace:DecodeOutOfBounds');
end
