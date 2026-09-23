function output = inventorySSSimulator(x, context)
%INVENTORYSSSIMULATOR Simulate one replication of an (s,S) inventory policy.
%   OUTPUT = INVENTORYSSSIMULATOR(X, CONTEXT) simulates 30000 measured
%   periods for X = [s Q]. All random draws use CONTEXT.Stream.

if ~isa(context, 'sbso.rng.ReplicationContext')
    error('SBSO:InventorySS:InvalidReplicationContext', ...
        'context must be an sbso.rng.ReplicationContext object.');
end

if ~isa(context.Stream, 'RandStream')
    error('SBSO:InventorySS:InvalidStream', ...
        'context.Stream must be a RandStream object.');
end

numPeriods = 30000;
demandMean = 100;
leadTimeMean = 6;
stream = context.Stream;

demandSampler = @(periodIndex) ...
    inventorySSSampleExponential(stream, demandMean);
leadTimeSampler = @(orderIndex) ...
    inventorySSSamplePoisson(stream, leadTimeMean);

output = inventorySSRunTrajectory( ...
    x, numPeriods, demandSampler, leadTimeSampler);
end
