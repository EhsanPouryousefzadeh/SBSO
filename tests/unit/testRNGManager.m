function tests = testRNGManager
    tests = functiontests(localfunctions);
end

function testDefaultConstructor(testCase)
    manager = sbso.rng.RNGManager(12345);

    verifyEqual(testCase, manager.GlobalSeed, 12345);
    verifyEqual(testCase, manager.RNGProtocolId, "independent");
    verifyEqual(testCase, manager.StreamType, "mt19937ar");
    verifyTrue(testCase, manager.UseStreams);
    verifyEqual(testCase, manager.SeedMode, "evaluation");
    verifyEqual(testCase, manager.SeedDerivationId, "corrected-exact-v2");
end

function testCorrectedRegressionVectors(testCase)
    independent = sbso.rng.RNGManager(12345);
    verifyEqual(testCase, independent.seedFor(1, 1), 1781990111);
    verifyEqual(testCase, independent.seedFor(2, 1), 3129690610);

    inventory = sbso.rng.RNGManager(271828, ...
        'RNGProtocolId', 'inventorySS_independent_rng_v1');
    verifyEqual(testCase, inventory.seedFor(1001, 1), 3265935904);
    verifyEqual(testCase, inventory.seedFor(1002, 1), 318669107);

    scenario = sbso.rng.RNGManager(12345, ...
        'RNGProtocolId', 'crn', ...
        'SeedMode', 'scenario');
    verifyEqual(testCase, ...
        scenario.seedFor(999, 1, "scenario_A"), 4058641458);
end

function testCorrectedDerivationMatchesExactReference(testCase)
    manager = sbso.rng.RNGManager(24680, ...
        'RNGProtocolId', 'reference-protocol');
    seedText = [ ...
        'global=24680|protocol=reference-protocol|mode=evaluation|', ...
        'eval=73|rep=9|scenario=reference-scenario'];

    verifyEqual(testCase, ...
        manager.seedFor(73, 9, "reference-scenario"), ...
        localExactReference(seedText));
end

function testCreateContextIsDeterministic(testCase)
    manager = sbso.rng.RNGManager(12345);

    ctx1 = manager.createContext(1, 1);
    ctx2 = manager.createContext(1, 1);

    verifyEqual(testCase, ctx1.Seed, ctx2.Seed);
    verifyEqual(testCase, ctx1.ScenarioKey, "scenario_00000001");
    verifyEqual(testCase, ctx1.RNGProtocolId, "independent");
    verifyEqual(testCase, ...
        ctx1.Metadata.seedDerivationId, "corrected-exact-v2");
    verifyClass(testCase, ctx1.Stream, 'RandStream');
end

function testDifferentReplicationGetsDifferentSeed(testCase)
    manager = sbso.rng.RNGManager(12345);

    ctx1 = manager.createContext(1, 1);
    ctx2 = manager.createContext(1, 2);

    verifyNotEqual(testCase, ctx1.Seed, ctx2.Seed);
end

function testEvaluationSeedModeUsesEvaluationId(testCase)
    manager = sbso.rng.RNGManager(12345, 'SeedMode', 'evaluation');

    ctx1 = manager.createContext(1, 1, "scenario_A");
    ctx2 = manager.createContext(2, 1, "scenario_A");

    verifyNotEqual(testCase, ctx1.Seed, ctx2.Seed);
end

function testEvaluationSeedModeUsesGlobalSeed(testCase)
    firstManager = sbso.rng.RNGManager(12345, ...
        'RNGProtocolId', 'independent', ...
        'SeedMode', 'evaluation');
    secondManager = sbso.rng.RNGManager(12346, ...
        'RNGProtocolId', 'independent', ...
        'SeedMode', 'evaluation');

    firstSeed = firstManager.seedFor(1, 1, "scenario_00000001");
    secondSeed = secondManager.seedFor(1, 1, "scenario_00000001");

    verifyEqual(testCase, firstSeed, 1781990111);
    verifyNotEqual(testCase, firstSeed, secondSeed);
end

