function [instanceSummary, fdSummary, metadata] = ...
        summarize_bbob_noisy_tier_c_endpoints(reportingRecords)
%SUMMARIZE_BBOB_NOISY_TIER_C_ENDPOINTS Aggregate validated endpoints.
%   [INSTANCE, FUNCTIONDIMENSION, METADATA] =
%   SUMMARIZE_BBOB_NOISY_TIER_C_ENDPOINTS(RECORDS) summarizes completed
%   endpoint validation records first across macroreplications within each
%   structural instance and then equally across the five instances.

protocol = bbobNoisyTierCProtocol();
records = localValidateInput(reportingRecords);
endpointRows = records.ValidationRole == "endpoint" & ...
    records.CheckpointFraction == 1.00;
endpoints = records(endpointRows, :);
localValidateEndpoints(endpoints, protocol);

instanceSummary = localInstanceSummary(endpoints, protocol);
fdSummary = localFunctionDimensionSummary(instanceSummary, protocol);
metadata = localMetadata(records, endpoints, instanceSummary, ...
    fdSummary, protocol);
end

function records = localValidateInput(records)
requiredVariables = [ ...
    "ValidationRole", "CheckpointFraction", "FunctionId", ...
    "Dimension", "InstanceId", "MacroreplicationIndex", ...
    "SolverName", "Status", "ConsumedValidationReplications", ...
    "ValidatedMean", "ValidatedVariance", ...
    "ValidatedStandardError", "ValidatedHalfWidth", "FOpt", ...
    "DeltaVal"];
if ~istable(records) || ~all(ismember(requiredVariables, ...
        string(records.Properties.VariableNames)))
    error('SBSO:BBOBNoisyTierC:InvalidEndpointReportingRecords', ...
        'reportingRecords is missing required endpoint variables.');
end
end

function localValidateEndpoints(endpoints, protocol)
if isempty(endpoints)
    error('SBSO:BBOBNoisyTierC:IncompleteEndpointEvidence', ...
        'No endpoint validation records are available.');
end
finiteVariables = { ...
    'ConsumedValidationReplications', 'ValidatedMean', ...
    'ValidatedVariance', 'ValidatedStandardError', ...
    'ValidatedHalfWidth', 'FOpt', 'DeltaVal'};
finiteEvidence = endpoints{:, finiteVariables};
if any(endpoints.Status ~= "completed") || ...
        any(~isfinite(finiteEvidence(:)))
    error('SBSO:BBOBNoisyTierC:IncompleteEndpointEvidence', ...
        'Every endpoint must contain completed finite validation evidence.');
end

solverNames = protocol.Design.Solvers.SolverName;
if any(~ismember(endpoints.FunctionId, ...
        protocol.Design.FunctionIds)) || ...
        any(~ismember(endpoints.Dimension, ...
            protocol.Design.Dimensions)) || ...
        any(~ismember(endpoints.InstanceId, ...
            protocol.Design.InstanceIds)) || ...
        any(~ismember(endpoints.SolverName, solverNames))
    error('SBSO:BBOBNoisyTierC:EndpointDesignMismatch', ...
        'Endpoint records contain values outside the frozen design.');
end
end

function summary = localInstanceSummary(endpoints, protocol)
solverNames = protocol.Design.Solvers.SolverName;
endpoints.SolverOrder = localSolverOrder( ...
    endpoints.SolverName, solverNames);
endpoints = sortrows(endpoints, { ...
    'FunctionId', 'Dimension', 'InstanceId', ...
    'SolverOrder', 'MacroreplicationIndex'});
keyVariables = { ...
    'FunctionId', 'Dimension', 'InstanceId', ...
    'SolverName', 'SolverOrder'};
keys = unique(endpoints(:, keyVariables), 'rows', 'stable');
rowCount = height(keys);

FunctionId = keys.FunctionId;
Dimension = keys.Dimension;
InstanceId = keys.InstanceId;
SolverName = keys.SolverName;
N = zeros(rowCount, 1);
MeanDeltaVal = zeros(rowCount, 1);
MedianDeltaVal = zeros(rowCount, 1);
SDDeltaVal = zeros(rowCount, 1);
IQRDeltaVal = zeros(rowCount, 1);
MeanValidatedMean = zeros(rowCount, 1);
MeanValidationSE = zeros(rowCount, 1);
MeanValidationHalfWidth = zeros(rowCount, 1);

expectedMacroreplications = ...
    (1:protocol.Design.MacroreplicationsPerInstance).';
