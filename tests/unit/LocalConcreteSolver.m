classdef LocalConcreteSolver < sbso.core.Solver
    %LOCALCONCRETESOLVER Minimal concrete Solver subclass for unit testing.
    %
    %   This class exists only to expose protected Solver helper methods
    %   through public wrapper methods for unit tests. It implements a
    %   minimal solve method that validates the Problem and returns a
    %   SolverResult without performing simulation evaluations.

    methods
        function obj = LocalConcreteSolver(varargin)
            obj@sbso.core.Solver(varargin{:});
        end

        function result = solve(obj, problem)
            problem = obj.validateProblem(problem);

            timerHandle = tic;
            runtimeSeconds = toc(timerHandle);

            result = obj.createSolverResult( ...
                'ProblemName', problem.Name, ...
                'ProblemId', problem.ProblemId, ...
                'ObjectiveSense', problem.ObjectiveSense, ...
                'TerminationStatus', 'completed', ...
                'TerminationReason', 'Local concrete solver completed without evaluations.', ...
                'NumIterations', 0, ...
                'NumCandidateEvaluations', 0, ...
                'NumReplications', 0, ...
                'RuntimeSeconds', runtimeSeconds);
        end

        function problem = exposeValidateProblem(obj, problem)
            problem = obj.validateProblem(problem);
        end

        function archive = exposeCreateArchive(obj, problem)
            archive = obj.createArchive(problem);
        end

        function budget = exposeCreateBudgetController(obj, varargin)
            budget = obj.createBudgetController(varargin{:});
        end

        function result = exposeCreateSolverResult(obj, varargin)
            result = obj.createSolverResult(varargin{:});
        end

        function trace = exposeEmptyTraceTable(obj)
            trace = obj.emptyTraceTable();
        end

        function row = exposeTraceRow(obj, iteration, budget, record)
            row = obj.traceRow(iteration, budget, record);
        end

        function rule = exposeValidateIncumbentRule(obj, rule)
            rule = obj.validateIncumbentRule(rule);
        end

        function n = exposeValidatePositiveIntegerScalar(obj, value, name)
            n = obj.validatePositiveIntegerScalar(value, name);
        end

        function n = exposeValidateNonnegativeIntegerScalar(obj, value, name)
            n = obj.validateNonnegativeIntegerScalar(value, name);
        end

        function value = exposeValidateNonnegativeScalar(obj, value, name)
            value = obj.validateNonnegativeScalar(value, name);
        end
    end
end
