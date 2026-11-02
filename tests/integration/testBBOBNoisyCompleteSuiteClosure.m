function tests = testBBOBNoisyCompleteSuiteClosure
%TESTBBOBNOISYCOMPLETESUITECLOSURE Verify complete reference-domain closure.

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

function testHistoricalFixtureUnionClosure(testCase)
fixtures = { ...
    bbobNoisyHistoricalReference(), ...
    bbobNoisyExtendedHistoricalReference(), ...
    bbobNoisyMissingFamiliesHistoricalReference()};
expectedFamilies = [ ...
    "sphere", "rosenbrock", "step-ellipsoid", ...
    "rotated-ellipsoid", "different-powers", "schaffer-f7", ...
    "f8f2", "gallagher-101"];
expectedDimensions = [2, 3, 5, 10, 20, 40];
expectedInstances = [1, 41];
expectedKeys = localExpectedReferenceKeys( ...
    expectedFamilies, expectedDimensions, expectedInstances);

numRecords = sum(cellfun(@(fixture) numel(fixture.Records), fixtures));
actualKeys = strings(numRecords, 1);
sources = strings(size(fixtures));
sourceFiles = strings(size(fixtures));
sourceHashes = strings(size(fixtures));
archiveHashes = strings(size(fixtures));
hasArchiveHash = false(size(fixtures));
nextKey = 1;

for fixtureIndex = 1:numel(fixtures)
    fixture = fixtures{fixtureIndex};
    sources(fixtureIndex) = fixture.Source;
    sourceFiles(fixtureIndex) = fixture.SourceFile;
    sourceHashes(fixtureIndex) = fixture.SourceFileSHA256;
    if isfield(fixture, 'ArchiveSHA256')
        hasArchiveHash(fixtureIndex) = true;
        archiveHashes(fixtureIndex) = fixture.ArchiveSHA256;
    end

    for recordIndex = 1:numel(fixture.Records)
        record = fixture.Records(recordIndex);
        actualKeys(nextKey) = localReferenceCellKey( ...
            record.Family, record.Dimension, record.InstanceId);
        nextKey = nextKey + 1;

        verifyTrue(testCase, ismember(record.Family, expectedFamilies));
        verifyTrue(testCase, ismember(record.Dimension, expectedDimensions));
        verifyTrue(testCase, ismember(record.InstanceId, expectedInstances));
        verifyTrue(testCase, isnumeric(record.FOpt) && ...
            isscalar(record.FOpt) && isfinite(record.FOpt));
        verifyNotEmpty(testCase, record.RawLandscape);
        if isfield(record, 'XOpt')
            verifySize(testCase, record.XOpt, [record.Dimension, 1]);
        else
            verifyNotEmpty(testCase, record.XOptProbes);
        end
    end
end

verifyEqual(testCase, numRecords, 96);
verifyEqual(testCase, numel(unique(actualKeys)), 96);
verifyEqual(testCase, sort(actualKeys), sort(expectedKeys));
verifyEqual(testCase, unique(sources), "historical bboball15.03");
verifyEqual(testCase, unique(sourceFiles), "matlab/benchmarksnoisy.m");
verifyEqual(testCase, unique(sourceHashes), ...
    "9852FDD3FDE0C6BBB39D269B2875D5E4B8523254389A68E282CB4E6428D18210");
verifyEqual(testCase, unique(archiveHashes(hasArchiveHash)), ...
    "79A271378EEC0DC30E8A467703F40B613A009CFEF4DC32A959B6EFDEF658CE04");
end

function testCanonicalFunctionAndNoiseClosure(testCase)
manifest = localFamilyManifest();
supportedIds = sort([manifest.FunctionIds]);
dimensions = [2, 3, 5, 10, 20, 40];
noiseModels = ["gaussian", "uniform", "seldom-cauchy"];

verifyEqual(testCase, supportedIds, 101:130);
verifyEqual(testCase, numel(unique(supportedIds)), 30);
verifyEqual(testCase, numel(manifest), 8);

for functionId = supportedIds
    [family, baseSeed] = localExpectedFamilySeed(functionId, manifest);
    for dimension = dimensions
        specification = bbobNoisySpecification(functionId, dimension);
        instance = makeBBOBNoisyInstance(functionId, dimension, 1);
        verifyEqual(testCase, specification.FunctionFamily, family);
        verifyEqual(testCase, instance.Family, family);
        verifyEqual(testCase, specification.NoiseModel, ...
            noiseModels(mod(functionId - 101, 3) + 1));
        verifyEqual(testCase, instance.StructuralSeed, ...
            baseSeed + 10000, 'AbsTol', 0);
        if functionId <= 106
            verifyEqual(testCase, specification.NoiseStrength, "moderate");
        else
            verifyEqual(testCase, specification.NoiseStrength, "severe");
        end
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

