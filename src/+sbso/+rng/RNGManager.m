classdef RNGManager < handle
    %RNGMANAGER Deterministic replication-context generator.
    %
    %   RNGManager creates reproducible ReplicationContext objects for
    %   simulation replications. It is responsible for deterministic seed
    %   construction, optional RandStream creation, scenario-key handling,
    %   and random-number protocol metadata.
    %
    %   RNGManager does not run simulations and does not evaluate objective
    %   or constraint functions. Its only responsibility is random-number
    %   provenance and replication-context construction.
    %
    %   Example:
    %
    %       rngManager = sbso.rng.RNGManager(12345);
    %       ctx = rngManager.createContext(1, 1);
    %
    %       output = simulator.simulate(x, ctx);
    %
    %   Seed modes:
    %
    %   - "evaluation": hash-based derivations depend on global seed,
    %     evaluation id, replication index, scenario key, and protocol id.
    %     The finite-study derivation instead uses its explicit block
    %     allocation and records GlobalSeed without using it arithmetically.
    %
    %   - "scenario": seed depends on global seed, replication index,
    %     scenario key, and protocol id, but not on evaluation id. This is
    %     useful when matched scenario streams are required across candidate
    %     decisions, for example in common-random-number designs.

    properties (SetAccess = private)
        GlobalSeed
        RNGProtocolId
        StreamType
        UseStreams
        SeedMode
        SeedDerivationId
        BlockStart
        EvaluationIdBase
        EvaluationCount
        ReplicationStride
        Metadata
    end

    methods
        function obj = RNGManager(globalSeed, varargin)
            %RNGMANAGER Construct a deterministic random-number manager.
            %
            %   manager = sbso.rng.RNGManager(globalSeed)
            %
            %   manager = sbso.rng.RNGManager(globalSeed, ...
            %       'RNGProtocolId', protocolId, ...
            %       'StreamType', streamType, ...
            %       'UseStreams', useStreams, ...
            %       'SeedMode', seedMode, ...
            %       'SeedDerivationId', seedDerivationId, ...
            %       'BlockStart', blockStart, ...
            %       'EvaluationIdBase', evaluationIdBase, ...
            %       'EvaluationCount', evaluationCount, ...
            %       'ReplicationStride', replicationStride, ...
            %       'Metadata', metadata)
            %
            %   Inputs
            %   ------
            %   globalSeed : nonnegative integer scalar, optional
            %       Top-level seed. If omitted, zero is used. It is retained
            %       as provenance but does not contribute to seeds under
            %       "finite-study-block-v1".
            %
            %   RNGProtocolId : char or scalar string, optional
            %       Identifier recorded in replication contexts.
            %
            %   StreamType : char or scalar string, optional
            %       RandStream generator type. Default is 'mt19937ar'.
            %
            %   UseStreams : logical scalar, optional
            %       If true, each context stores a RandStream object created
            %       from the deterministic seed. If false, only the seed is
            %       recorded. Default is true.
            %
            %   SeedMode : "evaluation" or "scenario", optional
            %       Controls whether evaluation id contributes to the seed.
            %
            %   SeedDerivationId : char or scalar string, optional
            %       Seed-derivation implementation. The default is
            %       "corrected-exact-v2". "legacy-double-v1" is retained
            %       only for historical replay. "finite-study-block-v1"
            %       uses the explicit finite-block options below and does
            %       not use GlobalSeed in its seed arithmetic.
            %
            %   BlockStart, EvaluationIdBase, EvaluationCount,
            %   ReplicationStride : integer scalars
            %       Required only for "finite-study-block-v1". They define
            %       a contiguous collision-free finite allocation.
            %
            %   Metadata : struct, optional
            %       User-supplied random-number protocol metadata.

            if nargin < 1 || isempty(globalSeed)
                globalSeed = 0;
            end

            obj.GlobalSeed = obj.validateSeed(globalSeed, 'GlobalSeed');
            obj.RNGProtocolId = "independent";
            obj.StreamType = "mt19937ar";
            obj.UseStreams = true;
            obj.SeedMode = "evaluation";
            obj.SeedDerivationId = "corrected-exact-v2";
            obj.BlockStart = [];
            obj.EvaluationIdBase = [];
            obj.EvaluationCount = [];
            obj.ReplicationStride = [];
            obj.Metadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:RNGManager:InvalidNameValuePairs', ...
                        'Optional arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch lower(optionName)
                        case 'rngprotocolid'
                            obj.RNGProtocolId = obj.validateScalarText( ...
                                optionValue, 'RNGProtocolId');

                        case 'streamtype'
                            obj.StreamType = obj.validateScalarText( ...
                                optionValue, 'StreamType');

                        case 'usestreams'
                            obj.UseStreams = obj.validateLogicalScalar( ...
                                optionValue, 'UseStreams');

                        case 'seedmode'
                            obj.SeedMode = obj.validateSeedMode(optionValue);

                        case 'seedderivationid'
                            obj.SeedDerivationId = ...
                                obj.validateSeedDerivationId(optionValue);

                        case 'blockstart'
                            obj.BlockStart = obj.validateSeed( ...
                                optionValue, 'BlockStart');

                        case 'evaluationidbase'
                            obj.EvaluationIdBase = ...
                                obj.validateNonnegativeInteger( ...
                                    optionValue, 'EvaluationIdBase');

                        case 'evaluationcount'
                            obj.EvaluationCount = obj.validatePositiveInteger( ...
                                optionValue, 'EvaluationCount');

                        case 'replicationstride'
                            obj.ReplicationStride = ...
                                obj.validatePositiveInteger( ...
                                    optionValue, 'ReplicationStride');

                        case 'metadata'
                            obj.Metadata = obj.validateMetadata(optionValue);

                        otherwise
                            error('SBSO:RNGManager:UnknownOption', ...
                                'Unknown RNGManager option: %s.', optionName);
                    end
                end
            end

            obj.validateDerivationConfiguration();

            if obj.SeedDerivationId == "legacy-double-v1"
                warning('SBSO:RNGManager:LegacySeedDerivation', ...
                    ['legacy-double-v1 is retained for historical replay ', ...
                     'and is affected by systematic seed collisions.']);
            end
        end

        function context = createContext(obj, evaluationId, replicationIndex, scenarioKey)
            %CREATECONTEXT Create one deterministic replication context.
            %
            %   context = createContext(manager, evaluationId, replicationIndex)
            %
            %   context = createContext(manager, evaluationId, ...
            %       replicationIndex, scenarioKey)
            %
            %   evaluationId identifies the evaluation batch. replicationIndex
            %   identifies the replication within that evaluation. scenarioKey
            %   identifies the stochastic scenario stream. If scenarioKey is
            %   omitted, a deterministic key based on replicationIndex is used.

            if nargin < 3
                error('SBSO:RNGManager:MissingContextInputs', ...
                    'createContext requires evaluationId and replicationIndex.');
            end

            evaluationId = obj.validateNonnegativeInteger( ...
                evaluationId, 'EvaluationId');
            replicationIndex = obj.validatePositiveInteger( ...
                replicationIndex, 'ReplicationIndex');

            if nargin < 4 || isempty(scenarioKey)
                scenarioKey = obj.defaultScenarioKey(replicationIndex);
            else
                scenarioKey = obj.validateScalarText(scenarioKey, 'ScenarioKey');
            end

            seed = obj.seedFor(evaluationId, replicationIndex, scenarioKey);

            if obj.UseStreams
                stream = RandStream(char(obj.StreamType), 'Seed', seed);
            else
                stream = [];
            end

            contextMetadata = obj.contextMetadata();

            context = sbso.rng.ReplicationContext( ...
                'EvaluationId', evaluationId, ...
                'ReplicationIndex', replicationIndex, ...
                'ScenarioKey', scenarioKey, ...
                'Seed', seed, ...
                'Stream', stream, ...
                'RNGProtocolId', obj.RNGProtocolId, ...
                'Metadata', contextMetadata);
        end

        function contexts = createContexts(obj, evaluationId, numReplications, scenarioKeys)
            %CREATECONTEXTS Create a row array of replication contexts.
            %
            %   contexts = createContexts(manager, evaluationId, N)
            %
            %   contexts = createContexts(manager, evaluationId, N, scenarioKeys)
            %
            %   If scenarioKeys is provided, it must contain N scalar text
            %   entries, either as a string array or as a cell array of
            %   character vectors.

            if nargin < 3
                error('SBSO:RNGManager:MissingBatchInputs', ...
                    'createContexts requires evaluationId and numReplications.');
            end

            evaluationId = obj.validateNonnegativeInteger( ...
                evaluationId, 'EvaluationId');
            numReplications = obj.validateNonnegativeInteger( ...
                numReplications, 'NumReplications');

            if obj.SeedDerivationId == "finite-study-block-v1" && ...
                    numReplications ~= obj.ReplicationStride
                error('SBSO:RNGManager:FiniteBatchSizeMismatch', ...
                    ['finite-study-block-v1 requires exactly %.0f ', ...
                     'replications per evaluation.'], ...
                    obj.ReplicationStride);
            end

            if nargin < 4
                scenarioKeys = [];
            end

            if numReplications == 0
                contexts = sbso.rng.ReplicationContext.empty(1, 0);
                return;
            end

            contexts(1, numReplications) = sbso.rng.ReplicationContext();

            for r = 1:numReplications
                if isempty(scenarioKeys)
                    key = obj.defaultScenarioKey(r);
                else
                    key = obj.extractScenarioKey(scenarioKeys, r, numReplications);
                end

                contexts(r) = obj.createContext(evaluationId, r, key);
            end

            if ismember(obj.SeedDerivationId, ...
                    ["corrected-exact-v2", "finite-study-block-v1"])
                obj.rejectDuplicateSeeds(contexts, evaluationId);
            end
        end

        function seed = seedFor(obj, evaluationId, replicationIndex, scenarioKey)
            %SEEDFOR Return deterministic seed for a context definition.
            %
            %   This method is public to support testing and auditability.
            %   It does not modify the MATLAB global random-number state.

            evaluationId = obj.validateNonnegativeInteger( ...
                evaluationId, 'EvaluationId');
            replicationIndex = obj.validatePositiveInteger( ...
                replicationIndex, 'ReplicationIndex');

            if nargin < 4 || isempty(scenarioKey)
                scenarioKey = obj.defaultScenarioKey(replicationIndex);
            else
                scenarioKey = obj.validateScalarText(scenarioKey, 'ScenarioKey');
            end

            if obj.SeedDerivationId == "finite-study-block-v1"
                seed = obj.finiteStudySeed( ...
                    evaluationId, replicationIndex, scenarioKey);
                return;
            end

            switch char(obj.SeedMode)
                case 'evaluation'
                    seedText = sprintf( ...
                        'global=%0.f|protocol=%s|mode=%s|eval=%0.f|rep=%0.f|scenario=%s', ...
                        obj.GlobalSeed, ...
                        char(obj.RNGProtocolId), ...
                        char(obj.SeedMode), ...
                        evaluationId, ...
                        replicationIndex, ...
                        char(scenarioKey));

                case 'scenario'
                    seedText = sprintf( ...
                        'global=%0.f|protocol=%s|mode=%s|rep=%0.f|scenario=%s', ...
                        obj.GlobalSeed, ...
                        char(obj.RNGProtocolId), ...
                        char(obj.SeedMode), ...
                        replicationIndex, ...
                        char(scenarioKey));

                otherwise
                    error('SBSO:RNGManager:InvalidInternalSeedMode', ...
                        'Unsupported internal SeedMode: %s.', char(obj.SeedMode));
            end

            switch char(obj.SeedDerivationId)
                case 'corrected-exact-v2'
                    seed = obj.exactTextToSeed(seedText);

                case 'legacy-double-v1'
                    seed = obj.legacyTextToSeed(seedText);

                otherwise
                    error('SBSO:RNGManager:InvalidInternalSeedDerivationId', ...
                        'Unsupported internal SeedDerivationId: %s.', ...
                        char(obj.SeedDerivationId));
            end
        end

        function s = toStruct(obj)
            %TOSTRUCT Return random-number manager configuration as a struct.

            s = struct();
            s.globalSeed = obj.GlobalSeed;
            s.rngProtocolId = obj.RNGProtocolId;
            s.streamType = obj.StreamType;
            s.useStreams = obj.UseStreams;
            s.seedMode = obj.SeedMode;
            s.seedDerivationId = obj.SeedDerivationId;
            s.blockStart = obj.BlockStart;
            s.evaluationIdBase = obj.EvaluationIdBase;
            s.evaluationCount = obj.EvaluationCount;
            s.replicationStride = obj.ReplicationStride;
            s.metadata = obj.Metadata;
        end
    end

    methods (Access = private)
        function metadata = contextMetadata(obj)
            metadata = struct();
            metadata.globalSeed = obj.GlobalSeed;
            metadata.streamType = obj.StreamType;
            metadata.useStreams = obj.UseStreams;
            metadata.seedMode = obj.SeedMode;
            metadata.seedDerivationId = obj.SeedDerivationId;
            metadata.blockStart = obj.BlockStart;
            metadata.evaluationIdBase = obj.EvaluationIdBase;
            metadata.evaluationCount = obj.EvaluationCount;
            metadata.replicationStride = obj.ReplicationStride;
            metadata.rngManagerMetadata = obj.Metadata;
        end

        function validateDerivationConfiguration(obj)
            values = { ...
                obj.BlockStart, ...
                obj.EvaluationIdBase, ...
                obj.EvaluationCount, ...
                obj.ReplicationStride};
            supplied = ~cellfun(@isempty, values);

            if obj.SeedDerivationId ~= "finite-study-block-v1"
                if any(supplied)
                    error( ...
                        'SBSO:RNGManager:UnexpectedFiniteBlockConfiguration', ...
                        ['Finite-block options are valid only for ', ...
                         'finite-study-block-v1.']);
                end
                return;
            end

            if ~all(supplied)
                error('SBSO:RNGManager:MissingFiniteBlockConfiguration', ...
                    ['finite-study-block-v1 requires BlockStart, ', ...
                     'EvaluationIdBase, EvaluationCount, and ', ...
                     'ReplicationStride.']);
            end

            if obj.SeedMode ~= "evaluation"
                error('SBSO:RNGManager:FiniteStudyRequiresEvaluationMode', ...
                    ['finite-study-block-v1 is valid only with ', ...
                     'SeedMode "evaluation".']);
            end

            if obj.EvaluationCount - 1 > flintmax - obj.EvaluationIdBase
                error('SBSO:RNGManager:FiniteBlockOverflow', ...
                    'The finite-block evaluation range exceeds flintmax.');
            end

            availableSeeds = 2^32 - obj.BlockStart;
            if obj.EvaluationCount > ...
                    floor(availableSeeds / obj.ReplicationStride)
                error('SBSO:RNGManager:FiniteBlockOverflow', ...
                    ['The finite block extends beyond the supported ', ...
                     '32-bit seed domain.']);
            end
        end

        function seed = finiteStudySeed( ...
                obj, evaluationId, replicationIndex, scenarioKey)
            canonicalKey = obj.defaultScenarioKey(replicationIndex);
            if scenarioKey ~= canonicalKey
                error('SBSO:RNGManager:NoncanonicalFiniteScenarioKey', ...
                    ['finite-study-block-v1 requires the canonical ', ...
                     'replication scenario key %s.'], char(canonicalKey));
            end

            evaluationIdEnd = ...
                obj.EvaluationIdBase + obj.EvaluationCount - 1;
            if evaluationId < obj.EvaluationIdBase || ...
                    evaluationId > evaluationIdEnd
                error('SBSO:RNGManager:EvaluationOutsideFiniteBlock', ...
                    ['EvaluationId must be in the configured finite-block ', ...
                     'range [%.0f, %.0f].'], ...
                    obj.EvaluationIdBase, evaluationIdEnd);
            end

            if replicationIndex > obj.ReplicationStride
                error('SBSO:RNGManager:ReplicationOutsideFiniteBlock', ...
                    ['ReplicationIndex must be in the configured ', ...
                     'finite-block range [1, %.0f].'], ...
                    obj.ReplicationStride);
            end

            evaluationOffset = ...
                (evaluationId - obj.EvaluationIdBase) * ...
                obj.ReplicationStride;
            seed = obj.BlockStart + evaluationOffset + ...
                replicationIndex - 1;

            if seed < 0 || seed > 2^32 - 1 || ...
                    ~isfinite(seed) || floor(seed) ~= seed
                error('SBSO:RNGManager:FiniteSeedOverflow', ...
                    ['Finite-study seed arithmetic produced a value ', ...
                     'outside the supported 32-bit seed domain.']);
            end
        end

        function rejectDuplicateSeeds(~, contexts, evaluationId)
            if numel(contexts) < 2
                return;
            end

            seeds = [contexts.Seed];
            sortedSeeds = sort(seeds);
            duplicateIndex = find(diff(sortedSeeds) == 0, 1, 'first');

            if isempty(duplicateIndex)
                return;
            end

            duplicateSeed = sortedSeeds(duplicateIndex);
            positions = find(seeds == duplicateSeed);

            error('SBSO:RNGManager:DuplicateSeedWithinBatch', ...
                ['EvaluationId %.0f produced duplicate seed %.0f at ', ...
                 'replication positions %s.'], ...
                evaluationId, duplicateSeed, mat2str(positions));
        end

        function scenarioKey = defaultScenarioKey(~, replicationIndex)
            scenarioKey = string(sprintf('scenario_%08d', replicationIndex));
        end

        function key = extractScenarioKey(obj, scenarioKeys, index, expectedLength)
            if isstring(scenarioKeys)
                if ~isvector(scenarioKeys) || numel(scenarioKeys) ~= expectedLength
                    error('SBSO:RNGManager:InvalidScenarioKeys', ...
                        'scenarioKeys must contain one entry per replication.');
                end

                key = obj.validateScalarText(scenarioKeys(index), 'ScenarioKey');
                return;
            end

            if iscellstr(scenarioKeys)
                if ~isvector(scenarioKeys) || numel(scenarioKeys) ~= expectedLength
                    error('SBSO:RNGManager:InvalidScenarioKeys', ...
                        'scenarioKeys must contain one entry per replication.');
                end

                key = obj.validateScalarText(scenarioKeys{index}, 'ScenarioKey');
                return;
            end

            error('SBSO:RNGManager:InvalidScenarioKeys', ...
                'scenarioKeys must be a string array or a cell array of character vectors.');
        end

        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:RNGManager:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end

                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:RNGManager:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function text = validateScalarText(~, value, name)
            if isstring(value)
                if ~isscalar(value)
                    identifier = ['SBSO:RNGManager:Invalid' char(name)];
                    error(identifier, ...
                        '%s must be a scalar string or character vector.', name);
                end

                text = strtrim(value);
                return;
            end

            if ischar(value) && ~isempty(strtrim(value))
                text = string(strtrim(value));
                return;
            end

            identifier = ['SBSO:RNGManager:Invalid' char(name)];
            error(identifier, ...
                '%s must be a nonempty scalar string or character vector.', name);
        end

        function value = validateLogicalScalar(~, value, name)
            if ~(islogical(value) && isscalar(value))
                identifier = ['SBSO:RNGManager:Invalid' char(name)];
                error(identifier, '%s must be a logical scalar.', name);
            end

            value = logical(value);
        end

        function seedMode = validateSeedMode(obj, value)
            seedMode = obj.validateScalarText(value, 'SeedMode');
            seedModeLower = lower(seedMode);

            validModes = ["evaluation", "scenario"];

            if ~ismember(seedModeLower, validModes)
                error('SBSO:RNGManager:InvalidSeedMode', ...
                    'SeedMode must be either "evaluation" or "scenario".');
            end

            seedMode = seedModeLower;
        end

        function derivationId = validateSeedDerivationId(obj, value)
            derivationId = lower(obj.validateScalarText( ...
                value, 'SeedDerivationId'));
            validIds = [ ...
                "corrected-exact-v2", ...
                "legacy-double-v1", ...
                "finite-study-block-v1"];

            if ~ismember(derivationId, validIds)
                error('SBSO:RNGManager:InvalidSeedDerivationId', ...
                    ['SeedDerivationId must be "corrected-exact-v2", ', ...
                     '"legacy-double-v1", or ', ...
                     '"finite-study-block-v1".']);
            end
        end

        function metadata = validateMetadata(~, value)
            if ~isstruct(value)
                error('SBSO:RNGManager:InvalidMetadata', ...
                    'Metadata must be a struct.');
            end

            metadata = value;
        end

        function value = validateNonnegativeInteger(~, value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && value <= flintmax && floor(value) == value)

                identifier = ['SBSO:RNGManager:Invalid' char(name)];
                error(identifier, ...
                    ['%s must be a nonnegative integer scalar not greater ', ...
                     'than flintmax.'], name);
            end

            value = double(value);
        end

        function value = validatePositiveInteger(~, value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 1 && value <= flintmax && floor(value) == value)

                identifier = ['SBSO:RNGManager:Invalid' char(name)];
                error(identifier, ...
                    ['%s must be a positive integer scalar not greater ', ...
                     'than flintmax.'], name);
            end

            value = double(value);
        end

        function seed = validateSeed(~, value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && value <= 2^32 - 1 && floor(value) == value)

                identifier = ['SBSO:RNGManager:Invalid' char(name)];
                error(identifier, ...
                    '%s must be an integer scalar between 0 and 2^32 - 1.', name);
            end

            seed = double(value);
        end

        function seed = exactTextToSeed(~, text)
            symbols = uint16(char(text));
            state = uint64(2166136261);
            multiplier = uint64(16777619);
            mask = uint64(2^32 - 1);

            for i = 1:numel(symbols)
                intermediate = state * multiplier + uint64(symbols(i));
                state = bitand(intermediate, mask);
            end

            seed = double(state);

            if seed < 0 || seed > 2^32 - 1 || ~isfinite(seed)
                error('SBSO:RNGManager:SeedConstructionFailed', ...
                    'Internal seed construction produced an invalid seed.');
            end
        end

        function seed = legacyTextToSeed(~, text)
            %TEXTTOSEED Convert text deterministically to a RandStream seed.
            %
            %   This is a simple deterministic rolling hash. It is intended
            %   for reproducible seed construction, not for cryptographic use.

            chars = double(char(text));
            modulus = 2^32;
            value = 2166136261;  % Nonzero offset basis.

            for i = 1:numel(chars)
                value = mod(value * 16777619 + chars(i), modulus);
            end

            seed = double(floor(value));

            if seed < 0 || seed > 2^32 - 1 || ~isfinite(seed)
                error('SBSO:RNGManager:SeedConstructionFailed', ...
                    'Internal seed construction produced an invalid seed.');
            end
        end
    end
end
