function tests = testProblem
%TESTPROBLEM Unit tests for sbso.core.Problem.
%
%   These tests verify that Problem acts as a static problem-definition
%   object. It should store the decision space, simulator, output mappings,
%   estimator, RNG manager, feasibility audit, metadata, and objective sense.
%   It should not store dynamic optimisation state.

tests = functiontests(localfunctions);

end

function testConstructorWithAllComponents(testCase)

problem = makeProblem('IncludeConstraints', true);

verifyClass(testCase, problem, 'sbso.core.Problem');

T = problem.toTable();

verifyEqual(testCase, tableString(T, 'Name'), "toyProblem");
verifyEqual(testCase, tableString(T, 'ObjectiveSense'), "minimize");
verifyTrue(testCase, tableLogical(T, 'HasConstraints'));
verifyTrue(testCase, tableLogical(T, 'HasFeasibilityAudit'));

verifyEqual(testCase, tableString(T, 'DecisionSpaceClass'), ...
    "sbso.space.BoxSpace");
verifyEqual(testCase, tableString(T, 'SimulatorClass'), ...
    "sbso.simulation.FunctionSimulator");
verifyEqual(testCase, tableString(T, 'EstimatorClass'), ...
    "sbso.estimation.MeanEstimator");
verifyEqual(testCase, tableString(T, 'RNGManagerClass'), ...
    "sbso.rng.RNGManager");
verifyEqual(testCase, tableString(T, 'FeasibilityAuditClass'), ...
    "sbso.constraints.FeasibilityAudit");

end

function testConstructorWithoutConstraints(testCase)

problem = makeProblem('IncludeConstraints', false);

T = problem.toTable();

verifyFalse(testCase, tableLogical(T, 'HasConstraints'));
verifyFalse(testCase, tableLogical(T, 'HasFeasibilityAudit'));

oracle = problem.createEvaluationOracle();
result = oracle.evaluate([0.2 0.3], 5);

verifyClass(testCase, result, 'sbso.core.EvaluationResult');
verifyEqual(testCase, result.NumReplications, 5);
verifyEmpty(testCase, result.constraintEstimates());
verifyTrue(testCase, result.isFeasible());

end

function testDefaultEstimatorAndRNGManager(testCase)

problem = makeProblem( ...
    'IncludeConstraints', false, ...
    'UseExplicitEstimator', false, ...
    'UseExplicitRNGManager', false);

T = problem.toTable();

verifyEqual(testCase, tableString(T, 'EstimatorClass'), ...
    "sbso.estimation.MeanEstimator");
verifyEqual(testCase, tableString(T, 'RNGManagerClass'), ...
    "sbso.rng.RNGManager");

oracle = problem.createEvaluationOracle();
result = oracle.evaluate([0.2 0.3], 4);

verifyClass(testCase, result, 'sbso.core.EvaluationResult');
verifyEqual(testCase, result.NumReplications, 4);
verifyEqual(testCase, result.objectiveEstimate(), 0.13, 'AbsTol', 1e-12);

end

function testObjectiveSenseMaximize(testCase)

problem = makeProblem( ...
    'IncludeConstraints', true, ...
    'ObjectiveSense', 'maximize');

T = problem.toTable();

verifyEqual(testCase, tableString(T, 'ObjectiveSense'), "maximize");

end

function testCreateEvaluationOracle(testCase)

problem = makeProblem('IncludeConstraints', true);
oracle = problem.createEvaluationOracle();

verifyClass(testCase, oracle, 'sbso.core.EvaluationOracle');

result = oracle.evaluate([0.2 0.3], 10);

verifyClass(testCase, result, 'sbso.core.EvaluationResult');
verifyEqual(testCase, result.X, [0.2 0.3], 'AbsTol', 1e-12);
verifyEqual(testCase, result.NumReplications, 10);
verifyEqual(testCase, result.objectiveEstimate(), 0.13, 'AbsTol', 1e-12);
verifyEqual(testCase, result.constraintEstimates(), -0.5, 'AbsTol', 1e-12);
verifyTrue(testCase, result.isFeasible());

end

function testDecisionSpaceDelegation(testCase)

problem = makeProblem('IncludeConstraints', true);

verifyTrue(testCase, problem.contains([0 0]));
verifyFalse(testCase, problem.contains([10 0]));

projected = problem.project([10 -10]);
verifyEqual(testCase, projected, [5 -5], 'AbsTol', 1e-12);

