function tests = testInventorySSProblem
%TESTINVENTORYSSPROBLEM Integration tests for the inventorySS problem.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = localRepoRoot();
originalPath = path();
originalRng = rng;
addTeardown(testCase, @() path(originalPath));
addTeardown(testCase, @() rng(originalRng));
addpath(fullfile(repoRoot, 'src'));
addpath(fullfile(repoRoot, 'examples', 'inventorySS'));
end

function testFactoryConfiguration(testCase)
callerMetadata = struct('purpose', "integration-test");
problem = makeInventorySSProblem( ...
    'GlobalSeed', 9876, ...
    'ConfidenceLevel', 0.90, ...
    'Metadata', callerMetadata);

verifyClass(testCase, problem, 'sbso.core.Problem');
verifyEqual(testCase, string(problem.Name), "inventorySS");
verifyEqual(testCase, string(problem.ProblemId), "inventorySS_v1");
verifyEqual(testCase, string(problem.ObjectiveSense), "minimize");
verifyTrue(testCase, problem.hasConstraints());
verifyTrue(testCase, problem.hasFeasibilityAudit());

space = problem.DecisionSpace;
verifyClass(testCase, space, 'sbso.space.IntegerBoxSpace');
verifyEqual(testCase, space.Dimension, 2);
verifyEqual(testCase, space.LowerBound, [900 1], 'AbsTol', 0);
verifyEqual(testCase, space.UpperBound, [1250 500], 'AbsTol', 0);

simulator = problem.Simulator;
verifyClass(testCase, simulator, 'sbso.simulation.FunctionSimulator');
verifyEqual(testCase, func2str(simulator.FunctionHandle), ...
    'inventorySSSimulator');
verifyEqual(testCase, string(simulator.Name), "inventorySSSimulator");
simulatorMetadata = simulator.getMetadata();
verifyEqual(testCase, string(simulatorMetadata.simulatorVersion), "1");

verifyClass(testCase, problem.Estimator, 'sbso.estimation.MeanEstimator');
verifyEqual(testCase, problem.Estimator.ConfidenceLevel, 0.90, ...
    'AbsTol', 0);

audit = problem.FeasibilityAudit;
verifyClass(testCase, audit, 'sbso.constraints.FeasibilityAudit');
verifyEqual(testCase, audit.Rule, "point-estimate");
verifyEqual(testCase, audit.Tolerance, 0, 'AbsTol', 0);
verifyEqual(testCase, audit.ConstraintNames, ...
    "unmetDemandFractionLimit");

manager = problem.RNGManager;
verifyClass(testCase, manager, 'sbso.rng.RNGManager');
verifyEqual(testCase, manager.GlobalSeed, 9876, 'AbsTol', 0);
verifyEqual(testCase, manager.RNGProtocolId, ...
    "inventorySS_independent_rng_v1");
verifyEqual(testCase, manager.StreamType, "mt19937ar");
verifyTrue(testCase, manager.UseStreams);
verifyEqual(testCase, manager.SeedMode, "evaluation");

verifyEqual(testCase, string(problem.Metadata.exampleName), "inventorySS");
verifyEqual(testCase, string(problem.Metadata.definitionVersion), "1");
verifyEqual(testCase, string(problem.Metadata.purpose), ...
    "integration-test");
end

function testOracleEvaluationMapsResponsesAndAuditsFeasibility(testCase)
numReplications = 3;
problem = makeInventorySSProblem('GlobalSeed', 20260921);
oracle = problem.createEvaluationOracle('StoreRawOutputs', true);

verifyClass(testCase, oracle, 'sbso.core.EvaluationOracle');
result = oracle.evaluate([1000 200], numReplications);

verifyClass(testCase, result, 'sbso.core.EvaluationResult');
verifyEqual(testCase, result.X, [1000 200], 'AbsTol', 0);
verifyEqual(testCase, result.NumReplications, numReplications);
verifyTrue(testCase, result.hasObjective());
verifyTrue(testCase, result.hasConstraints());
verifyTrue(testCase, result.hasFeasibility());

verifyClass(testCase, result.ObjectiveResult, ...
    'sbso.estimation.EstimationResult');
verifyClass(testCase, result.ConstraintResult, ...
    'sbso.estimation.EstimationResult');
verifyClass(testCase, result.FeasibilityResult, ...
    'sbso.constraints.FeasibilityResult');
verifyEqual(testCase, result.ObjectiveResult.NumReplications, ...
    numReplications);
verifyEqual(testCase, result.ConstraintResult.NumReplications, ...
    numReplications);
verifyEqual(testCase, result.ConstraintResult.numOutputs(), 1);
verifyEqual(testCase, result.FeasibilityResult.numConstraints(), 1);

rawTC = cellfun(@(output) output.TC_N, result.RawOutputs);
rawDelta = cellfun(@(output) output.delta_N, result.RawOutputs);
expectedConstraints = rawDelta - 0.10;

