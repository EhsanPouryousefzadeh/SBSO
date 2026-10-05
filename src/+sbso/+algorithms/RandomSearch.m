classdef RandomSearch < sbso.core.Solver
    %RANDOMSEARCH Uniform random-search baseline for SBSO problems.
    %
    %   RandomSearch is a baseline solver for the SBSO toolbox. It samples
    %   candidate decisions from the deterministic decision space, evaluates
    %   each candidate through sbso.core.EvaluationOracle, stores all
    %   evaluations in sbso.archive.EvaluationArchive, accounts for
    %   computational effort using sbso.budget.BudgetController, and returns
    %   an sbso.core.SolverResult.
    %
    %   This intentionally simple solver provides a transparent baseline for
    %   the full simulation-optimisation workflow:
    %
    %       decision space -> evaluation oracle -> archive -> budget
    %       accounting -> incumbent selection -> solver result
    %
    %   Design rule:
    %   RandomSearch must not call the user simulator directly. All
    %   stochastic simulation calls must pass through EvaluationOracle.
    %
    %   Basic usage:
    %
    %       solver = sbso.algorithms.RandomSearch( ...
    %           'NumCandidates', 25, ...
    %           'NumReplicationsPerCandidate', 20, ...
    %           'CandidateSeed', 12345);
    %
    %       result = solver.solve(problem);
    %
    %   Name-value options:
    %
    %       'Name'                         Solver display name.
    %       'SolverId'                     Optional deterministic solver id.
    %       'NumCandidates'                Number of sampled candidates.
    %       'NumReplicationsPerCandidate'  Replications per candidate.
    %       'MaxOptimisationReplications'  Optional replication budget.
    %       'MaxCandidateEvaluations'       Optional candidate-evaluation budget.
    %       'CandidateSeed'                Seed for candidate generation.
    %       'IncumbentRule'                Archive incumbent-selection rule.
    %       'Verbose'                      Display progress if true.
    %       'Metadata'                     Solver-level metadata struct.
    %
    %   The simulation RNG is controlled by the problem's RNGManager. The
    %   candidate-generation RNG is separate and controlled by CandidateSeed.

    properties (SetAccess = private)
        NumCandidates
        NumReplicationsPerCandidate
        MaxOptimisationReplications
        MaxCandidateEvaluations
        CandidateSeed
        IncumbentRule
        Verbose
    end

    methods
        function obj = RandomSearch(varargin)
            %RANDOMSEARCH Construct a random-search solver.

            obj@sbso.core.Solver('Name', 'RandomSearch');

            solverName = "RandomSearch";
            solverId = "";
            metadata = struct();

            numCandidates = 20;
            numReplicationsPerCandidate = 10;
            maxOptimisationReplications = [];
            maxCandidateEvaluations = [];
            candidateSeed = 5489;
            incumbentRule = "feasible-min-objective";
            verbose = false;

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:RandomSearch:InvalidNameValuePairs', ...
                        'Arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch obj.normaliseOptionName(optionName)
                        case 'name'
                            solverName = obj.validateScalarText( ...
                                optionValue, 'Name');

                        case 'solverid'
                            solverId = obj.validateScalarTextOrEmpty( ...
                                optionValue, 'SolverId');

                        case {'numcandidates', ...
                              'numberofcandidates', ...
                              'candidatecount'}
                            numCandidates = obj.validatePositiveIntegerScalar( ...
                                optionValue, 'NumCandidates');

                        case {'numreplicationspercandidate', ...
                              'replicationspercandidate', ...
                              'batchsize', ...
                              'nreplications'}
                            numReplicationsPerCandidate = ...
                                obj.validatePositiveIntegerScalar( ...
                                optionValue, 'NumReplicationsPerCandidate');

                        case {'maxoptimisationreplications', ...
                              'maxoptimizationreplications', ...
                              'optimisationbudget', ...
                              'optimizationbudget', ...
                              'maxreplications'}
                            maxOptimisationReplications = ...
                                obj.validateBudgetLimit( ...
                                optionValue, 'MaxOptimisationReplications');

                        case {'maxcandidateevaluations', ...
                              'candidateevaluationbudget', ...
                              'maxevaluations'}
                            maxCandidateEvaluations = ...
                                obj.validateBudgetLimit( ...
                                optionValue, 'MaxCandidateEvaluations');

                        case {'candidateseed', ...
                              'samplingseed', ...
                              'seed'}
                            candidateSeed = obj.validateSeed(optionValue);

                        case 'incumbentrule'
                            incumbentRule = obj.validateIncumbentRule( ...
                                optionValue);

                        case 'verbose'
                            verbose = obj.validateLogicalScalar( ...
                                optionValue, 'Verbose');

                        case 'metadata'
                            metadata = obj.validateStruct( ...
                                optionValue, 'Metadata');

                        otherwise
                            error('SBSO:RandomSearch:UnknownOption', ...
                                'Unknown RandomSearch option: %s.', optionName);
                    end
                end
            end

            if isempty(maxCandidateEvaluations)
                maxCandidateEvaluations = numCandidates;
            end

            if isempty(maxOptimisationReplications)
                maxOptimisationReplications = ...
                    numCandidates * numReplicationsPerCandidate;
            end

            if strlength(solverId) == 0
                solverId = obj.generateSolverId(solverName);
            end

            obj.Name = solverName;
            obj.SolverId = solverId;
            obj.Metadata = metadata;

            obj.NumCandidates = numCandidates;
            obj.NumReplicationsPerCandidate = numReplicationsPerCandidate;
            obj.MaxOptimisationReplications = maxOptimisationReplications;
            obj.MaxCandidateEvaluations = maxCandidateEvaluations;
            obj.CandidateSeed = candidateSeed;
            obj.IncumbentRule = incumbentRule;
            obj.Verbose = verbose;

            obj.Options = obj.buildOptionsStruct();
            obj.UpdatedAt = obj.currentTimestamp();
        end

        function result = solve(obj, problem)
            %SOLVE Run random search on an SBSO problem.
            %
            %   result = solver.solve(problem)
            %
            %   The returned object is an sbso.core.SolverResult.

            problem = obj.validateProblem(problem);

            oracle = problem.createEvaluationOracle();
            archive = obj.createArchive(problem);

            budget = obj.createBudgetController( ...
                'MaxOptimisationReplications', ...
                    obj.MaxOptimisationReplications, ...
                'MaxCandidateEvaluations', ...
                    obj.MaxCandidateEvaluations, ...
                'Metadata', struct( ...
                    'solverName', char(obj.Name), ...
                    'solverId', char(obj.SolverId)));

            candidateStream = RandStream( ...
                'mt19937ar', ...
                'Seed', obj.CandidateSeed);

            trace = obj.emptyTraceTable();

            timer = tic;
            terminationStatus = "completed";
            terminationReason = ...
                "Completed the configured random-search candidate count.";
            numIterations = 0;

            for iteration = 1:obj.NumCandidates
                if ~budget.canEvaluate(obj.NumReplicationsPerCandidate)
                    terminationStatus = "budget-exhausted";
                    terminationReason = ...
                        "The optimisation budget was exhausted before the next candidate evaluation.";
                    break;
                end

                x = obj.sampleCandidate(problem.DecisionSpace, candidateStream);

                evaluationResult = oracle.evaluate( ...
                    x, ...
                    obj.NumReplicationsPerCandidate);

                archive.update(evaluationResult);
                budget.consume(obj.NumReplicationsPerCandidate);

                record = obj.resolveRecordForEvaluation( ...
                    archive, ...
                    evaluationResult, ...
                    x);

                trace = [trace; obj.traceRow(iteration, budget, record)]; %#ok<AGROW>

                numIterations = iteration;

                if obj.Verbose
                    obj.printProgress(iteration, record);
                end
            end

            runtimeSeconds = toc(timer);

            if numIterations == 0
                terminationStatus = "no-evaluations";
                terminationReason = ...
                    "No candidate was evaluated because the configured budget was insufficient.";
            end

            incumbentRecord = [];

            if numIterations > 0
                [incumbentRecord, terminationStatus, terminationReason] = ...
                    obj.selectFinalIncumbent( ...
                    archive, ...
                    problem, ...
                    terminationStatus, ...
                    terminationReason);
            end

            result = obj.createSolverResult( ...
                'Problem', problem, ...
                'Archive', archive, ...
                'IncumbentRecord', incumbentRecord, ...
                'Budget', budget, ...
                'Trace', trace, ...
                'TerminationStatus', terminationStatus, ...
                'TerminationReason', terminationReason, ...
                'NumIterations', numIterations, ...
                'RuntimeSeconds', runtimeSeconds, ...
                'Options', obj.Options, ...
                'Metadata', obj.Metadata);

            obj.UpdatedAt = obj.currentTimestamp();
        end
    end

    methods (Access = private)
        function x = sampleCandidate(~, decisionSpace, stream)
            %SAMPLECANDIDATE Draw one candidate from the decision space.

            if ~ismethod(decisionSpace, 'sample')
                error('SBSO:RandomSearch:DecisionSpaceNotSampleable', ...
                    'DecisionSpace must provide a sample(n, rngInput) method.');
            end

            X = decisionSpace.sample(1, stream);

            if ~(isnumeric(X) && ismatrix(X) && size(X, 1) == 1)
                error('SBSO:RandomSearch:InvalidSampleOutput', ...
                    'DecisionSpace.sample(1, stream) must return a one-row numeric matrix.');
            end

            x = double(X(1, :));
        end

        function record = resolveRecordForEvaluation(~, archive, evaluationResult, x)
            %RESOLVERECORDFOREVALUATION Retrieve the archive record just updated.

            record = [];

            if isprop(evaluationResult, 'XKey')
                try
                    record = archive.getRecord(evaluationResult.XKey);
                    return;
                catch
                end
            end

            try
                record = archive.getRecord(x);
                return;
            catch
            end

            try
                record = archive.getIncumbent("min-objective");
                return;
            catch err
                error('SBSO:RandomSearch:RecordResolutionFailed', ...
                    ['Could not resolve the archive record associated with ', ...
                     'the current evaluation. Original error: %s'], ...
                    err.message);
            end
        end

        function [incumbentRecord, terminationStatus, terminationReason] = ...
                selectFinalIncumbent(obj, archive, problem, ...
                terminationStatus, terminationReason)
            %SELECTFINALINCUMBENT Select final incumbent with feasible fallback.

            incumbentRecord = [];
            objectiveSense = obj.problemObjectiveSense(problem);

            try
                if strcmp(objectiveSense, "maximize")
                    incumbentRecord = obj.selectMaximisationIncumbent(archive);
                else
                    incumbentRecord = archive.getIncumbent(obj.IncumbentRule);
                end

                return;

            catch err
                noFeasible = ...
                    strcmp(err.identifier, ...
                        'SBSO:EvaluationArchive:NoFeasibleRecord') || ...
                    strcmp(err.identifier, ...
                        'SBSO:EvaluationArchive:NoFeasibleIncumbent');

                if noFeasible
                    try
                        incumbentRecord = archive.getIncumbent("least-violating");

                        if strcmp(terminationStatus, "completed")
                            terminationStatus = ...
                                "completed-no-feasible-incumbent";
                            terminationReason = ...
                                "Random search completed, but no feasible incumbent was found; the least-violating record was returned.";
                        end

                        return;

                    catch fallbackErr
                        error('SBSO:RandomSearch:IncumbentSelectionFailed', ...
                            ['No feasible incumbent was found, and ', ...
                             'least-violating fallback selection also failed. ', ...
                             'Original error: %s'], ...
                            fallbackErr.message);
                    end
                end

                rethrow(err);
            end
        end

        function record = selectMaximisationIncumbent(obj, archive)
            %SELECTMAXIMISATIONINCUMBENT Select incumbent for maximize problems.

            T = archive.toTable();

            if isempty(T) || height(T) == 0
                error('SBSO:RandomSearch:EmptyArchive', ...
                    'Cannot select an incumbent from an empty archive.');
            end

            rule = obj.IncumbentRule;

            switch rule
                case "feasible-min-objective"
                    if ismember('IsFeasible', T.Properties.VariableNames)
                        eligible = logical(T.IsFeasible);
                    else
                        eligible = true(height(T), 1);
                    end

                    if ~any(eligible)
                        error('SBSO:EvaluationArchive:NoFeasibleRecord', ...
                            'No feasible record is available for maximisation incumbent selection.');
                    end

                    candidateTable = T(eligible, :);
                    [~, localIndex] = max(candidateTable.ObjectiveEstimate);

                case "min-objective"
                    candidateTable = T;
                    [~, localIndex] = max(candidateTable.ObjectiveEstimate);

                case "least-violating"
                    candidateTable = T;

                    if ismember('MaxViolation', T.Properties.VariableNames)
                        minViolation = min(candidateTable.MaxViolation);
                        tied = candidateTable.MaxViolation == minViolation;
                        tiedTable = candidateTable(tied, :);
                        [~, tiedIndex] = max(tiedTable.ObjectiveEstimate);
                        selectedRows = find(tied);
                        localIndex = selectedRows(tiedIndex);
                    else
                        [~, localIndex] = max(candidateTable.ObjectiveEstimate);
                    end

                otherwise
                    error('SBSO:RandomSearch:UnknownIncumbentRule', ...
                        ['Incumbent rule must be "feasible-min-objective", ', ...
                         '"min-objective", or "least-violating".']);
            end

            selectedKey = string(candidateTable.XKey(localIndex));

            try
                record = archive.getRecord(selectedKey);
            catch err
                error('SBSO:RandomSearch:IncumbentRecordResolutionFailed', ...
                    ['Could not retrieve selected incumbent record from ', ...
                     'archive. Original error: %s'], ...
                    err.message);
            end
        end

        function sense = problemObjectiveSense(obj, problem)
            %PROBLEMOBJECTIVESENSE Return normalized problem objective sense.

            sense = "minimize";

            if isprop(problem, 'ObjectiveSense')
                sense = obj.normaliseObjectiveSense(problem.ObjectiveSense);
            end
        end

        function sense = normaliseObjectiveSense(obj, value)
            %NORMALISEOBJECTIVESENSE Normalize objective sense text.

            text = lower(obj.validateScalarText(value, 'ObjectiveSense'));

            switch text
                case {'minimize', 'minimise', 'min'}
                    sense = "minimize";

                case {'maximize', 'maximise', 'max'}
                    sense = "maximize";

                otherwise
                    error('SBSO:RandomSearch:InvalidObjectiveSense', ...
                        'ObjectiveSense must be "minimize" or "maximize".');
            end
        end

        function options = buildOptionsStruct(obj)
            %BUILDOPTIONSSTRUCT Build canonical solver options struct.
            %
            %   Field names intentionally match public constructor option
            %   names so inherited Solver.getOption('NumCandidates') works.

            options = struct();

            options.NumCandidates = obj.NumCandidates;
            options.NumReplicationsPerCandidate = ...
                obj.NumReplicationsPerCandidate;
            options.MaxOptimisationReplications = ...
                obj.MaxOptimisationReplications;
            options.MaxCandidateEvaluations = ...
                obj.MaxCandidateEvaluations;
            options.CandidateSeed = obj.CandidateSeed;
            options.IncumbentRule = obj.IncumbentRule;
            options.Verbose = obj.Verbose;
        end

        function printProgress(~, iteration, record)
            %PRINTPROGRESS Print one progress line.

            objectiveEstimate = NaN;
            isFeasible = false;
            maxViolation = NaN;

            if ismethod(record, 'objectiveEstimate')
                objectiveEstimate = record.objectiveEstimate();
            end

            if ismethod(record, 'isFeasible')
                isFeasible = record.isFeasible();
            end

            if ismethod(record, 'maxViolation')
                maxViolation = record.maxViolation();
            end

            fprintf(['RandomSearch iteration %d: objective = %.6g, ', ...
                     'feasible = %d, max violation = %.6g\n'], ...
                     iteration, ...
                     objectiveEstimate, ...
                     isFeasible, ...
                     maxViolation);
        end

        function value = validateBudgetLimit(~, value, name)
            %VALIDATEBUDGETLIMIT Validate a finite or infinite budget limit.

            if ~(isnumeric(value) && isscalar(value) && ...
                    value >= 0 && ...
                    (isinf(value) || ...
                    (isfinite(value) && floor(value) == value)))
                error(['SBSO:RandomSearch:Invalid' name], ...
                    '%s must be a nonnegative integer scalar or Inf.', name);
            end

            value = double(value);
        end

        function seed = validateSeed(~, value)
            %VALIDATESEED Validate candidate-generation seed.

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && value <= 2^32 - 1 && floor(value) == value)
                error('SBSO:RandomSearch:InvalidCandidateSeed', ...
                    ['CandidateSeed must be an integer scalar between ', ...
                     '0 and 2^32 - 1.']);
            end

            seed = double(value);
        end

        function value = validateLogicalScalar(~, value, name)
            %VALIDATELOGICALSCALAR Validate scalar logical option.

            isValidLogical = islogical(value) && isscalar(value);
            isValidNumericLogical = isnumeric(value) && isscalar(value) && ...
                isfinite(value) && ismember(value, [0 1]);

            if ~(isValidLogical || isValidNumericLogical)
                error(['SBSO:RandomSearch:Invalid' name], ...
                    '%s must be a scalar logical value.', name);
            end

            value = logical(value);
        end
    end
end