xKey = problem.key([0.2 0.3]);
verifyTrue(testCase, contains(string(xKey), "BoxSpace"));

end

function testToStruct(testCase)

problem = makeProblem('IncludeConstraints', true);
s = problem.toStruct();

verifyTrue(testCase, isstruct(s));

nameValue = getFieldEither(s, 'name', 'Name');
verifyEqual(testCase, string(nameValue), "toyProblem");

objectiveSense = getFieldEither(s, 'objectiveSense', 'ObjectiveSense');
verifyEqual(testCase, string(objectiveSense), "minimize");

metadata = getFieldEither(s, 'metadata', 'Metadata');
verifyTrue(testCase, isstruct(metadata));
verifyTrue(testCase, isfield(metadata, 'application'));
verifyEqual(testCase, string(metadata.application), "toy");

end

function testInvalidMissingDecisionSpaceThrows(testCase)

simulator = makeSimulator();
objectiveMap = @(out, x, ctx) out.objective; %#ok<NASGU>

expectAnyError(testCase, @() sbso.core.Problem( ...
    'Simulator', simulator, ...
    'ObjectiveMap', objectiveMap));

end

function testInvalidMissingSimulatorThrows(testCase)

decisionSpace = makeDecisionSpace();
objectiveMap = @(out, x, ctx) out.objective; %#ok<NASGU>

expectAnyError(testCase, @() sbso.core.Problem( ...
    'DecisionSpace', decisionSpace, ...
    'ObjectiveMap', objectiveMap));

end

function testInvalidMissingObjectiveMapThrows(testCase)

decisionSpace = makeDecisionSpace();
simulator = makeSimulator();

expectAnyError(testCase, @() sbso.core.Problem( ...
    'DecisionSpace', decisionSpace, ...
    'Simulator', simulator));

end

function testInvalidComponentTypesThrow(testCase)

decisionSpace = makeDecisionSpace();
simulator = makeSimulator();
objectiveMap = @(out, x, ctx) out.objective; %#ok<NASGU>
constraintMap = @(out, x, ctx) out.constraint; %#ok<NASGU>

expectAnyError(testCase, @() sbso.core.Problem( ...
    'DecisionSpace', struct(), ...
    'Simulator', simulator, ...
    'ObjectiveMap', objectiveMap));

expectAnyError(testCase, @() sbso.core.Problem( ...
    'DecisionSpace', decisionSpace, ...
    'Simulator', struct(), ...
    'ObjectiveMap', objectiveMap));

expectAnyError(testCase, @() sbso.core.Problem( ...
    'DecisionSpace', decisionSpace, ...
    'Simulator', simulator, ...
    'ObjectiveMap', "notAFunctionHandle"));

expectAnyError(testCase, @() sbso.core.Problem( ...
    'DecisionSpace', decisionSpace, ...
    'Simulator', simulator, ...
    'ObjectiveMap', objectiveMap, ...
    'Estimator', struct()));

expectAnyError(testCase, @() sbso.core.Problem( ...
    'DecisionSpace', decisionSpace, ...
    'Simulator', simulator, ...
    'ObjectiveMap', objectiveMap, ...
    'RNGManager', struct()));

expectAnyError(testCase, @() sbso.core.Problem( ...
    'DecisionSpace', decisionSpace, ...
    'Simulator', simulator, ...
    'ObjectiveMap', objectiveMap, ...
    'ConstraintMap', constraintMap, ...
    'FeasibilityAudit', struct()));

end

function testInvalidObjectiveSenseThrows(testCase)

expectAnyError(testCase, @() makeProblem( ...
    'ObjectiveSense', 'not-a-valid-sense'));

end

function testInvalidNameValuePairsThrow(testCase)

decisionSpace = makeDecisionSpace();
simulator = makeSimulator();
objectiveMap = @(out, x, ctx) out.objective; %#ok<NASGU>

expectAnyError(testCase, @() sbso.core.Problem( ...
    'DecisionSpace', decisionSpace, ...
    'Simulator', simulator, ...
    'ObjectiveMap'));

expectAnyError(testCase, @() sbso.core.Problem( ...
    'DecisionSpace', decisionSpace, ...
    'Simulator', simulator, ...
    'ObjectiveMap', objectiveMap, ...
    'UnknownOption', 1));

end

function testMetadataMustBeStruct(testCase)

expectAnyError(testCase, @() makeProblem( ...
    'Metadata', "metadataMustBeStruct"));

