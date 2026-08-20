function outputs = run_noisy_quadratic_spsa(varargin)
%RUN_NOISY_QUADRATIC_SPSA Run the noisyQuadratic SPSA workflow.
%   SPSA is the committed first-order two-sided stochastic-approximation
%   reference solver. This workflow is optimisation-time only, and the
%   noisyQuadratic objective observations are Monte Carlo/noisy simulation
%   observations.
%
%   The final SPSA iterate is the provisional recommendation. It is
%   intentionally not evaluated during optimisation. Therefore its
%   optimisation-time objective estimate and confidence half-width are
%   unavailable and reported as NaN.
%
%   Final performance reporting requires a separate post-optimisation
%   validation stage, which is not part of Batch S2. This workflow makes no
%   convergence, global-optimality, optimum-recovery, or superiority claim.
%   The selected gains and replication count are example configuration
%   values, not claimed optimal tuning.

options = localParseOptions(varargin{:});

problem = makeNoisyQuadraticProblem( ...
    'GlobalSeed', options.GlobalSeed, ...
    'ConfidenceLevel', options.ConfidenceLevel);

solver = sbso.algorithms.SPSA( ...
    'InitialPoint', options.InitialPoint, ...
    'GainScale', options.GainScale, ...
    'StabilityConstant', options.StabilityConstant, ...
    'PerturbationScale', options.PerturbationScale, ...
    'GainExponent', options.GainExponent, ...
    'PerturbationExponent', options.PerturbationExponent, ...
    'NumReplicationsPerPerturbation', ...
        options.NumReplicationsPerPerturbation, ...
    'MaxOptimisationReplications', ...
        options.MaxOptimisationReplications, ...
    'PerturbationSeed', options.PerturbationSeed, ...
    'Verbose', options.Verbose);

solverResult = solver.solve(problem);

outputs = struct();
outputs.problem = problem;
outputs.solver = solver;
outputs.solverResult = solverResult;
outputs.solverTable = solver.toTable();
outputs.resultTable = solverResult.toTable();
outputs.incumbentTable = solverResult.incumbentTable();
outputs.archiveTable = solverResult.archiveTable();
outputs.batchesTable = solverResult.batchesTable();
outputs.traceTable = solverResult.traceTable();
end

function options = localParseOptions(varargin)
options = localDefaultOptions();

if mod(numel(varargin), 2) ~= 0
    error('SBSO:runNoisyQuadraticSPSA:InvalidNameValuePairs', ...
        'Arguments must be provided as name-value pairs.');
end

for k = 1:2:numel(varargin)
    rawName = varargin{k};
    value = varargin{k + 1};
    name = localOptionName(rawName);

    switch name
        case 'globalseed'
            options.GlobalSeed = localSeed(value, 'GlobalSeed');
        case 'confidencelevel'
            options.ConfidenceLevel = localConfidenceLevel(value);
        case 'initialpoint'
            options.InitialPoint = localInitialPoint(value);
        case 'gainscale'
            options.GainScale = localPositiveScalar(value, 'GainScale');
        case 'stabilityconstant'
            options.StabilityConstant = localNonnegativeScalar( ...
                value, 'StabilityConstant');
        case 'perturbationscale'
            options.PerturbationScale = localPositiveScalar( ...
                value, 'PerturbationScale');
        case 'gainexponent'
            options.GainExponent = localGainExponent(value);
        case 'perturbationexponent'
            options.PerturbationExponent = localPositiveScalar( ...
                value, 'PerturbationExponent');
        case 'numreplicationsperperturbation'
            options.NumReplicationsPerPerturbation = ...
                localPositiveInteger( ...
                value, 'NumReplicationsPerPerturbation');
        case 'maxoptimisationreplications'
            options.MaxOptimisationReplications = ...
                localNonnegativeInteger( ...
                value, 'MaxOptimisationReplications');
        case 'perturbationseed'
            options.PerturbationSeed = localSeed( ...
                value, 'PerturbationSeed');
        case 'verbose'
            options.Verbose = localLogicalScalar(value, 'Verbose');
        otherwise
            error('SBSO:runNoisyQuadraticSPSA:UnknownOption', ...
                'Unknown option: %s.', rawName);
    end
end

if options.GainExponent - options.PerturbationExponent <= 0.5
    error('SBSO:runNoisyQuadraticSPSA:InvalidGainRelationship', ...
        ['GainExponent - PerturbationExponent must be strictly ', ...
         'greater than 0.5.']);
end
end

function options = localDefaultOptions()
options = struct();
options.GlobalSeed = 12345;
options.ConfidenceLevel = 0.95;
options.InitialPoint = [0 0];
options.GainScale = 0.20;
options.StabilityConstant = 0;
options.PerturbationScale = 0.10;
options.GainExponent = 0.602;
options.PerturbationExponent = 0.101;
options.NumReplicationsPerPerturbation = 5;
options.MaxOptimisationReplications = 50;
options.PerturbationSeed = 5489;
options.Verbose = false;
end

function name = localOptionName(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:runNoisyQuadraticSPSA:InvalidOptionName', ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:runNoisyQuadraticSPSA:InvalidOptionName', ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localSeed(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && value <= 2^32 - 1 && ...
        floor(value) == value)
    error('SBSO:runNoisyQuadraticSPSA:InvalidSeed', ...
        '%s must be an integer scalar between 0 and 2^32 - 1.', name);
end

value = double(value);
end

function value = localConfidenceLevel(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value > 0 && value < 1)
    error('SBSO:runNoisyQuadraticSPSA:InvalidConfidenceLevel', ...
        'ConfidenceLevel must be a finite scalar strictly between 0 and 1.');
end

value = double(value);
end

function value = localInitialPoint(value)
if ~(isnumeric(value) && isreal(value) && isvector(value) && ...
        ~isempty(value) && all(isfinite(value(:))))
    error('SBSO:runNoisyQuadraticSPSA:InvalidInitialPoint', ...
        'InitialPoint must be a nonempty finite numeric vector.');
end

value = double(value(:).');
end

function value = localPositiveScalar(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value > 0)
    error('SBSO:runNoisyQuadraticSPSA:InvalidPositiveScalar', ...
        '%s must be a finite positive scalar.', name);
end

value = double(value);
end

function value = localNonnegativeScalar(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0)
    error('SBSO:runNoisyQuadraticSPSA:InvalidNonnegativeScalar', ...
        '%s must be a finite nonnegative scalar.', name);
end

value = double(value);
end

function value = localGainExponent(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value > 0 && value <= 1)
    error('SBSO:runNoisyQuadraticSPSA:InvalidGainExponent', ...
        'GainExponent must be a finite scalar in (0, 1].');
end

value = double(value);
end

function value = localPositiveInteger(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticSPSA:InvalidPositiveInteger', ...
        '%s must be a positive integer scalar.', name);
end

value = double(value);
end

function value = localNonnegativeInteger(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && floor(value) == value)
    error('SBSO:runNoisyQuadraticSPSA:InvalidNonnegativeInteger', ...
        '%s must be a finite nonnegative integer scalar.', name);
end

value = double(value);
end

function value = localLogicalScalar(value, name)
validLogical = islogical(value) && isscalar(value);
validNumeric = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && ismember(value, [0 1]);

if ~(validLogical || validNumeric)
    error('SBSO:runNoisyQuadraticSPSA:InvalidLogical', ...
        '%s must be a scalar logical or numeric 0/1 value.', name);
end

value = logical(value);
end
