classdef testValidationProtocol < matlab.unittest.TestCase
    %TESTVALIDATIONPROTOCOL Unit tests for sbso.validation.ValidationProtocol.

    methods (Test)
        function testConstructorDefaults(testCase)
            protocol = sbso.validation.ValidationProtocol();

            testCase.verifyEqual(string(protocol.Name), "ValidationProtocol");
            testCase.verifyTrue(strlength(string(protocol.ProtocolId)) > 0);
            testCase.verifyEqual(protocol.NumValidationReplications, 100);
            testCase.verifyEqual(protocol.MaxValidationReplications, Inf);
            testCase.verifyEqual(protocol.ShortlistSize, 1);
            testCase.verifyEqual(string(protocol.CandidateSource), "incumbent");
            testCase.verifyEqual(string(protocol.SelectionRule), "feasible-min-objective");
            testCase.verifyTrue(protocol.AllowDiagnosticFallback);
            testCase.verifyTrue(isstruct(protocol.Metadata));
        end

        function testConstructorNameValueArguments(testCase)
            metadata = struct('caseName', 'validationProtocolToy');

            protocol = sbso.validation.ValidationProtocol( ...
                'Name', 'ToyValidation', ...
                'ProtocolId', 'val_001', ...
                'NumValidationReplications', 25, ...
                'MaxValidationReplications', 100, ...
                'ShortlistSize', 3, ...
                'CandidateSource', 'archive-top-k', ...
                'SelectionRule', 'min-objective', ...
                'AllowDiagnosticFallback', false, ...
                'Metadata', metadata);

            testCase.verifyEqual(string(protocol.Name), "ToyValidation");
            testCase.verifyEqual(string(protocol.ProtocolId), "val_001");
            testCase.verifyEqual(protocol.NumValidationReplications, 25);
            testCase.verifyEqual(protocol.MaxValidationReplications, 100);
            testCase.verifyEqual(protocol.ShortlistSize, 3);
            testCase.verifyEqual(string(protocol.CandidateSource), "archive-top-k");
            testCase.verifyEqual(string(protocol.SelectionRule), "min-objective");
            testCase.verifyFalse(protocol.AllowDiagnosticFallback);
            testCase.verifyEqual(protocol.Metadata.caseName, 'validationProtocolToy');
        end

        function testValidateCandidatesReturnsValidationResult(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            protocol = sbso.validation.ValidationProtocol( ...
                'NumValidationReplications', 5, ...
                'SelectionRule', 'min-objective');

            X = [2 0; 0.5 0; 3 0];

            result = protocol.validateCandidates(problem, X);

            testCase.verifyTrue(isa(result, 'sbso.validation.ValidationResult'));

            summary = result.toTable();
            candidateTable = result.candidateTable();

            testCase.verifyEqual(string(summary.Status(1)), "completed");
            testCase.verifyEqual(summary.NumCandidatesValidated(1), 3);
            testCase.verifyEqual(summary.NumValidationReplicationsPerCandidate(1), 5);
            testCase.verifyEqual(summary.TotalValidationReplications(1), 15);

            testCase.verifyEqual(height(candidateTable), 3);
            testCase.verifyTrue(all(candidateTable.ValidationReplications == 5));
            testCase.verifyTrue(all(string(candidateTable.ValidationPhase) == "validation"));

            testCase.verifyEqual(summary.SelectedCandidateIndex(1), 2);
            testCase.verifyEqual(summary.SelectedObjectiveEstimate(1), 0.25, ...
                'AbsTol', 1e-12);
        end

        function testValidateCandidatesHandlesMaximizeSense(testCase)
            problem = testCase.makeUnconstrainedProblem("maximize");

            protocol = sbso.validation.ValidationProtocol( ...
                'NumValidationReplications', 4, ...
                'SelectionRule', 'min-objective');

            X = [2 0; 0.5 0; 3 0];

            result = protocol.validateCandidates(problem, X);

            summary = result.toTable();

            testCase.verifyEqual(string(summary.ObjectiveSense(1)), "maximize");
            testCase.verifyEqual(summary.SelectedCandidateIndex(1), 2);
            testCase.verifyEqual(summary.SelectedObjectiveEstimate(1), -0.25, ...
                'AbsTol', 1e-12);
        end

        function testValidateCandidatesFeasibleSelection(testCase)
            problem = testCase.makeConstrainedProblem("minimize");

            protocol = sbso.validation.ValidationProtocol( ...
                'NumValidationReplications', 4, ...
                'SelectionRule', 'feasible-min-objective', ...
                'AllowDiagnosticFallback', true);

            X = [ ...
                2.0 0.0; ...
                0.5 0.0; ...
                1.5 0.0];

            result = protocol.validateCandidates(problem, X);

            summary = result.toTable();
            candidateTable = result.candidateTable();

            testCase.verifyEqual(string(summary.Status(1)), "completed");

            % In makeConstrainedProblem, feasibility is defined by g(x)=1-x(1)<=0.
            % Therefore candidates 1 and 3 are feasible, while candidate 2 is
            % infeasible despite having the lowest objective value.
            testCase.verifyEqual(summary.SelectedCandidateIndex(1), 3);
            testCase.verifyTrue(summary.SelectedIsFeasible(1));

            testCase.verifyTrue(candidateTable.IsFeasible(1));
            testCase.verifyEqual(candidateTable.MaxViolation(1), 0, 'AbsTol', 1e-12);

            testCase.verifyFalse(candidateTable.IsFeasible(2));
            testCase.verifyGreaterThan(candidateTable.MaxViolation(2), 0);

            testCase.verifyTrue(candidateTable.IsFeasible(3));
            testCase.verifyEqual(candidateTable.MaxViolation(3), 0, 'AbsTol', 1e-12);

            feasibleObjectives = candidateTable.ObjectiveEstimate(candidateTable.IsFeasible);
            testCase.verifyEqual(summary.SelectedObjectiveEstimate(1), ...
                min(feasibleObjectives), ...
                'AbsTol', 1e-12);
        end

        function testValidateCandidatesDiagnosticFallback(testCase)
            problem = testCase.makeAlwaysInfeasibleProblem();

            protocol = sbso.validation.ValidationProtocol( ...
                'NumValidationReplications', 4, ...
                'SelectionRule', 'feasible-min-objective', ...
                'AllowDiagnosticFallback', true);

            X = [ ...
                2.0 0.0; ...
                0.5 0.0; ...
                1.5 0.0];

            result = protocol.validateCandidates(problem, X);

            summary = result.toTable();
            candidateTable = result.candidateTable();

            testCase.verifyEqual(string(summary.Status(1)), "completed");

            % All candidates are infeasible. The diagnostic fallback selects the
            % least-violating candidate. Since all violations are equal in this
            % helper problem, the objective tie-break selects candidate 2.
            testCase.verifyEqual(summary.SelectedCandidateIndex(1), 2);
            testCase.verifyFalse(summary.SelectedIsFeasible(1));
            testCase.verifyGreaterThan(summary.SelectedMaxViolation(1), 0);

            testCase.verifyFalse(any(candidateTable.IsFeasible));

            testCase.verifyEqual(summary.SelectedObjectiveEstimate(1), ...
                min(candidateTable.ObjectiveEstimate), ...
                'AbsTol', 1e-12);
        end

        function testValidateCandidatesNoFallback(testCase)
            problem = testCase.makeAlwaysInfeasibleProblem();

            protocol = sbso.validation.ValidationProtocol( ...
                'NumValidationReplications', 3, ...
                'SelectionRule', 'feasible-min-objective', ...
                'AllowDiagnosticFallback', false);

            X = [2 0; 0.5 0; 1.5 0];

            result = protocol.validateCandidates(problem, X);

            summary = result.toTable();

            testCase.verifyEqual(string(summary.Status(1)), ...
                "no-valid-selected-candidate");
            testCase.verifyEqual(summary.SelectedCandidateIndex(1), 0);
            testCase.verifyFalse(summary.SelectedIsFeasible(1));
            testCase.verifyTrue(isnan(summary.SelectedObjectiveEstimate(1)));
        end

        function testValidateFromSolverResultIncumbent(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            solver = sbso.algorithms.RandomSearch( ...
                'NumCandidates', 6, ...
                'NumReplicationsPerCandidate', 2, ...
                'CandidateSeed', 100, ...
                'IncumbentRule', 'min-objective');

            solverResult = solver.solve(problem);

            protocol = sbso.validation.ValidationProtocol( ...
                'NumValidationReplications', 5, ...
                'CandidateSource', 'incumbent', ...
                'SelectionRule', 'min-objective');

            validationResult = protocol.validate(problem, solverResult);

            summary = validationResult.toTable();
            candidateTable = validationResult.candidateTable();

            testCase.verifyEqual(string(summary.Status(1)), "completed");
            testCase.verifyEqual(summary.NumCandidatesValidated(1), 1);
            testCase.verifyEqual(summary.TotalValidationReplications(1), 5);
            testCase.verifyEqual(height(candidateTable), 1);
            testCase.verifyTrue(summary.SelectedCandidateIndex(1) == 1);
        end

        function testValidateFromSolverResultArchiveTopK(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            solver = sbso.algorithms.RandomSearch( ...
                'NumCandidates', 8, ...
                'NumReplicationsPerCandidate', 2, ...
                'CandidateSeed', 101, ...
                'IncumbentRule', 'min-objective');

            solverResult = solver.solve(problem);

            protocol = sbso.validation.ValidationProtocol( ...
                'NumValidationReplications', 4, ...
                'CandidateSource', 'archive-top-k', ...
                'ShortlistSize', 3, ...
                'SelectionRule', 'min-objective');

            validationResult = protocol.validate(problem, solverResult);

            summary = validationResult.toTable();
            candidateTable = validationResult.candidateTable();

            testCase.verifyEqual(string(summary.Status(1)), "completed");
            testCase.verifyEqual(summary.NumCandidatesValidated(1), 3);
            testCase.verifyEqual(summary.TotalValidationReplications(1), 12);
            testCase.verifyEqual(height(candidateTable), 3);
            testCase.verifyGreaterThanOrEqual(summary.SelectedCandidateIndex(1), 1);
            testCase.verifyLessThanOrEqual(summary.SelectedCandidateIndex(1), 3);
        end

        function testValidateNumericDispatch(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            protocol = sbso.validation.ValidationProtocol( ...
                'NumValidationReplications', 2);

            X = [1 0; 0 0];

            result = protocol.validate(problem, X);

            summary = result.toTable();

            testCase.verifyEqual(string(summary.Status(1)), "completed");
            testCase.verifyEqual(summary.NumCandidatesValidated(1), 2);
            testCase.verifyEqual(summary.TotalValidationReplications(1), 4);
        end

        function testValidationBudgetExceededThrows(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            protocol = sbso.validation.ValidationProtocol( ...
                'NumValidationReplications', 5, ...
                'MaxValidationReplications', 10);

            X = [1 0; 2 0; 3 0];

            testCase.expectAnyError(@() protocol.validateCandidates(problem, X));
        end

        function testValidateEmptyCandidatesReturnsControlledResult(testCase)
            problem = testCase.makeUnconstrainedProblem("minimize");

            protocol = sbso.validation.ValidationProtocol( ...
                'NumValidationReplications', 5);

            result = protocol.validateCandidates(problem, zeros(0, 0));

            summary = result.toTable();

            testCase.verifyEqual(string(summary.Status(1)), "no-candidate");
            testCase.verifyEqual(summary.NumCandidatesValidated(1), 0);
            testCase.verifyEqual(summary.TotalValidationReplications(1), 0);
            testCase.verifyEqual(summary.SelectedCandidateIndex(1), 0);
        end

        function testToStructAndToTable(testCase)
            protocol = sbso.validation.ValidationProtocol( ...
                'Name', 'ToyValidation', ...
                'ProtocolId', 'val_struct', ...
                'NumValidationReplications', 7, ...
                'ShortlistSize', 2, ...
                'CandidateSource', 'shortlist', ...
                'SelectionRule', 'least-violating');

            s = protocol.toStruct();
            T = protocol.toTable();

            testCase.verifyTrue(isstruct(s));
            testCase.verifyEqual(string(s.Name), "ToyValidation");
            testCase.verifyEqual(string(s.ProtocolId), "val_struct");
            testCase.verifyEqual(s.NumValidationReplications, 7);
            testCase.verifyEqual(s.ShortlistSize, 2);
            testCase.verifyEqual(string(s.CandidateSource), "shortlist");
            testCase.verifyEqual(string(s.SelectionRule), "least-violating");

            testCase.verifyEqual(height(T), 1);
            testCase.verifyEqual(string(T.Name(1)), "ToyValidation");
            testCase.verifyEqual(string(T.ProtocolId(1)), "val_struct");
            testCase.verifyEqual(T.NumValidationReplications(1), 7);
        end

        function testIncumbentSourceIgnoresShortlistSizeBudgetProduct(testCase)
            protocol = sbso.validation.ValidationProtocol( ...
                'CandidateSource', 'incumbent', ...
                'ShortlistSize', 3, ...
                'NumValidationReplications', 5, ...
                'MaxValidationReplications', 10);

            testCase.verifyEqual(string(protocol.CandidateSource), "incumbent");
            testCase.verifyEqual(protocol.ShortlistSize, 3);
            testCase.verifyEqual(protocol.NumValidationReplications, 5);
            testCase.verifyEqual(protocol.MaxValidationReplications, 10);
        end

        function testInvalidConstructorArgumentsThrow(testCase)
            testCase.expectAnyError(@() sbso.validation.ValidationProtocol( ...
                'Name', ''));

            testCase.expectAnyError(@() sbso.validation.ValidationProtocol( ...
                'NumValidationReplications', 0));

            testCase.expectAnyError(@() sbso.validation.ValidationProtocol( ...
                'MaxValidationReplications', -1));

            testCase.expectAnyError(@() sbso.validation.ValidationProtocol( ...
                'ShortlistSize', 0));

            testCase.expectAnyError(@() sbso.validation.ValidationProtocol( ...
                'CandidateSource', 'not-a-source'));

            testCase.expectAnyError(@() sbso.validation.ValidationProtocol( ...
                'SelectionRule', 'not-a-rule'));

            testCase.expectAnyError(@() sbso.validation.ValidationProtocol( ...
                'AllowDiagnosticFallback', 2));

            testCase.expectAnyError(@() sbso.validation.ValidationProtocol( ...
                'Metadata', 123));

            testCase.expectAnyError(@() sbso.validation.ValidationProtocol( ...
                'CandidateSource', 'archive-top-k', ...
                'ShortlistSize', 3, ...
                'NumValidationReplications', 5, ...
                'MaxValidationReplications', 10));

            testCase.expectAnyError(@() sbso.validation.ValidationProtocol( ...
                'UnknownOption', 1));
        end

        function testInvalidValidateInputsThrow(testCase)
            protocol = sbso.validation.ValidationProtocol();

            problem = testCase.makeUnconstrainedProblem("minimize");

            testCase.expectAnyError(@() protocol.validateCandidates(struct(), [1 2]));
            testCase.expectAnyError(@() protocol.validateCandidates(problem, [1 NaN]));
            testCase.expectAnyError(@() protocol.validateCandidates(problem, "bad"));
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
                'Name', 'validationToySimulator');

            if strcmpi(string(objectiveSense), "maximize")
                objectiveMap = @(out, x, ctx) -out.objective;
            else
                objectiveMap = @(out, x, ctx) out.objective;
            end

            problem = sbso.core.Problem( ...
                'Name', 'validationToyProblem', ...
                'DecisionSpace', space, ...
                'Simulator', sim, ...
                'ObjectiveMap', objectiveMap, ...
                'ObjectiveSense', objectiveSense, ...
                'Estimator', sbso.estimation.MeanEstimator(), ...
                'RNGManager', sbso.rng.RNGManager(12345), ...
                'Metadata', struct('testProblem', 'validationUnconstrained'));
        end

        function problem = makeConstrainedProblem(~, objectiveSense)
            if nargin < 2
                objectiveSense = "minimize";
            end

            space = sbso.space.BoxSpace([-5 -5], [5 5]);

            sim = sbso.simulation.FunctionSimulator(@(x, ctx) struct( ...
                'objective', sum(x.^2), ...
                'constraint', 1.0 - x(1)), ...
                'Name', 'validationConstrainedSimulator');

            if strcmpi(string(objectiveSense), "maximize")
                objectiveMap = @(out, x, ctx) -out.objective;
            else
                objectiveMap = @(out, x, ctx) out.objective;
            end

            audit = sbso.constraints.FeasibilityAudit( ...
                'Rule', 'point-estimate', ...
                'Tolerance', 0, ...
                'ConstraintNames', "x1LowerBound");

            problem = sbso.core.Problem( ...
                'Name', 'validationConstrainedProblem', ...
                'DecisionSpace', space, ...
                'Simulator', sim, ...
                'ObjectiveMap', objectiveMap, ...
                'ConstraintMap', @(out, x, ctx) out.constraint, ...
                'ObjectiveSense', objectiveSense, ...
                'Estimator', sbso.estimation.MeanEstimator(), ...
                'RNGManager', sbso.rng.RNGManager(12345), ...
                'FeasibilityAudit', audit, ...
                'Metadata', struct('testProblem', 'validationConstrained'));
        end

        function problem = makeAlwaysInfeasibleProblem(~)
            space = sbso.space.BoxSpace([-5 -5], [5 5]);

            sim = sbso.simulation.FunctionSimulator(@(x, ctx) struct( ...
                'objective', sum(x.^2), ...
                'constraint', 1.0), ...
                'Name', 'validationAlwaysInfeasibleSimulator');

            audit = sbso.constraints.FeasibilityAudit( ...
                'Rule', 'point-estimate', ...
                'Tolerance', 0, ...
                'ConstraintNames', "alwaysInfeasible");

            problem = sbso.core.Problem( ...
                'Name', 'validationAlwaysInfeasibleProblem', ...
                'DecisionSpace', space, ...
                'Simulator', sim, ...
                'ObjectiveMap', @(out, x, ctx) out.objective, ...
                'ConstraintMap', @(out, x, ctx) out.constraint, ...
                'ObjectiveSense', 'minimize', ...
                'Estimator', sbso.estimation.MeanEstimator(), ...
                'RNGManager', sbso.rng.RNGManager(12345), ...
                'FeasibilityAudit', audit, ...
                'Metadata', struct('testProblem', 'validationAlwaysInfeasible'));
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
