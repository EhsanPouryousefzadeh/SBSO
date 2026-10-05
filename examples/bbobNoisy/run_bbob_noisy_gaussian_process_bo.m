function outputs = run_bbob_noisy_gaussian_process_bo()
%RUN_BBOB_NOISY_GAUSSIAN_PROCESS_BO Run the frozen BBOB GPBO smoke workflow.
%   This integration-test workflow uses the optional MathWorks bayesopt
%   backend through SBSO GaussianProcessBO. Simulator evaluation remains
%   EvaluationOracle-mediated inside the solver, and each backend
%   observation is one fixed-replication Monte Carlo batch sample mean.
%   Candidate-specific SBSO variance and confidence half-width estimates
%   are not supplied to the backend model.
%
%   The provisional recommendation is a backend-selected visited point
%   with optimisation-time archived evidence. No validation or
%   solver-performance comparison is performed.

configuration = localConfiguration();

problem = makeBBOBNoisyProblem( ...
    configuration.FunctionId, ...
    configuration.Dimension, ...
    configuration.InstanceId, ...
    'GlobalSeed', configuration.GlobalSeed, ...
    'RNGProtocolId', configuration.RNGProtocolId);

solver = sbso.algorithms.GaussianProcessBO( ...
    'SolverId', configuration.SolverId, ...
    'NumReplicationsPerCandidate', ...
        configuration.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', ...
        configuration.MaxOptimisationReplications, ...
    'SearchSeed', configuration.SearchSeed, ...
    'Verbose', false, ...
    'Metadata', struct( ...
        'workflowName', configuration.WorkflowName, ...
        'configurationPurpose', configuration.ConfigurationPurpose));

solverResult = solver.solve(problem);

outputs = struct();
outputs.configuration = configuration;
outputs.problem = problem;
outputs.solver = solver;
outputs.solverResult = solverResult;
outputs.provisionalRecommendation = solverResult.incumbentRecord();
outputs.solverTable = solver.toTable();
outputs.resultTable = solverResult.toTable();
outputs.incumbentTable = solverResult.incumbentTable();
outputs.archiveTable = solverResult.archiveTable();
outputs.batchesTable = solverResult.batchesTable();
outputs.traceTable = solverResult.traceTable();
outputs.budgetSummary = solverResult.BudgetSummary;
end

function configuration = localConfiguration()
configuration = struct();
configuration.WorkflowName = ...
    "bbob-noisy-gaussian-process-bo-smoke-v1";
configuration.ConfigurationPurpose = ...
    "integration-test configuration only";
configuration.FunctionId = 101;
configuration.Dimension = 2;
configuration.InstanceId = 1;
configuration.NoiseModel = "gaussian";
configuration.NoiseStrength = "moderate";
configuration.GaussianBeta = 0.01;
configuration.NumReplicationsPerCandidate = 3;
configuration.MaxOptimisationReplications = 16;
configuration.SearchSeed = 707;
configuration.GlobalSeed = 808;
configuration.RNGProtocolId = ...
    "bbob-noisy-gaussian-process-bo-smoke-v1";
configuration.SolverId = ...
    "bbob-noisy-gaussian-process-bo-smoke-v1";
end