function testNoiseTripletStructuralClosure(testCase)
triplets = reshape(101:130, 3, 10).';
dimensions = [2, 3, 5, 10, 20, 40];
instanceIds = [1, 41];
expectedModels = ["gaussian", "uniform", "seldom-cauchy"];
structuralFields = { ...
    'Family', 'Dimension', 'InstanceId', 'StructuralSeed', ...
    'XOpt', 'FOpt', 'Scale', 'Rotation', 'LinearTransform', ...
    'FamilyData', 'LowerBound', 'UpperBound'};
verifiedCells = 0;

for tripletIndex = 1:size(triplets, 1)
    functionIds = triplets(tripletIndex, :);
    for dimension = dimensions
        for instanceId = instanceIds
            baseline = makeBBOBNoisyInstance( ...
                functionIds(1), dimension, instanceId);
            for memberIndex = 1:numel(functionIds)
                functionId = functionIds(memberIndex);
                candidate = makeBBOBNoisyInstance( ...
                    functionId, dimension, instanceId);
                specification = bbobNoisySpecification( ...
                    functionId, dimension);
                verifyEqual(testCase, specification.NoiseModel, ...
                    expectedModels(memberIndex));
                for fieldIndex = 1:numel(structuralFields)
                    field = structuralFields{fieldIndex};
                    verifyEqual(testCase, candidate.(field), ...
                        baseline.(field), 'AbsTol', 0);
                end
            end
            verifiedCells = verifiedCells + 1;
        end
    end
end

verifyEqual(testCase, verifiedCells, 120);
end

function testCompleteProblemGridOracleReplayAndCompatibility(testCase)
functionIds = 101:130;
dimensions = [2, 3, 5, 10, 20, 40];
instanceIds = [1, 41];
manifest = localFamilyManifest();
numConfigurations = numel(functionIds) * numel(dimensions) * ...
    numel(instanceIds);
problemIds = strings(numConfigurations, 1);
simulatorIdentities = strings(numConfigurations, 1);
compatibilityKeys = strings(numConfigurations, 1);
configurationKeys = strings(numConfigurations, 1);
globalSeed = 314159;
rngProtocolId = "bbob-noisy-complete-suite-closure-v1";
evaluationId = 37;

originalState = rng();
rngCleanup = onCleanup(@() rng(originalState));
rng(95173, 'twister');
rand(1, 17);
stateBefore = rng();
configurationIndex = 0;

for functionId = functionIds
    [expectedFamily, baseSeed] = ...
        localExpectedFamilySeed(functionId, manifest);
    for dimension = dimensions
        x = localActivePoint(dimension);
        for instanceId = instanceIds
            configurationIndex = configurationIndex + 1;
            configurationKeys(configurationIndex) = string(sprintf( ...
                'f%d|D%d|I%d', functionId, dimension, instanceId));

            instance = makeBBOBNoisyInstance( ...
                functionId, dimension, instanceId);
            specification = bbobNoisySpecification(functionId, dimension);
            components = evaluateBBOBNoisyDeterministic(instance, x);
            firstProblem = makeBBOBNoisyProblem( ...
                functionId, dimension, instanceId, ...
                'GlobalSeed', globalSeed, ...
                'RNGProtocolId', rngProtocolId);
            secondProblem = makeBBOBNoisyProblem( ...
                functionId, dimension, instanceId, ...
                'GlobalSeed', globalSeed, ...
                'RNGProtocolId', rngProtocolId);

            localVerifyProblemContract(testCase, firstProblem, instance, ...
                specification, expectedFamily, baseSeed, instanceId);
            verifyGreaterThanOrEqual(testCase, ...
                components.rawLandscape, 1e-8);
            verifyEqual(testCase, firstProblem.ProblemId, ...
                secondProblem.ProblemId);
            verifyEqual(testCase, firstProblem.Simulator.Name, ...
                secondProblem.Simulator.Name);

            firstResult = firstProblem.createEvaluationOracle().evaluate( ...
                x, 1, 'EvaluationId', evaluationId);
            secondResult = secondProblem.createEvaluationOracle().evaluate( ...
                x, 1, 'EvaluationId', evaluationId);
            localVerifySingleReplicationResult( ...
                testCase, firstResult, firstProblem, evaluationId);
            verifyEqual(testCase, firstResult.RNGMetadata.seeds, ...
                secondResult.RNGMetadata.seeds, 'AbsTol', 0);
            verifyEqual(testCase, firstResult.MappedOutputs.objective, ...
                secondResult.MappedOutputs.objective, 'AbsTol', 0);
            verifyEqual(testCase, firstResult.objectiveEstimate(), ...
                secondResult.objectiveEstimate(), 'AbsTol', 0);

            batch = sbso.archive.EvaluationBatch(firstResult);
            problemIds(configurationIndex) = firstProblem.ProblemId;
            simulatorIdentities(configurationIndex) = ...
                string(firstProblem.Simulator.Name) + "|" + ...
                string(firstProblem.Simulator.Metadata.simulatorVersion);
            compatibilityKeys(configurationIndex) = batch.CompatibilityKey;
        end
    end
