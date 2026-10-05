function tests = testBBOBNoisyMissingFamilies
%TESTBBOBNOISYMISSINGFAMILIES Verify the completed historical family set.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
originalRng = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRng));
addpath(fullfile(repoRoot, 'src'));
addpath(fullfile(repoRoot, 'examples', 'bbobNoisy'));
addpath(fileparts(mfilename('fullpath')));
end

function testReferenceProvenanceAndCoverage(testCase)
fixture = bbobNoisyMissingFamiliesHistoricalReference();

verifyEqual(testCase, fixture.Source, "historical bboball15.03");
verifyEqual(testCase, fixture.SourceFile, "matlab/benchmarksnoisy.m");
verifyEqual(testCase, fixture.SourceFileSHA256, ...
    "9852FDD3FDE0C6BBB39D269B2875D5E4B8523254389A68E282CB4E6428D18210");
verifyEqual(testCase, fixture.ArchiveSHA256, ...
    "79A271378EEC0DC30E8A467703F40B613A009CFEF4DC32A959B6EFDEF658CE04");
verifyEqual(testCase, fixture.Dimensions, [2, 3, 5, 10, 20, 40]);
verifyEqual(testCase, fixture.InstanceIds, [1, 41]);
verifyEqual(testCase, numel(fixture.Records), 60);

families = [ ...
    "step-ellipsoid", "rotated-ellipsoid", "different-powers", ...
    "schaffer-f7", "gallagher-101"];
for family = families
    records = fixture.Records([fixture.Records.Family] == family);
    verifyEqual(testCase, numel(records), 12);
    verifyEqual(testCase, unique([records.Dimension]), fixture.Dimensions);
    verifyEqual(testCase, unique([records.InstanceId]), fixture.InstanceIds);
end
end

function testCompleteDispatchFamiliesSeedsAndDimensions(testCase)
dimensions = [2, 3, 5, 10, 20, 40];
noiseModels = ["gaussian", "uniform", "seldom-cauchy"];

for functionId = 101:130
    [expectedFamily, expectedSeed] = localExpectedFamilySeed(functionId);
    specification = bbobNoisySpecification(functionId, 2);
    verifyEqual(testCase, specification.FunctionFamily, expectedFamily);
    verifyEqual(testCase, specification.NoiseModel, ...
        noiseModels(mod(functionId - 101, 3) + 1));

    if functionId <= 106
        verifyEqual(testCase, specification.NoiseStrength, "moderate");
    else
        verifyEqual(testCase, specification.NoiseStrength, "severe");
    end

    for dimension = dimensions
        instance = makeBBOBNoisyInstance(functionId, dimension, 1);
        verifyEqual(testCase, instance.Family, expectedFamily);
        verifyEqual(testCase, instance.StructuralSeed, ...
            expectedSeed + 10000, 'AbsTol', 0);
        components = evaluateBBOBNoisyDeterministic( ...
            instance, linspace(-3.5, 3.5, dimension));
        verifyTrue(testCase, isfinite(components.rawLandscape));
        verifyGreaterThanOrEqual(testCase, components.rawLandscape, 0);
    end
end

invalidIds = {100, 131, 101.5, NaN, Inf, 101 + 1i, "101"};
for index = 1:numel(invalidIds)
    verifyError(testCase, ...
        @() bbobNoisySpecification(invalidIds{index}, 2), ...
        'SBSO:BBOBNoisy:InvalidFunctionId');
    verifyError(testCase, ...
        @() makeBBOBNoisyInstance(invalidIds{index}, 2, 1), ...
        'SBSO:BBOBNoisy:InvalidFunctionId');
end
end

function testHistoricalStructureAndLandscapeValues(testCase)
fixture = bbobNoisyMissingFamiliesHistoricalReference();

