function output = myStochasticCostSimulator(x, context)
%MYSTOCHASTICCOSTSIMULATOR Replication-level stochastic operating cost.
%   output = myStochasticCostSimulator(x, context) evaluates one
%   simulation replication at decision x = [x1, x2].
%
%   x                - Two-dimensional decision vector.
%   context          - SBSO ReplicationContext containing a RandStream.
%   output.objective - Scalar objective observation.
%
%   The expected cost is minimised at x = [1, 2], with an optimal
%   expected value of 10 over the decision space [0, 4]^2.
%
%   To integrate another simulation model, preserve the function
%   interface and adapt the replication logic and output fields.

x = double(x(:).');
if numel(x) ~= 2 || any(~isfinite(x))
    error('Expected two finite decision values.');
end
if ~isa(context.Stream, 'RandStream')
    error('A replication RandStream is required.');
end

meanCost = 10 + (x(1) - 1)^2 + 1.5 * (x(2) - 2)^2;

% Use the replication-specific random stream supplied by SBSO.
noise = 0.20 * randn(context.Stream);

output = struct('objective', meanCost + noise);
end
