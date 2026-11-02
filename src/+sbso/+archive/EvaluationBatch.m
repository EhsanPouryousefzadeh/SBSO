classdef EvaluationBatch
    %EVALUATIONBATCH Archive-side wrapper for one evaluation result.
    %
    %   EvaluationBatch represents one simulation-evaluation batch produced
    %   by sbso.core.EvaluationOracle. It wraps one
    %   sbso.core.EvaluationResult and extracts the metadata required by the
    %   archive layer.
    %
    %   Design contract:
    %   - EvaluationResult is one oracle evaluation batch.
    %   - EvaluationBatch is the archive-compatible wrapper around that batch.
    %   - EvaluationBatch does not pool batches.
    %   - ArchiveRecord is responsible for pooling compatible batches.
    %   - EvaluationArchive is responsible for managing records.
    %
    %   Compatibility is conservative. Two batches are compatible only if
    %   they have exactly equal decisions, matching decision and compatibility
    %   keys, and matching mandatory evidence metadata. Mandatory metadata
    %   includes estimator, mapping, simulator, RNG regime, feasibility rule,
    %   effective thresholds, and constraint names in their recorded order.

    properties (SetAccess = private)
        EvaluationResult
        BatchId string
        EvaluationId
        X
        XKey string

        NumReplications

        ObjectiveResult
        ConstraintResult
        FeasibilityResult

        ObjectiveEstimate
        ObjectiveHalfWidth
        ConstraintEstimates
        ConstraintHalfWidth

        IsFeasible logical
        MaxViolation

        RNGMetadata struct
        BatchMetadata struct

        CompatibilityMetadata struct
        CompatibilityKey string

        Timestamp string
    end

    properties (Access = private)
        MandatoryCompatibilityMetadata struct
    end

    methods
        function obj = EvaluationBatch(varargin)
            %EVALUATIONBATCH Construct an archive evaluation batch.
            %
            %   batch = sbso.archive.EvaluationBatch(evaluationResult)
            %
            %   batch = sbso.archive.EvaluationBatch( ...
            %       'EvaluationResult', evaluationResult)
            %
            %   Optional name-value arguments:
            %       'CompatibilityMetadata'  struct used to build the
            %                                compatibility key
            %       'CompatibilityKey'       explicit compatibility key
            %
            %   Caller-supplied keys and metadata can restrict pooling but
            %   cannot override mandatory evidence compatibility checks.
            %   Compatibility metadata must also match exactly; key text alone
            %   does not establish compatibility. Recorded feasibility thresholds
            %   are required when pooling constrained batches.

            [evaluationResult, compatibilityMetadata, compatibilityKey] = ...
                obj.parseConstructorInputs(varargin{:});

            obj.EvaluationResult = evaluationResult;

            obj.BatchId = obj.extractBatchId(evaluationResult);
            obj.EvaluationId = obj.extractEvaluationId(evaluationResult);
            obj.X = obj.extractX(evaluationResult);
            obj.XKey = obj.extractXKey(evaluationResult);

            obj.NumReplications = obj.extractNumReplications(evaluationResult);

            obj.ObjectiveResult = obj.extractObjectProperty( ...
                evaluationResult, 'ObjectiveResult', []);
            obj.ConstraintResult = obj.extractObjectProperty( ...
                evaluationResult, 'ConstraintResult', []);
            obj.FeasibilityResult = obj.extractObjectProperty( ...
                evaluationResult, 'FeasibilityResult', []);

            obj.ObjectiveEstimate = obj.extractObjectiveEstimate(evaluationResult);
            obj.ObjectiveHalfWidth = obj.extractEstimationSummaryProperty( ...
                obj.ObjectiveResult, 'HalfWidth', []);

            obj.ConstraintEstimates = obj.extractConstraintEstimates(evaluationResult);
            obj.ConstraintHalfWidth = obj.extractEstimationSummaryProperty( ...
                obj.ConstraintResult, 'HalfWidth', []);

            obj.IsFeasible = obj.extractIsFeasible(evaluationResult);
            obj.MaxViolation = obj.extractMaxViolation(evaluationResult);

            obj.RNGMetadata = obj.extractStructProperty( ...
                evaluationResult, 'RNGMetadata', struct());
            obj.BatchMetadata = obj.extractStructProperty( ...
                evaluationResult, 'BatchMetadata', struct());

            obj.MandatoryCompatibilityMetadata = obj.buildDefaultCompatibilityMetadata();
            if isempty(fieldnames(compatibilityMetadata))
                compatibilityMetadata = obj.MandatoryCompatibilityMetadata;
            end

            obj.CompatibilityMetadata = compatibilityMetadata;

            if strlength(compatibilityKey) == 0
                compatibilityKey = obj.metadataToKey(compatibilityMetadata);
            end

            obj.CompatibilityKey = compatibilityKey;
            obj.Timestamp = obj.extractTimestamp(evaluationResult);
        end

        function tf = hasConstraints(obj)
            %HASCONSTRAINTS Return true if the batch contains constraints.

            tf = ~isempty(obj.ConstraintEstimates);
        end

        function tf = hasFeasibility(obj)
            %HASFEASIBILITY Return true if the batch has feasibility output.

            tf = ~isempty(obj.FeasibilityResult);
        end

        function n = numConstraints(obj)
            %NUMCONSTRAINTS Return number of stored constraint estimates.

            n = numel(obj.ConstraintEstimates);
        end

        function value = objectiveEstimate(obj)
            %OBJECTIVEESTIMATE Return the batch objective estimate.

            value = obj.ObjectiveEstimate;
        end

        function value = constraintEstimates(obj)
            %CONSTRAINTESTIMATES Return the batch constraint estimates.

            value = obj.ConstraintEstimates;
        end

        function tf = isFeasible(obj)
            %ISFEASIBLE Return the batch feasibility flag.

            tf = obj.IsFeasible;
        end

        function value = maxViolation(obj)
            %MAXVIOLATION Return the maximum feasibility violation.

            value = obj.MaxViolation;
        end

        function tf = isCompatibleWith(obj, other)
            %ISCOMPATIBLEWITH Check whether another batch can be pooled.
            %
            %   This method checks decision identity and compatibility
            %   metadata. It does not check replication overlap. ArchiveRecord
            %   should additionally verify that scenario or replication keys
            %   are non-overlapping when pooling is intended to increase the
            %   effective number of independent replications.

            if ~isa(other, 'sbso.archive.EvaluationBatch')
                error('SBSO:EvaluationBatch:InvalidCompatibilityInput', ...
                    'Input must be an sbso.archive.EvaluationBatch object.');
            end

            if ~isfield(obj.MandatoryCompatibilityMetadata, 'feasibilityTolerance') || ...
                    ~isfield(other.MandatoryCompatibilityMetadata, 'feasibilityTolerance') || ...
                    (obj.hasConstraints() && isempty(obj.feasibilityTolerance())) || ...
                    (other.hasConstraints() && isempty(other.feasibilityTolerance()))
                tf = false;
                return;
            end

            tf = strcmp(obj.XKey, other.XKey) && ...
                 isequal(obj.X, other.X) && ...
                 strcmp(obj.CompatibilityKey, other.CompatibilityKey) && ...
                 isequaln(obj.CompatibilityMetadata, other.CompatibilityMetadata) && ...
                 isequaln(obj.MandatoryCompatibilityMetadata, ...
                     other.MandatoryCompatibilityMetadata);
        end

        function tolerance = feasibilityTolerance(obj)
            %FEASIBILITYTOLERANCE Return effective thresholds in constraint order.
            %   Returns an empty vector when thresholds are not recorded.
            %   Constrained batches without recorded thresholds cannot pool.

            tolerance = obj.extractFeasibilityTolerance();
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert the batch to a plain MATLAB struct.

            s = struct();

            s.batchId = obj.BatchId;
            s.evaluationId = obj.EvaluationId;
            s.x = obj.X;
            s.xKey = obj.XKey;

            s.numReplications = obj.NumReplications;

            s.objectiveEstimate = obj.ObjectiveEstimate;
            s.objectiveHalfWidth = obj.ObjectiveHalfWidth;
            s.constraintEstimates = obj.ConstraintEstimates;
            s.constraintHalfWidth = obj.ConstraintHalfWidth;

            s.isFeasible = obj.IsFeasible;
            s.maxViolation = obj.MaxViolation;

            s.rngMetadata = obj.RNGMetadata;
            s.batchMetadata = obj.BatchMetadata;
            s.compatibilityMetadata = obj.CompatibilityMetadata;
            s.compatibilityKey = obj.CompatibilityKey;
            s.timestamp = obj.Timestamp;

            s.objectiveResult = obj.safeToStruct(obj.ObjectiveResult);
            s.constraintResult = obj.safeToStruct(obj.ConstraintResult);
            s.feasibilityResult = obj.safeToStruct(obj.FeasibilityResult);
            s.evaluationResult = obj.safeToStruct(obj.EvaluationResult);
        end

        function T = toTable(obj)
            %TOTABLE Convert the batch summary to a one-row table.

            batchId = obj.BatchId;
            evaluationId = obj.EvaluationId;
            xKey = obj.XKey;
            x = string(mat2str(obj.X, 17));
            numReplications = obj.NumReplications;

            objectiveEstimate = obj.scalarOrNaN(obj.ObjectiveEstimate);
            objectiveHalfWidth = obj.scalarOrNaN(obj.ObjectiveHalfWidth);

            isFeasible = obj.IsFeasible;
            maxViolation = obj.scalarOrNaN(obj.MaxViolation);

            compatibilityKey = obj.CompatibilityKey;
            timestamp = obj.Timestamp;

            T = table( ...
                batchId, ...
                evaluationId, ...
                xKey, ...
                x, ...
                numReplications, ...
                objectiveEstimate, ...
                objectiveHalfWidth, ...
                isFeasible, ...
                maxViolation, ...
                compatibilityKey, ...
                timestamp, ...
                'VariableNames', { ...
                    'BatchId', ...
                    'EvaluationId', ...
                    'XKey', ...
                    'X', ...
                    'NumReplications', ...
                    'ObjectiveEstimate', ...
                    'ObjectiveHalfWidth', ...
                    'IsFeasible', ...
                    'MaxViolation', ...
                    'CompatibilityKey', ...
                    'Timestamp'});
        end
    end

    methods (Access = private)
        function [evaluationResult, compatibilityMetadata, compatibilityKey] = ...
                parseConstructorInputs(obj, varargin)

            evaluationResult = [];
            compatibilityMetadata = struct();
            compatibilityKey = "";

            hasEvaluationResult = false;
            hasCompatibilityMetadata = false;
            hasCompatibilityKey = false;

            if ~isempty(varargin) && isa(varargin{1}, 'sbso.core.EvaluationResult')
                evaluationResult = varargin{1};
                hasEvaluationResult = true;
                varargin(1) = [];
            end

            if mod(numel(varargin), 2) ~= 0
                error('SBSO:EvaluationBatch:InvalidNameValuePairs', ...
                    'Arguments must be provided as name-value pairs.');
            end

            for k = 1:2:numel(varargin)
                optionName = obj.validateOptionName(varargin{k});
                optionValue = varargin{k + 1};

                switch lower(optionName)
                    case 'evaluationresult'
                        if hasEvaluationResult
                            error('SBSO:EvaluationBatch:DuplicateEvaluationResult', ...
                                'EvaluationResult was supplied more than once.');
                        end

                        evaluationResult = obj.validateEvaluationResult(optionValue);
                        hasEvaluationResult = true;

                    case 'compatibilitymetadata'
                        compatibilityMetadata = obj.validateStruct( ...
                            optionValue, 'CompatibilityMetadata');
                        hasCompatibilityMetadata = true;

                    case 'compatibilitykey'
                        compatibilityKey = obj.validateScalarText( ...
                            optionValue, 'CompatibilityKey');
                        hasCompatibilityKey = true;

                    otherwise
                        error('SBSO:EvaluationBatch:UnknownOption', ...
                            'Unknown EvaluationBatch option: %s.', optionName);
                end
            end

            if ~hasEvaluationResult
                error('SBSO:EvaluationBatch:MissingEvaluationResult', ...
                    'EvaluationBatch requires an sbso.core.EvaluationResult object.');
            end

            evaluationResult = obj.validateEvaluationResult(evaluationResult);

            if hasCompatibilityMetadata && hasCompatibilityKey
                % The supplied key is retained alongside the metadata;
                % mandatory evidence checks still apply.
                return;
            end
        end

        function value = validateEvaluationResult(~, value)
            if ~isa(value, 'sbso.core.EvaluationResult')
                error('SBSO:EvaluationBatch:InvalidEvaluationResult', ...
                    'EvaluationResult must be an sbso.core.EvaluationResult object.');
            end
        end

        function name = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:EvaluationBatch:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:EvaluationBatch:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            name = strtrim(value);
        end

        function s = validateStruct(~, value, name)
            if ~isstruct(value)
                error('SBSO:EvaluationBatch:Invalid%s', name, ...
                    '%s must be a struct.', name);
            end

            s = value;
        end

        function text = validateScalarText(~, value, name)
            if ischar(value)
                text = string(value);
            elseif isstring(value) && isscalar(value)
                text = value;
            else
                error('SBSO:EvaluationBatch:Invalid%s', name, ...
                    '%s must be a character vector or scalar string.', name);
            end

            text = strtrim(text);

            if strlength(text) == 0
                error('SBSO:EvaluationBatch:Invalid%s', name, ...
                    '%s must be nonempty.', name);
            end
        end

        function batchId = extractBatchId(obj, evaluationResult)
            value = obj.extractObjectProperty(evaluationResult, 'BatchId', "");

            if isempty(value) || strlength(string(value)) == 0
                evaluationId = obj.extractEvaluationId(evaluationResult);
                if isempty(evaluationId)
                    batchId = "batch";
                else
                    batchId = "eval_" + string(evaluationId);
                end
            else
                batchId = string(value);
            end
        end

        function evaluationId = extractEvaluationId(obj, evaluationResult)
            evaluationId = obj.extractObjectProperty( ...
                evaluationResult, 'EvaluationId', []);

            if isempty(evaluationId)
                return;
            end

            if ~(isnumeric(evaluationId) && isscalar(evaluationId) && ...
                    isfinite(evaluationId) && evaluationId >= 0 && ...
                    floor(evaluationId) == evaluationId)
                error('SBSO:EvaluationBatch:InvalidEvaluationId', ...
                    'EvaluationId must be empty or a nonnegative integer scalar.');
            end

            evaluationId = double(evaluationId);
        end

        function x = extractX(obj, evaluationResult)
            x = obj.extractObjectProperty(evaluationResult, 'X', []);

            if ~(isnumeric(x) && isvector(x) && all(isfinite(x(:))))
                error('SBSO:EvaluationBatch:InvalidX', ...
                    'EvaluationResult.X must be a finite numeric vector.');
            end

            x = double(x(:).');
        end

        function xKey = extractXKey(obj, evaluationResult)
            xKey = obj.extractObjectProperty(evaluationResult, 'XKey', "");

            if isempty(xKey) || strlength(string(xKey)) == 0
                x = obj.extractX(evaluationResult);
                xKey = "x:" + string(mat2str(x, 17));
            else
                xKey = string(xKey);
            end
        end

        function n = extractNumReplications(obj, evaluationResult)
            n = obj.extractObjectProperty(evaluationResult, 'NumReplications', []);

            if ~(isnumeric(n) && isscalar(n) && isfinite(n) && ...
                    n >= 0 && floor(n) == n)
                error('SBSO:EvaluationBatch:InvalidNumReplications', ...
                    'NumReplications must be a nonnegative integer scalar.');
            end

            n = double(n);
        end

        function value = extractObjectiveEstimate(obj, evaluationResult)
            try
                value = evaluationResult.objectiveEstimate();
            catch
                objectiveResult = obj.extractObjectProperty( ...
                    evaluationResult, 'ObjectiveResult', []);
                value = obj.extractEstimationProperty( ...
                    objectiveResult, 'Estimate', []);
            end

            if isempty(value) || ~(isnumeric(value) && all(isfinite(value(:))))
                error('SBSO:EvaluationBatch:InvalidObjectiveEstimate', ...
                    'Objective estimate must be a finite numeric value.');
            end

            value = double(value);
        end

        function value = extractConstraintEstimates(obj, evaluationResult)
            try
                value = evaluationResult.constraintEstimates();
            catch
                constraintResult = obj.extractObjectProperty( ...
                    evaluationResult, 'ConstraintResult', []);
                value = obj.extractEstimationProperty( ...
                    constraintResult, 'Estimate', []);
            end

            if isempty(value)
                value = [];
                return;
            end

            if ~(isnumeric(value) && isvector(value) && all(isfinite(value(:))))
                error('SBSO:EvaluationBatch:InvalidConstraintEstimates', ...
                    'Constraint estimates must be empty or a finite numeric vector.');
            end

            value = double(value(:).');
        end

        function tf = extractIsFeasible(~, evaluationResult)
            tf = evaluationResult.isFeasible();

            if isempty(tf)
                tf = true;
            elseif ~(islogical(tf) && isscalar(tf))
                tf = logical(tf);
                tf = tf(1);
            end
        end

        function value = extractMaxViolation(~, evaluationResult)
            value = evaluationResult.maxViolation();

            if isempty(value)
                value = 0;
            end

            if ~(isnumeric(value) && isscalar(value) && isfinite(value))
                error('SBSO:EvaluationBatch:InvalidMaxViolation', ...
                    'MaxViolation must be a finite numeric scalar.');
            end

            value = double(value);
        end

        function timestamp = extractTimestamp(obj, evaluationResult)
            timestamp = obj.extractObjectProperty(evaluationResult, 'Timestamp', "");

            if isempty(timestamp) || strlength(string(timestamp)) == 0
                timestamp = string(datetime('now', ...
                    'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSS'));
            else
                timestamp = string(timestamp);
            end
        end

        function s = extractStructProperty(obj, source, propertyName, defaultValue)
            value = obj.extractObjectProperty(source, propertyName, defaultValue);

            if isempty(value)
                s = struct();
                return;
            end

            if ~isstruct(value)
                error('SBSO:EvaluationBatch:Invalid%s', propertyName, ...
                    '%s must be a struct.', propertyName);
            end

            s = value;
        end

        function value = extractObjectProperty(~, source, propertyName, defaultValue)
            if isempty(source)
                value = defaultValue;
                return;
            end

            if isobject(source) && isprop(source, propertyName)
                value = source.(propertyName);
            elseif isstruct(source) && isfield(source, propertyName)
                value = source.(propertyName);
            else
                value = defaultValue;
            end
        end

        function value = extractEstimationProperty(obj, estimationResult, propertyName, defaultValue)
            value = obj.extractObjectProperty(estimationResult, propertyName, defaultValue);

            if isempty(value)
                return;
            end

            if ~(isnumeric(value) && all(isfinite(value(:))))
                error('SBSO:EvaluationBatch:InvalidEstimation%s', propertyName, ...
                    'Estimation property %s must be numeric and finite when provided.', ...
                    propertyName);
            end

            value = double(value);
        end

        function value = extractEstimationSummaryProperty( ...
                obj, estimationResult, propertyName, defaultValue)

            value = obj.extractObjectProperty( ...
                estimationResult, propertyName, defaultValue);

            if isempty(value)
                return;
            end

            if ~(isnumeric(value) && all(~isinf(value(:))))
                identifier = [ ...
                    'SBSO:EvaluationBatch:InvalidEstimation' propertyName];
                error(identifier, ...
                    ['Estimation summary property %s must be numeric and ', ...
                     'contain only finite values or NaN when provided.'], ...
                    propertyName);
            end

            value = double(value);
        end

        function metadata = buildDefaultCompatibilityMetadata(obj)
            metadata = struct();

            metadata.objectiveEstimator = obj.structFieldValue( ...
                obj.BatchMetadata, 'objectiveEstimator', ...
                obj.estimatorId(obj.ObjectiveResult));
            metadata.constraintEstimator = obj.structFieldValue( ...
                obj.BatchMetadata, 'constraintEstimator', ...
                obj.estimatorId(obj.ConstraintResult));
            metadata.feasibilityRule = obj.feasibilityRuleId(obj.FeasibilityResult);
            metadata.constraintDimension = numel(obj.ConstraintEstimates);
            metadata.feasibilityTolerance = obj.extractFeasibilityTolerance();
            names = obj.extractObjectProperty( ...
                obj.FeasibilityResult, 'ConstraintNames', strings(1, 0));
            metadata.constraintNames = string(names(:).');

            metadata.simulatorName = obj.structFieldValue( ...
                obj.BatchMetadata, 'simulatorName', "");
            metadata.simulatorClass = obj.structFieldValue( ...
                obj.BatchMetadata, 'simulatorClass', "");
            metadata.simulatorVersion = obj.structFieldValue( ...
                obj.BatchMetadata, 'simulatorVersion', "");

            metadata.objectiveMapId = obj.structFieldValue( ...
                obj.BatchMetadata, 'objectiveMapId', "");
            metadata.constraintMapId = obj.structFieldValue( ...
                obj.BatchMetadata, 'constraintMapId', "");
            metadata.estimatorId = obj.structFieldValue( ...
                obj.BatchMetadata, 'estimatorId', "");

            metadata.rngProtocolId = obj.structFieldValue( ...
                obj.RNGMetadata, 'rngProtocolId', "");
            metadata.seedMode = obj.structFieldValue( ...
                obj.RNGMetadata, 'seedMode', "");
            metadata.seedDerivationId = obj.structFieldValue( ...
                obj.RNGMetadata, 'seedDerivationId', "");
            metadata.streamType = obj.rngCompatibilityValue( ...
                'streamType', "");
            metadata.useStreams = obj.rngCompatibilityValue( ...
                'useStreams', "");
        end

        function tolerance = extractFeasibilityTolerance(obj)
            tolerance = [];
            if ~obj.hasConstraints() || isempty(obj.FeasibilityResult)
                return;
            end

            diagnostics = obj.FeasibilityResult.Diagnostics;
            if ~isfield(diagnostics, 'tolerance')
                % Floating-point margins do not uniquely determine thresholds.
                return;
            end
            tolerance = diagnostics.tolerance;
            p = numel(obj.ConstraintEstimates);
            if ~(isnumeric(tolerance) && isreal(tolerance) && ...
                    isvector(tolerance) && all(isfinite(tolerance(:))) && ...
                    (isscalar(tolerance) || numel(tolerance) == p))
                error('SBSO:EvaluationBatch:InvalidFeasibilityTolerance', ...
                    ['Recorded feasibility tolerance must be finite and ', ...
                     'scalar or have one value per constraint.']);
            end

            tolerance = double(tolerance(:).');
            if isscalar(tolerance)
                tolerance = repmat(tolerance, 1, p);
            end
        end

        function identity = estimatorId(obj, estimationResult)
            if isempty(estimationResult)
                identity = "none";
                return;
            end

            metadata = obj.extractObjectProperty( ...
                estimationResult, 'EstimatorMetadata', struct());

            if isstruct(metadata)
                candidateFields = { ...
                    'estimatorId', ...
                    'estimatorName', ...
                    'estimatorClass', ...
                    'className'};

                for k = 1:numel(candidateFields)
                    fieldName = candidateFields{k};
                    if isfield(metadata, fieldName)
                        identity = obj.structFieldValue(metadata, fieldName, "");
                        return;
                    end
                end
            end

            identity = string(class(estimationResult));
        end

        function text = feasibilityRuleId(obj, feasibilityResult)
            if isempty(feasibilityResult)
                text = "none";
                return;
            end

            value = obj.extractObjectProperty( ...
                feasibilityResult, 'FeasibilityRule', "");

            if isempty(value) || strlength(string(value)) == 0
                text = string(class(feasibilityResult));
            else
                text = string(value);
            end
        end

        function value = structFieldValue(~, s, fieldName, defaultValue)
            if isstruct(s) && isfield(s, fieldName)
                value = s.(fieldName);
            else
                value = defaultValue;
            end
            if ischar(value) && isrow(value)
                value = string(value);
            end
        end

        function value = rngCompatibilityValue(obj, fieldName, defaultValue)
            value = defaultValue;

            if ~isstruct(obj.RNGMetadata)
                return;
            end

            if isfield(obj.RNGMetadata, fieldName)
                value = obj.RNGMetadata.(fieldName);
                return;
            end

            if isfield(obj.RNGMetadata, 'rngManager') && ...
                    isstruct(obj.RNGMetadata.rngManager) && ...
                    isscalar(obj.RNGMetadata.rngManager) && ...
                    isfield(obj.RNGMetadata.rngManager, fieldName)
                value = obj.RNGMetadata.rngManager.(fieldName);
            end
        end

        function key = metadataToKey(obj, metadata)
            if isempty(fieldnames(metadata))
                key = "compatibility:empty";
                return;
            end

            fields = sort(fieldnames(metadata));
            parts = cell(1, numel(fields));

            for k = 1:numel(fields)
                fieldName = fields{k};
                parts{k} = [fieldName '=' obj.valueToText(metadata.(fieldName))];
            end

            key = "compatibility:" + string(strjoin(parts, '|'));
        end

        function text = valueToText(obj, value)
            if isempty(value)
                text = '';
            elseif isstring(value)
                text = char(strjoin(value(:).', ','));
            elseif ischar(value)
                text = value;
            elseif isnumeric(value) || islogical(value)
                text = mat2str(value);
            elseif isstruct(value)
                fields = sort(fieldnames(value));
                nestedParts = cell(1, numel(fields));

                for k = 1:numel(fields)
                    fieldName = fields{k};
                    nestedParts{k} = [fieldName ':' obj.valueToText(value.(fieldName))];
                end

                text = ['{' strjoin(nestedParts, ',') '}'];
            elseif iscell(value)
                cellParts = cell(size(value));
                for k = 1:numel(value)
                    cellParts{k} = obj.valueToText(value{k});
                end
                text = ['{' strjoin(cellParts(:).', ',') '}'];
            elseif isobject(value)
                text = class(value);
            else
                text = '<unsupported>';
            end
        end

        function s = safeToStruct(obj, value)
            if isempty(value)
                s = [];
                return;
            end

            if isobject(value) && ismethod(value, 'toStruct')
                try
                    s = value.toStruct();
                    return;
                catch
                    % Fall through to minimal object description.
                end
            end

            if isstruct(value)
                s = value;
            elseif isobject(value)
                s = struct('class', class(value));
            else
                s = value;
            end
        end

        function value = scalarOrNaN(~, value)
            if isempty(value)
                value = NaN;
                return;
            end

            if isnumeric(value) && isscalar(value) && isfinite(value)
                value = double(value);
            else
                value = NaN;
            end
        end
    end
end
