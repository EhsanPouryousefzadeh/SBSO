function tests = testFunctionSimulator
    tests = functiontests(localfunctions);
end

function testConstructor(testCase)
    sim = sbso.simulation.FunctionSimulator(@localSimulator, ...
        'Name', 'localSimulator', ...
        'Metadata', struct('version', 'test'));

    verifyEqual(testCase, sim.Name, 'localSimulator');
    verifyEqual(testCase, sim.Metadata.version, 'test');
end

function testDefaultName(testCase)
    sim = sbso.simulation.FunctionSimulator(@localSimulator);

    verifyClass(testCase, sim.FunctionHandle, 'function_handle');
    verifyTrue(testCase, contains(sim.Name, 'localSimulator'));
end

function testSimulatePassesDecisionAndContext(testCase)
    sim = sbso.simulation.FunctionSimulator(@localSimulator);

    context = struct();
    context.replicationIndex = 7;
    context.seed = 123;

    output = sim.simulate([1 2 3], context);

    verifyEqual(testCase, output.x, [1 2 3]);
    verifyEqual(testCase, output.replicationIndex, 7);
    verifyEqual(testCase, output.seed, 123);
    verifyEqual(testCase, output.value, 14);
end

function testSimulateWithoutContext(testCase)
    sim = sbso.simulation.FunctionSimulator(@localSimulatorAllowEmptyContext);

    output = sim.simulate([1 2]);

    verifyEqual(testCase, output.value, 5);
    verifyTrue(testCase, isstruct(output.context));
end

function testInvalidFunctionHandle(testCase)
    verifyError(testCase, ...
        @() sbso.simulation.FunctionSimulator('notAFunctionHandle'), ...
        'SBSO:FunctionSimulator:InvalidFunctionHandle');
end

function testInvalidNameValuePairs(testCase)
    verifyError(testCase, ...
        @() sbso.simulation.FunctionSimulator(@localSimulator, 'Name'), ...
        'SBSO:FunctionSimulator:InvalidNameValuePairs');
end

function testInvalidName(testCase)
    verifyError(testCase, ...
        @() sbso.simulation.FunctionSimulator(@localSimulator, 'Name', ''), ...
        'SBSO:FunctionSimulator:InvalidName');
end

function testInvalidMetadata(testCase)
    verifyError(testCase, ...
        @() sbso.simulation.FunctionSimulator(@localSimulator, 'Metadata', 123), ...
        'SBSO:FunctionSimulator:InvalidMetadata');
end

function testWrappedSimulationFailure(testCase)
    sim = sbso.simulation.FunctionSimulator(@failingSimulator);

    verifyError(testCase, ...
        @() sim.simulate([1 2], struct()), ...
        'SBSO:FunctionSimulator:SimulationFailed');
end

function output = localSimulator(x, context)
    output = struct();
    output.x = x;
    output.replicationIndex = context.replicationIndex;
    output.seed = context.seed;
    output.value = sum(x.^2);
end

function output = localSimulatorAllowEmptyContext(x, context)
    output = struct();
    output.value = sum(x.^2);
    output.context = context;
end

function output = failingSimulator(~, ~)
    error('Local:Failure', 'Intentional simulator failure.');
    output = []; %#ok<UNRCH>
end
