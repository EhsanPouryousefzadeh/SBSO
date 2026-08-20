% tests/unit/testBoxSpace.m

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

function testKey(testCase)
    space = sbso.space.BoxSpace([0 0], [1 2]);

    key1 = space.key([0.5 1.0]);
    key2 = space.key([0.5 1.0]);

    verifyEqual(testCase, key1, key2);
    verifyTrue(testCase, startsWith(key1, 'BoxSpace:'));
end

function testInvalidBounds(testCase)
    verifyError(testCase, ...
        @() sbso.space.BoxSpace([0 0], [1]), ...
        'SBSO:BoxSpace:DimensionMismatch');

    verifyError(testCase, ...
        @() sbso.space.BoxSpace([0 0], [1 0]), ...
        'SBSO:BoxSpace:InvalidBounds');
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