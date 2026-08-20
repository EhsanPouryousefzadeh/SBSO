function problem = makeNoisyQuadraticProblem(varargin)
%MAKENOISYQUADRATICPROBLEM Construct the unconstrained noisyQuadratic example.

config = localDefaultConfig();
config = localApplyNameValue(config, varargin{:});
config = localValidateConfig(config);

space = sbso.space.BoxSpace(config.LowerBound, config.UpperBound);

simulator = sbso.simulation.FunctionSimulator( ...
    @noisyQuadraticSimulator, ...
    'Name', 'noisyQuadraticSimulator', ...
    'Metadata', struct('exampleName', 'noisyQuadratic'));

estimator = sbso.estimation.MeanEstimator( ...
    'ConfidenceLevel', config.ConfidenceLevel, ...
    'Name', 'noisyQuadraticMeanEstimator');

manager = sbso.rng.RNGManager( ...
    config.GlobalSeed, ...
    'RNGProtocolId', config.RNGProtocolId, ...
    'UseStreams', config.UseStreams, ...
    'SeedMode', 'evaluation', ...
    'Metadata', struct('exampleName', 'noisyQuadratic'));

problemMetadata = config.Metadata;
problemMetadata.exampleName = 'noisyQuadratic';

problem = sbso.core.Problem( ...
    'Name', config.Name, ...
    'ProblemId', config.ProblemId, ...
    'Description', config.Description, ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(output, x, context) output.objective, ...
    'Estimator', estimator, ...
    'RNGManager', manager, ...
    'ObjectiveSense', config.ObjectiveSense, ...
    'Metadata', problemMetadata);
end

function config = localDefaultConfig()
config = struct();
config.Name = "noisyQuadratic";
config.ProblemId = "noisyQuadratic_v1";
config.Description = "Unconstrained noisy quadratic smoke-test problem.";
config.ObjectiveSense = "minimize";
config.LowerBound = [-5 -5];
config.UpperBound = [5 5];
config.Centre = [1 -1];
config.Sigma = 0.10;
config.ConfidenceLevel = 0.95;
config.GlobalSeed = 12345;
config.RNGProtocolId = "noisyQuadratic-independent";
config.UseStreams = true;
config.Metadata = struct();
end

function config = localApplyNameValue(config, varargin)
if mod(numel(varargin), 2) ~= 0
    error('SBSO:makeNoisyQuadraticProblem:InvalidNameValuePairs', ...
        'Arguments must be provided as name-value pairs.');
end

for k = 1:2:numel(varargin)
    name = localOptionName(varargin{k});
    value = varargin{k + 1};

    switch name
        case 'globalseed'
            config.GlobalSeed = value;
        case 'confidencelevel'
            config.ConfidenceLevel = value;
        case 'metadata'
            config.Metadata = localStruct(value, 'Metadata');
        otherwise
            error('SBSO:makeNoisyQuadraticProblem:UnknownOption', ...
                'Unknown option: %s.', varargin{k});
    end
end
end

function config = localValidateConfig(config)
config.LowerBound = localRowVector(config.LowerBound, 2, 'LowerBound');
config.UpperBound = localRowVector(config.UpperBound, 2, 'UpperBound');

if any(config.UpperBound <= config.LowerBound)
    error('SBSO:makeNoisyQuadraticProblem:InvalidBounds', ...
        'Each UpperBound entry must be greater than LowerBound.');
end

config.Centre = localRowVector(config.Centre, 2, 'Centre');
config.Sigma = localNonnegativeScalar(config.Sigma, 'Sigma');
config.ConfidenceLevel = localConfidenceLevel(config.ConfidenceLevel);
config.GlobalSeed = localSeed(config.GlobalSeed, 'GlobalSeed');
end

function name = localOptionName(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:makeNoisyQuadraticProblem:InvalidOptionName', ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:makeNoisyQuadraticProblem:InvalidOptionName', ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localStruct(value, name)
if ~(isstruct(value) && isscalar(value))
    error('SBSO:makeNoisyQuadraticProblem:InvalidStruct', ...
        '%s must be a scalar struct.', name);
end
end

function value = localRowVector(value, dimension, name)
if ~(isnumeric(value) && isvector(value) && numel(value) == dimension && ...
        all(isfinite(value(:))))
    error('SBSO:makeNoisyQuadraticProblem:InvalidVector', ...
        '%s must be a finite numeric vector with %d elements.', ...
        name, dimension);
end

value = double(value(:).');
end

function value = localNonnegativeScalar(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && value >= 0)
    error('SBSO:makeNoisyQuadraticProblem:InvalidScalar', ...
        '%s must be a finite nonnegative numeric scalar.', name);
end

value = double(value);
end

function value = localConfidenceLevel(value)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value > 0 && value < 1)
    error('SBSO:makeNoisyQuadraticProblem:InvalidConfidenceLevel', ...
        'ConfidenceLevel must be strictly between 0 and 1.');
end

value = double(value);
end

function value = localSeed(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 0 && value <= 2^32 - 1 && floor(value) == value)
    error('SBSO:makeNoisyQuadraticProblem:InvalidSeed', ...
        '%s must be an integer scalar between 0 and 2^32 - 1.', name);
end

value = double(value);
end
