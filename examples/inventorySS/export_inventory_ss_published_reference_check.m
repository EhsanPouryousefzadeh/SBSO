function exportInfo = export_inventory_ss_published_reference_check( ...
        outputs, outputDirectory)
%EXPORT_INVENTORY_SS_PUBLISHED_REFERENCE_CHECK Export reference evidence.
%   EXPORTINFO = EXPORT_INVENTORY_SS_PUBLISHED_REFERENCE_CHECK(OUTPUTS, DIR)
%   writes completed published-reference evidence to a new directory. The
%   function performs no preflight, simulation, evaluation, optimisation,
%   or validation.

narginchk(2, 2);

tableFields = { ...
    'PublishedReferenceProtocolTable', ...
    'RNGContextTable', ...
    'PolicyResultTable', ...
    'ReplicationEvidenceTable', ...
    'ComparisonTable'};
csvNames = { ...
    'PublishedReferenceProtocol.csv', ...
    'RNGContextTable.csv', ...
    'PolicyResultTable.csv', ...
    'ReplicationEvidenceTable.csv', ...
    'ComparisonTable.csv'};
localValidateOutputs(outputs, tableFields);
destination = localResolveNewDirectory(outputDirectory);
parentDirectory = fileparts(destination);
stagingDirectory = tempname(parentDirectory);
[created, message] = mkdir(stagingDirectory);
if ~created
    error('SBSO:InventorySSPublishedReferenceExport:CreateFailed', ...
        'Could not create staging directory: %s', message);
end
cleanup = onCleanup(@() localRemoveDirectory(stagingDirectory));

csvFiles = strings(numel(tableFields), 1);
for index = 1:numel(tableFields)
    sourceName = tableFields{index};
    csvFile = fullfile(stagingDirectory, csvNames{index});
    writetable(outputs.(sourceName), csvFile, 'QuoteStrings', true);
    csvFiles(index) = string(fullfile(destination, csvNames{index}));
end

evidenceBundle = struct();
evidenceBundle.SchemaVersion = string(outputs.protocol.SchemaVersion);
evidenceBundle.StudyId = string(outputs.protocol.StudyId);
evidenceBundle.StudyVersion = string(outputs.protocol.StudyVersion);
evidenceBundle.Protocol = outputs.protocol;
evidenceBundle.RNGSchedule = outputs.rngSchedule;
evidenceBundle.RNGPreflight = outputs.rngPreflight;
evidenceBundle.RNGExecutionAudit = outputs.rngExecutionAudit;
evidenceBundle.EvaluationResultEvidence = ...
    outputs.EvaluationResultEvidence;
evidenceBundle.RepositoryProvenance = outputs.repositoryProvenance;
evidenceBundle.StudyStatus = string(outputs.studyStatus);
for index = 1:numel(tableFields)
    name = tableFields{index};
    evidenceBundle.(name) = outputs.(name);
end
localRequirePlainData(evidenceBundle, 'evidenceBundle');

bundleName = 'inventorySSPublishedReferenceEvidence.mat';
save(fullfile(stagingDirectory, bundleName), 'evidenceBundle');
[moved, message] = movefile(stagingDirectory, destination);
if ~moved
    error('SBSO:InventorySSPublishedReferenceExport:MoveFailed', ...
        'Could not finalize the export directory: %s', message);
end

exportInfo = struct();
exportInfo.OutputDirectory = string(destination);
exportInfo.TableNames = string(tableFields(:));
exportInfo.CSVFiles = csvFiles;
exportInfo.EvidenceBundleFile = string(fullfile(destination, bundleName));
exportInfo.SchemaVersion = string(outputs.protocol.SchemaVersion);
exportInfo.StudyId = string(outputs.protocol.StudyId);
exportInfo.StudyVersion = string(outputs.protocol.StudyVersion);
end

function localValidateOutputs(outputs, tableFields)
if ~(isstruct(outputs) && isscalar(outputs))
    error('SBSO:InventorySSPublishedReferenceExport:InvalidOutputs', ...
        'outputs must be a scalar published-reference result struct.');
end
required = [{'protocol', 'rngSchedule', 'rngPreflight', ...
    'rngExecutionAudit', 'EvaluationResultEvidence', 'studyStatus', ...
    'repositoryProvenance'}, tableFields];
missing = required(~isfield(outputs, required));
if ~isempty(missing)
    error('SBSO:InventorySSPublishedReferenceExport:MissingOutput', ...
        'Published-reference outputs are missing field %s.', missing{1});
end
for index = 1:numel(tableFields)
    name = tableFields{index};
    if ~istable(outputs.(name))
        error('SBSO:InventorySSPublishedReferenceExport:InvalidTable', ...
            '%s must be a MATLAB table.', name);
    end
