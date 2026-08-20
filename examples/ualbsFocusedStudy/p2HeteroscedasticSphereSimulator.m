function output = p2HeteroscedasticSphereSimulator(x, context)
%P2HETEROSCEDASTICSPHERESIMULATOR One P2 stochastic-objective replication.

xRow = localDecisionRow(x);
localRequireStreamContext(context);

expectedObjective = ...
    (xRow(1) - 1.5).^2 + ...
    (xRow(2) + 1.5).^2;
q = (xRow(1) + xRow(2)) / 10;
conditionalVariance = 1 + 0.8 * q;

if ~(isfinite(conditionalVariance) && conditionalVariance > 0)
    error('SBSO:p2HeteroscedasticSphereSimulator:InvalidVariance', ...
        'The frozen conditional variance must be finite and positive.');
end

conditionalStandardDeviation = sqrt(conditionalVariance);
objective = expectedObjective + ...
    conditionalStandardDeviation * randn(context.Stream);

output = struct('objective', objective);
end

function xRow = localDecisionRow(x)
if ~(isnumeric(x) && isvector(x) && numel(x) == 2 && ...
        all(isfinite(x(:))))
    error('SBSO:p2HeteroscedasticSphereSimulator:InvalidDecision', ...
        'x must be a finite numeric decision vector with two elements.');
end

xRow = double(x(:).');
end

function localRequireStreamContext(context)
if isempty(context)
    error('SBSO:p2HeteroscedasticSphereSimulator:MissingStreamContext', ...
        'context.Stream must be a RandStream object.');
end

if isobject(context)
    hasStream = isprop(context, 'Stream');
elseif isstruct(context) && isscalar(context)
    hasStream = isfield(context, 'Stream');
else
    hasStream = false;
end

if ~hasStream || ~isa(context.Stream, 'RandStream')
    error('SBSO:p2HeteroscedasticSphereSimulator:MissingStreamContext', ...
        'context.Stream must be a RandStream object.');
end
end
