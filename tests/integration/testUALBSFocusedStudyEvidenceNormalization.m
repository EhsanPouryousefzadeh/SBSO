function tests = testUALBSFocusedStudyEvidenceNormalization
%TESTUALBSFOCUSEDSTUDYEVIDENCENORMALIZATION Focused E1-D tests.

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

protocol = makeUALBSFocusedStudyProtocol();
plan = planUALBSFocusedStudyRuns(protocol);
coordinates = { ...
    "p1", "abs", "tight", 1; ...
    "p1", "ualbs", "tight", 1; ...
    "p2", "abs", "tight", 1; ...
    "p3", "abs", "tight", 1};

outputs = cell(size(coordinates, 1), 1);
evidence = cell(size(coordinates, 1), 1);
plannedRuns = cell(size(coordinates, 1), 1);
for k = 1:size(coordinates, 1)
    plannedRuns{k} = localPlanRow( ...
        plan, coordinates{k, 1}, coordinates{k, 2}, ...
        coordinates{k, 3}, coordinates{k, 4});
    outputs{k} = runUALBSFocusedStudyCell(protocol, plannedRuns{k});
end

rng(86420, 'twister');
normalisationRngBefore = rng();
for k = 1:numel(outputs)
    evidence{k} = normalizeUALBSFocusedStudyCellEvidence(outputs{k});
end
repeatedEvidence = normalizeUALBSFocusedStudyCellEvidence(outputs{1});
normalisationRngAfter = rng();

testCase.TestData.Protocol = protocol;
testCase.TestData.Plan = plan;
testCase.TestData.PlannedRuns = plannedRuns;
testCase.TestData.Outputs = outputs;
testCase.TestData.Evidence = evidence;
testCase.TestData.RepeatedEvidence = repeatedEvidence;
testCase.TestData.NormalisationRngBefore = normalisationRngBefore;
testCase.TestData.NormalisationRngAfter = normalisationRngAfter;
end

function testCanonicalOutputsAcceptedAndModifiedInputsRejected(testCase)
for k = 1:numel(testCase.TestData.Evidence)
    verifyEqual(testCase, height( ...
        testCase.TestData.Evidence{k}.RunRecord), 1);
end

modifiedProtocolOutputs = testCase.TestData.Outputs{1};
modifiedProtocolOutputs.protocol.ProtocolVersion = "modified";
verifyError(testCase, @() normalizeUALBSFocusedStudyCellEvidence( ...
    modifiedProtocolOutputs), ...
    'SBSO:normalizeUALBSFocusedStudyCellEvidence:ModifiedProtocol');

modifiedRunOutputs = testCase.TestData.Outputs{1};
modifiedRunOutputs.plannedRun.CandidateSeed = ...
    modifiedRunOutputs.plannedRun.CandidateSeed + 1;
verifyError(testCase, @() normalizeUALBSFocusedStudyCellEvidence( ...
    modifiedRunOutputs), ...
    'SBSO:normalizeUALBSFocusedStudyCellEvidence:ModifiedPlannedRun');
end

function testEvidenceSchemaIsPlainMATLABData(testCase)
expectedFields = sort([ ...
    "ProtocolRecord"; ...
    "ProblemRecord"; ...
    "SolverConfigurationRecord"; ...
    "BudgetRecord"; ...
    "EnvironmentRecord"; ...
    "RunRecord"; ...
    "AttemptRecord"; ...
    "PlannedRunTable"; ...
    "SolverTable"; ...
    "SolverResultTable"; ...
    "IncumbentTable"; ...
    "ArchiveTable"; ...
    "BatchesTable"; ...
    "TraceTable"; ...
    "ValidationProtocolTable"; ...
    "ValidationSummaryTable"; ...
    "ValidationCandidateTable"]);

for k = 1:numel(testCase.TestData.Evidence)
    current = testCase.TestData.Evidence{k};
    verifyEqual(testCase, sort(string(fieldnames(current))), ...
        expectedFields);
    localVerifyPlainValue(testCase, current);
end
end

function testStableLinkageOnAllRuntimeEvidenceTables(testCase)
runtimeTableFields = { ...
    'PlannedRunTable', ...
    'SolverTable', ...
    'SolverResultTable', ...
    'IncumbentTable', ...
    'ArchiveTable', ...
    'BatchesTable', ...
    'TraceTable', ...
    'ValidationProtocolTable', ...
    'ValidationSummaryTable', ...
    'ValidationCandidateTable'};
