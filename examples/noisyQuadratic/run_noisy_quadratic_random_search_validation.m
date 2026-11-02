function outputs = run_noisy_quadratic_random_search_validation(varargin)
%RUN_NOISY_QUADRATIC_RANDOM_SEARCH_VALIDATION Validate the RandomSearch workflow.
%   This workflow runs RandomSearch optimisation first, then performs a
%   separate post-optimisation validation re-evaluation. Optimisation-time
%   estimates are search outputs and are not validation estimates.
%
%   Validation results are reporting quantities for the selected validation
%   candidates. They are not a convergence certificate, global-optimality
%   guarantee, or exact statistical guarantee.
%
%   CandidateSource may be "incumbent" or "archive-top-k". In incumbent
%   mode, exactly one provisional incumbent is validated. In archive-top-k
%   mode, optimisation-time archive ranking screens the shortlist, while
%   validation-time estimates determine the selected validated candidate
%   within that shortlist. The reported estimate is selection-affected, and
%   its half-width does not adjust for selection across the shortlist.

options = localParseOptions(varargin{:});

optimisation = run_noisy_quadratic_random_search( ...
    'GlobalSeed', options.OptimisationGlobalSeed, ...
    'ConfidenceLevel', options.ConfidenceLevel, ...
    'NumCandidates', options.NumCandidates, ...
    'NumReplicationsPerCandidate', ...
        options.NumReplicationsPerCandidate, ...
    'CandidateSeed', options.CandidateSeed, ...
    'Verbose', options.Verbose);

if optimisation.solverResult.hasValidationResult()
    error('SBSO:runNoisyQuadraticRandomSearchValidation:UnexpectedValidationResult', ...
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
    'Name', 'noisyQuadraticRandomSearchValidation', ...
    'ProtocolId', 'noisyQuadraticRandomSearchValidation_v1', ...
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
    error('SBSO:runNoisyQuadraticRandomSearchValidation:OriginalResultMutated', ...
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
    error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidNameValuePairs', ...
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
        case 'numreplicationspercandidate'
            options.NumReplicationsPerCandidate = ...
                localPositiveInteger(value, 'NumReplicationsPerCandidate');
        case 'candidateseed'
            options.CandidateSeed = localSeed(value, 'CandidateSeed');
        case 'verbose'
            options.Verbose = localLogicalScalar(value, 'Verbose');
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
            error('SBSO:runNoisyQuadraticRandomSearchValidation:UnknownOption', ...
                'Unknown option: %s.', rawName);
    end
end
end

function options = localDefaultOptions()
options = struct();
options.OptimisationGlobalSeed = 12345;
options.ValidationGlobalSeed = 67890;
options.ConfidenceLevel = 0.95;
options.NumCandidates = 10;
options.NumReplicationsPerCandidate = 5;
options.CandidateSeed = 5489;
options.Verbose = false;
options.CandidateSource = "incumbent";
options.ShortlistSize = 3;
options.NumValidationReplications = 100;
options.MaxValidationReplications = [];
end

function localRequireAvailableShortlist(options, solverResult)
if string(options.CandidateSource) ~= "archive-top-k"
    return;
end

archiveTable = solverResult.archiveTable();

if height(archiveTable) < options.ShortlistSize
    error('SBSO:runNoisyQuadraticRandomSearchValidation:InsufficientArchiveCandidates', ...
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
        error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidCandidateSource', ...
            'Unsupported CandidateSource: %s.', options.CandidateSource);
end
end

function metadata = localValidationProblemMetadata(options)
metadata = struct();
metadata.exampleName = 'noisyQuadratic';
metadata.workflow = 'randomSearchPostOptimisationValidation';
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
metadata.workflow = 'randomSearchPostOptimisationValidation';
metadata.optimisationRunner = 'run_noisy_quadratic_random_search';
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
        error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidOptionName', ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidOptionName', ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localCandidateSource(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidCandidateSource', ...
            'CandidateSource must be a scalar string or character vector.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidCandidateSource', ...
        'CandidateSource must be a scalar string or character vector.');
end

value = lower(string(strtrim(value)));
validValues = ["incumbent", "archive-top-k"];

if ~any(value == validValues)
    error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidCandidateSource', ...
        'CandidateSource must be "incumbent" or "archive-top-k".');
end
end

function value = localPositiveInteger(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidPositiveInteger', ...
        '%s must be a positive integer scalar.', name);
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
    error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidValidationBudget', ...
        '%s must be empty, a nonnegative integer scalar, or Inf.', name);
end

value = double(value);
end

function value = localSeed(value, name)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value >= 0 && value <= 2^32 - 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidSeed', ...
        '%s must be an integer scalar between 0 and 2^32 - 1.', name);
end

value = double(value);
end

function value = localConfidenceLevel(value)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
        value > 0 && value < 1)
    error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidConfidenceLevel', ...
        'ConfidenceLevel must be strictly between 0 and 1.');
end

value = double(value);
end

function value = localLogicalScalar(value, name)
if ~(islogical(value) && isscalar(value))
    error('SBSO:runNoisyQuadraticRandomSearchValidation:InvalidLogical', ...
        '%s must be a logical scalar.', name);
end
end
