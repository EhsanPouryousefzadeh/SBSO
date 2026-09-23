function tests = testInventorySSPublishedReferenceCheck
%TESTINVENTORYSSPUBLISHEDREFERENCECHECK Verify the reference study plan.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repositoryRoot = localRepositoryRoot();
originalPath = path();
originalDirectory = pwd;
originalRNG = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() cd(originalDirectory));
addTeardown(testCase, @() rng(originalRNG));
restoredefaultpath;
cd(repositoryRoot);
addpath(fullfile(repositoryRoot, 'src'));
addpath(fullfile(repositoryRoot, 'examples', 'inventorySS'));
end

function testFrozenPublishedPoliciesAndComparisonContract(testCase)
protocol = makeInventorySSPublishedReferenceProtocol();
policies = protocol.Policies;

verifyEqual(testCase, protocol.StudyId, ...
    "inventorySS-published-reference-check");
verifyEqual(testCase, protocol.StudyVersion, "1");
verifyEqual(testCase, protocol.WorkflowId, ...
    "inventorySS-published-reference-check");
verifyEqual(testCase, protocol.Stage, ...
    "published-reference-evaluation");
verifyEqual(testCase, protocol.ReferenceTable, "Table 1");
verifyEqual(testCase, protocol.ReferenceMethod, ...
    "DOE-Kri-MP, fixed m = 10");
verifyTrue(testCase, contains(protocol.PolicySelectionRule, ...
    "All distinct DOE-Kri-MP policies"));
verifyEqual(testCase, protocol.NumPolicies, 3);
verifyEqual(testCase, protocol.NumReplicationsPerPolicy, 10);
verifyEqual(testCase, protocol.NumPeriodsPerReplication, 30000);
verifyEqual(testCase, protocol.TotalPlannedContexts, 30);
verifyEqual(testCase, protocol.ConfidenceLevel, 0.95);
verifyTrue(testCase, protocol.NoSolver);
verifyTrue(testCase, protocol.NoSearch);
verifyTrue(testCase, protocol.NoAdaptiveReplication);
verifyTrue(testCase, protocol.NoCRN);
verifyEqual(testCase, protocol.ExecutionStatus, "not-executed");
verifyEqual(testCase, protocol.PreflightStatus, "not-run");

verifyEqual(testCase, policies.PolicyId, ["R1"; "R2"; "R3"]);
verifyEqual(testCase, policies.s, [1043; 1057; 1046]);
verifyEqual(testCase, policies.Q, [70; 41; 59]);
verifyEqual(testCase, policies.S, [1113; 1098; 1105]);
verifyEqual(testCase, policies.PublishedTC, ...
    [638.34; 636.36; 635.63], 'AbsTol', 1e-12);
verifyEqual(testCase, policies.PublishedStockout, ...
    [0.0992; 0.0999; 0.0996], 'AbsTol', 1e-12);
verifyEqual(testCase, unique(policies.PublishedStockoutUnit), "fraction");

expectedOutputs = [ ...
    "PublishedTC"; "SBSOTCEstimate"; "SBSOTCStandardError"; ...
    "SBSOTCHalfWidth"; "TCDifference"; ...
    "TCRelativeDifference"; "PublishedStockout"; ...
    "SBSOStockoutEstimate"; "SBSOStockoutStandardError"; ...
    "SBSOStockoutHalfWidth"; "StockoutDifference"];
verifyEqual(testCase, protocol.ComparisonOutputs, expectedOutputs);
verifyEqual(testCase, protocol.DescriptiveIndicators, [ ...
    "PublishedTCInsideSBSOMonteCarloInterval"; ...
    "PublishedStockoutInsideSBSOMonteCarloInterval"]);
verifyTrue(testCase, contains(protocol.PrimaryInterpretation, ...
    "not a reproduction"));
verifyTrue(testCase, contains(protocol.PrimaryInterpretation, ...
    "not evidence of solver superiority"));
verifyTrue(testCase, any(contains(protocol.ClaimBoundaries, ...
    "The study does not establish exact code-level or implementation " + ...
    "identity with the published Arena model.")));
end

