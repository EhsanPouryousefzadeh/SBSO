classdef ValidationResult
    %VALIDATIONRESULT Result container for post-optimisation validation.
    %
    %   ValidationResult stores validation-phase estimates, feasibility
    %   diagnostics, budget usage, selected validated candidate information,
    %   and metadata. It is intentionally passive: validation execution is
    %   handled by sbso.validation.ValidationProtocol.

    properties (SetAccess = private)
        ProtocolName
        ProtocolId
        ProblemName
        ProblemId
        ObjectiveSense

        Status
        Reason

        NumCandidatesValidated
        NumValidationReplicationsPerCandidate
        TotalValidationReplications

        SelectedCandidateIndex
        SelectedXKey
        SelectedObjectiveEstimate
        SelectedObjectiveHalfWidth
        SelectedIsFeasible
        SelectedMaxViolation

        CandidateTable

        Metadata
        CreatedAt
        UpdatedAt
    end

    methods
        function obj = ValidationResult(varargin)
            %VALIDATIONRESULT Construct a validation result container.
            %
            %   result = sbso.validation.ValidationResult(...)
            %
            %   Name-value options:
            %       ProtocolName
            %       ProtocolId
            %       ProblemName
            %       ProblemId
            %       ObjectiveSense
            %       Status
            %       Reason
            %       NumValidationReplicationsPerCandidate
            %       TotalValidationReplications
            %       SelectedCandidateIndex
            %       CandidateTable
            %       Metadata

            options = sbso.validation.ValidationResult.parseConstructorInputs(varargin{:});

            obj.ProtocolName = options.ProtocolName;
            obj.ProtocolId = options.ProtocolId;
            obj.ProblemName = options.ProblemName;
            obj.ProblemId = options.ProblemId;
            obj.ObjectiveSense = options.ObjectiveSense;

            obj.Status = options.Status;
            obj.Reason = options.Reason;

            obj.NumValidationReplicationsPerCandidate = ...
                options.NumValidationReplicationsPerCandidate;
            obj.TotalValidationReplications = options.TotalValidationReplications;

            obj.CandidateTable = options.CandidateTable;
            obj.NumCandidatesValidated = height(obj.CandidateTable);

            obj.SelectedCandidateIndex = options.SelectedCandidateIndex;
            obj.Metadata = options.Metadata;

            obj.CreatedAt = sbso.validation.ValidationResult.currentTimestamp();
            obj.UpdatedAt = obj.CreatedAt;

            obj = obj.populateSelectedSummary();
        end

        function T = toTable(obj)
            %TOTABLE Return one-row summary table.

            T = table( ...
                string(obj.ProtocolName), ...
                string(obj.ProtocolId), ...
                string(obj.ProblemName), ...
                string(obj.ProblemId), ...
                string(obj.ObjectiveSense), ...
                string(obj.Status), ...
                string(obj.Reason), ...
                double(obj.NumCandidatesValidated), ...
                double(obj.NumValidationReplicationsPerCandidate), ...
                double(obj.TotalValidationReplications), ...
                double(obj.SelectedCandidateIndex), ...
                string(obj.SelectedXKey), ...
                double(obj.SelectedObjectiveEstimate), ...
                double(obj.SelectedObjectiveHalfWidth), ...
                logical(obj.SelectedIsFeasible), ...
                double(obj.SelectedMaxViolation), ...
                string(obj.CreatedAt), ...
                string(obj.UpdatedAt), ...
                'VariableNames', { ...
                    'ProtocolName', ...
                    'ProtocolId', ...
                    'ProblemName', ...
                    'ProblemId', ...
                    'ObjectiveSense', ...
                    'Status', ...
                    'Reason', ...
                    'NumCandidatesValidated', ...
                    'NumValidationReplicationsPerCandidate', ...
                    'TotalValidationReplications', ...
                    'SelectedCandidateIndex', ...
                    'SelectedXKey', ...
                    'SelectedObjectiveEstimate', ...
                    'SelectedObjectiveHalfWidth', ...
                    'SelectedIsFeasible', ...
                    'SelectedMaxViolation', ...
                    'CreatedAt', ...
                    'UpdatedAt'});
        end

        function T = candidateTable(obj)
            %CANDIDATETABLE Return validation candidate-level table.

            T = obj.CandidateTable;
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert result to scalar struct.

            s = struct();
            s.ProtocolName = obj.ProtocolName;
            s.ProtocolId = obj.ProtocolId;
            s.ProblemName = obj.ProblemName;
            s.ProblemId = obj.ProblemId;
            s.ObjectiveSense = obj.ObjectiveSense;
            s.Status = obj.Status;
            s.Reason = obj.Reason;
            s.NumCandidatesValidated = obj.NumCandidatesValidated;
            s.NumValidationReplicationsPerCandidate = ...
                obj.NumValidationReplicationsPerCandidate;
            s.TotalValidationReplications = obj.TotalValidationReplications;
            s.SelectedCandidateIndex = obj.SelectedCandidateIndex;
            s.SelectedXKey = obj.SelectedXKey;
            s.SelectedObjectiveEstimate = obj.SelectedObjectiveEstimate;
            s.SelectedObjectiveHalfWidth = obj.SelectedObjectiveHalfWidth;
            s.SelectedIsFeasible = obj.SelectedIsFeasible;
            s.SelectedMaxViolation = obj.SelectedMaxViolation;
            s.CandidateTable = obj.CandidateTable;
            s.Metadata = obj.Metadata;
            s.CreatedAt = obj.CreatedAt;
            s.UpdatedAt = obj.UpdatedAt;
        end
    end

    methods (Access = private)
        function obj = populateSelectedSummary(obj)
            obj.SelectedXKey = "";
            obj.SelectedObjectiveEstimate = NaN;
            obj.SelectedObjectiveHalfWidth = NaN;
            obj.SelectedIsFeasible = false;
            obj.SelectedMaxViolation = NaN;

            if isempty(obj.CandidateTable) || height(obj.CandidateTable) == 0
                obj.SelectedCandidateIndex = 0;
                return;
            end

            if obj.SelectedCandidateIndex < 1 || ...
                    obj.SelectedCandidateIndex > height(obj.CandidateTable)
                obj.SelectedCandidateIndex = 0;
                return;
            end

            T = obj.CandidateTable;
            i = obj.SelectedCandidateIndex;

            if ismember('XKey', T.Properties.VariableNames)
                obj.SelectedXKey = string(T.XKey(i));
            end

            if ismember('ObjectiveEstimate', T.Properties.VariableNames)
                obj.SelectedObjectiveEstimate = double(T.ObjectiveEstimate(i));
            end

            if ismember('ObjectiveHalfWidth', T.Properties.VariableNames)
                obj.SelectedObjectiveHalfWidth = double(T.ObjectiveHalfWidth(i));
            end

            if ismember('IsFeasible', T.Properties.VariableNames)
                obj.SelectedIsFeasible = logical(T.IsFeasible(i));
            end

            if ismember('MaxViolation', T.Properties.VariableNames)
                obj.SelectedMaxViolation = double(T.MaxViolation(i));
            end
        end
    end

    methods (Static, Access = private)
        function options = parseConstructorInputs(varargin)
            options = struct();
            options.ProtocolName = "ValidationProtocol";
            options.ProtocolId = ...
                sbso.validation.ValidationResult.makeId("validation");
            options.ProblemName = "";
            options.ProblemId = "";
            options.ObjectiveSense = "minimize";
            options.Status = "not-run";
            options.Reason = "";
            options.NumValidationReplicationsPerCandidate = 0;
            options.TotalValidationReplications = 0;
            options.SelectedCandidateIndex = 0;
            options.CandidateTable = table();
            options.Metadata = struct();

            if mod(numel(varargin), 2) ~= 0
                error('SBSO:ValidationResult:InvalidNameValuePairs', ...
                    'Arguments must be provided as name-value pairs.');
            end

            for k = 1:2:numel(varargin)
                name = sbso.validation.ValidationResult.validateOptionName(varargin{k});
                value = varargin{k + 1};

                switch sbso.validation.ValidationResult.normaliseName(name)
                    case 'protocolname'
                        options.ProtocolName = ...
                            sbso.validation.ValidationResult.validateText(value, 'ProtocolName');

                    case 'protocolid'
                        options.ProtocolId = ...
                            sbso.validation.ValidationResult.validateTextOrEmpty(value, 'ProtocolId');

                    case 'problemname'
                        options.ProblemName = ...
                            sbso.validation.ValidationResult.validateTextOrEmpty(value, 'ProblemName');

                    case 'problemid'
                        options.ProblemId = ...
                            sbso.validation.ValidationResult.validateTextOrEmpty(value, 'ProblemId');

                    case 'objectivesense'
                        options.ObjectiveSense = ...
                            sbso.validation.ValidationResult.validateText(value, 'ObjectiveSense');

                    case 'status'
                        options.Status = ...
                            sbso.validation.ValidationResult.validateText(value, 'Status');

                    case 'reason'
                        options.Reason = ...
                            sbso.validation.ValidationResult.validateTextOrEmpty(value, 'Reason');

                    case 'numvalidationreplicationspercandidate'
                        options.NumValidationReplicationsPerCandidate = ...
                            sbso.validation.ValidationResult.validateNonnegativeInteger( ...
                            value, 'NumValidationReplicationsPerCandidate');

                    case 'totalvalidationreplications'
                        options.TotalValidationReplications = ...
                            sbso.validation.ValidationResult.validateNonnegativeInteger( ...
                            value, 'TotalValidationReplications');

                    case 'selectedcandidateindex'
                        options.SelectedCandidateIndex = ...
                            sbso.validation.ValidationResult.validateNonnegativeInteger( ...
                            value, 'SelectedCandidateIndex');

                    case 'candidatetable'
                        if ~istable(value)
                            error('SBSO:ValidationResult:InvalidCandidateTable', ...
                                'CandidateTable must be a table.');
                        end
                        options.CandidateTable = value;

                    case 'metadata'
                        if ~isstruct(value)
                            error('SBSO:ValidationResult:InvalidMetadata', ...
                                'Metadata must be a struct.');
                        end
                        options.Metadata = value;

                    otherwise
                        error('SBSO:ValidationResult:UnknownOption', ...
                            'Unknown ValidationResult option: %s.', name);
                end
            end
        end

        function name = validateOptionName(value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:ValidationResult:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:ValidationResult:InvalidOptionName', ...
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
                error(['SBSO:ValidationResult:Invalid' name], ...
                    '%s must be a character vector or scalar string.', name);
            end

            if strlength(text) == 0
                error(['SBSO:ValidationResult:Invalid' name], ...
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
                error(['SBSO:ValidationResult:Invalid' name], ...
                    '%s must be empty, a character vector, or scalar string.', name);
            end
        end

        function value = validateNonnegativeInteger(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && floor(value) == value)
                error(['SBSO:ValidationResult:Invalid' name], ...
                    '%s must be a nonnegative integer scalar.', name);
            end

            value = double(value);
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