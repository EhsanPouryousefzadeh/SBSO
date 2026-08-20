function outputs = run_noisy_quadratic_random_search(varargin)
%RUN_NOISY_QUADRATIC_RANDOM_SEARCH Run the Batch 1 RandomSearch workflow.
%   The returned incumbent and objective estimates are optimisation-time
%   search outputs. They are not post-optimisation validated performance
%   estimates.

[solverOptions, problemArgs] = localParseOptions(varargin{:});

problem = makeNoisyQuadraticProblem(problemArgs{:});

solver = sbso.algorithms.RandomSearch( ...
    'NumCandidates', solverOptions.NumCandidates, ...
    'NumReplicationsPerCandidate', ...
        solverOptions.NumReplicationsPerCandidate, ...
    'CandidateSeed', solverOptions.CandidateSeed, ...
    'Verbose', solverOptions.Verbose);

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

function [solverOptions, problemArgs] = localParseOptions(varargin)
solverOptions = localDefaultSolverOptions();
problemArgs = {};

if mod(numel(varargin), 2) ~= 0
    error('SBSO:runNoisyQuadraticRandomSearch:InvalidNameValuePairs', ...
        'Arguments must be provided as name-value pairs.');
end

for k = 1:2:numel(varargin)
    rawName = varargin{k};
    value = varargin{k + 1};
    name = localOptionName(rawName);

    switch name
        case 'numcandidates'
            solverOptions.NumCandidates = localPositiveInteger( ...
                value, 'NumCandidates');
        case 'numreplicationspercandidate'
            solverOptions.NumReplicationsPerCandidate = ...
                localPositiveInteger(value, 'NumReplicationsPerCandidate');
        case 'candidateseed'
            solverOptions.CandidateSeed = localSeed(value, 'CandidateSeed');
        case 'verbose'
            solverOptions.Verbose = localLogicalScalar(value, 'Verbose');
        case {'globalseed', 'confidencelevel', 'metadata'}
            problemArgs = [problemArgs, {rawName, value}]; %#ok<AGROW>
        otherwise
            error('SBSO:runNoisyQuadraticRandomSearch:UnknownOption', ...
                'Unknown option: %s.', rawName);
    end
end
end

function solverOptions = localDefaultSolverOptions()
solverOptions = struct();
solverOptions.NumCandidates = 10;
solverOptions.NumReplicationsPerCandidate = 5;
solverOptions.CandidateSeed = 5489;
solverOptions.Verbose = false;
end

function name = localOptionName(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:runNoisyQuadraticRandomSearch:InvalidOptionName', ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:runNoisyQuadraticRandomSearch:InvalidOptionName', ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localPositiveInteger(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticRandomSearch:InvalidPositiveInteger', ...
        '%s must be a positive integer scalar.', name);
end

value = double(value);
end

function value = localSeed(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 0 && value <= 2^32 - 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticRandomSearch:InvalidSeed', ...
        '%s must be an integer scalar between 0 and 2^32 - 1.', name);
end

value = double(value);
end

function value = localLogicalScalar(value, name)
if ~(islogical(value) && isscalar(value))
    error('SBSO:runNoisyQuadraticRandomSearch:InvalidLogical', ...
        '%s must be a logical scalar.', name);
end
end
