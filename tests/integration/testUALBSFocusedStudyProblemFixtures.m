function tests = testUALBSFocusedStudyProblemFixtures
%TESTUALBSFOCUSEDSTUDYPROBLEM_FIXTURES Focused E1-A fixture tests.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
originalRng = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRng));
addpath(fullfile(repoRoot, 'scripts'));
setupPath();
addpath(localFocusedStudyDir());
end

function testFactoriesReturnFrozenUnconstrainedProblems(testCase)
specifications = localProblemSpecifications();
requestedSeed = 2468;
requestedProtocol = "fixture-verification-protocol";
requestedConfidenceLevel = 0.91;
callerMetadata = struct('campaignLabel', "fixture-verification");
defaultProtocols = strings(1, numel(specifications));

for k = 1:numel(specifications)
    specification = specifications(k);
    problem = specification.Factory( ...
        'GlobalSeed', requestedSeed, ...
        'RNGProtocolId', requestedProtocol, ...
        'ConfidenceLevel', requestedConfidenceLevel, ...
        'Metadata', callerMetadata);

    verifyClass(testCase, problem, 'sbso.core.Problem');
    verifyEqual(testCase, string(problem.Name), specification.Name);
    verifyEqual(testCase, string(problem.ProblemId), ...
        specification.ProblemId);
    verifyEqual(testCase, string(problem.ObjectiveSense), "minimize");
    verifyFalse(testCase, problem.hasConstraints());

    verifyClass(testCase, problem.DecisionSpace, 'sbso.space.BoxSpace');
    verifyEqual(testCase, problem.DecisionSpace.Dimension, 2);
    verifyEqual(testCase, problem.DecisionSpace.LowerBound, ...
        [-5 -5], 'AbsTol', 0);
    verifyEqual(testCase, problem.DecisionSpace.UpperBound, ...
        [5 5], 'AbsTol', 0);

    verifyClass(testCase, problem.Estimator, ...
        'sbso.estimation.MeanEstimator');
    verifyEqual(testCase, problem.Estimator.ConfidenceLevel, ...
        requestedConfidenceLevel, 'AbsTol', 0);

    verifyEqual(testCase, problem.RNGManager.GlobalSeed, requestedSeed);
    verifyEqual(testCase, string(problem.RNGManager.RNGProtocolId), ...
        requestedProtocol);
    verifyEqual(testCase, string(problem.RNGManager.StreamType), ...
        "mt19937ar");
    verifyTrue(testCase, problem.RNGManager.UseStreams);
    verifyEqual(testCase, string(problem.RNGManager.SeedMode), ...
        "evaluation");

    verifyEqual(testCase, string(problem.Metadata.studyName), ...
        "ualbsFocusedStudy");
    verifyEqual(testCase, string(problem.Metadata.problemKey), ...
        specification.ProblemKey);
    verifyEqual(testCase, string(problem.Metadata.definitionVersion), "1");
    verifyEqual(testCase, string(problem.Metadata.campaignLabel), ...
        "fixture-verification");

    defaultProblem = specification.Factory();
    verifyEqual(testCase, defaultProblem.RNGManager.GlobalSeed, 0);
    verifyEqual(testCase, defaultProblem.Estimator.ConfidenceLevel, ...
        0.95, 'AbsTol', 0);
    defaultProtocols(k) = string( ...
        defaultProblem.RNGManager.RNGProtocolId);
end

verifyEqual(testCase, numel(unique(defaultProtocols)), 3);
end

function testFactoriesRejectScientificOverrides(testCase)
specifications = localProblemSpecifications();
forbiddenOptions = { ...
    'Centre', ...
    'Dimension', ...
    'LowerBound', ...
    'UpperBound', ...
    'Eta', ...
    'Theta', ...
    'NoiseVariance'};

for k = 1:numel(specifications)
    specification = specifications(k);
    for j = 1:numel(forbiddenOptions)
        optionName = forbiddenOptions{j};
        verifyError(testCase, ...
            @() specification.Factory(optionName, 0), ...
            char(specification.UnknownOptionId));
    end
end
end

function testSimulatorInputAndContextValidation(testCase)
specifications = localProblemSpecifications();
manager = sbso.rng.RNGManager(17);

