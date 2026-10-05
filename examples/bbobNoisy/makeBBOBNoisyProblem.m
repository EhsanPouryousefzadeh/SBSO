function problem = makeBBOBNoisyProblem(functionId, dimension, instanceId, varargin)
%MAKEBBOBNOISYPROBLEM Construct an unconstrained BBOB-Noisy problem.
%   PROBLEM = MAKEBBOBNOISYPROBLEM(FUNCTIONID, DIMENSION, INSTANCEID)
%   creates a fixed historical BBOB structural instance with RR-6869
%   observations controlled by SBSO replication streams.
%
%   Optional name-value arguments are GlobalSeed and RNGProtocolId.

config = localDefaultConfig();
config = localApplyNameValue(config, varargin{:});
instance = makeBBOBNoisyInstance(functionId, dimension, instanceId);
specification = bbobNoisySpecification( ...
    instance.FunctionId, instance.Dimension);

if specification.FunctionFamily ~= string(instance.Family)
    error('SBSO:makeBBOBNoisyProblem:InconsistentFunctionFamily', ...
        'The deterministic instance and noise specification are inconsistent.');
end

space = sbso.space.BoxSpace(instance.LowerBound, instance.UpperBound);
provenance = localProvenance(instance, specification);
simulatorName = localSimulatorName(instance, specification);

simulator = sbso.simulation.FunctionSimulator( ...
    @(x, context) bbobNoisySimulator(x, context, instance), ...
    'Name', simulatorName, ...
    'Metadata', provenance);

estimator = sbso.estimation.MeanEstimator( ...
    'Name', 'bbobNoisyMeanEstimator', ...
    'Metadata', struct( ...
        'benchmarkFamily', "BBOB-Noisy", ...
        'observationProtocolVersion', "rr-6869-three-law-v2"));

manager = sbso.rng.RNGManager( ...
    config.GlobalSeed, ...
    'RNGProtocolId', config.RNGProtocolId, ...
    'UseStreams', true, ...
    'SeedMode', 'evaluation', ...
    'Metadata', struct( ...
        'benchmarkFamily', "BBOB-Noisy", ...
        'observationProtocolVersion', "rr-6869-three-law-v2"));

problemMetadata = provenance;
problemMetadata.simulationGlobalSeed = config.GlobalSeed;
problemMetadata.rngProtocolId = config.RNGProtocolId;

problem = sbso.core.Problem( ...
    'Name', sprintf('BBOB-Noisy f%d D%d instance %d', ...
        instance.FunctionId, instance.Dimension, instance.InstanceId), ...
    'ProblemId', localProblemId(instance, specification), ...
    'Description', sprintf('%s with %s %s BBOB observation noise.', ...
        char(specification.FunctionName), char(specification.NoiseStrength), ...
        char(specification.NoiseModel)), ...
    'DecisionSpace', space, ...
    'Simulator', simulator, ...
    'ObjectiveMap', @(output, x, context) output.objective, ...
    'Estimator', estimator, ...
    'RNGManager', manager, ...
    'ObjectiveSense', 'minimize', ...
    'Metadata', problemMetadata);
end

function config = localDefaultConfig()
config = struct( ...
    'GlobalSeed', 12345, ...
    'RNGProtocolId', "bbob-noisy-independent-v1");
end

function config = localApplyNameValue(config, varargin)
if mod(numel(varargin), 2) ~= 0
    error('SBSO:makeBBOBNoisyProblem:InvalidNameValuePairs', ...
        'Optional arguments must be provided as name-value pairs.');
end

for index = 1:2:numel(varargin)
    name = localOptionName(varargin{index});
    value = varargin{index + 1};

    switch name
        case 'globalseed'
            config.GlobalSeed = localSeed(value);
        case 'rngprotocolid'
            config.RNGProtocolId = localScalarText(value, 'RNGProtocolId');
        otherwise
            error('SBSO:makeBBOBNoisyProblem:UnknownOption', ...
                'Unknown option: %s.', name);
    end
end
end

function provenance = localProvenance(instance, specification)
provenance = struct();
provenance.benchmarkFamily = "BBOB-Noisy";
provenance.functionId = instance.FunctionId;
provenance.functionFamily = specification.FunctionFamily;
provenance.functionName = specification.FunctionName;
provenance.dimension = instance.Dimension;
provenance.bbobInstanceId = instance.InstanceId;
provenance.structuralSeed = instance.StructuralSeed;
provenance.xopt = instance.XOpt;
provenance.fopt = instance.FOpt;
provenance.scale = instance.Scale;
provenance.rotation = instance.Rotation;
provenance.linearTransform = instance.LinearTransform;
if ~isempty(fieldnames(instance.FamilyData))
    provenance.familyData = instance.FamilyData;
end
provenance.noiseModel = specification.NoiseModel;
provenance.gaussianBeta = specification.GaussianBeta;
provenance.uniformAlpha = specification.UniformAlpha;
provenance.uniformBeta = specification.UniformBeta;
provenance.cauchyAlpha = specification.CauchyAlpha;
provenance.cauchyProbability = specification.CauchyProbability;
provenance.noiseStrength = specification.NoiseStrength;
provenance.decisionDomain = struct( ...
    'lowerBound', instance.LowerBound, ...
    'upperBound', instance.UpperBound);
provenance.historicalReference = "bboball15.03";
provenance.historicalSourceFile = "matlab/benchmarksnoisy.m";
provenance.historicalSourceFileSHA256 = ...
    "9852FDD3FDE0C6BBB39D269B2875D5E4B8523254389A68E282CB4E6428D18210";
provenance.historicalArchiveSHA256 = ...
    "79A271378EEC0DC30E8A467703F40B613A009CFEF4DC32A959B6EFDEF658CE04";
provenance.observationProtocolVersion = "rr-6869-three-law-v2";
provenance.implementationVersion = "sbso-bbob-noisy-v2";
provenance.simulatorVersion = "sbso-bbob-noisy-v2";
end

function name = localSimulatorName(instance, specification)
name = sprintf('bbob-noisy-f%d-d%d-i%d-%s-%s-v2', ...
    instance.FunctionId, instance.Dimension, instance.InstanceId, ...
    char(specification.NoiseModel), char(specification.NoiseStrength));
end

function problemId = localProblemId(instance, specification)
problemId = sprintf('bbob-noisy-f%d-d%d-i%d-%s-%s-v2', ...
    instance.FunctionId, instance.Dimension, instance.InstanceId, ...
    char(specification.NoiseModel), char(specification.NoiseStrength));
end

function name = localOptionName(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:makeBBOBNoisyProblem:InvalidOptionName', ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:makeBBOBNoisyProblem:InvalidOptionName', ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localSeed(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && value <= 2^32 - 1 && ...
        value == floor(value))
    error('SBSO:makeBBOBNoisyProblem:InvalidGlobalSeed', ...
        'GlobalSeed must be an integer scalar between 0 and 2^32 - 1.');
end
value = double(value);
end

function text = localScalarText(value, name)
if ischar(value) && ~isempty(strtrim(value))
    text = string(strtrim(value));
elseif isstring(value) && isscalar(value) && strlength(strtrim(value)) > 0
    text = strtrim(value);
else
    error('SBSO:makeBBOBNoisyProblem:InvalidText', ...
        '%s must be a nonempty scalar string or character vector.', name);
end
end
