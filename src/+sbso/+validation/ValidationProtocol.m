classdef ValidationProtocol < handle
    %VALIDATIONPROTOCOL Post-optimisation validation protocol.
    %
    %   ValidationProtocol re-evaluates one or more candidate decisions
    %   through sbso.core.EvaluationOracle. It is deliberately separate from
    %   optimisation solvers: optimisation-time estimates are used for search,
    %   while validation-time estimates are used for final reporting.
    %
    %   A separate problem or oracle does not by itself provide a disjoint
    %   random-number schedule. Studies requiring separate validation
    %   randomness must configure or check nonoverlapping RNG allocations.
    %   Intentional common random numbers are a distinct study design choice.
    %
    %   With one predetermined candidate, validation assesses a fixed
    %   recommendation. With a shortlist, validation estimates are also used
    %   to select the reported candidate. The selected estimate is therefore
    %   selection-affected, and its half-width is a per-candidate uncertainty
    %   summary that does not account for the selection event.
    %
    %   Basic usage:
    %
    %       protocol = sbso.validation.ValidationProtocol( ...
    %           'NumValidationReplications', 100, ...
    %           'ShortlistSize', 1, ...
    %           'CandidateSource', 'incumbent');
    %
    %       validationResult = protocol.validate(problem, solverResult);
    %
    %       validationResult = protocol.validateCandidates(problem, X);

    properties (SetAccess = private)
        Name
        ProtocolId
        NumValidationReplications
        MaxValidationReplications
        ShortlistSize
        CandidateSource
        SelectionRule
        AllowDiagnosticFallback
        Metadata
        CreatedAt
        UpdatedAt
    end

    methods
        function obj = ValidationProtocol(varargin)
            %VALIDATIONPROTOCOL Construct a validation protocol.

            options = sbso.validation.ValidationProtocol.parseConstructorInputs(varargin{:});

            obj.Name = options.Name;
            obj.ProtocolId = options.ProtocolId;
            obj.NumValidationReplications = options.NumValidationReplications;
            obj.MaxValidationReplications = options.MaxValidationReplications;
            obj.ShortlistSize = options.ShortlistSize;
            obj.CandidateSource = options.CandidateSource;
            obj.SelectionRule = options.SelectionRule;
            obj.AllowDiagnosticFallback = options.AllowDiagnosticFallback;
            obj.Metadata = options.Metadata;

            obj.CreatedAt = sbso.validation.ValidationProtocol.currentTimestamp();
            obj.UpdatedAt = obj.CreatedAt;
        end

        function result = validate(obj, problem, source)
            %VALIDATE Validate candidates selected from a solver result/source.
            %
            %   result = protocol.validate(problem, solverResult)
            %
            %   Supported source types:
            %       sbso.core.SolverResult
            %       numeric candidate matrix
            %       table with X column
            %       archive/result objects exposing toTable, archiveTable,
            %       or incumbentTable.

            problem = obj.validateProblem(problem);

            if isnumeric(source)
                result = obj.validateCandidates(problem, source);
                return;
            end

            X = obj.candidatesFromSource(source, problem);

            if isempty(X)
                result = obj.emptyResult( ...
                    problem, ...
                    "no-candidate", ...
                    "No validation candidate could be extracted from the supplied source.");
                return;
            end

            result = obj.validateCandidates(problem, X);
        end

        function result = validateCandidates(obj, problem, X)
            %VALIDATECANDIDATES Validate an explicit numeric candidate matrix.
            %
            %   X must be an n-by-d numeric matrix. Each row is one candidate.

            problem = obj.validateProblem(problem);
            X = obj.validateCandidateMatrix(X);

            numCandidates = size(X, 1);

            if numCandidates == 0
                result = obj.emptyResult( ...
                    problem, ...
                    "no-candidate", ...
                    "No validation candidate was supplied.");
                return;
            end

            totalRequired = numCandidates * obj.NumValidationReplications;

            if totalRequired > obj.MaxValidationReplications
                error('SBSO:ValidationProtocol:ValidationBudgetExceeded', ...
                    ['Validation requires %g replications, but ', ...
                     'MaxValidationReplications is %g.'], ...
                    totalRequired, obj.MaxValidationReplications);
            end

            oracle = problem.createEvaluationOracle();

            candidateTable = table();
            evaluationResults = cell(1, numCandidates);

            for i = 1:numCandidates
                x = X(i, :);

                evaluationResult = oracle.evaluate( ...
                    x, ...
                    obj.NumValidationReplications);
                evaluationResults{i} = evaluationResult;

                row = obj.evaluationResultRow(evaluationResult, i);
                candidateTable = obj.appendTableRow(candidateTable, row);
            end

            selectedIndex = obj.selectValidatedCandidate(candidateTable, problem);

            status = "completed";
            reason = "Validation completed.";

            if selectedIndex == 0
                status = "no-valid-selected-candidate";
                reason = ...
                    "Validation completed, but no selected candidate satisfied the configured selection rule.";
            end

            result = sbso.validation.ValidationResult( ...
                'ProtocolName', obj.Name, ...
                'ProtocolId', obj.ProtocolId, ...
                'ProblemName', obj.problemText(problem, 'Name'), ...
                'ProblemId', obj.problemText(problem, 'ProblemId'), ...
                'ObjectiveSense', obj.problemText(problem, 'ObjectiveSense'), ...
                'Status', status, ...
                'Reason', reason, ...
                'NumValidationReplicationsPerCandidate', ...
                    obj.NumValidationReplications, ...
                'TotalValidationReplications', totalRequired, ...
                'SelectedCandidateIndex', selectedIndex, ...
                'CandidateTable', candidateTable, ...
                'EvaluationResults', evaluationResults, ...
                'Metadata', obj.resultMetadata());

            obj.UpdatedAt = sbso.validation.ValidationProtocol.currentTimestamp();
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert protocol configuration to struct.

            s = struct();
            s.Name = obj.Name;
            s.ProtocolId = obj.ProtocolId;
            s.NumValidationReplications = obj.NumValidationReplications;
            s.MaxValidationReplications = obj.MaxValidationReplications;
            s.ShortlistSize = obj.ShortlistSize;
            s.CandidateSource = obj.CandidateSource;
            s.SelectionRule = obj.SelectionRule;
            s.AllowDiagnosticFallback = obj.AllowDiagnosticFallback;
            s.Metadata = obj.Metadata;
            s.CreatedAt = obj.CreatedAt;
            s.UpdatedAt = obj.UpdatedAt;
        end

        function T = toTable(obj)
            %TOTABLE Convert protocol configuration to one-row table.

            T = table( ...
                string(obj.Name), ...
                string(obj.ProtocolId), ...
                double(obj.NumValidationReplications), ...
                double(obj.MaxValidationReplications), ...
                double(obj.ShortlistSize), ...
                string(obj.CandidateSource), ...
                string(obj.SelectionRule), ...
                logical(obj.AllowDiagnosticFallback), ...
                string(obj.CreatedAt), ...
                string(obj.UpdatedAt), ...
                'VariableNames', { ...
                    'Name', ...
                    'ProtocolId', ...
                    'NumValidationReplications', ...
                    'MaxValidationReplications', ...
                    'ShortlistSize', ...
                    'CandidateSource', ...
                    'SelectionRule', ...
                    'AllowDiagnosticFallback', ...
                    'CreatedAt', ...
                    'UpdatedAt'});
        end
    end

    methods (Access = private)
        function problem = validateProblem(~, problem)
            if ~isa(problem, 'sbso.core.Problem')
                error('SBSO:ValidationProtocol:InvalidProblem', ...
                    'problem must be an sbso.core.Problem object.');
            end
        end

        function X = validateCandidateMatrix(~, X)
            if ~(isnumeric(X) && ismatrix(X))
                error('SBSO:ValidationProtocol:InvalidCandidateMatrix', ...
                    'Candidate matrix must be a numeric matrix.');
            end

            X = double(X);

            if isempty(X)
                X = zeros(0, 0);
                return;
            end

            if any(~isfinite(X(:)))
                error('SBSO:ValidationProtocol:InvalidCandidateMatrix', ...
                    'Candidate matrix must contain only finite numeric values.');
            end

        end

        function result = emptyResult(obj, problem, status, reason)
            result = sbso.validation.ValidationResult( ...
                'ProtocolName', obj.Name, ...
                'ProtocolId', obj.ProtocolId, ...
                'ProblemName', obj.problemText(problem, 'Name'), ...
                'ProblemId', obj.problemText(problem, 'ProblemId'), ...
                'ObjectiveSense', obj.problemText(problem, 'ObjectiveSense'), ...
                'Status', status, ...
                'Reason', reason, ...
                'NumValidationReplicationsPerCandidate', ...
                    obj.NumValidationReplications, ...
                'TotalValidationReplications', 0, ...
                'SelectedCandidateIndex', 0, ...
                'CandidateTable', table(), ...
                'Metadata', obj.resultMetadata());
        end

        function metadata = resultMetadata(obj)
            metadata = obj.Metadata;
            metadata.protocolClass = string(class(obj));
            metadata.protocolName = obj.Name;
            metadata.protocolId = obj.ProtocolId;
            metadata.numValidationReplications = obj.NumValidationReplications;
            metadata.maxValidationReplications = obj.MaxValidationReplications;
            metadata.shortlistSize = obj.ShortlistSize;
            metadata.candidateSource = obj.CandidateSource;
            metadata.selectionRule = obj.SelectionRule;
            metadata.allowDiagnosticFallback = obj.AllowDiagnosticFallback;
        end

        function X = candidatesFromSource(obj, source, problem)
            X = zeros(0, 0);

            sourceMode = lower(string(obj.CandidateSource));

            switch sourceMode
                case {"incumbent", "single-incumbent"}
                    X = obj.incumbentCandidate(source);

                case {"archive-top-k", "top-k", "shortlist"}
                    X = obj.archiveShortlistCandidates(source, problem);

                case {"all-archive", "archive-all"}
                    X = obj.allArchiveCandidates(source);

                otherwise
                    error('SBSO:ValidationProtocol:UnknownCandidateSource', ...
                        'Unsupported CandidateSource: %s.', obj.CandidateSource);
            end
        end

        function X = incumbentCandidate(obj, source)
            X = zeros(0, 0);

            T = table();
            sourceIsTable = istable(source);
            if sourceIsTable
                T = source;
            end

            if ~sourceIsTable && ismethod(source, 'incumbentTable')
                try
                    T = source.incumbentTable();
                catch cause
                    obj.throwCandidateSourceAccessError( ...
                        source, 'incumbentTable', cause);
                end
                obj.requireCandidateTable(T, source, 'incumbentTable');
            end

            if ~sourceIsTable && (isempty(T) || height(T) == 0)
                if isprop(source, 'IncumbentRecord')
                    try
                        incumbentRecord = source.IncumbentRecord;
                        if ~isempty(incumbentRecord)
                            T = incumbentRecord.toTable();
                        end
                    catch cause
                        obj.throwCandidateSourceAccessError( ...
                            source, 'IncumbentRecord.toTable', cause);
                    end
                    obj.requireCandidateTable( ...
                        T, source, 'IncumbentRecord.toTable');
                end
            end

            if ~sourceIsTable && (isempty(T) || height(T) == 0)
                if ismethod(source, 'toTable')
                    try
                        T = source.toTable();
                    catch cause
                        obj.throwCandidateSourceAccessError( ...
                            source, 'toTable', cause);
                    end
                    obj.requireCandidateTable(T, source, 'toTable');
                end
            end

            if isempty(T) || height(T) == 0
                return;
            end

            try
                X = obj.rowDecision(T(1, :));
            catch cause
                obj.throwInvalidCandidateDecision( ...
                    source, 'incumbent', 1, cause);
            end
        end

        function X = archiveShortlistCandidates(obj, source, problem)
            X = zeros(0, 0);

            T = obj.sourceArchiveTable(source);

            if isempty(T) || height(T) == 0
                if obj.AllowDiagnosticFallback
                    X = obj.incumbentCandidate(source);
                end
                return;
            end

            rowIndices = obj.orderedRows(T, problem, obj.SelectionRule, ...
                obj.AllowDiagnosticFallback);

            if isempty(rowIndices)
                return;
            end

            rowIndices = rowIndices(1:min(obj.ShortlistSize, numel(rowIndices)));

            for i = 1:numel(rowIndices)
                rowIndex = rowIndices(i);
                try
                    x = obj.rowDecision(T(rowIndex, :));
                catch cause
                    obj.throwInvalidCandidateDecision( ...
                        source, 'archive', rowIndex, cause);
                end
                X = obj.appendCandidate( ...
                    X, x, source, 'archive', rowIndex);
            end
        end

        function X = allArchiveCandidates(obj, source)
            X = zeros(0, 0);

            T = obj.sourceArchiveTable(source);

            if isempty(T) || height(T) == 0
                return;
            end

            for i = 1:height(T)
                try
                    x = obj.rowDecision(T(i, :));
                catch cause
                    obj.throwInvalidCandidateDecision( ...
                        source, 'archive', i, cause);
                end
                X = obj.appendCandidate(X, x, source, 'archive', i);
            end
        end

        function T = sourceArchiveTable(obj, source)
            T = table();

            if istable(source)
                T = source;
                return;
            end

            if ismethod(source, 'archiveTable')
                try
                    T = source.archiveTable();
                catch cause
                    obj.throwCandidateSourceAccessError( ...
                        source, 'archiveTable', cause);
                end
                obj.requireCandidateTable(T, source, 'archiveTable');
                return;
            end

            if isprop(source, 'Archive')
                try
                    archive = source.Archive;
                    if ~isempty(archive)
                        T = archive.toTable();
                    end
                catch cause
                    obj.throwCandidateSourceAccessError( ...
                        source, 'Archive.toTable', cause);
                end
                if ~isempty(archive)
                    obj.requireCandidateTable(T, source, 'Archive.toTable');
                    return;
                end
            end

            if ismethod(source, 'toTable')
                try
                    T = source.toTable();
                catch cause
                    obj.throwCandidateSourceAccessError( ...
                        source, 'toTable', cause);
                end
                obj.requireCandidateTable(T, source, 'toTable');
                return;
            end
        end

        function row = evaluationResultRow(obj, evaluationResult, candidateIndex)
            try
                row = evaluationResult.toTable();
            catch
                row = table();
            end

            if isempty(row) || height(row) == 0
                row = table();
            elseif height(row) > 1
                row = row(1, :);
            end

            row = obj.ensureColumn(row, 'CandidateIndex', candidateIndex);
            row = obj.ensureColumn(row, 'ValidationReplications', ...
                obj.NumValidationReplications);
            row = obj.ensureColumn(row, 'ValidationPhase', "validation");

            if ~ismember('ObjectiveEstimate', row.Properties.VariableNames)
                row.ObjectiveEstimate = NaN;
            end

            if ~ismember('ObjectiveHalfWidth', row.Properties.VariableNames)
                row.ObjectiveHalfWidth = NaN;
            end

            if ~ismember('IsFeasible', row.Properties.VariableNames)
                row.IsFeasible = true;
            end

            if ~ismember('MaxViolation', row.Properties.VariableNames)
                row.MaxViolation = 0;
            end
        end

        function row = ensureColumn(~, row, columnName, value)
            if ismember(columnName, row.Properties.VariableNames)
                return;
            end

            if isstring(value) || ischar(value)
                row.(columnName) = string(value);
            elseif islogical(value)
                row.(columnName) = logical(value);
            else
                row.(columnName) = double(value);
            end
        end

        function T = appendTableRow(~, T, row)
            if isempty(T) || height(T) == 0
                T = row;
                return;
            end

            allNames = union(T.Properties.VariableNames, ...
                row.Properties.VariableNames, 'stable');

            T = sbso.validation.ValidationProtocol.addMissingColumnsLike( ...
                T, row, allNames);

            row = sbso.validation.ValidationProtocol.addMissingColumnsLike( ...
                row, T, allNames);

            T = T(:, allNames);
            row = row(:, allNames);

            T = [T; row]; %#ok<AGROW>
        end

        function selectedIndex = selectValidatedCandidate(obj, T, problem)
            selectedIndex = 0;

            if isempty(T) || height(T) == 0
                return;
            end

            rowIndices = obj.orderedRows(T, problem, obj.SelectionRule, ...
                obj.AllowDiagnosticFallback);

            if isempty(rowIndices)
                return;
            end

            selectedIndex = rowIndices(1);
        end

        function rowIndices = orderedRows(obj, T, problem, rule, allowFallback)
            rowIndices = [];

            n = height(T);

            if n == 0
                return;
            end

            rule = lower(string(rule));

            objective = obj.tableNumericColumn(T, 'ObjectiveEstimate', NaN(n, 1));
            violation = obj.tableNumericColumn(T, 'MaxViolation', zeros(n, 1));
            feasible = obj.tableLogicalColumn(T, 'IsFeasible', true(n, 1));

            objectiveSort = obj.objectiveSortValue(objective, problem);

            violationSort = double(violation(:));
            violationSort(~isfinite(violationSort)) = Inf;
            violationSort = max(violationSort, 0);

            switch rule
                case "feasible-min-objective"
                    candidateMask = feasible(:);

                    if ~any(candidateMask)
                        if allowFallback
                            candidateMask = true(n, 1);
                            primary = violationSort;
                            secondary = objectiveSort;
                        else
                            return;
                        end
                    else
                        primary = objectiveSort;
                        secondary = violationSort;
                    end

                case "min-objective"
                    candidateMask = true(n, 1);
                    primary = objectiveSort;
                    secondary = violationSort;

                case "least-violating"
                    candidateMask = true(n, 1);
                    primary = violationSort;
                    secondary = objectiveSort;

                otherwise
                    error('SBSO:ValidationProtocol:UnknownSelectionRule', ...
                        'Unsupported SelectionRule: %s.', rule);
            end

            primary(~isfinite(primary)) = Inf;
            secondary(~isfinite(secondary)) = Inf;

            idx = find(candidateMask);
            orderingMatrix = [primary(idx), secondary(idx), idx(:)];
            [~, order] = sortrows(orderingMatrix, [1 2 3]);

            rowIndices = idx(order);
        end

        function values = objectiveSortValue(obj, objective, problem)
            objective = double(objective(:));

            sense = lower(string(obj.problemText(problem, 'ObjectiveSense')));

            switch sense
                case {"maximize", "maximise", "max"}
                    values = -objective;

                otherwise
                    values = objective;
            end

            values(~isfinite(values)) = Inf;
        end

        function x = rowDecision(~, row)
            if ~istable(row) || height(row) ~= 1
                error('SBSO:ValidationProtocol:InvalidRow', ...
                    'Input row must be a one-row table.');
            end

            if ismember('X', row.Properties.VariableNames)
                raw = row.X(1);
            elseif ismember('IncumbentX', row.Properties.VariableNames)
                raw = row.IncumbentX(1);
            else
                error('SBSO:ValidationProtocol:MissingDecisionColumn', ...
                    'Input table must contain an X or IncumbentX column.');
            end

            if iscell(raw)
                raw = raw{1};
            end

            if isnumeric(raw)
                if isempty(raw)
                    error('SBSO:ValidationProtocol:EmptyDecision', ...
                        'Candidate decision vectors must not be empty.');
                end
                x = reshape(double(raw), 1, []);
                return;
            end

            text = string(raw);
            text = regexprep(text, '[\[\],;]', ' ');
            values = sscanf(char(text), '%f');

            if isempty(values)
                error('SBSO:ValidationProtocol:InvalidDecisionText', ...
                    'Could not parse decision vector from table row.');
            end

            x = reshape(double(values), 1, []);
        end

        function X = appendCandidate(~, X, x, source, sourceName, rowIndex)
            x = reshape(double(x), 1, []);

            if isempty(X)
                X = x;
                return;
            end

            if numel(x) ~= size(X, 2)
                error('SBSO:ValidationProtocol:InconsistentCandidateDimension', ...
                    ['Candidate row %d from %s source %s has dimension %d; ' ...
                    'the established candidate dimension is %d.'], ...
                    rowIndex, sourceName, class(source), numel(x), size(X, 2));
            end

            X(end + 1, :) = x; %#ok<AGROW>
        end

        function requireCandidateTable(~, value, source, accessorName)
            if ~istable(value)
                error('SBSO:ValidationProtocol:InvalidCandidateSourceData', ...
                    '%s on source %s must return a table.', ...
                    accessorName, class(source));
            end
        end

        function throwCandidateSourceAccessError( ...
                ~, source, accessorName, cause)
            failure = MException( ...
                'SBSO:ValidationProtocol:CandidateSourceAccessFailed', ...
                '%s failed for candidate source %s.', ...
                accessorName, class(source));
            failure = addCause(failure, cause);
            throwAsCaller(failure);
        end

        function throwInvalidCandidateDecision( ...
                ~, source, sourceName, rowIndex, cause)
            failure = MException( ...
                'SBSO:ValidationProtocol:InvalidCandidateDecision', ...
                'Candidate row %d from %s source %s is invalid.', ...
                rowIndex, sourceName, class(source));
            failure = addCause(failure, cause);
            throwAsCaller(failure);
        end

        function values = tableNumericColumn(~, T, columnName, defaultValue)
            if ismember(columnName, T.Properties.VariableNames)
                values = T.(columnName);
            else
                values = defaultValue;
            end

            if iscell(values)
                values = cellfun(@double, values);
            end

            values = double(values(:));
        end

        function values = tableLogicalColumn(~, T, columnName, defaultValue)
            if ismember(columnName, T.Properties.VariableNames)
                values = T.(columnName);
            else
                values = defaultValue;
            end

            values = logical(values(:));
        end

        function text = problemText(~, problem, propertyName)
            if isprop(problem, propertyName)
                text = string(problem.(propertyName));
            else
                text = "";
            end
        end
    end

    methods (Static, Access = private)
        function options = parseConstructorInputs(varargin)
            options = struct();
            options.Name = "ValidationProtocol";
            options.ProtocolId = ...
                sbso.validation.ValidationProtocol.makeId("validationprotocol");
            options.NumValidationReplications = 100;
            options.MaxValidationReplications = Inf;
            options.ShortlistSize = 1;
            options.CandidateSource = "incumbent";
            options.SelectionRule = "feasible-min-objective";
            options.AllowDiagnosticFallback = true;
            options.Metadata = struct();

            if mod(numel(varargin), 2) ~= 0
                error('SBSO:ValidationProtocol:InvalidNameValuePairs', ...
                    'Arguments must be provided as name-value pairs.');
            end

            for k = 1:2:numel(varargin)
                name = sbso.validation.ValidationProtocol.validateOptionName(varargin{k});
                value = varargin{k + 1};

                switch sbso.validation.ValidationProtocol.normaliseName(name)
                    case 'name'
                        options.Name = ...
                            sbso.validation.ValidationProtocol.validateText(value, 'Name');

                    case 'protocolid'
                        options.ProtocolId = ...
                            sbso.validation.ValidationProtocol.validateTextOrEmpty(value, 'ProtocolId');

                    case {'numvalidationreplications', ...
                          'validationreplications', ...
                          'numreplications', ...
                          'nval'}
                        options.NumValidationReplications = ...
                            sbso.validation.ValidationProtocol.validatePositiveInteger( ...
                            value, 'NumValidationReplications');

                    case {'maxvalidationreplications', ...
                          'validationbudget', ...
                          'maxreplications'}
                        options.MaxValidationReplications = ...
                            sbso.validation.ValidationProtocol.validateNonnegativeIntegerOrInf( ...
                            value, 'MaxValidationReplications');

                    case {'shortlistsize', 'topk', 'numcandidates'}
                        options.ShortlistSize = ...
                            sbso.validation.ValidationProtocol.validatePositiveInteger( ...
                            value, 'ShortlistSize');

                    case {'candidatesource', 'source'}
                        options.CandidateSource = ...
                            sbso.validation.ValidationProtocol.validateCandidateSource(value);

                    case {'selectionrule', 'incumbentrule'}
                        options.SelectionRule = ...
                            sbso.validation.ValidationProtocol.validateSelectionRule(value);

                    case {'allowdiagnosticfallback', 'diagnosticfallback'}
                        options.AllowDiagnosticFallback = ...
                            sbso.validation.ValidationProtocol.validateLogical( ...
                            value, 'AllowDiagnosticFallback');

                    case 'metadata'
                        if ~isstruct(value)
                            error('SBSO:ValidationProtocol:InvalidMetadata', ...
                                'Metadata must be a struct.');
                        end
                        options.Metadata = value;

                    otherwise
                        error('SBSO:ValidationProtocol:UnknownOption', ...
                            'Unknown ValidationProtocol option: %s.', name);
                end
            end

            if options.NumValidationReplications > options.MaxValidationReplications
                error('SBSO:ValidationProtocol:InvalidValidationBudget', ...
                    ['NumValidationReplications cannot exceed ', ...
                     'MaxValidationReplications.']);
            end

            shortlistSources = ["archive-top-k", "top-k", "shortlist"];
            if any(string(options.CandidateSource) == shortlistSources) && ...
                    options.ShortlistSize * options.NumValidationReplications > ...
                    options.MaxValidationReplications
                error('SBSO:ValidationProtocol:InvalidValidationBudget', ...
                    ['ShortlistSize times NumValidationReplications ', ...
                     'cannot exceed MaxValidationReplications for shortlist validation.']);
            end
        end

        function T = addMissingColumnsLike(T, referenceTable, allNames)
            for i = 1:numel(allNames)
                name = allNames{i};

                if ismember(name, T.Properties.VariableNames)
                    continue;
                end

                if ismember(name, referenceTable.Properties.VariableNames)
                    referenceColumn = referenceTable.(name);
                    T.(name) = ...
                        sbso.validation.ValidationProtocol.defaultColumnLike( ...
                        referenceColumn, height(T));
                else
                    T.(name) = strings(height(T), 1);
                end
            end

            T = T(:, allNames);
        end

        function column = defaultColumnLike(referenceColumn, n)
            columnWidth = size(referenceColumn, 2);

            if isnumeric(referenceColumn)
                column = NaN(n, columnWidth);
            elseif islogical(referenceColumn)
                column = false(n, columnWidth);
            elseif isstring(referenceColumn)
                column = strings(n, columnWidth);
            elseif iscell(referenceColumn)
                column = cell(n, columnWidth);
            elseif isa(referenceColumn, 'datetime')
                column = NaT(n, columnWidth);
            elseif isa(referenceColumn, 'duration')
                column = seconds(NaN(n, columnWidth));
            elseif iscategorical(referenceColumn)
                column = categorical(repmat(missing, n, columnWidth));
            else
                column = strings(n, columnWidth);
            end
        end

        function name = validateOptionName(value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:ValidationProtocol:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:ValidationProtocol:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            name = strtrim(value);
        end

        function name = normaliseName(value)
            name = lower(strtrim(value));
            name = regexprep(name, '[\s_\-]', '');
        end

        function text = validateText(value, name)
            if ischar(value)
                text = string(strtrim(value));
            elseif isstring(value) && isscalar(value)
                text = strtrim(value);
            else
                error(['SBSO:ValidationProtocol:Invalid' name], ...
                    '%s must be a character vector or scalar string.', name);
            end

            if strlength(text) == 0
                error(['SBSO:ValidationProtocol:Invalid' name], ...
                    '%s must be nonempty.', name);
            end
        end

        function text = validateTextOrEmpty(value, name)
            if isempty(value)
                text = "";
                return;
            end

            if ischar(value)
                text = string(strtrim(value));
            elseif isstring(value) && isscalar(value)
                text = strtrim(value);
            else
                error(['SBSO:ValidationProtocol:Invalid' name], ...
                    '%s must be empty, a character vector, or scalar string.', name);
            end
        end

        function value = validatePositiveInteger(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 1 && floor(value) == value)
                error(['SBSO:ValidationProtocol:Invalid' name], ...
                    '%s must be a positive integer scalar.', name);
            end

            value = double(value);
        end

        function value = validateNonnegativeIntegerOrInf(value, name)
            if ~(isnumeric(value) && isscalar(value) && value >= 0 && ...
                    (isinf(value) || (isfinite(value) && floor(value) == value)))
                error(['SBSO:ValidationProtocol:Invalid' name], ...
                    '%s must be a nonnegative integer scalar or Inf.', name);
            end

            value = double(value);
        end

        function value = validateLogical(value, name)
            if islogical(value) && isscalar(value)
                value = logical(value);
                return;
            end

            if isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    (value == 0 || value == 1)
                value = logical(value);
                return;
            end

            error(['SBSO:ValidationProtocol:Invalid' name], ...
                '%s must be a scalar logical value.', name);
        end

        function value = validateCandidateSource(value)
            value = sbso.validation.ValidationProtocol.validateText( ...
                value, 'CandidateSource');

            valid = ["incumbent", ...
                     "single-incumbent", ...
                     "archive-top-k", ...
                     "top-k", ...
                     "shortlist", ...
                     "all-archive", ...
                     "archive-all"];

            if ~any(lower(value) == valid)
                error('SBSO:ValidationProtocol:InvalidCandidateSource', ...
                    'Unsupported CandidateSource: %s.', value);
            end

            value = lower(value);
        end

        function value = validateSelectionRule(value)
            value = sbso.validation.ValidationProtocol.validateText( ...
                value, 'SelectionRule');

            valid = ["feasible-min-objective", ...
                     "min-objective", ...
                     "least-violating"];

            if ~any(lower(value) == valid)
                error('SBSO:ValidationProtocol:InvalidSelectionRule', ...
                    'Unsupported SelectionRule: %s.', value);
            end

            value = lower(value);
        end

        function id = makeId(prefix)
            timestamp = char(datetime( ...
                'now', ...
                'Format', 'yyyyMMdd''T''HHmmssSSS'));
            id = string(prefix) + "_" + string(timestamp);
        end

        function timestamp = currentTimestamp()
            timestamp = string(datetime( ...
                'now', ...
                'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSS'));
        end
    end
end
