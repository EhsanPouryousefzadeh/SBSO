classdef ArchiveRecord
    %ARCHIVERECORD Pooled archive record for one distinct decision point.
    %
    %   ArchiveRecord stores all compatible evaluation batches associated
    %   with one deterministic decision key. It maintains pooled objective
    %   and constraint estimates using batch-level sufficient statistics.
    %
    %   Design rule:
    %   - EvaluationResult represents one evaluation batch.
    %   - EvaluationBatch wraps one EvaluationResult for archive storage.
    %   - ArchiveRecord pools compatible EvaluationBatch objects for one
    %     distinct decision point.
    %   - Incompatible batches must not be pooled. They should be rejected
    %     here and handled by EvaluationArchive.
    %
    %   This class does not generate candidates, does not call simulators,
    %   and does not implement optimisation logic.

    properties (SetAccess = private)
        X
        XKey string = ""
        CompatibilityKey string = ""

        Batches cell = {}
        NumBatches double = 0
        TotalReplications double = 0

        PooledObjectiveResult
        PooledConstraintResult
        FeasibilityResult

        CreatedAt string = ""
        UpdatedAt string = ""
        Metadata struct = struct()
    end

    methods
        function obj = ArchiveRecord(batch, varargin)
            %ARCHIVERECORD Construct an archive record from one batch.
            %
            %   record = sbso.archive.ArchiveRecord(batch)
            %
            %   batch may be either:
            %       - sbso.archive.EvaluationBatch
            %       - sbso.core.EvaluationResult
            %
            %   Optional name-value:
            %       'Metadata' : struct

            if nargin < 1
                error('SBSO:ArchiveRecord:MissingBatch', ...
                    'ArchiveRecord requires an initial EvaluationBatch or EvaluationResult.');
            end

            metadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:ArchiveRecord:InvalidNameValuePairs', ...
                        'Optional arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    name = obj.validateOptionName(varargin{k});
                    value = varargin{k + 1};

                    switch lower(name)
                        case 'metadata'
                            metadata = obj.validateMetadata(value);
                        otherwise
                            error('SBSO:ArchiveRecord:UnknownOption', ...
                                'Unknown ArchiveRecord option: %s.', name);
                    end
                end
            end

            batch = obj.asEvaluationBatch(batch);

            obj.X = batch.X;
            obj.XKey = string(batch.XKey);
            obj.CompatibilityKey = string(batch.CompatibilityKey);
            obj.Metadata = metadata;

            timestamp = obj.currentTimestamp();
            obj.CreatedAt = timestamp;
            obj.UpdatedAt = timestamp;

            obj = obj.addBatch(batch);
        end

        function obj = addBatch(obj, batch)
            %ADDBATCH Add and pool a compatible evaluation batch.
            %
            %   record = record.addBatch(batch)
            %
            %   The new batch must have the same XKey and CompatibilityKey
            %   as the record. Otherwise, pooling is rejected.

            batch = obj.asEvaluationBatch(batch);

            if obj.NumBatches > 0
                obj.validateCompatibleBatch(batch);
            end

            obj.Batches{end + 1} = batch;
            obj.NumBatches = numel(obj.Batches);
            obj.TotalReplications = obj.TotalReplications + batch.NumReplications;

            if obj.NumBatches == 1
                obj.PooledObjectiveResult = batch.ObjectiveResult;
                obj.PooledConstraintResult = batch.ConstraintResult;
                obj.FeasibilityResult = batch.FeasibilityResult;
            else
                obj.PooledObjectiveResult = obj.poolEstimationResults( ...
                    obj.PooledObjectiveResult, ...
                    batch.ObjectiveResult);

                obj.PooledConstraintResult = obj.poolOptionalEstimationResults( ...
                    obj.PooledConstraintResult, ...
                    batch.ConstraintResult);

                obj.FeasibilityResult = obj.recomputeFeasibilityResult(batch);
            end

            obj.UpdatedAt = obj.currentTimestamp();
        end

        function tf = canPool(obj, batch)
            %CANPOOL Return true if a batch can be pooled with this record.

            try
                batch = obj.asEvaluationBatch(batch);
                obj.validateCompatibleBatch(batch);
                tf = true;
            catch
                tf = false;
            end
        end

        function value = objectiveEstimate(obj)
            %OBJECTIVEESTIMATE Return pooled objective estimate.

            if isempty(obj.PooledObjectiveResult)
                value = [];
                return;
            end

            value = obj.PooledObjectiveResult.Estimate;
        end

        function value = objectiveHalfWidth(obj)
            %OBJECTIVEHALFWIDTH Return pooled objective half-width.

            if isempty(obj.PooledObjectiveResult)
                value = [];
                return;
            end

            value = obj.PooledObjectiveResult.HalfWidth;
        end

        function value = constraintEstimates(obj)
            %CONSTRAINTESTIMATES Return pooled constraint estimates.

            if isempty(obj.PooledConstraintResult)
                value = [];
                return;
            end

            value = obj.PooledConstraintResult.Estimate;
        end

        function value = constraintHalfWidths(obj)
            %CONSTRAINTHALFWIDTHS Return pooled constraint half-widths.

            if isempty(obj.PooledConstraintResult)
                value = [];
                return;
            end

            value = obj.PooledConstraintResult.HalfWidth;
        end

        function tf = isFeasible(obj)
            %ISFEASIBLE Return pooled feasibility status.
            %
            %   If the record has no stochastic constraints and no explicit
            %   feasibility result, it is treated as feasible.

            if isempty(obj.FeasibilityResult)
                tf = true;
                return;
            end

            tf = obj.FeasibilityResult.IsFeasible;
        end

        function value = maxViolation(obj)
            %MAXVIOLATION Return maximum pooled constraint violation.

            if isempty(obj.FeasibilityResult)
                value = 0;
                return;
            end

            value = obj.FeasibilityResult.maxViolation();
        end

        function batch = latestBatch(obj)
            %LATESTBATCH Return the most recently added batch.

            if obj.NumBatches == 0
                error('SBSO:ArchiveRecord:EmptyRecord', ...
                    'ArchiveRecord contains no batches.');
            end

            batch = obj.Batches{end};
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert archive record to a plain MATLAB struct.

            s = struct();
            s.x = obj.X;
            s.xKey = obj.XKey;
            s.compatibilityKey = obj.CompatibilityKey;
            s.numBatches = obj.NumBatches;
            s.totalReplications = obj.TotalReplications;

            s.objectiveEstimate = obj.objectiveEstimate();
            s.objectiveHalfWidth = obj.objectiveHalfWidth();
            s.constraintEstimates = obj.constraintEstimates();
            s.constraintHalfWidths = obj.constraintHalfWidths();

            s.isFeasible = obj.isFeasible();
            s.maxViolation = obj.maxViolation();

            s.createdAt = obj.CreatedAt;
            s.updatedAt = obj.UpdatedAt;
            s.metadata = obj.Metadata;

            s.pooledObjectiveResult = obj.resultToStruct(obj.PooledObjectiveResult);
            s.pooledConstraintResult = obj.resultToStruct(obj.PooledConstraintResult);
            s.feasibilityResult = obj.resultToStruct(obj.FeasibilityResult);

            batchStructs = cell(1, obj.NumBatches);
            for k = 1:obj.NumBatches
                batchStructs{k} = obj.Batches{k}.toStruct();
            end
            s.batches = batchStructs;
        end

        function T = toTable(obj)
            %TOTABLE Return a one-row table summary of the archive record.

            T = table( ...
                string(obj.XKey), ...
                string(obj.xToText(obj.X)), ...
                obj.NumBatches, ...
                obj.TotalReplications, ...
                obj.toScalarOrNaN(obj.objectiveEstimate()), ...
                obj.toScalarOrNaN(obj.objectiveHalfWidth()), ...
                logical(obj.isFeasible()), ...
                obj.maxViolation(), ...
                string(obj.CompatibilityKey), ...
                string(obj.CreatedAt), ...
                string(obj.UpdatedAt), ...
                'VariableNames', { ...
                    'XKey', ...
                    'X', ...
                    'NumBatches', ...
                    'TotalReplications', ...
                    'ObjectiveEstimate', ...
                    'ObjectiveHalfWidth', ...
                    'IsFeasible', ...
                    'MaxViolation', ...
                    'CompatibilityKey', ...
                    'CreatedAt', ...
                    'UpdatedAt'});
        end

        function T = batchesTable(obj)
            %BATCHESTABLE Return a table of all stored batches.

            if obj.NumBatches == 0
                T = table();
                return;
            end

            T = obj.Batches{1}.toTable();

            for k = 2:obj.NumBatches
                T = [T; obj.Batches{k}.toTable()]; %#ok<AGROW>
            end
        end
    end

    methods (Access = private)
        function batch = asEvaluationBatch(~, value)
            if isa(value, 'sbso.archive.EvaluationBatch')
                batch = value;
                return;
            end

            if isa(value, 'sbso.core.EvaluationResult')
                batch = sbso.archive.EvaluationBatch(value);
                return;
            end

            error('SBSO:ArchiveRecord:InvalidBatch', ...
                ['Batch must be an sbso.archive.EvaluationBatch or ', ...
                 'an sbso.core.EvaluationResult.']);
        end

        function validateCompatibleBatch(obj, batch)
            if string(batch.XKey) ~= string(obj.XKey)
                error('SBSO:ArchiveRecord:XKeyMismatch', ...
                    'Cannot add a batch with a different XKey to this archive record.');
            end

            if string(batch.CompatibilityKey) ~= string(obj.CompatibilityKey)
                error('SBSO:ArchiveRecord:CompatibilityMismatch', ...
                    ['Cannot pool this batch because its compatibility key differs ', ...
                     'from the archive record compatibility key.']);
            end

            obj.validateNonoverlappingStochasticEvidence(batch);
        end

        function validateNonoverlappingStochasticEvidence(obj, batch)
            newKeys = obj.stochasticEvidenceKeys(batch);
            if isempty(newKeys)
                return;
            end

            for k = 1:obj.NumBatches
                existingKeys = obj.stochasticEvidenceKeys(obj.Batches{k});
                if isempty(existingKeys)
                    continue;
                end

                if any(ismember(newKeys, existingKeys))
                    error('SBSO:ArchiveRecord:StochasticEvidenceOverlap', ...
                        ['Cannot pool a batch whose recorded replication ', ...
                         'contexts overlap stochastic evidence already ', ...
                         'stored in this archive record.']);
                end
            end
        end

        function keys = stochasticEvidenceKeys(obj, batch)
            keys = strings(1, 0);
            rngMetadata = batch.RNGMetadata;

            if ~isstruct(rngMetadata) || ...
                    ~isfield(rngMetadata, 'contexts') || ...
                    isempty(rngMetadata.contexts)
                return;
            end

            rawContexts = rngMetadata.contexts;
            if isstruct(rawContexts)
                contexts = num2cell(rawContexts);
            elseif iscell(rawContexts)
                contexts = rawContexts;
            else
                error('SBSO:ArchiveRecord:InvalidStochasticEvidenceMetadata', ...
                    'RNGMetadata.contexts must be a struct array or cell array.');
            end

            if numel(contexts) ~= batch.NumReplications
                error('SBSO:ArchiveRecord:InvalidStochasticEvidenceMetadata', ...
                    ['RNGMetadata.contexts must contain one recorded context ', ...
                     'per batch replication.']);
            end

            keys = strings(1, numel(contexts));
            for k = 1:numel(contexts)
                context = contexts{k};
                if ~(isstruct(context) && isscalar(context))
                    error( ...
                        'SBSO:ArchiveRecord:InvalidStochasticEvidenceMetadata', ...
                        'Each recorded replication context must be a scalar struct.');
                end

                seedMode = obj.contextSeedMode(context, rngMetadata);
                evaluationId = obj.requiredContextField( ...
                    context, 'evaluationId');
                if seedMode == "scenario"
                    evaluationId = [];
                end

                replicationContext = sbso.rng.ReplicationContext( ...
                    'EvaluationId', evaluationId, ...
                    'ReplicationIndex', obj.requiredContextField( ...
                        context, 'replicationIndex'), ...
                    'ScenarioKey', obj.requiredContextField( ...
                        context, 'scenarioKey'), ...
                    'Seed', obj.requiredContextField(context, 'seed'), ...
                    'RNGProtocolId', obj.requiredContextField( ...
                        context, 'rngProtocolId'));

                keys(k) = "mode=" + seedMode + "|" + ...
                    string(replicationContext.key());
            end
        end

        function seedMode = contextSeedMode(~, context, rngMetadata)
            seedMode = "";

            if isfield(context, 'metadata') && ...
                    isstruct(context.metadata) && ...
                    isfield(context.metadata, 'seedMode')
                seedMode = string(context.metadata.seedMode);
            elseif isfield(rngMetadata, 'seedMode')
                seedMode = string(rngMetadata.seedMode);
            elseif isfield(rngMetadata, 'rngManager') && ...
                    isstruct(rngMetadata.rngManager) && ...
                    isfield(rngMetadata.rngManager, 'seedMode')
                seedMode = string(rngMetadata.rngManager.seedMode);
            end

            if ~(isstring(seedMode) && isscalar(seedMode))
                error('SBSO:ArchiveRecord:InvalidStochasticEvidenceMetadata', ...
                    'Each recorded context must identify one RNG seed mode.');
            end

            seedMode = lower(strtrim(seedMode));
            if ~any(seedMode == ["evaluation", "scenario"])
                error('SBSO:ArchiveRecord:InvalidStochasticEvidenceMetadata', ...
                    'Recorded RNG seed mode must be "evaluation" or "scenario".');
            end
        end

        function value = requiredContextField(~, context, fieldName)
            if ~isfield(context, fieldName) || isempty(context.(fieldName))
                error('SBSO:ArchiveRecord:InvalidStochasticEvidenceMetadata', ...
                    'Recorded replication context is missing %s.', fieldName);
            end
            value = context.(fieldName);
        end

        function pooled = poolOptionalEstimationResults(obj, oldResult, newResult)
            if isempty(oldResult) && isempty(newResult)
                pooled = [];
                return;
            end

            if isempty(oldResult) || isempty(newResult)
                error('SBSO:ArchiveRecord:ConstraintResultMismatch', ...
                    'Cannot pool batches when only one has a constraint result.');
            end

            pooled = obj.poolEstimationResults(oldResult, newResult);
        end

        function pooled = poolEstimationResults(obj, oldResult, newResult)
            obj.validateEstimationResult(oldResult, 'oldResult');
            obj.validateEstimationResult(newResult, 'newResult');

            nA = oldResult.NumReplications;
            nB = newResult.NumReplications;
            n = nA + nB;

            muA = obj.rowVector(oldResult.Estimate, 'old estimate');
            muB = obj.rowVector(newResult.Estimate, 'new estimate');

            if numel(muA) ~= numel(muB)
                error('SBSO:ArchiveRecord:EstimateDimensionMismatch', ...
                    'Cannot pool estimation results with different estimate dimensions.');
            end

            varA = obj.rowVector(oldResult.Variance, 'old variance');
            varB = obj.rowVector(newResult.Variance, 'new variance');

            if numel(varA) ~= numel(muA) || numel(varB) ~= numel(muA)
                error('SBSO:ArchiveRecord:VarianceDimensionMismatch', ...
                    'Variance vectors must match estimate dimensions.');
            end

            pooledMean = (nA .* muA + nB .* muB) ./ n;

            pooledVariance = obj.poolSampleVariance(muA, varA, nA, muB, varB, nB);
            pooledStandardError = sqrt(pooledVariance ./ n);

            confidenceLevel = obj.resolveConfidenceLevel(oldResult, newResult);
            pooledHalfWidth = obj.computeHalfWidth( ...
                pooledVariance, n, confidenceLevel);

            sufficientStatistics = struct();
            sufficientStatistics.numReplications = n;
            sufficientStatistics.sum = pooledMean .* n;
            sufficientStatistics.variance = pooledVariance;
            sufficientStatistics.source = "ArchiveRecord pooled compatible batches";

            metadata = struct();
            metadata.estimator = "pooled sample mean";
            metadata.poolingRule = "two-sample pooled variance update";
            metadata.oldNumReplications = nA;
            metadata.newNumReplications = nB;

            pooled = sbso.estimation.EstimationResult( ...
                'Estimate', pooledMean, ...
                'Variance', pooledVariance, ...
                'StandardError', pooledStandardError, ...
                'HalfWidth', pooledHalfWidth, ...
                'NumReplications', n, ...
                'ConfidenceLevel', confidenceLevel, ...
                'SufficientStatistics', sufficientStatistics, ...
                'EstimatorMetadata', metadata);
        end

        function pooledVariance = poolSampleVariance(~, muA, varA, nA, muB, varB, nB)
            n = nA + nB;

            if n <= 1
                pooledVariance = NaN(size(muA));
                return;
            end

            ssA = zeros(size(varA));
            ssB = zeros(size(varB));

            if nA > 1
                ssA = (nA - 1) .* varA;
            end

            if nB > 1
                ssB = (nB - 1) .* varB;
            end

            between = (nA .* nB ./ n) .* (muA - muB).^2;
            pooledVariance = (ssA + ssB + between) ./ (n - 1);

            pooledVariance(pooledVariance < 0 & pooledVariance > -eps) = 0;
        end

        function confidenceLevel = resolveConfidenceLevel(~, oldResult, newResult)
            confidenceLevel = oldResult.ConfidenceLevel;

            if abs(oldResult.ConfidenceLevel - newResult.ConfidenceLevel) > eps
                error('SBSO:ArchiveRecord:ConfidenceLevelMismatch', ...
                    'Cannot pool estimation results with different confidence levels.');
            end
        end

        function halfWidth = computeHalfWidth(obj, varianceValue, n, confidenceLevel)
            if n <= 1
                halfWidth = NaN(size(varianceValue));
                return;
            end

            alpha = 1 - confidenceLevel;
            probability = 1 - alpha / 2;
            degreesOfFreedom = n - 1;

            tValue = obj.studentTQuantile(probability, degreesOfFreedom);
            halfWidth = tValue .* sqrt(varianceValue ./ n);
        end

        function tValue = studentTQuantile(~, probability, degreesOfFreedom)
            if exist('tinv', 'file') == 2
                tValue = tinv(probability, degreesOfFreedom);
            else
                % If Statistics and Machine Learning Toolbox is unavailable,
                % use a normal-quantile approximation. For finite degrees of
                % freedom this can understate the Student-t half-width; the
                % discrepancy decreases as the degrees of freedom increase.
                tValue = sqrt(2) .* erfinv(2 .* probability - 1);
            end
        end

        function feasibilityResult = recomputeFeasibilityResult(obj, prototypeBatch)
            if isempty(obj.PooledConstraintResult)
                feasibilityResult = [];
                return;
            end

            prototype = prototypeBatch.FeasibilityResult;

            if isempty(prototype)
                feasibilityResult = [];
                return;
            end

            estimates = obj.rowVector(obj.PooledConstraintResult.Estimate, ...
                'pooled constraint estimate');
            halfWidth = obj.rowVector(obj.PooledConstraintResult.HalfWidth, ...
                'pooled constraint half-width');

            oldEstimates = obj.rowVector(prototype.ConstraintEstimates, ...
                'prototype constraint estimate');
            oldMargins = obj.rowVector(prototype.ConstraintMargins, ...
                'prototype constraint margin');

            if numel(estimates) ~= numel(oldEstimates)
                error('SBSO:ArchiveRecord:FeasibilityDimensionMismatch', ...
                    'Pooled constraint dimension differs from prototype feasibility dimension.');
            end

            rule = string(prototype.FeasibilityRule);

            if strcmpi(rule, "uncertainty-aware")
                oldHalfWidth = obj.rowVector(prototypeBatch.ConstraintResult.HalfWidth, ...
                    'prototype constraint half-width');
                tolerance = oldEstimates + oldHalfWidth + oldMargins;
                adjustedEstimate = estimates + halfWidth;
            else
                tolerance = oldEstimates + oldMargins;
                adjustedEstimate = estimates;
            end

            margins = tolerance - adjustedEstimate;
            violations = max(0, -margins);
            isFeasible = all(violations <= 0);

            feasibilityResult = sbso.constraints.FeasibilityResult( ...
                'IsFeasible', isFeasible, ...
                'ConstraintEstimates', estimates, ...
                'ConstraintMargins', margins, ...
                'ViolationAmounts', violations, ...
                'FeasibilityRule', rule, ...
                'ConstraintNames', prototype.ConstraintNames, ...
                'Diagnostics', struct( ...
                    'source', "ArchiveRecord pooled feasibility recomputation", ...
                    'compatibilityKey', obj.CompatibilityKey));
        end

        function validateEstimationResult(~, value, name)
            if ~isa(value, 'sbso.estimation.EstimationResult')
                error('SBSO:ArchiveRecord:InvalidEstimationResult', ...
                    '%s must be an sbso.estimation.EstimationResult.', name);
            end
        end

        function v = rowVector(~, value, name)
            if isempty(value)
                v = [];
                return;
            end

            if ~(isnumeric(value) && isvector(value))
                error('SBSO:ArchiveRecord:InvalidNumericVector', ...
                    '%s must be a numeric vector.', name);
            end

            if any(~isfinite(value(:)) & ~isnan(value(:)))
                error('SBSO:ArchiveRecord:NonFiniteNumericVector', ...
                    '%s must contain finite values or NaN.', name);
            end

            v = double(value(:).');
        end

        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:ArchiveRecord:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:ArchiveRecord:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function metadata = validateMetadata(~, value)
            if ~isstruct(value)
                error('SBSO:ArchiveRecord:InvalidMetadata', ...
                    'Metadata must be a struct.');
            end

            metadata = value;
        end

        function s = resultToStruct(~, value)
            if isempty(value)
                s = [];
            elseif ismethod(value, 'toStruct')
                s = value.toStruct();
            else
                s = value;
            end
        end

        function text = xToText(~, x)
            if isempty(x)
                text = "";
                return;
            end

            if isnumeric(x)
                parts = arrayfun(@(v) sprintf('%.17g', v), ...
                    x(:).', 'UniformOutput', false);
                text = "[" + string(strjoin(parts, " ")) + "]";
            elseif isstring(x)
                text = strjoin(x(:).', " ");
            elseif ischar(x)
                text = string(x);
            else
                text = "<unsupported decision representation>";
            end
        end

        function value = toScalarOrNaN(~, x)
            if isempty(x)
                value = NaN;
            elseif isnumeric(x) && isscalar(x)
                value = double(x);
            else
                value = NaN;
            end
        end

        function timestamp = currentTimestamp(~)
            timestamp = string(datetime( ...
                'now', ...
                'TimeZone', 'local', ...
                'Format', "yyyy-MM-dd'T'HH:mm:ss.SSS"));
        end
    end
end
