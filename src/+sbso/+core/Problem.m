classdef Problem
    %PROBLEM Static definition of a stochastic black-box optimisation problem.
    %
    %   Problem is a static configuration object. It connects the generic
    %   components required by the SBSO workflow:
    %
    %       decision space
    %       simulator
    %       objective mapping
    %       constraint mapping
    %       estimator
    %       random-number manager
    %       feasibility audit
    %
    %   It must not contain application-specific operational logic. For
    %   example, inventory lead times, supplier networks, shelf-life rules,
    %   routing rules, demand models, and production constraints belong
    %   inside the user simulator or its parameter structure, not inside
    %   this class.
    %
    %   The optimiser should interact with an EvaluationOracle created from
    %   this Problem, not with the simulator directly.
    %
    %   Example:
    %
    %       problem = sbso.core.Problem( ...
    %           'Name', 'toyProblem', ...
    %           'DecisionSpace', space, ...
    %           'Simulator', sim, ...
    %           'ObjectiveMap', @(out,x,ctx) out.objective, ...
    %           'ConstraintMap', @(out,x,ctx) out.constraint, ...
    %           'Estimator', sbso.estimation.MeanEstimator(), ...
    %           'RNGManager', sbso.rng.RNGManager(12345), ...
    %           'FeasibilityAudit', audit);
    %
    %       oracle = problem.createEvaluationOracle();
    %       result = oracle.evaluate([0.2 0.3], 25);

    properties (SetAccess = private)
        Name
        ProblemId
        Description

        DecisionSpace
        Simulator
        ObjectiveMap
        ConstraintMap

        Estimator
        RNGManager
        FeasibilityAudit

        ObjectiveSense

        CreatedAt
        UpdatedAt
        Metadata
    end

    methods
        function obj = Problem(varargin)
            %PROBLEM Construct a static SBSO problem definition.
            %
            %   problem = sbso.core.Problem( ...
            %       'Name', name, ...
            %       'DecisionSpace', decisionSpace, ...
            %       'Simulator', simulator, ...
            %       'ObjectiveMap', objectiveMap, ...
            %       'ConstraintMap', constraintMap, ...
            %       'Estimator', estimator, ...
            %       'RNGManager', rngManager, ...
            %       'FeasibilityAudit', feasibilityAudit, ...
            %       'ObjectiveSense', objectiveSense, ...
            %       'Metadata', metadata)
            %
            %   Required:
            %       DecisionSpace
            %       Simulator
            %       ObjectiveMap
            %
            %   Optional:
            %       Name
            %       ProblemId
            %       Description
            %       ConstraintMap
            %       Estimator
            %       RNGManager
            %       FeasibilityAudit
            %       ObjectiveSense
            %       Metadata
            %
            %   Default estimator:
            %       sbso.estimation.MeanEstimator()
            %
            %   Default RNG manager:
            %       sbso.rng.RNGManager()
            %
            %   Default objective sense:
            %       "minimize"

            name = "unnamedProblem";
            problemId = "";
            description = "";

            decisionSpace = [];
            simulator = [];
            objectiveMap = [];
            constraintMap = [];

            estimator = [];
            rngManager = [];
            feasibilityAudit = [];

            objectiveSense = "minimize";
            metadata = struct();

            if mod(numel(varargin), 2) ~= 0
                error('SBSO:Problem:InvalidNameValuePairs', ...
                    'Problem arguments must be provided as name-value pairs.');
            end

            for k = 1:2:numel(varargin)
                optionName = obj.validateOptionName(varargin{k});
                optionValue = varargin{k + 1};

                switch obj.normaliseOptionName(optionName)
                    case 'name'
                        name = obj.validateScalarText(optionValue, 'Name', true);

                    case {'problemid', 'id'}
                        problemId = obj.validateScalarText(optionValue, ...
                            'ProblemId', true);

                    case 'description'
                        description = obj.validateScalarText(optionValue, ...
                            'Description', false);

                    case {'decisionspace', 'space'}
                        decisionSpace = obj.validateDecisionSpace(optionValue);

                    case 'simulator'
                        simulator = obj.validateSimulator(optionValue);

                    case {'objectivemap', 'objectivefunction', 'objective'}
                        objectiveMap = obj.validateMappingFunction( ...
                            optionValue, 'ObjectiveMap', false);

                    case {'constraintmap', 'constraintmaps', 'constraints'}
                        constraintMap = obj.validateMappingFunction( ...
                            optionValue, 'ConstraintMap', true);

                    case {'estimator', 'meanestimator'}
                        estimator = obj.validateEstimator(optionValue);

                    case {'rngmanager', 'randommanager', ...
                          'randomnumbermanager', 'replicationmanager'}
                        rngManager = obj.validateRNGManager(optionValue);

                    case {'feasibilityaudit', 'feasibilityrule'}
                        feasibilityAudit = obj.validateFeasibilityAudit(optionValue);

                    case {'objectivesense', 'sense'}
                        objectiveSense = obj.validateObjectiveSense(optionValue);

                    case 'metadata'
                        metadata = obj.validateMetadata(optionValue);

                    otherwise
                        error('SBSO:Problem:UnknownOption', ...
                            'Unknown Problem option: %s.', optionName);
                end
            end

            obj.validateRequiredComponents( ...
                decisionSpace, simulator, objectiveMap);

            if isempty(estimator)
                estimator = sbso.estimation.MeanEstimator();
            end

            if isempty(rngManager)
                rngManager = sbso.rng.RNGManager();
            end

            if isempty(feasibilityAudit) && ~isempty(constraintMap)
                feasibilityAudit = sbso.constraints.FeasibilityAudit();
            end

            estimator = obj.validateEstimator(estimator);
            rngManager = obj.validateRNGManager(rngManager);

            if ~isempty(feasibilityAudit)
                feasibilityAudit = obj.validateFeasibilityAudit(feasibilityAudit);
            end

            if strlength(problemId) == 0
                problemId = obj.defaultProblemId(name);
            end

            timestamp = obj.currentTimestamp();

            obj.Name = name;
            obj.ProblemId = problemId;
            obj.Description = description;

            obj.DecisionSpace = decisionSpace;
            obj.Simulator = simulator;
            obj.ObjectiveMap = objectiveMap;
            obj.ConstraintMap = constraintMap;

            obj.Estimator = estimator;
            obj.RNGManager = rngManager;
            obj.FeasibilityAudit = feasibilityAudit;

            obj.ObjectiveSense = objectiveSense;

            obj.CreatedAt = timestamp;
            obj.UpdatedAt = timestamp;
            obj.Metadata = metadata;
        end

        function oracle = createEvaluationOracle(obj, varargin)
            %CREATEEVALUATIONORACLE Create an EvaluationOracle from the problem.
            %
            %   oracle = problem.createEvaluationOracle()
            %
            %   oracle = problem.createEvaluationOracle(...)
            %
            %   Additional name-value arguments are passed to the
            %   EvaluationOracle constructor. This allows controlled
            %   overriding of oracle-level options without modifying the
            %   static Problem object.

            obj.assertReady();

            oracleMetadata = obj.createOracleMetadata();

            args = { ...
                'DecisionSpace', obj.DecisionSpace, ...
                'Simulator', obj.Simulator, ...
                'ObjectiveMap', obj.ObjectiveMap, ...
                'Estimator', obj.Estimator, ...
                'RNGManager', obj.RNGManager, ...
                'Metadata', oracleMetadata};

            if ~isempty(obj.ConstraintMap)
                args = [args, {'ConstraintMap', obj.ConstraintMap}]; %#ok<AGROW>
            end

            if ~isempty(obj.FeasibilityAudit)
                args = [args, {'FeasibilityAudit', obj.FeasibilityAudit}]; %#ok<AGROW>
            end

            oracle = sbso.core.EvaluationOracle(args{:}, varargin{:});
        end

        function tf = hasConstraints(obj)
            %HASCONSTRAINTS Return true if a constraint mapping is defined.

            tf = ~isempty(obj.ConstraintMap);
        end

        function tf = hasFeasibilityAudit(obj)
            %HASFEASIBILITYAUDIT Return true if a feasibility audit is defined.

            tf = ~isempty(obj.FeasibilityAudit);
        end

        function tf = contains(obj, x)
            %CONTAINS Return true if x belongs to the deterministic domain.

            obj.assertReady();
            tf = obj.DecisionSpace.contains(x);
        end

        function xProjected = project(obj, x)
            %PROJECT Project or repair x through the decision-space object.
            %
            %   Projection is delegated to the decision-space layer. If this
            %   operation is used before evaluation, the caller should ensure
            %   that the original and projected candidate are recorded by the
            %   evaluation oracle.

            obj.assertReady();
            xProjected = obj.DecisionSpace.project(x);
        end

        function keyString = key(obj, x)
            %KEY Return the decision-space duplicate-detection key for x.

            obj.assertReady();
            keyString = obj.DecisionSpace.key(x);
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert the static problem definition to a summary struct.
            %
            %   The returned struct records portable metadata and component
            %   class names. It intentionally does not attempt to serialize
            %   simulator internals or function handles as executable code.

            s = struct();

            s.name = obj.Name;
            s.problemId = obj.ProblemId;
            s.description = obj.Description;
            s.objectiveSense = obj.ObjectiveSense;

            s.hasConstraints = obj.hasConstraints();
            s.hasFeasibilityAudit = obj.hasFeasibilityAudit();

            s.decisionSpaceClass = obj.componentClass(obj.DecisionSpace);
            s.simulatorClass = obj.componentClass(obj.Simulator);
            s.estimatorClass = obj.componentClass(obj.Estimator);
            s.rngManagerClass = obj.componentClass(obj.RNGManager);
            s.feasibilityAuditClass = obj.componentClass(obj.FeasibilityAudit);

            s.objectiveMapId = obj.functionHandleToText(obj.ObjectiveMap);
            s.constraintMapId = obj.functionHandleToText(obj.ConstraintMap);

            s.createdAt = obj.CreatedAt;
            s.updatedAt = obj.UpdatedAt;
            s.metadata = obj.Metadata;
        end

        function T = toTable(obj)
            %TOTABLE Return a one-row table summary of the problem.

            T = table( ...
                string(obj.Name), ...
                string(obj.ProblemId), ...
                string(obj.ObjectiveSense), ...
                obj.hasConstraints(), ...
                obj.hasFeasibilityAudit(), ...
                string(obj.componentClass(obj.DecisionSpace)), ...
                string(obj.componentClass(obj.Simulator)), ...
                string(obj.componentClass(obj.Estimator)), ...
                string(obj.componentClass(obj.RNGManager)), ...
                string(obj.componentClass(obj.FeasibilityAudit)), ...
                string(obj.functionHandleToText(obj.ObjectiveMap)), ...
                string(obj.functionHandleToText(obj.ConstraintMap)), ...
                string(obj.CreatedAt), ...
                string(obj.UpdatedAt), ...
                'VariableNames', { ...
                    'Name', ...
                    'ProblemId', ...
                    'ObjectiveSense', ...
                    'HasConstraints', ...
                    'HasFeasibilityAudit', ...
                    'DecisionSpaceClass', ...
                    'SimulatorClass', ...
                    'EstimatorClass', ...
                    'RNGManagerClass', ...
                    'FeasibilityAuditClass', ...
                    'ObjectiveMapId', ...
                    'ConstraintMapId', ...
                    'CreatedAt', ...
                    'UpdatedAt'});
        end

        function displaySummary(obj)
            %DISPLAYSUMMARY Display a compact problem summary.

            disp(obj.toTable());
        end
    end

    methods (Access = private)
        function assertReady(obj)
            if isempty(obj.DecisionSpace)
                error('SBSO:Problem:MissingDecisionSpace', ...
                    'Problem has no DecisionSpace.');
            end

            if isempty(obj.Simulator)
                error('SBSO:Problem:MissingSimulator', ...
                    'Problem has no Simulator.');
            end

            if isempty(obj.ObjectiveMap)
                error('SBSO:Problem:MissingObjectiveMap', ...
                    'Problem has no ObjectiveMap.');
            end

            if isempty(obj.Estimator)
                error('SBSO:Problem:MissingEstimator', ...
                    'Problem has no Estimator.');
            end

            if isempty(obj.RNGManager)
                error('SBSO:Problem:MissingRNGManager', ...
                    'Problem has no RNGManager.');
            end
        end

        function validateRequiredComponents(~, decisionSpace, simulator, objectiveMap)
            if isempty(decisionSpace)
                error('SBSO:Problem:MissingDecisionSpace', ...
                    'Problem requires a DecisionSpace.');
            end

            if isempty(simulator)
                error('SBSO:Problem:MissingSimulator', ...
                    'Problem requires a Simulator.');
            end

            if isempty(objectiveMap)
                error('SBSO:Problem:MissingObjectiveMap', ...
                    'Problem requires an ObjectiveMap function handle.');
            end
        end

        function value = validateDecisionSpace(~, value)
            if ~isa(value, 'sbso.space.DecisionSpace')
                error('SBSO:Problem:InvalidDecisionSpace', ...
                    'DecisionSpace must inherit from sbso.space.DecisionSpace.');
            end
        end

        function value = validateSimulator(~, value)
            if ~isa(value, 'sbso.simulation.Simulator')
                error('SBSO:Problem:InvalidSimulator', ...
                    'Simulator must inherit from sbso.simulation.Simulator.');
            end
        end

        function value = validateEstimator(~, value)
            if ~isa(value, 'sbso.estimation.Estimator')
                error('SBSO:Problem:InvalidEstimator', ...
                    'Estimator must inherit from sbso.estimation.Estimator.');
            end
        end

        function value = validateRNGManager(~, value)
            if ~isa(value, 'sbso.rng.RNGManager')
                error('SBSO:Problem:InvalidRNGManager', ...
                    'RNGManager must be an sbso.rng.RNGManager object.');
            end
        end

        function value = validateFeasibilityAudit(~, value)
            if ~isa(value, 'sbso.constraints.FeasibilityAudit')
                error('SBSO:Problem:InvalidFeasibilityAudit', ...
                    ['FeasibilityAudit must be an ', ...
                     'sbso.constraints.FeasibilityAudit object.']);
            end
        end

        function value = validateMappingFunction(~, value, name, allowEmpty)
            if nargin < 4
                allowEmpty = false;
            end

            if isempty(value) && allowEmpty
                return;
            end

            if ~isa(value, 'function_handle')
                error(['SBSO:Problem:Invalid' name], ...
                    '%s must be a function handle.', name);
            end
        end

        function metadata = validateMetadata(~, value)
            if ~isstruct(value)
                error('SBSO:Problem:InvalidMetadata', ...
                    'Metadata must be a struct.');
            end

            metadata = value;
        end

        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:Problem:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:Problem:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function text = validateScalarText(~, value, name, requireNonempty)
            if nargin < 4
                requireNonempty = true;
            end

            if isempty(value)
                text = "";
            elseif ischar(value)
                text = string(value);
            elseif isstring(value) && isscalar(value)
                text = value;
            else
                error(['SBSO:Problem:Invalid' name], ...
                    '%s must be a character vector or scalar string.', name);
            end

            text = strtrim(text);

            if requireNonempty && strlength(text) == 0
                error(['SBSO:Problem:Invalid' name], ...
                    '%s must be nonempty.', name);
            end
        end

        function sense = validateObjectiveSense(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:Problem:InvalidObjectiveSense', ...
                        'ObjectiveSense must be a scalar string or character vector.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:Problem:InvalidObjectiveSense', ...
                    'ObjectiveSense must be a nonempty character vector or scalar string.');
            end

            value = lower(strtrim(value));

            switch value
                case {'min', 'minimize', 'minimise', 'minimization', 'minimisation'}
                    sense = "minimize";

                case {'max', 'maximize', 'maximise', 'maximization', 'maximisation'}
                    sense = "maximize";

                otherwise
                    error('SBSO:Problem:InvalidObjectiveSense', ...
                        'ObjectiveSense must be "minimize" or "maximize".');
            end
        end

        function name = normaliseOptionName(~, value)
            name = lower(strtrim(value));
            name = regexprep(name, '[\s_\-]', '');
        end

        function metadata = createOracleMetadata(obj)
            metadata = obj.Metadata;

            metadata.sbsoProblem = struct( ...
                'name', obj.Name, ...
                'problemId', obj.ProblemId, ...
                'description', obj.Description, ...
                'objectiveSense', obj.ObjectiveSense, ...
                'hasConstraints', obj.hasConstraints(), ...
                'decisionSpaceClass', obj.componentClass(obj.DecisionSpace), ...
                'simulatorClass', obj.componentClass(obj.Simulator), ...
                'estimatorClass', obj.componentClass(obj.Estimator), ...
                'rngManagerClass', obj.componentClass(obj.RNGManager), ...
                'objectiveMapId', obj.functionHandleToText(obj.ObjectiveMap), ...
                'constraintMapId', obj.functionHandleToText(obj.ConstraintMap), ...
                'createdAt', obj.CreatedAt);
        end

        function text = componentClass(~, value)
            if isempty(value)
                text = "";
            else
                text = string(class(value));
            end
        end

        function text = functionHandleToText(~, value)
            if isempty(value)
                text = "";
            elseif isa(value, 'function_handle')
                text = string(func2str(value));
            else
                text = string(class(value));
            end
        end

        function problemId = defaultProblemId(obj, name)
            safeName = char(name);

            if isempty(strtrim(safeName))
                safeName = 'problem';
            end

            safeName = regexprep(safeName, '[^a-zA-Z0-9_]', '_');
            safeName = regexprep(safeName, '_+', '_');
            safeName = regexprep(safeName, '^_+|_+$', '');

            if isempty(safeName)
                safeName = 'problem';
            end

            stamp = char(datetime('now', ...
                'Format', 'yyyyMMdd''T''HHmmssSSS'));

            problemId = string([safeName '_' stamp]);

            %#ok<NASGU>
            obj = obj;
        end

        function timestamp = currentTimestamp(~)
            timestamp = string(datetime( ...
                'now', ...
                'Format', 'yyyy-MM-dd''T''HH:mm:ss.SSS'));
        end
    end
end