linkNames = {'ProtocolId', 'RunId', 'PairId', 'AttemptId'};

for k = 1:numel(testCase.TestData.Evidence)
    current = testCase.TestData.Evidence{k};
    plannedRun = testCase.TestData.PlannedRuns{k};
    expectedValues = { ...
        plannedRun.ProtocolId, ...
        plannedRun.RunId, ...
        plannedRun.PairId, ...
        plannedRun.AttemptId};

    for j = 1:numel(runtimeTableFields)
        T = current.(runtimeTableFields{j});
        verifyTrue(testCase, all(ismember( ...
            linkNames, T.Properties.VariableNames)));
        for q = 1:numel(linkNames)
            verifyTrue(testCase, all(string(T.(linkNames{q})) == ...
                string(expectedValues{q})));
        end
    end

    expectedValidationProtocolId = ...
        plannedRun.ProtocolId + "-validation";
    verifyEqual(testCase, ...
        current.ValidationProtocolTable.ValidationProtocolId, ...
        expectedValidationProtocolId);
    verifyEqual(testCase, ...
        current.ValidationSummaryTable.ValidationProtocolId, ...
        expectedValidationProtocolId);
end
end

function testStaticRecordsPreserveFrozenIdentity(testCase)
protocol = testCase.TestData.Protocol;
for k = 1:numel(testCase.TestData.Evidence)
    current = testCase.TestData.Evidence{k};
    plannedRun = testCase.TestData.PlannedRuns{k};
    config = plannedRun.SolverConfiguration{1};

    verifyEqual(testCase, current.ProtocolRecord.ProtocolId, ...
        protocol.ProtocolId);
    verifyEqual(testCase, current.ProtocolRecord.PairCoordinates{1}, ...
        protocol.Pairing.PairCoordinates);
    verifyEqual(testCase, current.ProblemRecord.ProblemKey, ...
        plannedRun.ProblemKey);
    verifyEqual(testCase, current.BudgetRecord.BudgetKey, ...
        plannedRun.BudgetKey);
    verifyEqual(testCase, current.BudgetRecord.Bopt, plannedRun.Bopt);
    verifyEqual(testCase, ...
        current.SolverConfigurationRecord.SolverConfigurationKey, ...
        plannedRun.SolverConfigurationKey);
    verifyFalse(testCase, ismember('CandidateSeed', ...
        current.SolverConfigurationRecord.Properties.VariableNames));
    verifyEqual(testCase, current.RunRecord.CandidateSeed, ...
        plannedRun.CandidateSeed);

    names = fieldnames(config);
    for j = 1:numel(names)
        verifyEqual(testCase, ...
            current.SolverConfigurationRecord.(names{j}), ...
            config.(names{j}), names{j});
    end

    verifyEqual(testCase, current.EnvironmentRecord.TinvExistType, ...
        double(exist('tinv', 'file')));
    verifyTrue(testCase, ...
        current.EnvironmentRecord.StudentTPathAvailable);
end
end

function testNativeAndExperimentStatusesArePreserved(testCase)
for k = 1:numel(testCase.TestData.Evidence)
    current = testCase.TestData.Evidence{k};
    outputs = testCase.TestData.Outputs{k};
    runRecord = current.RunRecord;
    attemptRecord = current.AttemptRecord;

    expectedStatus = localExpectedExperimentStatus(outputs);
    verifyEqual(testCase, runRecord.ExperimentStatus, expectedStatus);
    verifyEqual(testCase, runRecord.NativeTerminationStatus, ...
        string(outputs.solverResult.TerminationStatus));
    verifyEqual(testCase, runRecord.NativeTerminationReason, ...
        string(outputs.solverResult.TerminationReason));
    verifyEqual(testCase, runRecord.ValidationStatus, ...
        string(outputs.validationResult.Status));
    verifyEqual(testCase, runRecord.ValidationReason, ...
        string(outputs.validationResult.Reason));

    verifyEqual(testCase, attemptRecord.ExperimentStatus, ...
        runRecord.ExperimentStatus);
    verifyEqual(testCase, attemptRecord.NativeTerminationStatus, ...
        runRecord.NativeTerminationStatus);
    verifyEqual(testCase, attemptRecord.NativeTerminationReason, ...
        runRecord.NativeTerminationReason);
    verifyEqual(testCase, attemptRecord.ValidationStatus, ...
        runRecord.ValidationStatus);
    verifyEqual(testCase, attemptRecord.ValidationReason, ...
        runRecord.ValidationReason);
    verifyEqual(testCase, attemptRecord.AttemptIndex, 1);
    verifyEqual(testCase, attemptRecord.ErrorIdentifier, "");
    verifyEqual(testCase, attemptRecord.ErrorMessage, "");
    verifyFalse(testCase, attemptRecord.IsRetry);
