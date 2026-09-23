function tests = testInventorySSSimulator
%TESTINVENTORYSSSIMULATOR Unit tests for the (s,S) inventory simulator.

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

function testDecisionValidation(testCase)
invalidDecisions = { ...
    [899 100], [1251 100], [900 0], [900 501], ...
    [900.5 100], [900 NaN], [900 Inf], [900 100 1], ...
    900, [900 + 1i 100], 'invalid'};

for index = 1:numel(invalidDecisions)
    context = localContext(index);
    verifyError(testCase, ...
        @() inventorySSSimulator(invalidDecisions{index}, context), ...
        'SBSO:InventorySS:InvalidDecision');
end
end

function testReplicationContextValidation(testCase)
verifyError(testCase, ...
    @() inventorySSSimulator([900 100], struct()), ...
    'SBSO:InventorySS:InvalidReplicationContext');

contextWithoutStream = sbso.rng.ReplicationContext();
verifyError(testCase, ...
    @() inventorySSSimulator([900 100], contextWithoutStream), ...
    'SBSO:InventorySS:InvalidStream');
end

function testInitializationAndNoOrderAboveThreshold(testCase)
[output, trajectory] = localRun([900 100], 50, []);

verifyEqual(testCase, output.s, 900);
verifyEqual(testCase, output.Q, 100);
verifyEqual(testCase, output.S, 1000);
verifyEqual(testCase, trajectory.initialInventoryLevel, 1000);
verifyEqual(testCase, trajectory.initialBacklog, 0);
verifyEqual(testCase, trajectory.initialOutstandingQuantity, 0);
verifyEqual(testCase, trajectory.inventoryBeforeDemand, 1000);
verifyEqual(testCase, trajectory.inventoryAfterDemand, 950);
verifyEqual(testCase, trajectory.inventoryPosition, 950);
verifyFalse(testCase, trajectory.orderPlaced);
verifyEqual(testCase, output.numOrders, 0);
verifyEqual(testCase, output.totalHoldingCost, 950);
verifyEqual(testCase, output.totalOrderingCost, 0);
verifyEqual(testCase, output.TC_N, 950);
verifyEqual(testCase, output.delta_N, 0);
end

function testEqualityTriggerOrderQuantityAndCosts(testCase)
[output, trajectory] = localRun([900 100], 100, 4);

verifyEqual(testCase, trajectory.inventoryPosition, 900);
verifyTrue(testCase, trajectory.orderPlaced);
verifyEqual(testCase, trajectory.orderQuantity, 100);
verifyEqual(testCase, trajectory.arrivalPeriod, 6);
verifyEqual(testCase, trajectory.holdingCost, 900);
verifyEqual(testCase, trajectory.orderingCost, 236);
verifyEqual(testCase, output.totalHoldingCost, 900);
verifyEqual(testCase, output.totalOrderingCost, 236);
verifyEqual(testCase, output.TC_N, 1136);
verifyEqual(testCase, output.numOrders, 1);
end

function testBacklogUnmetDemandAndOutstandingInventoryPosition(testCase)
[output, trajectory] = localRun([900 100], [1100 50], 2);

verifyEqual(testCase, trajectory.inventoryAfterDemand, [-100; -150]);
verifyEqual(testCase, trajectory.unmetDemand, [100; 50]);
verifyEqual(testCase, trajectory.outstandingBeforeOrder, [0; 1100]);
verifyEqual(testCase, trajectory.inventoryPosition, [-100; 950]);
verifyEqual(testCase, trajectory.orderQuantity, [1100; 0]);
verifyEqual(testCase, trajectory.arrivalPeriod, [4; 0]);
verifyEqual(testCase, trajectory.finalOutstandingQuantity, 1100);
verifyEqual(testCase, trajectory.finalOutstandingArrivalPeriods, 4);
verifyEqual(testCase, output.numOrders, 1);
verifyEqual(testCase, output.totalDemand, 1150);
verifyEqual(testCase, output.totalUnmetDemand, 150);
verifyEqual(testCase, output.totalHoldingCost, 0);
verifyEqual(testCase, output.totalOrderingCost, 2236);
verifyEqual(testCase, output.TC_N, 1118);
verifyEqual(testCase, output.delta_N, 150 / 1150, ...
    'AbsTol', eps(150 / 1150));
end

function testZeroLeadTimeArrivesNextPeriodBeforeDemand(testCase)
[~, trajectory] = localRun([900 100], [100 25], 0);

verifyEqual(testCase, trajectory.arrivalPeriod(1), 2);
verifyEqual(testCase, trajectory.receiptQuantity, [0; 100]);
verifyEqual(testCase, trajectory.inventoryBeforeDemand, [1000; 1000]);
verifyEqual(testCase, trajectory.inventoryAfterDemand, [900; 975]);
end