for k = 1:numel(specifications)
    specification = specifications(k);
    simulatorFunction = specification.SimulatorFunction;
    context = manager.createContext(1, 1);

    verifyError(testCase, @() simulatorFunction([1 2 3], context), ...
        char(specification.InvalidDecisionId));
    verifyError(testCase, @() simulatorFunction([1 NaN], context), ...
        char(specification.InvalidDecisionId));
    verifyError(testCase, @() simulatorFunction("invalid", context), ...
        char(specification.InvalidDecisionId));
    verifyError(testCase, @() simulatorFunction([1 2], struct()), ...
        char(specification.MissingStreamId));
end

rowContext = manager.createContext(2, 1);
columnContext = manager.createContext(2, 1);
rowOutput = p1HomoscedasticSphereSimulator([0.5 -0.5], rowContext);
columnOutput = p1HomoscedasticSphereSimulator([0.5; -0.5], columnContext);
verifyEqual(testCase, rowOutput.objective, columnOutput.objective, ...
    'AbsTol', 0);
end

function testP1ExactReplicationEquation(testCase)
problem = makeP1HomoscedasticSphereProblem( ...
    'GlobalSeed', 1101, ...
    'RNGProtocolId', 'p1-equation-check');
x = [0.25 2.75];
evaluationId = 71;
replicationIndex = 3;

[observed, z] = localObservedAndReferenceDraw( ...
    problem, x, evaluationId, replicationIndex, 4);
expected = localSphereMean(x) + z;

verifyEqual(testCase, observed, expected, 'AbsTol', 0);
end

function testP2ExactReplicationEquationsAndFrozenVariances(testCase)
problem = makeP2HeteroscedasticSphereProblem( ...
    'GlobalSeed', 2202, ...
    'RNGProtocolId', 'p2-equation-check');
points = [ ...
    -5 -5; ...
     5  5; ...
     1.5 -1.5];
conditionalVariances = 1 + 0.8 * ...
    ((points(:, 1) + points(:, 2)) / 10);

verifyEqual(testCase, conditionalVariances, [0.2; 1.8; 1.0], ...
    'AbsTol', eps(2));

for k = 1:size(points, 1)
    x = points(k, :);
    evaluationId = 80 + k;
    replicationIndex = 2;
    [observed, z] = localObservedAndReferenceDraw( ...
        problem, x, evaluationId, replicationIndex, 3);
    expected = localSphereMean(x) + ...
        sqrt(conditionalVariances(k)) * z;

    verifyEqual(testCase, observed, expected, 'AbsTol', 0);
end
end

function testP3ExactRotationAndReplicationEquation(testCase)
problem = makeP3F8F2DerivedProblem( ...
    'GlobalSeed', 3303, ...
    'RNGProtocolId', 'p3-equation-check');
x = [-2.25 3.5];
evaluationId = 93;
replicationIndex = 2;

[observed, gaussianDraw] = localObservedAndReferenceDraw( ...
    problem, x, evaluationId, replicationIndex, 3);
[expectedObjective, ~, ~] = localP3ExpectedObjective(x);
expected = expectedObjective + gaussianDraw;

verifyEqual(testCase, observed, expected, 'AbsTol', 0);

[centreExpectedObjective, centreZ, centreT] = ...
    localP3ExpectedObjective([1.5 -1.5]);
verifyEqual(testCase, centreZ, [1; 1], 'AbsTol', 0);
verifyEqual(testCase, centreT, 0, 'AbsTol', 0);
verifyEqual(testCase, centreExpectedObjective, 0, 'AbsTol', 0);
end

function testDeterministicReplayFromFreshProblemAndOracle(testCase)
specifications = localProblemSpecifications();
x = [-1.25 0.75];
evaluationId = 121;
numReplications = 5;

for k = 1:numel(specifications)
    factory = specifications(k).Factory;
    args = { ...
        'GlobalSeed', 4404, ...
        'RNGProtocolId', 'fresh-construction-replay'};
    problem1 = factory(args{:});
    problem2 = factory(args{:});
    oracle1 = problem1.createEvaluationOracle();
    oracle2 = problem2.createEvaluationOracle();

    result1 = oracle1.evaluate( ...
        x, numReplications, 'EvaluationId', evaluationId);
    result2 = oracle2.evaluate( ...
        x, numReplications, 'EvaluationId', evaluationId);

    verifyEqual(testCase, result1.MappedOutputs.objective, ...
        result2.MappedOutputs.objective, 'AbsTol', 0);
    verifyEqual(testCase, result1.RNGMetadata.seeds, ...
        result2.RNGMetadata.seeds, 'AbsTol', 0);