end
end

function testValidationEvidenceAndStudentTStandardError(testCase)
criticalValue = tinv(0.975, 399);
for k = 1:numel(testCase.TestData.Evidence)
    current = testCase.TestData.Evidence{k};
    outputs = testCase.TestData.Outputs{k};
    validationResult = outputs.validationResult;
    runRecord = current.RunRecord;

    verifyEqual(testCase, runRecord.ValidationObjectiveEstimate, ...
        validationResult.SelectedObjectiveEstimate, 'AbsTol', 0);
    verifyEqual(testCase, runRecord.ValidationObjectiveHalfWidth, ...
        validationResult.SelectedObjectiveHalfWidth, 'AbsTol', 0);
    verifyEqual(testCase, runRecord.ValidationObjectiveStandardError, ...
        validationResult.SelectedObjectiveHalfWidth / criticalValue, ...
        'AbsTol', 0);
    verifyEqual(testCase, string(validationResult.SelectedXKey), ...
        string(outputs.solverResult.IncumbentXKey));

    selectedRow = outputs.validationCandidateTable( ...
        validationResult.SelectedCandidateIndex, :);
    verifyEqual(testCase, string(selectedRow.XKey), ...
        string(outputs.solverResult.IncumbentXKey));
    verifyTrue(testCase, runRecord.ValidationPerformed);
    verifyTrue(testCase, runRecord.ValidationSeparationVerified);
end
end

function testIndependentGroundTruthDiagnostics(testCase)
for k = 1:numel(testCase.TestData.Evidence)
    current = testCase.TestData.Evidence{k};
    outputs = testCase.TestData.Outputs{k};
    runRecord = current.RunRecord;
    x = reshape(double(outputs.solverResult.IncumbentX), 1, []);

    d1 = x(1) - 1.5;
    d2 = x(2) + 1.5;
    if outputs.plannedRun.ProblemKey == "p3"
        theta = pi / 6;
        z1 = 1 + cos(theta) * d1 - sin(theta) * d2;
        z2 = 1 + sin(theta) * d1 + cos(theta) * d2;
        transformedValue = ...
            100 * (z1^2 - z2)^2 + (1 - z1)^2;
        expectedValue = ...
            1 + transformedValue / 4000 - cos(transformedValue);
    else
        expectedValue = d1^2 + d2^2;
    end

    expectedDistance = sqrt(d1^2 + d2^2);
    groundTruthTolerance = ...
        1000 * eps(max(1, abs(expectedValue)));
    verifyEqual(testCase, runRecord.ExactSimpleRegret, ...
        expectedValue, 'AbsTol', groundTruthTolerance);
    verifyEqual(testCase, runRecord.DistanceToAnalyticMinimizer, ...
        expectedDistance, 'AbsTol', 0);
end
end

function testGeneralDiagnosticsAreReconstructedFromRuntimeEvidence(testCase)
for k = 1:numel(testCase.TestData.Evidence)
    current = testCase.TestData.Evidence{k};
    outputs = testCase.TestData.Outputs{k};
    runRecord = current.RunRecord;
    archiveTable = outputs.archiveTable;
    batchesTable = outputs.batchesTable;

    verifyEqual(testCase, runRecord.OptimisationReplicationsUsed, ...
        outputs.solverResult.NumReplications);
    verifyEqual(testCase, runRecord.OptimisationReplicationsUsed, ...
        sum(batchesTable.NumReplications));
    verifyEqual(testCase, runRecord.CandidateEvaluations, ...
        outputs.solverResult.NumCandidateEvaluations);
    verifyEqual(testCase, runRecord.CandidateEvaluations, ...
        height(batchesTable));
    verifyEqual(testCase, runRecord.DistinctDecisions, ...
        height(archiveTable));

    expectedReevaluations = ...
        sum(max(archiveTable.NumBatches - 1, 0));
    verifyEqual(testCase, runRecord.ReevaluationCount, ...
        expectedReevaluations);
    verifyEqual(testCase, runRecord.ReevaluationCount, 0);

    recommendationRow = archiveTable.XKey == ...
        outputs.solverResult.IncumbentXKey;
    verifyEqual(testCase, nnz(recommendationRow), 1);
    verifyEqual(testCase, ...
        runRecord.RecommendationPooledReplications, ...
        archiveTable.TotalReplications(recommendationRow));
