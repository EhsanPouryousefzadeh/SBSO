function tests = testBBOBNoisyDeterministicKernel
%TESTBBOBNOISYDETERMINISTICKERNEL Historical deterministic kernel tests.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
originalPath = path();
originalRng = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRng));
addpath(fullfile(localRepoRoot(), 'examples', 'bbobNoisy'));
addpath(fileparts(mfilename('fullpath')));
end

function testReferenceProvenanceAndCoverage(testCase)
fixture = bbobNoisyHistoricalReference();
extended = bbobNoisyExtendedHistoricalReference();

verifyEqual(testCase, fixture.Source, "historical bboball15.03");
verifyEqual(testCase, fixture.SourceFile, "matlab/benchmarksnoisy.m");
verifyEqual(testCase, strlength(fixture.SourceFileSHA256), 64);
verifyEqual(testCase, strlength(fixture.ArchiveSHA256), 64);
verifyEqual(testCase, fixture.Dimensions, [2, 5, 10], 'AbsTol', 0);
verifyEqual(testCase, fixture.InstanceIds, [1, 41], 'AbsTol', 0);
verifyEqual(testCase, numel(fixture.PointLabels), 6);
verifyEqual(testCase, numel(fixture.Records), 18);
verifyEqual(testCase, extended.Source, "historical bboball15.03");
verifyEqual(testCase, extended.SourceFile, "matlab/benchmarksnoisy.m");
verifyEqual(testCase, extended.SourceFileSHA256, ...
    fixture.SourceFileSHA256);
verifyEqual(testCase, extended.Dimensions, [3, 20, 40], 'AbsTol', 0);
verifyEqual(testCase, extended.InstanceIds, [1, 41], 'AbsTol', 0);
verifyEqual(testCase, numel(extended.Records), 18);
end

function testAcceptedDimensionsAndFunctionMapping(testCase)
functionIds = 101:130;
dimensions = [2, 3, 5, 10, 20, 40];

for functionIndex = 1:numel(functionIds)
    functionId = functionIds(functionIndex);
    [family, baseSeed] = localExpectedFamilySeed(functionId);
    for dimension = dimensions
        instance = makeBBOBNoisyInstance( ...
            functionId, dimension, 1);
        verifyEqual(testCase, instance.FunctionId, ...
            functionId, 'AbsTol', 0);
        verifyEqual(testCase, instance.Family, family);
        verifyEqual(testCase, instance.Dimension, dimension, 'AbsTol', 0);
        verifyEqual(testCase, instance.StructuralSeed, ...
            baseSeed + 10000, 'AbsTol', 0);
        verifyEqual(testCase, instance.LowerBound, ...
            -5 * ones(1, dimension), 'AbsTol', 0);
        verifyEqual(testCase, instance.UpperBound, ...
            5 * ones(1, dimension), 'AbsTol', 0);
    end
end
end

function testInvalidConstructionInputsAreRejected(testCase)
invalidFunctionIds = {100, 131, 101.5, NaN, Inf, ...
    101 + 1i, "101"};
for index = 1:numel(invalidFunctionIds)
    verifyError(testCase, ...
        @() makeBBOBNoisyInstance(invalidFunctionIds{index}, 2, 1), ...
        'SBSO:BBOBNoisy:InvalidFunctionId');
end

invalidDimensions = {1, 4, 30, 2.5, NaN, Inf, 2 + 1i, "2"};
for index = 1:numel(invalidDimensions)
    verifyError(testCase, ...
        @() makeBBOBNoisyInstance(101, invalidDimensions{index}, 1), ...
        'SBSO:BBOBNoisy:InvalidDimension');
end

invalidInstances = {0, -1, 1.5, NaN, Inf, 1 + 1i, "1", 214749};
for index = 1:numel(invalidInstances)
    verifyError(testCase, ...
        @() makeBBOBNoisyInstance(101, 2, invalidInstances{index}), ...
        'SBSO:BBOBNoisy:InvalidInstanceId');
end
end