end

verifyEqual(testCase, configurationIndex, 360);
verifyEqual(testCase, numel(unique(configurationKeys)), 360);
verifyEqual(testCase, numel(unique(problemIds)), 360);
verifyEqual(testCase, numel(unique(simulatorIdentities)), 360);
verifyEqual(testCase, numel(unique(compatibilityKeys)), 360);
localVerifyGlobalSeedCompatibility(testCase, rngProtocolId);
verifyEqual(testCase, rng(), stateBefore);
clear rngCleanup;
end

function testStructuralAndSimulationRngSeparation(testCase)
functionIds = [101, 113, 122, 128];
dimensions = [2, 10, 40];
instanceIds = [1, 41];
structuralFields = { ...
    'structuralSeed', 'xopt', 'fopt', 'scale', ...
    'rotation', 'linearTransform'};

for functionId = functionIds
    for dimension = dimensions
        for instanceId = instanceIds
            first = makeBBOBNoisyProblem( ...
                functionId, dimension, instanceId, 'GlobalSeed', 1);
            second = makeBBOBNoisyProblem( ...
                functionId, dimension, instanceId, 'GlobalSeed', 987654);
            for fieldIndex = 1:numel(structuralFields)
                field = structuralFields{fieldIndex};
                verifyEqual(testCase, first.Metadata.(field), ...
                    second.Metadata.(field), 'AbsTol', 0);
            end
            verifyEqual(testCase, isfield(first.Metadata, 'familyData'), ...
                isfield(second.Metadata, 'familyData'));
            if isfield(first.Metadata, 'familyData')
                verifyEqual(testCase, first.Metadata.familyData, ...
                    second.Metadata.familyData, 'AbsTol', 0);
            end
            verifyEqual(testCase, first.ProblemId, second.ProblemId);
            verifyEqual(testCase, first.Simulator.Name, ...
                second.Simulator.Name);
            verifyNotEqual(testCase, ...
                first.Metadata.simulationGlobalSeed, ...
                second.Metadata.simulationGlobalSeed);
        end
    end
end
end

function testProductionAndHistoricalRuntimeBoundaries(testCase)
repoRoot = localRepoRoot();
exampleDirectory = fullfile(repoRoot, 'examples', 'bbobNoisy');
productionFiles = dir(fullfile(exampleDirectory, '*.m'));
allSource = "";

for index = 1:numel(productionFiles)
    sourcePath = fullfile(productionFiles(index).folder, ...
        productionFiles(index).name);
    source = lower(localExecutableSource(sourcePath));
    allSource = allSource + newline + string(source);
    verifyEmpty(testCase, regexp(source, ...
        '\<addpath\s*\(', 'once'));
    verifyEmpty(testCase, regexp(source, ...
        '\<benchmarksnoisy\s*\(', 'once'));
    verifyEmpty(testCase, regexp(source, ...
        '\<fgeneric\s*\(', 'once'));
    if strcmp(productionFiles(index).name, ...
            'verifyBBOBNoisyOfficialSource.m')
        verifyEqual(testCase, numel(regexp(source, ...
            '\<system\s*\(', 'match')), 1);
        verifyNotEmpty(testCase, regexp(source, ...
            '\<system\s*\(\s*command\s*\)', 'once'));
        verifyEmpty(testCase, regexp(source, ...
            '\<(dos|unix|winopen)\s*\(', 'once'));
        gitArguments = regexp(source, ...
            ['\<localgitoutput\s*\(\s*(?:\.\.\.\s*)?', ...
             'repositoryroot\s*,\s*''([^'']+)''\s*\)'], 'tokens');
        verifyEqual(testCase, string([gitArguments{:}]), [ ...
            "rev-parse --verify head", ...
            "status --porcelain=v1 --untracked-files=all"]);
        verifyNotEmpty(testCase, regexp(source, ...
            ['\<command\s*=\s*sprintf\(\s*''git -c "%s" %s''\s*,', ...
             '\s*repositoryroot\s*,\s*arguments\s*\)\s*;'], 'once'));
    else
        verifyEmpty(testCase, regexp(source, ...
            '\<(system|dos|unix|winopen)\s*\(', 'once'));
    end
    verifyFalse(testCase, contains(source, 'coco-master'));
    verifyEmpty(testCase, regexp(source, '[a-z]:[\\/]', 'once'));
