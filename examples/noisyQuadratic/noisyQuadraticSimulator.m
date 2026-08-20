function output = noisyQuadraticSimulator(x, context)
%NOISYQUADRATICSIMULATOR Replication-level noisy quadratic observation.

xRow = localDecisionRow(x);
localRequireStreamContext(context);

deterministicObjective = ...
    (xRow(1) - 1).^2 + ...
    (xRow(2) + 1).^2;

objectiveNoise = 0.10 * randn(context.Stream);
objective = deterministicObjective + objectiveNoise;

output = struct( ...
    'objective', objective, ...
    'deterministicObjective', deterministicObjective, ...
    'objectiveNoise', objectiveNoise);
end

function xRow = localDecisionRow(x)
if ~(isnumeric(x) && isvector(x) && numel(x) == 2 && ...
        all(isfinite(x(:))))
    error('SBSO:noisyQuadraticSimulator:InvalidDecision', ...
        'x must be a finite numeric decision vector with two elements.');
end

xRow = double(x(:).');
end

function localRequireStreamContext(context)
if nargin < 1 || isempty(context)
    error('SBSO:noisyQuadraticSimulator:MissingStreamContext', ...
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
    error('SBSO:noisyQuadraticSimulator:MissingStreamContext', ...
        'context.Stream must be a RandStream object.');
end
end