end
end

function testOracleEvaluationsLeaveGlobalRNGUnchanged(testCase)
rng(5522, 'twister');
stateBefore = rng();
specifications = localProblemSpecifications();

for k = 1:numel(specifications)
    problem = specifications(k).Factory( ...
        'GlobalSeed', 5505, ...
        'RNGProtocolId', 'global-rng-isolation');
    oracle = problem.createEvaluationOracle();
    oracle.evaluate([0.5 -0.5], 3, 'EvaluationId', 130 + k);
end

stateAfter = rng();
verifyEqual(testCase, stateAfter, stateBefore);
end

function testNoPrivilegedMetadataOrSimulatorOutputs(testCase)
specifications = localProblemSpecifications();
allowedMetadataFields = sort([ ...
    "definitionVersion"; ...
    "problemKey"; ...
    "studyName"]);

for k = 1:numel(specifications)
    problem = specifications(k).Factory();
    verifyEqual(testCase, sort(string(fieldnames(problem.Metadata))), ...
        allowedMetadataFields);
    verifyEqual(testCase, ...
        sort(string(fieldnames(problem.Simulator.Metadata))), ...
        allowedMetadataFields);
    verifyEqual(testCase, ...
        sort(string(fieldnames(problem.RNGManager.Metadata))), ...
        allowedMetadataFields);

    context = problem.RNGManager.createContext(141, 1);
    output = problem.Simulator.simulate([0 0], context);
    verifyEqual(testCase, fieldnames(output), {'objective'});
    verifyTrue(testCase, isnumeric(output.objective));
    verifyTrue(testCase, isscalar(output.objective));
    verifyTrue(testCase, isfinite(output.objective));
end
end

function testSourceLevelArchitectureRestrictions(testCase)
specifications = localProblemSpecifications();
allProductionPaths = strings(1, 2 * numel(specifications));

for k = 1:numel(specifications)
    allProductionPaths(2 * k - 1) = fullfile( ...
        localFocusedStudyDir(), specifications(k).SimulatorFile);
    allProductionPaths(2 * k) = fullfile( ...
        localFocusedStudyDir(), specifications(k).FactoryFile);
end

for k = 1:numel(allProductionPaths)
    source = lower(fileread(allProductionPaths(k)));
    verifyFalse(testCase, contains(source, 'coco'), allProductionPaths(k));
    verifyFalse(testCase, contains(source, 'sbso.algorithms'), ...
        allProductionPaths(k));
    verifyFalse(testCase, contains(source, 'createevaluationoracle'), ...
        allProductionPaths(k));
end

for k = 1:numel(specifications)
    sourcePath = fullfile( ...
        localFocusedStudyDir(), specifications(k).SimulatorFile);
    source = lower(localExecutableSource(sourcePath));
    compactSource = regexprep(source, '\s+', '');

    gaussianCalls = regexp(source, '\<randn\s*\(', 'match');
    verifyEqual(testCase, numel(gaussianCalls), 1, sourcePath);
    verifyTrue(testCase, contains( ...
        compactSource, 'randn(context.stream)'), sourcePath);
    verifyEmpty(testCase, regexp( ...
        source, '\<rand\s*\(|\<rng\s*\(', 'once'), sourcePath);
    verifyEmpty(testCase, regexp( ...
        source, '\<(min|max|round|ceil|floor)\s*\(', 'once'), sourcePath);
    verifyEmpty(testCase, regexp( ...
        source, '\<(for|while)\>', 'once'), sourcePath);

    forbiddenText = [ ...
        "resampl"; ...
        "reject"; ...
        "clip"; ...
        "censor"; ...
        "project"; ...
        "solver"];
    for j = 1:numel(forbiddenText)
        verifyFalse(testCase, contains(source, forbiddenText(j)), ...
            sourcePath + ": " + forbiddenText(j));
    end
end
end

function [observed, gaussianDraw] = localObservedAndReferenceDraw( ...
        problem, x, evaluationId, replicationIndex, numReplications)
