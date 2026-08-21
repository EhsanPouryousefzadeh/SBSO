function tests = testNoisyQuadraticCommonWorkflowConformanceExport
%TESTNOISYQUADRATICCOMMONWORKFLOWCONFORMANCEEXPORT Common-workflow conformance export tests.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
originalRNG = rng();
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRNG));
addpath(fullfile(repoRoot, 'scripts'));
setupPath();
addpath(fullfile(repoRoot, 'examples', 'noisyQuadratic'));

temporaryRoot = tempname;
mkdir(temporaryRoot);
addTeardown(testCase, @() localRemoveTemporaryDirectory(temporaryRoot));

outputs = run_noisy_quadratic_common_workflow_conformance();
protocolBefore = outputs.protocolTable;
contractsBefore = outputs.solverContractTable;
runsBefore = outputs.runTable;

rngBeforeExport = rng();
exportInfo1 = export_noisy_quadratic_common_workflow_conformance( ...
    outputs, fullfile(temporaryRoot, 'export1'));
rngAfterFirstExport = rng();
exportInfo2 = export_noisy_quadratic_common_workflow_conformance( ...
    outputs, fullfile(temporaryRoot, 'export2'));
rngAfterSecondExport = rng();

loaded1 = load(char(exportInfo1.EvidenceBundleFile), 'evidenceBundle');
loaded2 = load(char(exportInfo2.EvidenceBundleFile), 'evidenceBundle');

testCase.TestData.Outputs = outputs;
testCase.TestData.ProtocolBefore = protocolBefore;
testCase.TestData.ContractsBefore = contractsBefore;
testCase.TestData.RunsBefore = runsBefore;
testCase.TestData.RNGBeforeExport = rngBeforeExport;
testCase.TestData.RNGAfterFirstExport = rngAfterFirstExport;
testCase.TestData.RNGAfterSecondExport = rngAfterSecondExport;
testCase.TestData.ExportInfo1 = exportInfo1;
testCase.TestData.ExportInfo2 = exportInfo2;
testCase.TestData.Bundle1 = loaded1.evidenceBundle;
testCase.TestData.Bundle2 = loaded2.evidenceBundle;
testCase.TestData.TemporaryRoot = temporaryRoot;
end

function testExporterCreatesExactlyFourExpectedFiles(testCase)
info = testCase.TestData.ExportInfo1;

verifyTrue(testCase, isstruct(info));
verifyTrue(testCase, isscalar(info));
verifyEqual(testCase, fieldnames(info), { ...
    'OutputDirectory'; ...
    'EvidenceBundleFile'; ...
    'ProtocolCSVFile'; ...
    'SolverContractsCSVFile'; ...
    'RunsCSVFile'; ...
    'SchemaVersion'; ...
    'ExperimentProtocolId'});
verifyTrue(testCase, isfolder(info.OutputDirectory));
verifyTrue(testCase, isfile(info.EvidenceBundleFile));
verifyTrue(testCase, isfile(info.ProtocolCSVFile));
verifyTrue(testCase, isfile(info.SolverContractsCSVFile));
verifyTrue(testCase, isfile(info.RunsCSVFile));
verifyEqual(testCase, info.SchemaVersion, ...
    "sbso-noisyQuadratic-common-workflow-conformance-evidence-v1");
verifyEqual(testCase, info.ExperimentProtocolId, ...
    "noisyQuadraticCommonWorkflowConformance_v1");

listing = dir(char(info.OutputDirectory));
fileNames = string({listing(~[listing.isdir]).name});
fileNames = sort(fileNames(:));
expectedNames = sort([ ...
    "noisyQuadraticCommonWorkflowConformanceEvidence.mat"; ...
    "protocol.csv"; ...
    "solver_contracts.csv"; ...
    "runs.csv"]);
verifyEqual(testCase, fileNames, expectedNames);

for forbidden = ["rank", "aggregate", "league", "hypothesis"]
    verifyFalse(testCase, any(contains(lower(fileNames), forbidden)));
end
end

function testAuthoritativeBundleSchemaAndReconstruction(testCase)
info = testCase.TestData.ExportInfo1;
outputs = testCase.TestData.Outputs;
bundle = testCase.TestData.Bundle1;

