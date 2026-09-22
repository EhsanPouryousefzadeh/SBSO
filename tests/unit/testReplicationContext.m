function tests = testReplicationContext
    tests = functiontests(localfunctions);
end

function testDefaultConstructor(testCase)
    ctx = sbso.rng.ReplicationContext();

    verifyEmpty(testCase, ctx.EvaluationId);
    verifyEmpty(testCase, ctx.ReplicationIndex);
    verifyEqual(testCase, ctx.ScenarioKey, "");
    verifyEmpty(testCase, ctx.Seed);
    verifyEmpty(testCase, ctx.Stream);
    verifyEqual(testCase, ctx.RNGProtocolId, "");
    verifyTrue(testCase, isstruct(ctx.Metadata));
end

function testFullConstructor(testCase)
    metadata = struct('source', 'unit-test');

    ctx = sbso.rng.ReplicationContext( ...
        'EvaluationId', 3, ...
        'ReplicationIndex', 7, ...
        'ScenarioKey', "scenario_007", ...
        'Seed', 12345, ...
        'RNGProtocolId', "independent", ...
        'Metadata', metadata);

    verifyEqual(testCase, ctx.EvaluationId, 3);
    verifyEqual(testCase, ctx.ReplicationIndex, 7);
    verifyEqual(testCase, ctx.ScenarioKey, "scenario_007");
    verifyEqual(testCase, ctx.Seed, 12345);
    verifyEqual(testCase, ctx.RNGProtocolId, "independent");
    verifyEqual(testCase, ctx.Metadata.source, 'unit-test');
end

function testStreamConstructor(testCase)
    stream = RandStream('mt19937ar', 'Seed', 42);

    ctx = sbso.rng.ReplicationContext( ...
        'EvaluationId', 1, ...
        'ReplicationIndex', 1, ...
        'Stream', stream);

    verifyEqual(testCase, ctx.Stream, stream);
end

function testToStruct(testCase)
    ctx = sbso.rng.ReplicationContext( ...
        'EvaluationId', 2, ...
        'ReplicationIndex', 4, ...
        'ScenarioKey', "scenario_004", ...
        'Seed', 99, ...
        'RNGProtocolId', "crn");

    s = ctx.toStruct();

    verifyEqual(testCase, s.evaluationId, 2);
    verifyEqual(testCase, s.replicationIndex, 4);
    verifyEqual(testCase, s.scenarioKey, "scenario_004");
    verifyEqual(testCase, s.seed, 99);
    verifyEqual(testCase, s.rngProtocolId, "crn");
end

function testKey(testCase)
    ctx = sbso.rng.ReplicationContext( ...
        'EvaluationId', 2, ...
        'ReplicationIndex', 4, ...
        'ScenarioKey', "scenario_004", ...
        'Seed', 99, ...
        'RNGProtocolId', "crn");

    key = ctx.key();

    verifyTrue(testCase, contains(key, 'eval=2'));
    verifyTrue(testCase, contains(key, 'rep=4'));
    verifyTrue(testCase, contains(key, 'scenario=scenario_004'));
    verifyTrue(testCase, contains(key, 'seed=99'));
    verifyTrue(testCase, contains(key, 'protocol=crn'));
end

function testInvalidNameValuePairs(testCase)
    verifyError(testCase, ...
        @() sbso.rng.ReplicationContext('EvaluationId'), ...
        'SBSO:ReplicationContext:InvalidNameValuePairs');
end

function testInvalidEvaluationId(testCase)
    verifyError(testCase, ...
        @() sbso.rng.ReplicationContext('EvaluationId', -1), ...
        'SBSO:ReplicationContext:InvalidEvaluationId');

    verifyError(testCase, ...
        @() sbso.rng.ReplicationContext( ...
            'EvaluationId', 2 * flintmax), ...
        'SBSO:ReplicationContext:InvalidEvaluationId');
end

function testInvalidReplicationIndex(testCase)
    verifyError(testCase, ...
        @() sbso.rng.ReplicationContext('ReplicationIndex', 0), ...
        'SBSO:ReplicationContext:InvalidReplicationIndex');

    verifyError(testCase, ...
        @() sbso.rng.ReplicationContext( ...
            'ReplicationIndex', 2 * flintmax), ...
        'SBSO:ReplicationContext:InvalidReplicationIndex');
end

function testInvalidSeed(testCase)
    verifyError(testCase, ...
        @() sbso.rng.ReplicationContext('Seed', -5), ...
        'SBSO:ReplicationContext:InvalidSeed');
end

function testSeedBoundariesAreAccepted(testCase)
    lower = sbso.rng.ReplicationContext('Seed', 0);
    upper = sbso.rng.ReplicationContext('Seed', 2^32 - 1);

    verifyEqual(testCase, lower.Seed, 0);
    verifyEqual(testCase, upper.Seed, 2^32 - 1);
end

function testInvalidStream(testCase)
    verifyError(testCase, ...
        @() sbso.rng.ReplicationContext('Stream', 123), ...
        'SBSO:ReplicationContext:InvalidStream');
end

function testInvalidMetadata(testCase)
    verifyError(testCase, ...
        @() sbso.rng.ReplicationContext('Metadata', 123), ...
        'SBSO:ReplicationContext:InvalidMetadata');
end