end

sourceWithoutExplicitDraws = regexprep(allSource, ...
    '\<randn?\s*\(\s*stream\s*\)', '');
verifyEmpty(testCase, regexp(sourceWithoutExplicitDraws, ...
    '\<randn?\s*\(', 'once'));
verifyEmpty(testCase, regexp(sourceWithoutExplicitDraws, ...
    '\<randperm\s*\(', 'once'));
verifyEmpty(testCase, regexp(sourceWithoutExplicitDraws, ...
    '\<rng\s*\(', 'once'));

testFiles = [ ...
    dir(fullfile(repoRoot, 'tests', 'integration', '*BBOB*.m')); ...
    dir(fullfile(repoRoot, 'tests', 'integration', 'bbobNoisy*.m'))];
for index = 1:numel(testFiles)
    testSource = fileread(fullfile( ...
        testFiles(index).folder, testFiles(index).name));
    verifyEmpty(testCase, regexp(testSource, ...
        '[A-Za-z]:[\\/]', 'once'));
end
end

function localVerifyProblemContract(testCase, problem, instance, ...
        specification, expectedFamily, baseSeed, instanceId)
dimension = instance.Dimension;
verifyClass(testCase, problem, 'sbso.core.Problem');
verifyEqual(testCase, problem.Metadata.functionId, instance.FunctionId);
verifyEqual(testCase, problem.Metadata.functionFamily, expectedFamily);
verifyEqual(testCase, specification.FunctionFamily, expectedFamily);
verifyEqual(testCase, problem.Metadata.dimension, dimension);
verifyEqual(testCase, problem.Metadata.bbobInstanceId, instanceId);
verifyEqual(testCase, problem.Metadata.structuralSeed, ...
    baseSeed + 10000 * instanceId, 'AbsTol', 0);
verifySize(testCase, instance.XOpt, [dimension, 1]);
verifyEqual(testCase, problem.DecisionSpace.LowerBound, ...
    -5 * ones(1, dimension), 'AbsTol', 0);
verifyEqual(testCase, problem.DecisionSpace.UpperBound, ...
    5 * ones(1, dimension), 'AbsTol', 0);
verifyEqual(testCase, problem.ObjectiveSense, "minimize");
verifyFalse(testCase, problem.hasConstraints());
verifyClass(testCase, problem.Estimator, 'sbso.estimation.MeanEstimator');
verifyEqual(testCase, problem.Estimator.Name, "bbobNoisyMeanEstimator");
verifyEqual(testCase, problem.RNGManager.SeedMode, "evaluation");
verifyTrue(testCase, problem.RNGManager.UseStreams);
verifyEqual(testCase, problem.RNGManager.SeedDerivationId, ...
    "corrected-exact-v2");
verifyEqual(testCase, problem.Metadata.observationProtocolVersion, ...
    "rr-6869-three-law-v2");
verifyEqual(testCase, problem.Metadata.implementationVersion, ...
    "sbso-bbob-noisy-v2");
verifyEqual(testCase, problem.Metadata.simulatorVersion, ...
    "sbso-bbob-noisy-v2");
verifyTrue(testCase, endsWith(problem.ProblemId, "-v2"));
verifyTrue(testCase, endsWith(string(problem.Simulator.Name), "-v2"));
end

function localVerifySingleReplicationResult( ...
        testCase, result, problem, evaluationId)
verifyClass(testCase, result, 'sbso.core.EvaluationResult');
verifyEqual(testCase, result.NumReplications, 1);
verifyEqual(testCase, result.EvaluationId, evaluationId);
verifyEqual(testCase, numel(result.RNGMetadata.seeds), 1);
verifyEqual(testCase, result.RNGMetadata.seedMode, "evaluation");
verifyTrue(testCase, result.RNGMetadata.useStreams);
verifyEqual(testCase, result.RNGMetadata.seedDerivationId, ...
    "corrected-exact-v2");