for recordIndex = 1:numel(fixture.Records)
    record = fixture.Records(recordIndex);
    instance = makeBBOBNoisyInstance( ...
        record.FunctionIds(1), record.Dimension, record.InstanceId);

    verifyEqual(testCase, instance.FOpt, record.FOpt, 'AbsTol', 0);
    localVerifyVectorProbes(testCase, instance.XOpt, ...
        record.XOptProbes, 0);
    localVerifyMatrixProbes(testCase, instance.Rotation, ...
        record.RotationProbes, 1e-15);
    localVerifyMatrixProbes(testCase, instance.LinearTransform, ...
        record.LinearTransformProbes, 1e-15);

    if record.FamilyVectorName ~= ""
        vector = instance.FamilyData.(record.FamilyVectorName);
        localVerifyVectorProbes(testCase, vector, ...
            record.FamilyVectorProbes, 0);
    end
    if record.FamilyScalarName ~= ""
        verifyEqual(testCase, ...
            instance.FamilyData.(record.FamilyScalarName), ...
            record.FamilyScalarValue, 'AbsTol', 0);
    end

    for pointIndex = 1:size(record.DecisionVectors, 2)
        components = evaluateBBOBNoisyDeterministic( ...
            instance, record.DecisionVectors(:, pointIndex));
        verifyEqual(testCase, components.rawLandscape, ...
            record.RawLandscape(pointIndex), ...
            'AbsTol', fixture.ValueAbsTolerance, ...
            'RelTol', fixture.ValueRelTolerance);
        verifyEqual(testCase, components.boundaryPenalty, ...
            record.BoundaryPenalty(pointIndex), 'AbsTol', 0);
        verifyEqual(testCase, components.shiftedValue, ...
            record.RawLandscape(pointIndex) + ...
            record.BoundaryPenalty(pointIndex) + record.FOpt, ...
            'AbsTol', fixture.ValueAbsTolerance, ...
            'RelTol', fixture.ValueRelTolerance);
        verifyGreaterThanOrEqual(testCase, components.rawLandscape, 0);
    end

    optimum = evaluateBBOBNoisyDeterministic(instance, instance.XOpt);
    verifyEqual(testCase, optimum.rawLandscape, ...
        record.OptimumRawLandscape, ...
        'AbsTol', fixture.ValueAbsTolerance, ...
        'RelTol', fixture.ValueRelTolerance);
    verifyEqual(testCase, optimum.boundaryPenalty, 0, 'AbsTol', 0);
end
end

function testGallagherStructuralEvidence(testCase)
fixture = bbobNoisyMissingFamiliesHistoricalReference();
records = fixture.Records( ...
    [fixture.Records.Family] == "gallagher-101");

for recordIndex = 1:numel(records)
    record = records(recordIndex);
    instance = makeBBOBNoisyInstance( ...
        128, record.Dimension, record.InstanceId);
    data = instance.FamilyData;
    probes = record.GallagherProbes;

    localVerifyMatrixProbes(testCase, data.LocalPeakLocations, ...
        probes.LocalPeakLocationProbes, 0);
    localVerifyVectorProbes(testCase, data.ConditionPermutation, ...
        probes.ConditionPermutationProbes, 0);
    localVerifyMatrixProbes(testCase, data.AxisPermutations, ...
        probes.AxisPermutationProbes, 0);
    localVerifyVectorProbes(testCase, data.ConditionNumbers, ...
        probes.ConditionNumberProbes, 0);
    localVerifyMatrixProbes(testCase, data.PeakScales, ...
        probes.PeakScaleProbes, 0);
    localVerifyVectorProbes(testCase, data.PeakValues, ...
        probes.PeakValueProbes, 0);
    verifyEqual(testCase, data.PeakValues(1), 10, 'AbsTol', 0);
    verifyEqual(testCase, instance.Rotation * instance.XOpt, ...
        data.LocalPeakLocations(:, 1), 'AbsTol', 2e-13);
end

required = records(ismember([records.Dimension], [2, 10, 40]));
verifyEqual(testCase, unique([required.Dimension]), [2, 10, 40]);
verifyEqual(testCase, unique([required.InstanceId]), [1, 41]);
end

function testHistoricalStepRoundingRule(testCase)
instance = makeBBOBNoisyInstance(113, 5, 1);
preStepValues = [0.49, 0.51, -0.49, -0.51];

