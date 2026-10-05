function tests = testFiniteStudyRNG
%TESTFINITESTUDYRNG Tests for finite-study collision-free seed allocation.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
originalPath = path();
addTeardown(testCase, @() path(originalPath));
addpath(fullfile(repoRoot, 'src'));
end

function testExactFormulaReplayAndWithinBlockUniqueness(testCase)
first = localManager(100, 10, 3, 4);
second = localManager(100, 10, 3, 4);

verifyEqual(testCase, first.seedFor(10, 1), 100);
verifyEqual(testCase, first.seedFor(10, 4), 103);
verifyEqual(testCase, first.seedFor(11, 1), 104);
verifyEqual(testCase, first.seedFor(12, 4), 111);
verifyEqual(testCase, second.seedFor(12, 4), 111);

seeds = zeros(1, 12);
index = 0;
for evaluationId = 10:12
    for replicationIndex = 1:4
        index = index + 1;
        seeds(index) = first.seedFor(evaluationId, replicationIndex);
    end
end
verifyEqual(testCase, seeds, 100:111);
verifyEqual(testCase, numel(unique(seeds)), numel(seeds));
end

function testSeedDomainBoundariesAreSupported(testCase)
zeroManager = localManager(0, 1, 1, 1);
maximumManager = localManager(2^32 - 1, 1, 1, 1);

zeroContext = zeroManager.createContext(1, 1);
maximumContext = maximumManager.createContext(1, 1);

verifyEqual(testCase, zeroContext.Seed, 0);
verifyEqual(testCase, zeroContext.Stream.Seed, uint32(0));
verifyEqual(testCase, maximumContext.Seed, 2^32 - 1);
verifyEqual(testCase, maximumContext.Stream.Seed, uint32(2^32 - 1));

callerState = rng();
cleanup = onCleanup(@() rng(callerState));
rng(0, 'twister');
verifyTrue(testCase, isfinite(rand()));
rng(2^32 - 1, 'twister');
verifyTrue(testCase, isfinite(rand()));
end

function testEvaluationBoundariesAndRejection(testCase)
manager = localManager(500, 10, 3, 2);

verifyEqual(testCase, manager.seedFor(10, 1), 500);
verifyEqual(testCase, manager.seedFor(12, 1), 504);
verifyError(testCase, @() manager.seedFor(9, 1), ...
    'SBSO:RNGManager:EvaluationOutsideFiniteBlock');
verifyError(testCase, @() manager.seedFor(13, 1), ...
    'SBSO:RNGManager:EvaluationOutsideFiniteBlock');
end

function testReplicationBoundariesAndRejection(testCase)
manager = localManager(500, 10, 1, 3);

verifyEqual(testCase, manager.seedFor(10, 1), 500);
verifyEqual(testCase, manager.seedFor(10, 3), 502);
verifyError(testCase, @() manager.seedFor(10, 0), ...
    'SBSO:RNGManager:InvalidReplicationIndex');
verifyError(testCase, @() manager.seedFor(10, 4), ...
    'SBSO:RNGManager:ReplicationOutsideFiniteBlock');
end

function testBlockOverflowAndNoModuloWrap(testCase)
verifyError(testCase, ...
    @() localManager(2^32 - 1, 1, 1, 2), ...
    'SBSO:RNGManager:FiniteBlockOverflow');
verifyError(testCase, ...
    @() localManager(2^32 - 2, 1, 2, 2), ...
    'SBSO:RNGManager:FiniteBlockOverflow');
end

function testFiniteConfigurationIsRequiredAndExclusive(testCase)
verifyError(testCase, ...
    @() sbso.rng.RNGManager(123, ...
        'SeedDerivationId', 'finite-study-block-v1'), ...
    'SBSO:RNGManager:MissingFiniteBlockConfiguration');
verifyError(testCase, ...
    @() sbso.rng.RNGManager(123, 'BlockStart', 0), ...
    'SBSO:RNGManager:UnexpectedFiniteBlockConfiguration');
end

function testScenarioModeAndCustomScenarioAreRejected(testCase)
verifyError(testCase, ...
    @() sbso.rng.RNGManager(123, ...
        'SeedMode', 'scenario', ...
        'SeedDerivationId', 'finite-study-block-v1', ...
        'BlockStart', 100, ...
        'EvaluationIdBase', 1, ...
        'EvaluationCount', 1, ...
        'ReplicationStride', 2), ...
    'SBSO:RNGManager:FiniteStudyRequiresEvaluationMode');

manager = localManager(100, 1, 1, 2);
verifyError(testCase, ...
    @() manager.createContext(1, 1, "custom-scenario"), ...
    'SBSO:RNGManager:NoncanonicalFiniteScenarioKey');
end

function testBatchSizeMustMatchStride(testCase)
manager = localManager(100, 1, 1, 3);

verifyError(testCase, @() manager.createContexts(1, 2), ...
    'SBSO:RNGManager:FiniteBatchSizeMismatch');
contexts = manager.createContexts(1, 3);
verifyEqual(testCase, [contexts.Seed], 100:102);
end

function testGlobalSeedRemainsSeparateFromBlockStart(testCase)
first = localManagerWithGlobalSeed(111, 800, 3, 1, 2);
second = localManagerWithGlobalSeed(222, 800, 3, 1, 2);

verifyEqual(testCase, first.seedFor(3, 2), 801);
verifyEqual(testCase, second.seedFor(3, 2), 801);
verifyEqual(testCase, first.GlobalSeed, 111);
verifyEqual(testCase, second.GlobalSeed, 222);

configuration = first.toStruct();
verifyEqual(testCase, configuration.globalSeed, 111);
verifyEqual(testCase, configuration.blockStart, 800);
verifyEqual(testCase, configuration.evaluationIdBase, 3);
verifyEqual(testCase, configuration.evaluationCount, 1);
verifyEqual(testCase, configuration.replicationStride, 2);
end

