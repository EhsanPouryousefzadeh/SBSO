function [outputs, exportInfo] = run_inventory_ss_full_benchmark(outputDirectory)
%RUN_INVENTORY_SS_FULL_BENCHMARK Run the complete inventory benchmark study.
%   [OUTPUTS, EXPORTINFO] = RUN_INVENTORY_SS_FULL_BENCHMARK(OUTPUTDIRECTORY)
%   executes the configured RandomSearch and ArchiveBandSearch benchmark,
%   performs separate post-optimisation validation, exports the benchmark
%   evidence, and creates descriptive figures.
%
%   OUTPUTDIRECTORY must be a new directory whose parent already exists.

narginchk(1, 1);

outputDirectory = localValidateOutputDirectory(outputDirectory);

repositoryRoot = localRepositoryRoot();
inventoryDirectory = fileparts(mfilename('fullpath'));

addpath(fullfile(repositoryRoot, 'src'), '-begin');
addpath(inventoryDirectory, '-begin');

localRequireCleanRepository(repositoryRoot);
localVerifySymbols(repositoryRoot);

%% Benchmark protocol and preflight

protocol = makeInventorySSBenchmarkProtocol();
plan = makeInventorySSBenchmarkPlan(protocol);

localVerifyPlan(protocol, plan);

fprintf('\n');
fprintf('Inventory benchmark study\n');
fprintf('Study:                    %s\n', protocol.StudyId);
fprintf('Version:                  %s\n', protocol.StudyVersion);
fprintf('Macro-replications:       %d\n', protocol.MacroReplications);
fprintf('Planned solver runs:      %d\n', height(plan.RunPlanTable));
fprintf('Optimisation contexts:    %d\n', ...
    sum(plan.RNGContextTable.Stage == "optimisation"));
fprintf('Validation contexts:      %d\n', ...
    sum(plan.RNGContextTable.Stage == "validation"));
fprintf('Total planned contexts:   %d\n', ...
    height(plan.RNGContextTable));
fprintf('RNG preflight:            passed\n\n');

%% Benchmark execution

benchmarkTimer = tic;

outputs = run_inventory_ss_benchmark(protocol);

benchmarkElapsedSeconds = toc(benchmarkTimer);

localVerifyBenchmarkResult(outputs, protocol);

%% Evidence export

exportInfo = export_inventory_ss_benchmark( ...
    outputs, outputDirectory);

localVerifyExport(exportInfo);

loaded = load( ...
    exportInfo.EvidenceBundleFile, ...
    'evidenceBundle');

evidenceBundle = loaded.evidenceBundle;

localVerifyEvidenceBundle(evidenceBundle, protocol);

%% Descriptive figures

figureDirectory = fullfile( ...
    char(exportInfo.OutputDirectory), ...
    'figures');

try
    figureFiles = generateInventorySSBenchmarkFigures( ...
        exportInfo.EvidenceBundleFile, ...
        figureDirectory);

    exportInfo.FigureDirectory = string(figureDirectory);
    exportInfo.FigureFiles = figureFiles;

catch figureError
    exportInfo.FigureDirectory = "";
    exportInfo.FigureFiles = strings(0, 1);

    warning( ...
        'SBSO:InventorySSFullBenchmark:FigureGenerationFailed', ...
        ['Benchmark evidence was exported successfully, but figure ', ...
         'generation failed: %s'], ...
        figureError.message);
end

exportInfo.BenchmarkElapsedSeconds = benchmarkElapsedSeconds;

%% Summary

fprintf('\n');
fprintf('Benchmark completed\n');
fprintf('Elapsed time:              %.3f h\n', ...
    benchmarkElapsedSeconds / 3600);
fprintf('Optimisation runs:         %d\n', ...
    height(outputs.OptimisationRunTable));
fprintf('Recommendations returned: %d\n', ...
    sum(outputs.RecommendationTable.RecommendationExists));
fprintf('Validations completed:     %d\n', ...
    sum(outputs.ValidationTable.Status == "completed"));
fprintf('Validation-feasible:       %d\n', ...
    sum(outputs.ValidationTable.ValidationIsFeasible));
fprintf('Eligible solver pairs:     %d / %d\n', ...
    sum(outputs.PairwiseComparisonTable.Eligible), ...
    height(outputs.PairwiseComparisonTable));
fprintf('Evidence directory:        %s\n', ...
    exportInfo.OutputDirectory);

if strlength(exportInfo.FigureDirectory) > 0
    fprintf('Figure directory:          %s\n', ...
        exportInfo.FigureDirectory);
end

fprintf('\nAggregate solver results\n');
disp(outputs.AggregateSolverTable);

