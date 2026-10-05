classdef (Abstract) Solver < handle
    %SOLVER Abstract superclass for SBSO optimisation algorithms.
    %
    %   Solver defines the common interface for optimisation algorithms in
    %   the SBSO toolbox. A solver selects candidate decisions, requests
    %   simulation-based evaluations through an EvaluationOracle, updates an
    %   EvaluationArchive, consumes a BudgetController, and returns a
    %   SolverResult.
    %
    %   Solvers must not call a user simulator directly. All simulator
    %   calls must pass through sbso.core.EvaluationOracle. This preserves
    %   consistent random-number control, output mapping, estimation,
    %   feasibility auditing, metadata capture, and archive compatibility.
    %
    %   Concrete subclasses must implement:
    %
    %       result = solve(obj, problem)
    %
    %   where problem is an sbso.core.Problem object and result is an
    %   sbso.core.SolverResult object.
    %
    %   Design responsibilities:
    %
    %   - Solver stores algorithm-level options and metadata.
    %   - SolverResult stores output after a run.
    %   - EvaluationArchive stores evaluated decision points.
    %   - BudgetController stores consumed simulation effort.
    %   - EvaluationOracle coordinates stochastic simulation evaluation.
    %
    %   Solver itself does not implement a search strategy. Search logic
    %   belongs to concrete subclasses such as:
    %
    %       sbso.algorithms.RandomSearch
    %       sbso.algorithms.ArchiveBandSearch

    properties (SetAccess = protected)
        Name
        SolverId
        Options
        Metadata
        CreatedAt
        UpdatedAt
    end

    methods
        function obj = Solver(varargin)
            %SOLVER Construct an abstract solver base object.
            %
            %   Concrete subclasses should call this constructor using:
            %
            %       obj@sbso.core.Solver( ...
            %           'Name', 'RandomSearch', ...
            %           'Options', optionsStruct, ...
            %           'Metadata', metadataStruct)
            %
            %   Supported name-value arguments:
            %
            %       'Name'
            %       'SolverId'
            %       'Options'
            %       'Metadata'

            name = string(class(obj));
            solverId = "";
            options = struct();
            metadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:Solver:InvalidNameValuePairs', ...
                        'Arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch obj.normaliseOptionName(optionName)
                        case 'name'
                            name = obj.validateScalarText(optionValue, 'Name');

                        case 'solverid'
                            solverId = obj.validateScalarTextOrEmpty( ...
                                optionValue, 'SolverId');

                        case 'options'
                            options = obj.validateStruct(optionValue, 'Options');

                        case 'metadata'
                            metadata = obj.validateStruct(optionValue, 'Metadata');

                        otherwise
                            error('SBSO:Solver:UnknownOption', ...
                                'Unknown Solver option: %s.', optionName);
                    end
                end
            end

            if strlength(solverId) == 0
                solverId = obj.generateSolverId(name);
            end

            timestamp = obj.currentTimestamp();

            obj.Name = name;
            obj.SolverId = solverId;
            obj.Options = options;
            obj.Metadata = metadata;
            obj.CreatedAt = timestamp;
            obj.UpdatedAt = timestamp;
        end

        function value = getOption(obj, optionName, defaultValue)
            %GETOPTION Return a solver option value.
            %
            %   value = solver.getOption(optionName)
            %   value = solver.getOption(optionName, defaultValue)
            %
            %   If the option is not present and no default is supplied, []
            %   is returned.

            if nargin < 3
                defaultValue = [];
            end

            fieldName = obj.optionFieldName(optionName);

            if isfield(obj.Options, fieldName)
                value = obj.Options.(fieldName);
            else
                value = defaultValue;
            end
        end

        function obj = setOption(obj, optionName, value)
            %SETOPTION Set or replace a solver option.
            %
            %   This method changes solver configuration only. It does not
            %   modify any existing SolverResult.

            fieldName = obj.optionFieldName(optionName);
            obj.Options.(fieldName) = value;
            obj.UpdatedAt = obj.currentTimestamp();
        end

        function tf = hasOption(obj, optionName)
            %HASOPTION Return true if an option exists.

            fieldName = obj.optionFieldName(optionName);
            tf = isfield(obj.Options, fieldName);
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert solver configuration to a struct.

            s = struct();
            s.name = obj.Name;
            s.solverId = obj.SolverId;
            s.className = string(class(obj));
            s.options = obj.Options;
            s.metadata = obj.Metadata;
            s.createdAt = obj.CreatedAt;
            s.updatedAt = obj.UpdatedAt;
        end

        function T = toTable(obj)
            %TOTABLE Return a one-row table summary of solver configuration.

            T = table( ...
                string(obj.Name), ...
                string(obj.SolverId), ...
                string(class(obj)), ...
                string(obj.CreatedAt), ...
                string(obj.UpdatedAt), ...
                'VariableNames', { ...
                    'Name', ...
                    'SolverId', ...
                    'ClassName', ...
                    'CreatedAt', ...
                    'UpdatedAt'});
        end
    end

    methods (Abstract)
        result = solve(obj, problem)
        %SOLVE Run the optimisation algorithm on an sbso.core.Problem.
        %
        %   result = solver.solve(problem)
        %
        %   Concrete implementations must return an sbso.core.SolverResult.
    end

    methods (Access = protected)
        function problem = validateProblem(~, problem)
            %VALIDATEPROBLEM Validate the static optimisation problem.

            if ~isa(problem, 'sbso.core.Problem')
                error('SBSO:Solver:InvalidProblem', ...
                    'Solver input must be an sbso.core.Problem object.');
            end
        end

        function archive = createArchive(~, problem)
            %CREATEARCHIVE Create a new archive for a problem.

            if ~isa(problem, 'sbso.core.Problem')
                error('SBSO:Solver:InvalidProblem', ...
                    'Problem must be an sbso.core.Problem object.');
            end

            archive = sbso.archive.EvaluationArchive( ...
                'DecisionSpace', problem.DecisionSpace);
        end

        function budget = createBudgetController(obj, varargin)
            %CREATEBUDGETCONTROLLER Create a budget controller.
            %
            %   Subclasses may call this helper with name-value arguments
            %   accepted by sbso.budget.BudgetController.

            budget = sbso.budget.BudgetController(varargin{:});

            if ~isa(budget, 'sbso.budget.BudgetController')
                error('SBSO:Solver:BudgetCreationFailed', ...
                    'Failed to create a valid BudgetController.');
            end

            obj.UpdatedAt = obj.currentTimestamp();
        end

        function result = createSolverResult(obj, varargin)
            %CREATESOLVERRESULT Create a standard SolverResult.
            %
            %   This helper injects SolverName and SolverId automatically.
            %   Subclasses should pass the remaining SolverResult fields as
            %   name-value arguments.

            result = sbso.core.SolverResult( ...
                'SolverName', obj.Name, ...
                'SolverId', obj.SolverId, ...
                varargin{:});
        end

        function trace = emptyTraceTable(~)
            %EMPTYTRACETABLE Return a standard empty optimisation trace.

            trace = table( ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                strings(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                false(0, 1), ...
                zeros(0, 1), ...
                'VariableNames', { ...
                    'Iteration', ...
                    'CandidateEvaluationsUsed', ...
                    'OptimisationReplicationsUsed', ...
                    'XKey', ...
                    'ObjectiveEstimate', ...
                    'ObjectiveHalfWidth', ...
                    'IsFeasible', ...
                    'MaxViolation'});
        end

        function row = traceRow(obj, iteration, budget, record)
            %TRACEROW Build one standard optimisation trace row.
            %
            %   The row records the current archive record selected or
            %   updated at the current iteration. This method assumes record
            %   is an sbso.archive.ArchiveRecord.

            if ~isa(budget, 'sbso.budget.BudgetController')
                error('SBSO:Solver:InvalidBudgetController', ...
                    'budget must be an sbso.budget.BudgetController object.');
            end

            if ~isa(record, 'sbso.archive.ArchiveRecord')
                error('SBSO:Solver:InvalidArchiveRecord', ...
                    'record must be an sbso.archive.ArchiveRecord object.');
            end

            objectiveEstimate = NaN;
            objectiveHalfWidth = NaN;
            isFeasible = false;
            maxViolation = NaN;
            xKey = "";

            if isprop(record, 'XKey')
                xKey = string(record.XKey);
            end

            if ismethod(record, 'objectiveEstimate')
                objectiveEstimate = obj.scalarOrNaN(record.objectiveEstimate());
            end

            if isprop(record, 'PooledObjectiveResult') && ...
                    ~isempty(record.PooledObjectiveResult) && ...
                    isprop(record.PooledObjectiveResult, 'HalfWidth')
                objectiveHalfWidth = obj.scalarOrNaN( ...
                    record.PooledObjectiveResult.HalfWidth);
            end

            if ismethod(record, 'isFeasible')
                isFeasible = logical(record.isFeasible());
            end

            if ismethod(record, 'maxViolation')
                maxViolation = obj.nonnegativeScalarOrNaN(record.maxViolation());
            end

            row = table( ...
                double(iteration), ...
                double(budget.CandidateEvaluationsUsed), ...
                double(budget.OptimisationReplicationsUsed), ...
                string(xKey), ...
                objectiveEstimate, ...
                objectiveHalfWidth, ...
                isFeasible, ...
                maxViolation, ...
                'VariableNames', { ...
                    'Iteration', ...
                    'CandidateEvaluationsUsed', ...
                    'OptimisationReplicationsUsed', ...
                    'XKey', ...
                    'ObjectiveEstimate', ...
                    'ObjectiveHalfWidth', ...
                    'IsFeasible', ...
                    'MaxViolation'});
        end

        function rule = validateIncumbentRule(~, rule)
            %VALIDATEINCUMBENTRULE Validate archive incumbent-selection rule.

            if nargin < 2 || isempty(rule)
                rule = "feasible-min-objective";
                return;
            end

            if ischar(rule)
                rule = string(strtrim(rule));
            elseif isstring(rule) && isscalar(rule)
                rule = strtrim(rule);
            else
                error('SBSO:Solver:InvalidIncumbentRule', ...
                    'Incumbent rule must be a character vector or scalar string.');
            end

            ruleLower = lower(rule);

            switch ruleLower
                case {'feasible-min-objective', 'min-feasible-objective'}
                    rule = "feasible-min-objective";

                case {'min-objective', 'best-objective'}
                    rule = "min-objective";

                case {'least-violating', 'minimum-violation'}
                    rule = "least-violating";

                otherwise
                    error('SBSO:Solver:UnknownIncumbentRule', ...
                        ['Incumbent rule must be "feasible-min-objective", ', ...
                         '"min-objective", or "least-violating".']);
            end
        end

        function n = validatePositiveIntegerScalar(~, value, name)
            %VALIDATEPOSITIVEINTEGERSCALAR Validate positive integer input.

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 1 && floor(value) == value)
                error(['SBSO:Solver:Invalid' name], ...
                    '%s must be a positive integer scalar.', name);
            end

            n = double(value);
        end

        function n = validateNonnegativeIntegerScalar(~, value, name)
            %VALIDATENONNEGATIVEINTEGERSCALAR Validate nonnegative integer input.

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && floor(value) == value)
                error(['SBSO:Solver:Invalid' name], ...
                    '%s must be a nonnegative integer scalar.', name);
            end

            n = double(value);
        end

        function value = validateNonnegativeScalar(~, value, name)
            %VALIDATENONNEGATIVESCALAR Validate finite nonnegative scalar.

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0)
                error(['SBSO:Solver:Invalid' name], ...
                    '%s must be a finite nonnegative scalar.', name);
            end

            value = double(value);
        end
    end

    methods (Access = protected)
        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:Solver:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:Solver:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function name = normaliseOptionName(~, value)
            name = lower(strtrim(value));
            name = regexprep(name, '[\s_\-]', '');
        end

        function fieldName = optionFieldName(obj, optionName)
            optionName = obj.validateOptionName(optionName);
            fieldName = matlab.lang.makeValidName(char(optionName));
        end

        function text = validateScalarText(~, value, name)
            if ischar(value)
                text = string(strtrim(value));
            elseif isstring(value) && isscalar(value)
                text = strtrim(value);
            else
                error(['SBSO:Solver:Invalid' name], ...
                    '%s must be a character vector or scalar string.', name);
            end

            if strlength(text) == 0
                error(['SBSO:Solver:Invalid' name], ...
                    '%s must be nonempty.', name);
            end
        end

        function text = validateScalarTextOrEmpty(~, value, name)
            if isempty(value)
                text = "";
                return;
            end

            if ischar(value)
                text = string(strtrim(value));
            elseif isstring(value) && isscalar(value)
                text = strtrim(value);
            else
                error(['SBSO:Solver:Invalid' name], ...
                    '%s must be empty, a character vector, or a scalar string.', name);
            end
        end

        function value = validateStruct(~, value, name)
            if ~isstruct(value)
                error(['SBSO:Solver:Invalid' name], ...
                    '%s must be a struct.', name);
            end
        end

        function solverId = generateSolverId(~, solverName)
            cleanName = char(lower(string(solverName)));
            cleanName = regexprep(cleanName, '[^a-z0-9]+', '_');
            cleanName = regexprep(cleanName, '^_+|_+$', '');

            if isempty(cleanName)
                cleanName = 'solver';
            end

            timestamp = string(datetime( ...
                'now', ...
                'Format', 'yyyyMMdd''T''HHmmssSSS'));

            solverId = string([cleanName '_' char(timestamp)]);
        end

        function timestamp = currentTimestamp(~)
            timestamp = string(datetime( ...
                'now', ...
                'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSS'));
        end

        function value = scalarOrNaN(~, x)
            %SCALARORNAN Return the first finite numeric value, otherwise NaN.

            if isnumeric(x) && ~isempty(x) && isfinite(x(1))
                value = double(x(1));
            else
                value = NaN;
            end
        end

        function value = nonnegativeScalarOrNaN(~, x)
            %NONNEGATIVESCALARORNAN Return first finite nonnegative value, otherwise NaN.

            if isnumeric(x) && ~isempty(x) && isfinite(x(1)) && x(1) >= 0
                value = double(x(1));
            else
                value = NaN;
            end
        end
    end
end