verifyEqual(testCase, numel(result.MappedOutputs.objective), 1);
verifyTrue(testCase, isfinite(result.MappedOutputs.objective));
verifyEqual(testCase, result.objectiveEstimate(), ...
    result.MappedOutputs.objective, 'AbsTol', 0);
verifyEqual(testCase, result.BatchMetadata.simulatorName, ...
    string(problem.Simulator.Name));
verifyEqual(testCase, result.BatchMetadata.simulatorVersion, ...
    "sbso-bbob-noisy-v2");
verifyEqual(testCase, ...
    result.BatchMetadata.oracleConfig.metadata.functionId, ...
    problem.Metadata.functionId);
verifyEqual(testCase, ...
    result.BatchMetadata.oracleConfig.metadata.dimension, ...
    problem.Metadata.dimension);
verifyEqual(testCase, ...
    result.BatchMetadata.oracleConfig.metadata.bbobInstanceId, ...
    problem.Metadata.bbobInstanceId);
verifyFalse(testCase, result.hasConstraints());
verifyTrue(testCase, result.hasFeasibility());
verifyTrue(testCase, result.isFeasible());
verifyEqual(testCase, result.maxViolation(), 0, 'AbsTol', 0);
verifyFalse(testCase, isprop(result, 'ValidationResult'));
end

function localVerifyGlobalSeedCompatibility(testCase, rngProtocolId)
firstProblem = makeBBOBNoisyProblem(128, 10, 41, ...
    'GlobalSeed', 1, 'RNGProtocolId', rngProtocolId);
secondProblem = makeBBOBNoisyProblem(128, 10, 41, ...
    'GlobalSeed', 987654, 'RNGProtocolId', rngProtocolId);
x = localActivePoint(10);
first = firstProblem.createEvaluationOracle().evaluate( ...
    x, 1, 'EvaluationId', 37);
second = secondProblem.createEvaluationOracle().evaluate( ...
    x, 1, 'EvaluationId', 37);
firstBatch = sbso.archive.EvaluationBatch(first);
secondBatch = sbso.archive.EvaluationBatch(second);

verifyEqual(testCase, firstProblem.ProblemId, secondProblem.ProblemId);
verifyEqual(testCase, firstProblem.Simulator.Name, ...
    secondProblem.Simulator.Name);
verifyEqual(testCase, firstBatch.CompatibilityKey, ...
    secondBatch.CompatibilityKey);
verifyTrue(testCase, firstBatch.isCompatibleWith(secondBatch));
verifyNotEqual(testCase, first.RNGMetadata.seeds, ...
    second.RNGMetadata.seeds);
end

function keys = localExpectedReferenceKeys(families, dimensions, instanceIds)
keys = strings(numel(families) * numel(dimensions) * ...
    numel(instanceIds), 1);
nextKey = 1;
for family = families
    for dimension = dimensions
        for instanceId = instanceIds
            keys(nextKey) = localReferenceCellKey( ...
                family, dimension, instanceId);
            nextKey = nextKey + 1;
        end
    end
end
end

function key = localReferenceCellKey(family, dimension, instanceId)
key = string(sprintf('%s|D%d|I%d', family, dimension, instanceId));
end

function x = localActivePoint(dimension)
x = 3.25 * (-1).^(0:(dimension - 1));
end

function manifest = localFamilyManifest()
manifest = [ ...
    struct('FunctionIds', [101:103, 107:109], ...
        'Family', "sphere", 'BaseSeed', 1); ...
    struct('FunctionIds', [104:106, 110:112], ...
        'Family', "rosenbrock", 'BaseSeed', 8); ...
    struct('FunctionIds', 113:115, ...
        'Family', "step-ellipsoid", 'BaseSeed', 7); ...
    struct('FunctionIds', 116:118, ...
        'Family', "rotated-ellipsoid", 'BaseSeed', 10); ...
    struct('FunctionIds', 119:121, ...
        'Family', "different-powers", 'BaseSeed', 14); ...
    struct('FunctionIds', 122:124, ...
        'Family', "schaffer-f7", 'BaseSeed', 17); ...
    struct('FunctionIds', 125:127, ...
        'Family', "f8f2", 'BaseSeed', 19); ...
    struct('FunctionIds', 128:130, ...
        'Family', "gallagher-101", 'BaseSeed', 21)];
end

function [family, baseSeed] = localExpectedFamilySeed(functionId, manifest)
matches = arrayfun(@(entry) ...
    any(functionId == entry.FunctionIds), manifest);
index = find(matches, 1);
family = manifest(index).Family;
baseSeed = manifest(index).BaseSeed;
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
