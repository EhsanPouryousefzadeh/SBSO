function outputs = run_noisy_quadratic_gaussian_process_bo(varargin)
%RUN_NOISY_QUADRATIC_GAUSSIAN_PROCESS_BO Run noisyQuadratic GaussianProcessBO.
%   This workflow runs the standard MathWorks bayesopt reference backend
%   through SBSO. Simulator evaluation remains EvaluationOracle-mediated
%   inside GaussianProcessBO, and each backend observation is one current
%   fixed-replication Monte Carlo batch sample mean.
%
%   Statistical observation-model assumptions internal to the optional
%   bayesopt backend are specific to GaussianProcessBO, not assumptions of
%   SBSO generally. The returned SolverResult is optimisation-time only.
%   Separate validation is not performed here, and the provisional visited-
%   point recommendation must not be treated as independently validated
%   performance.

options = localParseOptions(varargin{:});

problem = makeNoisyQuadraticProblem( ...
    'GlobalSeed', options.GlobalSeed, ...
    'ConfidenceLevel', options.ConfidenceLevel);

solver = sbso.algorithms.GaussianProcessBO( ...
    'NumReplicationsPerCandidate', ...
        options.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', ...
        options.MaxOptimisationReplications, ...
    'SearchSeed', options.SearchSeed, ...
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
    error('SBSO:runNoisyQuadraticGaussianProcessBO:InvalidNameValuePairs', ...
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
        case 'numreplicationspercandidate'
            options.NumReplicationsPerCandidate = localPositiveInteger( ...
                value, 'NumReplicationsPerCandidate');
        case 'maxoptimisationreplications'
            options.MaxOptimisationReplications = ...
                localNonnegativeInteger( ...
                value, 'MaxOptimisationReplications');
        case 'searchseed'
            options.SearchSeed = localSeed(value, 'SearchSeed');
        case 'verbose'
            options.Verbose = localLogicalScalar(value, 'Verbose');
        otherwise
            error('SBSO:runNoisyQuadraticGaussianProcessBO:UnknownOption', ...
                'Unknown option: %s.', rawName);
    end
end
end

function options = localDefaultOptions()
options = struct();
options.GlobalSeed = 12345;
options.ConfidenceLevel = 0.95;
options.NumReplicationsPerCandidate = 5;
options.MaxOptimisationReplications = 50;
options.SearchSeed = 5489;
options.Verbose = false;
end

function name = localOptionName(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:runNoisyQuadraticGaussianProcessBO:InvalidOptionName', ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:runNoisyQuadraticGaussianProcessBO:InvalidOptionName', ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localSeed(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && value <= 2^32 - 1 && ...
        floor(value) == value)
    error('SBSO:runNoisyQuadraticGaussianProcessBO:InvalidSeed', ...
        '%s must be an integer scalar between 0 and 2^32 - 1.', name);
end

value = double(value);
end

function value = localConfidenceLevel(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value > 0 && value < 1)
    error('SBSO:runNoisyQuadraticGaussianProcessBO:InvalidConfidenceLevel', ...
        'ConfidenceLevel must be a finite scalar strictly between 0 and 1.');
end

value = double(value);
end

function value = localPositiveInteger(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticGaussianProcessBO:InvalidPositiveInteger', ...
        '%s must be a positive integer scalar.', name);
end

value = double(value);
end

function value = localNonnegativeInteger(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && floor(value) == value)
    error('SBSO:runNoisyQuadraticGaussianProcessBO:InvalidNonnegativeInteger', ...
        '%s must be a finite nonnegative integer scalar.', name);
end

value = double(value);
end

function value = localLogicalScalar(value, name)
validLogical = islogical(value) && isscalar(value);
validNumeric = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && ismember(value, [0 1]);

if ~(validLogical || validNumeric)
    error('SBSO:runNoisyQuadraticGaussianProcessBO:InvalidLogical', ...
        '%s must be a scalar logical or numeric 0/1 value.', name);
end

value = logical(value);
end
