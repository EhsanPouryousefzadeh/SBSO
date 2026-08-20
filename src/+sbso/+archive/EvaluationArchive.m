classdef EvaluationArchive < handle
    %EVALUATIONARCHIVE Archive of evaluated decision points.
    %
    %   EvaluationArchive stores one ArchiveRecord per distinct decision key.
    %   Each ArchiveRecord pools compatible EvaluationBatch objects for one
    %   decision point. The archive is responsible for duplicate detection,
    %   record insertion, record update, incumbent retrieval, and export of
    %   optimisation traces.
    %
    %   Design rules:
    %   - The archive does not call the simulator.
    %   - The archive does not generate candidate decisions.
    %   - The archive does not decide the next point to evaluate.
    %   - The archive only pools batches through ArchiveRecord.
    %   - Incompatible batches are rejected in the first release.
    %
    %   Example:
    %
    %       archive = sbso.archive.EvaluationArchive();
    %       archive.update(evaluationResult);
    %       bestRecord = archive.getIncumbent("feasible-min-objective");

    properties (SetAccess = private)
        Name
        DecisionSpace
        IncompatibleBatchPolicy
        Metadata
        CreatedAt
        UpdatedAt
    end

    properties (Access = private)
        RecordMap
        RecordKeys
    end

    methods
        function obj = EvaluationArchive(varargin)
            %EVALUATIONARCHIVE Construct an empty evaluation archive.
            %
            %   archive = sbso.archive.EvaluationArchive()
            %
            %   archive = sbso.archive.EvaluationArchive( ...
            %       'DecisionSpace', space, ...
            %       'Name', 'runArchive', ...
            %       'IncompatibleBatchPolicy', 'error', ...
            %       'Metadata', metadata)

            name = "evaluationArchive";
            decisionSpace = [];
            incompatibleBatchPolicy = "error";
            metadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:EvaluationArchive:InvalidNameValuePairs', ...
                        'Arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch lower(optionName)
                        case 'name'
                            name = obj.validateScalarText(optionValue, 'Name');

                        case 'decisionspace'
                            decisionSpace = obj.validateDecisionSpace(optionValue);

                        case 'incompatiblebatchpolicy'
                            incompatibleBatchPolicy = obj.validateIncompatibleBatchPolicy(optionValue);

                        case 'metadata'
                            metadata = obj.validateMetadata(optionValue);

                        otherwise
                            error('SBSO:EvaluationArchive:UnknownOption', ...
                                'Unknown EvaluationArchive option: %s.', optionName);
                    end
                end
            end

            obj.Name = name;
            obj.DecisionSpace = decisionSpace;
            obj.IncompatibleBatchPolicy = incompatibleBatchPolicy;
            obj.Metadata = metadata;
            obj.CreatedAt = obj.currentTimestamp();
            obj.UpdatedAt = obj.CreatedAt;

            obj.RecordMap = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.RecordKeys = strings(1, 0);
        end

        function [obj, record, batch] = update(obj, evaluationInput)
            %UPDATE Insert or update the archive using one evaluation.
            %
            %   archive.update(evaluationResult)
            %   archive.update(evaluationBatch)
            %
            %   If the decision point is new, a new ArchiveRecord is created.
            %   If the decision point already exists, the batch is delegated
            %   to ArchiveRecord.addBatch. In the first release, incompatible
            %   batches are rejected.

            batch = obj.toEvaluationBatch(evaluationInput);
            key = obj.mapKey(batch.XKey);

            if isKey(obj.RecordMap, key)
                record = obj.RecordMap(key);

                try
                    record = record.addBatch(batch);
                catch ME
                    if strcmp(obj.IncompatibleBatchPolicy, "error")
                        rethrow(ME);
                    end

                    error('SBSO:EvaluationArchive:UnsupportedIncompatiblePolicy', ...
                        ['Incompatible batch policy "%s" is not implemented ', ...
                         'in the first release.'], obj.IncompatibleBatchPolicy);
                end

                obj.RecordMap(key) = record;
            else
                record = sbso.archive.ArchiveRecord(batch);
                obj.RecordMap(key) = record;
                obj.RecordKeys(end + 1) = string(key);
            end

            obj.UpdatedAt = obj.currentTimestamp();
        end

        function [obj, record, batch] = addBatch(obj, evaluationInput)
            %ADDBATCH Alias for update.

            [obj, record, batch] = obj.update(evaluationInput);
        end

        function tf = contains(obj, xOrKey)
            %CONTAINS Return true if the archive contains a decision key.
            %
            %   archive.contains(xKey)
            %   archive.contains(x)
            %   archive.contains(evaluationResult)
            %   archive.contains(evaluationBatch)

            try
                key = obj.resolveInputKey(xOrKey);
                tf = isKey(obj.RecordMap, key);
            catch
                tf = false;
            end
        end

        function record = getRecord(obj, xOrKey)
            %GETRECORD Return the archive record for a decision key or point.

            key = obj.resolveInputKey(xOrKey);

            if ~isKey(obj.RecordMap, key)
                error('SBSO:EvaluationArchive:RecordNotFound', ...
                    'No archive record exists for key: %s.', key);
            end

            record = obj.RecordMap(key);
        end

        function [record, key] = getIncumbent(obj, rule)
            %GETINCUMBENT Return an incumbent archive record.
            %
            %   record = archive.getIncumbent()
            %   record = archive.getIncumbent("feasible-min-objective")
            %   record = archive.getIncumbent("min-objective")
            %   record = archive.getIncumbent("least-violating")
            %
            %   Rules:
            %   - "feasible-min-objective": minimise objective among feasible
            %     records; error if no feasible record exists.
            %   - "min-objective": minimise objective, ignoring feasibility.
            %   - "least-violating": minimise maximum violation first, then
            %     objective as a tie-breaker.

            if nargin < 2 || isempty(rule)
                rule = "feasible-min-objective";
            end

            rule = obj.validateIncumbentRule(rule);

            if obj.numRecords() == 0
                error('SBSO:EvaluationArchive:EmptyArchive', ...
                    'Cannot select an incumbent from an empty archive.');
            end

            records = obj.records();
            keys = obj.keys();

            num = numel(records);
            objective = nan(num, 1);
            feasible = false(num, 1);
            maxViolation = nan(num, 1);

            for i = 1:num
                objective(i) = obj.scalarObjective(records{i});
                feasible(i) = records{i}.isFeasible();
                maxViolation(i) = records{i}.maxViolation();
            end

            switch rule
                case "feasible-min-objective"
                    candidateIdx = find(feasible);

                    if isempty(candidateIdx)
                        error('SBSO:EvaluationArchive:NoFeasibleIncumbent', ...
                            ['No archived record satisfies the current ', ...
                             'feasibility rule. Use "least-violating" if an ', ...
                             'infeasible fallback is desired.']);
                    end

                    [~, localIdx] = min(objective(candidateIdx));
                    bestIdx = candidateIdx(localIdx);

                case "min-objective"
                    [~, bestIdx] = min(objective);

                case "least-violating"
                    score = [maxViolation(:), objective(:)];
                    [~, bestIdx] = sortrows(score, [1 2]);
                    bestIdx = bestIdx(1);

                otherwise
                    error('SBSO:EvaluationArchive:UnsupportedIncumbentRule', ...
                        'Unsupported incumbent rule: %s.', rule);
            end

            record = records{bestIdx};
            key = keys(bestIdx);
        end

        function n = numRecords(obj)
            %NUMRECORDS Return the number of distinct decision records.

            n = numel(obj.RecordKeys);
        end

        function n = numBatches(obj)
            %NUMBATCHES Return the total number of evaluation batches.

            records = obj.records();
            n = 0;

            for i = 1:numel(records)
                n = n + records{i}.NumBatches;
            end
        end

        function n = totalReplications(obj)
            %TOTALREPLICATIONS Return the total compatible replications.

            records = obj.records();
            n = 0;

            for i = 1:numel(records)
                n = n + records{i}.TotalReplications;
            end
        end

        function keyList = keys(obj)
            %KEYS Return archive keys in insertion order.

            keyList = obj.RecordKeys;
        end

        function recordList = records(obj)
            %RECORDS Return archive records in insertion order.

            recordList = cell(1, obj.numRecords());

            for i = 1:obj.numRecords()
                key = obj.mapKey(obj.RecordKeys(i));
                recordList{i} = obj.RecordMap(key);
            end
        end

        function T = toTable(obj)
            %TOTABLE Convert archive records to a MATLAB table.

            records = obj.records();

            if isempty(records)
                T = table();
                return;
            end

            T = records{1}.toTable();

            for i = 2:numel(records)
                T = [T; records{i}.toTable()]; %#ok<AGROW>
            end
        end

        function T = batchesTable(obj)
            %BATCHESTABLE Convert all archived batches to a MATLAB table.

            records = obj.records();

            if isempty(records)
                T = table();
                return;
            end

            T = records{1}.batchesTable();

            for i = 2:numel(records)
                T = [T; records{i}.batchesTable()]; %#ok<AGROW>
            end
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert archive metadata and records to a struct.

            records = obj.records();
            recordStructs = cell(1, numel(records));

            for i = 1:numel(records)
                if ismethod(records{i}, 'toStruct')
                    recordStructs{i} = records{i}.toStruct();
                else
                    recordStructs{i} = records{i};
                end
            end

            s = struct();
            s.name = obj.Name;
            s.numRecords = obj.numRecords();
            s.numBatches = obj.numBatches();
            s.totalReplications = obj.totalReplications();
            s.incompatibleBatchPolicy = obj.IncompatibleBatchPolicy;
            s.keys = obj.keys();
            s.records = recordStructs;
            s.metadata = obj.Metadata;
            s.createdAt = obj.CreatedAt;
            s.updatedAt = obj.UpdatedAt;
        end

        function clear(obj)
            %CLEAR Remove all archive records while preserving configuration.

            obj.RecordMap = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.RecordKeys = strings(1, 0);
            obj.UpdatedAt = obj.currentTimestamp();
        end
    end

    methods (Access = private)
        function batch = toEvaluationBatch(~, evaluationInput)
            if isa(evaluationInput, 'sbso.archive.EvaluationBatch')
                batch = evaluationInput;
                return;
            end

            if isa(evaluationInput, 'sbso.core.EvaluationResult')
                batch = sbso.archive.EvaluationBatch(evaluationInput);
                return;
            end

            error('SBSO:EvaluationArchive:InvalidEvaluationInput', ...
                ['Archive update input must be an sbso.core.EvaluationResult ', ...
                 'or an sbso.archive.EvaluationBatch.']);
        end

        function key = resolveInputKey(obj, xOrKey)
            if isa(xOrKey, 'sbso.archive.EvaluationBatch')
                key = obj.mapKey(xOrKey.XKey);
                return;
            end

            if isa(xOrKey, 'sbso.core.EvaluationResult')
                key = obj.mapKey(xOrKey.XKey);
                return;
            end

            if ischar(xOrKey) || (isstring(xOrKey) && isscalar(xOrKey))
                key = obj.mapKey(xOrKey);
                return;
            end

            if isnumeric(xOrKey)
                if isempty(obj.DecisionSpace)
                    error('SBSO:EvaluationArchive:MissingDecisionSpace', ...
                        ['Numeric decision input requires the archive to have ', ...
                         'a DecisionSpace for key generation.']);
                end

                key = obj.mapKey(obj.DecisionSpace.key(xOrKey));
                return;
            end

            error('SBSO:EvaluationArchive:InvalidKeyInput', ...
                ['Input must be a decision key, numeric decision vector, ', ...
                 'EvaluationResult, or EvaluationBatch.']);
        end

        function key = mapKey(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:EvaluationArchive:InvalidRecordKey', ...
                        'Record key must be a scalar string or character vector.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:EvaluationArchive:InvalidRecordKey', ...
                    'Record key must be a nonempty scalar string or character vector.');
            end

            key = strtrim(value);
        end

        function objective = scalarObjective(~, record)
            objective = record.objectiveEstimate();

            if ~(isnumeric(objective) && isscalar(objective) && isfinite(objective))
                error('SBSO:EvaluationArchive:NonScalarObjective', ...
                    ['Incumbent selection currently requires scalar finite ', ...
                     'objective estimates.']);
            end

            objective = double(objective);
        end

        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:EvaluationArchive:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:EvaluationArchive:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function text = validateScalarText(~, value, name)
            if ischar(value)
                text = string(strtrim(value));
            elseif isstring(value) && isscalar(value)
                text = strtrim(value);
            else
                error('SBSO:EvaluationArchive:Invalid%s', name, ...
                    '%s must be a character vector or scalar string.', name);
            end

            if strlength(text) == 0
                error('SBSO:EvaluationArchive:Invalid%s', name, ...
                    '%s must be nonempty.', name);
            end
        end

        function decisionSpace = validateDecisionSpace(~, value)
            if isempty(value)
                decisionSpace = [];
                return;
            end

            if ~isa(value, 'sbso.space.DecisionSpace')
                error('SBSO:EvaluationArchive:InvalidDecisionSpace', ...
                    'DecisionSpace must be empty or an sbso.space.DecisionSpace object.');
            end

            decisionSpace = value;
        end

        function policy = validateIncompatibleBatchPolicy(obj, value)
            policy = lower(obj.validateScalarText(value, 'IncompatibleBatchPolicy'));

            allowed = ["error"];

            if ~any(policy == allowed)
                error('SBSO:EvaluationArchive:InvalidIncompatibleBatchPolicy', ...
                    'IncompatibleBatchPolicy must be "error" in the first release.');
            end
        end

        function rule = validateIncumbentRule(obj, value)
            rule = lower(obj.validateScalarText(value, 'IncumbentRule'));

            allowed = [
                "feasible-min-objective"
                "best-feasible"
                "min-objective"
                "best-objective"
                "least-violating"
            ];

            if ~any(rule == allowed)
                error('SBSO:EvaluationArchive:InvalidIncumbentRule', ...
                    ['Incumbent rule must be "feasible-min-objective", ', ...
                     '"min-objective", or "least-violating".']);
            end

            if rule == "best-feasible"
                rule = "feasible-min-objective";
            elseif rule == "best-objective"
                rule = "min-objective";
            end
        end

        function metadata = validateMetadata(~, value)
            if ~isstruct(value)
                error('SBSO:EvaluationArchive:InvalidMetadata', ...
                    'Metadata must be a struct.');
            end

            metadata = value;
        end

        function timestamp = currentTimestamp(~)
            timestamp = string(datetime('now', ...
                'Format', "yyyy-MM-dd'T'HH:mm:ss.SSS"));
        end
    end
end