function testInventoryEvaluationIdsDiffer(testCase)
    manager = sbso.rng.RNGManager(271828, ...
        'RNGProtocolId', 'inventorySS_independent_rng_v1');

    verifyNotEqual(testCase, ...
        manager.seedFor(1001, 1), manager.seedFor(1002, 1));
end

function testScenarioSeedModeIgnoresEvaluationId(testCase)
    manager = sbso.rng.RNGManager(12345, ...
        'SeedMode', 'scenario', ...
        'RNGProtocolId', 'crn');

    ctx1 = manager.createContext(1, 1, "scenario_A");
    ctx2 = manager.createContext(2, 1, "scenario_A");

    verifyEqual(testCase, ctx1.Seed, ctx2.Seed);
    verifyEqual(testCase, ctx1.RNGProtocolId, "crn");
end

function testScenarioSeedModeUsesApplicableFields(testCase)
    baseline = sbso.rng.RNGManager(12345, ...
        'RNGProtocolId', 'scenario-protocol', ...
        'SeedMode', 'scenario');
    changedGlobalSeed = sbso.rng.RNGManager(12346, ...
        'RNGProtocolId', 'scenario-protocol', ...
        'SeedMode', 'scenario');
    changedProtocol = sbso.rng.RNGManager(12345, ...
        'RNGProtocolId', 'scenario-protocol-b', ...
        'SeedMode', 'scenario');

    baselineSeed = baseline.seedFor(11, 7, "scenario-A");

    verifyNotEqual(testCase, baselineSeed, ...
        changedGlobalSeed.seedFor(11, 7, "scenario-A"));
    verifyNotEqual(testCase, baselineSeed, ...
        changedProtocol.seedFor(11, 7, "scenario-A"));
    verifyNotEqual(testCase, baselineSeed, ...
        baseline.seedFor(11, 8, "scenario-A"));
    verifyNotEqual(testCase, baselineSeed, ...
        baseline.seedFor(11, 7, "scenario-B"));
end

function testCreateContexts(testCase)
    manager = sbso.rng.RNGManager(12345);

    contexts = manager.createContexts(3, 5);

    verifySize(testCase, contexts, [1 5]);
    verifyEqual(testCase, contexts(1).EvaluationId, 3);
    verifyEqual(testCase, contexts(5).ReplicationIndex, 5);
    verifyEqual(testCase, contexts(5).ScenarioKey, "scenario_00000005");
end

function testCreateContextsWithScenarioKeys(testCase)
    manager = sbso.rng.RNGManager(12345);
    keys = ["a", "b", "c"];

    contexts = manager.createContexts(1, 3, keys);

    verifyEqual(testCase, contexts(1).ScenarioKey, "a");
    verifyEqual(testCase, contexts(2).ScenarioKey, "b");
    verifyEqual(testCase, contexts(3).ScenarioKey, "c");
end

function testInventoryContextBatchesAreUnique(testCase)
    manager = sbso.rng.RNGManager(271828, ...
        'RNGProtocolId', 'inventorySS_independent_rng_v1');
    seeds = zeros(5, 10);

    for evaluationId = 1001:1005
        contexts = manager.createContexts(evaluationId, 10);
        seeds(evaluationId - 1000, :) = [contexts.Seed];
        verifyEqual(testCase, numel(unique([contexts.Seed])), 10);
    end

    verifyEqual(testCase, numel(unique(seeds(:))), 50);
end

function testFixedEvaluationReplicationGridIsUnique(testCase)
    manager = sbso.rng.RNGManager(12345);
    seeds = zeros(20, 20);

    for evaluationId = 1:20
        for replicationIndex = 1:20
            seeds(evaluationId, replicationIndex) = ...
                manager.seedFor(evaluationId, replicationIndex);
        end
    end

    verifyEqual(testCase, numel(unique(seeds(:))), 400);
    verifyGreaterThanOrEqual(testCase, min(seeds(:)), 0);
    verifyLessThanOrEqual(testCase, max(seeds(:)), 2^32 - 1);
end

