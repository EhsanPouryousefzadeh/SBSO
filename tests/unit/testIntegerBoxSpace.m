function tests = testIntegerBoxSpace
%TESTINTEGERBOXSPACE Unit tests for bounded integer decision spaces.

tests = functiontests(localfunctions);
end

function testInheritanceAndProperties(testCase)
space = sbso.space.IntegerBoxSpace([-3 0 5], [2 0 9]);

testCase.verifyClass(space, 'sbso.space.IntegerBoxSpace');
testCase.verifyTrue(isa(space, 'sbso.space.DecisionSpace'));
testCase.verifyEqual(space.LowerBound, [-3 0 5]);
testCase.verifyEqual(space.UpperBound, [2 0 9]);
testCase.verifyEqual(space.Range, [5 0 4]);
testCase.verifyEqual(space.Dimension, 3);
end

function testConstructorAcceptsNegativeAndSingletonBounds(testCase)
space = sbso.space.IntegerBoxSpace([-7 -2 4], [-3 5 4]);

testCase.verifyTrue(space.contains([-7 -2 4]));
testCase.verifyTrue(space.contains([-3 5 4]));
end

function testConstructorRejectsInvalidBounds(testCase)
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace([0 0.5], [1 2]), ...
    'SBSO:IntegerBoxSpace:NonIntegerBound');
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace([0 0], [1 1.5]), ...
    'SBSO:IntegerBoxSpace:NonIntegerBound');
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace([0 3], [1 2]), ...
    'SBSO:IntegerBoxSpace:InvalidBounds');
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace([0 1], [2 3 4]), ...
    'SBSO:IntegerBoxSpace:DimensionMismatch');
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace([0 Inf], [2 3]), ...
    'SBSO:IntegerBoxSpace:NonFiniteBound');
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace([0 1], [2 NaN]), ...
    'SBSO:IntegerBoxSpace:NonFiniteBound');
end

function testContainsRequiresFiniteIntegerMember(testCase)
space = sbso.space.IntegerBoxSpace([-2 0], [3 4]);

testCase.verifyTrue(space.contains([-2 4]));
testCase.verifyTrue(space.contains([0 2]));
testCase.verifyFalse(space.contains([0.5 2]));
testCase.verifyFalse(space.contains([-3 2]));
testCase.verifyFalse(space.contains([0 2 3]));
testCase.verifyFalse(space.contains([0 Inf]));
testCase.verifyFalse(space.contains([0; 1; 2; 3]));
testCase.verifyFalse(space.contains('12'));
end

function testProjectRoundsAndClips(testCase)
space = sbso.space.IntegerBoxSpace([-2 0 5], [2 4 7]);

testCase.verifyEqual(space.project([-1.4 2.6 6.2]), [-1 3 6]);
testCase.verifyEqual(space.project([-20 20 100]), [-2 4 7]);
end

function testProjectUsesMatlabHalfIntegerSemantics(testCase)
space = sbso.space.IntegerBoxSpace(-2 * ones(1, 4), 2 * ones(1, 4));

testCase.verifyEqual( ...
    space.project([-1.5 -0.5 0.5 1.5]), [-2 -1 1 2]);
end

function testSampleDimensionsMembershipAndSingletons(testCase)
space = sbso.space.IntegerBoxSpace([-2 4 9], [3 4 11]);
X = space.sample(50, 17);

