classdef UncertaintyAwareLipschitzBandSearch < sbso.core.Solver
    %UNCERTAINTYAWARELIPSCHITZBANDSEARCH Uncertainty-aware finite-pool search.
    %
    %   UncertaintyAwareLipschitzBandSearch (UALBS) propagates pooled Monte
    %   Carlo standard errors into the spatial acquisition model while
    %   preserving the ArchiveBandSearch finite-pool search architecture.
    %   Every uncertainty radius is
    %
    %       UncertaintyMultiplier * pooled StandardError.
    %
    %   The resulting intervals are algorithmic uncertainty intervals and
    %   not confidence intervals. The empirical spatial parameter is a search
    %   quantity, not a certified Lipschitz constant. The lower and upper
    %   bands are algorithmic acquisition envelopes, not certified bounds on
    %   the objective.
    %
    %   Re-evaluation retains fixed full Monte Carlo batches and lets already
    %   archived points compete in the same uncertainty-informed acquisition
    %   calculation. It is not an optimal replication-allocation method.
    %
    %   solve() returns optimisation-time search information only. Final
    %   performance reporting requires separate post-optimisation validation.
    %   All evaluations pass through sbso.core.EvaluationOracle, and results
    %   are stored in sbso.archive.EvaluationArchive and sbso.core.SolverResult.
    %
    %   Scope is restricted to unconstrained scalar-objective minimisation
    %   over sbso.space.BoxSpace or sbso.space.IntegerBoxSpace with fixed
    %   batches containing at least two Monte Carlo replications. Integer
    %   lattice identity is exact; DuplicateTolerance applies to continuous
    %   BoxSpace comparisons.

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
        UncertaintyMultiplier
    end

    methods
        function obj = UncertaintyAwareLipschitzBandSearch(varargin)
            %UNCERTAINTYAWARELIPSCHITZBANDSEARCH Construct a UALBS solver.

            [solverName, solverId, options, metadata] = ...
                sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                parseConstructorInputs(varargin{:});

            obj@sbso.core.Solver( ...
                'Name', solverName, ...
                'SolverId', solverId, ...
                'Options', options, ...
                'Metadata', metadata);

            obj.NumCandidates = options.NumCandidates;
            obj.NumInitialCandidates = options.NumInitialCandidates;
            obj.NumReplicationsPerCandidate = ...
                options.NumReplicationsPerCandidate;
            obj.MaxOptimisationReplications = ...
                options.MaxOptimisationReplications;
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
            obj.MaxCandidateGenerationAttempts = ...
                options.MaxCandidateGenerationAttempts;
            obj.IncumbentRule = obj.validateIncumbentRule( ...
                options.IncumbentRule);
            obj.UncertaintyMultiplier = options.UncertaintyMultiplier;

            obj.Options.IncumbentRule = obj.IncumbentRule;
        end

        function result = solve(obj, problem)
            %SOLVE Run UALBS and return optimisation-time search information.

            problem = obj.validateProblem(problem);
            obj.validateSupportedProblem(problem);

            timerHandle = tic;
            oracle = problem.createEvaluationOracle();
            archive = obj.createArchive(problem);
            trace = obj.emptyUALBSTraceTable();

            budget = obj.createBudgetController( ...
                'MaxOptimisationReplications', ...
                    obj.effectiveReplicationBudget(), ...
                'MaxCandidateEvaluations', obj.NumCandidates);

            candidateStream = RandStream( ...
                'mt19937ar', ...
                'Seed', obj.CandidateSeed);

            terminationStatus = "completed";
            terminationReason = ...
                "Completed the configured uncertainty-aware search candidate count.";
            numIterations = 0;

            for iteration = 1:obj.NumCandidates
                if ~budget.canEvaluate(obj.NumReplicationsPerCandidate)
                    terminationStatus = "budget-exhausted";
                    terminationReason = ...
                        "The remaining optimisation budget cannot fund another full candidate-evaluation batch.";
                    break;
                end

                [x, searchDiagnostics] = obj.generateCandidate( ...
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

                wasReevaluation = archive.contains(x);
                numReplications = obj.replicationsForCandidate( ...
                    archive, x, budget, problem.DecisionSpace);

                if numReplications < obj.NumReplicationsPerCandidate || ...
                        ~budget.canEvaluate(numReplications)
                    terminationStatus = "budget-exhausted";
                    terminationReason = ...
                        "The remaining optimisation budget cannot fund the selected full candidate-evaluation batch.";
                    break;
                end

                evaluationResult = oracle.evaluate(x, numReplications);
                obj.validateEvaluationResultScope(evaluationResult);

                archive.update(evaluationResult);
                record = archive.getRecord(x);
                budget.consume(numReplications);

                trace = [trace; obj.ualbsTraceRow( ...
                    iteration, ...
                    budget, ...
                    record, ...
                    wasReevaluation, ...
                    searchDiagnostics)]; %#ok<AGROW>

                numIterations = iteration;
            end

            if numIterations == 0 && terminationStatus == "completed"
                terminationStatus = "no-evaluation";
                terminationReason = "No candidate was evaluated.";
            elseif numIterations == 0 && terminationStatus == "budget-exhausted"
                terminationStatus = "no-evaluation";
                terminationReason = ...
                    "No candidate was evaluated because the available budget was insufficient.";
            end

            [incumbentRecord, incumbentStatus, incumbentReason] = ...
                obj.selectFinalIncumbent(archive);

            if incumbentStatus ~= "ok"
                if numIterations > 0 || terminationStatus == "completed"
                    terminationStatus = incumbentStatus;
                    terminationReason = incumbentReason;
                end
            end

            resultArgs = { ...
                'ProblemName', obj.problemText(problem, 'Name'), ...
                'ProblemId', obj.problemText(problem, 'ProblemId'), ...
                'ObjectiveSense', obj.problemText(problem, 'ObjectiveSense'), ...
                'TerminationStatus', terminationStatus, ...
                'TerminationReason', terminationReason, ...
                'NumIterations', numIterations, ...
                'NumCandidateEvaluations', budget.CandidateEvaluationsUsed, ...
                'NumReplications', budget.OptimisationReplicationsUsed, ...
                'RuntimeSeconds', toc(timerHandle), ...
                'Archive', archive, ...
                'Trace', trace, ...
                'Options', obj.Options, ...
                'Metadata', obj.resultMetadata()};

            if ~isempty(incumbentRecord)
                resultArgs = [resultArgs, ...
                    {'IncumbentRecord', incumbentRecord}];
            end

            result = obj.createSolverResult(resultArgs{:});
            obj.UpdatedAt = obj.currentTimestamp();
        end
    end

    methods (Access = private)
        function validateSupportedProblem(~, problem)
            isBoxSpace = isa( ...
                problem.DecisionSpace, 'sbso.space.BoxSpace');
            isIntegerBoxSpace = isa( ...
                problem.DecisionSpace, 'sbso.space.IntegerBoxSpace');

            if ~(isBoxSpace || isIntegerBoxSpace)
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:UnsupportedDecisionSpace', ...
                    ['UALBS supports only sbso.space.BoxSpace and ', ...
                     'sbso.space.IntegerBoxSpace.']);
            end

            sense = lower(string(problem.ObjectiveSense));
            if sense ~= "minimize"
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:UnsupportedObjectiveSense', ...
                    'UALBS supports minimisation only.');
            end

            if problem.hasConstraints()
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:UnsupportedConstraints', ...
                    'UALBS supports unconstrained problems only.');
            end
        end

        function validateEvaluationResultScope(~, evaluationResult)
            if ~isa(evaluationResult, 'sbso.core.EvaluationResult') || ...
                    ~isa(evaluationResult.ObjectiveResult, ...
                        'sbso.estimation.EstimationResult')
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidObjectiveResult', ...
                    'UALBS requires an EvaluationResult with an objective EstimationResult.');
            end

            pooled = evaluationResult.ObjectiveResult;
            estimate = pooled.Estimate;
            standardError = pooled.StandardError;
            n = pooled.NumReplications;

            if ~(isnumeric(estimate) && isscalar(estimate) && ...
                    isfinite(estimate))
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidObjectiveEstimate', ...
                    'UALBS requires a finite scalar objective estimate.');
            end

            if ~(isnumeric(standardError) && isscalar(standardError) && ...
                    isfinite(standardError) && standardError >= 0)
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidObjectiveStandardError', ...
                    'UALBS requires a finite nonnegative scalar objective StandardError.');
            end

            if ~(isnumeric(n) && isscalar(n) && isfinite(n) && ...
                    n >= 1 && floor(n) == n)
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidObjectiveReplicationCount', ...
                    'UALBS requires a valid positive integer objective replication count.');
            end
        end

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
            metadata.algorithmFamily = ...
                "uncertainty-aware-lipschitz-band-search";
            metadata.numCandidates = obj.NumCandidates;
            metadata.numInitialCandidates = obj.NumInitialCandidates;
            metadata.numReplicationsPerCandidate = ...
                obj.NumReplicationsPerCandidate;
            metadata.maxOptimisationReplications = ...
                obj.MaxOptimisationReplications;
            metadata.candidateSeed = obj.CandidateSeed;
            metadata.candidatePoolSize = obj.CandidatePoolSize;
            metadata.localCandidateProbability = ...
                obj.LocalCandidateProbability;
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
            metadata.uncertaintyMultiplier = obj.UncertaintyMultiplier;

            metadata.uncertaintySource = ...
                "ArchiveRecord.PooledObjectiveResult.StandardError";
            metadata.uncertaintyInterpretation = ...
                "algorithmic-standard-error-radius";
            metadata.spatialParameterInterpretation = ...
                "empirical-search-parameter-not-certified-lipschitz-constant";
            metadata.bandInterpretation = ...
                "algorithmic-acquisition-envelope-not-confidence-bound";
            metadata.baselineReduction = ...
                "lambda-zero-point-estimate-archive-band-acquisition";
            metadata.fixedFullBatchEvaluation = true;
        end

        function [x, diagnostics] = generateCandidate( ...
                obj, space, archive, problem, iteration, stream)

            diagnostics = obj.emptySearchDiagnostics();

            if iteration <= obj.NumInitialCandidates || ...
                    obj.archiveIsEmpty(archive)
                x = obj.sampleEligibleDecision(space, archive, stream);
                return;
            end

            candidateSet = obj.buildCandidateSet( ...
                space, archive, problem, iteration, stream);

            if isempty(candidateSet)
                x = obj.sampleEligibleDecision(space, archive, stream);
                return;
            end

            [acquisition, allDiagnostics] = obj.acquisitionScores( ...
                candidateSet, space, archive, iteration);

            if isempty(acquisition) || any(~isfinite(acquisition))
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidAcquisition', ...
                    'UALBS acquisition scores must be finite.');
            end

            tieBreaker = (1:numel(acquisition))';
            ranking = [acquisition(:), tieBreaker];
            [~, order] = sortrows(ranking, [1 2]);
            selected = order(1);

            x = obj.projectDecision(space, candidateSet(selected, :));
            diagnostics = obj.selectSearchDiagnostics( ...
                allDiagnostics, selected);
        end

        function candidateSet = buildCandidateSet( ...
                obj, space, archive, problem, iteration, stream)

            candidateSet = zeros(0, 0);

            if obj.AllowReevaluation
                archivedCandidates = obj.eligibleArchivedDecisions( ...
                    space, archive, problem);

                for i = 1:size(archivedCandidates, 1)
                    candidateSet = obj.appendCandidate( ...
                        candidateSet, archivedCandidates(i, :));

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
                    x = obj.sampleLocalCandidate( ...
                        space, archive, problem, iteration, stream);
                else
                    x = obj.sampleDecision(space, stream);
                end

                if isempty(x)
                    continue;
                end

                x = obj.projectDecision(space, x);

                if ~obj.isCandidateEligible(space, archive, x) || ...
                        obj.candidateSetContains(candidateSet, x, space)
                    continue;
                end

                candidateSet = obj.appendCandidate(candidateSet, x);
            end
        end

        function x = sampleLocalCandidate( ...
                obj, space, archive, problem, iteration, stream)

            center = obj.selectBandCenter( ...
                space, archive, problem, stream);

            if isempty(center)
                x = obj.sampleDecision(space, stream);
                return;
            end

            progress = obj.localSearchProgress(iteration);
            bandWidth = obj.bandFraction(progress) .* ...
                (space.UpperBound - space.LowerBound);
            if isa(space, 'sbso.space.IntegerBoxSpace')
                localLower = max( ...
                    space.LowerBound, ceil(center - bandWidth));
                localUpper = min( ...
                    space.UpperBound, floor(center + bandWidth));
                localSpace = sbso.space.IntegerBoxSpace( ...
                    localLower, localUpper);
                x = localSpace.sample(1, stream);
            else
                perturbation = (2 .* rand(stream, size(center)) - 1) .* ...
                    bandWidth;

                x = center + perturbation;
                x = min(max(x, space.LowerBound), space.UpperBound);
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
            elseif numel(x) == size(candidateSet, 2)
                candidateSet(end + 1, :) = x;
            end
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
            if ~space.contains(x)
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

            currentReplications = ...
                obj.currentReplicationsAtDecision(archive, x, space);
            tf = obj.MaxReplicationsPerPoint - currentReplications >= ...
                obj.NumReplicationsPerCandidate;
        end

        function numReplications = replicationsForCandidate( ...
                obj, archive, x, budget, space)

            batchSize = obj.NumReplicationsPerCandidate;
            remainingBudget = obj.effectiveReplicationBudget() - ...
                budget.OptimisationReplicationsUsed;

            if remainingBudget < batchSize
                numReplications = 0;
                return;
            end

            if isfinite(obj.MaxReplicationsPerPoint)
                currentReplications = ...
                    obj.currentReplicationsAtDecision(archive, x, space);
                if obj.MaxReplicationsPerPoint - currentReplications < ...
                        batchSize
                    numReplications = 0;
                    return;
                end
            end

            numReplications = batchSize;
        end

        function progress = localSearchProgress(obj, iteration)
            firstLocalIteration = obj.NumInitialCandidates + 1;
            numLocalIterations = max( ...
                1, obj.NumCandidates - obj.NumInitialCandidates);

            progress = (iteration - firstLocalIteration) ./ ...
                max(1, numLocalIterations - 1);
            progress = min(max(progress, 0), 1);
        end

        function fraction = bandFraction(obj, progress)
            if obj.InitialBandFraction == 0
                fraction = 0;
            elseif obj.FinalBandFraction == 0
                fraction = obj.InitialBandFraction .* (1 - progress);
            else
                ratio = obj.FinalBandFraction ./ obj.InitialBandFraction;
                fraction = obj.InitialBandFraction .* ratio.^progress;
            end
        end

        function beta = explorationParameter(obj, iteration)
            localIteration = max( ...
                0, iteration - obj.NumInitialCandidates - 1);
            beta = obj.ExplorationWeight .* ...
                obj.ExplorationDecay.^localIteration;
        end

        function center = selectBandCenter( ...
                obj, space, archive, problem, stream)

            center = [];
            T = archive.toTable();

            if isempty(T) || height(T) == 0
                return;
            end

            rowIndices = obj.orderedArchiveRows( ...
                T, problem, obj.IncumbentRule, true);
            if isempty(rowIndices)
                return;
            end

            numElite = max(1, ceil(obj.EliteFraction * numel(rowIndices)));
            eliteRows = rowIndices(1:numElite);
            selected = eliteRows(randi(stream, numel(eliteRows)));

            center = obj.projectDecision( ...
                space, obj.rowDecision(T(selected, :)));
        end

        function X = eligibleArchivedDecisions( ...
                obj, space, archive, problem)

            X = zeros(0, 0);
            T = archive.toTable();

            if isempty(T) || height(T) == 0
                return;
            end

            rowIndices = obj.orderedArchiveRows( ...
                T, problem, obj.IncumbentRule, true);
            if isempty(rowIndices)
                return;
            end

            numElite = max(1, ceil(obj.EliteFraction * numel(rowIndices)));
            rowIndices = rowIndices(1:numElite);

            for i = 1:numel(rowIndices)
                x = obj.projectDecision( ...
                    space, obj.rowDecision(T(rowIndices(i), :)));

                if obj.isCandidateEligible(space, archive, x)
                    X = obj.appendCandidate(X, x);
                end
            end
        end

        function [acquisition, diagnostics] = acquisitionScores( ...
                obj, candidateSet, space, archive, iteration)

            [archiveX, estimates, standardErrors] = ...
                obj.archiveAcquisitionData(archive, space);

            radii = obj.UncertaintyMultiplier .* standardErrors;
            spatialParameter = obj.estimateSpatialParameter( ...
                archiveX, estimates, radii, space);
            beta = obj.explorationParameter(iteration);

            n = size(candidateSet, 1);
            lowerBand = NaN(n, 1);
            upperBand = NaN(n, 1);
            bandWidth = NaN(n, 1);
            acquisition = NaN(n, 1);

            lowerEndpoints = estimates - radii;
            upperEndpoints = estimates + radii;

            for i = 1:n
                distances = obj.decisionDistances( ...
                    candidateSet(i, :), archiveX, space);

                lowerBand(i) = max( ...
                    lowerEndpoints - spatialParameter .* distances);
                upperBand(i) = min( ...
                    upperEndpoints + spatialParameter .* distances);
                bandWidth(i) = max(0, upperBand(i) - lowerBand(i));
                acquisition(i) = lowerBand(i) - beta .* bandWidth(i);
            end

            diagnostics = struct();
            diagnostics.ExplorationParameter = ...
                repmat(beta, n, 1);
            diagnostics.EmpiricalSpatialParameter = ...
                repmat(spatialParameter, n, 1);
            diagnostics.LowerBandScore = lowerBand;
            diagnostics.UpperBandScore = upperBand;
            diagnostics.BandWidthScore = bandWidth;
            diagnostics.AcquisitionScore = acquisition;
        end

        function [X, estimates, standardErrors] = ...
                archiveAcquisitionData(obj, archive, space)

            records = archive.records();
            numRecords = numel(records);

            if numRecords == 0
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:EmptyAcquisitionArchive', ...
                    'UALBS acquisition requires at least one archive record.');
            end

            X = NaN(numRecords, space.Dimension);
            estimates = NaN(numRecords, 1);
            standardErrors = NaN(numRecords, 1);

            for i = 1:numRecords
                record = records{i};
                if ~isa(record, 'sbso.archive.ArchiveRecord')
                    error( ...
                        'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidArchiveRecord', ...
                        'UALBS acquisition requires ArchiveRecord objects.');
                end

                x = record.X;
                if ~(isnumeric(x) && isvector(x) && ...
                        numel(x) == space.Dimension && ...
                        all(isfinite(x(:))))
                    error( ...
                        'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidArchiveDecision', ...
                        ['Each archive decision must be finite and match ', ...
                         'the decision-space dimension.']);
                end

                x = reshape(double(x), 1, []);
                if ~space.contains(x)
                    error( ...
                        'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidArchiveDecision', ...
                        ['Each archive decision must belong to the ', ...
                         'configured decision space.']);
                end

                [estimate, standardError] = ...
                    obj.pooledObjectiveSummaries(record);

                X(i, :) = x;
                estimates(i) = estimate;
                standardErrors(i) = standardError;
            end
        end

        function [estimate, standardError] = ...
                pooledObjectiveSummaries(~, record)

            if ~isprop(record, 'PooledObjectiveResult') || ...
                    isempty(record.PooledObjectiveResult) || ...
                    ~isa(record.PooledObjectiveResult, ...
                        'sbso.estimation.EstimationResult')
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidPooledObjectiveResult', ...
                    'Each archive record must expose a pooled objective EstimationResult.');
            end

            pooled = record.PooledObjectiveResult;
            estimate = pooled.Estimate;
            standardError = pooled.StandardError;
            n = pooled.NumReplications;

            if ~(isnumeric(estimate) && isscalar(estimate) && ...
                    isfinite(estimate))
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidPooledObjectiveEstimate', ...
                    'Each pooled objective estimate must be a finite scalar.');
            end

            if ~(isnumeric(standardError) && isscalar(standardError) && ...
                    isfinite(standardError) && standardError >= 0)
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidPooledStandardError', ...
                    'Each pooled objective StandardError must be finite and nonnegative.');
            end

            if ~(isnumeric(n) && isscalar(n) && isfinite(n) && ...
                    n >= 1 && floor(n) == n)
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidPooledReplicationCount', ...
                    'Each pooled objective replication count must be a positive integer.');
            end

            estimate = double(estimate);
            standardError = double(standardError);
        end

        function spatialParameter = estimateSpatialParameter( ...
                obj, X, estimates, radii, space)

            if size(X, 1) < 2
                spatialParameter = double(obj.MinimumLipschitz);
                return;
            end

            maxSlope = 0;

            for i = 1:(size(X, 1) - 1)
                for j = (i + 1):size(X, 1)
                    distance = obj.decisionDistances( ...
                        X(i, :), X(j, :), space);

                    if ~(isscalar(distance) && isfinite(distance)) || ...
                            distance <= sqrt(eps)
                        error( ...
                            'SBSO:UncertaintyAwareLipschitzBandSearch:ZeroArchiveDistance', ...
                            'Distinct archive records must have positive scaled distance.');
                    end

                    separation = max(0, ...
                        abs(estimates(i) - estimates(j)) - ...
                        radii(i) - radii(j));
                    maxSlope = max(maxSlope, separation ./ distance);
                end
            end

            candidateSpatialParameter = obj.LipschitzInflation .* ...
                max(obj.MinimumLipschitz, maxSlope);

            if ~isscalar(candidateSpatialParameter)
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidSpatialParameter', ...
                    'The empirical spatial search parameter must be scalar.');
            end

            spatialParameter = double(candidateSpatialParameter);
            if ~(isfinite(spatialParameter) && spatialParameter > 0)
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidSpatialParameter', ...
                    'The empirical spatial search parameter must be finite and positive.');
            end
        end

        function distances = decisionDistances(~, x, X, space)
            x = reshape(double(x), 1, []);
            X = double(X);

            if size(X, 2) ~= numel(x) || ...
                    numel(x) ~= space.Dimension
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:DecisionDimensionMismatch', ...
                    ['Decision vectors must match the ', ...
                     'decision-space dimension.']);
            end

            scale = space.UpperBound - space.LowerBound;
            if isa(space, 'sbso.space.IntegerBoxSpace')
                varying = scale > 0;
                scaledDifference = zeros(size(X));
                scaledDifference(:, varying) = ...
                    (X(:, varying) - x(varying)) ./ scale(varying);
            else
                scaledDifference = (X - x) ./ scale;
            end
            distances = sqrt(sum(scaledDifference.^2, 2));
        end

        function diagnostics = selectSearchDiagnostics( ...
                ~, allDiagnostics, index)

            diagnostics = struct();
            diagnostics.ExplorationParameter = ...
                allDiagnostics.ExplorationParameter(index);
            diagnostics.EmpiricalSpatialParameter = ...
                allDiagnostics.EmpiricalSpatialParameter(index);
            diagnostics.LowerBandScore = ...
                allDiagnostics.LowerBandScore(index);
            diagnostics.UpperBandScore = ...
                allDiagnostics.UpperBandScore(index);
            diagnostics.BandWidthScore = ...
                allDiagnostics.BandWidthScore(index);
            diagnostics.AcquisitionScore = ...
                allDiagnostics.AcquisitionScore(index);
        end

        function diagnostics = emptySearchDiagnostics(~)
            diagnostics = struct();
            diagnostics.ExplorationParameter = NaN;
            diagnostics.EmpiricalSpatialParameter = NaN;
            diagnostics.LowerBandScore = NaN;
            diagnostics.UpperBandScore = NaN;
            diagnostics.BandWidthScore = NaN;
            diagnostics.AcquisitionScore = NaN;
        end

        function trace = emptyUALBSTraceTable(~)
            trace = table( ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                strings(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                false(0, 1), ...
                zeros(0, 1), ...
                cell(0, 1), ...
                false(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                zeros(0, 1), ...
                'VariableNames', { ...
                    'Iteration', ...
                    'CandidateEvaluationsUsed', ...
                    'OptimisationReplicationsUsed', ...
                    'XKey', ...
                    'ObjectiveEstimate', ...
                    'ObjectiveHalfWidth', ...
                    'IsFeasible', ...
                    'MaxViolation', ...
                    'X', ...
                    'WasReevaluation', ...
                    'PostEvaluationPooledStandardError', ...
                    'UncertaintyMultiplier', ...
                    'ExplorationParameter', ...
                    'EmpiricalSpatialParameter', ...
                    'LowerBandScore', ...
                    'UpperBandScore', ...
                    'BandWidthScore', ...
                    'AcquisitionScore'});
        end

        function row = ualbsTraceRow( ...
                obj, iteration, budget, record, wasReevaluation, diagnostics)

            baseRow = obj.traceRow(iteration, budget, record);
            [~, pooledStandardError] = ...
                obj.pooledObjectiveSummaries(record);
            x = reshape(double(record.X), 1, []);

            extraRow = table( ...
                {x}, ...
                logical(wasReevaluation), ...
                pooledStandardError, ...
                obj.UncertaintyMultiplier, ...
                diagnostics.ExplorationParameter, ...
                diagnostics.EmpiricalSpatialParameter, ...
                diagnostics.LowerBandScore, ...
                diagnostics.UpperBandScore, ...
                diagnostics.BandWidthScore, ...
                diagnostics.AcquisitionScore, ...
                'VariableNames', { ...
                    'X', ...
                    'WasReevaluation', ...
                    'PostEvaluationPooledStandardError', ...
                    'UncertaintyMultiplier', ...
                    'ExplorationParameter', ...
                    'EmpiricalSpatialParameter', ...
                    'LowerBandScore', ...
                    'UpperBandScore', ...
                    'BandWidthScore', ...
                    'AcquisitionScore'});

            row = [baseRow, extraRow];
        end

        function [record, status, reason] = ...
                selectFinalIncumbent(obj, archive)

            record = [];
            status = "ok";
            reason = "";

            if archive.numRecords() == 0
                status = "no-incumbent";
                reason = ...
                    "No incumbent could be selected because the archive is empty.";
                return;
            end

            try
                record = archive.getIncumbent(obj.IncumbentRule);
            catch ME
                if obj.IncumbentRule == "feasible-min-objective"
                    try
                        record = archive.getIncumbent("least-violating");
                        status = "no-feasible-incumbent";
                        reason = ...
                            "No feasible archive record was found; the least-violating record is returned as a diagnostic fallback.";
                        return;
                    catch
                    end
                end

                status = "no-incumbent";
                reason = "No incumbent could be selected from the archive.";
                if isempty(ME.identifier)
                    return;
                end
            end
        end

        function rowIndices = orderedArchiveRows( ...
                obj, T, problem, rule, allowInfeasibleFallback)

            rowIndices = [];
            n = height(T);
            if n == 0
                return;
            end

            rule = obj.validateIncumbentRule(rule);
            objective = obj.tableNumericColumn( ...
                T, 'ObjectiveEstimate', NaN(n, 1));
            violation = obj.tableNumericColumn( ...
                T, 'MaxViolation', zeros(n, 1));
            feasible = obj.tableLogicalColumn( ...
                T, 'IsFeasible', true(n, 1));

            objectiveSort = obj.objectiveSortValue(objective, problem);
            violationSort = max(double(violation(:)), 0);
            violationSort(~isfinite(violationSort)) = Inf;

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
            end

            primary(~isfinite(primary)) = Inf;
            secondary(~isfinite(secondary)) = Inf;
            idx = find(candidateMask);
            orderingMatrix = [primary(idx), secondary(idx), idx(:)];
            [~, order] = sortrows(orderingMatrix, [1 2 3]);
            rowIndices = idx(order);
        end

        function values = objectiveSortValue(~, objective, problem)
            values = double(objective(:));
            if lower(string(problem.ObjectiveSense)) == "maximize"
                values = -values;
            end
            values(~isfinite(values)) = Inf;
        end

        function tf = archiveIsEmpty(~, archive)
            tf = archive.numRecords() == 0;
        end

        function tf = archiveContains(obj, archive, x, space)
            tf = archive.contains(x);
            if tf || archive.numRecords() == 0
                return;
            end

            records = archive.records();
            for i = 1:numel(records)
                if obj.sameDecision(records{i}.X, x, space)
                    tf = true;
                    return;
                end
            end
        end

        function n = currentReplicationsAtDecision(obj, archive, x, space)
            n = 0;

            if archive.contains(x)
                n = double(archive.getRecord(x).TotalReplications);
                return;
            end

            records = archive.records();
            for i = 1:numel(records)
                if obj.sameDecision(records{i}.X, x, space)
                    n = double(records{i}.TotalReplications);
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

        function x = sampleDecision(~, space, stream)
            if isa(space, 'sbso.space.IntegerBoxSpace')
                x = space.sample(1, stream);
            else
                x = space.LowerBound + ...
                    rand(stream, size(space.LowerBound)) .* ...
                    (space.UpperBound - space.LowerBound);
                x = space.project(x);
            end
        end

        function x = projectDecision(~, space, x)
            x = space.project(reshape(double(x), 1, []));
            x = reshape(double(x), 1, []);
        end

        function x = rowDecision(~, row)
            if ~istable(row) || height(row) ~= 1 || ...
                    ~ismember('X', row.Properties.VariableNames)
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidArchiveRow', ...
                    'Archive rows must be one-row tables containing X.');
            end

            raw = row.X(1);
            if iscell(raw)
                raw = raw{1};
            end

            if isnumeric(raw)
                x = reshape(double(raw), 1, []);
                return;
            end

            decisionText = string(raw);
            decisionText = regexprep(decisionText, '[\[\],;]', ' ');
            values = sscanf(char(decisionText), '%f');

            if isempty(values)
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidDecisionText', ...
                    'Could not parse an archive decision vector.');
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

            className = 'UncertaintyAwareLipschitzBandSearch';
            solverName = "UncertaintyAwareLipschitzBandSearch";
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
            options.UncertaintyMultiplier = 1;

            if mod(numel(varargin), 2) ~= 0
                error( ...
                    ['SBSO:' className ':InvalidNameValuePairs'], ...
                    'Arguments must be provided as name-value pairs.');
            end

            for k = 1:2:numel(varargin)
                optionName = ...
                    sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                    localValidateOptionName(varargin{k});
                optionValue = varargin{k + 1};
                normalName = ...
                    sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                    localNormaliseOptionName(optionName);

                switch normalName
                    case 'name'
                        solverName = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateText(optionValue, 'Name');

                    case 'solverid'
                        solverId = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateTextOrEmpty(optionValue, 'SolverId');

                    case 'metadata'
                        metadata = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateStruct(optionValue, 'Metadata');

                    case {'numcandidates', 'maxcandidateevaluations', ...
                          'candidatebudget', 'maxevaluations'}
                        options.NumCandidates = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidatePositiveInteger( ...
                                optionValue, 'NumCandidates');

                    case {'numinitialcandidates', 'initialcandidates', ...
                          'numexplorationcandidates'}
                        options.NumInitialCandidates = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateNonnegativeInteger( ...
                                optionValue, 'NumInitialCandidates');

                    case {'numreplicationspercandidate', ...
                          'replicationspercandidate', 'batchsize'}
                        options.NumReplicationsPerCandidate = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidatePositiveInteger( ...
                                optionValue, ...
                                'NumReplicationsPerCandidate');

                    case {'maxoptimisationreplications', ...
                          'maxoptimizationreplications', 'maxreplications', ...
                          'optimisationbudget', 'optimizationbudget'}
                        options.MaxOptimisationReplications = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateNonnegativeIntegerOrInf( ...
                                optionValue, ...
                                'MaxOptimisationReplications');

                    case {'candidateseed', 'seed', 'randomseed'}
                        options.CandidateSeed = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateSeed(optionValue, 'CandidateSeed');

                    case {'candidatepoolsize', 'poolsize', ...
                          'numtrialcandidates', 'numcandidatepool'}
                        options.CandidatePoolSize = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidatePositiveInteger( ...
                                optionValue, 'CandidatePoolSize');

                    case {'localcandidateprobability', 'localprobability', ...
                          'localcandidatefraction', 'localcandidateweight'}
                        options.LocalCandidateProbability = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateFraction( ...
                                optionValue, 'LocalCandidateProbability');

                    case {'initialbandfraction', ...
                          'initialbandradiusfraction', ...
                          'initialbandwidthfraction'}
                        options.InitialBandFraction = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateFraction( ...
                                optionValue, 'InitialBandFraction');

                    case {'finalbandfraction', 'finalbandradiusfraction', ...
                          'finalbandwidthfraction'}
                        options.FinalBandFraction = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateFraction( ...
                                optionValue, 'FinalBandFraction');

                    case {'elitefraction', 'archiveelitefraction'}
                        options.EliteFraction = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateStrictPositiveFraction( ...
                                optionValue, 'EliteFraction');

                    case {'explorationweight', 'beta', ...
                          'acquisitionexplorationweight'}
                        options.ExplorationWeight = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateNonnegativeScalar( ...
                                optionValue, 'ExplorationWeight');

                    case {'explorationdecay', 'betadecay'}
                        options.ExplorationDecay = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateFraction( ...
                                optionValue, 'ExplorationDecay');

                    case {'lipschitzinflation', 'gamma', 'lipschitzgamma'}
                        options.LipschitzInflation = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateAtLeastOneScalar( ...
                                optionValue, 'LipschitzInflation');

                    case {'minimumlipschitz', 'minlipschitz'}
                        options.MinimumLipschitz = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidatePositiveScalar( ...
                                optionValue, 'MinimumLipschitz');

                    case {'allowreevaluation', 'allowreevaluations', ...
                          'allowrepeatedevaluation', ...
                          'allowrepeatedevaluations'}
                        options.AllowReevaluation = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateLogical( ...
                                optionValue, 'AllowReevaluation');

                    case {'maxreplicationsperpoint', ...
                          'maxreplicationsperdecision', ...
                          'maxreplicationsperarchivepoint'}
                        options.MaxReplicationsPerPoint = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidatePositiveIntegerOrInf( ...
                                optionValue, 'MaxReplicationsPerPoint');

                    case {'duplicatetolerance', 'decisiontolerance', ...
                          'xtolerance'}
                        options.DuplicateTolerance = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateNonnegativeScalar( ...
                                optionValue, 'DuplicateTolerance');

                    case {'maxcandidategenerationattempts', ...
                          'maxgenerationattempts', 'maxsamplingattempts'}
                        options.MaxCandidateGenerationAttempts = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidatePositiveInteger( ...
                                optionValue, ...
                                'MaxCandidateGenerationAttempts');

                    case {'incumbentrule', 'selectionrule'}
                        options.IncumbentRule = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateText(optionValue, 'IncumbentRule');

                    case {'uncertaintymultiplier', 'lambda'}
                        options.UncertaintyMultiplier = ...
                            sbso.algorithms.UncertaintyAwareLipschitzBandSearch. ...
                            localValidateNonnegativeScalar( ...
                                optionValue, 'UncertaintyMultiplier');

                    otherwise
                        error( ...
                            ['SBSO:' className ':UnknownOption'], ...
                            'Unknown UALBS option: %s.', optionName);
                end
            end

            if options.NumReplicationsPerCandidate < 2
                error( ...
                    ['SBSO:' className ...
                     ':InvalidNumReplicationsPerCandidate'], ...
                    'NumReplicationsPerCandidate must be at least 2.');
            end

            if options.NumInitialCandidates > options.NumCandidates
                error( ...
                    ['SBSO:' className ':InvalidNumInitialCandidates'], ...
                    'NumInitialCandidates cannot exceed NumCandidates.');
            end

            if options.FinalBandFraction > options.InitialBandFraction
                error( ...
                    ['SBSO:' className ':InvalidBandFractions'], ...
                    'FinalBandFraction cannot exceed InitialBandFraction.');
            end

            if options.MaxReplicationsPerPoint < ...
                    options.NumReplicationsPerCandidate
                error( ...
                    ['SBSO:' className ':InvalidMaxReplicationsPerPoint'], ...
                    ['MaxReplicationsPerPoint must be at least ', ...
                     'NumReplicationsPerCandidate.']);
            end
        end

        function optionName = localValidateOptionName(value)
            if isstring(value)
                if ~isscalar(value)
                    error( ...
                        'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error( ...
                    'SBSO:UncertaintyAwareLipschitzBandSearch:InvalidOptionName', ...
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
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be a character vector or scalar string.', name);
            end

            if strlength(text) == 0
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be nonempty.', name);
            end
        end

        function text = localValidateTextOrEmpty(value, name)
            if isempty(value)
                text = "";
            elseif ischar(value)
                text = string(strtrim(value));
            elseif isstring(value) && isscalar(value)
                text = strtrim(value);
            else
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be empty, a character vector, or a scalar string.', ...
                    name);
            end
        end

        function value = localValidateStruct(value, name)
            if ~isstruct(value)
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be a struct.', name);
            end
        end

        function value = localValidatePositiveInteger(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 1 && floor(value) == value)
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be a positive integer scalar.', name);
            end
            value = double(value);
        end

        function value = localValidateNonnegativeInteger(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && floor(value) == value)
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be a nonnegative integer scalar.', name);
            end
            value = double(value);
        end

        function value = localValidateNonnegativeIntegerOrInf(value, name)
            if ~(isnumeric(value) && isscalar(value) && value >= 0 && ...
                    (isinf(value) || ...
                    (isfinite(value) && floor(value) == value)))
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be a nonnegative integer scalar or Inf.', name);
            end
            value = double(value);
        end

        function value = localValidatePositiveIntegerOrInf(value, name)
            if ~(isnumeric(value) && isscalar(value) && value >= 1 && ...
                    (isinf(value) || ...
                    (isfinite(value) && floor(value) == value)))
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be a positive integer scalar or Inf.', name);
            end
            value = double(value);
        end

        function value = localValidateSeed(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && value <= 2^32 - 1 && ...
                    floor(value) == value)
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be an integer scalar in [0, 2^32 - 1].', name);
            end
            value = double(value);
        end

        function value = localValidateFraction(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && value <= 1)
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be a finite scalar in [0, 1].', name);
            end
            value = double(value);
        end

        function value = localValidateStrictPositiveFraction(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value > 0 && value <= 1)
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be a finite scalar in (0, 1].', name);
            end
            value = double(value);
        end

        function value = localValidateNonnegativeScalar(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0)
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be a finite nonnegative scalar.', name);
            end
            value = double(value);
        end

        function value = localValidatePositiveScalar(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value > 0)
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be a finite positive scalar.', name);
            end
            value = double(value);
        end

        function value = localValidateAtLeastOneScalar(value, name)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 1)
                error( ...
                    ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                    '%s must be a finite scalar greater than or equal to 1.', ...
                    name);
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

            error( ...
                ['SBSO:UncertaintyAwareLipschitzBandSearch:Invalid' name], ...
                '%s must be a scalar logical value.', name);
        end
    end
end
