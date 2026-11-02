classdef ArchiveBandSearch < sbso.core.Solver
    %ARCHIVEBANDSEARCH Archive-based band-acquisition search for SBSO problems.
    %
    %   ArchiveBandSearch is a transparent stochastic black-box optimisation
    %   baseline for the SBSO toolbox. It combines:
    %
    %   1. Initial random exploration of the decision space.
    %   2. Archive-guided candidate generation around elite archive records.
    %   3. Empirical archive-based band scores for finite candidate pools.
    %   4. Exploration-weighted acquisition scoring.
    %   5. Explicit optimisation-budget accounting.
    %   6. Evaluation exclusively through sbso.core.EvaluationOracle.
    %
    %   The solver never calls the simulator directly. All simulation calls
    %   are mediated by the problem's EvaluationOracle, preserving the SBSO
    %   contracts for random-number control, output mapping, statistical
    %   estimation, feasibility auditing, archive compatibility, and
    %   reproducible reporting.
    %
    %   Basic usage:
    %
    %       solver = sbso.algorithms.ArchiveBandSearch( ...
    %           'NumCandidates', 50, ...
    %           'NumInitialCandidates', 10, ...
    %           'NumReplicationsPerCandidate', 20, ...
    %           'CandidateSeed', 12345);
    %
    %       result = solver.solve(problem);
    %
    %   Main options:
    %
    %       NumCandidates
    %       NumInitialCandidates
    %       NumReplicationsPerCandidate
    %       MaxOptimisationReplications
    %       CandidateSeed
    %       CandidatePoolSize
    %       LocalCandidateProbability
    %       InitialBandFraction
    %       FinalBandFraction
    %       EliteFraction
    %       ExplorationWeight
    %       ExplorationDecay
    %       LipschitzInflation
    %       MinimumLipschitz
    %       AllowReevaluation
    %       MaxReplicationsPerPoint
    %       DuplicateTolerance
    %       MaxCandidateGenerationAttempts
    %       IncumbentRule
    %
    %   Constraint and selection semantics:
    %
    %   Constraints are represented by mapped residuals. Consistently
    %   multiplying a residual, its tolerance, and any uncertainty half-width
    %   by the same positive factor preserves its feasibility decision in
    %   exact arithmetic. Component violations retain the residual units, so
    %   the stored maximum violation, archive ordering, and spatial acquisition
    %   can depend on unequal constraint scaling. The solver does not normalise
    %   residuals automatically; heterogeneous constraints should use
    %   scientifically meaningful and commensurate residual scales.
    %
    %   With IncumbentRule set to "least-violating", archived decisions and
    %   the final recommendation are ordered lexicographically by stored
    %   maximum estimated violation, objective estimate in the solver's
    %   minimisation orientation, and archive insertion order. Under
    %   "feasible-min-objective", feasible decisions are ordered by objective;
    %   an allowed infeasible fallback is ordered by recorded maximum violation
    %   and objective. These rules act on finite-sample stored estimates, not
    %   unknown true constraint values or total violation.
    %
    %   Spatial candidate acquisition instead uses a scalar heuristic derived
    %   from archived quantities. Its objective perturbation under
    %   "least-violating" is not a strict lexicographic tie-breaker, and it does
    %   not directly evaluate the unknown violation of unevaluated candidates.
    %   Optimisation-time rankings do not replace separate validation-time
    %   performance assessment.
    %
    %   Computational cost:
    %
    %   For n distinct archived decisions in d dimensions and a candidate pool
    %   of size m, one guided acquisition evaluation uses Theta(n^2*d)
    %   arithmetic for pairwise empirical slopes and Theta(m*n*d) arithmetic
    %   for candidate scoring. Candidate generation can also materialise and
    %   sort archive data repeatedly. With G guided evaluations and an archive
    %   that grows linearly with G, the cumulative pairwise contribution is
    %   Theta(G^3*d). These solver-side costs can become material when
    %   simulations are inexpensive; the baseline targets finite candidate
    %   pools and practical archive sizes.
    %
    %   Notes:
    %
    %   - This is a baseline stochastic derivative-free search method, not a
    %     convergence-certified optimiser.
    %   - The empirical Lipschitz quantity is an archive-based search
    %     parameter, not a certified Lipschitz constant of the true objective.
    %   - The lower and upper bands used by the acquisition score are
    %     algorithmic search scores under Monte Carlo noise, not deterministic
    %     guarantees on the true expected objective.
    %   - The empirical envelopes need not be mutually consistent. If a lower
    %     value exceeds its corresponding upper value, the exploration width
    %     is clamped to zero without repairing the underlying envelopes; the
    %     resulting score remains a heuristic candidate-ranking quantity.
    %   - For decision spaces exposing finite lower and upper bounds, local
    %     candidates are generated in a shrinking hyper-rectangle around elite
    %     archive records.
    %   - For decision spaces without accessible finite bounds, the solver
    %     falls back to the decision-space sample method when available.

    properties (SetAccess = private)
        NumCandidates
        NumInitialCandidates
        NumReplicationsPerCandidate
        MaxOptimisationReplications
        CandidateSeed
        CandidatePoolSize
        LocalCandidateProbability
        InitialBandFraction
        FinalBandFraction
        EliteFraction
        ExplorationWeight
        ExplorationDecay
        LipschitzInflation
        MinimumLipschitz
        AllowReevaluation
        MaxReplicationsPerPoint
        DuplicateTolerance
        MaxCandidateGenerationAttempts
        IncumbentRule
    end

    methods
        function obj = ArchiveBandSearch(varargin)
            %ARCHIVEBANDSEARCH Construct an archive-band search solver.

            [solverName, solverId, options, metadata] = ...
                sbso.algorithms.ArchiveBandSearch.parseConstructorInputs(varargin{:});

            obj@sbso.core.Solver( ...
                'Name', solverName, ...
                'SolverId', solverId, ...
                'Options', options, ...
                'Metadata', metadata);

            obj.NumCandidates = options.NumCandidates;
            obj.NumInitialCandidates = options.NumInitialCandidates;
            obj.NumReplicationsPerCandidate = options.NumReplicationsPerCandidate;
            obj.MaxOptimisationReplications = options.MaxOptimisationReplications;
            obj.CandidateSeed = options.CandidateSeed;
            obj.CandidatePoolSize = options.CandidatePoolSize;
            obj.LocalCandidateProbability = options.LocalCandidateProbability;
            obj.InitialBandFraction = options.InitialBandFraction;
            obj.FinalBandFraction = options.FinalBandFraction;
            obj.EliteFraction = options.EliteFraction;
            obj.ExplorationWeight = options.ExplorationWeight;
            obj.ExplorationDecay = options.ExplorationDecay;
            obj.LipschitzInflation = options.LipschitzInflation;
            obj.MinimumLipschitz = options.MinimumLipschitz;
            obj.AllowReevaluation = options.AllowReevaluation;
            obj.MaxReplicationsPerPoint = options.MaxReplicationsPerPoint;
            obj.DuplicateTolerance = options.DuplicateTolerance;
            obj.MaxCandidateGenerationAttempts = options.MaxCandidateGenerationAttempts;
            obj.IncumbentRule = obj.validateIncumbentRule(options.IncumbentRule);

            obj.Options.IncumbentRule = obj.IncumbentRule;
        end

        function result = solve(obj, problem)
            %SOLVE Run archive-band search on an SBSO problem.

            problem = obj.validateProblem(problem);

            timerHandle = tic;

            oracle = problem.createEvaluationOracle();
            archive = obj.createArchive(problem);
            trace = obj.emptyTraceTable();

            budget = obj.createBudgetController( ...
                'MaxOptimisationReplications', obj.effectiveReplicationBudget(), ...
                'MaxCandidateEvaluations', obj.NumCandidates);

            candidateStream = RandStream( ...
                'mt19937ar', ...
                'Seed', obj.CandidateSeed);

            terminationStatus = "completed";
            terminationReason = ...
                "Completed the configured archive-band-search candidate count.";

            numIterations = 0;

            for iteration = 1:obj.NumCandidates
                if ~budget.canEvaluate(obj.NumReplicationsPerCandidate)
                    terminationStatus = "budget-exhausted";
                    terminationReason = ...
                        "The remaining optimisation budget cannot fund another full candidate-evaluation batch.";
                    break;
                end

                x = obj.generateCandidate( ...
                    problem.DecisionSpace, ...
                    archive, ...
                    problem, ...
                    iteration, ...
                    candidateStream);

                if isempty(x)
                    terminationStatus = "no-eligible-candidate";
                    terminationReason = ...
                        "No admissible candidate could be generated under the configured search policy.";
                    break;
                end

                numReplications = obj.replicationsForCandidate( ...
                    archive, ...
                    x, ...
                    budget, ...
                    problem.DecisionSpace);

                if numReplications < obj.NumReplicationsPerCandidate || ...
                        ~budget.canEvaluate(numReplications)

                    terminationStatus = "budget-exhausted";
                    terminationReason = ...
                        "The remaining optimisation budget cannot fund the selected full candidate-evaluation batch.";
                    break;
                end

                evaluationResult = oracle.evaluate(x, numReplications);
                archive.update(evaluationResult);

                record = archive.getRecord(x);

                budget.consume(numReplications);

                trace = [trace; obj.traceRow(iteration, budget, record)]; %#ok<AGROW>

                numIterations = iteration;
            end

            if numIterations == 0 && terminationStatus == "completed"
                terminationStatus = "no-evaluation";
                terminationReason = ...
                    "No candidate was evaluated.";
            elseif numIterations == 0 && terminationStatus == "budget-exhausted"
                terminationStatus = "no-evaluation";
                terminationReason = ...
                    "No candidate was evaluated because the available budget was insufficient.";
            end

            [incumbentRecord, incumbentStatus, incumbentReason] = ...
                obj.selectFinalIncumbent(archive, problem);

            if strlength(incumbentStatus) > 0 && incumbentStatus ~= "ok"
                if numIterations > 0 || terminationStatus == "completed"
                    terminationStatus = incumbentStatus;
                    terminationReason = incumbentReason;
                end
            end

            runtimeSeconds = toc(timerHandle);

            resultArgs = { ...
                'ProblemName', obj.problemText(problem, 'Name'), ...
                'ProblemId', obj.problemText(problem, 'ProblemId'), ...
                'ObjectiveSense', obj.problemText(problem, 'ObjectiveSense'), ...
                'TerminationStatus', terminationStatus, ...
                'TerminationReason', terminationReason, ...
                'NumIterations', numIterations, ...
                'NumCandidateEvaluations', budget.CandidateEvaluationsUsed, ...
                'NumReplications', budget.OptimisationReplicationsUsed, ...
                'RuntimeSeconds', runtimeSeconds, ...
                'Archive', archive, ...
                'Trace', trace, ...
                'Metadata', obj.resultMetadata()};

            if ~isempty(incumbentRecord)
                resultArgs = [resultArgs, {'IncumbentRecord', incumbentRecord}];
            end

            result = obj.createSolverResult(resultArgs{:});

            obj.UpdatedAt = obj.currentTimestamp();
        end
    end

    methods (Access = private)
        function maxReplications = effectiveReplicationBudget(obj)
            if isinf(obj.MaxOptimisationReplications)
                maxReplications = ...
                    obj.NumCandidates * obj.NumReplicationsPerCandidate;
            else
                maxReplications = obj.MaxOptimisationReplications;
            end
        end

        function metadata = resultMetadata(obj)
            metadata = obj.Metadata;

            metadata.algorithmClass = string(class(obj));
            metadata.numCandidates = obj.NumCandidates;
            metadata.numInitialCandidates = obj.NumInitialCandidates;
            metadata.numReplicationsPerCandidate = ...
                obj.NumReplicationsPerCandidate;
            metadata.maxOptimisationReplications = ...
                obj.MaxOptimisationReplications;
            metadata.candidateSeed = obj.CandidateSeed;
            metadata.candidatePoolSize = obj.CandidatePoolSize;
            metadata.localCandidateProbability = obj.LocalCandidateProbability;
            metadata.initialBandFraction = obj.InitialBandFraction;
            metadata.finalBandFraction = obj.FinalBandFraction;
            metadata.eliteFraction = obj.EliteFraction;
            metadata.explorationWeight = obj.ExplorationWeight;
            metadata.explorationDecay = obj.ExplorationDecay;
            metadata.lipschitzInflation = obj.LipschitzInflation;
            metadata.minimumLipschitz = obj.MinimumLipschitz;
            metadata.allowReevaluation = obj.AllowReevaluation;
            metadata.maxReplicationsPerPoint = obj.MaxReplicationsPerPoint;
            metadata.duplicateTolerance = obj.DuplicateTolerance;
            metadata.maxCandidateGenerationAttempts = ...
                obj.MaxCandidateGenerationAttempts;
            metadata.incumbentRule = obj.IncumbentRule;
        end

        function x = generateCandidate(obj, space, archive, problem, iteration, stream)
            if iteration <= obj.NumInitialCandidates || obj.archiveIsEmpty(archive)
                x = obj.sampleEligibleDecision(space, archive, stream);
                return;
            end

            candidateSet = obj.buildCandidateSet( ...
                space, ...
                archive, ...
                problem, ...
                iteration, ...
                stream);

            if isempty(candidateSet)
                x = obj.sampleEligibleDecision(space, archive, stream);
                return;
            end

            acquisition = obj.acquisitionScores( ...
                candidateSet, ...
                space, ...
                archive, ...
                problem, ...
                iteration);

            if isempty(acquisition) || all(~isfinite(acquisition))
                x = candidateSet(1, :);
                return;
            end

            tieBreaker = (1:numel(acquisition))';
            ranking = [acquisition(:), tieBreaker];
            [~, order] = sortrows(ranking, [1 2]);

            x = candidateSet(order(1), :);
            x = obj.projectDecision(space, x);
        end

        function candidateSet = buildCandidateSet(obj, space, archive, problem, iteration, stream)
            candidateSet = zeros(0, 0);

            if obj.AllowReevaluation
                archivedCandidates = obj.eligibleArchivedDecisions( ...
                    space, ...
                    archive, ...
                    problem);

                for i = 1:size(archivedCandidates, 1)
                    candidateSet = obj.appendCandidate( ...
                        candidateSet, ...
                        archivedCandidates(i, :));

                    if size(candidateSet, 1) >= obj.CandidatePoolSize
                        return;
                    end
                end
            end

            attempts = 0;

            while size(candidateSet, 1) < obj.CandidatePoolSize && ...
                    attempts < obj.MaxCandidateGenerationAttempts

                attempts = attempts + 1;

                if rand(stream) <= obj.LocalCandidateProbability
                    x = obj.sampleLocalCandidate(space, archive, problem, iteration, stream);
                else
                    x = obj.sampleDecision(space, stream);
                end

                if isempty(x)
                    continue;
                end

                x = obj.projectDecision(space, x);

                if ~obj.isCandidateEligible(space, archive, x)
                    continue;
                end

                if obj.candidateSetContains(candidateSet, x, space)
                    continue;
                end

                candidateSet = obj.appendCandidate(candidateSet, x);
            end
        end

        function x = sampleLocalCandidate(obj, space, archive, problem, iteration, stream)
            center = obj.selectBandCenter(space, archive, problem, stream);

            if isempty(center)
                x = obj.sampleDecision(space, stream);
                return;
            end

            [hasBounds, lowerBound, upperBound] = obj.tryGetBounds(space);

            if ~hasBounds
                x = obj.sampleDecision(space, stream);
                return;
            end

            progress = obj.localSearchProgress(iteration);
            bandFraction = obj.bandFraction(progress);

            bandWidth = bandFraction .* (upperBound - lowerBound);

            if isa(space, 'sbso.space.IntegerBoxSpace')
                localLower = max( ...
                    space.LowerBound, ceil(center - bandWidth));
                localUpper = min( ...
                    space.UpperBound, floor(center + bandWidth));
                localSpace = sbso.space.IntegerBoxSpace( ...
                    localLower, localUpper);
                x = localSpace.sample(1, stream);
            else
                perturbation = (2 .* rand(stream, size(center)) - 1) .* bandWidth;

                x = center + perturbation;
                x = min(max(x, lowerBound), upperBound);
                x = obj.projectDecision(space, x);
            end
        end

        function x = sampleEligibleDecision(obj, space, archive, stream)
            x = [];

            attempts = 0;

            while attempts < obj.MaxCandidateGenerationAttempts
                attempts = attempts + 1;

                candidate = obj.sampleDecision(space, stream);

                if obj.isCandidateEligible(space, archive, candidate)
                    x = candidate;
                    return;
                end
            end
        end

        function candidateSet = appendCandidate(~, candidateSet, x)
            x = reshape(double(x), 1, []);

            if isempty(candidateSet)
                candidateSet = x;
                return;
            end

            if numel(x) ~= size(candidateSet, 2)
                return;
            end

            candidateSet(end + 1, :) = x;
        end

        function tf = candidateSetContains(obj, candidateSet, x, space)
            tf = false;

            if isempty(candidateSet)
                return;
            end

            x = reshape(double(x), 1, []);

            if numel(x) ~= size(candidateSet, 2)
                return;
            end

            for i = 1:size(candidateSet, 1)
                if obj.sameDecision(candidateSet(i, :), x, space)
                    tf = true;
                    return;
                end
            end
        end

        function tf = isCandidateEligible(obj, space, archive, x)
            tf = false;

            if isempty(x) || ~isnumeric(x) || any(~isfinite(x(:)))
                return;
            end

            x = reshape(double(x), 1, []);

            if ~obj.spaceContains(space, x)
                return;
            end

            isArchived = obj.archiveContains(archive, x, space);

            if ~obj.AllowReevaluation && isArchived
                return;
            end

            if isinf(obj.MaxReplicationsPerPoint)
                tf = true;
                return;
            end

            currentReplications = obj.currentReplicationsAtDecision( ...
                archive, x, space);
            remainingAtPoint = obj.MaxReplicationsPerPoint - currentReplications;

            if remainingAtPoint >= obj.NumReplicationsPerCandidate
                tf = true;
            end
        end

        function numReplications = replicationsForCandidate( ...
                obj, archive, x, budget, space)


            % Policy: allocate only full optimisation-time
            % evaluation batches. Partial terminal batches are deliberately
            % not allocated because they would change the statistical
            % interpretation of per-batch estimates and trace diagnostics.
            batchSize = obj.NumReplicationsPerCandidate;

            remainingBudget = obj.effectiveReplicationBudget() - ...
                budget.OptimisationReplicationsUsed;

            if remainingBudget < batchSize
                numReplications = 0;
                return;
            end

            if isfinite(obj.MaxReplicationsPerPoint)
                currentReplications = obj.currentReplicationsAtDecision( ...
                    archive, x, space);
                remainingAtPoint = obj.MaxReplicationsPerPoint - currentReplications;

                if remainingAtPoint < batchSize
                    numReplications = 0;
                    return;
                end
            end

            numReplications = batchSize;
        end

        function progress = localSearchProgress(obj, iteration)
            firstLocalIteration = obj.NumInitialCandidates + 1;
            numLocalIterations = max(1, obj.NumCandidates - obj.NumInitialCandidates);

            progress = (iteration - firstLocalIteration) ./ max(1, numLocalIterations - 1);
            progress = min(max(progress, 0), 1);
        end

        function fraction = bandFraction(obj, progress)
            if obj.InitialBandFraction == 0
                fraction = 0;
                return;
            end

            if obj.FinalBandFraction == 0
                fraction = obj.InitialBandFraction .* (1 - progress);
                return;
            end

            ratio = obj.FinalBandFraction ./ obj.InitialBandFraction;
            fraction = obj.InitialBandFraction .* ratio.^progress;
        end

        function beta = explorationParameter(obj, iteration)
            localIteration = max(0, iteration - obj.NumInitialCandidates - 1);
            beta = obj.ExplorationWeight .* obj.ExplorationDecay.^localIteration;
        end

        function center = selectBandCenter(obj, space, archive, problem, stream)
            center = [];

            try
                T = archive.toTable();
            catch
                return;
            end

            if isempty(T) || height(T) == 0
                return;
            end

            rowIndices = obj.orderedArchiveRows( ...
                T, ...
                problem, ...
                obj.IncumbentRule, ...
                true);

            if isempty(rowIndices)
                return;
            end

            numElite = max(1, ceil(obj.EliteFraction * numel(rowIndices)));
            eliteRows = rowIndices(1:numElite);

            selected = eliteRows(randi(stream, numel(eliteRows)));

            try
                center = obj.rowDecision(T(selected, :));
                center = obj.projectDecision(space, center);
            catch
                center = [];
            end
        end

        function X = eligibleArchivedDecisions(obj, space, archive, problem)
            X = zeros(0, 0);

            try
                T = archive.toTable();
            catch
                return;
            end

            if isempty(T) || height(T) == 0
                return;
            end

            rowIndices = obj.orderedArchiveRows( ...
                T, ...
                problem, ...
                obj.IncumbentRule, ...
                true);

            if isempty(rowIndices)
                return;
            end

            numElite = max(1, ceil(obj.EliteFraction * numel(rowIndices)));
            rowIndices = rowIndices(1:numElite);

            for i = 1:numel(rowIndices)
                try
                    x = obj.rowDecision(T(rowIndices(i), :));
                    x = obj.projectDecision(space, x);

                    if obj.isCandidateEligible(space, archive, x)
                        X = obj.appendCandidate(X, x);
                    end
                catch
                end
            end
        end

        function acquisition = acquisitionScores(obj, candidateSet, space, archive, problem, iteration)
            acquisition = [];

            if isempty(candidateSet)
                return;
            end

            try
                T = archive.toTable();
            catch
                acquisition = zeros(size(candidateSet, 1), 1);
                return;
            end

            [archiveX, rowIndices] = obj.archiveDecisionMatrix(T);

            if isempty(archiveX) || isempty(rowIndices)
                acquisition = zeros(size(candidateSet, 1), 1);
                return;
            end

            archiveValuesAll = obj.archiveSearchValues(T, problem);
            archiveValues = archiveValuesAll(rowIndices);

            valid = isfinite(archiveValues);

            if ~any(valid)
                acquisition = zeros(size(candidateSet, 1), 1);
                return;
            end

            archiveX = archiveX(valid, :);
            archiveValues = archiveValues(valid);

            lipschitzParameter = obj.estimateLipschitzParameter( ...
                archiveX, ...
                archiveValues, ...
                space);

            beta = obj.explorationParameter(iteration);

            acquisition = NaN(size(candidateSet, 1), 1);

            for i = 1:size(candidateSet, 1)
                x = candidateSet(i, :);

                distances = obj.decisionDistances(x, archiveX, space);

                lowerBand = max(archiveValues - lipschitzParameter .* distances);
                upperBand = min(archiveValues + lipschitzParameter .* distances);

                width = max(0, upperBand - lowerBand);

                acquisition(i) = lowerBand - beta .* width;
            end
        end

        function values = archiveSearchValues(obj, T, problem)
            n = height(T);

            objective = obj.tableNumericColumn(T, 'ObjectiveEstimate', NaN(n, 1));
            violation = obj.tableNumericColumn(T, 'MaxViolation', zeros(n, 1));
            feasible = obj.tableLogicalColumn(T, 'IsFeasible', true(n, 1));

            objectiveScore = obj.objectiveSortValue(objective, problem);

            violationScore = double(violation(:));
            violationScore(~isfinite(violationScore)) = Inf;
            violationScore = max(violationScore, 0);

            rule = obj.validateIncumbentRule(obj.IncumbentRule);

            switch string(rule)
                case "feasible-min-objective"
                    values = objectiveScore;
                    scale = obj.robustScale(objectiveScore);
                    penaltyScale = max(1, scale);

                    infeasible = ~feasible(:);
                    values(infeasible) = objectiveScore(infeasible) + ...
                        penaltyScale .* (1 + violationScore(infeasible));

                case "least-violating"
                    scale = obj.robustScale(objectiveScore);
                    objectiveTie = objectiveScore;
                    objectiveTie(~isfinite(objectiveTie)) = 0;

                    values = violationScore + ...
                        1e-9 .* objectiveTie ./ max(1, scale);

                otherwise
                    values = objectiveScore;
            end

            values = double(values(:));
            values(~isfinite(values)) = Inf;
        end

        function lipschitzParameter = estimateLipschitzParameter(obj, X, values, space)
            values = double(values(:));
            finiteMask = isfinite(values);

            X = X(finiteMask, :);
            values = values(finiteMask);

            minimumLipschitz = double(obj.MinimumLipschitz);
            minimumLipschitz = minimumLipschitz(1);

            lipschitzInflation = double(obj.LipschitzInflation);
            lipschitzInflation = lipschitzInflation(1);

            if size(X, 1) < 2
                lipschitzParameter = minimumLipschitz;
                return;
            end

            maxSlope = 0;

            for i = 1:(size(X, 1) - 1)
                distances = obj.decisionDistances(X(i, :), X((i + 1):end, :), space);
                distances = double(distances(:));

                differences = abs(values(i) - values((i + 1):end));
                differences = double(differences(:));

                validDistance = distances > sqrt(eps);

                if any(validDistance)
                    slopes = differences(validDistance) ./ distances(validDistance);
                    maxSlope = max(maxSlope, max(slopes(:)));
                end
            end

            maxSlope = double(maxSlope);
            maxSlope = maxSlope(1);

            lipschitzParameter = max(minimumLipschitz, maxSlope);
            lipschitzParameter = lipschitzInflation * lipschitzParameter;
            lipschitzParameter = double(lipschitzParameter);
            lipschitzParameter = lipschitzParameter(1);

            if ~(isfinite(lipschitzParameter) && lipschitzParameter >= 0)
                lipschitzParameter = minimumLipschitz;
            end
        end

        function distances = decisionDistances(obj, x, X, space)
            x = reshape(double(x), 1, []);
            X = double(X);

            if isempty(X)
                distances = zeros(0, 1);
                return;
            end

            if size(X, 2) ~= numel(x)
                distances = Inf(size(X, 1), 1);
                return;
            end

            [hasBounds, lowerBound, upperBound] = obj.tryGetBounds(space);

            if hasBounds && numel(lowerBound) == numel(x)
                scale = upperBound - lowerBound;
                scale(~isfinite(scale) | scale <= 0) = 1;
            else
                scale = ones(1, numel(x));
            end

            scaledDifference = (X - x) ./ scale;
            distances = sqrt(sum(scaledDifference.^2, 2));
        end

        function [X, rowIndices] = archiveDecisionMatrix(obj, T)
            X = zeros(0, 0);
            rowIndices = zeros(0, 1);

            for i = 1:height(T)
                try
                    x = obj.rowDecision(T(i, :));
                catch
                    continue;
                end

                if isempty(x) || any(~isfinite(x(:)))
                    continue;
                end

                if isempty(X)
                    X = reshape(double(x), 1, []);
                elseif numel(x) == size(X, 2)
                    X(end + 1, :) = reshape(double(x), 1, []); %#ok<AGROW>
                else
                    continue;
                end

                rowIndices(end + 1, 1) = i; %#ok<AGROW>
            end
        end

        function scale = robustScale(~, values)
            values = double(values(:));
            values = values(isfinite(values));

            if isempty(values)
                scale = 1;
                return;
            end

            scale = max(abs(values));

            if ~isfinite(scale) || scale <= 0
                scale = 1;
            end
        end

        function [incumbentRecord, status, reason] = selectFinalIncumbent(obj, archive, problem)
            incumbentRecord = [];
            status = "ok";
            reason = "";

            try
                T = archive.toTable();
            catch
                status = "no-incumbent";
                reason = ...
                    "No incumbent could be selected because the archive table could not be constructed.";
                return;
            end

            if isempty(T) || height(T) == 0
                status = "no-incumbent";
                reason = "No incumbent could be selected because the archive is empty.";
                return;
            end

            rowIndices = obj.orderedArchiveRows( ...
                T, ...
                problem, ...
                obj.IncumbentRule, ...
                false);

            noFeasibleFallback = false;

            if isempty(rowIndices) && obj.IncumbentRule == "feasible-min-objective"
                rowIndices = obj.orderedArchiveRows( ...
                    T, ...
                    problem, ...
                    "least-violating", ...
                    true);

                noFeasibleFallback = true;
            end

            if isempty(rowIndices)
                status = "no-incumbent";
                reason = "No incumbent could be selected from the archive.";
                return;
            end

            selectedRow = rowIndices(1);

            try
                x = obj.rowDecision(T(selectedRow, :));
                incumbentRecord = archive.getRecord(x);
            catch
                try
                    incumbentRecord = archive.getIncumbent("least-violating");
                catch
                    incumbentRecord = [];
                end
            end

            if isempty(incumbentRecord)
                status = "no-incumbent";
                reason = "No incumbent record could be recovered from the archive.";
                return;
            end

            if noFeasibleFallback
                status = "no-feasible-incumbent";
                reason = ...
                    "No feasible archive record was found; the least-violating record is returned as a diagnostic fallback.";
            end
        end

        function rowIndices = orderedArchiveRows(obj, T, problem, rule, allowInfeasibleFallback)
            rowIndices = [];

            n = height(T);

            if n == 0
                return;
            end

            rule = obj.validateIncumbentRule(rule);

            objective = obj.tableNumericColumn(T, 'ObjectiveEstimate', NaN(n, 1));
            violation = obj.tableNumericColumn(T, 'MaxViolation', zeros(n, 1));
            feasible = obj.tableLogicalColumn(T, 'IsFeasible', true(n, 1));

            objectiveSort = obj.objectiveSortValue(objective, problem);

            violationSort = double(violation(:));
            violationSort(~isfinite(violationSort)) = Inf;
            violationSort = max(violationSort, 0);

            switch string(rule)
                case "feasible-min-objective"
                    candidateMask = feasible(:);

                    if ~any(candidateMask)
                        if allowInfeasibleFallback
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
                    error('SBSO:ArchiveBandSearch:UnknownIncumbentRule', ...
                        'Unsupported incumbent rule.');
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

        function tf = archiveIsEmpty(~, archive)
            try
                T = archive.toTable();
                tf = isempty(T) || height(T) == 0;
            catch
                tf = true;
            end
        end

        function tf = archiveContains(obj, archive, x, space)

            tf = false;

            try
                if ismethod(archive, 'contains') && archive.contains(x)
                    tf = true;
                    return;
                end
            catch
            end

            try
                T = archive.toTable();
            catch
                return;
            end

            if isempty(T) || height(T) == 0
                return;
            end

            for i = 1:height(T)
                try
                    xi = obj.rowDecision(T(i, :));
                catch
                    continue;
                end

                if obj.sameDecision(xi, x, space)
                    tf = true;
                    return;
                end
            end
        end

        function n = currentReplicationsAtDecision(obj, archive, x, space)
            n = 0;

            try
                if ismethod(archive, 'contains') && archive.contains(x)
                    record = archive.getRecord(x);

                    if isprop(record, 'TotalReplications')
                        value = record.TotalReplications;

                        if isnumeric(value) && isfinite(value)
                            n = double(value);
                        end
                    end

                    return;
                end
            catch
            end

            try
                T = archive.toTable();
            catch
                return;
            end

            if isempty(T) || height(T) == 0
                return;
            end

            if ~ismember('TotalReplications', T.Properties.VariableNames)
                return;
            end

            for i = 1:height(T)
                try
                    xi = obj.rowDecision(T(i, :));
                catch
                    continue;
                end

                if string(space.key(xi)) == string(space.key(x))
                    value = T.TotalReplications(i);

                    if isnumeric(value) && isfinite(value)
                        n = double(value);
                    end

                    return;
                end
            end
        end

        function tf = sameDecision(obj, a, b, space)
            a = reshape(double(a), 1, []);
            b = reshape(double(b), 1, []);

            if numel(a) ~= numel(b)
                tf = false;
                return;
            end

            if isa(space, 'sbso.space.IntegerBoxSpace')
                tf = all(a == b);
                return;
            end

            scale = max(1, max(abs([a, b])));
            tolerance = obj.DuplicateTolerance + eps(scale);

            tf = all(abs(a - b) <= tolerance);
        end

        function tf = spaceContains(~, space, x)
            tf = true;

            if ismethod(space, 'contains')
                try
                    tf = logical(space.contains(x));
                catch
                    tf = false;
                end
            end

            if ~isscalar(tf)
                tf = all(tf(:));
            end
        end

        function x = sampleDecision(obj, space, stream)
            if isa(space, 'sbso.space.IntegerBoxSpace')
                x = space.sample(1, stream);
                return;
            end

            [hasBounds, lowerBound, upperBound] = obj.tryGetBounds(space);

            if hasBounds
                x = lowerBound + rand(stream, size(lowerBound)) .* ...
                    (upperBound - lowerBound);
                x = obj.projectDecision(space, x);
                return;
            end

            if ismethod(space, 'sample')
                try
                    x = space.sample(1, stream);
                    x = obj.normaliseDecisionRow(x);
                    return;
                catch
                end

                try
                    x = space.sample(1);
                    x = obj.normaliseDecisionRow(x);
                    return;
                catch
                end
            end

            error('SBSO:ArchiveBandSearch:CannotSampleDecisionSpace', ...
                ['The decision space does not expose finite accessible ', ...
                 'bounds or a compatible sample method.']);
        end

        function x = projectDecision(~, space, x)
            x = reshape(double(x), 1, []);

            if ismethod(space, 'project')
                try
                    x = space.project(x);
                    x = reshape(double(x), 1, []);
                catch
                end
            end
        end

        function x = normaliseDecisionRow(~, x)
            if ~isnumeric(x) || isempty(x)
                error('SBSO:ArchiveBandSearch:InvalidSample', ...
                    'Decision-space sample output must be a nonempty numeric array.');
            end

            if isvector(x)
                x = reshape(double(x), 1, []);
            else
                x = double(x(1, :));
            end
        end

        function [hasBounds, lowerBound, upperBound] = tryGetBounds(~, space)
            hasBounds = false;
            lowerBound = [];
            upperBound = [];

            lowerNames = { ...
                'LowerBounds', ...
                'LowerBound', ...
                'Lower', ...
                'LB', ...
                'lb', ...
                'Minimum', ...
                'Min'};

            upperNames = { ...
                'UpperBounds', ...
                'UpperBound', ...
                'Upper', ...
                'UB', ...
                'ub', ...
                'Maximum', ...
                'Max'};

            lowerFound = false;
            upperFound = false;

            for k = 1:numel(lowerNames)
                if isprop(space, lowerNames{k})
                    try
                        lowerBound = space.(lowerNames{k});
                        lowerFound = true;
                        break;
                    catch
                    end
                end
            end

            for k = 1:numel(upperNames)
                if isprop(space, upperNames{k})
                    try
                        upperBound = space.(upperNames{k});
                        upperFound = true;
                        break;
                    catch
                    end
                end
            end

            if ~(lowerFound && upperFound)
                return;
            end

            if ~(isnumeric(lowerBound) && isnumeric(upperBound))
                return;
            end

            lowerBound = reshape(double(lowerBound), 1, []);
            upperBound = reshape(double(upperBound), 1, []);

            if numel(lowerBound) ~= numel(upperBound)
                return;
            end

            if any(~isfinite(lowerBound)) || any(~isfinite(upperBound))
                return;
            end

            if any(upperBound < lowerBound)
                return;
            end

            hasBounds = true;
        end

        function x = rowDecision(~, row)
            if ~istable(row) || height(row) ~= 1
                error('SBSO:ArchiveBandSearch:InvalidArchiveRow', ...
                    'Archive row must be a one-row table.');
            end

            if ~ismember('X', row.Properties.VariableNames)
                error('SBSO:ArchiveBandSearch:MissingDecisionColumn', ...
                    'Archive table must contain an X column.');
            end

            raw = row.X(1);

            if iscell(raw)
                raw = raw{1};
            end

            if isnumeric(raw)
                x = reshape(double(raw), 1, []);
                return;
            end

            text = string(raw);
            text = regexprep(text, '[\[\],;]', ' ');
            values = sscanf(char(text), '%f');

            if isempty(values)
                error('SBSO:ArchiveBandSearch:InvalidDecisionText', ...
                    'Could not parse archive-row decision vector.');
            end

            x = reshape(double(values), 1, []);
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
        function [solverName, solverId, options, metadata] = ...
                parseConstructorInputs(varargin)

            solverName = "ArchiveBandSearch";
            solverId = "";
            metadata = struct();

            options = struct();
            options.NumCandidates = 50;
            options.NumInitialCandidates = 10;
            options.NumReplicationsPerCandidate = 10;
            options.MaxOptimisationReplications = Inf;
            options.CandidateSeed = 1;
            options.CandidatePoolSize = 20;
            options.LocalCandidateProbability = 0.85;
            options.InitialBandFraction = 0.25;
            options.FinalBandFraction = 0.05;
            options.EliteFraction = 0.25;
            options.ExplorationWeight = 0.50;
            options.ExplorationDecay = 0.98;
            options.LipschitzInflation = 1.25;
            options.MinimumLipschitz = 1e-12;
            options.AllowReevaluation = false;
            options.MaxReplicationsPerPoint = Inf;
            options.DuplicateTolerance = 1e-10;
            options.MaxCandidateGenerationAttempts = 200;
            options.IncumbentRule = "feasible-min-objective";

            if mod(numel(varargin), 2) ~= 0
                error('SBSO:ArchiveBandSearch:InvalidNameValuePairs', ...
                    'Arguments must be provided as name-value pairs.');
            end

            for k = 1:2:numel(varargin)
                optionName = sbso.algorithms.ArchiveBandSearch.localValidateOptionName( ...
                    varargin{k});
                optionValue = varargin{k + 1};

                switch sbso.algorithms.ArchiveBandSearch.localNormaliseOptionName(optionName)
                    case 'name'
                        solverName = sbso.algorithms.ArchiveBandSearch.localValidateText( ...
                            optionValue, 'Name');

                    case 'solverid'
                        solverId = sbso.algorithms.ArchiveBandSearch.localValidateTextOrEmpty( ...
                            optionValue, 'SolverId');

                    case 'metadata'
                        metadata = sbso.algorithms.ArchiveBandSearch.localValidateStruct( ...
                            optionValue, 'Metadata');

                    case {'numcandidates', ...
                          'maxcandidateevaluations', ...
                          'candidatebudget', ...
                          'maxevaluations'}
                        options.NumCandidates = ...
                            sbso.algorithms.ArchiveBandSearch.localValidatePositiveInteger( ...
                            optionValue, 'NumCandidates');

                    case {'numinitialcandidates', ...
                          'initialcandidates', ...
                          'numexplorationcandidates'}
                        options.NumInitialCandidates = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateNonnegativeInteger( ...
                            optionValue, 'NumInitialCandidates');

                    case {'numreplicationspercandidate', ...
                          'replicationspercandidate', ...
                          'batchsize'}
                        options.NumReplicationsPerCandidate = ...
                            sbso.algorithms.ArchiveBandSearch.localValidatePositiveInteger( ...
                            optionValue, 'NumReplicationsPerCandidate');

                    case {'maxoptimisationreplications', ...
                          'maxoptimizationreplications', ...
                          'maxreplications', ...
                          'optimisationbudget', ...
                          'optimizationbudget'}
                        options.MaxOptimisationReplications = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateNonnegativeIntegerOrInf( ...
                            optionValue, 'MaxOptimisationReplications');

                    case {'candidateseed', 'seed', 'randomseed'}
                        options.CandidateSeed = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateSeed( ...
                            optionValue, 'CandidateSeed');

                    case {'candidatepoolsize', ...
                          'poolsize', ...
                          'numtrialcandidates', ...
                          'numcandidatepool'}
                        options.CandidatePoolSize = ...
                            sbso.algorithms.ArchiveBandSearch.localValidatePositiveInteger( ...
                            optionValue, 'CandidatePoolSize');

                    case {'localcandidateprobability', ...
                          'localprobability', ...
                          'localcandidatefraction', ...
                          'localcandidateweight'}
                        options.LocalCandidateProbability = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateFraction( ...
                            optionValue, 'LocalCandidateProbability');

                    case {'initialbandfraction', ...
                          'initialbandradiusfraction', ...
                          'initialbandwidthfraction'}
                        options.InitialBandFraction = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateFraction( ...
                            optionValue, 'InitialBandFraction');

                    case {'finalbandfraction', ...
                          'finalbandradiusfraction', ...
                          'finalbandwidthfraction'}
                        options.FinalBandFraction = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateFraction( ...
                            optionValue, 'FinalBandFraction');

                    case {'elitefraction', 'archiveelitefraction'}
                        options.EliteFraction = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateStrictPositiveFraction( ...
                            optionValue, 'EliteFraction');

                    case {'explorationweight', ...
                          'beta', ...
                          'acquisitionexplorationweight'}
                        options.ExplorationWeight = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateNonnegativeScalar( ...
                            optionValue, 'ExplorationWeight');

                    case {'explorationdecay', 'betadecay'}
                        options.ExplorationDecay = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateFraction( ...
                            optionValue, 'ExplorationDecay');

                    case {'lipschitzinflation', 'gamma', 'lipschitzgamma'}
                        options.LipschitzInflation = ...
                            sbso.algorithms.ArchiveBandSearch.localValidatePositiveScalar( ...
                            optionValue, 'LipschitzInflation');

                    case {'minimumlipschitz', 'minlipschitz'}
                        options.MinimumLipschitz = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateNonnegativeScalar( ...
                            optionValue, 'MinimumLipschitz');

                    case {'allowreevaluation', ...
                          'allowreevaluations', ...
                          'allowrepeatedevaluation', ...
                          'allowrepeatedevaluations'}
                        options.AllowReevaluation = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateLogical( ...
                            optionValue, 'AllowReevaluation');

                    case {'maxreplicationsperpoint', ...
                          'maxreplicationsperdecision', ...
                          'maxreplicationsperarchivepoint'}
                        options.MaxReplicationsPerPoint = ...
                            sbso.algorithms.ArchiveBandSearch.localValidatePositiveIntegerOrInf( ...
                            optionValue, 'MaxReplicationsPerPoint');

                    case {'duplicatetolerance', ...
                          'decisiontolerance', ...
                          'xtolerance'}
                        options.DuplicateTolerance = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateNonnegativeScalar( ...
                            optionValue, 'DuplicateTolerance');

                    case {'maxcandidategenerationattempts', ...
                          'maxgenerationattempts', ...
                          'maxsamplingattempts'}
                        options.MaxCandidateGenerationAttempts = ...
                            sbso.algorithms.ArchiveBandSearch.localValidatePositiveInteger( ...
                            optionValue, 'MaxCandidateGenerationAttempts');

                    case {'incumbentrule', 'selectionrule'}
                        options.IncumbentRule = ...
                            sbso.algorithms.ArchiveBandSearch.localValidateText( ...
                            optionValue, 'IncumbentRule');

                    otherwise
                        error('SBSO:ArchiveBandSearch:UnknownOption', ...
                            'Unknown ArchiveBandSearch option: %s.', optionName);
                end
            end

            if options.NumInitialCandidates > options.NumCandidates
                error('SBSO:ArchiveBandSearch:InvalidNumInitialCandidates', ...
                    'NumInitialCandidates cannot exceed NumCandidates.');
            end

            if options.FinalBandFraction > options.InitialBandFraction
                error('SBSO:ArchiveBandSearch:InvalidBandFractions', ...
                    'FinalBandFraction cannot exceed InitialBandFraction.');
            end

            if options.MaxReplicationsPerPoint < options.NumReplicationsPerCandidate
                error('SBSO:ArchiveBandSearch:InvalidMaxReplicationsPerPoint', ...
                    ['MaxReplicationsPerPoint must be at least ', ...
                     'NumReplicationsPerCandidate.']);
            end
        end

        function optionName = localValidateOptionName(value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:ArchiveBandSearch:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:ArchiveBandSearch:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function name = localNormaliseOptionName(value)
            name = lower(strtrim(value));
            name = regexprep(name, '[\s_\-]', '');
        end

        function text = localValidateText(value, name)
            if ischar(value)
                text = string(strtrim(value));
            elseif isstring(value) && isscalar(value)
                text = strtrim(value);
            else
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be a character vector or scalar string.', name);
            end

            if strlength(text) == 0
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be nonempty.', name);
            end
        end

        function text = localValidateTextOrEmpty(value, name)
            if isempty(value)
                text = "";
                return;
            end

            if ischar(value)
                text = string(strtrim(value));
            elseif isstring(value) && isscalar(value)
                text = strtrim(value);
            else
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be empty, a character vector, or a scalar string.', name);
            end
        end

        function value = localValidateStruct(value, name)
            if ~isstruct(value)
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be a struct.', name);
            end
        end

        function value = localValidatePositiveInteger(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 1 && floor(value) == value)
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be a positive integer scalar.', name);
            end

            value = double(value);
        end

        function value = localValidateNonnegativeInteger(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && floor(value) == value)
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be a nonnegative integer scalar.', name);
            end

            value = double(value);
        end

        function value = localValidateNonnegativeIntegerOrInf(value, name)
            if ~(isnumeric(value) && isscalar(value) && value >= 0 && ...
                    (isinf(value) || (isfinite(value) && floor(value) == value)))
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be a nonnegative integer scalar or Inf.', name);
            end

            value = double(value);
        end

        function value = localValidatePositiveIntegerOrInf(value, name)
            if ~(isnumeric(value) && isscalar(value) && value >= 1 && ...
                    (isinf(value) || (isfinite(value) && floor(value) == value)))
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be a positive integer scalar or Inf.', name);
            end

            value = double(value);
        end

        function value = localValidateSeed(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && value <= 2^32 - 1 && floor(value) == value)
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be an integer scalar in [0, 2^32 - 1].', name);
            end

            value = double(value);
        end

        function value = localValidateFraction(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && value <= 1)
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be a finite scalar in [0, 1].', name);
            end

            value = double(value);
        end

        function value = localValidateStrictPositiveFraction(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value > 0 && value <= 1)
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be a finite scalar in (0, 1].', name);
            end

            value = double(value);
        end

        function value = localValidateNonnegativeScalar(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0)
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be a finite nonnegative scalar.', name);
            end

            value = double(value);
        end

        function value = localValidatePositiveScalar(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value > 0)
                error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                    '%s must be a finite positive scalar.', name);
            end

            value = double(value);
        end

        function value = localValidateLogical(value, name)
            if islogical(value) && isscalar(value)
                value = logical(value);
                return;
            end

            if isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    (value == 0 || value == 1)
                value = logical(value);
                return;
            end

            error(['SBSO:ArchiveBandSearch:Invalid' name], ...
                '%s must be a scalar logical value.', name);
        end
    end
end
