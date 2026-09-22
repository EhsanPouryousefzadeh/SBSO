classdef EvaluationResult
    %EVALUATIONRESULT Self-contained result of one evaluation batch.
    %
    %   EvaluationResult stores the output of one call to the evaluation
    %   oracle. It represents one evaluation batch at one candidate decision
    %   using a fixed replication count and a documented random-number
    %   protocol.
    %
    %   This class does not run simulations, estimate statistics, audit
    %   feasibility, update archives, pool repeated batches, or select
    %   optimisation candidates. Pooling across compatible evaluation
    %   batches belongs to the archive module.
    %
    %   Core contents:
    %
    %       X                   evaluated decision
    %       XKey                stable duplicate-detection key
    %       ObjectiveResult     sbso.estimation.EstimationResult
    %       ConstraintResult    sbso.estimation.EstimationResult
    %       FeasibilityResult   sbso.constraints.FeasibilityResult
    %       NumReplications     number of replications in this batch
    %       EvaluationId        evaluation identifier
    %       BatchId             batch identifier
    %       RNGMetadata         random-number provenance metadata
    %       BatchMetadata       simulator/estimator/mapping metadata
    %       RawOutputs          optional raw simulator outputs
    %       MappedOutputs       optional mapped replication-level outputs
    %       Metadata            additional user/toolbox metadata
    %
    %   An EvaluationResult is intentionally batch-level. If the same
    %   decision is evaluated again, the new batch should be represented by a
    %   new EvaluationResult. The archive decides whether the batches are
    %   statistically compatible and can be pooled.

    properties (SetAccess = private)
        X
        XKey
        ObjectiveResult
        ConstraintResult
        FeasibilityResult
        NumReplications
        EvaluationId
        BatchId
        RNGMetadata
        BatchMetadata
        RawOutputs
        MappedOutputs
        Metadata
        Timestamp
    end

    methods
        function obj = EvaluationResult(varargin)
            %EVALUATIONRESULT Construct an evaluation-result object.
            %
            %   result = sbso.core.EvaluationResult()
            %
            %   result = sbso.core.EvaluationResult( ...
            %       'X', x, ...
            %       'XKey', xKey, ...
            %       'ObjectiveResult', objectiveResult, ...
            %       'ConstraintResult', constraintResult, ...
            %       'FeasibilityResult', feasibilityResult, ...
            %       'NumReplications', numReplications, ...
            %       'EvaluationId', evaluationId, ...
            %       'BatchId', batchId, ...
            %       'RNGMetadata', rngMetadata, ...
            %       'BatchMetadata', batchMetadata, ...
            %       'RawOutputs', rawOutputs, ...
            %       'MappedOutputs', mappedOutputs, ...
            %       'Metadata', metadata)
            %
            %   The zero-argument constructor is allowed to support
            %   placeholder construction and object-array preallocation.

            x = [];
            xKey = "";
            objectiveResult = [];
            constraintResult = [];
            feasibilityResult = [];
            numReplications = [];
            evaluationId = [];
            batchId = "";
            rngMetadata = struct();
            batchMetadata = struct();
            rawOutputs = [];
            mappedOutputs = struct();
            metadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:EvaluationResult:InvalidNameValuePairs', ...
                        'Arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch lower(optionName)
                        case 'x'
                            x = obj.validateDecisionVectorOrEmpty(optionValue, 'X');

                        case 'xkey'
                            xKey = obj.validateScalarTextOrEmpty(optionValue, 'XKey');

                        case 'objectiveresult'
                            objectiveResult = obj.validateEstimationResultOrEmpty( ...
                                optionValue, 'ObjectiveResult');

                        case 'constraintresult'
                            constraintResult = obj.validateEstimationResultOrEmpty( ...
                                optionValue, 'ConstraintResult');

                        case 'feasibilityresult'
                            feasibilityResult = obj.validateFeasibilityResultOrEmpty( ...
                                optionValue);

                        case 'numreplications'
                            numReplications = obj.validatePositiveIntegerOrEmpty( ...
                                optionValue, 'NumReplications');

                        case 'evaluationid'
                            evaluationId = obj.validateNonnegativeIntegerOrEmpty( ...
                                optionValue, 'EvaluationId');

                        case 'batchid'
                            batchId = obj.validateScalarTextOrEmpty(optionValue, 'BatchId');

                        case 'rngmetadata'
                            rngMetadata = obj.validateStruct(optionValue, 'RNGMetadata');

                        case 'batchmetadata'
                            batchMetadata = obj.validateStruct(optionValue, 'BatchMetadata');

                        case 'rawoutputs'
                            rawOutputs = optionValue;

                        case 'mappedoutputs'
                            mappedOutputs = obj.validateStruct(optionValue, 'MappedOutputs');

                        case 'metadata'
                            metadata = obj.validateStruct(optionValue, 'Metadata');

                        otherwise
                            error('SBSO:EvaluationResult:UnknownOption', ...
                                'Unknown EvaluationResult option: %s.', optionName);
                    end
                end
            end

            numReplications = obj.resolveNumReplications( ...
                numReplications, objectiveResult, constraintResult);

            obj.X = x;
            obj.XKey = xKey;
            obj.ObjectiveResult = objectiveResult;
            obj.ConstraintResult = constraintResult;
            obj.FeasibilityResult = feasibilityResult;
            obj.NumReplications = numReplications;
            obj.EvaluationId = evaluationId;
            obj.BatchId = batchId;
            obj.RNGMetadata = rngMetadata;
            obj.BatchMetadata = batchMetadata;
            obj.RawOutputs = rawOutputs;
            obj.MappedOutputs = mappedOutputs;
            obj.Metadata = metadata;
            obj.Timestamp = string(datestr(now, 'yyyy-mm-ddTHH:MM:SS.FFF'));
        end

        function tf = hasObjective(obj)
            %HASOBJECTIVE Return true if an objective estimation result exists.

            tf = isa(obj.ObjectiveResult, 'sbso.estimation.EstimationResult');
        end

        function tf = hasConstraints(obj)
            %HASCONSTRAINTS Return true if constraint information exists.

            tf = false;

            if isa(obj.ConstraintResult, 'sbso.estimation.EstimationResult')
                tf = obj.ConstraintResult.numOutputs() > 0;
            end

            if ~tf && isa(obj.FeasibilityResult, 'sbso.constraints.FeasibilityResult')
                tf = obj.FeasibilityResult.hasConstraints();
            end
        end

        function tf = hasFeasibility(obj)
            %HASFEASIBILITY Return true if a feasibility result exists.

            tf = isa(obj.FeasibilityResult, 'sbso.constraints.FeasibilityResult');
        end

        function estimate = objectiveEstimate(obj)
            %OBJECTIVEESTIMATE Return the objective estimate, if available.

            if obj.hasObjective()
                estimate = obj.ObjectiveResult.Estimate;
            else
                estimate = [];
            end
        end

        function halfWidth = objectiveHalfWidth(obj)
            %OBJECTIVEHALFWIDTH Return objective half-width, if available.

            if obj.hasObjective()
                halfWidth = obj.ObjectiveResult.HalfWidth;
            else
                halfWidth = [];
            end
        end

        function estimates = constraintEstimates(obj)
            %CONSTRAINTESTIMATES Return constraint estimates, if available.

            if isa(obj.ConstraintResult, 'sbso.estimation.EstimationResult')
                estimates = obj.ConstraintResult.Estimate;
            elseif isa(obj.FeasibilityResult, 'sbso.constraints.FeasibilityResult')
                estimates = obj.FeasibilityResult.ConstraintEstimates;
            else
                estimates = [];
            end
        end

        function tf = isFeasible(obj)
            %ISFEASIBLE Return feasibility flag, if available.
            %
            %   Returns [] when no feasibility result is attached.

            if obj.hasFeasibility()
                tf = obj.FeasibilityResult.IsFeasible;
            else
                tf = [];
            end
        end

        function v = maxViolation(obj)
            %MAXVIOLATION Return largest recorded violation.
            %
            %   Returns 0 if no feasibility result exists.

            if obj.hasFeasibility()
                v = obj.FeasibilityResult.maxViolation();
            else
                v = 0;
            end
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert the evaluation result to a plain struct.

            s = struct();
            s.x = obj.X;
            s.xKey = obj.XKey;

            if obj.hasObjective()
                s.objectiveResult = obj.ObjectiveResult.toStruct();
            else
                s.objectiveResult = [];
            end

            if isa(obj.ConstraintResult, 'sbso.estimation.EstimationResult')
                s.constraintResult = obj.ConstraintResult.toStruct();
            else
                s.constraintResult = [];
            end

            if obj.hasFeasibility()
                s.feasibilityResult = obj.FeasibilityResult.toStruct();
            else
                s.feasibilityResult = [];
            end

            s.numReplications = obj.NumReplications;
            s.evaluationId = obj.EvaluationId;
            s.batchId = obj.BatchId;
            s.rngMetadata = obj.RNGMetadata;
            s.batchMetadata = obj.BatchMetadata;
            s.rawOutputs = obj.RawOutputs;
            s.mappedOutputs = obj.MappedOutputs;
            s.metadata = obj.Metadata;
            s.timestamp = obj.Timestamp;
        end

        function T = toTable(obj)
            %TOTABLE Convert batch-level summary to a one-row table.
            %
            %   This table is intended for diagnostics and export. It stores
            %   only compact summary fields, not raw simulator outputs.

            objectiveEstimateValue = nan;
            objectiveHalfWidthValue = nan;

            if obj.hasObjective()
                est = obj.ObjectiveResult.Estimate;
                hw = obj.ObjectiveResult.HalfWidth;

                if numel(est) == 1
                    objectiveEstimateValue = est;
                end

                if numel(hw) == 1
                    objectiveHalfWidthValue = hw;
                end
            end

            feasibleValue = missing;
            maxViolationValue = nan;

            if obj.hasFeasibility()
                feasibleValue = logical(obj.FeasibilityResult.IsFeasible);
                maxViolationValue = obj.FeasibilityResult.maxViolation();
            end

            T = table( ...
                string(obj.BatchId), ...
                obj.EvaluationId, ...
                string(obj.XKey), ...
                obj.NumReplications, ...
                objectiveEstimateValue, ...
                objectiveHalfWidthValue, ...
                feasibleValue, ...
                maxViolationValue, ...
                string(obj.Timestamp), ...
                'VariableNames', { ...
                    'BatchId', ...
                    'EvaluationId', ...
                    'XKey', ...
                    'NumReplications', ...
                    'ObjectiveEstimate', ...
                    'ObjectiveHalfWidth', ...
                    'IsFeasible', ...
                    'MaxViolation', ...
                    'Timestamp'});
        end
    end

    methods (Access = private)
        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:EvaluationResult:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end

                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:EvaluationResult:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function x = validateDecisionVectorOrEmpty(~, value, name)
            if isempty(value)
                x = [];
                return;
            end

            if ~(isnumeric(value) && isreal(value) && isvector(value))
                identifier = ['SBSO:EvaluationResult:Invalid' char(name)];
                error(identifier, ...
                    '%s must be empty or a real numeric vector.', name);
            end

            if any(~isfinite(value(:)))
                identifier = ['SBSO:EvaluationResult:NonFinite' char(name)];
                error(identifier, '%s must contain only finite values.', name);
            end

            x = double(value(:).');
        end

        function value = validateEstimationResultOrEmpty(~, value, name)
            if isempty(value)
                return;
            end

            if ~isa(value, 'sbso.estimation.EstimationResult')
                identifier = ['SBSO:EvaluationResult:Invalid' char(name)];
                error(identifier, ...
                    '%s must be empty or an sbso.estimation.EstimationResult object.', name);
            end
        end

        function value = validateFeasibilityResultOrEmpty(~, value)
            if isempty(value)
                return;
            end

            if ~isa(value, 'sbso.constraints.FeasibilityResult')
                error('SBSO:EvaluationResult:InvalidFeasibilityResult', ...
                    ['FeasibilityResult must be empty or an ', ...
                     'sbso.constraints.FeasibilityResult object.']);
            end
        end

        function value = validatePositiveIntegerOrEmpty(~, value, name)
            if isempty(value)
                return;
            end

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 1 && floor(value) == value)

                identifier = ['SBSO:EvaluationResult:Invalid' char(name)];
                error(identifier, ...
                    '%s must be empty or a positive integer scalar.', name);
            end

            value = double(value);
        end

        function value = validateNonnegativeIntegerOrEmpty(~, value, name)
            if isempty(value)
                return;
            end

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && floor(value) == value)

                identifier = ['SBSO:EvaluationResult:Invalid' char(name)];
                error(identifier, ...
                    '%s must be empty or a nonnegative integer scalar.', name);
            end

            value = double(value);
        end

        function text = validateScalarTextOrEmpty(~, value, name)
            if isempty(value)
                text = "";
                return;
            end

            if ischar(value)
                text = string(strtrim(value));
                return;
            end

            if isstring(value) && isscalar(value)
                text = strtrim(value);
                return;
            end

            identifier = ['SBSO:EvaluationResult:Invalid' char(name)];
            error(identifier, ...
                '%s must be empty, a character vector, or a scalar string.', name);
        end

        function s = validateStruct(~, value, name)
            if ~isstruct(value)
                identifier = ['SBSO:EvaluationResult:Invalid' char(name)];
                error(identifier, '%s must be a struct.', name);
            end

            s = value;
        end

        function n = resolveNumReplications(~, requestedN, objectiveResult, constraintResult)
            n = requestedN;

            objectiveN = [];
            constraintN = [];

            if isa(objectiveResult, 'sbso.estimation.EstimationResult')
                objectiveN = objectiveResult.NumReplications;
            end

            if isa(constraintResult, 'sbso.estimation.EstimationResult')
                constraintN = constraintResult.NumReplications;
            end

            if ~isempty(objectiveN) && ~isempty(constraintN) && objectiveN ~= constraintN
                error('SBSO:EvaluationResult:EstimationReplicationMismatch', ...
                    ['ObjectiveResult and ConstraintResult must use the ', ...
                     'same number of replications for one evaluation batch.']);
            end

            if isempty(n)
                if ~isempty(objectiveN)
                    n = objectiveN;
                elseif ~isempty(constraintN)
                    n = constraintN;
                else
                    n = [];
                end
            end

            if ~isempty(n) && ~isempty(objectiveN) && n ~= objectiveN
                error('SBSO:EvaluationResult:ObjectiveReplicationMismatch', ...
                    ['NumReplications must match ObjectiveResult.', ...
                     'NumReplications when both are provided.']);
            end

            if ~isempty(n) && ~isempty(constraintN) && n ~= constraintN
                error('SBSO:EvaluationResult:ConstraintReplicationMismatch', ...
                    ['NumReplications must match ConstraintResult.', ...
                     'NumReplications when both are provided.']);
            end
        end
    end
end