fprintf('Aggregate pairwise results\n');
fprintf('DeltaObjective = validation objective ABS - validation objective RS\n');
disp(outputs.AggregatePairwiseTable);

end


function outputDirectory = localValidateOutputDirectory(value)

if ischar(value)
    value = string(value);
end

if ~(isstring(value) && isscalar(value) && ...
        ~ismissing(value) && strlength(strtrim(value)) > 0)
    error( ...
        'SBSO:InventorySSFullBenchmark:InvalidOutputDirectory', ...
        'outputDirectory must be nonempty scalar text.');
end

outputDirectory = strtrim(value);

if isfolder(outputDirectory) || isfile(outputDirectory)
    error( ...
        'SBSO:InventorySSFullBenchmark:OutputExists', ...
        'outputDirectory must not already exist: %s', ...
        outputDirectory);
end

parentDirectory = fileparts(char(outputDirectory));

if isempty(parentDirectory)
    parentDirectory = pwd;
end

if ~isfolder(parentDirectory)
    error( ...
        'SBSO:InventorySSFullBenchmark:MissingParentDirectory', ...
        'The output parent directory does not exist: %s', ...
        parentDirectory);
end

end


function repositoryRoot = localRepositoryRoot()

inventoryDirectory = fileparts(mfilename('fullpath'));
examplesDirectory = fileparts(inventoryDirectory);
repositoryRoot = fileparts(examplesDirectory);

end


function localRequireCleanRepository(repositoryRoot)

gitDirectory = fullfile(repositoryRoot, '.git');

if ~isfolder(gitDirectory)
    return;
end

[status, output] = system(sprintf( ...
    'git -C "%s" status --short', ...
    repositoryRoot));

if status ~= 0
    error( ...
        'SBSO:InventorySSFullBenchmark:GitStatusFailed', ...
        'Could not determine repository status.');
end

if strlength(strtrim(string(output))) > 0
    error( ...
        'SBSO:InventorySSFullBenchmark:DirtyRepository', ...
        ['The repository must be clean before running the full ', ...
         'benchmark study.']);
end

end


function localVerifySymbols(repositoryRoot)

symbols = [ ...
    "sbso.algorithms.RandomSearch"
    "sbso.algorithms.ArchiveBandSearch"
    "sbso.validation.ValidationProtocol"
    "sbso.validation.ValidationResult"
    "sbso.rng.preflightRNGSchedule"
    "makeInventorySSProblem"
    "makeInventorySSBenchmarkProtocol"
    "makeInventorySSBenchmarkPlan"
    "run_inventory_ss_benchmark"
    "export_inventory_ss_benchmark"
    "generateInventorySSBenchmarkFigures"
    ];

for index = 1:numel(symbols)

    resolved = string(which(symbols(index)));

    if strlength(resolved) == 0 || ...
            ~startsWith(resolved, string(repositoryRoot))
        error( ...
            'SBSO:InventorySSFullBenchmark:UnexpectedMATLABPath', ...
            '%s resolved outside the active SBSO repository.', ...
            symbols(index));
    end

end

end


function localVerifyPlan(protocol, plan)

if protocol.StudyId ~= "inventorySS-rs-abs-benchmark" || ...
        protocol.StudyVersion ~= "1"
    error( ...
        'SBSO:InventorySSFullBenchmark:UnexpectedProtocol', ...
        'Unexpected inventory benchmark study identity.');
end

if height(plan.RunPlanTable) ~= 40
    error( ...
        'SBSO:InventorySSFullBenchmark:UnexpectedRunPlan', ...
        'The production benchmark must contain 40 solver runs.');
end

optimisationContexts = sum( ...
    plan.RNGContextTable.Stage == "optimisation");

validationContexts = sum( ...
    plan.RNGContextTable.Stage == "validation");

if optimisationContexts ~= 10000 || ...
        validationContexts ~= 8000 || ...
        height(plan.RNGContextTable) ~= 18000
    error( ...
        'SBSO:InventorySSFullBenchmark:UnexpectedRNGPlan', ...
        'The production RNG schedule does not match the configured study.');
end

if ~plan.RNGPreflight.Passed || ...
        plan.RNGPreflight.Summary.AccidentalCollisionGroups ~= 0 || ...
        plan.RNGPreflight.Summary.AccidentalCollisionPairs ~= 0 || ...
        plan.RNGPreflight.Summary.InvalidSharingGroups ~= 0
    error( ...
        'SBSO:InventorySSFullBenchmark:RNGPreflightFailed', ...
        'The complete benchmark RNG schedule did not pass preflight.');
end

end


function localVerifyBenchmarkResult(outputs, protocol)

