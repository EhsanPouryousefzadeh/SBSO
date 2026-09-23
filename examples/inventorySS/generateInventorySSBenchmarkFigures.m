function figureFiles = generateInventorySSBenchmarkFigures( ...
        evidenceBundleFile, figureDirectory)
%GENERATEINVENTORYSSBENCHMARKFIGURES Create benchmark figures from evidence.
%   FIGUREFILES = GENERATEINVENTORYSSBENCHMARKFIGURES(BUNDLEFILE, FIGUREDIR)
%   loads an exported inventorySS benchmark evidence bundle and creates the
%   descriptive objective, service-level, and eligible-pair comparison
%   figures. It performs no simulation, optimisation, or validation.
%
%   FIGUREDIR is created when absent. A complete existing PNG/PDF pair is
%   preserved; a partial pair is rejected to avoid silently mixing output
%   from different generation attempts.

narginchk(2, 2);

evidenceBundleFile = localExistingFile( ...
    evidenceBundleFile, 'evidenceBundleFile');
figureDirectory = localFigureDirectory(figureDirectory);

loaded = load(evidenceBundleFile, 'evidenceBundle');
if ~isfield(loaded, 'evidenceBundle') || ...
        ~(isstruct(loaded.evidenceBundle) && ...
        isscalar(loaded.evidenceBundle))
    error('SBSO:InventorySSBenchmarkFigures:InvalidEvidenceBundle', ...
        'The MAT file must contain one scalar evidenceBundle struct.');
end
evidence = loaded.evidenceBundle;
localValidateEvidence(evidence);

runIndexTable = evidence.RunPlanTable(:, { ...
    'RunId', 'MacroReplicationIndex'});
validation = innerjoin( ...
    evidence.ValidationTable, runIndexTable, 'Keys', 'RunId');
if height(validation) ~= height(evidence.ValidationTable)
    error('SBSO:InventorySSBenchmarkFigures:FigureDataMismatch', ...
        'Validation and run-plan tables could not be joined uniquely.');
end
validation = sortrows( ...
    validation, {'MacroReplicationIndex', 'SolverName'});

randomSearch = validation.SolverName == "RandomSearch";
archiveBandSearch = validation.SolverName == "ArchiveBandSearch";
if sum(randomSearch) ~= 20 || sum(archiveBandSearch) ~= 20
    error('SBSO:InventorySSBenchmarkFigures:FigureDataMismatch', ...
        'Expected 20 validation rows for each benchmark solver.');
end

figureFiles = strings(0, 1);
figureFiles = [figureFiles; localValidationObjectiveFigure( ...
    validation, randomSearch, archiveBandSearch, figureDirectory)];
figureFiles = [figureFiles; localValidationServiceFigure( ...
    validation, randomSearch, archiveBandSearch, figureDirectory)];
figureFiles = [figureFiles; localPairwiseDifferenceFigure( ...
    evidence.PairwiseComparisonTable, figureDirectory)];
end

function files = localValidationObjectiveFigure( ...
        validation, randomSearch, archiveBandSearch, directory)
baseName = 'validation_objective_by_macroreplication';
[files, shouldGenerate] = localFigureTargets(directory, baseName);
if ~shouldGenerate
    return;
end

fig = figure('Visible', 'off', 'Position', [100 100 900 520]);
cleanup = onCleanup(@() localCloseFigure(fig));
axesHandle = axes(fig);
hold(axesHandle, 'on');
errorbar(axesHandle, ...
    validation.MacroReplicationIndex(randomSearch), ...
    validation.ObjectiveEstimate(randomSearch), ...
    validation.ObjectiveHalfWidth(randomSearch), ...
    '-o', 'DisplayName', 'RandomSearch');
errorbar(axesHandle, ...
    validation.MacroReplicationIndex(archiveBandSearch), ...
    validation.ObjectiveEstimate(archiveBandSearch), ...
    validation.ObjectiveHalfWidth(archiveBandSearch), ...
    '-s', 'DisplayName', 'ArchiveBandSearch');
xlabel(axesHandle, 'Macro-replication');
ylabel(axesHandle, 'Validation objective estimate');
title(axesHandle, 'Post-optimisation validation objective');
legend(axesHandle, 'Location', 'best');
grid(axesHandle, 'on');
box(axesHandle, 'on');
localExportFigure(fig, files);
clear cleanup;
end

function files = localValidationServiceFigure( ...
        validation, randomSearch, archiveBandSearch, directory)
baseName = 'validation_service_level_by_macroreplication';
[files, shouldGenerate] = localFigureTargets(directory, baseName);
if ~shouldGenerate
    return;
end

fig = figure('Visible', 'off', 'Position', [100 100 900 520]);
cleanup = onCleanup(@() localCloseFigure(fig));
axesHandle = axes(fig);
hold(axesHandle, 'on');
errorbar(axesHandle, ...
    validation.MacroReplicationIndex(randomSearch), ...
    validation.DeltaEstimate(randomSearch), ...
    validation.ConstraintHalfWidth(randomSearch), ...
    '-o', 'DisplayName', 'RandomSearch');
errorbar(axesHandle, ...
    validation.MacroReplicationIndex(archiveBandSearch), ...
    validation.DeltaEstimate(archiveBandSearch), ...
    validation.ConstraintHalfWidth(archiveBandSearch), ...
    '-s', 'DisplayName', 'ArchiveBandSearch');
