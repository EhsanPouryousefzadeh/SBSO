classdef testArchiveBandSearch < matlab.unittest.TestCase
    %TESTARCHIVEBANDSEARCH Unit tests for sbso.algorithms.ArchiveBandSearch.
    %
    %   These tests verify constructor validation, budget accounting,
    %   archive/trace generation, deterministic candidate generation,
    %   incumbent selection, objective-sense handling, and controlled
    %   behaviour when no feasible archive record exists.

    methods (Test)
        function testConstructorDefaults(testCase)
            solver = sbso.algorithms.ArchiveBandSearch();

            testCase.verifyEqual(string(solver.Name), "ArchiveBandSearch");
            testCase.verifyTrue(strlength(string(solver.SolverId)) > 0);

            testCase.verifyEqual(solver.NumCandidates, 50);
            testCase.verifyEqual(solver.NumInitialCandidates, 10);
            testCase.verifyEqual(solver.NumReplicationsPerCandidate, 10);
            testCase.verifyEqual(solver.MaxOptimisationReplications, Inf);
            testCase.verifyEqual(solver.CandidateSeed, 1);
            testCase.verifyEqual(solver.CandidatePoolSize, 20);
            testCase.verifyEqual(solver.LocalCandidateProbability, 0.85);
            testCase.verifyEqual(solver.InitialBandFraction, 0.25);
            testCase.verifyEqual(solver.FinalBandFraction, 0.05);
            testCase.verifyEqual(solver.EliteFraction, 0.25);
            testCase.verifyEqual(solver.DuplicateTolerance, 1e-10);
            testCase.verifyEqual(solver.MaxCandidateGenerationAttempts, 200);
            testCase.verifyEqual(string(solver.IncumbentRule), "feasible-min-objective");

            testCase.verifyTrue(isstruct(solver.Options));
            testCase.verifyTrue(isstruct(solver.Metadata));
        end

        function testConstructorNameValueArguments(testCase)
            metadata = struct('caseStudy', 'toy');

            solver = sbso.algorithms.ArchiveBandSearch( ...
                'Name', 'ABS-custom', ...
                'SolverId', 'abs_001', ...
                'NumCandidates', 12, ...
                'NumInitialCandidates', 4, ...
                'NumReplicationsPerCandidate', 5, ...
                'MaxOptimisationReplications', 60, ...
                'CandidateSeed', 101, ...
                'LocalCandidateProbability', 0.60, ...
                'InitialBandFraction', 0.30, ...
                'FinalBandFraction', 0.05, ...
                'EliteFraction', 0.30, ...
                'IncumbentRule', 'min-objective', ...
                'Metadata', metadata);

            testCase.verifyEqual(string(solver.Name), "ABS-custom");
            testCase.verifyEqual(string(solver.SolverId), "abs_001");

            testCase.verifyEqual(solver.NumCandidates, 12);
            testCase.verifyEqual(solver.NumInitialCandidates, 4);
            testCase.verifyEqual(solver.NumReplicationsPerCandidate, 5);
            testCase.verifyEqual(solver.MaxOptimisationReplications, 60);
            testCase.verifyEqual(solver.CandidateSeed, 101);
            testCase.verifyEqual(solver.LocalCandidateProbability, 0.60);
            testCase.verifyEqual(solver.InitialBandFraction, 0.30);
            testCase.verifyEqual(solver.FinalBandFraction, 0.05);
            testCase.verifyEqual(solver.EliteFraction, 0.30);
            testCase.verifyEqual(string(solver.IncumbentRule), "min-objective");

            testCase.verifyEqual(solver.Metadata.caseStudy, 'toy');

            testCase.verifyEqual(solver.getOption('NumCandidates'), 12);
            testCase.verifyEqual(solver.getOption('NumInitialCandidates'), 4);
            testCase.verifyEqual(solver.getOption('NumReplicationsPerCandidate'), 5);
            testCase.verifyEqual(solver.getOption('CandidateSeed'), 101);
            testCase.verifyEqual(solver.getOption('LocalCandidateProbability'), 0.60);
        end

        function testAdditionalConstructorOptions(testCase)
            solver = sbso.algorithms.ArchiveBandSearch( ...
                'CandidatePoolSize', 7, ...
                'ExplorationWeight', 0.75, ...
                'ExplorationDecay', 0.90, ...
                'LipschitzInflation', 1.50, ...
                'MinimumLipschitz', 1e-6, ...
                'AllowReevaluation', true, ...
                'MaxReplicationsPerPoint', 20, ...
                'DuplicateTolerance', 1e-8, ...
                'MaxCandidateGenerationAttempts', 50);

            testCase.verifyEqual(solver.CandidatePoolSize, 7);
            testCase.verifyEqual(solver.ExplorationWeight, 0.75);
            testCase.verifyEqual(solver.ExplorationDecay, 0.90);
            testCase.verifyEqual(solver.LipschitzInflation, 1.50);
            testCase.verifyEqual(solver.MinimumLipschitz, 1e-6);
            testCase.verifyTrue(solver.AllowReevaluation);
            testCase.verifyEqual(solver.MaxReplicationsPerPoint, 20);
            testCase.verifyEqual(solver.DuplicateTolerance, 1e-8);
            testCase.verifyEqual(solver.MaxCandidateGenerationAttempts, 50);

            testCase.verifyEqual(solver.getOption('CandidatePoolSize'), 7);
            testCase.verifyEqual(solver.getOption('ExplorationWeight'), 0.75);
            testCase.verifyEqual(solver.getOption('ExplorationDecay'), 0.90);
            testCase.verifyEqual(solver.getOption('LipschitzInflation'), 1.50);
            testCase.verifyEqual(solver.getOption('MinimumLipschitz'), 1e-6);
            testCase.verifyEqual(solver.getOption('AllowReevaluation'), true);
            testCase.verifyEqual(solver.getOption('MaxReplicationsPerPoint'), 20);
            testCase.verifyEqual(solver.getOption('DuplicateTolerance'), 1e-8);
            testCase.verifyEqual(solver.getOption('MaxCandidateGenerationAttempts'), 50);
        end

        function testSolveReturnsSolverResult(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            solver = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 8, ...
                'NumInitialCandidates', 3, ...
                'NumReplicationsPerCandidate', 4, ...
                'CandidateSeed', 101);

            result = solver.solve(problem);

            testCase.verifyTrue(isa(result, 'sbso.core.SolverResult'));

            T = result.toTable();

            testCase.verifyEqual(string(T.SolverName(1)), "ArchiveBandSearch");
            testCase.verifyEqual(string(T.ProblemName(1)), "archiveBandToyProblem");
            testCase.verifyEqual(string(T.ObjectiveSense(1)), "minimize");
            testCase.verifyEqual(string(T.TerminationStatus(1)), "completed");

            testCase.verifyEqual(T.NumIterations(1), 8);
            testCase.verifyEqual(T.NumCandidateEvaluations(1), 8);
            testCase.verifyEqual(T.NumReplications(1), 32);

            testCase.verifyTrue(T.HasArchive(1));
            testCase.verifyTrue(T.HasIncumbent(1));
        end

        function testResultMetadataContainsAlgorithmOptions(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            solver = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 4, ...
                'NumInitialCandidates', 1, ...
                'NumReplicationsPerCandidate', 2, ...
                'CandidatePoolSize', 6, ...
                'LocalCandidateProbability', 0.40, ...
                'ExplorationWeight', 0.70, ...
                'ExplorationDecay', 0.95, ...
                'LipschitzInflation', 1.40, ...
                'MinimumLipschitz', 1e-7, ...
                'CandidateSeed', 11);

            result = solver.solve(problem);

            metadata = result.Metadata;

            testCase.verifyEqual(string(metadata.algorithmClass), ...
                "sbso.algorithms.ArchiveBandSearch");
            testCase.verifyEqual(metadata.numCandidates, 4);
            testCase.verifyEqual(metadata.numInitialCandidates, 1);
            testCase.verifyEqual(metadata.numReplicationsPerCandidate, 2);
            testCase.verifyEqual(metadata.candidatePoolSize, 6);
            testCase.verifyEqual(metadata.localCandidateProbability, 0.40);
            testCase.verifyEqual(metadata.explorationWeight, 0.70);
            testCase.verifyEqual(metadata.explorationDecay, 0.95);
            testCase.verifyEqual(metadata.lipschitzInflation, 1.40);
            testCase.verifyEqual(metadata.minimumLipschitz, 1e-7);
            testCase.verifyEqual(metadata.candidateSeed, 11);
        end

        function testArchiveAndTraceHaveExpectedSize(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            solver = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 10, ...
                'NumInitialCandidates', 4, ...
                'NumReplicationsPerCandidate', 3, ...
                'CandidateSeed', 17);

            result = solver.solve(problem);

            archiveTable = result.archiveTable();
            traceTable = result.traceTable();

            testCase.verifyEqual(height(archiveTable), 10);
            testCase.verifyEqual(height(traceTable), 10);

            testCase.verifyEqual(traceTable.Iteration, (1:10)');
            testCase.verifyEqual(traceTable.CandidateEvaluationsUsed, (1:10)');
            testCase.verifyEqual(traceTable.OptimisationReplicationsUsed, (3:3:30)');

            testCase.verifyTrue(all(isfinite(archiveTable.ObjectiveEstimate)));
            testCase.verifyTrue(all(isfinite(traceTable.ObjectiveEstimate)));
        end

        function testBudgetExhaustionStopsEarly(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            solver = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 10, ...
                'NumInitialCandidates', 3, ...
                'NumReplicationsPerCandidate', 4, ...
                'MaxOptimisationReplications', 10, ...
                'CandidateSeed', 101);

            result = solver.solve(problem);
            T = result.toTable();

            testCase.verifyEqual(string(T.TerminationStatus(1)), "budget-exhausted");
            testCase.verifyEqual(T.NumIterations(1), 2);
            testCase.verifyEqual(T.NumCandidateEvaluations(1), 2);
            testCase.verifyEqual(T.NumReplications(1), 8);

            testCase.verifyEqual(height(result.traceTable()), 2);
            testCase.verifyEqual(height(result.archiveTable()), 2);
        end

        function testAllowReevaluationRespectsReplicationCap(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            solver = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 3, ...
                'NumInitialCandidates', 1, ...
                'NumReplicationsPerCandidate', 3, ...
                'CandidatePoolSize', 1, ...
                'AllowReevaluation', true, ...
                'MaxReplicationsPerPoint', 6, ...
                'CandidateSeed', 123);

            result = solver.solve(problem);

            archiveTable = result.archiveTable();
            traceTable = result.traceTable();

            testCase.verifyEqual(height(traceTable), 3);
            testCase.verifyEqual(sum(archiveTable.TotalReplications), 9);
            testCase.verifyLessThanOrEqual(max(archiveTable.TotalReplications), 6);
            testCase.verifyTrue(any(archiveTable.TotalReplications == 6));
        end

        function testDistinctNearbyDecisionsHaveSeparateReplicationCounts(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            solver = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 2, ...
                'NumInitialCandidates', 2, ...
                'NumReplicationsPerCandidate', 1, ...
                'AllowReevaluation', true, ...
                'MaxReplicationsPerPoint', 1, ...
                'DuplicateTolerance', 10, ...
                'MaxCandidateGenerationAttempts', 5, ...
                'CandidateSeed', 123);

            result = solver.solve(problem);
            archiveTable = result.archiveTable();

            testCase.verifyEqual(string(result.TerminationStatus), "completed");
            testCase.verifyEqual(result.NumCandidateEvaluations, 2);
            testCase.verifyEqual(result.NumReplications, 2);
            testCase.verifyEqual(height(archiveTable), 2);
            testCase.verifyEqual(numel(unique(string(archiveTable.XKey))), 2);
            testCase.verifyEqual(archiveTable.TotalReplications, ones(2, 1));
        end

        function testDeterministicCandidateSeed(testCase)
            problem1 = testCase.makeUnconstrainedProblem("minimize");
            problem2 = testCase.makeUnconstrainedProblem("minimize");

            solver1 = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 9, ...
                'NumInitialCandidates', 3, ...
                'NumReplicationsPerCandidate', 2, ...
                'CandidateSeed', 777);

            solver2 = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 9, ...
                'NumInitialCandidates', 3, ...
                'NumReplicationsPerCandidate', 2, ...
                'CandidateSeed', 777);

            result1 = solver1.solve(problem1);
            result2 = solver2.solve(problem2);

            trace1 = result1.traceTable();
            trace2 = result2.traceTable();

            testCase.verifyEqual(string(trace1.XKey), string(trace2.XKey));
            testCase.verifyEqual(trace1.ObjectiveEstimate, trace2.ObjectiveEstimate, ...
                'AbsTol', 1e-12);
        end

        function testDifferentCandidateSeedsChangeCandidateSequence(testCase)
            problem1 = testCase.makeUnconstrainedProblem("minimize");
            problem2 = testCase.makeUnconstrainedProblem("minimize");

            solver1 = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 9, ...
                'NumInitialCandidates', 3, ...
                'NumReplicationsPerCandidate', 2, ...
                'CandidateSeed', 111);

            solver2 = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 9, ...
                'NumInitialCandidates', 3, ...
                'NumReplicationsPerCandidate', 2, ...
                'CandidateSeed', 222);

            result1 = solver1.solve(problem1);
            result2 = solver2.solve(problem2);

            trace1 = result1.traceTable();
            trace2 = result2.traceTable();

            testCase.verifyFalse(isequal(string(trace1.XKey), string(trace2.XKey)));
        end

        function testIncumbentMatchesMinimumObjectiveInUnconstrainedProblem(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            solver = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 12, ...
                'NumInitialCandidates', 4, ...
                'NumReplicationsPerCandidate', 3, ...
                'CandidateSeed', 101, ...
                'IncumbentRule', 'min-objective');

            result = solver.solve(problem);

            summary = result.toTable();
            archiveTable = result.archiveTable();

            expectedBest = min(archiveTable.ObjectiveEstimate);

            testCase.verifyEqual( ...
                summary.IncumbentObjectiveEstimate(1), ...
                expectedBest, ...
                'AbsTol', 1e-12);
        end

        function testObjectiveSenseMaximize(testCase)
            problem = testCase.makeUnconstrainedProblem("maximize");

            solver = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 12, ...
                'NumInitialCandidates', 4, ...
                'NumReplicationsPerCandidate', 3, ...
                'CandidateSeed', 101, ...
                'IncumbentRule', 'min-objective');

            result = solver.solve(problem);

            summary = result.toTable();
            archiveTable = result.archiveTable();

            expectedBest = max(archiveTable.ObjectiveEstimate);

            testCase.verifyEqual(string(summary.ObjectiveSense(1)), "maximize");
            testCase.verifyEqual( ...
                summary.IncumbentObjectiveEstimate(1), ...
                expectedBest, ...
                'AbsTol', 1e-12);
        end

        function testNoFeasibleCandidateProducesControlledTermination(testCase)
            problem = testCase.makeAlwaysInfeasibleProblem();

            solver = sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 6, ...
                'NumInitialCandidates', 2, ...
                'NumReplicationsPerCandidate', 3, ...
                'CandidateSeed', 101, ...
                'IncumbentRule', 'feasible-min-objective');

            result = solver.solve(problem);

            summary = result.toTable();

            testCase.verifyEqual(string(summary.TerminationStatus(1)), ...
                "no-feasible-incumbent");

            testCase.verifyTrue(summary.HasArchive(1));
            testCase.verifyTrue(summary.HasIncumbent(1));
            testCase.verifyFalse(summary.IncumbentIsFeasible(1));
            testCase.verifyGreaterThan(summary.IncumbentMaxViolation(1), 0);

            archiveTable = result.archiveTable();
            testCase.verifyFalse(any(archiveTable.IsFeasible));
        end

        function testSolveRejectsInvalidProblem(testCase)
            solver = sbso.algorithms.ArchiveBandSearch();

            testCase.expectAnyError(@() solver.solve(struct()));
            testCase.expectAnyError(@() solver.solve([]));
        end

        function testInvalidConstructorArgumentsThrow(testCase)
            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 0));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'NumInitialCandidates', -1));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'NumCandidates', 5, ...
                'NumInitialCandidates', 6));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'NumReplicationsPerCandidate', 0));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'MaxOptimisationReplications', -1));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'CandidateSeed', -1));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'InitialBandFraction', 1.2));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'InitialBandFraction', 0.10, ...
                'FinalBandFraction', 0.20));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'EliteFraction', 0));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'Metadata', 123));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'UnknownOption', 1));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'LocalCandidateProbability', -0.1));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'LocalCandidateProbability', 1.1));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'NumReplicationsPerCandidate', 5, ...
                'MaxReplicationsPerPoint', 4));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'MaxCandidateGenerationAttempts', 0));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'CandidatePoolSize', 0));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'ExplorationWeight', -0.1));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'ExplorationDecay', -0.1));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'ExplorationDecay', 1.1));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'LipschitzInflation', 0));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'MinimumLipschitz', -1e-6));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'DuplicateTolerance', -1e-8));

            testCase.expectAnyError(@() sbso.algorithms.ArchiveBandSearch( ...
                'AllowReevaluation', "yes"));
        end
    end

    methods (Access = private)
        function problem = makeUnconstrainedProblem(~, objectiveSense)
            if nargin < 2
                objectiveSense = "minimize";
            end

            space = sbso.space.BoxSpace([-5 -5], [5 5]);

            sim = sbso.simulation.FunctionSimulator(@(x, ctx) struct( ...
                'objective', sum(x.^2)), ...
                'Name', 'archiveBandToySimulator');

            if strcmpi(string(objectiveSense), "maximize")
                objectiveMap = @(out, x, ctx) -out.objective;
            else
                objectiveMap = @(out, x, ctx) out.objective;
            end

            problem = sbso.core.Problem( ...
                'Name', 'archiveBandToyProblem', ...
                'DecisionSpace', space, ...
                'Simulator', sim, ...
                'ObjectiveMap', objectiveMap, ...
                'ObjectiveSense', objectiveSense, ...
                'Estimator', sbso.estimation.MeanEstimator(), ...
                'RNGManager', sbso.rng.RNGManager(12345), ...
                'Metadata', struct('testProblem', 'archiveBandUnconstrained'));
        end

        function problem = makeAlwaysInfeasibleProblem(~)
            space = sbso.space.BoxSpace([-5 -5], [5 5]);

            sim = sbso.simulation.FunctionSimulator(@(x, ctx) struct( ...
                'objective', sum(x.^2), ...
                'constraint', 1.0), ...
                'Name', 'archiveBandAlwaysInfeasibleSimulator');

            audit = sbso.constraints.FeasibilityAudit( ...
                'Rule', 'point-estimate', ...
                'Tolerance', 0, ...
                'ConstraintNames', "alwaysInfeasible");

            problem = sbso.core.Problem( ...
                'Name', 'archiveBandAlwaysInfeasibleProblem', ...
                'DecisionSpace', space, ...
                'Simulator', sim, ...
                'ObjectiveMap', @(out, x, ctx) out.objective, ...
                'ConstraintMap', @(out, x, ctx) out.constraint, ...
                'ObjectiveSense', 'minimize', ...
                'Estimator', sbso.estimation.MeanEstimator(), ...
                'RNGManager', sbso.rng.RNGManager(12345), ...
                'FeasibilityAudit', audit, ...
                'Metadata', struct('testProblem', 'archiveBandAlwaysInfeasible'));
        end

        function expectAnyError(testCase, f)
            didThrow = false;

            try
                f();
            catch
                didThrow = true;
            end

            testCase.verifyTrue(didThrow, ...
                'Expected an error, but no error was thrown.');
        end
    end
end