function testStructuralReplayAndCallerRngIsolation(testCase)
rng(7219, 'twister');
stateBefore = rng();

for functionId = 101:130
    for dimension = [2, 3, 5, 10, 20, 40]
        for instanceId = [1, 41]
            first = makeBBOBNoisyInstance( ...
                functionId, dimension, instanceId);
            second = makeBBOBNoisyInstance( ...
                functionId, dimension, instanceId);
            verifyEqual(testCase, first, second);
            evaluateBBOBNoisyDeterministic(first, ...
                linspace(-3.5, 3.5, dimension));
        end
    end
end

verifyEqual(testCase, rng(), stateBefore);
end

function testHistoricalXOptFOptAndRotation(testCase)
fixture = bbobNoisyHistoricalReference();

for recordIndex = 1:numel(fixture.Records)
    record = fixture.Records(recordIndex);
    for functionId = record.FunctionIds
        instance = makeBBOBNoisyInstance( ...
            functionId, record.Dimension, record.InstanceId);
        verifyEqual(testCase, instance.XOpt, record.XOpt, 'AbsTol', 0);
        verifyEqual(testCase, instance.FOpt, record.FOpt, 'AbsTol', 0);
        if record.Family == "f8f2"
            verifyEqual(testCase, instance.Rotation, ...
                record.Rotation, 'AbsTol', 0);
            verifyEqual(testCase, instance.Rotation' * instance.Rotation, ...
                eye(record.Dimension), 'AbsTol', 1e-14);
        else
            verifyEmpty(testCase, instance.Rotation);
            verifyEmpty(testCase, instance.LinearTransform);
        end
    end
end
end

function testNoiseVariantsShareHistoricalStructure(testCase)
groups = { ...
    [101, 102, 103], [107, 108, 109], ...
    [104, 105, 106], [110, 111, 112], ...
    [113, 114, 115], [116, 117, 118], [119, 120, 121], ...
    [122, 123, 124], [125, 126, 127], [128, 129, 130]};

for groupIndex = 1:numel(groups)
    ids = groups{groupIndex};
    for dimension = [2, 3, 5, 10, 20, 40]
        baseline = makeBBOBNoisyInstance(ids(1), dimension, 41);
        for functionId = ids(2:end)
            candidate = makeBBOBNoisyInstance(functionId, dimension, 41);
            verifyEqual(testCase, candidate.Family, baseline.Family);
            verifyEqual(testCase, candidate.StructuralSeed, ...
                baseline.StructuralSeed, 'AbsTol', 0);
            verifyEqual(testCase, candidate.XOpt, baseline.XOpt, 'AbsTol', 0);
            verifyEqual(testCase, candidate.FOpt, baseline.FOpt, 'AbsTol', 0);
            verifyEqual(testCase, candidate.Rotation, ...
                baseline.Rotation, 'AbsTol', 0);
            verifyEqual(testCase, candidate.LinearTransform, ...
                baseline.LinearTransform, 'AbsTol', 0);
        end
    end
end
end

function testSphereHistoricalReferenceValues(testCase)
localVerifyFamilyRecords(testCase, "sphere");
end

function testRosenbrockHistoricalReferenceValues(testCase)
localVerifyFamilyRecords(testCase, "rosenbrock");
end

function testF8F2HistoricalReferenceValues(testCase)
localVerifyFamilyRecords(testCase, "f8f2");
end

function testExtendedHistoricalReferenceValues(testCase)
fixture = bbobNoisyExtendedHistoricalReference();

