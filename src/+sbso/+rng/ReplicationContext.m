classdef ReplicationContext
    %REPLICATIONCONTEXT Metadata for one simulation replication.
    %
    %   ReplicationContext is a lightweight value object that records the
    %   random-number and audit metadata associated with one simulator
    %   replication. It does not generate random numbers and does not execute
    %   simulation code. Random-number generation belongs to RNGManager;
    %   simulator execution belongs to the simulation module.
    %
    %   A context is passed to a simulator through:
    %
    %       output = simulator.simulate(x, context)
    %
    %   The context can include a numeric seed, an optional RandStream, a
    %   scenario key for common-random-number designs, and arbitrary
    %   user-defined metadata.
    %
    %   Example:
    %
    %       ctx = sbso.rng.ReplicationContext( ...
    %           'EvaluationId', 1, ...
    %           'ReplicationIndex', 5, ...
    %           'ScenarioKey', "scenario_005", ...
    %           'Seed', 12345, ...
    %           'RNGProtocolId', "independent");
    %
    %   Notes:
    %   - EvaluationId identifies the evaluation batch.
    %   - ReplicationIndex identifies the replication within an evaluation.
    %   - ScenarioKey identifies the stochastic scenario stream. Under CRN,
    %     different candidate decisions may share the same ScenarioKey.
    %   - Seed stores the deterministic seed used to construct the random
    %     stream.
    %   - Stream may store a RandStream object when stream passing is used.
    %   - Metadata can store additional provenance information.

    properties (SetAccess = private)
        EvaluationId
        ReplicationIndex
        ScenarioKey
        Seed
        Stream
        RNGProtocolId
        Metadata
    end

    methods
        function obj = ReplicationContext(varargin)
            %REPLICATIONCONTEXT Construct a replication context.
            %
            %   ctx = sbso.rng.ReplicationContext()
            %
            %   ctx = sbso.rng.ReplicationContext( ...
            %       'EvaluationId', evaluationId, ...
            %       'ReplicationIndex', replicationIndex, ...
            %       'ScenarioKey', scenarioKey, ...
            %       'Seed', seed, ...
            %       'Stream', stream, ...
            %       'RNGProtocolId', rngProtocolId, ...
            %       'Metadata', metadata)
            %
            %   All arguments are optional in order to support incremental
            %   construction by RNGManager and simple deterministic examples.
            %   When provided, values are validated.

            evaluationId = [];
            replicationIndex = [];
            scenarioKey = "";
            seed = [];
            stream = [];
            rngProtocolId = "";
            metadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:ReplicationContext:InvalidNameValuePairs', ...
                        'Arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch lower(optionName)
                        case 'evaluationid'
                            evaluationId = obj.validateNonnegativeIntegerOrEmpty( ...
                                optionValue, 'EvaluationId');

                        case 'replicationindex'
                            replicationIndex = obj.validatePositiveIntegerOrEmpty( ...
                                optionValue, 'ReplicationIndex');

                        case 'scenariokey'
                            scenarioKey = obj.validateScalarText( ...
                                optionValue, 'ScenarioKey');

                        case 'seed'
                            seed = obj.validateSeedOrEmpty(optionValue);

                        case 'stream'
                            stream = obj.validateStreamOrEmpty(optionValue);

                        case 'rngprotocolid'
                            rngProtocolId = obj.validateScalarText( ...
                                optionValue, 'RNGProtocolId');

                        case 'metadata'
                            metadata = obj.validateMetadata(optionValue);

                        otherwise
                            error('SBSO:ReplicationContext:UnknownOption', ...
                                'Unknown ReplicationContext option: %s.', optionName);
                    end
                end
            end

            obj.EvaluationId = evaluationId;
            obj.ReplicationIndex = replicationIndex;
            obj.ScenarioKey = scenarioKey;
            obj.Seed = seed;
            obj.Stream = stream;
            obj.RNGProtocolId = rngProtocolId;
            obj.Metadata = metadata;
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert the context to a plain MATLAB struct.
            %
            %   This is useful for saving, exporting, and passing context
            %   information to simple user simulator functions.

            s = struct();
            s.evaluationId = obj.EvaluationId;
            s.replicationIndex = obj.ReplicationIndex;
            s.scenarioKey = obj.ScenarioKey;
            s.seed = obj.Seed;
            s.stream = obj.Stream;
            s.rngProtocolId = obj.RNGProtocolId;
            s.metadata = obj.Metadata;
        end

        function keyString = key(obj)
            %KEY Return a stable text key for the replication context.
            %
            %   The key is intended for metadata tracking and debugging. It
            %   should not be treated as a cryptographic hash.

            keyString = sprintf( ...
                'eval=%s|rep=%s|scenario=%s|seed=%s|protocol=%s', ...
                obj.valueToText(obj.EvaluationId), ...
                obj.valueToText(obj.ReplicationIndex), ...
                char(obj.ScenarioKey), ...
                obj.valueToText(obj.Seed), ...
                char(obj.RNGProtocolId));
        end
    end

    methods (Access = private)
        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:ReplicationContext:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end

                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:ReplicationContext:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function value = validateNonnegativeIntegerOrEmpty(~, value, name)
            if isempty(value)
                return;
            end

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && value <= flintmax && floor(value) == value)

                identifier = ['SBSO:ReplicationContext:Invalid' char(name)];

                error(identifier, ...
                    ['%s must be empty or a nonnegative integer scalar ', ...
                     'not greater than flintmax.'], name);
            end

            value = double(value);
        end

        function value = validatePositiveIntegerOrEmpty(~, value, name)
            if isempty(value)
                return;
            end

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 1 && value <= flintmax && floor(value) == value)

                identifier = ['SBSO:ReplicationContext:Invalid' char(name)];

                error(identifier, ...
                    ['%s must be empty or a positive integer scalar not ', ...
                     'greater than flintmax.'], name);
            end

            value = double(value);
        end

        function seed = validateSeedOrEmpty(~, value)
            if isempty(value)
                seed = [];
                return;
            end

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && value <= 2^32 - 1 && floor(value) == value)

                error('SBSO:ReplicationContext:InvalidSeed', ...
                    ['Seed must be empty or an integer scalar between ', ...
                     '0 and 2^32 - 1.']);
            end

            seed = double(value);
        end

        function stream = validateStreamOrEmpty(~, value)
            if isempty(value)
                stream = [];
                return;
            end

            if ~isa(value, 'RandStream')
                error('SBSO:ReplicationContext:InvalidStream', ...
                    'Stream must be empty or a RandStream object.');
            end

            stream = value;
        end

        function text = validateScalarText(~, value, name)
            if isempty(value)
                text = "";
                return;
            end

            if ischar(value)
                text = string(value);
            elseif isstring(value) && isscalar(value)
                text = value;
            else
                identifier = ['SBSO:ReplicationContext:Invalid' char(name)];

                error(identifier, ...
                    '%s must be empty, a character vector, or a scalar string.', name);
            end

            text = strtrim(text);
        end

        function metadata = validateMetadata(~, value)
            if ~isstruct(value)
                error('SBSO:ReplicationContext:InvalidMetadata', ...
                    'Metadata must be a struct.');
            end

            metadata = value;
        end

        function text = valueToText(~, value)
            if isempty(value)
                text = "";
            elseif isnumeric(value)
                text = sprintf('%.0f', value);
            elseif isstring(value)
                text = char(value);
            elseif ischar(value)
                text = value;
            else
                text = '<object>';
            end
        end
    end
end
