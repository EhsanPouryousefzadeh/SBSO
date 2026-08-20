function outputs = run_noisy_quadratic_archive_band_search(varargin)
%RUN_NOISY_QUADRATIC_ARCHIVE_BAND_SEARCH Run noisyQuadratic ArchiveBandSearch.
%   ArchiveBandSearch is an archive-guided heuristic baseline.
%
%   This smoke workflow performs optimisation-time search only for the
%   noisyQuadratic example. It uses initial random exploration,
%   archive-guided candidate generation, finite candidate pools,
%   elite-centred local candidate proposals, global random proposals,
%   eligible-random fallback when finite candidate-set construction is empty,
%   an empirical archive-based Lipschitz search parameter, heuristic
%   lower/upper search bands, exploration-weighted acquisition, and fixed
%   full evaluation batches.
%
%   The empirical Lipschitz quantity is a heuristic search parameter. It is
%   not a certified Lipschitz constant of the expected objective. The
%   lower/upper search bands are heuristic acquisition quantities; they are
%   not deterministic objective bounds and are not statistical confidence
%   intervals. The current acquisition does not explicitly use Monte Carlo
%   variance or confidence half-width.
%
%   Returned objective estimates are optimisation-time search estimates. No
%   post-optimisation validation is performed. This workflow does not
%   compare against RandomSearch. It makes no convergence, global-optimality,
%   optimum-recovery, or superiority claim.

options = localParseOptions(varargin{:});
options.MaxOptimisationReplications = localDerivedOptimisationBudget(options);

problem = makeNoisyQuadraticProblem( ...
    'GlobalSeed', options.GlobalSeed, ...
    'ConfidenceLevel', options.ConfidenceLevel);

solver = sbso.algorithms.ArchiveBandSearch( ...
    'NumCandidates', options.NumCandidates, ...
    'NumInitialCandidates', options.NumInitialCandidates, ...
    'NumReplicationsPerCandidate', options.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', options.MaxOptimisationReplications, ...
    'CandidateSeed', options.CandidateSeed, ...
    'CandidatePoolSize', options.CandidatePoolSize, ...
    'LocalCandidateProbability', options.LocalCandidateProbability, ...
    'InitialBandFraction', options.InitialBandFraction, ...
    'FinalBandFraction', options.FinalBandFraction, ...
    'EliteFraction', options.EliteFraction, ...
    'ExplorationWeight', options.ExplorationWeight, ...
    'ExplorationDecay', options.ExplorationDecay, ...
    'LipschitzInflation', options.LipschitzInflation, ...
    'MinimumLipschitz', options.MinimumLipschitz, ...
    'AllowReevaluation', false);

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
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidNameValuePairs', ...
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
        case 'numcandidates'
            options.NumCandidates = localPositiveInteger( ...
                value, 'NumCandidates');
        case 'numinitialcandidates'
            options.NumInitialCandidates = localNonnegativeInteger( ...
                value, 'NumInitialCandidates');
        case 'numreplicationspercandidate'
            options.NumReplicationsPerCandidate = localPositiveInteger( ...
                value, 'NumReplicationsPerCandidate');
        case 'maxoptimisationreplications'
            options.MaxOptimisationReplications = ...
                localOptionalOptimisationBudget( ...
                value, 'MaxOptimisationReplications');
        case 'candidateseed'
            options.CandidateSeed = localSeed(value, 'CandidateSeed');
        case 'candidatepoolsize'
            options.CandidatePoolSize = localPositiveInteger( ...
                value, 'CandidatePoolSize');
        case 'localcandidateprobability'
            options.LocalCandidateProbability = localClosedUnitInterval( ...
                value, 'LocalCandidateProbability');
        case 'initialbandfraction'
            options.InitialBandFraction = localClosedUnitInterval( ...
                value, 'InitialBandFraction');
        case 'finalbandfraction'
            options.FinalBandFraction = localClosedUnitInterval( ...
                value, 'FinalBandFraction');
        case 'elitefraction'
            options.EliteFraction = localStrictPositiveUnitInterval( ...
                value, 'EliteFraction');
        case 'explorationweight'
            options.ExplorationWeight = localNonnegativeScalar( ...
                value, 'ExplorationWeight');
        case 'explorationdecay'
            options.ExplorationDecay = localClosedUnitInterval( ...
                value, 'ExplorationDecay');
        case 'lipschitzinflation'
            options.LipschitzInflation = localPositiveScalar( ...
                value, 'LipschitzInflation');
        case 'minimumlipschitz'
            options.MinimumLipschitz = localNonnegativeScalar( ...
                value, 'MinimumLipschitz');
        otherwise
            error('SBSO:runNoisyQuadraticArchiveBandSearch:UnknownOption', ...
                'Unknown option: %s.', rawName);
    end