requiredTables = { ...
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

for index = 1:numel(requiredTables)
    name = requiredTables{index};

    if ~isfield(outputs, name) || ~istable(outputs.(name))
        error( ...
            'SBSO:InventorySSFullBenchmark:MissingEvidenceTable', ...
            'Benchmark output %s is missing or invalid.', ...
            name);
    end
end

if ~outputs.rngPreflight.Passed || ...
        ~outputs.rngExecutionAudit.Passed || ...
        ~outputs.rngExecutionAudit.MatchingPassed || ...
        ~outputs.rngExecutionAudit.AllUnusedContextsExplained || ...
        ~outputs.rngExecutionAudit.EvidenceComplete
    error( ...
        'SBSO:InventorySSFullBenchmark:RNGExecutionAuditFailed', ...
        'Benchmark execution did not pass the RNG evidence audit.');
end

if string(outputs.studyStatus) ~= "completed"
    error( ...
        'SBSO:InventorySSFullBenchmark:IncompleteStudy', ...
        'Benchmark study status is %s.', ...
        string(outputs.studyStatus));
end

if height(outputs.RunPlanTable) ~= ...
        2 * protocol.MacroReplications || ...
        height(outputs.OptimisationRunTable) ~= ...
        2 * protocol.MacroReplications || ...
        height(outputs.RecommendationTable) ~= ...
        2 * protocol.MacroReplications || ...
        height(outputs.ValidationTable) ~= ...
        2 * protocol.MacroReplications || ...
        height(outputs.PairwiseComparisonTable) ~= ...
        protocol.MacroReplications
    error( ...
        'SBSO:InventorySSFullBenchmark:EvidenceCardinalityMismatch', ...
        'Benchmark evidence table cardinalities are inconsistent.');
end

if height(outputs.ObservationEvidenceTable) ~= ...
        outputs.rngExecutionAudit.ActualContexts || ...
        outputs.rngExecutionAudit.MatchedContexts ~= ...
        outputs.rngExecutionAudit.ActualContexts
    error( ...
        'SBSO:InventorySSFullBenchmark:RNGExecutionMismatch', ...
        'Observation evidence does not match executed RNG contexts.');
end

completedValidation = outputs.ValidationTable.Status == "completed";

if any(completedValidation & ...
        outputs.ValidationTable.ValidationReplicationCount ~= ...
        protocol.Validation.NumValidationReplications)
    error( ...
        'SBSO:InventorySSFullBenchmark:ValidationCountMismatch', ...
        'A completed validation used an unexpected replication count.');
end

if any(completedValidation)

    deltaError = abs( ...
        outputs.ValidationTable.DeltaEstimate(completedValidation) - ...
        (outputs.ValidationTable.ConstraintEstimate(completedValidation) + ...
        0.10));

    if any(deltaError > 1e-12)
        error( ...
            'SBSO:InventorySSFullBenchmark:ValidationMappingMismatch', ...
            'Validation constraint and service-level estimates are inconsistent.');
    end

end

end


function localVerifyExport(exportInfo)

if ~isfolder(exportInfo.OutputDirectory)
    error( ...
        'SBSO:InventorySSFullBenchmark:MissingExportDirectory', ...
        'Benchmark export directory was not created.');
end

if numel(exportInfo.CSVFiles) ~= 11 || ...
        ~all(arrayfun(@isfile, exportInfo.CSVFiles)) || ...
        ~isfile(exportInfo.EvidenceBundleFile)
    error( ...
        'SBSO:InventorySSFullBenchmark:IncompleteExport', ...
        'Benchmark evidence export is incomplete.');
end

end


function localVerifyEvidenceBundle(bundle, protocol)

if string(bundle.StudyId) ~= protocol.StudyId || ...
        string(bundle.StudyVersion) ~= protocol.StudyVersion || ...
        string(bundle.StudyStatus) ~= "completed"
    error( ...
        'SBSO:InventorySSFullBenchmark:EvidenceIdentityMismatch', ...
        'Exported benchmark evidence has an unexpected identity.');
end

if ~bundle.RNGPreflight.Passed || ...
        ~bundle.RNGExecutionAudit.Passed
    error( ...
        'SBSO:InventorySSFullBenchmark:InvalidEvidenceBundle', ...
        'Exported benchmark evidence did not retain passing RNG audits.');
end

if height(bundle.RunPlanTable) ~= 40 || ...
        height(bundle.RNGContextTable) ~= 18000 || ...
        height(bundle.PairwiseComparisonTable) ~= ...
        protocol.MacroReplications
    error( ...
        'SBSO:InventorySSFullBenchmark:EvidenceBundleCardinalityMismatch', ...
        'Exported benchmark evidence has inconsistent table cardinalities.');
end

end
