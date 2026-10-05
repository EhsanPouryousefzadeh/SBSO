function outputs = run_bbob_noisy_spsa()
%RUN_BBOB_NOISY_SPSA Run the frozen BBOB SPSA smoke workflow.
%   This integration-test workflow performs optimisation-time search only.
%   The provisional SPSA recommendation is the final updated iterate. It is
%   intentionally not evaluated during optimisation, so its objective
%   estimate and confidence half-width are unavailable and reported as NaN.
%   No validation or solver-performance comparison is performed.

configuration = localConfiguration();

problem = makeBBOBNoisyProblem( ...
    configuration.FunctionId, ...
    configuration.Dimension, ...
    configuration.InstanceId, ...
    'GlobalSeed', configuration.GlobalSeed, ...
    'RNGProtocolId', configuration.RNGProtocolId);

solver = sbso.algorithms.SPSA( ...
    'SolverId', configuration.SolverId, ...
    'InitialPoint', configuration.InitialPoint, ...
    'GainScale', configuration.GainScale, ...
    'StabilityConstant', configuration.StabilityConstant, ...
    'PerturbationScale', configuration.PerturbationScale, ...
    'GainExponent', configuration.GainExponent, ...
    'PerturbationExponent', configuration.PerturbationExponent, ...
    'NumReplicationsPerPerturbation', ...
        configuration.NumReplicationsPerPerturbation, ...
    'MaxOptimisationReplications', ...
        configuration.MaxOptimisationReplications, ...
    'PerturbationSeed', configuration.PerturbationSeed, ...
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
outputs.provisionalRecommendation = solverResult.IncumbentX;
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
configuration.WorkflowName = "bbob-noisy-spsa-smoke-v1";
configuration.ConfigurationPurpose = "integration-test configuration only";
configuration.FunctionId = 101;
configuration.Dimension = 2;
configuration.InstanceId = 1;
configuration.NoiseModel = "gaussian";
configuration.NoiseStrength = "moderate";
configuration.GaussianBeta = 0.01;
configuration.InitialPoint = [0, 0];
configuration.GainScale = 0.20;
configuration.StabilityConstant = 0;
configuration.PerturbationScale = 0.10;
configuration.GainExponent = 0.602;
configuration.PerturbationExponent = 0.101;
configuration.NumReplicationsPerPerturbation = 3;
configuration.MaxOptimisationReplications = 24;
configuration.PerturbationSeed = 505;
configuration.GlobalSeed = 606;
configuration.RNGProtocolId = "bbob-noisy-spsa-smoke-v1";
configuration.SolverId = "bbob-noisy-spsa-smoke-v1";
end