function testProtocolAndScenarioKeysAffectSeed(testCase)
    firstProtocol = sbso.rng.RNGManager(12345, ...
        'RNGProtocolId', 'protocol-a');
    secondProtocol = sbso.rng.RNGManager(12345, ...
        'RNGProtocolId', 'protocol-b');

    verifyNotEqual(testCase, ...
        firstProtocol.seedFor(1, 1, "scenario-a"), ...
        secondProtocol.seedFor(1, 1, "scenario-a"));
    verifyNotEqual(testCase, ...
        firstProtocol.seedFor(1, 1, "scenario-a"), ...
        firstProtocol.seedFor(1, 1, "scenario-b"));
end

function testNonAsciiRegressionVector(testCase)
    manager = sbso.rng.RNGManager(7, ...
        'RNGProtocolId', "protocole_é");

    verifyEqual(testCase, ...
        manager.seedFor(3, 4, "scénario_Ω"), 3963779119);
end

function testUseStreamsFalse(testCase)
    manager = sbso.rng.RNGManager(12345, 'UseStreams', false);

    ctx = manager.createContext(1, 1);

    verifyEmpty(testCase, ctx.Stream);
    verifyNotEmpty(testCase, ctx.Seed);
end

function testToStruct(testCase)
    manager = sbso.rng.RNGManager(12345, ...
        'RNGProtocolId', 'testProtocol', ...
        'UseStreams', false, ...
        'SeedMode', 'scenario', ...
        'Metadata', struct('source', 'unit-test'));

    s = manager.toStruct();

    verifyEqual(testCase, s.globalSeed, 12345);
    verifyEqual(testCase, s.rngProtocolId, "testProtocol");
    verifyFalse(testCase, s.useStreams);
    verifyEqual(testCase, s.seedMode, "scenario");
    verifyEqual(testCase, s.seedDerivationId, "corrected-exact-v2");
    verifyEqual(testCase, s.metadata.source, 'unit-test');
end

function testLegacyDerivationWarning(testCase)
    verifyWarning(testCase, ...
        @() sbso.rng.RNGManager(12345, ...
            'SeedDerivationId', 'legacy-double-v1'), ...
        'SBSO:RNGManager:LegacySeedDerivation');
end

function testLegacyDerivationReproducesHistoricalSeeds(testCase)
    warningId = 'SBSO:RNGManager:LegacySeedDerivation';
    warningState = warning('off', warningId);
    cleanup = onCleanup(@() warning(warningState)); %#ok<NASGU>
    manager = sbso.rng.RNGManager(271828, ...
        'RNGProtocolId', 'inventorySS_independent_rng_v1', ...
        'SeedDerivationId', 'legacy-double-v1');

    verifyEqual(testCase, manager.seedFor(1001, 1), 267449920);
    verifyEqual(testCase, manager.seedFor(1002, 1), 267449920);
end

function testLegacyDerivationAllowsHistoricalCollisions(testCase)
    warningId = 'SBSO:RNGManager:LegacySeedDerivation';
    warningState = warning('off', warningId);
    cleanup = onCleanup(@() warning(warningState)); %#ok<NASGU>
    manager = sbso.rng.RNGManager(271828, ...
        'RNGProtocolId', 'inventorySS_independent_rng_v1', ...
        'SeedDerivationId', 'legacy-double-v1');

    contexts = manager.createContexts(1001, 10);
    seeds = [contexts.Seed];

    verifySize(testCase, contexts, [1 10]);
    verifyEqual(testCase, seeds(1), seeds(2));
    verifyLessThan(testCase, numel(unique(seeds)), numel(seeds));
end

function testInvalidGlobalSeed(testCase)
    verifyError(testCase, ...
        @() sbso.rng.RNGManager(-1), ...
        'SBSO:RNGManager:InvalidGlobalSeed');
end

function testInvalidSeedMode(testCase)
    verifyError(testCase, ...
        @() sbso.rng.RNGManager(1, 'SeedMode', 'badMode'), ...
        'SBSO:RNGManager:InvalidSeedMode');
end