for value = preStepValues
    transformed = zeros(instance.Dimension, 1);
    transformed(1) = value;
    x = instance.XOpt + instance.LinearTransform \ transformed;
    components = evaluateBBOBNoisyDeterministic(instance, x);

    stepped = transformed;
    coarse = abs(stepped) > 0.5;
    stepped(coarse) = round(stepped(coarse));
    stepped(~coarse) = round(10 * stepped(~coarse)) / 10;
    stepped = instance.Rotation * stepped;
    expected = 0.1 * max(1e-4 * abs(value), ...
        instance.FamilyData.Scales' * stepped.^2);

    verifyEqual(testCase, components.rawLandscape, expected, ...
        'AbsTol', 1e-12, 'RelTol', 1e-14);
end
end

function testNoiseVariantsShareAllDeterministicStructure(testCase)
groups = { ...
    [113, 114, 115], ...
    [116, 117, 118], ...
    [119, 120, 121], ...
    [122, 123, 124], ...
    [128, 129, 130]};
structuralFields = { ...
    'Family', 'Dimension', 'InstanceId', 'StructuralSeed', ...
    'XOpt', 'FOpt', 'Scale', 'Rotation', 'LinearTransform', ...
    'FamilyData', 'LowerBound', 'UpperBound'};

for groupIndex = 1:numel(groups)
    functionIds = groups{groupIndex};
    for dimension = [2, 3, 5, 10, 20, 40]
        for instanceId = [1, 41]
            baseline = makeBBOBNoisyInstance( ...
                functionIds(1), dimension, instanceId);
            for functionId = functionIds(2:end)
                candidate = makeBBOBNoisyInstance( ...
                    functionId, dimension, instanceId);
                for fieldIndex = 1:numel(structuralFields)
                    field = structuralFields{fieldIndex};
                    verifyEqual(testCase, candidate.(field), ...
                        baseline.(field), 'AbsTol', 0);
                end
            end
        end
    end
end
end

function testCommonNoiseLayerAndReplay(testCase)
newIds = [113:124, 128:130];
expectedModels = repmat( ...
    ["gaussian", "uniform", "seldom-cauchy"], 1, 5);

rng(83621, 'twister');
stateBefore = rng();
for index = 1:numel(newIds)
    functionId = newIds(index);
    instance = makeBBOBNoisyInstance(functionId, 3, 41);
    x = [0.25, -0.5, 0.75];
    components = evaluateBBOBNoisyDeterministic(instance, x);
    specification = bbobNoisySpecification(functionId, 3);
    actualStream = RandStream('mt19937ar', 'Seed', 7000 + functionId);
    expectedStream = RandStream('mt19937ar', 'Seed', 7000 + functionId);
    expectedNoisyRaw = applyBBOBNoisyLaw( ...
        components.rawLandscape, specification, expectedStream);
    output = bbobNoisySimulator( ...
        x, struct('Stream', actualStream), instance);

    verifyEqual(testCase, specification.NoiseModel, expectedModels(index));
    verifyEqual(testCase, output.noisyRaw, expectedNoisyRaw, 'AbsTol', 0);
    verifyEqual(testCase, output.objective, expectedNoisyRaw + ...
        components.boundaryPenalty + components.fopt, 'AbsTol', 0);
    verifyEqual(testCase, actualStream.State, expectedStream.State);

    firstProblem = makeBBOBNoisyProblem(functionId, 3, 41, ...
        'GlobalSeed', 9321, 'RNGProtocolId', 'missing-family-replay');
    secondProblem = makeBBOBNoisyProblem(functionId, 3, 41, ...
        'GlobalSeed', 9321, 'RNGProtocolId', 'missing-family-replay');
    first = firstProblem.createEvaluationOracle().evaluate( ...
        x, 2, 'EvaluationId', 11);
    second = secondProblem.createEvaluationOracle().evaluate( ...
        x, 2, 'EvaluationId', 11);
    verifyEqual(testCase, first.MappedOutputs.objective, ...
        second.MappedOutputs.objective, 'AbsTol', 0);
    verifyEqual(testCase, first.RNGMetadata.seeds, ...
        second.RNGMetadata.seeds, 'AbsTol', 0);
end
verifyEqual(testCase, rng(), stateBefore);
end

function testPortableProvenanceAndStableVersions(testCase)
for functionId = [113, 116, 119, 122, 128]
    problem = makeBBOBNoisyProblem(functionId, 10, 41, ...
        'GlobalSeed', 617, 'RNGProtocolId', 'new-family-metadata');
    metadata = problem.Metadata;

    verifyTrue(testCase, isfield(metadata, 'familyData'));
    verifyEqual(testCase, metadata.functionId, functionId);
    verifyEqual(testCase, metadata.dimension, 10);
    verifyEqual(testCase, metadata.bbobInstanceId, 41);
    verifyEqual(testCase, metadata.historicalReference, "bboball15.03");
    verifyEqual(testCase, metadata.observationProtocolVersion, ...
        "rr-6869-three-law-v2");
    verifyEqual(testCase, metadata.implementationVersion, ...
        "sbso-bbob-noisy-v2");
    verifyEqual(testCase, metadata.simulatorVersion, ...
        "sbso-bbob-noisy-v2");
    verifyTrue(testCase, endsWith(problem.ProblemId, "-v2"));
    verifyEqual(testCase, problem.RNGManager.SeedMode, "evaluation");
    verifyTrue(testCase, problem.RNGManager.UseStreams);
end

legacy = makeBBOBNoisyProblem(101, 2, 1);
verifyFalse(testCase, isfield(legacy.Metadata, 'familyData'));
verifyEqual(testCase, legacy.ProblemId, ...
    "bbob-noisy-f101-d2-i1-gaussian-moderate-v2");
end

function testProductionSourceBoundary(testCase)
exampleDirectory = fullfile(localRepoRoot(), 'examples', 'bbobNoisy');
structuralFiles = { ...
    'makeBBOBNoisyInstance.m', ...
    'buildBBOBNoisyStructure.m', ...
    'bbobNoisyMonotoneTransform.m', ...
    'evaluateBBOBNoisyDeterministic.m'};

for index = 1:numel(structuralFiles)
    source = lower(localExecutableSource(fullfile( ...
        exampleDirectory, structuralFiles{index})));
    verifyEmpty(testCase, regexp(source, '\<rand\s*\(', 'once'));
    verifyEmpty(testCase, regexp(source, '\<randn\s*\(', 'once'));
    verifyEmpty(testCase, regexp(source, '\<randperm\s*\(', 'once'));
    verifyEmpty(testCase, regexp(source, '\<rng\s*\(', 'once'));
    verifyFalse(testCase, contains(source, 'benchmarksnoisy'));
    verifyFalse(testCase, contains(source, 'fgeneric'));
    verifyFalse(testCase, contains(source, 'coco-master'));
    verifyFalse(testCase, contains(source, 'addpath'));
    verifyEmpty(testCase, regexp(source, '[a-z]:[\\/]', 'once'));
end
end

function localVerifyVectorProbes(testCase, vector, probes, tolerance)
if isempty(probes)
    return;
end
positions = probes(:, 1);
actual = vector(positions);
verifyEqual(testCase, actual(:), probes(:, 2), ...
    'AbsTol', tolerance);
end

function localVerifyMatrixProbes(testCase, matrix, probes, tolerance)
if isempty(probes)
    verifyEmpty(testCase, matrix);
    return;
end
indices = sub2ind(size(matrix), probes(:, 1), probes(:, 2));
verifyEqual(testCase, matrix(indices), probes(:, 3), ...
    'AbsTol', tolerance);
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

function source = localExecutableSource(sourcePath)
text = fileread(sourcePath);
lines = regexp(text, '\r\n|\n|\r', 'split');
keep = true(size(lines));
for index = 1:numel(lines)
    keep(index) = ~startsWith(strtrim(lines{index}), '%');
end
source = strjoin(lines(keep), newline);
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