function testPositiveLeadTimeArrival(testCase)
[~, trajectory] = localRun([900 100], [100 0 0 1], 2);

verifyEqual(testCase, trajectory.arrivalPeriod(1), 4);
verifyEqual(testCase, trajectory.receiptQuantity, [0; 0; 0; 100]);
verifyEqual(testCase, trajectory.inventoryBeforeDemand(4), 1000);
end

function testOrderCrossing(testCase)
[~, trajectory] = localRun([900 100], [100 100 0 0 1], [3 1]);

verifyEqual(testCase, trajectory.arrivalPeriod(1:2), [5; 4]);
verifyEqual(testCase, trajectory.receiptQuantity, [0; 0; 0; 100; 100]);
verifyEqual(testCase, trajectory.orderQuantity(1:2), [100; 100]);
end

function testMultipleOrdersArriveTogether(testCase)
[output, trajectory] = localRun([900 100], [100 100 0 1], [2 1]);

verifyEqual(testCase, trajectory.arrivalPeriod(1:2), [4; 4]);
verifyEqual(testCase, trajectory.receiptQuantity, [0; 0; 0; 200]);
verifyEqual(testCase, output.numOrders, 2);
verifyEqual(testCase, sum(trajectory.orderPlaced), output.numOrders);
end

function testResponseReconciliationAndNoTerminalAdjustment(testCase)
[output, trajectory] = localRun([900 100], [1100 50], 2);

verifyEqual(testCase, output.TC_N, ...
    (output.totalHoldingCost + output.totalOrderingCost) / output.N, ...
    'AbsTol', eps(output.TC_N));
verifyEqual(testCase, output.delta_N, ...
    output.totalUnmetDemand / output.totalDemand, ...
    'AbsTol', eps(output.delta_N));
verifyEqual(testCase, output.numOrders, sum(trajectory.orderPlaced));
verifyEqual(testCase, output.totalOrderingCost, ...
    sum(36 * double(trajectory.orderPlaced) + ...
    2 * trajectory.orderQuantity));
verifyEqual(testCase, output.totalHoldingCost, ...
    sum(max(trajectory.inventoryAfterDemand, 0)));
verifyEqual(testCase, trajectory.finalOutstandingQuantity, 1100);
end

function testNonpositiveDemandDenominatorIsRejected(testCase)
demandSampler = @(periodIndex) 0;
leadTimeSampler = @(orderIndex) 0;

verifyError(testCase, ...
    @() inventorySSRunTrajectory( ...
    [900 100], 3, demandSampler, leadTimeSampler), ...
    'SBSO:InventorySS:NonPositiveTotalDemand');
end

function testProductionReplayHorizonOutputsAndGlobalRngIsolation(testCase)
originalRng = rng;
cleanup = onCleanup(@() rng(originalRng));
rng(2401, 'twister');
stateBefore = rng;

outputA = inventorySSSimulator([1000 200], localContext(8675309));
outputB = inventorySSSimulator([1000 200], localContext(8675309));

verifyEqual(testCase, outputA, outputB);
verifyEqual(testCase, rng, stateBefore);
verifyEqual(testCase, outputA.N, 30000);
verifyEqual(testCase, outputA.s, 1000);
verifyEqual(testCase, outputA.Q, 200);
verifyEqual(testCase, outputA.S, 1200);

requiredFields = { ...
    'TC_N', 'delta_N', 'totalDemand', 'totalUnmetDemand', ...
    'totalHoldingCost', 'totalOrderingCost', 'numOrders'};
for index = 1:numel(requiredFields)
    value = outputA.(requiredFields{index});
    verifyTrue(testCase, isnumeric(value));
    verifyTrue(testCase, isscalar(value));
    verifyTrue(testCase, isfinite(value));
end
end

function [output, trajectory] = localRun(x, demandValues, leadTimeValues)
demandValues = demandValues(:);
leadTimeValues = leadTimeValues(:);
demandSampler = @(periodIndex) demandValues(periodIndex);
leadTimeSampler = @(orderIndex) leadTimeValues(orderIndex);
[output, trajectory] = inventorySSRunTrajectory( ...
    x, numel(demandValues), demandSampler, leadTimeSampler);
end

function context = localContext(seed)
stream = RandStream('mt19937ar', 'Seed', seed);
context = sbso.rng.ReplicationContext( ...
    'EvaluationId', 1, ...
    'ReplicationIndex', 1, ...
    'Seed', seed, ...
    'Stream', stream, ...
    'RNGProtocolId', "unit-test");
end

function repoRoot = localRepoRoot()
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
