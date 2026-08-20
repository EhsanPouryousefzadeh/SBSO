function outputs = ...
        run_noisy_quadratic_uncertainty_aware_lipschitz_band_search(varargin)
%RUN_NOISY_QUADRATIC_UNCERTAINTY_AWARE_LIPSCHITZ_BAND_SEARCH Run UALBS.
%   This is the noisyQuadratic UALBS optimisation-time workflow. UALBS
%   propagates pooled Monte Carlo standard errors into algorithmic
%   uncertainty intervals and its spatial acquisition model.
%
%   The uncertainty intervals are algorithmic quantities, not confidence
%   intervals. The empirical spatial parameter is not a certified Lipschitz
%   constant. The lower and upper bands are acquisition envelopes, not
%   certified objective bounds.
%
%   All evaluations remain EvaluationOracle-mediated inside the solver, and
%   UALBS uses fixed full Monte Carlo batches. Returned estimates are
%   optimisation-time search information. No post-optimisation validation is
%   performed.
%
%   noisyQuadratic is used here for integration and reproducibility. This
%   workflow does not establish that uncertainty awareness improves
%   optimisation performance. No convergence, global-optimality,
%   optimum-recovery, or superiority claim is made.
%
%   Name-value options and defaults:
%       GlobalSeed                    12345
%       ConfidenceLevel               0.95
%       NumCandidates                 10
%       NumInitialCandidates          4
%       NumReplicationsPerCandidate   5
%       MaxOptimisationReplications   []
%       CandidateSeed                 5489
%       CandidatePoolSize             20
%       LocalCandidateProbability     0.85
%       InitialBandFraction           0.25
%       FinalBandFraction             0.05
%       EliteFraction                 0.25
%       ExplorationWeight             0.50
%       ExplorationDecay              0.98
%       LipschitzInflation            1.25
%       MinimumLipschitz              1e-12
%       UncertaintyMultiplier         1

options = localParseOptions(varargin{:});
options.MaxOptimisationReplications = ...
    localDerivedOptimisationBudget(options);

problem = makeNoisyQuadraticProblem( ...
    'GlobalSeed', options.GlobalSeed, ...
    'ConfidenceLevel', options.ConfidenceLevel);

solver = sbso.algorithms.UncertaintyAwareLipschitzBandSearch( ...
    'NumCandidates', options.NumCandidates, ...
    'NumInitialCandidates', options.NumInitialCandidates, ...
    'NumReplicationsPerCandidate', ...
        options.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', ...
        options.MaxOptimisationReplications, ...
    'CandidateSeed', options.CandidateSeed, ...
    'CandidatePoolSize', options.CandidatePoolSize, ...
    'LocalCandidateProbability', ...
        options.LocalCandidateProbability, ...
    'InitialBandFraction', options.InitialBandFraction, ...
    'FinalBandFraction', options.FinalBandFraction, ...
    'EliteFraction', options.EliteFraction, ...
    'ExplorationWeight', options.ExplorationWeight, ...
    'ExplorationDecay', options.ExplorationDecay, ...
    'LipschitzInflation', options.LipschitzInflation, ...
    'MinimumLipschitz', options.MinimumLipschitz, ...
    'UncertaintyMultiplier', options.UncertaintyMultiplier, ...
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
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidNameValuePairs'], ...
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
            options.NumReplicationsPerCandidate = ...
                localBatchSize(value);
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
            options.LipschitzInflation = localAtLeastOneScalar( ...
                value, 'LipschitzInflation');
        case 'minimumlipschitz'
            options.MinimumLipschitz = localPositiveScalar( ...
                value, 'MinimumLipschitz');
        case 'uncertaintymultiplier'
            options.UncertaintyMultiplier = localNonnegativeScalar( ...
                value, 'UncertaintyMultiplier');
        otherwise
            error( ...
                ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
                 'UnknownOption'], ...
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
options.UncertaintyMultiplier = 1;
end

function options = localValidateOptionRelationships(options)
if options.NumInitialCandidates > options.NumCandidates
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidInitialCount'], ...
        'NumInitialCandidates must be less than or equal to NumCandidates.');
end

if options.FinalBandFraction > options.InitialBandFraction
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidBandFractions'], ...
        'FinalBandFraction must be less than or equal to InitialBandFraction.');
end
end

function value = localDerivedOptimisationBudget(options)
if isempty(options.MaxOptimisationReplications)
    value = options.NumCandidates * ...
        options.NumReplicationsPerCandidate;
else
    value = options.MaxOptimisationReplications;
end
end

function name = localOptionName(value)
if isstring(value)
    if ~isscalar(value)
        error( ...
            ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
             'InvalidOptionName'], ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidOptionName'], ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localSeed(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && value <= 2^32 - 1 && ...
        floor(value) == value)
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidSeed'], ...
        '%s must be an integer scalar between 0 and 2^32 - 1.', name);
end
value = double(value);
end

function value = localConfidenceLevel(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value > 0 && value < 1)
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidConfidenceLevel'], ...
        'ConfidenceLevel must be a finite scalar strictly between 0 and 1.');
end
value = double(value);
end

function value = localPositiveInteger(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 1 && floor(value) == value)
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidPositiveInteger'], ...
        '%s must be a positive integer scalar.', name);
end
value = double(value);
end

function value = localNonnegativeInteger(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && floor(value) == value)
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidNonnegativeInteger'], ...
        '%s must be a finite nonnegative integer scalar.', name);
end
value = double(value);
end

function value = localBatchSize(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 2 && floor(value) == value)
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidNumReplicationsPerCandidate'], ...
        'NumReplicationsPerCandidate must be an integer at least 2.');
end
value = double(value);
end

function value = localOptionalOptimisationBudget(value, name)
if isempty(value)
    value = [];
    return;
end

if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && floor(value) == value)
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidBudget'], ...
        '%s must be empty or a finite nonnegative integer scalar.', name);
end
value = double(value);
end

function value = localClosedUnitInterval(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && value <= 1)
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidFraction'], ...
        '%s must be a finite scalar in [0, 1].', name);
end
value = double(value);
end

function value = localStrictPositiveUnitInterval(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value > 0 && value <= 1)
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidFraction'], ...
        '%s must be a finite scalar in (0, 1].', name);
end
value = double(value);
end

function value = localNonnegativeScalar(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0)
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidNonnegativeScalar'], ...
        '%s must be a finite nonnegative scalar.', name);
end
value = double(value);
end

function value = localPositiveScalar(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value > 0)
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidPositiveScalar'], ...
        '%s must be a finite positive scalar.', name);
end
value = double(value);
end

function value = localAtLeastOneScalar(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 1)
    error( ...
        ['SBSO:runNoisyQuadraticUncertaintyAwareLipschitzBandSearch:' ...
         'InvalidAtLeastOneScalar'], ...
        '%s must be a finite scalar greater than or equal to 1.', name);
end
value = double(value);
end