end
end

function testUALBSDiagnosticsAreSolverSpecific(testCase)
for k = 1:numel(testCase.TestData.Evidence)
    current = testCase.TestData.Evidence{k};
    outputs = testCase.TestData.Outputs{k};
    runRecord = current.RunRecord;

    if outputs.plannedRun.SolverKey == "ualbs"
        trace = outputs.traceTable;
        spatialValues = localFiniteValues( ...
            trace.EmpiricalSpatialParameter);
        bandValues = localFiniteValues(trace.BandWidthScore);
        standardErrorValues = localFiniteValues( ...
            trace.PostEvaluationPooledStandardError);

        verifyTrue(testCase, runRecord.UALBSDiagnosticsApplicable);
        verifyEqual(testCase, ...
            runRecord.UALBSFinalFiniteEmpiricalSpatialParameter, ...
            spatialValues(end), 'AbsTol', 0);
        verifyEqual(testCase, ...
            runRecord.UALBSMedianFiniteBandWidthScore, ...
            median(bandValues), 'AbsTol', 0);
        verifyEqual(testCase, ...
            runRecord. ...
                UALBSMedianFinitePostEvaluationPooledStandardError, ...
            median(standardErrorValues), 'AbsTol', 0);
    else
        verifyFalse(testCase, runRecord.UALBSDiagnosticsApplicable);
        verifyTrue(testCase, isnan( ...
            runRecord.UALBSFinalFiniteEmpiricalSpatialParameter));
        verifyTrue(testCase, isnan( ...
            runRecord.UALBSMedianFiniteBandWidthScore));
        verifyTrue(testCase, isnan( ...
            runRecord. ...
                UALBSMedianFinitePostEvaluationPooledStandardError));
    end
end
end

function testNormalizerIsPostProcessingOnly(testCase)
source = lower(localExecutableSource(localNormalizerPath()));
forbiddenPatterns = [ ...
    "\.solve\s*\("; ...
    "\.validate\s*\("; ...
    "\.evaluate\s*\("; ...
    "\.simulate\s*\("; ...
    "createevaluationoracle"];

for k = 1:numel(forbiddenPatterns)
    verifyEmpty(testCase, regexp(source, ...
        forbiddenPatterns(k), 'once'), forbiddenPatterns(k));
end
end

function testGroundTruthDoesNotEnterRuntimeMetadata(testCase)
for k = 1:numel(testCase.TestData.Outputs)
    outputs = testCase.TestData.Outputs{k};
    metadataValues = { ...
        outputs.solver.Metadata, ...
        outputs.solverResult.Metadata, ...
        outputs.optimisationProblem.Metadata, ...
        outputs.validationProblem.Metadata, ...
        outputs.validationProtocol.Metadata, ...
        outputs.validationResult.Metadata};
    for j = 1:numel(metadataValues)
        localVerifyNoGroundTruthNames(testCase, metadataValues{j});
    end
end
end

function testNormalizationIsRNGNeutralRepeatableAndNonInferential(testCase)
verifyEqual(testCase, testCase.TestData.NormalisationRngAfter, ...
    testCase.TestData.NormalisationRngBefore);
verifyTrue(testCase, isequaln(testCase.TestData.Evidence{1}, ...
    testCase.TestData.RepeatedEvidence));

for k = 1:numel(testCase.TestData.Evidence)
    localVerifyNoInferentialNames(testCase, ...
        testCase.TestData.Evidence{k});
end
end

function status = localExpectedExperimentStatus(outputs)
if ~outputs.solverResult.hasIncumbent()
    status = "no-provisional-recommendation";
elseif ~outputs.validationPerformed || ...
        string(outputs.validationResult.Status) ~= "completed"
    status = "validation-incomplete";
elseif string(outputs.solverResult.TerminationStatus) == "completed"
    status = "completed-normally";