verifyEqual(testCase, result.MappedOutputs.objective, rawTC, ...
    'AbsTol', 0);
verifyEqual(testCase, result.MappedOutputs.constraints, ...
    expectedConstraints, 'AbsTol', 0);
verifyEqual(testCase, result.MappedOutputs.constraintNames, ...
    "unmetDemandFractionLimit");
verifyEqual(testCase, result.objectiveEstimate(), mean(rawTC), ...
    'AbsTol', 0);
verifyEqual(testCase, result.constraintEstimates(), ...
    mean(expectedConstraints), 'AbsTol', 0);
verifyTrue(testCase, isfinite(result.objectiveEstimate()));
verifyTrue(testCase, isfinite(result.constraintEstimates()));
verifyTrue(testCase, isfinite(result.ObjectiveResult.StandardError));
verifyTrue(testCase, isfinite(result.ConstraintResult.StandardError));

constraintEstimate = result.constraintEstimates();
expectedFeasible = constraintEstimate <= 0;
verifyEqual(testCase, result.isFeasible(), expectedFeasible);
verifyEqual(testCase, result.FeasibilityResult.FeasibilityRule, ...
    "point-estimate");
verifyEqual(testCase, result.FeasibilityResult.ConstraintNames, ...
    "unmetDemandFractionLimit");
verifyEqual(testCase, result.FeasibilityResult.ViolationAmounts, ...
    max(0, constraintEstimate), 'AbsTol', 0);

rngMetadata = result.RNGMetadata;
verifyEqual(testCase, rngMetadata.rngProtocolId, ...
    "inventorySS_independent_rng_v1");
verifyEqual(testCase, rngMetadata.seedMode, "evaluation");
verifySize(testCase, rngMetadata.seeds, [1 numReplications]);
verifyTrue(testCase, all(isfinite(rngMetadata.seeds)));
verifyEqual(testCase, rngMetadata.rngProtocolIds, ...
    repmat("inventorySS_independent_rng_v1", 1, numReplications));
verifyEqual(testCase, rngMetadata.rngManager.globalSeed, 20260921, ...
    'AbsTol', 0);
verifySize(testCase, rngMetadata.contexts, [numReplications 1]);

verifyEqual(testCase, result.BatchMetadata.simulatorName, ...
    "inventorySSSimulator");
verifyEqual(testCase, result.BatchMetadata.simulatorVersion, "1");
end

function testIndependentEvaluationReplay(testCase)
problemA = makeInventorySSProblem('GlobalSeed', 13579);
problemB = makeInventorySSProblem('GlobalSeed', 13579);
oracleA = problemA.createEvaluationOracle();
oracleB = problemB.createEvaluationOracle();

resultA = oracleA.evaluate([1050 175], 2);
resultB = oracleB.evaluate([1050 175], 2);

verifyEqual(testCase, resultA.objectiveEstimate(), ...
    resultB.objectiveEstimate(), 'AbsTol', 0);
verifyEqual(testCase, resultA.constraintEstimates(), ...
    resultB.constraintEstimates(), 'AbsTol', 0);
verifyEqual(testCase, resultA.MappedOutputs, resultB.MappedOutputs);
verifyEqual(testCase, resultA.RNGMetadata.seeds, ...
    resultB.RNGMetadata.seeds, 'AbsTol', 0);
verifyEqual(testCase, resultA.RNGMetadata.scenarioKeys, ...
    resultB.RNGMetadata.scenarioKeys);
end

function testFactoryRejectsInvalidOptions(testCase)
verifyError(testCase, ...
    @() makeInventorySSProblem('GlobalSeed', -1), ...
    'SBSO:makeInventorySSProblem:InvalidGlobalSeed');
verifyError(testCase, ...
    @() makeInventorySSProblem('ConfidenceLevel', 1), ...
    'SBSO:makeInventorySSProblem:InvalidConfidenceLevel');
verifyError(testCase, ...
    @() makeInventorySSProblem('Metadata', "invalid"), ...
    'SBSO:makeInventorySSProblem:InvalidMetadata');
verifyError(testCase, ...
    @() makeInventorySSProblem('UnknownOption', 1), ...
    'SBSO:makeInventorySSProblem:UnknownOption');
end

function testIntegrationRetainsOracleOnlyBoundary(testCase)
testSource = fileread([mfilename('fullpath') '.m']);
factorySource = fileread(fullfile(localRepoRoot(), ...
    'examples', 'inventorySS', 'makeInventorySSProblem.m'));

verifyEmpty(testCase, regexp(testSource, '\.simulate\s*\(', 'once'));
verifyEmpty(testCase, regexp(testSource, 'sbso\.algorithms\.', 'once'));
verifyEmpty(testCase, regexp(factorySource, 'sbso\.algorithms\.', 'once'));
verifyEmpty(testCase, regexp(factorySource, ...
    'BudgetController|ValidationProtocol', 'once'));
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