yline(axesHandle, 0.10, '--', 'Constraint threshold', ...
    'HandleVisibility', 'off');
xlabel(axesHandle, 'Macro-replication');
ylabel(axesHandle, 'Estimated unmet-demand fraction, \delta');
title(axesHandle, 'Post-optimisation validation service level');
legend(axesHandle, 'Location', 'best');
grid(axesHandle, 'on');
box(axesHandle, 'on');
localExportFigure(fig, files);
clear cleanup;
end

function files = localPairwiseDifferenceFigure(pairs, directory)
baseName = 'pairwise_validation_objective_difference';
[files, shouldGenerate] = localFigureTargets(directory, baseName);
if ~shouldGenerate
    return;
end

difference = pairs.DeltaObjective;
difference(~pairs.Eligible) = NaN;
fig = figure('Visible', 'off', 'Position', [100 100 900 520]);
cleanup = onCleanup(@() localCloseFigure(fig));
axesHandle = axes(fig);
plot(axesHandle, (1:height(pairs)).', difference, '-o');
hold(axesHandle, 'on');
yline(axesHandle, 0, '--');
xlabel(axesHandle, 'Macro-replication');
ylabel(axesHandle, 'Validation objective difference (ABS - RS)');
title(axesHandle, sprintf( ...
    'Pairwise validation objective difference (%d/%d eligible)', ...
    sum(pairs.Eligible), height(pairs)));
grid(axesHandle, 'on');
box(axesHandle, 'on');
localExportFigure(fig, files);
clear cleanup;
end

function [files, shouldGenerate] = localFigureTargets(directory, baseName)
pngFile = fullfile(directory, [baseName '.png']);
pdfFile = fullfile(directory, [baseName '.pdf']);
files = [string(pngFile); string(pdfFile)];
pngExists = isfile(pngFile);
pdfExists = isfile(pdfFile);
if xor(pngExists, pdfExists)
    error('SBSO:InventorySSBenchmarkFigures:PartialFigurePair', ...
        'Figure output for %s is incomplete.', baseName);
end
shouldGenerate = ~(pngExists && pdfExists);
end

function localExportFigure(fig, files)
exportgraphics(fig, files(1), 'Resolution', 300);
exportgraphics(fig, files(2), 'ContentType', 'vector');
end

function localCloseFigure(fig)
if isgraphics(fig, 'figure')
    close(fig);
end
end

function localValidateEvidence(evidence)
requiredTables = { ...
    'RunPlanTable', 'ValidationTable', 'PairwiseComparisonTable'};
for index = 1:numel(requiredTables)
    name = requiredTables{index};
    if ~isfield(evidence, name) || ~istable(evidence.(name))
        error('SBSO:InventorySSBenchmarkFigures:MissingEvidenceTable', ...
            'Evidence table %s is missing or invalid.', name);
    end
end
localRequireVariables(evidence.RunPlanTable, ...
    {'RunId', 'MacroReplicationIndex'}, 'RunPlanTable');
localRequireVariables(evidence.ValidationTable, { ...
    'RunId', 'SolverName', 'ObjectiveEstimate', ...
    'ObjectiveHalfWidth', 'DeltaEstimate', 'ConstraintHalfWidth'}, ...
    'ValidationTable');
localRequireVariables(evidence.PairwiseComparisonTable, ...
    {'Eligible', 'DeltaObjective'}, 'PairwiseComparisonTable');
if height(evidence.RunPlanTable) ~= 40 || ...
        height(evidence.ValidationTable) ~= 40 || ...
        height(evidence.PairwiseComparisonTable) ~= 20
    error('SBSO:InventorySSBenchmarkFigures:UnexpectedEvidenceSize', ...
        'The evidence tables do not match the frozen benchmark design.');
end
end

function localRequireVariables(value, names, tableName)
missing = setdiff(names, value.Properties.VariableNames, 'stable');
if ~isempty(missing)
    error('SBSO:InventorySSBenchmarkFigures:MissingTableVariable', ...
        '%s is missing variable %s.', tableName, missing{1});
end
end

function pathString = localExistingFile(value, name)
pathString = localText(value, name);
if ~isfile(pathString)
    error('SBSO:InventorySSBenchmarkFigures:MissingEvidenceFile', ...
        '%s does not identify an existing file.', name);
end
end

function directory = localFigureDirectory(value)
directory = localText(value, 'figureDirectory');
if isfile(directory)
    error('SBSO:InventorySSBenchmarkFigures:InvalidFigureDirectory', ...
        'figureDirectory identifies an existing file.');
end
if ~isfolder(directory)
    [created, message] = mkdir(directory);
    if ~created
        error('SBSO:InventorySSBenchmarkFigures:CreateDirectoryFailed', ...
            'Could not create figureDirectory: %s', message);
    end
end
end

function value = localText(value, name)
if ischar(value)
    value = string(value);
end
if ~(isstring(value) && isscalar(value) && ~ismissing(value) && ...
        strlength(strtrim(value)) > 0)
    error('SBSO:InventorySSBenchmarkFigures:InvalidTextInput', ...
        '%s must be nonempty scalar text.', name);
end
value = strtrim(value);
end
