classdef testSolver < matlab.unittest.TestCase
    %TESTSOLVER Unit tests for sbso.core.Solver.
    %
    %   These tests verify the abstract Solver base contract through a
    %   separate concrete subclass, LocalConcreteSolver. They test solver
    %   identity, option handling, protected helper methods, trace
    %   construction, budget/archive creation, and SolverResult construction.
    %
    %   The tests intentionally avoid testing a specific optimisation
    %   strategy. Algorithmic behaviour is tested in concrete solver tests,
    %   for example testRandomSearch.

    methods (Test)
        function testConstructorDefaults(testCase)
            solver = LocalConcreteSolver();

            testCase.verifyEqual(string(solver.Name), "LocalConcreteSolver");
            testCase.verifyTrue(strlength(string(solver.SolverId)) > 0);
            testCase.verifyTrue(isstruct(solver.Options));
            testCase.verifyTrue(isstruct(solver.Metadata));
            testCase.verifyTrue(strlength(string(solver.CreatedAt)) > 0);
            testCase.verifyTrue(strlength(string(solver.UpdatedAt)) > 0);
        end

        function testConstructorNameValueArguments(testCase)
            options = struct( ...
                'NumCandidates', 10, ...
                'NumReplicationsPerCandidate', 5);

            metadata = struct('purpose', 'unit-test');

            solver = LocalConcreteSolver( ...
                'Name', 'TestSolver', ...
                'SolverId', 'solver_001', ...
                'Options', options, ...
                'Metadata', metadata);

            testCase.verifyEqual(string(solver.Name), "TestSolver");
            testCase.verifyEqual(string(solver.SolverId), "solver_001");
            testCase.verifyEqual(solver.Options.NumCandidates, 10);
            testCase.verifyEqual(solver.Options.NumReplicationsPerCandidate, 5);
            testCase.verifyEqual(solver.Metadata.purpose, 'unit-test');
        end

        function testGetOptionSetOptionAndHasOption(testCase)
            solver = LocalConcreteSolver();

            testCase.verifyFalse(solver.hasOption('NumCandidates'));
            testCase.verifyEqual(solver.getOption('NumCandidates'), []);
            testCase.verifyEqual(solver.getOption('NumCandidates', 99), 99);

            solver.setOption('NumCandidates', 25);

            testCase.verifyTrue(solver.hasOption('NumCandidates'));
            testCase.verifyEqual(solver.getOption('NumCandidates'), 25);

            solver.setOption('CandidateSeed', 12345);

            testCase.verifyTrue(solver.hasOption('CandidateSeed'));
            testCase.verifyEqual(solver.getOption('CandidateSeed'), 12345);
        end

        function testOptionFieldNameSupportsNonIdentifierNames(testCase)
            solver = LocalConcreteSolver();

            solver.setOption('candidate seed', 77);

            testCase.verifyTrue(solver.hasOption('candidate seed'));
            testCase.verifyEqual(solver.getOption('candidate seed'), 77);
        end

        function testToStruct(testCase)
            solver = LocalConcreteSolver( ...
                'Name', 'TestSolver', ...
                'SolverId', 'solver_001', ...
                'Options', struct('NumCandidates', 10), ...
                'Metadata', struct('caseStudy', 'toy'));

            s = solver.toStruct();

            testCase.verifyTrue(isstruct(s));
            testCase.verifyTrue(isfield(s, 'name'));
            testCase.verifyTrue(isfield(s, 'solverId'));
            testCase.verifyTrue(isfield(s, 'className'));
            testCase.verifyTrue(isfield(s, 'options'));
            testCase.verifyTrue(isfield(s, 'metadata'));
            testCase.verifyTrue(isfield(s, 'createdAt'));
            testCase.verifyTrue(isfield(s, 'updatedAt'));

            testCase.verifyEqual(string(s.name), "TestSolver");
            testCase.verifyEqual(string(s.solverId), "solver_001");
            testCase.verifyEqual(string(s.className), "LocalConcreteSolver");
            testCase.verifyEqual(s.options.NumCandidates, 10);
            testCase.verifyEqual(s.metadata.caseStudy, 'toy');
        end

        function testToTable(testCase)
            solver = LocalConcreteSolver( ...
                'Name', 'TestSolver', ...
                'SolverId', 'solver_001');

            T = solver.toTable();

            expectedColumns = { ...
                'Name', ...
                'SolverId', ...
                'ClassName', ...
                'CreatedAt', ...
                'UpdatedAt'};

            testCase.verifyEqual(height(T), 1);
            testCase.verifyEqual(T.Properties.VariableNames, expectedColumns);
            testCase.verifyEqual(string(T.Name(1)), "TestSolver");
            testCase.verifyEqual(string(T.SolverId(1)), "solver_001");
            testCase.verifyEqual(string(T.ClassName(1)), "LocalConcreteSolver");
        end

        function testSolveReturnsSolverResult(testCase)
            solver = LocalConcreteSolver( ...
                'Name', 'TestSolver', ...
                'SolverId', 'solver_001');

            problem = testCase.makeToyProblem();

            result = solver.solve(problem);

            testCase.verifyInstanceOf(result, 'sbso.core.SolverResult');
            testCase.verifyEqual(string(result.SolverName), "TestSolver");
            testCase.verifyEqual(string(result.SolverId), "solver_001");
            testCase.verifyEqual(string(result.ProblemName), string(problem.Name));
            testCase.verifyEqual(string(result.ProblemId), string(problem.ProblemId));
            testCase.verifyEqual(string(result.TerminationStatus), "completed");
        end

        function testValidateProblemAcceptsProblem(testCase)
            solver = LocalConcreteSolver();
            problem = testCase.makeToyProblem();

            out = solver.exposeValidateProblem(problem);

            testCase.verifyInstanceOf(out, 'sbso.core.Problem');
            testCase.verifyEqual(string(out.Name), string(problem.Name));
            testCase.verifyEqual(string(out.ProblemId), string(problem.ProblemId));
            testCase.verifyEqual(string(out.ObjectiveSense), string(problem.ObjectiveSense));
        end

        function testValidateProblemRejectsInvalidInput(testCase)
            solver = LocalConcreteSolver();

            testCase.expectAnyError(@() solver.exposeValidateProblem(struct()));
            testCase.expectAnyError(@() solver.solve(struct()));
        end

        function testCreateArchive(testCase)
            solver = LocalConcreteSolver();
            problem = testCase.makeToyProblem();

            archive = solver.exposeCreateArchive(problem);

            testCase.verifyInstanceOf(archive, 'sbso.archive.EvaluationArchive');

            T = archive.toTable();
            testCase.verifyTrue(istable(T));
            testCase.verifyEqual(height(T), 0);
        end

        function testCreateArchiveRejectsInvalidProblem(testCase)
            solver = LocalConcreteSolver();

            testCase.expectAnyError(@() solver.exposeCreateArchive(struct()));
        end

        function testCreateBudgetController(testCase)
            solver = LocalConcreteSolver();

            budget = solver.exposeCreateBudgetController( ...
                'MaxOptimisationReplications', 100, ...
                'MaxCandidateEvaluations', 10, ...
                'MaxValidationReplications', 50);

            testCase.verifyInstanceOf(budget, 'sbso.budget.BudgetController');
            testCase.verifyEqual(budget.MaxOptimisationReplications, 100);
            testCase.verifyEqual(budget.MaxCandidateEvaluations, 10);
            testCase.verifyEqual(budget.MaxValidationReplications, 50);
            testCase.verifyEqual(budget.OptimisationReplicationsUsed, 0);
            testCase.verifyEqual(budget.CandidateEvaluationsUsed, 0);
            testCase.verifyEqual(budget.ValidationReplicationsUsed, 0);
        end

        function testCreateSolverResultInjectsSolverIdentity(testCase)
            solver = LocalConcreteSolver( ...
                'Name', 'InjectedSolver', ...
                'SolverId', 'solver_injected_001');

            result = solver.exposeCreateSolverResult( ...
                'TerminationStatus', 'completed', ...
                'TerminationReason', 'Synthetic result.', ...
                'NumIterations', 1, ...
                'NumCandidateEvaluations', 1, ...
                'NumReplications', 5, ...
                'RuntimeSeconds', 0.01);

            testCase.verifyInstanceOf(result, 'sbso.core.SolverResult');
            testCase.verifyEqual(string(result.SolverName), "InjectedSolver");
            testCase.verifyEqual(string(result.SolverId), "solver_injected_001");
            testCase.verifyEqual(string(result.TerminationStatus), "completed");
            testCase.verifyEqual(result.NumIterations, 1);
            testCase.verifyEqual(result.NumCandidateEvaluations, 1);
            testCase.verifyEqual(result.NumReplications, 5);
        end

        function testEmptyTraceTable(testCase)
            solver = LocalConcreteSolver();

            T = solver.exposeEmptyTraceTable();

            expectedColumns = { ...
                'Iteration', ...
                'CandidateEvaluationsUsed', ...
                'OptimisationReplicationsUsed', ...
                'XKey', ...
                'ObjectiveEstimate', ...
                'ObjectiveHalfWidth', ...
                'IsFeasible', ...
                'MaxViolation'};

            testCase.verifyTrue(istable(T));
            testCase.verifyEqual(height(T), 0);
            testCase.verifyEqual(T.Properties.VariableNames, expectedColumns);
        end

        function testTraceRow(testCase)
            solver = LocalConcreteSolver();
            problem = testCase.makeToyProblem();

            oracle = problem.createEvaluationOracle();

            archive = sbso.archive.EvaluationArchive( ...
                'DecisionSpace', problem.DecisionSpace);

            archive.update(oracle.evaluate([0.1 0.2], 5));
            record = archive.getIncumbent("feasible-min-objective");

            budget = sbso.budget.BudgetController( ...
                'MaxOptimisationReplications', 100, ...
                'MaxCandidateEvaluations', 10);

            budget.consume(5);

            row = solver.exposeTraceRow(1, budget, record);

            testCase.verifyTrue(istable(row));
            testCase.verifyEqual(height(row), 1);
            testCase.verifyEqual(row.Iteration(1), 1);
            testCase.verifyEqual(row.CandidateEvaluationsUsed(1), 1);
            testCase.verifyEqual(row.OptimisationReplicationsUsed(1), 5);
            testCase.verifyTrue(strlength(row.XKey(1)) > 0);
            testCase.verifyTrue(isfinite(row.ObjectiveEstimate(1)));
            testCase.verifyTrue(isfinite(row.ObjectiveHalfWidth(1)) || ...
                isnan(row.ObjectiveHalfWidth(1)));
            testCase.verifyTrue(row.IsFeasible(1));
            testCase.verifyEqual(row.MaxViolation(1), 0);
        end

        function testTraceRowRejectsInvalidInputs(testCase)
            solver = LocalConcreteSolver();
            problem = testCase.makeToyProblem();

            oracle = problem.createEvaluationOracle();

            archive = sbso.archive.EvaluationArchive( ...
                'DecisionSpace', problem.DecisionSpace);

            archive.update(oracle.evaluate([0.1 0.2], 5));
            record = archive.getIncumbent("feasible-min-objective");

            budget = sbso.budget.BudgetController();

            testCase.expectAnyError(@() solver.exposeTraceRow( ...
                1, struct(), record));

            testCase.expectAnyError(@() solver.exposeTraceRow( ...
                1, budget, struct()));
        end

        function testValidateIncumbentRule(testCase)
            solver = LocalConcreteSolver();

            testCase.verifyEqual( ...
                string(solver.exposeValidateIncumbentRule([])), ...
                "feasible-min-objective");

            testCase.verifyEqual( ...
                string(solver.exposeValidateIncumbentRule("feasible-min-objective")), ...
                "feasible-min-objective");

            testCase.verifyEqual( ...
                string(solver.exposeValidateIncumbentRule("min-feasible-objective")), ...
                "feasible-min-objective");

            testCase.verifyEqual( ...
                string(solver.exposeValidateIncumbentRule("min-objective")), ...
                "min-objective");

            testCase.verifyEqual( ...
                string(solver.exposeValidateIncumbentRule("best-objective")), ...
                "min-objective");

            testCase.verifyEqual( ...
                string(solver.exposeValidateIncumbentRule("least-violating")), ...
                "least-violating");

            testCase.verifyEqual( ...
                string(solver.exposeValidateIncumbentRule("minimum-violation")), ...
                "least-violating");
        end

        function testValidateIncumbentRuleRejectsInvalidInput(testCase)
            solver = LocalConcreteSolver();

            testCase.expectAnyError(@() solver.exposeValidateIncumbentRule("unknown-rule"));
            testCase.expectAnyError(@() solver.exposeValidateIncumbentRule(123));
            testCase.expectAnyError(@() solver.exposeValidateIncumbentRule(["a" "b"]));
        end

        function testProtectedNumericValidators(testCase)
            solver = LocalConcreteSolver();

            testCase.verifyEqual( ...
                solver.exposeValidatePositiveIntegerScalar(3, 'NumCandidates'), ...
                3);

            testCase.verifyEqual( ...
                solver.exposeValidateNonnegativeIntegerScalar(0, 'NumFailures'), ...
                0);

            testCase.verifyEqual( ...
                solver.exposeValidateNonnegativeScalar(0.25, 'RuntimeSeconds'), ...
                0.25);

            testCase.expectAnyError(@() solver.exposeValidatePositiveIntegerScalar(0, ...
                'NumCandidates'));

            testCase.expectAnyError(@() solver.exposeValidatePositiveIntegerScalar(1.5, ...
                'NumCandidates'));

            testCase.expectAnyError(@() solver.exposeValidateNonnegativeIntegerScalar(-1, ...
                'NumFailures'));

            testCase.expectAnyError(@() solver.exposeValidateNonnegativeIntegerScalar(1.5, ...
                'NumFailures'));

            testCase.expectAnyError(@() solver.exposeValidateNonnegativeScalar(-0.1, ...
                'RuntimeSeconds'));

            testCase.expectAnyError(@() solver.exposeValidateNonnegativeScalar(NaN, ...
                'RuntimeSeconds'));
        end

        function testInvalidConstructorInputsThrow(testCase)
            testCase.expectAnyError(@() LocalConcreteSolver( ...
                'Name', 123));

            testCase.expectAnyError(@() LocalConcreteSolver( ...
                'Name', ""));

            testCase.expectAnyError(@() LocalConcreteSolver( ...
                'SolverId', 123));

            testCase.expectAnyError(@() LocalConcreteSolver( ...
                'Options', 123));

            testCase.expectAnyError(@() LocalConcreteSolver( ...
                'Metadata', 123));

            testCase.expectAnyError(@() LocalConcreteSolver( ...
                'UnknownOption', 1));

            testCase.expectAnyError(@() LocalConcreteSolver( ...
                'Name'));
        end

        function testInvalidOptionAccessInputsThrow(testCase)
            solver = LocalConcreteSolver();

            testCase.expectAnyError(@() solver.getOption(""));
            testCase.expectAnyError(@() solver.getOption(["a" "b"]));
            testCase.expectAnyError(@() solver.setOption("", 1));
            testCase.expectAnyError(@() solver.hasOption(""));
        end
    end

    methods (Access = private)
        function problem = makeToyProblem(~)
            space = sbso.space.BoxSpace([-5 -5], [5 5]);

            sim = sbso.simulation.FunctionSimulator(@(x, ctx) struct( ...
                'objective', sum(x.^2), ...
                'constraint', x(1) + x(2) - 1), ...
                'Name', 'solverBaseToySimulator');

            problem = sbso.core.Problem( ...
                'Name', 'solverBaseToyProblem', ...
                'DecisionSpace', space, ...
                'Simulator', sim, ...
                'ObjectiveMap', @(out, x, ctx) out.objective, ...
                'ConstraintMap', @(out, x, ctx) out.constraint, ...
                'Estimator', sbso.estimation.MeanEstimator(), ...
                'RNGManager', sbso.rng.RNGManager(12345), ...
                'FeasibilityAudit', sbso.constraints.FeasibilityAudit( ...
                    'Rule', 'point-estimate', ...
                    'Tolerance', 0, ...
                    'ConstraintNames', "linearConstraint"));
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