function testReplicationContextContainsReconstructionMetadata(testCase)
manager = localManagerWithGlobalSeed(2468, 900, 4, 2, 2);
context = manager.createContext(5, 2);

verifyEqual(testCase, context.Seed, 903);
verifyEqual(testCase, context.Metadata.globalSeed, 2468);
verifyEqual(testCase, ...
    context.Metadata.seedDerivationId, "finite-study-block-v1");
verifyEqual(testCase, context.Metadata.blockStart, 900);
verifyEqual(testCase, context.Metadata.evaluationIdBase, 4);
verifyEqual(testCase, context.Metadata.evaluationCount, 2);
verifyEqual(testCase, context.Metadata.replicationStride, 2);
verifyEqual(testCase, context.Metadata.streamType, "mt19937ar");
verifyEqual(testCase, context.Metadata.seedMode, "evaluation");
end

function testEvaluationOracleCompatibility(testCase)
manager = localManager(1000, 1, 2, 2);
oracle = localOracle(manager);

first = oracle.evaluate([0.2 0.3], 2);
second = oracle.evaluate([0.2 0.3], 2);

verifyEqual(testCase, first.RNGMetadata.seeds, [1000 1001]);
verifyEqual(testCase, second.RNGMetadata.seeds, [1002 1003]);
verifyEqual(testCase, ...
    first.RNGMetadata.seedDerivationId, "finite-study-block-v1");
end

function testEvaluationOracleTracksFiniteSeedReuse(testCase)
manager = localManager(1200, 1, 1, 1);
oracle = localOracle(manager);

oracle.evaluate([0.2 0.3], 1, 'EvaluationId', 1);
verifyError(testCase, ...
    @() oracle.evaluate([0.2 0.3], 1, 'EvaluationId', 1), ...
    'SBSO:EvaluationOracle:DuplicateSeedAcrossEvaluations');
end

function testHistoricalDerivationsRemainUnchanged(testCase)
corrected = sbso.rng.RNGManager(12345);
verifyEqual(testCase, corrected.seedFor(1, 1), 1781990111);
verifyEqual(testCase, corrected.seedFor(2, 1), 3129690610);

warningId = 'SBSO:RNGManager:LegacySeedDerivation';
warningState = warning('off', warningId);
cleanup = onCleanup(@() warning(warningState));
legacy = sbso.rng.RNGManager(271828, ...
    'RNGProtocolId', 'inventorySS_independent_rng_v1', ...
    'SeedDerivationId', 'legacy-double-v1');
verifyEqual(testCase, legacy.seedFor(1001, 1), 267449920);
verifyEqual(testCase, legacy.seedFor(1002, 1), 267449920);

scenario = sbso.rng.RNGManager(12345, ...
    'RNGProtocolId', 'crn', 'SeedMode', 'scenario');
verifyEqual(testCase, ...
    scenario.seedFor(1, 1, "shared"), ...
    scenario.seedFor(2, 1, "shared"));
end

function testSolverControlRoleSeedsAreAccepted(testCase)
randomSearch = sbso.algorithms.RandomSearch( ...
    'CandidateSeed', 3221225472);
archiveBandSearch = sbso.algorithms.ArchiveBandSearch( ...
    'CandidateSeed', 3489660928);
spsa = sbso.algorithms.SPSA( ...
    'InitialPoint', [0 0], ...
    'GainScale', 0.1, ...
    'StabilityConstant', 1, ...
    'PerturbationScale', 0.1, ...
    'MaxOptimisationReplications', 2, ...
    'PerturbationSeed', 3758096384);
gpbo = sbso.algorithms.GaussianProcessBO( ...
    'NumReplicationsPerCandidate', 1, ...
    'MaxOptimisationReplications', 4, ...
    'SearchSeed', 4026531840);

verifyEqual(testCase, randomSearch.CandidateSeed, 3221225472);
verifyEqual(testCase, archiveBandSearch.CandidateSeed, 3489660928);
verifyEqual(testCase, spsa.PerturbationSeed, 3758096384);
verifyEqual(testCase, gpbo.SearchSeed, 4026531840);

callerState = rng();
cleanup = onCleanup(@() rng(callerState));
rng(gpbo.SearchSeed, 'twister');
verifyTrue(testCase, isfinite(rand()));
end

function manager = localManager(blockStart, evaluationIdBase, ...
        evaluationCount, replicationStride)
manager = localManagerWithGlobalSeed( ...
    314159, blockStart, evaluationIdBase, evaluationCount, ...
    replicationStride);
end

function manager = localManagerWithGlobalSeed(globalSeed, blockStart, ...
        evaluationIdBase, evaluationCount, replicationStride)
manager = sbso.rng.RNGManager(globalSeed, ...
    'RNGProtocolId', 'finite-study-test', ...
    'SeedMode', 'evaluation', ...
    'SeedDerivationId', 'finite-study-block-v1', ...
    'BlockStart', blockStart, ...
    'EvaluationIdBase', evaluationIdBase, ...
    'EvaluationCount', evaluationCount, ...
    'ReplicationStride', replicationStride);
end

function oracle = localOracle(manager)
simulator = sbso.simulation.FunctionSimulator( ...
    @(x, context) struct( ...
        'objective', sum(x.^2) + rand(context.Stream)), ...
    'Name', 'finiteStudyRNGTestSimulator');
oracle = sbso.core.EvaluationOracle( ...
    'DecisionSpace', sbso.space.BoxSpace([-1 -1], [1 1]), ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(output, x, context) output.objective, ...
    'RNGManager', manager);
end