variables = whos('-file', char(info.EvidenceBundleFile));
verifyEqual(testCase, string({variables.name})', "evidenceBundle");
verifyEqual(testCase, fieldnames(bundle), { ...
    'SchemaVersion'; ...
    'ExperimentProtocolId'; ...
    'protocolTable'; ...
    'solverContractTable'; ...
    'runTable'; ...
    'semanticRuns'});
verifyFalse(testCase, isfield(bundle, 'rawRuns'));
verifyEqual(testCase, bundle.SchemaVersion, ...
    "sbso-noisyQuadratic-common-workflow-conformance-evidence-v1");
verifyEqual(testCase, bundle.ExperimentProtocolId, ...
    outputs.protocolTable.ExperimentProtocolId(1));
verifyEqual(testCase, bundle.protocolTable, outputs.protocolTable);
verifyEqual(testCase, ...
    bundle.solverContractTable, outputs.solverContractTable);
verifyTrue(testCase, isequaln(bundle.runTable, outputs.runTable));
verifyEqual(testCase, size(bundle.semanticRuns), [10 1]);

localVerifyPlainData(testCase, bundle, 'evidenceBundle');
end

function testSemanticRunsReconstructOriginalResultTables(testCase)
outputs = testCase.TestData.Outputs;
bundle = testCase.TestData.Bundle1;
runs = outputs.runTable;

for rowIndex = 1:10
    semantic = bundle.semanticRuns(rowIndex);
    raw = outputs.rawRuns(rowIndex);

    verifyEqual(testCase, semantic.RunId, string(runs.RunId(rowIndex)));
    verifyEqual(testCase, semantic.ConformanceRunIndex, ...
        runs.ConformanceRunIndex(rowIndex));
    verifyEqual(testCase, semantic.SolverKey, ...
        string(runs.SolverKey(rowIndex)));
    verifyEqual(testCase, semantic.SolverConfiguration, ...
        runs.SolverConfiguration{rowIndex});
    verifyEqual(testCase, semantic.RunStatus, ...
        string(runs.RunStatus(rowIndex)));
    verifyEqual(testCase, semantic.ErrorIdentifier, ...
        string(runs.ErrorIdentifier(rowIndex)));
    verifyEqual(testCase, semantic.ErrorMessage, ...
        string(runs.ErrorMessage(rowIndex)));
    verifyEqual(testCase, semantic.ProvisionalX, ...
        runs.ProvisionalX{rowIndex});
    verifyEqual(testCase, semantic.ValidationX, ...
        runs.ValidationX{rowIndex});

    if isempty(raw.OriginalSolverResult)
        verifyFalse(testCase, semantic.HasOptimisationResult);
        verifyEmpty(testCase, semantic.OptimisationArchiveTable);
        verifyEmpty(testCase, semantic.OptimisationBatchesTable);
        verifyEmpty(testCase, semantic.OptimisationTraceTable);
    else
        result = raw.OriginalSolverResult;
        verifyTrue(testCase, semantic.HasOptimisationResult);
        verifyEqual(testCase, semantic.OptimisationArchiveTable, ...
            result.archiveTable());
        verifyEqual(testCase, semantic.OptimisationBatchesTable, ...
            result.batchesTable());
        verifyEqual(testCase, semantic.OptimisationTraceTable, ...
            result.traceTable());
        verifyEqual(testCase, semantic.HasArchiveIncumbentRecord, ...
            ~isempty(result.IncumbentRecord));
    end

    if isempty(raw.ValidationResult)
        verifyFalse(testCase, semantic.HasValidationResult);
        verifyEmpty(testCase, semantic.ValidationCandidateTable);
    else
        verifyTrue(testCase, semantic.HasValidationResult);
        verifyEqual(testCase, semantic.ValidationCandidateTable, ...
            raw.ValidationResult.candidateTable());
    end
end
end

function testSPSAFinalIterateSemanticsArePreserved(testCase)
outputs = testCase.TestData.Outputs;
bundle = testCase.TestData.Bundle1;
spsaRows = find(outputs.runTable.SolverKey == "spsa");

verifyEqual(testCase, numel(spsaRows), 2);
for rowIndex = reshape(spsaRows, 1, [])
    semantic = bundle.semanticRuns(rowIndex);
    original = outputs.rawRuns(rowIndex).OriginalSolverResult;
    trace = original.traceTable();

    verifyTrue(testCase, semantic.HasOptimisationResult);
    verifyFalse(testCase, semantic.HasArchiveIncumbentRecord);
    verifyEmpty(testCase, original.IncumbentRecord);
    verifyEqual(testCase, semantic.ProvisionalX, ...
        original.IncumbentX, 'AbsTol', 0);
    verifyEqual(testCase, semantic.ProvisionalX, trace.X{end}, ...
        'AbsTol', 0);
    verifyTrue(testCase, ...
        isnan(semantic.OptimisationObjectiveEstimate));
    verifyTrue(testCase, ...
        isnan(semantic.OptimisationObjectiveHalfWidth));
    verifyEqual(testCase, semantic.ValidationX, ...
        semantic.ProvisionalX, 'AbsTol', 0);
    verifyEqual(testCase, semantic.ValidationXKey, ...
        semantic.ProvisionalXKey);
    verifyEqual(testCase, ...
        string(semantic.ValidationCandidateTable.XKey(1)), ...
        semantic.ProvisionalXKey);
    verifyFalse(testCase, any( ...
        string(semantic.OptimisationArchiveTable.XKey) == ...
        semantic.ProvisionalXKey));
end
end

function testUnavailableAndErrorRowsRemainPlanned(testCase)
outputs = testCase.TestData.Outputs;
bundle = testCase.TestData.Bundle1;
exceptionRows = find(ismember(outputs.runTable.RunStatus, ...
    ["dependency-unavailable", "error"]));

for rowIndex = reshape(exceptionRows, 1, [])
    semantic = bundle.semanticRuns(rowIndex);
    verifyEqual(testCase, semantic.RunId, ...
        string(outputs.runTable.RunId(rowIndex)));
    verifyEqual(testCase, semantic.RunStatus, ...
        string(outputs.runTable.RunStatus(rowIndex)));
    verifyEqual(testCase, semantic.ErrorIdentifier, ...
        string(outputs.runTable.ErrorIdentifier(rowIndex)));
    verifyEqual(testCase, semantic.ErrorMessage, ...
        string(outputs.runTable.ErrorMessage(rowIndex)));

    if isempty(outputs.rawRuns(rowIndex).OriginalSolverResult)
        verifyFalse(testCase, semantic.HasOptimisationResult);
        verifyEmpty(testCase, semantic.OptimisationArchiveTable);
        verifyEmpty(testCase, semantic.OptimisationBatchesTable);
        verifyEmpty(testCase, semantic.OptimisationTraceTable);
    end
end

verifyEqual(testCase, numel(bundle.semanticRuns), ...
    height(outputs.runTable));
end

function testCSVReportingSchemasAndRows(testCase)
outputs = testCase.TestData.Outputs;
info = testCase.TestData.ExportInfo1;

protocolCSV = localReadCSVWithSchema( ...
    info.ProtocolCSVFile, outputs.protocolTable);
contractsCSV = localReadCSVWithSchema( ...
    info.SolverContractsCSVFile, outputs.solverContractTable);
runReference = outputs.runTable(:, localRunsCSVVariableNames());
runsCSV = localReadCSVWithSchema(info.RunsCSVFile, runReference);

verifyEqual(testCase, height(protocolCSV), 1);
verifyEqual(testCase, height(contractsCSV), 5);
verifyEqual(testCase, height(runsCSV), 10);
localVerifyCSVProjection(testCase, protocolCSV, outputs.protocolTable);
localVerifyCSVProjection(testCase, ...
    contractsCSV, outputs.solverContractTable);
localVerifyCSVProjection(testCase, runsCSV, runReference);

verifyTrue(testCase, ...
    ismember('ConformanceRunIndex', runsCSV.Properties.VariableNames));
verifyFalse(testCase, ...
    ismember('MacroReplication', runsCSV.Properties.VariableNames));
verifyFalse(testCase, ...
    ismember('SolverConfiguration', runsCSV.Properties.VariableNames));
verifyFalse(testCase, ...
    ismember('ProvisionalX', runsCSV.Properties.VariableNames));
verifyFalse(testCase, ...
    ismember('ValidationX', runsCSV.Properties.VariableNames));

required = { ...
    'ProvisionalXKey', ...
    'ValidationXKey', ...
    'ConfiguredOptimisationBudget', ...
    'OptimisationReplicationsUsed', ...
    'OptimisationGlobalSeed', ...
    'OptimisationRNGProtocolId', ...
    'ValidationGlobalSeed', ...
    'ValidationRNGProtocolId', ...
    'RunStatus', ...
    'ValidationStatus', ...
    'ValidationObjectiveEstimate', ...
    'ValidationObjectiveHalfWidth'};
verifyTrue(testCase, ...
    all(ismember(required, runsCSV.Properties.VariableNames)));
verifyEqual(testCase, runsCSV.RunId, string(outputs.runTable.RunId));
end

function testInputTablesAndCallerRNGAreUnchanged(testCase)
outputs = testCase.TestData.Outputs;

verifyEqual(testCase, outputs.protocolTable, ...
    testCase.TestData.ProtocolBefore);
verifyEqual(testCase, outputs.solverContractTable, ...
    testCase.TestData.ContractsBefore);
verifyTrue(testCase, isequaln(outputs.runTable, ...
    testCase.TestData.RunsBefore));
verifyEqual(testCase, testCase.TestData.RNGBeforeExport, ...
    testCase.TestData.RNGAfterFirstExport);
verifyEqual(testCase, testCase.TestData.RNGBeforeExport, ...
    testCase.TestData.RNGAfterSecondExport);
end

function testIndependentExportsReconstructSemanticallyEqualEvidence(testCase)
bundle1 = testCase.TestData.Bundle1;
bundle2 = testCase.TestData.Bundle2;
info1 = testCase.TestData.ExportInfo1;
info2 = testCase.TestData.ExportInfo2;
outputs = testCase.TestData.Outputs;

verifyTrue(testCase, isequaln(bundle1, bundle2));

references = { ...
    outputs.protocolTable, ...
    outputs.solverContractTable, ...
    outputs.runTable(:, localRunsCSVVariableNames())};
files1 = {info1.ProtocolCSVFile, info1.SolverContractsCSVFile, ...
    info1.RunsCSVFile};
files2 = {info2.ProtocolCSVFile, info2.SolverContractsCSVFile, ...
    info2.RunsCSVFile};

for k = 1:3
    csv1 = localReadCSVWithSchema(files1{k}, references{k});
    csv2 = localReadCSVWithSchema(files2{k}, references{k});
    localVerifyCSVProjection(testCase, csv1, references{k});
    localVerifyCSVProjection(testCase, csv2, references{k});
    verifyTrue(testCase, isequaln(csv1, csv2));
end
end

function testExporterSourceRespectsPersistenceBoundary(testCase)
source = localExecutableSource(localExporterPath());

forbidden = [ ...
    "run_noisy_quadratic_common_workflow_conformance("; ...
    "run_noisy_quadratic_random_search("; ...
    "run_noisy_quadratic_archive_band_search("; ...
    "run_noisy_quadratic_spsa("; ...
    "run_noisy_quadratic_gaussian_process_bo("; ...
    "run_noisy_quadratic_uncertainty_aware_lipschitz_band_search("; ...
    "sbso.algorithms."; ...
    "ValidationProtocol.validate("; ...
    "createEvaluationOracle("; ...
    ".evaluate("; ...
    ".solve("; ...
    "jsonencode("; ...
    "sbso.io."; ...
    "rng("; ...
    "rand("; ...
    "randn("];

for k = 1:numel(forbidden)
    verifyFalse(testCase, contains(source, forbidden(k)), ...
        "Forbidden exporter reference: " + forbidden(k));
end
end

function testInvalidInputsUseControlledErrors(testCase)
outputs = testCase.TestData.Outputs;
temporaryRoot = testCase.TestData.TemporaryRoot;
prefix = "SBSO:exportNoisyQuadraticCommonWorkflowConformance:";

verifyError(testCase, ...
    @() export_noisy_quadratic_common_workflow_conformance( ...
        [], fullfile(temporaryRoot, 'invalid1')), ...
    prefix + "InvalidOutputs");

missingField = rmfield(outputs, 'rawRuns');
verifyError(testCase, ...
    @() export_noisy_quadratic_common_workflow_conformance( ...
        missingField, fullfile(temporaryRoot, 'invalid2')), ...
    prefix + "InvalidOutputs");

badProtocol = outputs;
badProtocol.protocolTable = badProtocol.protocolTable([], :);
verifyError(testCase, ...
    @() export_noisy_quadratic_common_workflow_conformance( ...
        badProtocol, fullfile(temporaryRoot, 'invalid3')), ...
    prefix + "InvalidProtocolTable");

badRawRuns = outputs;
badRawRuns.rawRuns(1).RunId = "wrong-run";
verifyError(testCase, ...
    @() export_noisy_quadratic_common_workflow_conformance( ...
        badRawRuns, fullfile(temporaryRoot, 'invalid4')), ...
    prefix + "InvalidRawRuns");

verifyError(testCase, ...
    @() export_noisy_quadratic_common_workflow_conformance(outputs, 42), ...
    prefix + "InvalidOutputDirectory");
end

function T = localReadCSVWithSchema(filePath, reference)
names = reference.Properties.VariableNames;
types = strings(1, numel(names));

for k = 1:numel(names)
    value = reference.(names{k});
    if isstring(value)
        types(k) = "string";
    elseif islogical(value)
        types(k) = "logical";
    elseif isnumeric(value)
        types(k) = "double";
    else
        error('SBSO:testCommonWorkflowExport:UnsupportedCSVType', ...
            'Unsupported CSV reference type for %s.', names{k});
    end
end

options = delimitedTextImportOptions('NumVariables', numel(names));
options.DataLines = [2 Inf];
options.Delimiter = ',';
options.VariableNames = names;
options.VariableTypes = cellstr(types);
options.ExtraColumnsRule = 'ignore';
options.EmptyLineRule = 'read';
T = readtable(char(filePath), options);

for k = 1:numel(names)
    if isstring(T.(names{k}))
        values = T.(names{k});
        values(ismissing(values)) = "";
        T.(names{k}) = values;
    end
end
end

function localVerifyCSVProjection(testCase, actual, expected)
verifyEqual(testCase, actual.Properties.VariableNames, ...
    expected.Properties.VariableNames);
verifyEqual(testCase, height(actual), height(expected));

for k = 1:width(expected)
    name = expected.Properties.VariableNames{k};
    expectedValue = expected.(name);
    actualValue = actual.(name);

    if isstring(expectedValue)
        verifyEqual(testCase, actualValue, expectedValue, name);
    elseif islogical(expectedValue)
        verifyEqual(testCase, actualValue, expectedValue, name);
    else
        verifyEqual(testCase, isnan(actualValue), ...
            isnan(expectedValue), name);
        finiteRows = isfinite(expectedValue);
        verifyEqual(testCase, actualValue(finiteRows), ...
            expectedValue(finiteRows), 'AbsTol', 1e-12, name);
    end
end
end

function localVerifyPlainData(testCase, value, path)
if istable(value)
    names = value.Properties.VariableNames;
    for k = 1:numel(names)
        localVerifyPlainData(testCase, value.(names{k}), ...
            sprintf('%s.%s', path, names{k}));
    end
    return;
end

if isstruct(value)
    names = fieldnames(value);
    for elementIndex = 1:numel(value)
        for fieldIndex = 1:numel(names)
            localVerifyPlainData(testCase, ...
                value(elementIndex).(names{fieldIndex}), ...
                sprintf('%s(%d).%s', ...
                    path, elementIndex, names{fieldIndex}));
        end
    end
    return;
end

if iscell(value)
    for k = 1:numel(value)
        localVerifyPlainData(testCase, value{k}, ...
            sprintf('%s{%d}', path, k));
    end
    return;
end

isPlainLeaf = isnumeric(value) || islogical(value) || ischar(value) || ...
    isstring(value) || isdatetime(value) || isduration(value) || ...
    iscategorical(value) || isempty(value);
verifyTrue(testCase, isPlainLeaf, sprintf( ...
    'Non-plain evidence at %s has class %s.', path, class(value)));
end

function names = localRunsCSVVariableNames()
names = { ...
    'ExperimentProtocolId', 'RunId', 'ConformanceRunIndex', ...
    'SolverKey', 'SolverName', 'SolverClass', ...
    'ProblemName', 'ProblemId', 'ObjectiveSense', ...
    'OptimisationGlobalSeed', 'OptimisationRNGProtocolId', ...
    'AlgorithmRNGRole', 'AlgorithmSeed', 'ValidationGlobalSeed', ...
    'ValidationRNGProtocolId', 'ConfiguredOptimisationBudget', ...
    'OptimisationReplicationsUsed', 'UnusedOptimisationReplications', ...
    'NumCandidateEvaluations', 'NumIterations', ...
    'SolverTerminationStatus', 'SolverTerminationReason', ...
    'HasArchive', 'ArchiveRecordCount', 'BatchCount', 'TraceRowCount', ...
    'HasProvisionalRecommendation', 'ProvisionalXKey', ...
    'OptimisationObjectiveEstimate', 'OptimisationObjectiveHalfWidth', ...
    'ValidationProtocolId', 'ValidationStatus', 'ValidationReason', ...
    'ValidationReplications', 'ValidationXKey', ...
    'ValidationObjectiveEstimate', 'ValidationObjectiveHalfWidth', ...
    'ValidationMatchesProvisionalRecommendation', ...
    'OptimisationValidationSeparated', 'RunStatus', ...
    'ErrorIdentifier', 'ErrorMessage'};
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

function pathString = localExporterPath()
pathString = fullfile(localRepoRoot(), ...
    'examples', ...
    'noisyQuadratic', ...
    'export_noisy_quadratic_common_workflow_conformance.m');
end

function localRemoveTemporaryDirectory(pathString)
if isfolder(pathString)
    rmdir(pathString, 's');
end
end

function repoRoot = localRepoRoot()
thisFile = mfilename('fullpath');
integrationDirectory = fileparts(thisFile);
testsDirectory = fileparts(integrationDirectory);
repoRoot = fileparts(testsDirectory);
end
