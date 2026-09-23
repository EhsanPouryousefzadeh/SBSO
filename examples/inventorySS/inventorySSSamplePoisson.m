function value = inventorySSSamplePoisson(stream, lambda)
%INVENTORYSSSAMPLEPOISSON Draw one Poisson random variate.
%   VALUE = INVENTORYSSSAMPLEPOISSON(STREAM, LAMBDA) uses the direct
%   product algorithm and draws only from the supplied RandStream.

if ~isa(stream, 'RandStream')
    error('SBSO:InventorySS:InvalidStream', ...
        'stream must be a RandStream object.');
end

if ~(isnumeric(lambda) && isreal(lambda) && isscalar(lambda) && ...
        isfinite(lambda) && lambda >= 0)
    error('SBSO:InventorySS:InvalidLeadMean', ...
        'lambda must be a finite nonnegative real scalar.');
end

lambda = double(lambda);
if lambda == 0
    value = 0;
    return;
end

threshold = exp(-lambda);
product = 1;
k = 0;

while product > threshold
    k = k + 1;
    product = product * rand(stream);
end

value = double(k - 1);
end