for recordIndex = 1:numel(fixture.Records)
    record = fixture.Records(recordIndex);
    for functionId = record.FunctionIds
        instance = makeBBOBNoisyInstance( ...
            functionId, record.Dimension, record.InstanceId);
        verifyEqual(testCase, instance.FOpt, record.FOpt, 'AbsTol', 0);

        for probeIndex = 1:size(record.XOptProbes, 1)
            coordinate = record.XOptProbes(probeIndex, 1);
            verifyEqual(testCase, instance.XOpt(coordinate), ...
                record.XOptProbes(probeIndex, 2), 'AbsTol', 0);
        end

        for probeIndex = 1:size(record.RotationProbes, 1)
            row = record.RotationProbes(probeIndex, 1);
            column = record.RotationProbes(probeIndex, 2);
            verifyEqual(testCase, instance.Rotation(row, column), ...
                record.RotationProbes(probeIndex, 3), 'AbsTol', 1e-15);
        end

        actualRaw = zeros(size(record.RawLandscape));
        actualPenalty = zeros(size(record.BoundaryPenalty));
        actualShifted = zeros(size(record.ShiftedValue));
        for pointIndex = 1:size(record.DecisionVectors, 2)
            components = evaluateBBOBNoisyDeterministic( ...
                instance, record.DecisionVectors(:, pointIndex));
            actualRaw(pointIndex) = components.rawLandscape;
            actualPenalty(pointIndex) = components.boundaryPenalty;
            actualShifted(pointIndex) = components.shiftedValue;
        end

        verifyEqual(testCase, actualPenalty, record.BoundaryPenalty, ...
            'AbsTol', 0);
        verifyEqual(testCase, actualRaw, record.RawLandscape, ...
            'AbsTol', fixture.ValueAbsTolerance, ...
            'RelTol', fixture.ValueRelTolerance);
        verifyEqual(testCase, actualShifted, record.ShiftedValue, ...
            'AbsTol', fixture.ValueAbsTolerance, ...
            'RelTol', fixture.ValueRelTolerance);
    end
end
end

function testPublishedSquaredBoundaryPenalty(testCase)
instance = makeBBOBNoisyInstance(101, 2, 1);
inside = evaluateBBOBNoisyDeterministic(instance, [5; -5]);
outside = evaluateBBOBNoisyDeterministic(instance, [7; -8]);

verifyEqual(testCase, inside.boundaryPenalty, 0, 'AbsTol', 0);
verifyEqual(testCase, outside.boundaryPenalty, ...
    100 * ((7 - 5)^2 + (8 - 5)^2), 'AbsTol', 0);
verifyEqual(testCase, outside.shiftedValue, ...
    outside.rawLandscape + outside.boundaryPenalty + outside.fopt, ...
    'AbsTol', 0);
end

function testRawLandscapeAtStructuralOptimum(testCase)
for dimension = [2, 3, 5, 10, 20, 40]
    for instanceId = [1, 41]
        for functionId = 101:130
            instance = makeBBOBNoisyInstance( ...
                functionId, dimension, instanceId);
            components = evaluateBBOBNoisyDeterministic( ...
                instance, instance.XOpt);
            verifyEqual(testCase, components.rawLandscape, 0, 'AbsTol', 0);
            verifyEqual(testCase, components.boundaryPenalty, 0, 'AbsTol', 0);
            verifyEqual(testCase, components.shiftedValue, ...
                instance.FOpt, 'AbsTol', 0);
        end
    end
end
end

function testEvaluationInputValidation(testCase)
instance = makeBBOBNoisyInstance(101, 2, 1);
invalidDecisions = {[1, 2, 3], [1, NaN], [1, Inf], ...
    [1, 2i], "invalid", struct()};
for index = 1:numel(invalidDecisions)
    verifyError(testCase, ...
        @() evaluateBBOBNoisyDeterministic( ...
            instance, invalidDecisions{index}), ...
        'SBSO:BBOBNoisy:InvalidDecision');
end

missingField = rmfield(instance, 'XOpt');
verifyError(testCase, ...
    @() evaluateBBOBNoisyDeterministic(missingField, [0, 0]), ...
    'SBSO:BBOBNoisy:InvalidInstance');

inconsistentFamily = instance;
inconsistentFamily.Family = "f8f2";
verifyError(testCase, ...
    @() evaluateBBOBNoisyDeterministic(inconsistentFamily, [0, 0]), ...
    'SBSO:BBOBNoisy:InvalidInstance');
