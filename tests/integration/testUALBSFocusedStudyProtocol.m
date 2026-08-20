function tests = testUALBSFocusedStudyProtocol
%TESTUALBSFOCUSEDSTUDYPROTOCOL Focused E1-B protocol-planning tests.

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

function testProtocolIdentityAndCardinalities(testCase)
protocol = makeUALBSFocusedStudyProtocol();

verifyTrue(testCase, isstruct(protocol));
verifyTrue(testCase, isscalar(protocol));
verifyEqual(testCase, protocol.ProtocolId, ...
    "sbso-ualbs-abs-focused-empirical-v1");
verifyEqual(testCase, protocol.ProtocolVersion, "1.0");
verifyEqual(testCase, protocol.SchemaVersion, ...
    "sbso-ualbs-abs-focused-evidence-v1");
verifyEqual(testCase, protocol.IdentifierPrefix, ...
    "sbso-ualbs-study-v1");
verifyEqual(testCase, protocol.AttemptIndex, 1);
verifyEqual(testCase, height(protocol.Problems), 3);
verifyEqual(testCase, height(protocol.Solvers), 2);
verifyEqual(testCase, height(protocol.Budgets), 3);
verifyEqual(testCase, protocol.N0, 10);
verifyEqual(testCase, protocol.Ninit, 10);
verifyEqual(testCase, protocol.M, 20);
end

function testFrozenProblemSolverAndBudgetDefinitions(testCase)
protocol = makeUALBSFocusedStudyProtocol();
problems = protocol.Problems;
solvers = protocol.Solvers;
budgets = protocol.Budgets;

