function output = p3F8F2DerivedSimulator(x, context)
%P3F8F2DERIVEDSIMULATOR One P3 stochastic-objective replication.

xRow = localDecisionRow(x);
localRequireStreamContext(context);

theta = pi / 6;
rotation = [ ...
    cos(theta), -sin(theta); ...
    sin(theta),  cos(theta)];
z = [1; 1] + rotation * (xRow.' - [1.5; -1.5]);
t = 100 * (z(1).^2 - z(2)).^2 + (1 - z(1)).^2;
expectedObjective = 1 + t / 4000 - cos(t);
objective = expectedObjective + randn(context.Stream);

output = struct('objective', objective);
end

function xRow = localDecisionRow(x)
if ~(isnumeric(x) && isvector(x) && numel(x) == 2 && ...
        all(isfinite(x(:))))
    error('SBSO:p3F8F2DerivedSimulator:InvalidDecision', ...
        'x must be a finite numeric decision vector with two elements.');
end

xRow = double(x(:).');
end

function localRequireStreamContext(context)
if isempty(context)
    error('SBSO:p3F8F2DerivedSimulator:MissingStreamContext', ...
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
    error('SBSO:p3F8F2DerivedSimulator:MissingStreamContext', ...
        'context.Stream must be a RandStream object.');
end
end
