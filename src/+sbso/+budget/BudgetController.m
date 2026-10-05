classdef BudgetController < handle
    %BUDGETCONTROLLER Replication-budget accounting for SBSO workflows.
    %
    %   BudgetController tracks computational effort in stochastic
    %   simulation-optimisation runs. It separates optimisation-phase
    %   simulation replications, validation-phase simulation replications,
    %   and candidate-evaluation counts.
    %
    %   The controller does not decide which candidate to evaluate. It only
    %   answers whether a proposed evaluation is admissible under the
    %   configured budget and records consumed computational effort.
    %
    %   Basic usage:
    %
    %       budget = sbso.budget.BudgetController(1000);
    %
    %       if budget.canEvaluate(25)
    %           budget.consume(25);
    %       end
    %
    %       remaining = budget.remaining();
    %
    %   Name-value usage:
    %
    %       budget = sbso.budget.BudgetController( ...
    %           'MaxOptimisationReplications', 1000, ...
    %           'MaxCandidateEvaluations', 100, ...
    %           'MaxValidationReplications', 500);
    %
    %   By default, consume(n) records one optimisation candidate evaluation
    %   and n optimisation replications. Validation consumption should be
    %   recorded explicitly using:
    %
    %       budget.consume(n, 'Phase', 'validation')

    properties (SetAccess = private)
        MaxOptimisationReplications
        MaxCandidateEvaluations
        MaxValidationReplications

        OptimisationReplicationsUsed
        CandidateEvaluationsUsed
        ValidationReplicationsUsed

        CreatedAt
        UpdatedAt
        Metadata
    end

    methods
        function obj = BudgetController(varargin)
            %BUDGETCONTROLLER Construct a budget controller.
            %
            %   budget = sbso.budget.BudgetController()
            %   budget = sbso.budget.BudgetController(maxOptReplications)
            %
            %   budget = sbso.budget.BudgetController( ...
            %       'MaxOptimisationReplications', maxOpt, ...
            %       'MaxCandidateEvaluations', maxCand, ...
            %       'MaxValidationReplications', maxVal, ...
            %       'InitialOptimisationReplicationsUsed', optUsed, ...
            %       'InitialCandidateEvaluationsUsed', candUsed, ...
            %       'InitialValidationReplicationsUsed', valUsed, ...
            %       'Metadata', metadata)

            maxOptimisationReplications = Inf;
            maxCandidateEvaluations = Inf;
            maxValidationReplications = Inf;

            optimisationReplicationsUsed = 0;
            candidateEvaluationsUsed = 0;
            validationReplicationsUsed = 0;

            metadata = struct();

            startIndex = 1;

            if ~isempty(varargin) && isnumeric(varargin{1})
                maxOptimisationReplications = obj.validateBudgetLimit( ...
                    varargin{1}, 'MaxOptimisationReplications');
                startIndex = 2;
            end

            remainingArgs = numel(varargin) - startIndex + 1;
            if remainingArgs > 0 && mod(remainingArgs, 2) ~= 0
                error('SBSO:BudgetController:InvalidNameValuePairs', ...
                    'Arguments must be provided as name-value pairs.');
            end

            for k = startIndex:2:numel(varargin)
                optionName = obj.validateOptionName(varargin{k});
                optionValue = varargin{k + 1};

                switch obj.normaliseOptionName(optionName)
                    case {'maxoptimisationreplications', ...
                          'maxoptimizationreplications', ...
                          'optimisationbudget', ...
                          'optimizationbudget', ...
                          'maxreplications'}
                        maxOptimisationReplications = obj.validateBudgetLimit( ...
                            optionValue, 'MaxOptimisationReplications');

                    case {'maxcandidateevaluations', ...
                          'candidateevaluationbudget', ...
                          'maxevaluations'}
                        maxCandidateEvaluations = obj.validateBudgetLimit( ...
                            optionValue, 'MaxCandidateEvaluations');

                    case {'maxvalidationreplications', ...
                          'validationbudget'}
                        maxValidationReplications = obj.validateBudgetLimit( ...
                            optionValue, 'MaxValidationReplications');

                    case {'initialoptimisationreplicationsused', ...
                          'initialoptimizationreplicationsused', ...
                          'optimisationreplicationsused', ...
                          'optimizationreplicationsused'}
                        optimisationReplicationsUsed = obj.validateUsedCount( ...
                            optionValue, 'InitialOptimisationReplicationsUsed');

                    case {'initialcandidateevaluationsused', ...
                          'candidateevaluationsused'}
                        candidateEvaluationsUsed = obj.validateUsedCount( ...
                            optionValue, 'InitialCandidateEvaluationsUsed');

                    case {'initialvalidationreplicationsused', ...
                          'validationreplicationsused'}
                        validationReplicationsUsed = obj.validateUsedCount( ...
                            optionValue, 'InitialValidationReplicationsUsed');

                    case 'metadata'
                        metadata = obj.validateMetadata(optionValue);

                    otherwise
                        error('SBSO:BudgetController:UnknownOption', ...
                            'Unknown BudgetController option: %s.', optionName);
                end
            end

            obj.validateUsedDoesNotExceedLimit( ...
                optimisationReplicationsUsed, ...
                maxOptimisationReplications, ...
                'OptimisationReplicationsUsed', ...
                'MaxOptimisationReplications');

            obj.validateUsedDoesNotExceedLimit( ...
                candidateEvaluationsUsed, ...
                maxCandidateEvaluations, ...
                'CandidateEvaluationsUsed', ...
                'MaxCandidateEvaluations');

            obj.validateUsedDoesNotExceedLimit( ...
                validationReplicationsUsed, ...
                maxValidationReplications, ...
                'ValidationReplicationsUsed', ...
                'MaxValidationReplications');

            timestamp = obj.currentTimestamp();

            obj.MaxOptimisationReplications = maxOptimisationReplications;
            obj.MaxCandidateEvaluations = maxCandidateEvaluations;
            obj.MaxValidationReplications = maxValidationReplications;

            obj.OptimisationReplicationsUsed = optimisationReplicationsUsed;
            obj.CandidateEvaluationsUsed = candidateEvaluationsUsed;
            obj.ValidationReplicationsUsed = validationReplicationsUsed;

            obj.CreatedAt = timestamp;
            obj.UpdatedAt = timestamp;
            obj.Metadata = metadata;
        end

        function tf = canEvaluate(obj, nReplications, varargin)
            %CANEVALUATE Return true if the proposed evaluation is admissible.
            %
            %   tf = budget.canEvaluate(nReplications)
            %
            %   checks whether nReplications can be consumed in the
            %   optimisation phase, assuming one candidate evaluation.
            %
            %   tf = budget.canEvaluate(nReplications, ...
            %       'Phase', 'validation')
            %
            %   checks the validation-replication budget.
            %
            %   tf = budget.canEvaluate(nReplications, ...
            %       'NumCandidateEvaluations', q)
            %
            %   checks optimisation replications and q candidate evaluations.

            nReplications = obj.validateReplicationCount(nReplications);

            [phase, numCandidateEvaluations] = obj.parseAccountingOptions( ...
                'optimisation', varargin{:});

            switch phase
                case 'optimisation'
                    tf = nReplications <= obj.remaining('optimisation') && ...
                         numCandidateEvaluations <= obj.remainingCandidateEvaluations();

                case 'validation'
                    tf = nReplications <= obj.remaining('validation');

                otherwise
                    error('SBSO:BudgetController:UnknownPhase', ...
                        'Unsupported budget phase: %s.', phase);
            end
        end

        function obj = consume(obj, nReplications, varargin)
            %CONSUME Record consumed computational effort.
            %
            %   budget.consume(nReplications)
            %
            %   consumes nReplications from the optimisation-replication
            %   budget and records one candidate evaluation.
            %
            %   budget.consume(nReplications, ...
            %       'NumCandidateEvaluations', q)
            %
            %   consumes nReplications and records q candidate evaluations.
            %
            %   budget.consume(nReplications, 'Phase', 'validation')
            %
            %   consumes validation replications only.

            nReplications = obj.validateReplicationCount(nReplications);

            [phase, numCandidateEvaluations] = obj.parseAccountingOptions( ...
                'optimisation', varargin{:});

            if ~obj.canEvaluate(nReplications, ...
                    'Phase', phase, ...
                    'NumCandidateEvaluations', numCandidateEvaluations)
                error('SBSO:BudgetController:InsufficientBudget', ...
                    ['The requested evaluation exceeds the remaining ', ...
                     '%s budget. Requested replications: %d.'], ...
                     phase, nReplications);
            end

            switch phase
                case 'optimisation'
                    obj.OptimisationReplicationsUsed = ...
                        obj.OptimisationReplicationsUsed + nReplications;

                    obj.CandidateEvaluationsUsed = ...
                        obj.CandidateEvaluationsUsed + numCandidateEvaluations;

                case 'validation'
                    obj.ValidationReplicationsUsed = ...
                        obj.ValidationReplicationsUsed + nReplications;

                otherwise
                    error('SBSO:BudgetController:UnknownPhase', ...
                        'Unsupported budget phase: %s.', phase);
            end

            obj.UpdatedAt = obj.currentTimestamp();
        end

        function obj = consumeValidation(obj, nReplications)
            %CONSUMEVALIDATION Convenience method for validation accounting.

            obj.consume(nReplications, 'Phase', 'validation');
        end

        function n = remaining(obj, phase)
            %REMAINING Return remaining replication budget for a phase.
            %
            %   n = budget.remaining()
            %   n = budget.remaining('optimisation')
            %   n = budget.remaining('validation')

            if nargin < 2
                phase = 'optimisation';
            end

            phase = obj.validatePhase(phase);

            switch phase
                case 'optimisation'
                    n = obj.MaxOptimisationReplications - ...
                        obj.OptimisationReplicationsUsed;

                case 'validation'
                    n = obj.MaxValidationReplications - ...
                        obj.ValidationReplicationsUsed;

                otherwise
                    error('SBSO:BudgetController:UnknownPhase', ...
                        'Unsupported budget phase: %s.', phase);
            end
        end

        function n = remainingCandidateEvaluations(obj)
            %REMAININGCANDIDATEEVALUATIONS Return remaining candidate count.

            n = obj.MaxCandidateEvaluations - obj.CandidateEvaluationsUsed;
        end

        function tf = isExhausted(obj, phase)
            %ISEXHAUSTED Return true if no further effort can be consumed.
            %
            %   For the optimisation phase, the controller is exhausted if
            %   either the replication budget or candidate-evaluation budget
            %   has reached zero.

            if nargin < 2
                phase = 'optimisation';
            end

            phase = obj.validatePhase(phase);

            switch phase
                case 'optimisation'
                    tf = obj.remaining('optimisation') <= 0 || ...
                         obj.remainingCandidateEvaluations() <= 0;

                case 'validation'
                    tf = obj.remaining('validation') <= 0;

                otherwise
                    error('SBSO:BudgetController:UnknownPhase', ...
                        'Unsupported budget phase: %s.', phase);
            end
        end

        function obj = reset(obj, varargin)
            %RESET Reset consumed budget counters.
            %
            %   budget.reset()
            %   budget.reset('Phase', 'optimisation')
            %   budget.reset('Phase', 'validation')
            %   budget.reset('Phase', 'all')

            phase = 'all';

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:BudgetController:InvalidNameValuePairs', ...
                        'Arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch obj.normaliseOptionName(optionName)
                        case 'phase'
                            if isstring(optionValue)
                                optionValue = char(optionValue);
                            end

                            if ~(ischar(optionValue) && ~isempty(strtrim(optionValue)))
                                error('SBSO:BudgetController:InvalidPhase', ...
                                    'Phase must be a nonempty character vector or scalar string.');
                            end

                            phase = lower(strtrim(optionValue));

                        otherwise
                            error('SBSO:BudgetController:UnknownOption', ...
                                'Unknown reset option: %s.', optionName);
                    end
                end
            end

            switch phase
                case {'all', '*'}
                    obj.OptimisationReplicationsUsed = 0;
                    obj.CandidateEvaluationsUsed = 0;
                    obj.ValidationReplicationsUsed = 0;

                case {'optimisation', 'optimization', 'opt'}
                    obj.OptimisationReplicationsUsed = 0;
                    obj.CandidateEvaluationsUsed = 0;

                case {'validation', 'val'}
                    obj.ValidationReplicationsUsed = 0;

                otherwise
                    error('SBSO:BudgetController:UnknownPhase', ...
                        'Reset phase must be "all", "optimisation", or "validation".');
            end

            obj.UpdatedAt = obj.currentTimestamp();
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert budget state to a plain MATLAB struct.

            s = struct();

            s.maxOptimisationReplications = obj.MaxOptimisationReplications;
            s.maxCandidateEvaluations = obj.MaxCandidateEvaluations;
            s.maxValidationReplications = obj.MaxValidationReplications;

            s.optimisationReplicationsUsed = obj.OptimisationReplicationsUsed;
            s.candidateEvaluationsUsed = obj.CandidateEvaluationsUsed;
            s.validationReplicationsUsed = obj.ValidationReplicationsUsed;

            s.optimisationReplicationsRemaining = obj.remaining('optimisation');
            s.candidateEvaluationsRemaining = obj.remainingCandidateEvaluations();
            s.validationReplicationsRemaining = obj.remaining('validation');

            s.isOptimisationExhausted = obj.isExhausted('optimisation');
            s.isValidationExhausted = obj.isExhausted('validation');

            s.createdAt = obj.CreatedAt;
            s.updatedAt = obj.UpdatedAt;
            s.metadata = obj.Metadata;
        end

        function T = toTable(obj)
            %TOTABLE Return a one-row table summary of budget state.

            T = table( ...
                obj.MaxOptimisationReplications, ...
                obj.OptimisationReplicationsUsed, ...
                obj.remaining('optimisation'), ...
                obj.MaxCandidateEvaluations, ...
                obj.CandidateEvaluationsUsed, ...
                obj.remainingCandidateEvaluations(), ...
                obj.MaxValidationReplications, ...
                obj.ValidationReplicationsUsed, ...
                obj.remaining('validation'), ...
                obj.isExhausted('optimisation'), ...
                obj.isExhausted('validation'), ...
                string(obj.CreatedAt), ...
                string(obj.UpdatedAt), ...
                'VariableNames', { ...
                    'MaxOptimisationReplications', ...
                    'OptimisationReplicationsUsed', ...
                    'OptimisationReplicationsRemaining', ...
                    'MaxCandidateEvaluations', ...
                    'CandidateEvaluationsUsed', ...
                    'CandidateEvaluationsRemaining', ...
                    'MaxValidationReplications', ...
                    'ValidationReplicationsUsed', ...
                    'ValidationReplicationsRemaining', ...
                    'IsOptimisationExhausted', ...
                    'IsValidationExhausted', ...
                    'CreatedAt', ...
                    'UpdatedAt'});
        end
    end

    methods (Access = private)
        function [phase, numCandidateEvaluations] = parseAccountingOptions( ...
                obj, defaultPhase, varargin)

            phase = obj.validatePhase(defaultPhase);
            numCandidateEvaluations = [];

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:BudgetController:InvalidNameValuePairs', ...
                        'Arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch obj.normaliseOptionName(optionName)
                        case 'phase'
                            phase = obj.validatePhase(optionValue);

                        case {'numcandidateevaluations', ...
                              'candidateevaluations', ...
                              'numcandidates'}
                            numCandidateEvaluations = obj.validateConsumptionCount( ...
                                optionValue, 'NumCandidateEvaluations');

                        otherwise
                            error('SBSO:BudgetController:UnknownOption', ...
                                'Unknown budget accounting option: %s.', optionName);
                    end
                end
            end

            if isempty(numCandidateEvaluations)
                if strcmp(phase, 'optimisation')
                    numCandidateEvaluations = 1;
                else
                    numCandidateEvaluations = 0;
                end
            end

            if strcmp(phase, 'validation') && numCandidateEvaluations ~= 0
                error('SBSO:BudgetController:InvalidCandidateEvaluationCount', ...
                    ['Validation-phase accounting does not consume ', ...
                     'candidate-evaluation budget.']);
            end
        end

        function phase = validatePhase(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:BudgetController:InvalidPhase', ...
                        'Phase must be a scalar string or character vector.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:BudgetController:InvalidPhase', ...
                    'Phase must be a nonempty character vector or scalar string.');
            end

            value = lower(strtrim(value));

            switch value
                case {'optimisation', 'optimization', 'opt'}
                    phase = 'optimisation';

                case {'validation', 'val'}
                    phase = 'validation';

                otherwise
                    error('SBSO:BudgetController:UnknownPhase', ...
                        'Phase must be "optimisation" or "validation".');
            end
        end

        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:BudgetController:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:BudgetController:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function name = normaliseOptionName(~, value)
            name = lower(strtrim(value));
            name = regexprep(name, '[\s_\-]', '');
        end

        function value = validateBudgetLimit(~, value, name)
            if ~(isnumeric(value) && isscalar(value) && ...
                    value >= 0 && (isinf(value) || ...
                    (isfinite(value) && floor(value) == value)))
                error(['SBSO:BudgetController:Invalid' name], ...
                    '%s must be a nonnegative integer scalar or Inf.', name);
            end

            value = double(value);
        end

        function value = validateUsedCount(~, value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && floor(value) == value)
                error(['SBSO:BudgetController:Invalid' name], ...
                    '%s must be a finite nonnegative integer scalar.', name);
            end

            value = double(value);
        end

        function value = validateConsumptionCount(~, value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && floor(value) == value)
                error(['SBSO:BudgetController:Invalid' name], ...
                    '%s must be a finite nonnegative integer scalar.', name);
            end

            value = double(value);
        end

        function n = validateReplicationCount(~, n)
            %VALIDATEREPLICATIONCOUNT Validate a requested evaluation-batch size.
            %
            %   Replication counts used by canEvaluate and consume must be positive
            %   integer scalars. A zero-replication evaluation is not a valid
            %   simulation-evaluation batch.

            if ~(isnumeric(n) && isscalar(n) && isfinite(n) && ...
                    n >= 1 && floor(n) == n)
                error('SBSO:BudgetController:InvalidReplicationCount', ...
                    'Replication count must be a positive integer scalar.');
            end

            n = double(n);
        end

        function validateUsedDoesNotExceedLimit(~, used, limit, usedName, limitName)
            if ~isinf(limit) && used > limit
                error('SBSO:BudgetController:UsedExceedsLimit', ...
                    '%s cannot exceed %s.', usedName, limitName);
            end
        end

        function metadata = validateMetadata(~, value)
            if ~isstruct(value)
                error('SBSO:BudgetController:InvalidMetadata', ...
                    'Metadata must be a struct.');
            end

            metadata = value;
        end

        function timestamp = currentTimestamp(~)
            timestamp = string(datetime( ...
                'now', ...
                'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSS'));
        end
    end
end
