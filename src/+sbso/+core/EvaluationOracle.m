classdef EvaluationOracle < handle
    %EVALUATIONORACLE Standardised Monte Carlo evaluation interface.
    %
    %   EvaluationOracle is the central coordination object that connects:
    %
    %       decision-space validation,
    %       simulator execution,
    %       output mapping,
    %       Monte Carlo estimation,
    %       random-number context generation,
    %       feasibility auditing,
    %       evaluation-result construction.
    %
    %   It is the only first-release component that should coordinate calls
    %   to the simulator and statistical estimators. Optimisation algorithms
    %   should call the oracle, not the user simulator directly.
    %
    %   The oracle evaluates one candidate decision x using N simulation
    %   replications and returns one sbso.core.EvaluationResult object.
    %
    %   This class does not update archives, pool repeated evaluations,
    %   choose candidates, validate incumbents, or manage optimisation
    %   stopping rules. Those responsibilities belong to the archive,
    %   algorithm, validation, and budget modules.

    properties (SetAccess = private)
        DecisionSpace
        Simulator
        ObjectiveMap
        ConstraintMap
        ObjectiveEstimator
        ConstraintEstimator
        RNGManager
        FeasibilityAudit
        RepairPolicy
        StoreRawOutputs
        StoreMappedOutputs
        Name
        Metadata
        EvaluationCounter
    end

    properties (Access = private)
        SuccessfulEvaluationSeeds
        SuccessfulEvaluationIds
    end

    methods
        function obj = EvaluationOracle(varargin)
            %EVALUATIONORACLE Construct an evaluation oracle.
            %
            %   oracle = sbso.core.EvaluationOracle( ...
            %       'DecisionSpace', space, ...
            %       'Simulator', simulator, ...
            %       'ObjectiveMap', objectiveMap, ...
            %       'ConstraintMap', constraintMap, ...
            %       'Estimator', estimator, ...
            %       'ObjectiveEstimator', objectiveEstimator, ...
            %       'ConstraintEstimator', constraintEstimator, ...
            %       'RNGManager', rngManager, ...
            %       'FeasibilityAudit', feasibilityAudit)
            %
            %   Required for a functional oracle:
            %
            %       DecisionSpace
            %       Simulator
            %       ObjectiveMap
            %
            %   ConstraintMap may be empty for unconstrained problems.
            %   Estimator is an optional convenience alias. If supplied, it is used
            %   for both ObjectiveEstimator and ConstraintEstimator. ObjectiveEstimator
            %   and ConstraintEstimator may still be supplied separately when different
            %   estimation rules are required.
            %
            %   RepairPolicy:
            %       "error"   : reject candidates outside the deterministic
            %                   decision space.
            %       "project" : project candidates into the deterministic
            %                   decision space and record the repair metadata.
            %
            %   StoreRawOutputs defaults to false to avoid large evaluation
            %   records. StoreMappedOutputs defaults to true because mapped
            %   replication-level observations are useful for auditability.

            obj.DecisionSpace = [];
            obj.Simulator = [];
            obj.ObjectiveMap = [];
            obj.ConstraintMap = [];
            obj.ObjectiveEstimator = sbso.estimation.MeanEstimator();
            obj.ConstraintEstimator = sbso.estimation.MeanEstimator();
            obj.RNGManager = sbso.rng.RNGManager();
            obj.FeasibilityAudit = sbso.constraints.FeasibilityAudit();
            obj.RepairPolicy = "error";
            obj.StoreRawOutputs = false;
            obj.StoreMappedOutputs = true;
            obj.Name = "EvaluationOracle";
            obj.Metadata = struct();
            obj.EvaluationCounter = 0;
            obj.SuccessfulEvaluationSeeds = zeros(1, 0);
            obj.SuccessfulEvaluationIds = zeros(1, 0);

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:EvaluationOracle:InvalidNameValuePairs', ...
                        'Arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch lower(optionName)
                        case 'decisionspace'
                            obj.DecisionSpace = obj.validateDecisionSpace(optionValue);

                        case 'simulator'
                            obj.Simulator = obj.validateSimulator(optionValue);

                        case 'objectivemap'
                            obj.ObjectiveMap = obj.validateFunctionHandle(optionValue, ...
                                'ObjectiveMap');

                        case 'constraintmap'
                            obj.ConstraintMap = obj.validateOptionalFunctionHandle(optionValue, ...
                                'ConstraintMap');

                        case 'estimator'
                            estimator = obj.validateEstimator(optionValue, 'Estimator');
                            obj.ObjectiveEstimator = estimator;
                            obj.ConstraintEstimator = estimator;

                        case 'objectiveestimator'
                            obj.ObjectiveEstimator = obj.validateEstimator(optionValue, ...
                                'ObjectiveEstimator');

                        case 'constraintestimator'
                            obj.ConstraintEstimator = obj.validateEstimator(optionValue, ...
                                'ConstraintEstimator');

                        case 'rngmanager'
                            obj.RNGManager = obj.validateRNGManager(optionValue);

                        case 'feasibilityaudit'
                            obj.FeasibilityAudit = obj.validateFeasibilityAudit(optionValue);

                        case 'repairpolicy'
                            obj.RepairPolicy = obj.validateRepairPolicy(optionValue);

                        case 'storerawoutputs'
                            obj.StoreRawOutputs = obj.validateLogicalScalar(optionValue, ...
                                'StoreRawOutputs');

                        case 'storemappedoutputs'
                            obj.StoreMappedOutputs = obj.validateLogicalScalar(optionValue, ...
                                'StoreMappedOutputs');

                        case 'name'
                            obj.Name = obj.validateScalarText(optionValue, 'Name');

                        case 'metadata'
                            obj.Metadata = obj.validateStruct(optionValue, 'Metadata');

                        otherwise
                            error('SBSO:EvaluationOracle:UnknownOption', ...
                                'Unknown EvaluationOracle option: %s.', optionName);
                    end
                end
            end
        end

        function result = evaluate(obj, x, numReplications, varargin)
            %EVALUATE Evaluate one candidate using Monte Carlo replications.
            %
            %   result = evaluate(oracle, x, numReplications)
            %
            %   result = evaluate(oracle, x, numReplications, ...
            %       'EvaluationId', evaluationId, ...
            %       'BatchId', batchId, ...
            %       'ScenarioKeys', scenarioKeys, ...
            %       'Metadata', metadata)
            %
            %   Returns
            %   -------
            %   result : sbso.core.EvaluationResult
            %       One batch-level evaluation record.

            obj.requireReady();

            n = obj.validateNumReplications(numReplications);

            evaluationId = [];
            batchId = "";
            scenarioKeys = [];
            metadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:EvaluationOracle:InvalidEvaluateNameValuePairs', ...
                        'Evaluate options must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch lower(optionName)
                        case 'evaluationid'
                            evaluationId = obj.validateNonnegativeInteger(optionValue, ...
                                'EvaluationId');

                        case 'batchid'
                            batchId = obj.validateScalarTextOrEmpty(optionValue, ...
                                'BatchId');

                        case 'scenariokeys'
                            scenarioKeys = obj.validateScenarioKeys(optionValue, n);

                        case 'metadata'
                            metadata = obj.validateStruct(optionValue, 'Metadata');

                        otherwise
                            error('SBSO:EvaluationOracle:UnknownEvaluateOption', ...
                                'Unknown evaluate option: %s.', optionName);
                    end
                end
            end

            if isempty(evaluationId)
                obj.EvaluationCounter = obj.EvaluationCounter + 1;
                evaluationId = obj.EvaluationCounter;
            else
                obj.EvaluationCounter = max(obj.EvaluationCounter, evaluationId);
            end

            if strlength(batchId) == 0
                batchId = "eval_" + string(evaluationId);
            end

            [xEval, repairMetadata] = obj.prepareDecision(x);

            contexts = obj.createReplicationContexts(evaluationId, n, scenarioKeys);
            obj.assertNoSeedReuseAcrossEvaluations(contexts, evaluationId);

            rawOutputs = cell(n, 1);
            objectiveObservations = nan(n, 1);
            constraintObservations = [];
            constraintNames = strings(1, 0);

            for r = 1:n
                context = contexts(r);

                try
                    output = obj.Simulator.simulate(xEval, context);
                catch err
                    newErr = MException('SBSO:EvaluationOracle:SimulationFailed', ...
                        'Simulator failed at evaluation %d, replication %d.', ...
                        evaluationId, r);
                    newErr = newErr.addCause(err);
                    throw(newErr);
                end

                if obj.StoreRawOutputs
                    rawOutputs{r} = output;
                end

                objectiveObservations(r, 1) = obj.applyObjectiveMap( ...
                    output, xEval, context, r);

                [constraintRow, namesThisReplication] = obj.applyConstraintMap( ...
                    output, xEval, context, r);

                if r == 1
                    constraintObservations = nan(n, numel(constraintRow));
                    constraintNames = namesThisReplication;
                else
                    if numel(constraintRow) ~= size(constraintObservations, 2)
                        error('SBSO:EvaluationOracle:ConstraintDimensionChanged', ...
                            ['ConstraintMap returned a different number of ', ...
                             'constraints across replications.']);
                    end

                    if ~isequal(constraintNames, namesThisReplication)
                        error('SBSO:EvaluationOracle:ConstraintNamesChanged', ...
                            ['ConstraintMap returned different constraint ', ...
                             'names across replications.']);
                    end
                end

                if ~isempty(constraintRow)
                    constraintObservations(r, :) = constraintRow;
                end
            end

            objectiveResult = obj.ObjectiveEstimator.estimate(objectiveObservations);

            constraintResult = [];
            feasibilityResult = [];

            if isempty(constraintObservations) || size(constraintObservations, 2) == 0
                feasibilityResult = obj.FeasibilityAudit.audit([]);
            else
                constraintResult = obj.ConstraintEstimator.estimate(constraintObservations);

                if obj.FeasibilityAudit.Rule == "point-estimate"
                    feasibilityResult = obj.FeasibilityAudit.audit( ...
                        constraintResult.Estimate, ...
                        'ConstraintNames', constraintNames);
                else
                    feasibilityResult = obj.FeasibilityAudit.audit( ...
                        constraintResult.Estimate, ...
                        'HalfWidth', constraintResult.HalfWidth, ...
                        'ConstraintNames', constraintNames);
                end
            end

            xKey = obj.DecisionSpace.key(xEval);

            rngMetadata = obj.buildRNGMetadata(contexts);
            batchMetadata = obj.buildBatchMetadata( ...
                evaluationId, batchId, repairMetadata, constraintNames);

            mappedOutputs = struct();

            if obj.StoreMappedOutputs
                mappedOutputs.objective = objectiveObservations;
                mappedOutputs.constraints = constraintObservations;
                mappedOutputs.constraintNames = constraintNames;
            end

            if ~obj.StoreRawOutputs
                rawPayload = [];
            else
                rawPayload = rawOutputs;
            end

            result = sbso.core.EvaluationResult( ...
                'X', xEval, ...
                'XKey', xKey, ...
                'ObjectiveResult', objectiveResult, ...
                'ConstraintResult', constraintResult, ...
                'FeasibilityResult', feasibilityResult, ...
                'NumReplications', n, ...
                'EvaluationId', evaluationId, ...
                'BatchId', batchId, ...
                'RNGMetadata', rngMetadata, ...
                'BatchMetadata', batchMetadata, ...
                'RawOutputs', rawPayload, ...
                'MappedOutputs', mappedOutputs, ...
                'Metadata', metadata);

            obj.recordSuccessfulEvaluationSeeds(contexts, evaluationId);
        end

        function s = toStruct(obj)
            %TOSTRUCT Return oracle configuration metadata.

            s = struct();
            s.name = obj.Name;
            s.repairPolicy = obj.RepairPolicy;
            s.storeRawOutputs = obj.StoreRawOutputs;
            s.storeMappedOutputs = obj.StoreMappedOutputs;
            s.evaluationCounter = obj.EvaluationCounter;
            s.metadata = obj.Metadata;

            if ~isempty(obj.RNGManager) && ismethod(obj.RNGManager, 'toStruct')
                s.rngManager = obj.RNGManager.toStruct();
            else
                s.rngManager = [];
            end

            if ~isempty(obj.ObjectiveEstimator) && ismethod(obj.ObjectiveEstimator, 'toStruct')
                s.objectiveEstimator = obj.ObjectiveEstimator.toStruct();
            else
                s.objectiveEstimator = [];
            end

            if ~isempty(obj.ConstraintEstimator) && ismethod(obj.ConstraintEstimator, 'toStruct')
                s.constraintEstimator = obj.ConstraintEstimator.toStruct();
            else
                s.constraintEstimator = [];
            end

            if ~isempty(obj.FeasibilityAudit) && ismethod(obj.FeasibilityAudit, 'toStruct')
                s.feasibilityAudit = obj.FeasibilityAudit.toStruct();
            else
                s.feasibilityAudit = [];
            end
        end
    end

    methods (Access = private)
        function requireReady(obj)
            if isempty(obj.DecisionSpace)
                error('SBSO:EvaluationOracle:MissingDecisionSpace', ...
                    'DecisionSpace must be provided before evaluation.');
            end

            if isempty(obj.Simulator)
                error('SBSO:EvaluationOracle:MissingSimulator', ...
                    'Simulator must be provided before evaluation.');
            end

            if isempty(obj.ObjectiveMap)
                error('SBSO:EvaluationOracle:MissingObjectiveMap', ...
                    'ObjectiveMap must be provided before evaluation.');
            end

            if isempty(obj.ObjectiveEstimator)
                error('SBSO:EvaluationOracle:MissingObjectiveEstimator', ...
                    'ObjectiveEstimator must be provided before evaluation.');
            end

            if isempty(obj.RNGManager)
                error('SBSO:EvaluationOracle:MissingRNGManager', ...
                    'RNGManager must be provided before evaluation.');
            end

            if isempty(obj.FeasibilityAudit)
                error('SBSO:EvaluationOracle:MissingFeasibilityAudit', ...
                    'FeasibilityAudit must be provided before evaluation.');
            end
        end

        function [xEval, repairMetadata] = prepareDecision(obj, x)
            xOriginal = obj.validateDecisionVector(x, 'x');

            repairMetadata = struct();
            repairMetadata.repairPolicy = obj.RepairPolicy;
            repairMetadata.wasRepaired = false;
            repairMetadata.originalX = xOriginal;
            repairMetadata.evaluatedX = xOriginal;

            if obj.DecisionSpace.contains(xOriginal)
                xEval = xOriginal;
                return;
            end

            switch char(obj.RepairPolicy)
                case 'error'
                    error('SBSO:EvaluationOracle:DecisionOutsideSpace', ...
                        'Candidate decision is outside the deterministic decision space.');

                case 'project'
                    xEval = obj.DecisionSpace.project(xOriginal);
                    repairMetadata.wasRepaired = true;
                    repairMetadata.evaluatedX = xEval;

                otherwise
                    error('SBSO:EvaluationOracle:InvalidInternalRepairPolicy', ...
                        'Unsupported internal repair policy: %s.', char(obj.RepairPolicy));
            end
        end

        function contexts = createReplicationContexts(obj, evaluationId, n, scenarioKeys)
            if isempty(scenarioKeys)
                contexts = obj.RNGManager.createContexts(evaluationId, n);
                return;
            end

            contexts = obj.RNGManager.createContexts( ...
                evaluationId, n, scenarioKeys);
        end

        function assertNoSeedReuseAcrossEvaluations(obj, contexts, evaluationId)
            if ~obj.usesIndependentSeedDerivationWithReuseCheck()
                return;
            end

            seeds = [contexts.Seed];

            for k = 1:numel(seeds)
                priorIndex = find( ...
                    obj.SuccessfulEvaluationSeeds == seeds(k), 1, 'first');

                if ~isempty(priorIndex)
                    error( ...
                        'SBSO:EvaluationOracle:DuplicateSeedAcrossEvaluations', ...
                        ['Seed %.0f for evaluation %.0f was already used by ', ...
                         'successful evaluation %.0f.'], ...
                        seeds(k), evaluationId, ...
                        obj.SuccessfulEvaluationIds(priorIndex));
                end
            end
        end

        function recordSuccessfulEvaluationSeeds(obj, contexts, evaluationId)
            if ~obj.usesIndependentSeedDerivationWithReuseCheck()
                return;
            end

            seeds = [contexts.Seed];
            obj.SuccessfulEvaluationSeeds = [ ...
                obj.SuccessfulEvaluationSeeds, seeds];
            obj.SuccessfulEvaluationIds = [ ...
                obj.SuccessfulEvaluationIds, ...
                repmat(evaluationId, 1, numel(seeds))];
        end

        function tf = usesIndependentSeedDerivationWithReuseCheck(obj)
            checkedDerivations = [ ...
                "corrected-exact-v2", "finite-study-block-v1"];
            tf = ismember( ...
                    obj.RNGManager.SeedDerivationId, checkedDerivations) && ...
                obj.RNGManager.SeedMode == "evaluation";
        end

        function value = applyObjectiveMap(obj, output, x, context, r)
            try
                value = obj.ObjectiveMap(output, x, context);
            catch err
                newErr = MException('SBSO:EvaluationOracle:ObjectiveMapFailed', ...
                    'ObjectiveMap failed at replication %d.', r);
                newErr = newErr.addCause(err);
                throw(newErr);
            end

            if ~(isnumeric(value) && isreal(value) && ...
                    isscalar(value) && isfinite(value))
                error('SBSO:EvaluationOracle:InvalidObjectiveObservation', ...
                    'ObjectiveMap must return a finite real numeric scalar.');
            end

            value = double(value);
        end

        function [row, names] = applyConstraintMap(obj, output, x, context, r)
            if isempty(obj.ConstraintMap)
                row = zeros(1, 0);
                names = strings(1, 0);
                return;
            end

            try
                value = obj.ConstraintMap(output, x, context);
            catch err
                newErr = MException('SBSO:EvaluationOracle:ConstraintMapFailed', ...
                    'ConstraintMap failed at replication %d.', r);
                newErr = newErr.addCause(err);
                throw(newErr);
            end

            [row, names] = obj.constraintValueToRow(value);
        end

        function [row, names] = constraintValueToRow(~, value)
            if isempty(value)
                row = zeros(1, 0);
                names = strings(1, 0);
                return;
            end

            if isnumeric(value)
                if ~isvector(value) || ~isreal(value)
                    error('SBSO:EvaluationOracle:InvalidConstraintObservation', ...
                        ['ConstraintMap numeric output must be a real ', ...
                         'scalar or vector.']);
                end

                if any(~isfinite(value(:)))
                    error('SBSO:EvaluationOracle:NonFiniteConstraintObservation', ...
                        'ConstraintMap numeric output must contain only finite values.');
                end

                row = double(value(:).');
                names = strings(1, numel(row));

                for j = 1:numel(row)
                    names(j) = "constraint_" + string(j);
                end

                return;
            end

            if isstruct(value)
                fields = fieldnames(value);
                row = nan(1, numel(fields));
                names = strings(1, numel(fields));

                for j = 1:numel(fields)
                    fieldName = fields{j};
                    fieldValue = value.(fieldName);

                    if ~(isnumeric(fieldValue) && isreal(fieldValue) && ...
                            isscalar(fieldValue) && isfinite(fieldValue))
                        error('SBSO:EvaluationOracle:InvalidConstraintStructField', ...
                            ['Each ConstraintMap struct field must be a ', ...
                             'finite real numeric scalar.']);
                    end

                    row(j) = double(fieldValue);
                    names(j) = string(fieldName);
                end

                return;
            end

            error('SBSO:EvaluationOracle:InvalidConstraintObservation', ...
                ['ConstraintMap must return empty, a numeric scalar/vector, ', ...
                 'or a scalar-valued struct.']);
        end

        function rngMetadata = buildRNGMetadata(obj, contexts)
            n = numel(contexts);

            contextStructs = cell(n, 1);
            scenarioKeys = strings(1, n);
            seeds = nan(1, n);
            protocolIds = strings(1, n);

            for r = 1:n
                contextStructs{r} = contexts(r).toStruct();
                scenarioKeys(r) = contexts(r).ScenarioKey;

                if ~isempty(contexts(r).Seed)
                    seeds(r) = contexts(r).Seed;
                end

                protocolIds(r) = contexts(r).RNGProtocolId;
            end

            rngMetadata = struct();
            rngMetadata.contexts = contextStructs;
            rngMetadata.scenarioKeys = scenarioKeys;
            rngMetadata.seeds = seeds;
            rngMetadata.rngProtocolIds = protocolIds;
            rngMetadata.rngProtocolId = obj.RNGManager.RNGProtocolId;
            rngMetadata.streamType = obj.RNGManager.StreamType;
            rngMetadata.useStreams = obj.RNGManager.UseStreams;
            rngMetadata.seedMode = obj.RNGManager.SeedMode;
            rngMetadata.seedDerivationId = obj.RNGManager.SeedDerivationId;

            if ismethod(obj.RNGManager, 'toStruct')
                rngMetadata.rngManager = obj.RNGManager.toStruct();
            else
                rngMetadata.rngManager = [];
            end
        end

        function batchMetadata = buildBatchMetadata(obj, evaluationId, batchId, repairMetadata, constraintNames)
            batchMetadata = struct();
            batchMetadata.evaluationId = evaluationId;
            batchMetadata.batchId = batchId;
            batchMetadata.oracleName = obj.Name;
            batchMetadata.repair = repairMetadata;
            batchMetadata.constraintNames = constraintNames;
            batchMetadata.simulatorName = obj.componentName(obj.Simulator);
            batchMetadata.simulatorClass = string(class(obj.Simulator));
            batchMetadata.simulatorVersion = ...
                obj.simulatorVersion(obj.Simulator);
            batchMetadata.objectiveMapId = obj.functionHandleId(obj.ObjectiveMap);
            batchMetadata.constraintMapId = obj.functionHandleId(obj.ConstraintMap);
            batchMetadata.objectiveEstimator = ...
                obj.componentIdentity(obj.ObjectiveEstimator);
            batchMetadata.constraintEstimator = ...
                obj.componentIdentity(obj.ConstraintEstimator);
            batchMetadata.estimatorId = ...
                "objective=" + obj.componentId(obj.ObjectiveEstimator) + ...
                "|constraint=" + obj.componentId(obj.ConstraintEstimator);
            batchMetadata.oracleConfig = obj.toStruct();
        end

        function id = functionHandleId(~, f)
            if isempty(f)
                id = "";
                return;
            end

            try
                info = functions(f);
                id = string(info.function);
            catch
                id = "<function_handle>";
            end
        end

        function identity = componentIdentity(obj, component)
            identity = struct();
            identity.className = string(class(component));
            identity.name = obj.componentName(component);

            if ismethod(component, 'toStruct')
                configuration = component.toStruct();
                if isstruct(configuration)
                    identity.configuration = configuration;
                end
            end
        end

        function id = componentId(obj, component)
            id = string(class(component)) + ":" + ...
                obj.componentName(component);
        end

        function name = componentName(~, component)
            name = string(class(component));

            if isprop(component, 'Name')
                candidate = component.Name;
                if ischar(candidate)
                    candidate = string(candidate);
                end
                if isstring(candidate) && isscalar(candidate) && ...
                        strlength(strtrim(candidate)) > 0
                    name = strtrim(candidate);
                end
            end
        end

        function versionText = simulatorVersion(~, simulator)
            versionText = "";
            metadata = struct();

            if ismethod(simulator, 'getMetadata')
                metadata = simulator.getMetadata();
            elseif isprop(simulator, 'Metadata')
                metadata = simulator.Metadata;
            end

            if ~isstruct(metadata)
                return;
            end

            candidates = {'simulatorVersion', 'version'};
            for k = 1:numel(candidates)
                fieldName = candidates{k};
                if ~isfield(metadata, fieldName)
                    continue;
                end

                value = metadata.(fieldName);
                if ischar(value)
                    value = string(value);
                elseif isnumeric(value) && isscalar(value) && isfinite(value)
                    value = string(value);
                end

                if isstring(value) && isscalar(value)
                    versionText = strtrim(value);
                    return;
                end
            end
        end

        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:EvaluationOracle:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:EvaluationOracle:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function x = validateDecisionVector(~, value, name)
            if ~(isnumeric(value) && isreal(value) && ...
                    isvector(value) && ~isempty(value))
                error('SBSO:EvaluationOracle:InvalidX', ...
                    '%s must be a nonempty real numeric vector.', name);
            end

            if any(~isfinite(value(:)))
                identifier = ['SBSO:EvaluationOracle:NonFinite' char(name)];
                error(identifier, '%s must contain only finite values.', name);
            end

            x = double(value(:).');
        end

        function n = validateNumReplications(~, value)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 1 && floor(value) == value)
                error('SBSO:EvaluationOracle:InvalidNumReplications', ...
                    'numReplications must be a positive integer scalar.');
            end

            n = double(value);
        end

        function value = validateNonnegativeInteger(~, value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && floor(value) == value)
                identifier = ['SBSO:EvaluationOracle:Invalid' char(name)];
                error(identifier, '%s must be a nonnegative integer scalar.', name);
            end

            value = double(value);
        end

        function value = validateDecisionSpace(~, value)
            if isempty(value) || ~isa(value, 'sbso.space.DecisionSpace')
                error('SBSO:EvaluationOracle:InvalidDecisionSpace', ...
                    'DecisionSpace must be an sbso.space.DecisionSpace object.');
            end
        end

        function value = validateSimulator(~, value)
            if isempty(value) || ~isa(value, 'sbso.simulation.Simulator')
                error('SBSO:EvaluationOracle:InvalidSimulator', ...
                    'Simulator must be an sbso.simulation.Simulator object.');
            end
        end

        function value = validateEstimator(~, value, name)
            if isempty(value) || ~isa(value, 'sbso.estimation.Estimator')
                identifier = ['SBSO:EvaluationOracle:Invalid' char(name)];
                error(identifier, ...
                    '%s must be an sbso.estimation.Estimator object.', name);
            end
        end

        function value = validateRNGManager(~, value)
            if isempty(value) || ~isa(value, 'sbso.rng.RNGManager')
                error('SBSO:EvaluationOracle:InvalidRNGManager', ...
                    'RNGManager must be an sbso.rng.RNGManager object.');
            end
        end

        function value = validateFeasibilityAudit(~, value)
            if isempty(value) || ~isa(value, 'sbso.constraints.FeasibilityAudit')
                error('SBSO:EvaluationOracle:InvalidFeasibilityAudit', ...
                    'FeasibilityAudit must be an sbso.constraints.FeasibilityAudit object.');
            end
        end

        function f = validateFunctionHandle(~, value, name)
            if ~isa(value, 'function_handle')
                identifier = ['SBSO:EvaluationOracle:Invalid' char(name)];
                error(identifier, '%s must be a function handle.', name);
            end

            f = value;
        end

        function f = validateOptionalFunctionHandle(obj, value, name)
            if isempty(value)
                f = [];
                return;
            end

            f = obj.validateFunctionHandle(value, name);
        end

        function value = validateRepairPolicy(obj, value)
            text = lower(obj.validateScalarText(value, 'RepairPolicy'));

            switch char(text)
                case {'error', 'reject'}
                    value = "error";

                case {'project', 'repair'}
                    value = "project";

                otherwise
                    error('SBSO:EvaluationOracle:InvalidRepairPolicy', ...
                        'RepairPolicy must be "error" or "project".');
            end
        end

        function value = validateLogicalScalar(~, value, name)
            if ~(islogical(value) && isscalar(value))
                identifier = ['SBSO:EvaluationOracle:Invalid' char(name)];
                error(identifier, '%s must be a logical scalar.', name);
            end

            value = logical(value);
        end

        function text = validateScalarText(~, value, name)
            if isstring(value)
                if ~isscalar(value)
                    identifier = ['SBSO:EvaluationOracle:Invalid' char(name)];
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

            identifier = ['SBSO:EvaluationOracle:Invalid' char(name)];
            error(identifier, ...
                '%s must be a nonempty scalar string or character vector.', name);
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

            identifier = ['SBSO:EvaluationOracle:Invalid' char(name)];
            error(identifier, ...
                '%s must be empty, a character vector, or a scalar string.', name);
        end

        function s = validateStruct(~, value, name)
            if ~isstruct(value)
                identifier = ['SBSO:EvaluationOracle:Invalid' char(name)];
                error(identifier, '%s must be a struct.', name);
            end

            s = value;
        end

        function scenarioKeys = validateScenarioKeys(~, value, n)
            if isempty(value)
                scenarioKeys = [];
                return;
            end

            if isstring(value)
                if ~isvector(value)
                    error('SBSO:EvaluationOracle:InvalidScenarioKeys', ...
                        'ScenarioKeys must be a string vector or cell array of character vectors.');
                end

                scenarioKeys = value(:).';
            elseif iscellstr(value)
                scenarioKeys = string(value(:).');
            else
                error('SBSO:EvaluationOracle:InvalidScenarioKeys', ...
                    'ScenarioKeys must be a string vector or cell array of character vectors.');
            end

            if numel(scenarioKeys) ~= n
                error('SBSO:EvaluationOracle:ScenarioKeySizeMismatch', ...
                    'ScenarioKeys must contain one key per replication.');
            end
        end
    end
end
