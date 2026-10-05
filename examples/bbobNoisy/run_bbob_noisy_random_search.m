function outputs = run_bbob_noisy_random_search()
%RUN_BBOB_NOISY_RANDOM_SEARCH Run the frozen BBOB RandomSearch smoke workflow.
%   The returned recommendation contains optimisation-time Monte Carlo
%   evidence only. The configuration is intended for integration testing,
%   not for assessing solver performance.

configuration = localConfiguration();

problem = makeBBOBNoisyProblem( ...
    configuration.FunctionId, ...
    configuration.Dimension, ...
    configuration.InstanceId, ...
    'GlobalSeed', configuration.GlobalSeed, ...
    'RNGProtocolId', configuration.RNGProtocolId);

solver = sbso.algorithms.RandomSearch( ...
    'SolverId', configuration.SolverId, ...
    'NumCandidates', configuration.NumCandidates, ...
    'NumReplicationsPerCandidate', ...
        configuration.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', ...
        configuration.MaxOptimisationReplications, ...
    'MaxCandidateEvaluations', configuration.MaxCandidateEvaluations, ...
    'CandidateSeed', configuration.CandidateSeed, ...
    'IncumbentRule', 'feasible-min-objective', ...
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
configuration.WorkflowName = "bbob-noisy-random-search-smoke-v1";
configuration.ConfigurationPurpose = "integration-test configuration only";
configuration.FunctionId = 101;
configuration.Dimension = 2;
configuration.InstanceId = 1;
configuration.NoiseModel = "gaussian";
configuration.NoiseStrength = "moderate";
configuration.GaussianBeta = 0.01;
configuration.NumCandidates = 4;
configuration.NumReplicationsPerCandidate = 3;
configuration.MaxOptimisationReplications = 12;
configuration.MaxCandidateEvaluations = 4;
configuration.CandidateSeed = 101;
configuration.GlobalSeed = 202;
configuration.RNGProtocolId = "bbob-noisy-random-search-smoke-v1";
configuration.SolverId = "bbob-noisy-random-search-smoke-v1";
end