end

options = localValidateOptionRelationships(options);
end

function options = localDefaultOptions()
options = struct();
options.GlobalSeed = 12345;
options.ConfidenceLevel = 0.95;
options.NumCandidates = 10;
options.NumInitialCandidates = 4;
options.NumReplicationsPerCandidate = 5;
options.MaxOptimisationReplications = [];
options.CandidateSeed = 5489;
options.CandidatePoolSize = 20;
options.LocalCandidateProbability = 0.85;
options.InitialBandFraction = 0.25;
options.FinalBandFraction = 0.05;
options.EliteFraction = 0.25;
options.ExplorationWeight = 0.50;
options.ExplorationDecay = 0.98;
options.LipschitzInflation = 1.25;
options.MinimumLipschitz = 1e-12;
end

function options = localValidateOptionRelationships(options)
if options.NumInitialCandidates > options.NumCandidates
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidInitialCount', ...
        'NumInitialCandidates must be less than or equal to NumCandidates.');
end

if options.FinalBandFraction > options.InitialBandFraction
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidBandFractions', ...
        'FinalBandFraction must be less than or equal to InitialBandFraction.');
end
end

function value = localDerivedOptimisationBudget(options)
if ~isempty(options.MaxOptimisationReplications)
    value = options.MaxOptimisationReplications;
    return;
end

value = options.NumCandidates * options.NumReplicationsPerCandidate;
end

function name = localOptionName(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidOptionName', ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidOptionName', ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localSeed(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 0 && value <= 2^32 - 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidSeed', ...
        '%s must be an integer scalar between 0 and 2^32 - 1.', name);
end

value = double(value);
end

function value = localConfidenceLevel(value)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value > 0 && value < 1)
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidConfidenceLevel', ...
        'ConfidenceLevel must be strictly between 0 and 1.');
end

value = double(value);
end

function value = localPositiveInteger(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidPositiveInteger', ...
        '%s must be a positive integer scalar.', name);
end

value = double(value);
end

function value = localNonnegativeInteger(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 0 && floor(value) == value)
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidNonnegativeInteger', ...
        '%s must be a nonnegative integer scalar.', name);
end

value = double(value);
end

function value = localOptionalOptimisationBudget(value, name)
if isempty(value)
    value = [];
    return;
end

if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 0 && floor(value) == value)
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidBudget', ...
        '%s must be empty or a finite nonnegative integer scalar.', name);
end

value = double(value);
end

function value = localClosedUnitInterval(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 0 && value <= 1)
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidFraction', ...
        '%s must be a finite scalar in [0, 1].', name);
end

value = double(value);
end

function value = localStrictPositiveUnitInterval(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value > 0 && value <= 1)
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidFraction', ...
        '%s must be a finite scalar in (0, 1].', name);
end

value = double(value);
end

function value = localNonnegativeScalar(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && value >= 0)
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidNonnegativeScalar', ...
        '%s must be a finite nonnegative scalar.', name);
end

value = double(value);
end

function value = localPositiveScalar(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && value > 0)
    error('SBSO:runNoisyQuadraticArchiveBandSearch:InvalidPositiveScalar', ...
        '%s must be a finite positive scalar.', name);
end

value = double(value);
end