elseif string(outputs.solverResult.TerminationStatus) == "budget-exhausted"
    status = "budget-exhausted-with-recommendation";
else
    status = "early-termination-with-recommendation";
end
end

function localVerifyPlainValue(testCase, value)
forbiddenClasses = [ ...
    "sbso.core.Problem"; ...
    "sbso.core.Solver"; ...
    "sbso.core.SolverResult"; ...
    "sbso.archive.EvaluationArchive"; ...
    "sbso.archive.ArchiveRecord"; ...
    "sbso.validation.ValidationProtocol"; ...
    "sbso.validation.ValidationResult"];
for k = 1:numel(forbiddenClasses)
    verifyFalse(testCase, isa(value, forbiddenClasses(k)), ...
        forbiddenClasses(k));
end

if istable(value)
    names = value.Properties.VariableNames;
    for k = 1:numel(names)
        localVerifyPlainValue(testCase, value.(names{k}));
    end
elseif isstruct(value)
    names = fieldnames(value);
    for k = 1:numel(value)
        for j = 1:numel(names)
            localVerifyPlainValue(testCase, value(k).(names{j}));
        end
    end
elseif iscell(value)
    for k = 1:numel(value)
        localVerifyPlainValue(testCase, value{k});
    end
else
    allowed = isnumeric(value) || islogical(value) || ischar(value) || ...
        isstring(value) || isdatetime(value) || isduration(value) || ...
        iscategorical(value);
    verifyTrue(testCase, allowed);
end
end

function localVerifyNoGroundTruthNames(testCase, value)
if ~isstruct(value)
    return;
end

names = string(fieldnames(value));
normalNames = lower(regexprep(names, '[^a-z0-9]', ''));
forbiddenTokens = [ ...
    "analyticminimizer"; ...
    "center"; ...
    "centre"; ...
    "exactsimpleregret"; ...
    "expectedobjective"; ...
    "groundtruth"; ...
    "optimum"; ...
    "truevariance"];
for k = 1:numel(forbiddenTokens)
    verifyFalse(testCase, any(contains( ...
        normalNames, forbiddenTokens(k))), forbiddenTokens(k));
end

for k = 1:numel(value)
    for j = 1:numel(names)
        localVerifyNoGroundTruthNames(testCase, ...
            value(k).(char(names(j))));
    end
end
end

function localVerifyNoInferentialNames(testCase, value)
if istable(value)
    names = string(value.Properties.VariableNames);
    localVerifyNamesAreNonInferential(testCase, names);
    for k = 1:numel(names)
        localVerifyNoInferentialNames(testCase, value.(char(names(k))));
    end
elseif isstruct(value)
    names = string(fieldnames(value));
    localVerifyNamesAreNonInferential(testCase, names);
    for k = 1:numel(value)
        for j = 1:numel(names)
            localVerifyNoInferentialNames(testCase, ...
                value(k).(char(names(j))));
        end
    end
elseif iscell(value)
    for k = 1:numel(value)
        localVerifyNoInferentialNames(testCase, value{k});
    end
end
end

function localVerifyNamesAreNonInferential(testCase, names)
normalNames = lower(regexprep(names, '[^a-z0-9]', ''));
forbiddenTokens = [ ...
    "posthoc"; ...
    "pvalue"; ...
    "ranking"; ...
    "superiority"; ...
    "tuning"];
for k = 1:numel(forbiddenTokens)
    verifyFalse(testCase, any(contains( ...
        normalNames, forbiddenTokens(k))), forbiddenTokens(k));
end
end

function values = localFiniteValues(values)
values = double(values(:));
values = values(isfinite(values));
end

function row = localPlanRow(plan, problemKey, solverKey, budgetKey, m)
mask = plan.ProblemKey == problemKey & ...
    plan.SolverKey == solverKey & ...
    plan.BudgetKey == budgetKey & ...
    plan.MacroReplicationIndex == m;
row = plan(mask, :);

if height(row) ~= 1
    error( ...
        'SBSO:testUALBSFocusedStudyEvidenceNormalization:UnexpectedPlanCell', ...
        'Expected exactly one row for the requested plan coordinates.');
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

function pathString = localNormalizerPath()
pathString = fullfile(localFocusedStudyDir(), ...
    'normalizeUALBSFocusedStudyCellEvidence.m');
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
