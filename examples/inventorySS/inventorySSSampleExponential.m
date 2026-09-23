function value = inventorySSSampleExponential(stream, meanValue)
%INVENTORYSSSAMPLEEXPONENTIAL Draw one exponential random variate.
%   VALUE = INVENTORYSSSAMPLEEXPONENTIAL(STREAM, MEANVALUE) uses one
%   uniform draw from the supplied RandStream and inverse transformation.

if ~isa(stream, 'RandStream')
    error('SBSO:InventorySS:InvalidStream', ...
        'stream must be a RandStream object.');
end

if ~(isnumeric(meanValue) && isreal(meanValue) && ...
        isscalar(meanValue) && isfinite(meanValue) && meanValue > 0)
    error('SBSO:InventorySS:InvalidDemandMean', ...
        'meanValue must be a finite positive real scalar.');
end

uniformDraw = rand(stream);
value = -double(meanValue) * log1p(-uniformDraw);

if ~(isfinite(value) && value >= 0)
    error('SBSO:InventorySS:InvalidRandomVariate', ...
        'Exponential sampling produced an invalid value.');
end
end
