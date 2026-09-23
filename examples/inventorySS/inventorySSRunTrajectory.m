function [output, trajectory] = inventorySSRunTrajectory( ...
        x, numPeriods, demandSampler, leadTimeSampler)
%INVENTORYSSRUNTRAJECTORY Run inventory state transitions for one trajectory.
%   OUTPUT = INVENTORYSSRUNTRAJECTORY(X, N, DEMANDSAMPLER, LEADSAMPLER)
%   evaluates N periods for X = [s Q]. DEMANDSAMPLER is called with the
%   period index. LEADSAMPLER is called with the order index only when an
%   order is placed. A second output returns period-level audit information.

[s, Q, S] = localValidateDecision(x);
numPeriods = localValidateNumPeriods(numPeriods);
localValidateSampler(demandSampler, 'demandSampler');
localValidateSampler(leadTimeSampler, 'leadTimeSampler');

holdingCostRate = 1;
fixedOrderCost = 36;
unitOrderCost = 2;

inventoryLevel = S;
outstandingArrivalPeriods = zeros(0, 1);
outstandingOrderQuantities = zeros(0, 1);

totalDemand = 0;
totalUnmetDemand = 0;
totalHoldingCost = 0;
totalOrderingCost = 0;
numOrders = 0;

recordTrajectory = nargout > 1;
trajectory = struct();
if recordTrajectory
    trajectory = localInitializeTrajectory(numPeriods, S);
end

for periodIndex = 1:numPeriods
    dueMask = outstandingArrivalPeriods == periodIndex;
    receiptQuantity = sum(outstandingOrderQuantities(dueMask));
    outstandingArrivalPeriods(dueMask) = [];
    outstandingOrderQuantities(dueMask) = [];

    inventoryBeforeDemand = inventoryLevel + receiptQuantity;
    demand = localValidateDemand(demandSampler(periodIndex));
    inventoryAfterDemand = inventoryBeforeDemand - demand;
    unmetDemand = max(demand - max(inventoryBeforeDemand, 0), 0);

    outstandingBeforeOrder = sum(outstandingOrderQuantities);
    inventoryPosition = inventoryAfterDemand + outstandingBeforeOrder;

    orderPlaced = inventoryPosition <= s;
    orderQuantity = 0;
    leadTime = 0;
    arrivalPeriod = 0;
    orderingCost = 0;

    if orderPlaced
        orderQuantity = S - inventoryPosition;
        if ~(isfinite(orderQuantity) && orderQuantity > 0)
            error('SBSO:InventorySS:InvalidTrajectoryInput', ...
                'The replenishment rule produced an invalid order quantity.');
        end

        orderIndex = numOrders + 1;
        leadTime = localValidateLeadTime(leadTimeSampler(orderIndex));
        arrivalPeriod = periodIndex + leadTime + 1;
        if ~(isfinite(arrivalPeriod) && arrivalPeriod <= flintmax)
            error('SBSO:InventorySS:InvalidTrajectoryInput', ...
                'The sampled lead time produced an invalid arrival period.');
        end

        outstandingArrivalPeriods(end + 1, 1) = arrivalPeriod; %#ok<AGROW>
        outstandingOrderQuantities(end + 1, 1) = orderQuantity; %#ok<AGROW>
        numOrders = orderIndex;
        orderingCost = fixedOrderCost + unitOrderCost * orderQuantity;
    end

    holdingCost = holdingCostRate * max(inventoryAfterDemand, 0);
    outstandingAfterOrder = sum(outstandingOrderQuantities);

    periodValues = [ ...
        receiptQuantity, inventoryBeforeDemand, demand, ...
        inventoryAfterDemand, unmetDemand, outstandingBeforeOrder, ...
        inventoryPosition, orderQuantity, leadTime, arrivalPeriod, ...
        holdingCost, orderingCost, outstandingAfterOrder];
    if any(~isfinite(periodValues))
        error('SBSO:InventorySS:InvalidTrajectoryInput', ...
            'Inventory state or cost became nonfinite.');
    end

    totalDemand = totalDemand + demand;
    totalUnmetDemand = totalUnmetDemand + unmetDemand;
    totalHoldingCost = totalHoldingCost + holdingCost;
    totalOrderingCost = totalOrderingCost + orderingCost;
    inventoryLevel = inventoryAfterDemand;

    if recordTrajectory
        trajectory.receiptQuantity(periodIndex) = receiptQuantity;
        trajectory.inventoryBeforeDemand(periodIndex) = inventoryBeforeDemand;
        trajectory.demand(periodIndex) = demand;
        trajectory.inventoryAfterDemand(periodIndex) = inventoryAfterDemand;
        trajectory.unmetDemand(periodIndex) = unmetDemand;
        trajectory.outstandingBeforeOrder(periodIndex) = outstandingBeforeOrder;
        trajectory.inventoryPosition(periodIndex) = inventoryPosition;
        trajectory.orderPlaced(periodIndex) = orderPlaced;
        trajectory.orderQuantity(periodIndex) = orderQuantity;
        trajectory.leadTime(periodIndex) = leadTime;
        trajectory.arrivalPeriod(periodIndex) = arrivalPeriod;
        trajectory.holdingCost(periodIndex) = holdingCost;
        trajectory.orderingCost(periodIndex) = orderingCost;
        trajectory.outstandingAfterOrder(periodIndex) = outstandingAfterOrder;
    end