function testFrozenRNGScheduleContentsAndNonExecution(testCase)
rng(97531, 'twister');
stateBefore = rng();
first = makeInventorySSPublishedReferenceRNGSchedule();
stateAfterFirst = rng();
second = makeInventorySSPublishedReferenceRNGSchedule();
stateAfterSecond = rng();
protocol = makeInventorySSPublishedReferenceProtocol();

verifyEqual(testCase, first, second);
verifyEqual(testCase, stateAfterFirst, stateBefore);
verifyEqual(testCase, stateAfterSecond, stateBefore);
verifyEqual(testCase, height(first), 30);
verifyEqual(testCase, numel(unique(first.ContextId)), 30);
verifyEqual(testCase, unique(first.StudyId), protocol.StudyId);
verifyEqual(testCase, unique(first.StudyVersion), protocol.StudyVersion);
verifyEqual(testCase, unique(first.WorkflowId), protocol.WorkflowId);
verifyEqual(testCase, unique(first.Stage), protocol.Stage);
verifyEqual(testCase, unique(first.GlobalSeed), protocol.RNG.GlobalSeed);
verifyEqual(testCase, unique(first.RNGProtocolId), ...
    "inventorySS_independent_rng_v1");
verifyEqual(testCase, unique(first.StreamType), "mt19937ar");
verifyTrue(testCase, all(first.UseStreams));
verifyEqual(testCase, unique(first.SeedMode), "evaluation");
verifyEqual(testCase, unique(first.SeedDerivationId), ...
    "corrected-exact-v2");
