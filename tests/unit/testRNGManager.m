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
end

function testCreateContextIsDeterministic(testCase)
    manager = sbso.rng.RNGManager(12345);

    ctx1 = manager.createContext(1, 1);
    ctx2 = manager.createContext(1, 1);

    verifyEqual(testCase, ctx1.Seed, ctx2.Seed);
    verifyEqual(testCase, ctx1.ScenarioKey, "scenario_00000001");
    verifyEqual(testCase, ctx1.RNGProtocolId, "independent");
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

function testScenarioSeedModeIgnoresEvaluationId(testCase)
    manager = sbso.rng.RNGManager(12345, ...
        'SeedMode', 'scenario', ...
        'RNGProtocolId', 'crn');

    ctx1 = manager.createContext(1, 1, "scenario_A");
    ctx2 = manager.createContext(2, 1, "scenario_A");

    verifyEqual(testCase, ctx1.Seed, ctx2.Seed);
    verifyEqual(testCase, ctx1.RNGProtocolId, "crn");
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
    verifyEqual(testCase, s.metadata.source, 'unit-test');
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
end

function testInvalidScenarioKeys(testCase)
    manager = sbso.rng.RNGManager(12345);

    verifyError(testCase, ...
        @() manager.createContexts(1, 3, ["a", "b"]), ...
        'SBSO:RNGManager:InvalidScenarioKeys');
end