end
if ~istable(outputs.rngSchedule) || ...
        ~outputs.rngPreflight.Passed || ...
        ~outputs.rngExecutionAudit.Passed || ...
        string(outputs.studyStatus) ~= "completed"
    error('SBSO:InventorySSPublishedReferenceExport:InconsistentEvidence', ...
        'Only completed, preflighted, RNG-audited evidence may be exported.');
end
if height(outputs.PublishedReferenceProtocolTable) ~= 1 || ...
        height(outputs.RNGContextTable) ~= 30 || ...
        height(outputs.PolicyResultTable) ~= 3 || ...
        height(outputs.ReplicationEvidenceTable) ~= 30 || ...
        height(outputs.ComparisonTable) ~= 3 || ...
        ~isequal(outputs.RNGContextTable, ...
        outputs.rngPreflight.ContextTable)
    error('SBSO:InventorySSPublishedReferenceExport:InconsistentEvidence', ...
        'Published-reference evidence cardinalities are inconsistent.');
end
localRequireVariables(outputs.PublishedReferenceProtocolTable, ...
    {'StudyId', 'StudyVersion', 'ProtocolId', 'TotalPlannedContexts'});
localRequireVariables(outputs.RNGContextTable, ...
    {'ContextId', 'PolicyId', 'EvaluationId', 'ReplicationIndex', ...
    'StreamType', 'Seed'});
localRequireVariables(outputs.PolicyResultTable, ...
    {'PolicyId', 'EvaluationId', 'NumReplications', ...
    'ObjectiveEstimate', 'StockoutEstimate'});
localRequireVariables(outputs.ReplicationEvidenceTable, ...
    {'ContextId', 'PolicyId', 'EvaluationId', 'ReplicationIndex', ...
    'StreamType', 'Seed', 'ObjectiveObservation', ...
    'StockoutObservation'});
localRequireVariables(outputs.ComparisonTable, ...
    {'PolicyId', 'PublishedTC', 'SBSOTCEstimate', ...
    'SBSOTCStandardError', 'SBSOTCHalfWidth', ...
    'TCDifference', 'TCRelativeDifference', ...
    'PublishedStockout', 'SBSOStockoutEstimate', ...
    'SBSOStockoutStandardError', 'SBSOStockoutHalfWidth', ...
    'StockoutDifference', ...
    'PublishedTCInsideSBSOMonteCarloInterval', ...
    'PublishedStockoutInsideSBSOMonteCarloInterval'});
if ~(iscell(outputs.EvaluationResultEvidence) && ...
        numel(outputs.EvaluationResultEvidence) == 3)
    error('SBSO:InventorySSPublishedReferenceExport:InconsistentEvidence', ...
        'EvaluationResultEvidence must contain three retained results.');
end
end

function localRequireVariables(value, names)
missing = setdiff(names, value.Properties.VariableNames, 'stable');
if ~isempty(missing)
    error('SBSO:InventorySSPublishedReferenceExport:MissingTableVariable', ...
        'An evidence table is missing variable %s.', missing{1});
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
    error('SBSO:InventorySSPublishedReferenceExport:MissingParentDirectory', ...
        'The export parent directory must already exist.');
end
if isfolder(destination) || isfile(destination)
    error('SBSO:InventorySSPublishedReferenceExport:OutputExists', ...
        'The export output directory must be new.');
end
end

function tf = localIsAbsolutePath(value)
tf = ~isempty(regexp(value, '^[A-Za-z]:[\\/]', 'once')) || ...
    startsWith(value, filesep);
end

function localInvalidDirectory()
error('SBSO:InventorySSPublishedReferenceExport:InvalidOutputDirectory', ...
    'outputDirectory must be nonempty scalar text.');
end

function localRequirePlainData(value, path)
if istable(value)
    names = value.Properties.VariableNames;
    for index = 1:numel(names)
        localRequirePlainData(value.(names{index}), ...
            sprintf('%s.%s', path, names{index}));
    end
    return;
end
if isstruct(value)
    names = fieldnames(value);
    for elementIndex = 1:numel(value)
        for fieldIndex = 1:numel(names)
            localRequirePlainData(value(elementIndex).(names{fieldIndex}), ...
                sprintf('%s(%d).%s', ...
                path, elementIndex, names{fieldIndex}));
        end
    end
    return;
end
if iscell(value)
    for index = 1:numel(value)
        localRequirePlainData(value{index}, ...
            sprintf('%s{%d}', path, index));
    end
    return;
end
isPlainLeaf = isnumeric(value) || islogical(value) || ischar(value) || ...
    isstring(value) || isdatetime(value) || isduration(value) || ...
    iscategorical(value) || isempty(value);
if ~isPlainLeaf
    error('SBSO:InventorySSPublishedReferenceExport:NonPlainEvidence', ...
        'Evidence field %s has unsupported class %s.', path, class(value));
end
end

function localRemoveDirectory(directory)
if isfolder(directory)
    rmdir(directory, 's');
end
end