function testInvalidSeedDerivationId(testCase)
    verifyError(testCase, ...
        @() sbso.rng.RNGManager(1, ...
            'SeedDerivationId', 'unknown-derivation'), ...
        'SBSO:RNGManager:InvalidSeedDerivationId');
end

function testInvalidUseStreams(testCase)
    verifyError(testCase, ...
        @() sbso.rng.RNGManager(1, 'UseStreams', 1), ...
        'SBSO:RNGManager:InvalidUseStreams');
end

function testInvalidCreateContextInputs(testCase)
    manager = sbso.rng.RNGManager(12345);

    verifyError(testCase, ...
        @() manager.createContext(-1, 1), ...
        'SBSO:RNGManager:InvalidEvaluationId');

    verifyError(testCase, ...
        @() manager.createContext(1, 0), ...
        'SBSO:RNGManager:InvalidReplicationIndex');

    verifyError(testCase, ...
        @() manager.createContext(2 * flintmax, 1), ...
        'SBSO:RNGManager:InvalidEvaluationId');

    verifyError(testCase, ...
        @() manager.createContext(1, 2 * flintmax), ...
        'SBSO:RNGManager:InvalidReplicationIndex');
end

function testExactIdentifierBoundariesAreAccepted(testCase)
    manager = sbso.rng.RNGManager(12345);

    evaluationBoundary = manager.createContext( ...
        flintmax, 1, "evaluation-boundary");
    replicationBoundary = manager.createContext( ...
        1, flintmax, "replication-boundary");

    verifyEqual(testCase, evaluationBoundary.EvaluationId, flintmax);
    verifyEqual(testCase, replicationBoundary.ReplicationIndex, flintmax);
    verifyGreaterThanOrEqual(testCase, evaluationBoundary.Seed, 0);
    verifyLessThanOrEqual(testCase, evaluationBoundary.Seed, 2^32 - 1);
    verifyGreaterThanOrEqual(testCase, replicationBoundary.Seed, 0);
    verifyLessThanOrEqual(testCase, replicationBoundary.Seed, 2^32 - 1);
end

function testInvalidScenarioKeys(testCase)
    manager = sbso.rng.RNGManager(12345);

    verifyError(testCase, ...
        @() manager.createContexts(1, 3, ["a", "b"]), ...
        'SBSO:RNGManager:InvalidScenarioKeys');
end

function testCorrectedWithinBatchCollisionIsRejected(testCase)
    manager = sbso.rng.RNGManager(12345, ...
        'RNGProtocolId', 'collision-test');
    scenarioKeys = [ ...
        "ae4353d4e30074c80", ...
        "b22e41f0681957f04"];

    verifyEqual(testCase, ...
        manager.seedFor(77, 1, scenarioKeys(1)), 2128239314);
    verifyEqual(testCase, ...
        manager.seedFor(77, 2, scenarioKeys(2)), 2128239314);

    didThrow = false;
    try
        manager.createContexts(77, 2, scenarioKeys);
    catch exception
        didThrow = true;
        verifyEqual(testCase, exception.identifier, ...
            'SBSO:RNGManager:DuplicateSeedWithinBatch');
        verifyTrue(testCase, contains(exception.message, '77'));
        verifyTrue(testCase, contains(exception.message, '2128239314'));
        verifyTrue(testCase, contains(exception.message, '[1 2]'));
    end
    verifyTrue(testCase, didThrow, ...
        'The corrected collision fixture must be rejected.');
end

function testSeedDerivationPreservesGlobalRNGState(testCase)
    originalState = rng();
    cleanup = onCleanup(@() rng(originalState)); %#ok<NASGU>
    rng(314159, 'twister');
    stateBefore = rng();

    manager = sbso.rng.RNGManager(12345);
    manager.createContexts(9, 12);

    verifyEqual(testCase, rng(), stateBefore);
end

function seed = localExactReference(seedText)
    symbols = uint16(seedText);
    state = uint64(2166136261);
    multiplier = uint64(16777619);
    mask = uint64(4294967295);

    for k = 1:numel(symbols)
        state = bitand( ...
            state * multiplier + uint64(symbols(k)), mask);
    end

    seed = double(state);
end