for rowIndex = 1:rowCount
    selected = endpoints.FunctionId == FunctionId(rowIndex) & ...
        endpoints.Dimension == Dimension(rowIndex) & ...
        endpoints.InstanceId == InstanceId(rowIndex) & ...
        endpoints.SolverName == SolverName(rowIndex);
    cellRecords = endpoints(selected, :);
    if ~isequal(cellRecords.MacroreplicationIndex, ...
            expectedMacroreplications)
        error('SBSO:BBOBNoisyTierC:EndpointMacroreplicationMismatch', ...
            ['Each endpoint instance cell must contain exactly ', ...
             'macroreplications 1:3.']);
    end
    deltaValues = cellRecords.DeltaVal;
    N(rowIndex) = numel(deltaValues);
    MeanDeltaVal(rowIndex) = mean(deltaValues);
    MedianDeltaVal(rowIndex) = median(deltaValues);
    SDDeltaVal(rowIndex) = std(deltaValues, 0);
    IQRDeltaVal(rowIndex) = iqr(deltaValues);
    MeanValidatedMean(rowIndex) = mean(cellRecords.ValidatedMean);
    MeanValidationSE(rowIndex) = ...
        mean(cellRecords.ValidatedStandardError);
    MeanValidationHalfWidth(rowIndex) = ...
        mean(cellRecords.ValidatedHalfWidth);
end

summary = table( ...
    FunctionId, Dimension, InstanceId, SolverName, N, ...
    MeanDeltaVal, MedianDeltaVal, SDDeltaVal, IQRDeltaVal, ...
    MeanValidatedMean, MeanValidationSE, MeanValidationHalfWidth);
end

function summary = localFunctionDimensionSummary(instanceSummary, protocol)
solverNames = protocol.Design.Solvers.SolverName;
working = instanceSummary;
working.SolverOrder = localSolverOrder(working.SolverName, solverNames);
working = sortrows(working, ...
    {'FunctionId', 'Dimension', 'SolverOrder', 'InstanceId'});
keys = unique(working(:, { ...
    'FunctionId', 'Dimension', 'SolverName', 'SolverOrder'}), ...
    'rows', 'stable');
rowCount = height(keys);

FunctionId = keys.FunctionId;
Dimension = keys.Dimension;
SolverName = keys.SolverName;
InstanceCount = zeros(rowCount, 1);
MeanInstanceDeltaVal = zeros(rowCount, 1);
MedianInstanceDeltaVal = zeros(rowCount, 1);
MinInstanceDeltaVal = zeros(rowCount, 1);
MaxInstanceDeltaVal = zeros(rowCount, 1);
expectedInstances = protocol.Design.InstanceIds(:);

for rowIndex = 1:rowCount
    selected = working.FunctionId == FunctionId(rowIndex) & ...
        working.Dimension == Dimension(rowIndex) & ...
        working.SolverName == SolverName(rowIndex);
    cellInstances = working(selected, :);
    if ~isequal(cellInstances.InstanceId, expectedInstances)
        error('SBSO:BBOBNoisyTierC:EndpointInstanceMismatch', ...
            ['Each function-dimension-solver cell must contain ', ...
             'exactly instances 1:5.']);
    end
    values = cellInstances.MeanDeltaVal;
    InstanceCount(rowIndex) = numel(values);
    MeanInstanceDeltaVal(rowIndex) = mean(values);
    MedianInstanceDeltaVal(rowIndex) = median(values);
    MinInstanceDeltaVal(rowIndex) = min(values);
    MaxInstanceDeltaVal(rowIndex) = max(values);
end

summary = table( ...
    FunctionId, Dimension, SolverName, InstanceCount, ...
    MeanInstanceDeltaVal, MedianInstanceDeltaVal, ...
    MinInstanceDeltaVal, MaxInstanceDeltaVal);
end

function order = localSolverOrder(solverName, solverNames)
[isKnown, order] = ismember(solverName, solverNames);
if any(~isKnown)
    error('SBSO:BBOBNoisyTierC:EndpointDesignMismatch', ...
        'Endpoint records contain an unknown solver.');
end
end

function metadata = localMetadata(records, endpoints, ...
        instanceSummary, fdSummary, protocol)
metadata = struct();
metadata.SchemaVersion = "1";
metadata.ProtocolId = protocol.ProtocolId;
metadata.InputRecordCount = height(records);
metadata.EndpointRecordCount = height(endpoints);
metadata.InstanceSummaryRowCount = height(instanceSummary);
metadata.FunctionDimensionSummaryRowCount = height(fdSummary);
metadata.MacroreplicationsPerInstance = ...
    protocol.Design.MacroreplicationsPerInstance;
metadata.InstancesPerFunctionDimensionSolver = ...
    numel(protocol.Design.InstanceIds);
metadata.SolverOrder = protocol.Design.Solvers.SolverName;
metadata.ProgressRecordsExcluded = true;
metadata.PoolingPerformed = false;
metadata.CrossSolverPairingPerformed = false;
metadata.HypothesisTestsPerformed = false;
metadata.SolverRankingPerformed = false;
metadata.WinnerCountsPerformed = false;
metadata.ABSSpecificAnalysisPerformed = false;
end