testCase.verifySize(X, [50 3]);
testCase.verifyEqual(X, round(X));
testCase.verifyTrue(all(X(:, 2) == 4));
testCase.verifyTrue(all(arrayfun( ...
    @(i) space.contains(X(i, :)), (1:size(X, 1)).')));
end

function testSampleTinyLatticeReachesEveryEndpoint(testCase)
space = sbso.space.IntegerBoxSpace(-1, 1);
X = space.sample(200, 29);

testCase.verifyEqual(unique(X), (-1:1).');
end

function testSampleSeedAndRandStreamReproducibility(testCase)
space = sbso.space.IntegerBoxSpace([-4 2], [5 8]);

testCase.verifyEqual(space.sample(30, 1234), space.sample(30, 1234));

stream1 = RandStream('mt19937ar', 'Seed', 4321);
stream2 = RandStream('mt19937ar', 'Seed', 4321);
testCase.verifyEqual( ...
    space.sample(30, stream1), space.sample(30, stream2));
end

function testScalarSeedDoesNotMutateGlobalRng(testCase)
previous = rng;
cleanup = onCleanup(@() rng(previous)); %#ok<NASGU>
rng(9876, 'twister');
before = rng;

space = sbso.space.IntegerBoxSpace([-2 0], [2 5]);
space.sample(25, 2468);

testCase.verifyEqual(rng, before);
end

function testSampleZeroRows(testCase)
space = sbso.space.IntegerBoxSpace([-2 0 5], [2 0 8]);

testCase.verifySize(space.sample(0, 10), [0 3]);
end

function testEncodeDecodeExactRoundTrip(testCase)
space = sbso.space.IntegerBoxSpace([-4 -2], [6 8]);
points = [-4 -2; -3 7; 0 0; 6 8];

for i = 1:size(points, 1)
    x = points(i, :);
    testCase.verifyEqual(space.decode(space.encode(x)), x);
end
end

function testSingletonEncodeDecode(testCase)
space = sbso.space.IntegerBoxSpace([3 -2 8], [3 4 8]);

testCase.verifyEqual(space.encode([3 1 8]), [0 0.5 0]);
testCase.verifyEqual(space.decode([0.9 0.5 0.2]), [3 1 8]);
testCase.verifyEqual(space.decode([-1e-12 1 + 1e-12 0]), [3 4 8]);
testCase.verifyError(@() space.decode([0 1.01 0]), ...
    'SBSO:IntegerBoxSpace:DecodeOutOfBounds');
end

function testCanonicalKeysAreDistinctAndNamespaced(testCase)
integerSpace = sbso.space.IntegerBoxSpace([-10 -5 -3], [10 5 3]);
boxSpace = sbso.space.BoxSpace([-11 -6 -4], [11 6 4]);

key1 = integerSpace.key([10 5 -3]);
key2 = integerSpace.key([10 4 -3]);

testCase.verifyEqual(key1, 'IntegerBoxSpace:10|5|-3');
testCase.verifyNotEqual(key1, key2);
testCase.verifyFalse(strcmp(key1, boxSpace.key([10 5 -3])));
testCase.verifyError(@() integerSpace.key([10 4.5 -3]), ...
    'SBSO:IntegerBoxSpace:KeyOutOfBounds');
end

function testConstructorRejectsMissingMalformedAndComplexBounds(testCase)
testCase.verifyError(@() sbso.space.IntegerBoxSpace(), ...
    'SBSO:IntegerBoxSpace:MissingBounds');
testCase.verifyError(@() sbso.space.IntegerBoxSpace([0 1]), ...
    'SBSO:IntegerBoxSpace:MissingBounds');
testCase.verifyError(@() sbso.space.IntegerBoxSpace([], 1), ...
    'SBSO:IntegerBoxSpace:InvalidBoundVector');
testCase.verifyError(@() sbso.space.IntegerBoxSpace('0', 1), ...
    'SBSO:IntegerBoxSpace:InvalidBoundVector');
testCase.verifyError(@() sbso.space.IntegerBoxSpace([0 1i], [1 2]), ...
    'SBSO:IntegerBoxSpace:InvalidBoundVector');
testCase.verifyError(@() sbso.space.IntegerBoxSpace([0 1], [1 2i]), ...
    'SBSO:IntegerBoxSpace:InvalidBoundVector');
end

function testConstructorEnforcesSafeDoubleIntegerBounds(testCase)
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace(0, 2 * flintmax), ...
    'SBSO:IntegerBoxSpace:UnsafeIntegerBound');
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace(-2 * flintmax, 0), ...
    'SBSO:IntegerBoxSpace:UnsafeIntegerBound');

space = sbso.space.IntegerBoxSpace( ...
    [-flintmax flintmax], [-flintmax flintmax]);
testCase.verifyEqual(space.LowerBound, [-flintmax flintmax]);
testCase.verifyEqual(space.UpperBound, [-flintmax flintmax]);
testCase.verifyTrue(space.contains([-flintmax flintmax]));
end

function testConstructorEnforcesSafeComponentwiseSpan(testCase)
F = flintmax;
maxSpan = 2^51 - 1;

testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace(-F, F), ...
    'SBSO:IntegerBoxSpace:UnsafeIntegerRange');
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace(-1, F), ...
    'SBSO:IntegerBoxSpace:UnsafeIntegerRange');

