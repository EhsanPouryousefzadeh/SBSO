function output = bbobNoisySimulator(x, context, instance)
%BBOBNOISYSIMULATOR Generate one historical BBOB-Noisy observation.
%   OUTPUT = BBOBNOISYSIMULATOR(X, CONTEXT, INSTANCE) evaluates a fixed
%   deterministic instance and applies its legacy-definition-compatible
%   stochastic transform using the SBSO-controlled replication stream.

components = evaluateBBOBNoisyDeterministic(instance, x);
localRequireStreamContext(context);
specification = bbobNoisySpecification( ...
    instance.FunctionId, instance.Dimension);
noisyRaw = applyBBOBNoisyLaw( ...
    components.rawLandscape, specification, context.Stream);

objective = noisyRaw + components.boundaryPenalty + components.fopt;
output = struct( ...
    'objective', objective, ...
    'rawLandscape', components.rawLandscape, ...
    'noisyRaw', noisyRaw, ...
    'boundaryPenalty', components.boundaryPenalty, ...
    'fopt', components.fopt);
end

function localRequireStreamContext(context)
if nargin < 1 || isempty(context)
    error('SBSO:bbobNoisySimulator:MissingStreamContext', ...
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
    error('SBSO:bbobNoisySimulator:MissingStreamContext', ...
        'context.Stream must be a RandStream object.');
end
end
