function outputs = run_noisy_quadratic_archive_band_search_validation(varargin)
%RUN_NOISY_QUADRATIC_ARCHIVE_BAND_SEARCH_VALIDATION Validate ArchiveBandSearch.
%   ArchiveBandSearch optimisation occurs first and is used as the
%   archive-guided heuristic baseline. Validation is a separate
%   post-optimisation re-evaluation; optimisation-time estimates are search
%   information and are not validation-time estimates.
%
%   CandidateSource may be "incumbent" or "archive-top-k". In incumbent
%   mode, exactly one provisional incumbent is validated. In archive-top-k
%   mode, optimisation-time archive information screens the shortlist, while
%   validation-time estimates determine the reported candidate within the
%   validated shortlist according to ValidationProtocol. The reported
%   estimate is selection-affected, and its half-width does not adjust for
%   selection across the shortlist.
%
%   Validation does not modify or continue ArchiveBandSearch. No RandomSearch
%   comparison is performed. This workflow makes no convergence,
%   global-optimality, or superiority claim. Separate validation evaluation
%   does not remove all selection effects associated with optimisation-time
%   shortlist screening.

options = localParseOptions(varargin{:});

optimisation = run_noisy_quadratic_archive_band_search( ...
    'GlobalSeed', options.OptimisationGlobalSeed, ...
    'ConfidenceLevel', options.ConfidenceLevel, ...
    'NumCandidates', options.NumCandidates, ...
    'NumInitialCandidates', options.NumInitialCandidates, ...
    'NumReplicationsPerCandidate', ...
        options.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', ...
        options.MaxOptimisationReplications, ...
    'CandidateSeed', options.CandidateSeed, ...
    'CandidatePoolSize', options.CandidatePoolSize, ...
    'LocalCandidateProbability', options.LocalCandidateProbability, ...
    'InitialBandFraction', options.InitialBandFraction, ...
    'FinalBandFraction', options.FinalBandFraction, ...
    'EliteFraction', options.EliteFraction, ...
    'ExplorationWeight', options.ExplorationWeight, ...
    'ExplorationDecay', options.ExplorationDecay, ...
    'LipschitzInflation', options.LipschitzInflation, ...
    'MinimumLipschitz', options.MinimumLipschitz);

if optimisation.solverResult.hasValidationResult()
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:UnexpectedValidationResult', ...
        'The optimisation SolverResult already has a validation result.');
end

localRequireAvailableShortlist(options, optimisation.solverResult);

maxValidationReplications = localMaxValidationReplications(options);

validationMetadata = localValidationProblemMetadata(options);
validationProblem = makeNoisyQuadraticProblem( ...
    'GlobalSeed', options.ValidationGlobalSeed, ...
    'ConfidenceLevel', options.ConfidenceLevel, ...
    'Metadata', validationMetadata);

protocolMetadata = localValidationProtocolMetadata( ...
    options, ...
    maxValidationReplications);

validationProtocol = sbso.validation.ValidationProtocol( ...
    'Name', 'noisyQuadraticArchiveBandSearchValidation', ...
    'ProtocolId', 'noisyQuadraticArchiveBandSearchValidation_v1', ...
    'NumValidationReplications', options.NumValidationReplications, ...
    'MaxValidationReplications', maxValidationReplications, ...
    'ShortlistSize', options.ShortlistSize, ...
    'CandidateSource', options.CandidateSource, ...
    'SelectionRule', 'min-objective', ...
    'AllowDiagnosticFallback', false, ...
    'Metadata', protocolMetadata);

validationResult = validationProtocol.validate( ...
    validationProblem, ...
    optimisation.solverResult);

validatedSolverResult = ...
    optimisation.solverResult.withValidationResult(validationResult);

if optimisation.solverResult.hasValidationResult()
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:OriginalResultMutated', ...
        'The original optimisation SolverResult was mutated during validation.');
end

outputs = struct();
outputs.optimisation = optimisation;
outputs.validationProblem = validationProblem;
outputs.validationProtocol = validationProtocol;
outputs.validationResult = validationResult;
outputs.validatedSolverResult = validatedSolverResult;
outputs.validationProtocolTable = validationProtocol.toTable();
outputs.validationSummaryTable = validationResult.toTable();
outputs.validationCandidateTable = validationResult.candidateTable();
outputs.validatedSolverResultTable = validatedSolverResult.toTable();
end

function options = localParseOptions(varargin)
options = localDefaultOptions();

if mod(numel(varargin), 2) ~= 0
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidNameValuePairs', ...
        'Arguments must be provided as name-value pairs.');
end

for k = 1:2:numel(varargin)
    rawName = varargin{k};
    value = varargin{k + 1};
    name = localOptionName(rawName);

    switch name
        case 'optimisationglobalseed'
            options.OptimisationGlobalSeed = ...
                localSeed(value, 'OptimisationGlobalSeed');
        case 'validationglobalseed'
            options.ValidationGlobalSeed = ...
                localSeed(value, 'ValidationGlobalSeed');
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
        case 'candidatesource'
            options.CandidateSource = localCandidateSource(value);
        case 'shortlistsize'
            options.ShortlistSize = localPositiveInteger( ...
                value, 'ShortlistSize');
        case 'numvalidationreplications'
            options.NumValidationReplications = localPositiveInteger( ...
                value, 'NumValidationReplications');
        case 'maxvalidationreplications'
            options.MaxValidationReplications = ...
                localOptionalValidationBudget( ...
                value, 'MaxValidationReplications');
        otherwise
            error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:UnknownOption', ...
                'Unknown option: %s.', rawName);
    end