space = sbso.space.IntegerBoxSpace(-F, -F + maxSpan);
testCase.verifyEqual(space.Range, maxSpan);
end

function testKnownRoundTripCounterexampleIsRejected(testCase)
lb = 0;
ub = 5825996479300508;
x = 4025273698024755;

testCase.verifyGreaterThan(x, lb);
testCase.verifyLessThan(x, ub);
testCase.verifyEqual(x, round(x));
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace(lb, ub), ...
    'SBSO:IntegerBoxSpace:UnsafeIntegerRange');
end

function testMaximumRoundTripSafeSpanBoundary(testCase)
F = flintmax;
maxSpan = 2^51 - 1;
firstUnsafeSpan = maxSpan + 1;

zeroBasedSpace = sbso.space.IntegerBoxSpace(0, maxSpan);
positiveSpace = sbso.space.IntegerBoxSpace(F - maxSpan, F);
negativeSpace = sbso.space.IntegerBoxSpace(-F, -F + maxSpan);

testCase.verifyEqual(zeroBasedSpace.Range, maxSpan);
testCase.verifyEqual(positiveSpace.Range, maxSpan);
testCase.verifyEqual(negativeSpace.Range, maxSpan);
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace(0, firstUnsafeSpan), ...
    'SBSO:IntegerBoxSpace:UnsafeIntegerRange');
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace(F - firstUnsafeSpan, F), ...
    'SBSO:IntegerBoxSpace:UnsafeIntegerRange');
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace(-F, -F + firstUnsafeSpan), ...
    'SBSO:IntegerBoxSpace:UnsafeIntegerRange');
end

function testExactRoundTripAtMaximumSupportedSpan(testCase)
F = flintmax;
maxSpan = 2^51 - 1;
offsets = [0 1 floor(maxSpan / 3) floor(maxSpan / 2) ...
    maxSpan - 1 maxSpan];
spaces = { ...
    sbso.space.IntegerBoxSpace(0, maxSpan), ...
    sbso.space.IntegerBoxSpace(F - maxSpan, F), ...
    sbso.space.IntegerBoxSpace(-F, -F + maxSpan)};

for i = 1:numel(spaces)
    space = spaces{i};
    points = space.LowerBound + offsets;
    for j = 1:numel(points)
        testCase.verifyEqual( ...
            space.decode(space.encode(points(j))), points(j), ...
            'AbsTol', 0);
    end
end
end

function testExactRoundTripNearPositiveFloatingPointBoundary(testCase)
F = flintmax;
space = sbso.space.IntegerBoxSpace(F - 8, F);
points = [F - 8; F - 5; F];

for i = 1:numel(points)
    testCase.verifyEqual(space.decode(space.encode(points(i))), points(i), ...
        'AbsTol', 0);
end
end

function testExactRoundTripNearNegativeFloatingPointBoundary(testCase)
F = flintmax;
space = sbso.space.IntegerBoxSpace(-F, -F + 8);
points = [-F; -F + 3; -F + 8];

for i = 1:numel(points)
    testCase.verifyEqual(space.decode(space.encode(points(i))), points(i), ...
        'AbsTol', 0);
end
end

function testSampleNearExtremeBoundUsesExactLatticeOffsets(testCase)
F = flintmax;
space = sbso.space.IntegerBoxSpace(F - 10, F - 5);
X = space.sample(100, 2026);

testCase.verifyEqual(X, round(X));
testCase.verifyTrue(all(arrayfun(@(x) space.contains(x), X)));
testCase.verifyEqual(X, double(int64(X)));
testCase.verifyEqual(X, space.sample(100, 2026));
end

function testIntegerClassInputsRespectExactDoubleRange(testCase)
F = flintmax;
unsafeInt64 = int64(F) + int64(1);
unsafeUint64 = uint64(F) + uint64(1);

testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace(int64(0), unsafeInt64), ...
    'SBSO:IntegerBoxSpace:UnsafeIntegerBound');
