function problem = makeP3F8F2DerivedProblem(varargin)
%MAKEP3F8F2DERIVEDPROBLEM Construct the frozen P3 fixture.
%   Optional name-value arguments are GlobalSeed, RNGProtocolId,
%   ConfidenceLevel, and Metadata.

config = localDefaultConfig();
config = localApplyNameValue(config, varargin{:});
config = localValidateConfig(config);
metadata = localProvenanceMetadata(config.Metadata);

space = sbso.space.BoxSpace([-5 -5], [5 5]);

simulator = sbso.simulation.FunctionSimulator( ...
    @p3F8F2DerivedSimulator, ...
    'Name', 'p3F8F2DerivedSimulator', ...
    'Metadata', metadata);

estimator = sbso.estimation.MeanEstimator( ...
    'ConfidenceLevel', config.ConfidenceLevel, ...
    'Name', 'p3F8F2DerivedMeanEstimator');

manager = sbso.rng.RNGManager( ...
    config.GlobalSeed, ...
    'RNGProtocolId', config.RNGProtocolId, ...
    'StreamType', 'mt19937ar', ...
    'UseStreams', true, ...
    'SeedMode', 'evaluation', ...
    'Metadata', metadata);

problem = sbso.core.Problem( ...
    'Name', 'P3StochasticF8F2Derived', ...
    'ProblemId', 'ualbsFocusedStudy_p3_f8f2d_v1', ...
    'Description', 'Frozen P3 stochastic problem fixture.', ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(output, x, context) output.objective, ...
    'Estimator', estimator, ...
    'RNGManager', manager, ...
    'ObjectiveSense', 'minimize', ...
    'Metadata', metadata);
end

function config = localDefaultConfig()
config = struct();
config.GlobalSeed = 0;
config.RNGProtocolId = "ualbsFocusedStudy_p3_f8f2d_rng_v1";
config.ConfidenceLevel = 0.95;
config.Metadata = struct();
end

function config = localApplyNameValue(config, varargin)
if mod(numel(varargin), 2) ~= 0
    error('SBSO:makeP3F8F2DerivedProblem:InvalidNameValuePairs', ...
        'Arguments must be provided as name-value pairs.');
end

for k = 1:2:numel(varargin)
    name = localOptionName(varargin{k});
    value = varargin{k + 1};

    switch name
        case 'globalseed'
            config.GlobalSeed = value;
        case 'rngprotocolid'
            config.RNGProtocolId = value;
        case 'confidencelevel'
            config.ConfidenceLevel = value;
        case 'metadata'
            config.Metadata = localScalarStruct(value, 'Metadata');
        otherwise
            error('SBSO:makeP3F8F2DerivedProblem:UnknownOption', ...
                'Unknown option: %s.', varargin{k});
    end
end
end

function config = localValidateConfig(config)
config.GlobalSeed = localSeed(config.GlobalSeed);
config.RNGProtocolId = localScalarText( ...
    config.RNGProtocolId, 'RNGProtocolId');
config.ConfidenceLevel = localConfidenceLevel(config.ConfidenceLevel);
end

function metadata = localProvenanceMetadata(callerMetadata)
metadata = callerMetadata;
metadata.studyName = "ualbsFocusedStudy";
metadata.problemKey = "p3";
metadata.definitionVersion = "1";
end

function name = localOptionName(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:makeP3F8F2DerivedProblem:InvalidOptionName', ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:makeP3F8F2DerivedProblem:InvalidOptionName', ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localScalarStruct(value, name)
if ~(isstruct(value) && isscalar(value))
    error('SBSO:makeP3F8F2DerivedProblem:InvalidStruct', ...
        '%s must be a scalar struct.', name);
end
end

function value = localScalarText(value, name)
if ischar(value) && ~isempty(strtrim(value))
    value = string(strtrim(value));
elseif isstring(value) && isscalar(value) && strlength(strtrim(value)) > 0
    value = strtrim(value);
else
    error('SBSO:makeP3F8F2DerivedProblem:InvalidText', ...
        '%s must be a nonempty scalar string or character vector.', name);
end
end

function value = localConfidenceLevel(value)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value > 0 && value < 1)
    error('SBSO:makeP3F8F2DerivedProblem:InvalidConfidenceLevel', ...
        'ConfidenceLevel must be strictly between 0 and 1.');
end

value = double(value);
end

function value = localSeed(value)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 0 && value <= 2^32 - 1 && floor(value) == value)
    error('SBSO:makeP3F8F2DerivedProblem:InvalidSeed', ...
        'GlobalSeed must be an integer scalar between 0 and 2^32 - 1.');
end

value = double(value);
end