end

if ~(isfinite(totalDemand) && totalDemand > 0)
    error('SBSO:InventorySS:NonPositiveTotalDemand', ...
        'Total demand must be finite and positive.');
end

totalCost = totalHoldingCost + totalOrderingCost;
TC_N = totalCost / numPeriods;
delta_N = totalUnmetDemand / totalDemand;

summaryValues = [ ...
    TC_N, delta_N, totalDemand, totalUnmetDemand, ...
    totalHoldingCost, totalOrderingCost, numOrders];
if any(~isfinite(summaryValues))
    error('SBSO:InventorySS:InvalidTrajectoryInput', ...
        'Trajectory summaries must be finite.');
end

output = struct( ...
    'TC_N', TC_N, ...
    'delta_N', delta_N, ...
    'totalDemand', totalDemand, ...
    'totalUnmetDemand', totalUnmetDemand, ...
    'totalHoldingCost', totalHoldingCost, ...
    'totalOrderingCost', totalOrderingCost, ...
    'numOrders', numOrders, ...
    'N', numPeriods, ...
    's', s, ...
    'Q', Q, ...
    'S', S);

if recordTrajectory
    trajectory.finalInventoryLevel = inventoryLevel;
    trajectory.finalOutstandingQuantity = ...
        sum(outstandingOrderQuantities);
    trajectory.finalOutstandingArrivalPeriods = ...
        outstandingArrivalPeriods;
    trajectory.finalOutstandingOrderQuantities = ...
        outstandingOrderQuantities;
end
end

function [s, Q, S] = localValidateDecision(x)
if ~(isnumeric(x) && isreal(x) && isvector(x) && numel(x) == 2 && ...
        all(isfinite(x(:))))
    error('SBSO:InventorySS:InvalidDecision', ...
        'x must be a finite real numeric vector [s Q].');
end

x = double(x(:).');
if any(x ~= round(x)) || x(1) < 900 || x(1) > 1250 || ...
        x(2) < 1 || x(2) > 500
    error('SBSO:InventorySS:InvalidDecision', ...
        ['s and Q must be integers satisfying 900 <= s <= 1250 ', ...
         'and 1 <= Q <= 500.']);
end

s = x(1);
Q = x(2);
S = s + Q;
end

function numPeriods = localValidateNumPeriods(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 1 && value == floor(value))
    error('SBSO:InventorySS:InvalidTrajectoryInput', ...
        'numPeriods must be a positive integer scalar.');
end
numPeriods = double(value);
end

function localValidateSampler(value, name)
if ~isa(value, 'function_handle')
    error('SBSO:InventorySS:InvalidTrajectoryInput', ...
        '%s must be a function handle.', name);
end
end

function demand = localValidateDemand(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0)
    error('SBSO:InventorySS:InvalidTrajectoryInput', ...
        'The demand sampler must return a finite nonnegative real scalar.');
end
demand = double(value);
end

function leadTime = localValidateLeadTime(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && value == floor(value))
    error('SBSO:InventorySS:InvalidTrajectoryInput', ...
        'The lead-time sampler must return a nonnegative integer scalar.');
end
leadTime = double(value);
end

function trajectory = localInitializeTrajectory(numPeriods, initialInventory)
trajectory = struct();
trajectory.initialInventoryLevel = initialInventory;
trajectory.initialBacklog = 0;
trajectory.initialOutstandingQuantity = 0;
trajectory.period = (1:numPeriods).';
trajectory.receiptQuantity = zeros(numPeriods, 1);
trajectory.inventoryBeforeDemand = zeros(numPeriods, 1);
trajectory.demand = zeros(numPeriods, 1);
trajectory.inventoryAfterDemand = zeros(numPeriods, 1);
trajectory.unmetDemand = zeros(numPeriods, 1);
trajectory.outstandingBeforeOrder = zeros(numPeriods, 1);
trajectory.inventoryPosition = zeros(numPeriods, 1);
trajectory.orderPlaced = false(numPeriods, 1);
trajectory.orderQuantity = zeros(numPeriods, 1);
trajectory.leadTime = zeros(numPeriods, 1);
trajectory.arrivalPeriod = zeros(numPeriods, 1);
trajectory.holdingCost = zeros(numPeriods, 1);
trajectory.orderingCost = zeros(numPeriods, 1);
trajectory.outstandingAfterOrder = zeros(numPeriods, 1);
end