testCase.verifyError( ...
    @() sbso.space.IntegerBoxSpace(uint64(0), unsafeUint64), ...
    'SBSO:IntegerBoxSpace:UnsafeIntegerBound');

space = sbso.space.IntegerBoxSpace(int32(-3), int64(4));
testCase.verifyEqual(space.LowerBound, -3);
testCase.verifyEqual(space.UpperBound, 4);

largeSpace = sbso.space.IntegerBoxSpace(int64(F) - int64(4), int64(F));
testCase.verifyEqual(largeSpace.Range, 4);
testCase.verifyFalse(largeSpace.contains(unsafeInt64));
end

function testContainsAndProjectValidationPaths(testCase)
space = sbso.space.IntegerBoxSpace([-2 -2], [2 2]);

testCase.verifyFalse(space.contains([0 1i]));
testCase.verifyError(@() space.project([0 1i]), ...
    'SBSO:IntegerBoxSpace:InvalidDecisionVector');
testCase.verifyError(@() space.project([0 NaN]), ...
    'SBSO:IntegerBoxSpace:NonFiniteDecision');
testCase.verifyError(@() space.project([0 Inf]), ...
    'SBSO:IntegerBoxSpace:NonFiniteDecision');
testCase.verifyError(@() space.project([0 1 2]), ...
    'SBSO:IntegerBoxSpace:InvalidDecisionDimension');
testCase.verifyEqual(space.project([realmax -realmax]), [2 -2]);
end

function testEncodeValidationPaths(testCase)
space = sbso.space.IntegerBoxSpace([-2 0], [2 4]);
invalidPoints = { ...
    [0.5 2], ...
    [-3 2], ...
    [0 5], ...
    [0 1i], ...
    [0 1 2], ...
    [0 NaN], ...
    [0 Inf]};

for i = 1:numel(invalidPoints)
    testCase.verifyError(@() space.encode(invalidPoints{i}), ...
        'SBSO:IntegerBoxSpace:EncodeOutOfBounds');
end
end

function testDecodeValidationPaths(testCase)
space = sbso.space.IntegerBoxSpace([-2 0], [2 4]);

testCase.verifyError(@() space.decode([-1e-9 0.5]), ...
    'SBSO:IntegerBoxSpace:DecodeOutOfBounds');
testCase.verifyError(@() space.decode([0.5 1 + 1e-9]), ...
    'SBSO:IntegerBoxSpace:DecodeOutOfBounds');
testCase.verifyError(@() space.decode([0 0.5 1]), ...
    'SBSO:IntegerBoxSpace:InvalidDecisionDimension');
testCase.verifyError(@() space.decode([0 NaN]), ...
    'SBSO:IntegerBoxSpace:NonFiniteDecision');
testCase.verifyError(@() space.decode([0 Inf]), ...
    'SBSO:IntegerBoxSpace:NonFiniteDecision');
testCase.verifyError(@() space.decode([0 1i]), ...
    'SBSO:IntegerBoxSpace:InvalidDecisionVector');
end

function testSampleCountValidationPaths(testCase)
space = sbso.space.IntegerBoxSpace(-2, 2);
invalidCounts = {-1, 1.5, NaN, Inf, 1 + 1i, [1 2]};

for i = 1:numel(invalidCounts)
    testCase.verifyError(@() space.sample(invalidCounts{i}, 1), ...
        'SBSO:IntegerBoxSpace:InvalidSampleCount');
end
end

function testRngInputAndSeedValidationPaths(testCase)
space = sbso.space.IntegerBoxSpace([-2 0], [2 4]);
invalidSeeds = {-1, 1.5, 2^32, NaN, Inf, 1 + 1i};

for i = 1:numel(invalidSeeds)
    testCase.verifyError(@() space.sample(2, invalidSeeds{i}), ...
        'SBSO:IntegerBoxSpace:InvalidSeed');
end

testCase.verifyError(@() space.sample(2, struct()), ...
    'SBSO:IntegerBoxSpace:UnsupportedRNGInput');

X = space.sample(4);
testCase.verifySize(X, [4 2]);
testCase.verifyTrue(all(arrayfun( ...
    @(i) space.contains(X(i, :)), (1:size(X, 1)).')));
end