end

options = localValidateOptionRelationships(options);
end

function options = localDefaultOptions()
options = struct();
options.OptimisationGlobalSeed = 12345;
options.ValidationGlobalSeed = 67890;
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
options.CandidateSource = "incumbent";
options.ShortlistSize = 3;
options.NumValidationReplications = 100;
options.MaxValidationReplications = [];
end

function options = localValidateOptionRelationships(options)
if options.NumInitialCandidates > options.NumCandidates
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidInitialCount', ...
        'NumInitialCandidates must be less than or equal to NumCandidates.');
end

if options.FinalBandFraction > options.InitialBandFraction
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidBandFractions', ...
        'FinalBandFraction must be less than or equal to InitialBandFraction.');
end
end

function localRequireAvailableShortlist(options, solverResult)
if string(options.CandidateSource) ~= "archive-top-k"
    return;
end

archiveTable = solverResult.archiveTable();

if height(archiveTable) < options.ShortlistSize
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InsufficientArchiveCandidates', ...
        ['The optimisation archive contains %d candidates, but ', ...
         'ShortlistSize is %d.'], ...
        height(archiveTable), ...
        options.ShortlistSize);
end
end

function value = localMaxValidationReplications(options)
if ~isempty(options.MaxValidationReplications)
    value = options.MaxValidationReplications;
    return;
end

switch string(options.CandidateSource)
    case "incumbent"
        value = options.NumValidationReplications;
    case "archive-top-k"
        value = options.ShortlistSize * options.NumValidationReplications;
    otherwise
        error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidCandidateSource', ...
            'Unsupported CandidateSource: %s.', options.CandidateSource);
end
end

function metadata = localValidationProblemMetadata(options)
metadata = struct();
metadata.exampleName = 'noisyQuadratic';
metadata.workflow = 'archiveBandSearchPostOptimisationValidation';
metadata.phase = 'validation';
metadata.optimisationGlobalSeed = options.OptimisationGlobalSeed;
metadata.validationGlobalSeed = options.ValidationGlobalSeed;
metadata.rngConfiguration = ...
    'separate validation Problem constructed with ValidationGlobalSeed';
end

function metadata = localValidationProtocolMetadata( ...
        options, maxValidationReplications)
metadata = struct();
metadata.exampleName = 'noisyQuadratic';
metadata.workflow = 'archiveBandSearchPostOptimisationValidation';
metadata.optimisationRunner = 'run_noisy_quadratic_archive_band_search';
metadata.optimisationGlobalSeed = options.OptimisationGlobalSeed;
metadata.validationGlobalSeed = options.ValidationGlobalSeed;
metadata.candidateSource = char(options.CandidateSource);
metadata.shortlistSize = options.ShortlistSize;
metadata.numValidationReplications = options.NumValidationReplications;
metadata.maxValidationReplications = maxValidationReplications;
metadata.selectionRule = 'min-objective';
metadata.allowDiagnosticFallback = false;
end

function name = localOptionName(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidOptionName', ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidOptionName', ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localCandidateSource(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidCandidateSource', ...
            'CandidateSource must be a scalar string or character vector.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidCandidateSource', ...
        'CandidateSource must be a scalar string or character vector.');
end

value = lower(string(strtrim(value)));
validValues = ["incumbent", "archive-top-k"];

if ~any(value == validValues)
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidCandidateSource', ...
        'CandidateSource must be "incumbent" or "archive-top-k".');
end
end

function value = localSeed(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 0 && value <= 2^32 - 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidSeed', ...
        '%s must be an integer scalar between 0 and 2^32 - 1.', name);
end

value = double(value);
end

function value = localConfidenceLevel(value)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value > 0 && value < 1)
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidConfidenceLevel', ...
        'ConfidenceLevel must be strictly between 0 and 1.');
end

value = double(value);
end

function value = localPositiveInteger(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidPositiveInteger', ...
        '%s must be a positive integer scalar.', name);
end

value = double(value);
end

function value = localNonnegativeInteger(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 0 && floor(value) == value)
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidNonnegativeInteger', ...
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
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidBudget', ...
        '%s must be empty or a finite nonnegative integer scalar.', name);
end

value = double(value);
end

function value = localOptionalValidationBudget(value, name)
if isempty(value)
    value = [];
    return;
end

if ~(isnumeric(value) && isscalar(value) && value >= 0 && ...
        (isinf(value) || (isfinite(value) && floor(value) == value)))
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidValidationBudget', ...
        '%s must be empty, a nonnegative integer scalar, or Inf.', name);
end

value = double(value);
end

function value = localClosedUnitInterval(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 0 && value <= 1)
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidFraction', ...
        '%s must be a finite scalar in [0, 1].', name);
end

value = double(value);
end

function value = localStrictPositiveUnitInterval(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value > 0 && value <= 1)
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidFraction', ...
        '%s must be a finite scalar in (0, 1].', name);
end

value = double(value);
end

function value = localNonnegativeScalar(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && value >= 0)
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidNonnegativeScalar', ...
        '%s must be a finite nonnegative scalar.', name);
end

value = double(value);
end

function value = localPositiveScalar(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && value > 0)
    error('SBSO:runNoisyQuadraticArchiveBandSearchValidation:InvalidPositiveScalar', ...
        '%s must be a finite positive scalar.', name);
end

value = double(value);
end
