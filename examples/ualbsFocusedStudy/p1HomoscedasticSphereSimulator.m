function output = p1HomoscedasticSphereSimulator(x, context)
%P1HOMOSCEDASTICSPHERESIMULATOR One P1 stochastic-objective replication.

xRow = localDecisionRow(x);
localRequireStreamContext(context);

expectedObjective = ...
    (xRow(1) - 1.5).^2 + ...
    (xRow(2) + 1.5).^2;
objective = expectedObjective + randn(context.Stream);

output = struct('objective', objective);
end

function xRow = localDecisionRow(x)
if ~(isnumeric(x) && isvector(x) && numel(x) == 2 && ...
        all(isfinite(x(:))))
    error('SBSO:p1HomoscedasticSphereSimulator:InvalidDecision', ...
        'x must be a finite numeric decision vector with two elements.');
end

xRow = double(x(:).');
end

function localRequireStreamContext(context)
if isempty(context)
    error('SBSO:p1HomoscedasticSphereSimulator:MissingStreamContext', ...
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
    error('SBSO:p1HomoscedasticSphereSimulator:MissingStreamContext', ...
        'context.Stream must be a RandStream object.');
end
end