context = problem.RNGManager.createContext(evaluationId, replicationIndex);
referenceStream = RandStream('mt19937ar', 'Seed', context.Seed);
gaussianDraw = randn(referenceStream);

oracle = problem.createEvaluationOracle();
result = oracle.evaluate( ...
    x, numReplications, 'EvaluationId', evaluationId);
observed = result.MappedOutputs.objective(replicationIndex);
end

function value = localSphereMean(x)
xRow = double(x(:).');
value = (xRow(1) - 1.5).^2 + (xRow(2) + 1.5).^2;
end

function [value, z, t] = localP3ExpectedObjective(x)
xRow = double(x(:).');
theta = pi / 6;
d1 = xRow(1) - 1.5;
d2 = xRow(2) + 1.5;
z1 = 1 + cos(theta) * d1 - sin(theta) * d2;
z2 = 1 + sin(theta) * d1 + cos(theta) * d2;
z = [z1; z2];
t = 100 * (z1.^2 - z2).^2 + (1 - z1).^2;
value = 1 + t / 4000 - cos(t);
end

function source = localExecutableSource(pathString)
text = fileread(pathString);
lines = regexp(text, '\r\n|\n|\r', 'split');
keep = true(size(lines));

for k = 1:numel(lines)
    keep(k) = ~startsWith(strtrim(lines{k}), '%');
end

source = strjoin(lines(keep), newline);
end

function specifications = localProblemSpecifications()
specifications = [ ...
    struct( ...
        'Factory', @makeP1HomoscedasticSphereProblem, ...
        'SimulatorFunction', @p1HomoscedasticSphereSimulator, ...
        'Name', "P1HomoscedasticStochasticSphere", ...
        'ProblemId', "ualbsFocusedStudy_p1_hss_v1", ...
        'ProblemKey', "p1", ...
        'FactoryFile', "makeP1HomoscedasticSphereProblem.m", ...
        'SimulatorFile', "p1HomoscedasticSphereSimulator.m", ...
        'UnknownOptionId', ...
            "SBSO:makeP1HomoscedasticSphereProblem:UnknownOption", ...
        'InvalidDecisionId', ...
            "SBSO:p1HomoscedasticSphereSimulator:InvalidDecision", ...
        'MissingStreamId', ...
            "SBSO:p1HomoscedasticSphereSimulator:MissingStreamContext"), ...
    struct( ...
        'Factory', @makeP2HeteroscedasticSphereProblem, ...
        'SimulatorFunction', @p2HeteroscedasticSphereSimulator, ...
        'Name', "P2HeteroscedasticStochasticSphere", ...
        'ProblemId', "ualbsFocusedStudy_p2_hes_v1", ...
        'ProblemKey', "p2", ...
        'FactoryFile', "makeP2HeteroscedasticSphereProblem.m", ...
        'SimulatorFile', "p2HeteroscedasticSphereSimulator.m", ...
        'UnknownOptionId', ...
            "SBSO:makeP2HeteroscedasticSphereProblem:UnknownOption", ...
        'InvalidDecisionId', ...
            "SBSO:p2HeteroscedasticSphereSimulator:InvalidDecision", ...
        'MissingStreamId', ...
            "SBSO:p2HeteroscedasticSphereSimulator:MissingStreamContext"), ...
    struct( ...
        'Factory', @makeP3F8F2DerivedProblem, ...
        'SimulatorFunction', @p3F8F2DerivedSimulator, ...
        'Name', "P3StochasticF8F2Derived", ...
        'ProblemId', "ualbsFocusedStudy_p3_f8f2d_v1", ...
        'ProblemKey', "p3", ...
        'FactoryFile', "makeP3F8F2DerivedProblem.m", ...
        'SimulatorFile', "p3F8F2DerivedSimulator.m", ...
        'UnknownOptionId', ...
            "SBSO:makeP3F8F2DerivedProblem:UnknownOption", ...
        'InvalidDecisionId', ...
            "SBSO:p3F8F2DerivedSimulator:InvalidDecision", ...
        'MissingStreamId', ...
            "SBSO:p3F8F2DerivedSimulator:MissingStreamContext")];
end

function directory = localFocusedStudyDir()
directory = fullfile(localRepoRoot(), 'examples', 'ualbsFocusedStudy');
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
integrationDir = fileparts(thisFile);
testsDir = fileparts(integrationDir);
repoRoot = fileparts(testsDir);
end