end

function testProductionCodeHasNoNoiseOrHistoricalRuntimeDependency(testCase)
exampleDirectory = fullfile(localRepoRoot(), 'examples', 'bbobNoisy');
productionFiles = [ ...
    "makeBBOBNoisyInstance.m"; ...
    "buildBBOBNoisyStructure.m"; ...
    "bbobNoisyMonotoneTransform.m"; ...
    "evaluateBBOBNoisyDeterministic.m"];

for index = 1:numel(productionFiles)
    sourcePath = fullfile(exampleDirectory, productionFiles(index));
    source = lower(localExecutableSource(sourcePath));
    verifyEmpty(testCase, regexp(source, '\<rand\s*\(', 'once'));
    verifyEmpty(testCase, regexp(source, '\<randn\s*\(', 'once'));
    verifyEmpty(testCase, regexp(source, '\<rng\s*\(', 'once'));
    verifyEmpty(testCase, regexp(source, '\<randstream\>', 'once'));
    verifyFalse(testCase, contains(source, 'benchmarksnoisy'));
    verifyFalse(testCase, contains(source, 'fgeneric'));
    verifyFalse(testCase, contains(source, 'addpath'));
    verifyFalse(testCase, contains(source, 'sbso.'));
end
end

function localVerifyFamilyRecords(testCase, family)
fixture = bbobNoisyHistoricalReference();
records = fixture.Records([fixture.Records.Family] == family);

for recordIndex = 1:numel(records)
    record = records(recordIndex);
    for functionId = record.FunctionIds
        instance = makeBBOBNoisyInstance( ...
            functionId, record.Dimension, record.InstanceId);
        actualRaw = zeros(1, size(record.DecisionVectors, 2));
        actualPenalty = zeros(size(actualRaw));
        actualShifted = zeros(size(actualRaw));

        for pointIndex = 1:size(record.DecisionVectors, 2)
            components = evaluateBBOBNoisyDeterministic( ...
                instance, record.DecisionVectors(:, pointIndex));
            actualRaw(pointIndex) = components.rawLandscape;
            actualPenalty(pointIndex) = components.boundaryPenalty;
            actualShifted(pointIndex) = components.shiftedValue;
            verifyGreaterThanOrEqual(testCase, ...
                components.rawLandscape, 0);
        end

        verifyEqual(testCase, actualPenalty, ...
            record.BoundaryPenalty, 'AbsTol', 0);
        verifyEqual(testCase, actualRaw, record.RawLandscape, ...
            'AbsTol', fixture.ValueAbsTolerance, ...
            'RelTol', fixture.ValueRelTolerance);
        verifyEqual(testCase, actualShifted, record.ShiftedValue, ...
            'AbsTol', fixture.ValueAbsTolerance, ...
            'RelTol', fixture.ValueRelTolerance);
    end
end
end

function source = localExecutableSource(sourcePath)
text = fileread(sourcePath);
lines = regexp(text, '\r\n|\n|\r', 'split');
keep = true(size(lines));
for index = 1:numel(lines)
    keep(index) = ~startsWith(strtrim(lines{index}), '%');
end
source = strjoin(lines(keep), newline);
end

function [family, baseSeed] = localExpectedFamilySeed(functionId)
if any(functionId == [101:103, 107:109])
    family = "sphere";
    baseSeed = 1;
elseif any(functionId == [104:106, 110:112])
    family = "rosenbrock";
    baseSeed = 8;
elseif any(functionId == 113:115)
    family = "step-ellipsoid";
    baseSeed = 7;
elseif any(functionId == 116:118)
    family = "rotated-ellipsoid";
    baseSeed = 10;
elseif any(functionId == 119:121)
    family = "different-powers";
    baseSeed = 14;
elseif any(functionId == 122:124)
    family = "schaffer-f7";
    baseSeed = 17;
elseif any(functionId == 125:127)
    family = "f8f2";
    baseSeed = 19;
else
    family = "gallagher-101";
    baseSeed = 21;
end
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