end

function testTableHasExpectedColumns(testCase)

problem = makeProblem('IncludeConstraints', true);
T = problem.toTable();

expectedColumns = { ...
    'Name', ...
    'ProblemId', ...
    'ObjectiveSense', ...
    'HasConstraints', ...
    'HasFeasibilityAudit', ...
    'DecisionSpaceClass', ...
    'SimulatorClass', ...
    'EstimatorClass', ...
    'RNGManagerClass', ...
    'FeasibilityAuditClass', ...
    'ObjectiveMapId', ...
    'ConstraintMapId', ...
    'CreatedAt', ...
    'UpdatedAt'};

for k = 1:numel(expectedColumns)
    verifyTrue(testCase, ...
        ismember(expectedColumns{k}, T.Properties.VariableNames), ...
        sprintf('Missing expected Problem table column: %s', expectedColumns{k}));
end

end

function problem = makeProblem(varargin)

includeConstraints = true;
useExplicitEstimator = true;
useExplicitRNGManager = true;
objectiveSense = 'minimize';
metadata = struct('application', 'toy');

if mod(numel(varargin), 2) ~= 0
    error('testProblem:InvalidNameValuePairs', ...
        'Helper arguments must be name-value pairs.');
end

for k = 1:2:numel(varargin)
    name = lower(string(varargin{k}));
    value = varargin{k + 1};

    switch name
        case "includeconstraints"
            includeConstraints = logical(value);

        case "useexplicitestimator"
            useExplicitEstimator = logical(value);

        case "useexplicitrngmanager"
            useExplicitRNGManager = logical(value);

        case "objectivesense"
            objectiveSense = value;

        case "metadata"
            metadata = value;

        otherwise
            error('testProblem:UnknownHelperOption', ...
                'Unknown makeProblem option: %s.', varargin{k});
    end
end

decisionSpace = makeDecisionSpace();
simulator = makeSimulator();

objectiveMap = @(out, x, ctx) out.objective;
constraintMap = @(out, x, ctx) out.constraint;

args = { ...
    'Name', 'toyProblem', ...
    'DecisionSpace', decisionSpace, ...
    'Simulator', simulator, ...
    'ObjectiveMap', objectiveMap, ...
    'ObjectiveSense', objectiveSense, ...
    'Metadata', metadata};

if useExplicitEstimator
    args = [args, {'Estimator', sbso.estimation.MeanEstimator()}]; %#ok<AGROW>
end

if useExplicitRNGManager
    args = [args, {'RNGManager', sbso.rng.RNGManager(12345)}]; %#ok<AGROW>
end

if includeConstraints
    feasibilityAudit = sbso.constraints.FeasibilityAudit( ...
        'Rule', 'point-estimate', ...
        'Tolerance', 0, ...
        'ConstraintNames', "linearConstraint");

    args = [args, { ...
        'ConstraintMap', constraintMap, ...
        'FeasibilityAudit', feasibilityAudit}]; %#ok<AGROW>
end

problem = sbso.core.Problem(args{:});

end

function decisionSpace = makeDecisionSpace()

decisionSpace = sbso.space.BoxSpace([-5 -5], [5 5]);

end

function simulator = makeSimulator()

simulator = sbso.simulation.FunctionSimulator( ...
    @toySimulator, ...
    'Name', 'toySimulator', ...
    'Metadata', struct('version', 'test-1.0'));

end

function output = toySimulator(x, context) %#ok<INUSD>

output = struct();
output.objective = sum(x.^2);
output.constraint = x(1) + x(2) - 1;

end

function value = tableString(T, variableName)

value = T.(variableName);
value = value(1);

if iscell(value)
    value = value{1};
end

value = string(value);

end

function value = tableLogical(T, variableName)

value = T.(variableName);
value = value(1);

if iscell(value)
    value = value{1};
end

value = logical(value);

end

function value = getFieldEither(s, lowerName, upperName)

if isfield(s, lowerName)
    value = s.(lowerName);
elseif isfield(s, upperName)
    value = s.(upperName);
else
    error('testProblem:MissingStructField', ...
        'Expected field "%s" or "%s" was not found.', lowerName, upperName);
end

end

function expectAnyError(testCase, functionHandle)

didThrow = false;

try
    functionHandle();
catch
    didThrow = true;
end

verifyTrue(testCase, didThrow, ...
    'Expected an error, but no error was thrown.');

end
