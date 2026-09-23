function exportInfo = export_inventory_ss_benchmark(outputs, outputDirectory)
%EXPORT_INVENTORY_SS_BENCHMARK Export completed benchmark evidence.
%   EXPORTINFO = EXPORT_INVENTORY_SS_BENCHMARK(OUTPUTS, OUTPUTDIRECTORY)
%   writes the eleven benchmark evidence tables as CSV files and a
%   MATLAB-native evidence bundle. OUTPUTDIRECTORY must not already exist.
%   The function exports existing results only and performs no stochastic
%   execution.

tableNames = { ...
    'StudyPlanTable', ...
    'RunPlanTable', ...
    'RNGContextTable', ...
    'OptimisationRunTable', ...
    'RecommendationTable', ...
    'EvaluationEvidenceTable', ...
    'ObservationEvidenceTable', ...
    'ValidationTable', ...
    'PairwiseComparisonTable', ...
    'AggregateSolverTable', ...
    'AggregatePairwiseTable'};
localValidateOutputs(outputs, tableNames);
destination = localResolveNewDirectory(outputDirectory);
parentDirectory = fileparts(destination);
stagingDirectory = tempname(parentDirectory);
[created, message] = mkdir(stagingDirectory);
if ~created
    error('SBSO:InventorySSBenchmarkExport:CreateFailed', ...
        'Could not create staging directory: %s', message);
end
cleanup = onCleanup(@() localRemoveDirectory(stagingDirectory));

csvFiles = strings(numel(tableNames), 1);
for k = 1:numel(tableNames)
    name = tableNames{k};
    csvFile = fullfile(stagingDirectory, [name '.csv']);
    writetable(outputs.(name), csvFile, 'QuoteStrings', true);
    csvFiles(k) = string(fullfile(destination, [name '.csv']));
end

evidenceBundle = struct();
evidenceBundle.SchemaVersion = string(outputs.protocol.SchemaVersion);
evidenceBundle.StudyId = string(outputs.protocol.StudyId);
evidenceBundle.StudyVersion = string(outputs.protocol.StudyVersion);
evidenceBundle.Protocol = outputs.protocol;
evidenceBundle.RNGPreflight = outputs.rngPreflight;
evidenceBundle.RNGExecutionAudit = outputs.rngExecutionAudit;
evidenceBundle.StudyStatus = string(outputs.studyStatus);
for k = 1:numel(tableNames)
    name = tableNames{k};
    evidenceBundle.(name) = outputs.(name);
end
localRequirePlainData(evidenceBundle, 'evidenceBundle');

bundleName = 'inventorySSBenchmarkEvidence.mat';
save(fullfile(stagingDirectory, bundleName), 'evidenceBundle');
[moved, message] = movefile(stagingDirectory, destination);
if ~moved
    error('SBSO:InventorySSBenchmarkExport:MoveFailed', ...
        'Could not finalize the export directory: %s', message);
end

exportInfo = struct();
exportInfo.OutputDirectory = string(destination);
exportInfo.TableNames = string(tableNames(:));
exportInfo.CSVFiles = csvFiles;
exportInfo.EvidenceBundleFile = string(fullfile(destination, bundleName));
exportInfo.SchemaVersion = string(outputs.protocol.SchemaVersion);
exportInfo.StudyId = string(outputs.protocol.StudyId);
exportInfo.StudyVersion = string(outputs.protocol.StudyVersion);
end

function localValidateOutputs(outputs, tableNames)
if ~(isstruct(outputs) && isscalar(outputs))
    error('SBSO:InventorySSBenchmarkExport:InvalidOutputs', ...
        'outputs must be a scalar benchmark result struct.');
end
required = [{'protocol', 'rngPreflight', 'rngExecutionAudit', ...
    'studyStatus'}, tableNames];
missing = required(~isfield(outputs, required));
if ~isempty(missing)
    error('SBSO:InventorySSBenchmarkExport:MissingOutput', ...
        'Benchmark outputs are missing field %s.', missing{1});
end
for k = 1:numel(tableNames)
    if ~istable(outputs.(tableNames{k}))
        error('SBSO:InventorySSBenchmarkExport:InvalidTable', ...
            '%s must be a MATLAB table.', tableNames{k});
    end
end
if ~outputs.rngPreflight.Passed || ~outputs.rngExecutionAudit.Passed
    error('SBSO:InventorySSBenchmarkExport:InconsistentEvidence', ...
        'Only preflighted, RNG-audited benchmark evidence may be exported.');
end
end

function destination = localResolveNewDirectory(value)
if isstring(value)
    if ~isscalar(value)
        localInvalidDirectory();
    end
    value = char(value);
end
if ~(ischar(value) && ~isempty(strtrim(value)))
    localInvalidDirectory();
end
value = strtrim(value);
if ~localIsAbsolutePath(value)
    value = fullfile(pwd, value);
end
destination = char(java.io.File(value).getCanonicalPath());
parentDirectory = fileparts(destination);
if ~isfolder(parentDirectory)
    error('SBSO:InventorySSBenchmarkExport:MissingParentDirectory', ...
        'The export parent directory must already exist.');
end
if isfolder(destination) || isfile(destination)
    error('SBSO:InventorySSBenchmarkExport:OutputExists', ...
        'The export output directory must be new.');
end
end

function tf = localIsAbsolutePath(value)
tf = ~isempty(regexp(value, '^[A-Za-z]:[\\/]', 'once')) || ...
    startsWith(value, filesep);
end

function localInvalidDirectory()
error('SBSO:InventorySSBenchmarkExport:InvalidOutputDirectory', ...
    'outputDirectory must be nonempty scalar text.');
end

function localRequirePlainData(value, path)
if istable(value)
    names = value.Properties.VariableNames;
    for k = 1:numel(names)
        localRequirePlainData(value.(names{k}), ...
            sprintf('%s.%s', path, names{k}));
    end
    return;
end
if isstruct(value)
    names = fieldnames(value);
    for elementIndex = 1:numel(value)
        for fieldIndex = 1:numel(names)
            localRequirePlainData(value(elementIndex).(names{fieldIndex}), ...
                sprintf('%s(%d).%s', path, elementIndex, names{fieldIndex}));
        end
    end
    return;
end
if iscell(value)
    for k = 1:numel(value)
        localRequirePlainData(value{k}, sprintf('%s{%d}', path, k));
    end
    return;
end
isPlainLeaf = isnumeric(value) || islogical(value) || ischar(value) || ...
    isstring(value) || isdatetime(value) || isduration(value) || ...
    iscategorical(value) || isempty(value);
if ~isPlainLeaf
    error('SBSO:InventorySSBenchmarkExport:NonPlainEvidence', ...
        'Evidence field %s has unsupported class %s.', path, class(value));
end
end

function localRemoveDirectory(directory)
if isfolder(directory)
    rmdir(directory, 's');
end
end