verifyTrue(testCase, all(first.Relationship == "independent"));
verifyTrue(testCase, all(strlength(first.SharingGroupId) == 0));
verifyEqual(testCase, unique(first.EvaluationId), (1:3).');
verifyFalse(testCase, ismember('Seed', first.Properties.VariableNames));

for policyIndex = 1:3
    policy = protocol.Policies(policyIndex, :);
    rows = first.PolicyId == policy.PolicyId;
    verifyEqual(testCase, sum(rows), 10);
    verifyEqual(testCase, unique(first.s(rows)), policy.s);
    verifyEqual(testCase, unique(first.Q(rows)), policy.Q);
    verifyEqual(testCase, unique(first.S(rows)), policy.S);
    verifyEqual(testCase, first.ReplicationIndex(rows), (1:10).');
    verifyEqual(testCase, first.ScenarioKey(rows), ...
        string(compose('scenario_%08d', (1:10).')));
end

acceptance = protocol.PreflightAcceptance;
verifyEqual(testCase, acceptance.TotalPlannedContexts, 30);
verifyEqual(testCase, acceptance.IndependentContexts, 30);
verifyEqual(testCase, acceptance.IntentionalSharedContexts, 0);
verifyEqual(testCase, acceptance.UniqueStreamSeedPairs, 30);
verifyEqual(testCase, acceptance.AccidentalCollisionGroups, 0);
verifyEqual(testCase, acceptance.AccidentalCollisionPairs, 0);
verifyEqual(testCase, acceptance.IntentionalReuseGroups, 0);
verifyEqual(testCase, acceptance.InvalidSharingGroups, 0);
verifyTrue(testCase, acceptance.Passed);
end

function testActualPreflightMatchesFrozenAcceptance(testCase)
stateBefore = rng();
firstSchedule = makeInventorySSPublishedReferenceRNGSchedule();
firstResult = sbso.rng.preflightRNGSchedule(firstSchedule);
stateAfterFirst = rng();
secondSchedule = makeInventorySSPublishedReferenceRNGSchedule();
secondResult = sbso.rng.preflightRNGSchedule(secondSchedule);
stateAfterSecond = rng();
protocol = makeInventorySSPublishedReferenceProtocol();

verifyEqual(testCase, firstSchedule, secondSchedule);
verifyEqual(testCase, firstResult.ContextTable, ...
    secondResult.ContextTable);
verifyEqual(testCase, firstResult.CollisionTable, ...
    secondResult.CollisionTable);
verifyEqual(testCase, firstResult.IntentionalReuseTable, ...
    secondResult.IntentionalReuseTable);
verifyEqual(testCase, firstResult.Summary, secondResult.Summary);
verifyEqual(testCase, firstResult.Provenance, secondResult.Provenance);
verifyEqual(testCase, stateAfterFirst, stateBefore);
verifyEqual(testCase, stateAfterSecond, stateBefore);

verifyEqual(testCase, firstResult.Summary, ...
    protocol.PreflightAcceptance);
verifyTrue(testCase, firstResult.Passed);
verifyEqual(testCase, height(firstResult.ContextTable), 30);
verifyEqual(testCase, height(firstResult.CollisionTable), 0);
verifyEqual(testCase, height(firstResult.IntentionalReuseTable), 0);
verifyEqual(testCase, height(unique(firstResult.ContextTable(:, ...
    {'StreamType', 'Seed'}), 'rows')), 30);
verifyEqual(testCase, firstResult.Provenance.StudyId, ...
    protocol.StudyId);
verifyEqual(testCase, firstResult.Provenance.SeedDerivationId, ...
    protocol.RNG.SeedDerivationId);
verifyEqual(testCase, firstResult.Provenance.RNGProtocolId, ...
    protocol.RNG.RNGProtocolId);
end

function testRunnerAndExporterSourceBoundaries(testCase)
inventoryDirectory = fullfile( ...
    localRepositoryRoot(), 'examples', 'inventorySS');
runnerSource = lower(localExecutableSource(fullfile( ...
    inventoryDirectory, ...
    'run_inventory_ss_published_reference_check.m')));
exporterSource = lower(localExecutableSource(fullfile( ...
    inventoryDirectory, ...
    'export_inventory_ss_published_reference_check.m')));

verifyTrue(testCase, contains(runnerSource, ...
    'makeinventorysspublishedreferenceprotocol('));
verifyTrue(testCase, contains(runnerSource, ...
    'makeinventorysspublishedreferencerngschedule('));
verifyTrue(testCase, contains(runnerSource, ...
    'sbso.rng.preflightrngschedule('));
verifyTrue(testCase, contains(runnerSource, 'makeinventoryssproblem('));
verifyTrue(testCase, contains(runnerSource, ...
    'problem.createevaluationoracle('));
verifyTrue(testCase, contains(runnerSource, 'oracle.evaluate('));
verifyTrue(testCase, contains(runnerSource, ...
    'localrequirecleanrepository('));
for forbidden = [ ...
        "inventorysssimulator("; ".solve("; ".validate("; ...
        "validationprotocol("; "randomsearch("; ...
        "archivebandsearch("]'
    verifyFalse(testCase, contains(runnerSource, forbidden));
end

preflightCall = strfind(runnerSource, ...
    'sbso.rng.preflightrngschedule(');
evaluateCall = strfind(runnerSource, 'oracle.evaluate(');
cleanCheck = strfind(runnerSource, 'localrequirecleanrepository(');
verifyNotEmpty(testCase, preflightCall);
verifyNotEmpty(testCase, evaluateCall);
verifyNotEmpty(testCase, cleanCheck);
verifyLessThan(testCase, preflightCall(1), evaluateCall(1));
verifyLessThan(testCase, cleanCheck(1), evaluateCall(1));

expectedOutputFields = [ ...
    "protocol"; "rngschedule"; "rngpreflight"; ...
    "rngexecutionaudit"; "publishedreferenceprotocoltable"; ...
    "rngcontexttable"; "policyresulttable"; ...
    "replicationevidencetable"; "comparisontable"; ...
    "evaluationresults"; "evaluationresultevidence"; ...
    "studystatus"; "repositoryprovenance"];
for field = expectedOutputFields.'
    verifyTrue(testCase, contains(runnerSource, ...
        "outputs." + field + " ="), field);
end

for forbidden = [ ...
        "inventorysssimulator("; "createevaluationoracle("; ...
        ".evaluate("; ".solve("; ".validate("; ...
        "validationprotocol("; "preflightrngschedule("; ...
        "createcontexts("; "rngmanager("]'
    verifyFalse(testCase, contains(exporterSource, forbidden));
end
verifyTrue(testCase, contains(exporterSource, 'writetable('));
verifyTrue(testCase, contains(exporterSource, 'save('));
end

function testExporterWritesDeterministicSyntheticEvidence(testCase)
outputs = localSyntheticPublishedReferenceOutputs();
temporaryParent = tempname;
[created, message] = mkdir(temporaryParent);
assert(created, message);
cleanup = onCleanup(@() localRemoveDirectory(temporaryParent));
firstDirectory = fullfile(temporaryParent, 'first');
secondDirectory = fullfile(temporaryParent, 'second');

first = export_inventory_ss_published_reference_check( ...
    outputs, firstDirectory);
second = export_inventory_ss_published_reference_check( ...
    outputs, secondDirectory);

expectedNames = [ ...
    "PublishedReferenceProtocol.csv"; ...
    "RNGContextTable.csv"; ...
    "PolicyResultTable.csv"; ...
    "ReplicationEvidenceTable.csv"; ...
    "ComparisonTable.csv"];
verifyEqual(testCase, numel(first.CSVFiles), 5);
verifyTrue(testCase, all(arrayfun(@isfile, first.CSVFiles)));
verifyTrue(testCase, isfile(first.EvidenceBundleFile));
for index = 1:numel(expectedNames)
    [~, firstName, firstExtension] = fileparts(first.CSVFiles(index));
    verifyEqual(testCase, firstName + firstExtension, ...
        expectedNames(index));
    verifyEqual(testCase, fileread(first.CSVFiles(index)), ...
        fileread(second.CSVFiles(index)));
end

loaded = load(first.EvidenceBundleFile, 'evidenceBundle');
bundle = loaded.evidenceBundle;
verifyEqual(testCase, bundle.StudyId, outputs.protocol.StudyId);
verifyEqual(testCase, bundle.Protocol, outputs.protocol);
verifyEqual(testCase, bundle.RNGSchedule, outputs.rngSchedule);
verifyEqual(testCase, bundle.RNGPreflight, outputs.rngPreflight);
verifyEqual(testCase, bundle.RNGExecutionAudit, ...
    outputs.rngExecutionAudit);
verifyEqual(testCase, bundle.RNGContextTable, ...
    outputs.RNGContextTable);
verifyEqual(testCase, bundle.PolicyResultTable, ...
    outputs.PolicyResultTable);
verifyEqual(testCase, bundle.ReplicationEvidenceTable, ...
    outputs.ReplicationEvidenceTable);
verifyEqual(testCase, bundle.ComparisonTable, ...
    outputs.ComparisonTable);
verifyError(testCase, ...
    @() export_inventory_ss_published_reference_check( ...
    outputs, firstDirectory), ...
    'SBSO:InventorySSPublishedReferenceExport:OutputExists');
clear cleanup;
end

function testProtocolScheduleAndFigureHelperAreNonExecuting(testCase)
inventoryDirectory = fullfile( ...
    localRepositoryRoot(), 'examples', 'inventorySS');
files = [ ...
    "makeInventorySSPublishedReferenceProtocol.m"; ...
    "makeInventorySSPublishedReferenceRNGSchedule.m"; ...
    "generateInventorySSBenchmarkFigures.m"];
forbidden = [ ...
    "inventorysssimulator("; ...
    "createevaluationoracle("; ...
    ".evaluate("; ...
    ".solve("; ...
    ".validate("; ...
    "validationprotocol("; ...
    "preflightrngschedule("];
for fileIndex = 1:numel(files)
    source = lower(localExecutableSource( ...
        fullfile(inventoryDirectory, files(fileIndex))));
    for tokenIndex = 1:numel(forbidden)
        verifyFalse(testCase, contains(source, forbidden(tokenIndex)), ...
            files(fileIndex) + ": " + forbidden(tokenIndex));
    end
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

function outputs = localSyntheticPublishedReferenceOutputs()
protocol = makeInventorySSPublishedReferenceProtocol();
schedule = makeInventorySSPublishedReferenceRNGSchedule();
preflight = sbso.rng.preflightRNGSchedule(schedule);
policies = protocol.Policies;

StudyId = protocol.StudyId;
StudyVersion = protocol.StudyVersion;
ProtocolId = protocol.ProtocolId;
TotalPlannedContexts = protocol.TotalPlannedContexts;
PublishedReferenceProtocolTable = table( ...
    StudyId, StudyVersion, ProtocolId, TotalPlannedContexts);

PolicyId = policies.PolicyId;
EvaluationId = (1:3).';
NumReplications = repmat(10, 3, 1);
ObjectiveEstimate = policies.PublishedTC + [1; 2; 3];
StockoutEstimate = policies.PublishedStockout + [0.001; 0.002; 0.003];
PolicyResultTable = table(PolicyId, EvaluationId, NumReplications, ...
    ObjectiveEstimate, StockoutEstimate);

context = preflight.ContextTable;
ContextId = context.ContextId;
PolicyId = context.PolicyId;
EvaluationId = context.EvaluationId;
ReplicationIndex = context.ReplicationIndex;
StreamType = context.StreamType;
Seed = context.Seed;
ObjectiveObservation = 600 + (1:30).';
StockoutObservation = 0.08 + (1:30).' / 10000;
ReplicationEvidenceTable = table(ContextId, PolicyId, EvaluationId, ...
    ReplicationIndex, StreamType, Seed, ObjectiveObservation, ...
    StockoutObservation);

PolicyId = policies.PolicyId;
PublishedTC = policies.PublishedTC;
SBSOTCEstimate = PublishedTC + [1; 2; 3];
SBSOTCStandardError = [0.5; 0.6; 0.7];
SBSOTCHalfWidth = [1.1; 1.2; 1.3];
TCDifference = SBSOTCEstimate - PublishedTC;
TCRelativeDifference = TCDifference ./ PublishedTC;
PublishedStockout = policies.PublishedStockout;
SBSOStockoutEstimate = PublishedStockout + [0.001; 0.002; 0.003];
SBSOStockoutStandardError = [0.0005; 0.0006; 0.0007];
SBSOStockoutHalfWidth = [0.0011; 0.0012; 0.0013];
StockoutDifference = SBSOStockoutEstimate - PublishedStockout;
PublishedTCInsideSBSOMonteCarloInterval = ...
    abs(TCDifference) <= SBSOTCHalfWidth;
PublishedStockoutInsideSBSOMonteCarloInterval = ...
    abs(StockoutDifference) <= SBSOStockoutHalfWidth;
ComparisonTable = table(PolicyId, PublishedTC, SBSOTCEstimate, ...
    SBSOTCStandardError, SBSOTCHalfWidth, TCDifference, ...
    TCRelativeDifference, PublishedStockout, SBSOStockoutEstimate, ...
    SBSOStockoutStandardError, SBSOStockoutHalfWidth, ...
    StockoutDifference, PublishedTCInsideSBSOMonteCarloInterval, ...
    PublishedStockoutInsideSBSOMonteCarloInterval);

outputs = struct();
outputs.protocol = protocol;
outputs.rngSchedule = schedule;
outputs.rngPreflight = preflight;
outputs.rngExecutionAudit = struct('Passed', true);
outputs.PublishedReferenceProtocolTable = ...
    PublishedReferenceProtocolTable;
outputs.RNGContextTable = preflight.ContextTable;
outputs.PolicyResultTable = PolicyResultTable;
outputs.ReplicationEvidenceTable = ReplicationEvidenceTable;
outputs.ComparisonTable = ComparisonTable;
outputs.EvaluationResultEvidence = { ...
    struct('evaluationId', 1); ...
    struct('evaluationId', 2); ...
    struct('evaluationId', 3)};
outputs.studyStatus = "completed";
outputs.repositoryProvenance = struct( ...
    'Branch', "synthetic", 'HEAD', "synthetic", ...
    'WorkingTreeClean', true);
end

function root = localRepositoryRoot()
thisFile = mfilename('fullpath');
integrationDirectory = fileparts(thisFile);
testsDirectory = fileparts(integrationDirectory);
root = fileparts(testsDirectory);
end

function localRemoveDirectory(directory)
if isfolder(directory)
    rmdir(directory, 's');
end
end