verifyEqual(testCase, problems.ProblemKey, ["p1"; "p2"; "p3"]);
verifyEqual(testCase, problems.ProblemIndex, (1:3)');
verifyEqual(testCase, problems.ProblemFactory, [ ...
    "makeP1HomoscedasticSphereProblem"; ...
    "makeP2HeteroscedasticSphereProblem"; ...
    "makeP3F8F2DerivedProblem"]);
verifyEqual(testCase, problems.SimulatorName, [ ...
    "p1HomoscedasticSphereSimulator"; ...
    "p2HeteroscedasticSphereSimulator"; ...
    "p3F8F2DerivedSimulator"]);
verifyEqual(testCase, problems.ProblemName, [ ...
    "P1HomoscedasticStochasticSphere"; ...
    "P2HeteroscedasticStochasticSphere"; ...
    "P3StochasticF8F2Derived"]);
verifyEqual(testCase, problems.ProblemId, [ ...
    "ualbsFocusedStudy_p1_hss_v1"; ...
    "ualbsFocusedStudy_p2_hes_v1"; ...
    "ualbsFocusedStudy_p3_f8f2d_v1"]);
verifyEqual(testCase, problems.DefinitionVersion, repmat("1", 3, 1));

verifyEqual(testCase, solvers.SolverKey, ["abs"; "ualbs"]);
verifyEqual(testCase, solvers.SolverIndex, (1:2)');
verifyEqual(testCase, solvers.SolverClass, [ ...
    "sbso.algorithms.ArchiveBandSearch"; ...
    "sbso.algorithms.UncertaintyAwareLipschitzBandSearch"]);

verifyEqual(testCase, budgets.BudgetKey, ...
    ["tight"; "moderate"; "larger"]);
verifyEqual(testCase, budgets.BudgetIndex, (1:3)');
verifyEqual(testCase, budgets.Bopt, [250; 500; 1000]);
verifyEqual(testCase, budgets.NumCandidates, [25; 50; 100]);
verifyEqual(testCase, budgets.AcquisitionStageCount, [15; 40; 90]);
verifyEqual(testCase, mod(budgets.Bopt, protocol.N0), zeros(3, 1));
end

function testPlanSchemaCardinalityAndStableIdentifiers(testCase)
protocol = makeUALBSFocusedStudyProtocol();
plan = planUALBSFocusedStudyRuns(protocol);

requiredNames = { ...
    'ProtocolId', ...
    'ProtocolVersion', ...
    'RunId', ...
    'PairId', ...
    'AttemptId', ...
    'ProblemKey', ...
    'ProblemIndex', ...
    'SolverKey', ...
    'SolverIndex', ...
    'BudgetKey', ...
    'BudgetIndex', ...
    'Bopt', ...
    'NumCandidates', ...
    'NumReplicationsPerCandidate', ...
    'MacroReplicationIndex', ...
    'CandidateSeed', ...
    'OptimisationGlobalSeed', ...
    'OptimisationRNGProtocolId', ...
    'ValidationGlobalSeed', ...
    'ValidationRNGProtocolId', ...
    'Nval', ...
    'SolverConfigurationKey'};

verifyTrue(testCase, istable(plan));
verifyEqual(testCase, height(plan), 360);
verifyTrue(testCase, all(ismember( ...
    requiredNames, plan.Properties.VariableNames)));
verifyEqual(testCase, unique(plan.ProtocolId), protocol.ProtocolId);
verifyEqual(testCase, unique(plan.ProtocolVersion), ...
    protocol.ProtocolVersion);
verifyEqual(testCase, unique(plan.SchemaVersion), ...
    protocol.SchemaVersion);
verifyEqual(testCase, numel(unique(plan.RunId)), 360);
verifyEqual(testCase, numel(unique(plan.AttemptId)), 360);
verifyEqual(testCase, numel(unique(plan.PairId)), 180);
verifyTrue(testCase, all(endsWith(plan.AttemptId, "-a01")));
verifyTrue(testCase, all(plan.RunId == extractBefore( ...
    plan.AttemptId, strlength(plan.AttemptId) - 3)));
verifyTrue(testCase, all(lower(plan.RunId) == plan.RunId));
verifyTrue(testCase, all(lower(plan.PairId) == plan.PairId));
verifyTrue(testCase, all(lower(plan.AttemptId) == plan.AttemptId));
end

function testPairingAndSeedRoleInvariants(testCase)
protocol = makeUALBSFocusedStudyProtocol();
plan = planUALBSFocusedStudyRuns(protocol);
pairing = protocol.Pairing;
[~, ~, pairGroup] = unique(plan.PairId);
pairCounts = accumarray(pairGroup, 1);
paired = sortrows(plan, {'PairId', 'SolverIndex'});
absRows = 1:2:height(paired);
ualbsRows = 2:2:height(paired);

verifyEqual(testCase, pairing.PairCoordinates, ...
    ["ProblemKey", "BudgetKey", "MacroReplicationIndex"]);
verifyTrue(testCase, pairing.SharedCandidateSeedAcrossSolvers);
verifyFalse(testCase, pairing.OptimisationSimulationCRN);
verifyFalse(testCase, pairing.ValidationCRN);
verifyFalse(testCase, pairing.SharedCandidateSeedIsCRN);
verifyEqual(testCase, pairCounts, 2 * ones(180, 1));
verifyEqual(testCase, paired.PairId(absRows), paired.PairId(ualbsRows));
verifyEqual(testCase, paired.SolverKey(absRows), ...
    repmat("abs", 180, 1));
verifyEqual(testCase, paired.SolverKey(ualbsRows), ...
    repmat("ualbs", 180, 1));
verifyEqual(testCase, paired.CandidateSeed(absRows), ...
    paired.CandidateSeed(ualbsRows));
verifyNotEqual(testCase, paired.OptimisationGlobalSeed(absRows), ...
    paired.OptimisationGlobalSeed(ualbsRows));
verifyNotEqual(testCase, paired.ValidationGlobalSeed(absRows), ...
    paired.ValidationGlobalSeed(ualbsRows));

[~, ~, candidateGroup] = unique(plan.CandidateSeed);
candidateCounts = accumarray(candidateGroup, 1);
verifyEqual(testCase, numel(candidateCounts), 180);
verifyEqual(testCase, candidateCounts, 2 * ones(180, 1));
verifyEqual(testCase, numel(unique(plan.OptimisationGlobalSeed)), 360);
verifyEqual(testCase, numel(unique(plan.ValidationGlobalSeed)), 360);
verifyEmpty(testCase, intersect( ...
    unique(plan.CandidateSeed), unique(plan.OptimisationGlobalSeed)));
verifyEmpty(testCase, intersect( ...
    unique(plan.CandidateSeed), unique(plan.ValidationGlobalSeed)));
verifyEmpty(testCase, intersect( ...
    unique(plan.OptimisationGlobalSeed), ...
    unique(plan.ValidationGlobalSeed)));
verifyEqual(testCase, plan.OptimisationRNGProtocolId, ...
    plan.RunId + "-opt-rng");
verifyEqual(testCase, plan.ValidationRNGProtocolId, ...
    plan.RunId + "-val-rng");
verifyEqual(testCase, numel(unique(plan.OptimisationRNGProtocolId)), 360);
verifyEqual(testCase, numel(unique(plan.ValidationRNGProtocolId)), 360);
verifyEmpty(testCase, intersect( ...
    plan.OptimisationRNGProtocolId, plan.ValidationRNGProtocolId));
end

function testExactSeedFormulaAndRNGManagerAcceptance(testCase)
protocol = makeUALBSFocusedStudyProtocol();
plan = planUALBSFocusedStudyRuns(protocol);
schedule = protocol.SeedSchedule;

expectedCandidate = schedule.CandidateBase + ...
    schedule.CandidateProblemStride * plan.ProblemIndex + ...
    schedule.CandidateBudgetStride * plan.BudgetIndex + ...
    schedule.MacroReplicationStride * plan.MacroReplicationIndex;
expectedOptimisation = schedule.OptimisationBase + ...
    schedule.SimulationProblemStride * plan.ProblemIndex + ...
    schedule.SimulationSolverStride * plan.SolverIndex + ...
    schedule.SimulationBudgetStride * plan.BudgetIndex + ...
    schedule.MacroReplicationStride * plan.MacroReplicationIndex;
expectedValidation = schedule.ValidationBase + ...
    schedule.SimulationProblemStride * plan.ProblemIndex + ...
    schedule.SimulationSolverStride * plan.SolverIndex + ...
    schedule.SimulationBudgetStride * plan.BudgetIndex + ...
    schedule.MacroReplicationStride * plan.MacroReplicationIndex;

verifyEqual(testCase, plan.CandidateSeed, expectedCandidate);
verifyEqual(testCase, plan.OptimisationGlobalSeed, expectedOptimisation);
verifyEqual(testCase, plan.ValidationGlobalSeed, expectedValidation);

allSeeds = unique([ ...
    plan.CandidateSeed; ...
    plan.OptimisationGlobalSeed; ...
    plan.ValidationGlobalSeed]);
accepted = true;
for k = 1:numel(allSeeds)
    manager = sbso.rng.RNGManager(allSeeds(k));
    accepted = accepted && manager.GlobalSeed == allSeeds(k);
end
verifyTrue(testCase, accepted);
end

function testRepresentativeFirstMiddleAndLastCells(testCase)
plan = planUALBSFocusedStudyRuns(makeUALBSFocusedStudyProtocol());

first = localPlanRow(plan, "p1", "abs", "tight", 1);
verifyEqual(testCase, first.PairId, ...
    "sbso-ualbs-study-v1-p1-tight-m01");
verifyEqual(testCase, first.RunId, ...
    "sbso-ualbs-study-v1-p1-abs-tight-m01");
verifyEqual(testCase, first.AttemptId, first.RunId + "-a01");
verifyEqual(testCase, first.CandidateSeed, 10010101);
verifyEqual(testCase, first.OptimisationGlobalSeed, 101101001);
verifyEqual(testCase, first.ValidationGlobalSeed, 201101001);

middle = localPlanRow(plan, "p2", "ualbs", "moderate", 10);
verifyEqual(testCase, middle.PairId, ...
    "sbso-ualbs-study-v1-p2-moderate-m10");
verifyEqual(testCase, middle.RunId, ...
    "sbso-ualbs-study-v1-p2-ualbs-moderate-m10");
verifyEqual(testCase, middle.AttemptId, middle.RunId + "-a01");
verifyEqual(testCase, middle.CandidateSeed, 10020210);
verifyEqual(testCase, middle.OptimisationGlobalSeed, 102202010);
verifyEqual(testCase, middle.ValidationGlobalSeed, 202202010);

last = localPlanRow(plan, "p3", "ualbs", "larger", 20);
verifyEqual(testCase, last.PairId, ...
    "sbso-ualbs-study-v1-p3-larger-m20");
verifyEqual(testCase, last.RunId, ...
    "sbso-ualbs-study-v1-p3-ualbs-larger-m20");
verifyEqual(testCase, last.AttemptId, last.RunId + "-a01");
verifyEqual(testCase, last.CandidateSeed, 10030320);
verifyEqual(testCase, last.OptimisationGlobalSeed, 103203020);
verifyEqual(testCase, last.ValidationGlobalSeed, 203203020);
end

function testFrozenSolverConfigurations(testCase)
protocol = makeUALBSFocusedStudyProtocol();
plan = planUALBSFocusedStudyRuns(protocol);
expectedCommon = localExpectedCommonSolverConfiguration();

verifyEqual(testCase, protocol.CommonSolverConfiguration, expectedCommon);
verifyEqual(testCase, protocol.UALBSConfiguration, ...
    struct('UncertaintyMultiplier', 1));
verifyTrue(testCase, iscell(plan.SolverConfiguration));

expectedKeys = [ ...
    "sbso-ualbs-study-v1-abs-tight-config"; ...
    "sbso-ualbs-study-v1-abs-moderate-config"; ...
    "sbso-ualbs-study-v1-abs-larger-config"; ...
    "sbso-ualbs-study-v1-ualbs-tight-config"; ...
    "sbso-ualbs-study-v1-ualbs-moderate-config"; ...
    "sbso-ualbs-study-v1-ualbs-larger-config"];
verifyEqual(testCase, sort(unique(plan.SolverConfigurationKey)), ...
    sort(expectedKeys));
verifyEqual(testCase, plan.SolverConfigurationKey, ...
    protocol.IdentifierPrefix + "-" + plan.SolverKey + "-" + ...
        plan.BudgetKey + "-config");

[uniqueKeys, ~, keyGroup] = unique(plan.SolverConfigurationKey);
keyCounts = accumarray(keyGroup, 1);
verifyEqual(testCase, numel(uniqueKeys), 6);
verifyEqual(testCase, keyCounts, 60 * ones(6, 1));

allConfigurationsMatch = true;
for rowIndex = 1:height(plan)
    expected = expectedCommon;
    expected.NumCandidates = plan.NumCandidates(rowIndex);
    expected.MaxOptimisationReplications = plan.Bopt(rowIndex);

    if plan.SolverKey(rowIndex) == "ualbs"
        expected.UncertaintyMultiplier = 1;
    end

    actual = plan.SolverConfiguration{rowIndex};
    allConfigurationsMatch = allConfigurationsMatch && ...
        isequaln(actual, expected);
    allConfigurationsMatch = allConfigurationsMatch && ...
        actual.AllowReevaluation == false;
    allConfigurationsMatch = allConfigurationsMatch && ...
        ~isfield(actual, 'CandidateSeed');

    if plan.SolverKey(rowIndex) == "abs"
        allConfigurationsMatch = allConfigurationsMatch && ...
            ~isfield(actual, 'UncertaintyMultiplier');
    else
        allConfigurationsMatch = allConfigurationsMatch && ...
            isfield(actual, 'UncertaintyMultiplier') && ...
            actual.UncertaintyMultiplier == 1;
    end
end

verifyTrue(testCase, allConfigurationsMatch);
for keyIndex = 1:numel(uniqueKeys)
    rows = find(keyGroup == keyIndex);
    referenceConfiguration = plan.SolverConfiguration{rows(1)};
    sameConfiguration = true;
    for rowIndex = rows(:).'
        sameConfiguration = sameConfiguration && isequaln( ...
            plan.SolverConfiguration{rowIndex}, referenceConfiguration);
    end
    verifyTrue(testCase, sameConfiguration, uniqueKeys(keyIndex));
end
verifyEqual(testCase, unique(plan.NumInitialCandidates), 10);
verifyEqual(testCase, unique(plan.NumReplicationsPerCandidate), 10);
verifyEqual(testCase, unique(plan.Nval), 400);
end

function testFrozenValidationSpecification(testCase)
protocol = makeUALBSFocusedStudyProtocol();
expected = struct();
expected.Nval = 400;
expected.ConfidenceLevel = 0.95;
expected.CandidateSource = "incumbent";
expected.SelectionRule = "min-objective";
expected.ShortlistSize = 1;
expected.AllowDiagnosticFallback = false;
expected.MaxValidationReplications = 400;

verifyEqual(testCase, protocol.Validation, expected);
verifyEqual(testCase, protocol.RNGConfiguration.StreamType, "mt19937ar");
verifyTrue(testCase, protocol.RNGConfiguration.UseStreams);
verifyEqual(testCase, protocol.RNGConfiguration.SeedMode, "evaluation");
end

function testDeterministicConstructionAndGlobalRNGIsolation(testCase)
rng(86420, 'twister');
stateBefore = rng();
protocol1 = makeUALBSFocusedStudyProtocol();
plan1 = planUALBSFocusedStudyRuns(protocol1);
stateAfterFirst = rng();
protocol2 = makeUALBSFocusedStudyProtocol();
plan2 = planUALBSFocusedStudyRuns(protocol2);
stateAfterSecond = rng();

verifyEqual(testCase, protocol1, protocol2);
verifyEqual(testCase, plan1, plan2);
verifyEqual(testCase, stateAfterFirst, stateBefore);
verifyEqual(testCase, stateAfterSecond, stateBefore);
end

function testPlanningArchitectureAndSchemaBoundaries(testCase)
protocol = makeUALBSFocusedStudyProtocol();
plan = planUALBSFocusedStudyRuns(protocol);
plannerSource = lower(localExecutableSource(localPlannerPath()));

forbiddenCalls = [ ...
    "simulate("; ...
    ".simulate("; ...
    "createevaluationoracle"; ...
    ".evaluate("; ...
    ".solve("; ...
    ".validate("; ...
    "validationprotocol("; ...
    "archivebandsearch("; ...
    "uncertaintyawarelipschitzbandsearch("; ...
    "makep1homoscedasticsphereproblem("; ...
    "makep2heteroscedasticsphereproblem("; ...
    "makep3f8f2derivedproblem("];

for k = 1:numel(forbiddenCalls)
    verifyFalse(testCase, contains(plannerSource, forbiddenCalls(k)), ...
        "Forbidden planning call: " + forbiddenCalls(k));
end

planNames = lower(string(plan.Properties.VariableNames));
forbiddenFieldTokens = ["result"; "performance"; "status"];
for k = 1:numel(forbiddenFieldTokens)
    verifyFalse(testCase, any(contains( ...
        planNames, forbiddenFieldTokens(k))), forbiddenFieldTokens(k));
end
end

function config = localExpectedCommonSolverConfiguration()
config = struct();
config.NumInitialCandidates = 10;
config.NumReplicationsPerCandidate = 10;
config.CandidatePoolSize = 20;
config.LocalCandidateProbability = 0.85;
config.InitialBandFraction = 0.25;
config.FinalBandFraction = 0.05;
config.EliteFraction = 0.25;
config.ExplorationWeight = 0.50;
config.ExplorationDecay = 0.98;
config.LipschitzInflation = 1.25;
config.MinimumLipschitz = 1e-12;
config.AllowReevaluation = false;
config.MaxReplicationsPerPoint = Inf;
config.DuplicateTolerance = 1e-10;
config.MaxCandidateGenerationAttempts = 200;
config.IncumbentRule = "feasible-min-objective";
end

function row = localPlanRow(plan, problemKey, solverKey, budgetKey, m)
mask = plan.ProblemKey == problemKey & ...
    plan.SolverKey == solverKey & ...
    plan.BudgetKey == budgetKey & ...
    plan.MacroReplicationIndex == m;
row = plan(mask, :);

if height(row) ~= 1
    error('SBSO:testUALBSFocusedStudyProtocol:UnexpectedPlanCell', ...
        'Expected exactly one planned row for the requested coordinates.');
end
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

function pathString = localPlannerPath()
pathString = fullfile( ...
    localFocusedStudyDir(), 'planUALBSFocusedStudyRuns.m');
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
