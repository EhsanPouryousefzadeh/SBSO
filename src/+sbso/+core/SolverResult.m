classdef SolverResult
    %SOLVERRESULT Result object returned by SBSO optimisation solvers.
    %
    %   SolverResult is a reporting and provenance container for one
    %   optimisation run. It stores solver identity, problem identity,
    %   termination information, computational-effort summaries, archive
    %   output, incumbent output, optimisation trace data, optional
    %   validation output, solver options, and metadata.
    %
    %   This class does not run optimisation, does not evaluate simulators,
    %   and does not modify archive contents. All simulator evaluations
    %   must already have passed through sbso.core.EvaluationOracle before
    %   reaching SolverResult through an EvaluationArchive.
    %
    %   Typical construction by a solver:
    %
    %       result = sbso.core.SolverResult( ...
    %           'SolverName', 'RandomSearch', ...
    %           'Problem', problem, ...
    %           'Archive', archive, ...
    %           'IncumbentRecord', incumbent, ...
    %           'Budget', budget, ...
    %           'Trace', traceTable, ...
    %           'TerminationStatus', 'budget-exhausted', ...
    %           'TerminationReason', 'Replication budget exhausted.', ...
    %           'NumIterations', iter, ...
    %           'RuntimeSeconds', runtimeSeconds, ...
    %           'Options', options);

    properties (SetAccess = private)
        SolverName
        SolverId

        ProblemName
        ProblemId
        ObjectiveSense

        Archive
        IncumbentRecord

        IncumbentX
        IncumbentXKey
        IncumbentObjectiveEstimate
        IncumbentObjectiveHalfWidth
        IncumbentIsFeasible
        IncumbentMaxViolation

        Trace
        BudgetSummary

        TerminationStatus
        TerminationReason

        NumIterations
        NumCandidateEvaluations
        NumReplications
        RuntimeSeconds

        ValidationResult

        Options
        Metadata

        CreatedAt
        UpdatedAt
    end

    methods
        function obj = SolverResult(varargin)
            %SOLVERRESULT Construct a solver result object.
            %
            %   Supported name-value arguments:
            %
            %       SolverName
            %       SolverId
            %       Problem
            %       ProblemName
            %       ProblemId
            %       ObjectiveSense
            %       Archive
            %       IncumbentRecord
            %       Incumbent
            %       IncumbentX
            %       IncumbentXKey
            %       IncumbentObjectiveEstimate
            %       IncumbentObjectiveHalfWidth
            %       IncumbentIsFeasible
            %       IncumbentMaxViolation
            %       Trace
            %       Budget
            %       BudgetSummary
            %       TerminationStatus
            %       TerminationReason
            %       NumIterations
            %       NumCandidateEvaluations
            %       NumReplications
            %       RuntimeSeconds
            %       ValidationResult
            %       Options
            %       Metadata

            solverName = "unspecifiedSolver";
            solverId = "";

            problemName = "";
            problemId = "";
            objectiveSense = "minimize";

            archive = [];
            incumbentRecord = [];

            incumbentX = [];
            incumbentXKey = "";
            incumbentObjectiveEstimate = NaN;
            incumbentObjectiveHalfWidth = NaN;
            incumbentIsFeasible = false;
            incumbentMaxViolation = NaN;

            trace = obj.emptyTraceTable();
            budgetSummary = struct();

            terminationStatus = "not-set";
            terminationReason = "";

            numIterations = 0;
            numCandidateEvaluations = 0;
            numReplications = 0;
            runtimeSeconds = 0;

            hasNumCandidateEvaluations = false;
            hasNumReplications = false;

            validationResult = [];

            options = struct();
            metadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:SolverResult:InvalidNameValuePairs', ...
                        'Arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch obj.normaliseOptionName(optionName)
                        case 'solvername'
                            solverName = obj.validateScalarText( ...
                                optionValue, 'SolverName');

                        case 'solverid'
                            solverId = obj.validateScalarTextOrEmpty( ...
                                optionValue, 'SolverId');

                        case 'problem'
                            [problemName, problemId, objectiveSense] = ...
                                obj.extractProblemSummary(optionValue);

                        case 'problemname'
                            problemName = obj.validateScalarTextOrEmpty( ...
                                optionValue, 'ProblemName');

                        case 'problemid'
                            problemId = obj.validateScalarTextOrEmpty( ...
                                optionValue, 'ProblemId');

                        case 'objectivesense'
                            objectiveSense = obj.validateObjectiveSense(optionValue);

                        case 'archive'
                            archive = obj.validateArchiveOrEmpty(optionValue);

                        case {'incumbentrecord', 'incumbent'}
                            incumbentRecord = obj.validateIncumbentRecordOrEmpty(optionValue);

                            if ~isempty(incumbentRecord)
                                [incumbentX, incumbentXKey, ...
                                    incumbentObjectiveEstimate, ...
                                    incumbentObjectiveHalfWidth, ...
                                    incumbentIsFeasible, ...
                                    incumbentMaxViolation] = ...
                                    obj.extractIncumbentSummary(incumbentRecord);
                            end

                        case 'incumbentx'
                            incumbentX = obj.validateDecisionVectorOrEmpty( ...
                                optionValue, 'IncumbentX');

                        case 'incumbentxkey'
                            incumbentXKey = obj.validateScalarTextOrEmpty( ...
                                optionValue, 'IncumbentXKey');

                        case 'incumbentobjectiveestimate'
                            incumbentObjectiveEstimate = obj.validateFiniteOrNaNScalar( ...
                                optionValue, 'IncumbentObjectiveEstimate');

                        case 'incumbentobjectivehalfwidth'
                            incumbentObjectiveHalfWidth = obj.validateNonnegativeOrNaNScalar( ...
                                optionValue, 'IncumbentObjectiveHalfWidth');

                        case 'incumbentisfeasible'
                            incumbentIsFeasible = obj.validateLogicalScalar( ...
                                optionValue, 'IncumbentIsFeasible');

                        case 'incumbentmaxviolation'
                            incumbentMaxViolation = obj.validateNonnegativeOrNaNScalar( ...
                                optionValue, 'IncumbentMaxViolation');

                        case 'trace'
                            trace = obj.validateTrace(optionValue);

                        case 'budget'
                            budgetSummary = obj.extractBudgetSummary(optionValue);

                        case 'budgetsummary'
                            budgetSummary = obj.validateBudgetSummary(optionValue);

                        case 'terminationstatus'
                            terminationStatus = obj.validateScalarText( ...
                                optionValue, 'TerminationStatus');

                        case 'terminationreason'
                            terminationReason = obj.validateScalarTextOrEmpty( ...
                                optionValue, 'TerminationReason');

                        case 'numiterations'
                            numIterations = obj.validateNonnegativeIntegerScalar( ...
                                optionValue, 'NumIterations');

                        case 'numcandidateevaluations'
                            numCandidateEvaluations = obj.validateNonnegativeIntegerScalar( ...
                                optionValue, 'NumCandidateEvaluations');
                            hasNumCandidateEvaluations = true;

                        case 'numreplications'
                            numReplications = obj.validateNonnegativeIntegerScalar( ...
                                optionValue, 'NumReplications');
                            hasNumReplications = true;

                        case 'runtimeseconds'
                            runtimeSeconds = obj.validateNonnegativeScalar( ...
                                optionValue, 'RuntimeSeconds');

                        case 'validationresult'
                            validationResult = optionValue;

                        case 'options'
                            options = obj.validateStruct(optionValue, 'Options');

                        case 'metadata'
                            metadata = obj.validateStruct(optionValue, 'Metadata');

                        otherwise
                            error('SBSO:SolverResult:UnknownOption', ...
                                'Unknown SolverResult option: %s.', optionName);
                    end
                end
            end

            if strlength(solverId) == 0
                solverId = obj.generateSolverId(solverName);
            end

            if ~hasNumCandidateEvaluations
                inferredCandidateEvaluations = obj.inferBudgetField( ...
                    budgetSummary, 'candidateEvaluationsUsed');

                if ~isnan(inferredCandidateEvaluations)
                    numCandidateEvaluations = inferredCandidateEvaluations;
                end
            end

            if ~hasNumReplications
                inferredReplications = obj.inferBudgetField( ...
                    budgetSummary, 'optimisationReplicationsUsed');

                if ~isnan(inferredReplications)
                    numReplications = inferredReplications;
                end
            end

            timestamp = obj.currentTimestamp();

            obj.SolverName = solverName;
            obj.SolverId = solverId;

            obj.ProblemName = problemName;
            obj.ProblemId = problemId;
            obj.ObjectiveSense = objectiveSense;

            obj.Archive = archive;
            obj.IncumbentRecord = incumbentRecord;

            obj.IncumbentX = incumbentX;
            obj.IncumbentXKey = incumbentXKey;
            obj.IncumbentObjectiveEstimate = incumbentObjectiveEstimate;
            obj.IncumbentObjectiveHalfWidth = incumbentObjectiveHalfWidth;
            obj.IncumbentIsFeasible = incumbentIsFeasible;
            obj.IncumbentMaxViolation = incumbentMaxViolation;

            obj.Trace = trace;
            obj.BudgetSummary = budgetSummary;

            obj.TerminationStatus = terminationStatus;
            obj.TerminationReason = terminationReason;

            obj.NumIterations = numIterations;
            obj.NumCandidateEvaluations = numCandidateEvaluations;
            obj.NumReplications = numReplications;
            obj.RuntimeSeconds = runtimeSeconds;

            obj.ValidationResult = validationResult;

            obj.Options = options;
            obj.Metadata = metadata;

            obj.CreatedAt = timestamp;
            obj.UpdatedAt = timestamp;
        end

        function tf = hasArchive(obj)
            %HASARCHIVE Return true if the result contains an archive.

            tf = isa(obj.Archive, 'sbso.archive.EvaluationArchive');
        end

        function tf = hasIncumbent(obj)
            %HASINCUMBENT Return true if an incumbent summary is available.

            tf = ~isempty(obj.IncumbentRecord) || ...
                 ~isempty(obj.IncumbentX) || ...
                 strlength(obj.IncumbentXKey) > 0;
        end

        function tf = hasValidationResult(obj)
            %HASVALIDATIONRESULT Return true if validation output is present.

            tf = ~isempty(obj.ValidationResult);
        end

        function record = incumbentRecord(obj)
            %INCUMBENTRECORD Return the stored incumbent archive record.

            if isempty(obj.IncumbentRecord)
                error('SBSO:SolverResult:NoIncumbentRecord', ...
                    'No incumbent archive record is stored in this SolverResult.');
            end

            record = obj.IncumbentRecord;
        end

        function T = incumbentTable(obj)
            %INCUMBENTTABLE Return a one-row table describing the incumbent.

            if ~obj.hasIncumbent()
                T = obj.emptyIncumbentTable();
                return;
            end

            if ~isempty(obj.IncumbentRecord) && ...
                    ismethod(obj.IncumbentRecord, 'toTable')
                T = obj.IncumbentRecord.toTable();
                return;
            end

            T = table( ...
                string(obj.IncumbentXKey), ...
                string(obj.vectorToText(obj.IncumbentX)), ...
                obj.IncumbentObjectiveEstimate, ...
                obj.IncumbentObjectiveHalfWidth, ...
                logical(obj.IncumbentIsFeasible), ...
                obj.IncumbentMaxViolation, ...
                'VariableNames', { ...
                    'XKey', ...
                    'X', ...
                    'ObjectiveEstimate', ...
                    'ObjectiveHalfWidth', ...
                    'IsFeasible', ...
                    'MaxViolation'});
        end

        function T = archiveTable(obj)
            %ARCHIVETABLE Return the archive summary table.

            if obj.hasArchive() && ismethod(obj.Archive, 'toTable')
                T = obj.Archive.toTable();
            else
                T = obj.emptyArchiveTable();
            end
        end

        function T = batchesTable(obj)
            %BATCHESTABLE Return the archive batch-level table.

            if obj.hasArchive() && ismethod(obj.Archive, 'batchesTable')
                T = obj.Archive.batchesTable();
            else
                T = table();
            end
        end

        function T = traceTable(obj)
            %TRACETABLE Return the optimisation trace as a table.

            T = obj.Trace;
        end

        function obj = withValidationResult(obj, validationResult)
            %WITHVALIDATIONRESULT Return a copy with validation output attached.
            %
            %   This method stores validation output for reporting only. It
            %   does not modify archive records or optimisation-time
            %   estimates.

            obj.ValidationResult = validationResult;
            obj.UpdatedAt = obj.currentTimestamp();
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert the solver result to a plain MATLAB struct.

            s = struct();

            s.solverName = obj.SolverName;
            s.solverId = obj.SolverId;

            s.problemName = obj.ProblemName;
            s.problemId = obj.ProblemId;
            s.objectiveSense = obj.ObjectiveSense;

            s.hasArchive = obj.hasArchive();
            s.hasIncumbent = obj.hasIncumbent();
            s.hasValidationResult = obj.hasValidationResult();

            s.incumbentX = obj.IncumbentX;
            s.incumbentXKey = obj.IncumbentXKey;
            s.incumbentObjectiveEstimate = obj.IncumbentObjectiveEstimate;
            s.incumbentObjectiveHalfWidth = obj.IncumbentObjectiveHalfWidth;
            s.incumbentIsFeasible = obj.IncumbentIsFeasible;
            s.incumbentMaxViolation = obj.IncumbentMaxViolation;

            s.terminationStatus = obj.TerminationStatus;
            s.terminationReason = obj.TerminationReason;

            s.numIterations = obj.NumIterations;
            s.numCandidateEvaluations = obj.NumCandidateEvaluations;
            s.numReplications = obj.NumReplications;
            s.runtimeSeconds = obj.RuntimeSeconds;

            s.trace = obj.Trace;
            s.budgetSummary = obj.BudgetSummary;

            s.options = obj.Options;
            s.metadata = obj.Metadata;

            s.createdAt = obj.CreatedAt;
            s.updatedAt = obj.UpdatedAt;
        end

        function T = toTable(obj)
            %TOTABLE Return a one-row table summary of the solver result.

            T = table( ...
                string(obj.SolverName), ...
                string(obj.SolverId), ...
                string(obj.ProblemName), ...
                string(obj.ProblemId), ...
                string(obj.ObjectiveSense), ...
                string(obj.TerminationStatus), ...
                string(obj.TerminationReason), ...
                obj.NumIterations, ...
                obj.NumCandidateEvaluations, ...
                obj.NumReplications, ...
                obj.RuntimeSeconds, ...
                obj.hasArchive(), ...
                obj.hasIncumbent(), ...
                string(obj.IncumbentXKey), ...
                obj.IncumbentObjectiveEstimate, ...
                obj.IncumbentObjectiveHalfWidth, ...
                logical(obj.IncumbentIsFeasible), ...
                obj.IncumbentMaxViolation, ...
                obj.hasValidationResult(), ...
                string(obj.CreatedAt), ...
                string(obj.UpdatedAt), ...
                'VariableNames', { ...
                    'SolverName', ...
                    'SolverId', ...
                    'ProblemName', ...
                    'ProblemId', ...
                    'ObjectiveSense', ...
                    'TerminationStatus', ...
                    'TerminationReason', ...
                    'NumIterations', ...
                    'NumCandidateEvaluations', ...
                    'NumReplications', ...
                    'RuntimeSeconds', ...
                    'HasArchive', ...
                    'HasIncumbent', ...
                    'IncumbentXKey', ...
                    'IncumbentObjectiveEstimate', ...
                    'IncumbentObjectiveHalfWidth', ...
                    'IncumbentIsFeasible', ...
                    'IncumbentMaxViolation', ...
                    'HasValidationResult', ...
                    'CreatedAt', ...
                    'UpdatedAt'});
        end
    end

    methods (Access = private)
        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:SolverResult:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:SolverResult:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function name = normaliseOptionName(~, value)
            name = lower(strtrim(value));
            name = regexprep(name, '[\s_\-]', '');
        end

        function text = validateScalarText(~, value, name)
            if ischar(value)
                text = string(strtrim(value));
            elseif isstring(value) && isscalar(value)
                text = strtrim(value);
            else
                error(['SBSO:SolverResult:Invalid' name], ...
                    '%s must be a character vector or scalar string.', name);
            end

            if strlength(text) == 0
                error(['SBSO:SolverResult:Invalid' name], ...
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
                error(['SBSO:SolverResult:Invalid' name], ...
                    '%s must be empty, a character vector, or a scalar string.', name);
            end
        end

        function sense = validateObjectiveSense(obj, value)
            senseText = lower(obj.validateScalarText(value, 'ObjectiveSense'));

            switch senseText
                case {'minimize', 'minimise', 'min'}
                    sense = "minimize";

                case {'maximize', 'maximise', 'max'}
                    sense = "maximize";

                otherwise
                    error('SBSO:SolverResult:InvalidObjectiveSense', ...
                        'ObjectiveSense must be "minimize" or "maximize".');
            end
        end

        function archive = validateArchiveOrEmpty(~, value)
            if isempty(value)
                archive = [];
                return;
            end

            if ~isa(value, 'sbso.archive.EvaluationArchive')
                error('SBSO:SolverResult:InvalidArchive', ...
                    'Archive must be empty or an sbso.archive.EvaluationArchive object.');
            end

            archive = value;
        end

        function record = validateIncumbentRecordOrEmpty(~, value)
            if isempty(value)
                record = [];
                return;
            end

            if ~isa(value, 'sbso.archive.ArchiveRecord')
                error('SBSO:SolverResult:InvalidIncumbentRecord', ...
                    'IncumbentRecord must be empty or an sbso.archive.ArchiveRecord object.');
            end

            record = value;
        end

        function x = validateDecisionVectorOrEmpty(~, value, name)
            if isempty(value)
                x = [];
                return;
            end

            if ~(isnumeric(value) && isvector(value) && all(isfinite(value(:))))
                error(['SBSO:SolverResult:Invalid' name], ...
                    '%s must be empty or a finite numeric vector.', name);
            end

            x = double(value(:).');
        end

        function value = validateFiniteOrNaNScalar(~, value, name)
            if ~(isnumeric(value) && isscalar(value) && ...
                    (isnan(value) || isfinite(value)))
                error(['SBSO:SolverResult:Invalid' name], ...
                    '%s must be a finite numeric scalar or NaN.', name);
            end

            value = double(value);
        end

        function value = validateNonnegativeOrNaNScalar(~, value, name)
            if ~(isnumeric(value) && isscalar(value) && ...
                    (isnan(value) || (isfinite(value) && value >= 0)))
                error(['SBSO:SolverResult:Invalid' name], ...
                    '%s must be a nonnegative finite scalar or NaN.', name);
            end

            value = double(value);
        end

        function value = validateNonnegativeIntegerScalar(~, value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && floor(value) == value)
                error(['SBSO:SolverResult:Invalid' name], ...
                    '%s must be a finite nonnegative integer scalar.', name);
            end

            value = double(value);
        end

        function value = validateNonnegativeScalar(~, value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0)
                error(['SBSO:SolverResult:Invalid' name], ...
                    '%s must be a finite nonnegative scalar.', name);
            end

            value = double(value);
        end

        function value = validateLogicalScalar(~, value, name)
            if ~(islogical(value) && isscalar(value)) && ...
                    ~(isnumeric(value) && isscalar(value) && ...
                    isfinite(value) && ismember(value, [0 1]))
                error(['SBSO:SolverResult:Invalid' name], ...
                    '%s must be a scalar logical value.', name);
            end

            value = logical(value);
        end

        function trace = validateTrace(obj, value)
            if isempty(value)
                trace = obj.emptyTraceTable();
                return;
            end

            if ~istable(value)
                error('SBSO:SolverResult:InvalidTrace', ...
                    'Trace must be empty or a MATLAB table.');
            end

            requiredColumns = { ...
                'Iteration', ...
                'CandidateEvaluationsUsed', ...
                'OptimisationReplicationsUsed', ...
                'XKey', ...
                'ObjectiveEstimate', ...
                'ObjectiveHalfWidth', ...
                'IsFeasible', ...
                'MaxViolation'};

            missingColumns = setdiff(requiredColumns, value.Properties.VariableNames);

            if ~isempty(missingColumns)
                error('SBSO:SolverResult:InvalidTraceColumns', ...
                    'Trace table is missing one or more required columns.');
            end

            trace = value;
        end

        function s = validateBudgetSummary(~, value)
            if isempty(value)
                s = struct();
                return;
            end

            if isstruct(value)
                s = value;
                return;
            end

            if istable(value)
                s = struct();
                s.table = value;
                return;
            end

            error('SBSO:SolverResult:InvalidBudgetSummary', ...
                'BudgetSummary must be empty, a struct, or a table.');
        end

        function s = extractBudgetSummary(obj, value)
            if isempty(value)
                s = struct();
                return;
            end

            if isa(value, 'sbso.budget.BudgetController')
                if ismethod(value, 'toStruct')
                    s = value.toStruct();
                else
                    s = struct();
                end
                return;
            end

            s = obj.validateBudgetSummary(value);
        end

        function value = inferBudgetField(~, budgetSummary, fieldName)
            value = NaN;

            if isstruct(budgetSummary) && isfield(budgetSummary, fieldName)
                candidateValue = budgetSummary.(fieldName);

                if isnumeric(candidateValue) && isscalar(candidateValue) && ...
                        isfinite(candidateValue) && candidateValue >= 0 && ...
                        floor(candidateValue) == candidateValue
                    value = double(candidateValue);
                end
            end
        end

        function value = validateStruct(~, value, name)
            if ~isstruct(value)
                error(['SBSO:SolverResult:Invalid' name], ...
                    '%s must be a struct.', name);
            end
        end

        function [problemName, problemId, objectiveSense] = ...
                extractProblemSummary(obj, problem)

            if ~isa(problem, 'sbso.core.Problem')
                error('SBSO:SolverResult:InvalidProblem', ...
                    'Problem must be an sbso.core.Problem object.');
            end

            problemName = "";
            problemId = "";
            objectiveSense = "minimize";

            if isprop(problem, 'Name')
                problemName = obj.validateScalarTextOrEmpty( ...
                    problem.Name, 'ProblemName');
            end

            if isprop(problem, 'ProblemId')
                problemId = obj.validateScalarTextOrEmpty( ...
                    problem.ProblemId, 'ProblemId');
            end

            if isprop(problem, 'ObjectiveSense')
                objectiveSense = obj.validateObjectiveSense( ...
                    problem.ObjectiveSense);
            end
        end

        function [x, xKey, objectiveEstimate, objectiveHalfWidth, ...
                isFeasible, maxViolation] = extractIncumbentSummary(obj, record)

            x = [];
            xKey = "";
            objectiveEstimate = NaN;
            objectiveHalfWidth = NaN;
            isFeasible = false;
            maxViolation = NaN;

            if isprop(record, 'X')
                x = obj.validateDecisionVectorOrEmpty(record.X, 'IncumbentX');
            end

            if isprop(record, 'XKey')
                xKey = obj.validateScalarTextOrEmpty(record.XKey, 'IncumbentXKey');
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
                maxViolation = obj.nonnegativeScalarOrNaN( ...
                    record.maxViolation());
            end
        end

        function T = emptyTraceTable(~)
            T = table( ...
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

        function T = emptyArchiveTable(~)
            T = table( ...
                strings(0, 1), ...
                strings(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                false(0, 1), ...
                zeros(0, 1), ...
                strings(0, 1), ...
                strings(0, 1), ...
                strings(0, 1), ...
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

        function T = emptyIncumbentTable(~)
            T = table( ...
                strings(0, 1), ...
                strings(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                false(0, 1), ...
                zeros(0, 1), ...
                'VariableNames', { ...
                    'XKey', ...
                    'X', ...
                    'ObjectiveEstimate', ...
                    'ObjectiveHalfWidth', ...
                    'IsFeasible', ...
                    'MaxViolation'});
        end

        function value = scalarOrNaN(~, x)
            if isnumeric(x) && ~isempty(x) && isfinite(x(1))
                value = double(x(1));
            else
                value = NaN;
            end
        end

        function value = nonnegativeScalarOrNaN(~, x)
            if isnumeric(x) && ~isempty(x) && isfinite(x(1)) && x(1) >= 0
                value = double(x(1));
            else
                value = NaN;
            end
        end

        function id = generateSolverId(~, solverName)
            cleanName = char(lower(string(solverName)));
            cleanName = regexprep(cleanName, '[^a-z0-9]+', '_');
            cleanName = regexprep(cleanName, '^_+|_+$', '');

            if isempty(cleanName)
                cleanName = 'solver';
            end

            timestamp = string(datetime( ...
                'now', ...
                'Format', 'yyyyMMdd''T''HHmmssSSS'));

            id = string([cleanName '_' char(timestamp)]);
        end

        function text = vectorToText(~, x)
            if isempty(x)
                text = "";
                return;
            end

            parts = arrayfun(@(v) sprintf('%.17g', v), ...
                x(:).', 'UniformOutput', false);

            text = ['[' strjoin(parts, ' ') ']'];
        end

        function timestamp = currentTimestamp(~)
            timestamp = string(datetime( ...
                'now', ...
                'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSS'));
        end
    end
end
