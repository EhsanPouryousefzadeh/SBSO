function outputs = run_noisy_quadratic_gaussian_process_bo_validation(varargin)
%RUN_NOISY_QUADRATIC_GAUSSIAN_PROCESS_BO_VALIDATION Validate the GPBO incumbent.
%   GaussianProcessBO optimisation is completed first through
%   run_noisy_quadratic_gaussian_process_bo. The backend-selected visited
%   incumbent is then frozen as the single provisional recommendation.
%
%   Validation uses a separately constructed noisyQuadratic Problem with a
%   separately configured ValidationGlobalSeed. It occurs only after the
%   search has completed and cannot affect bayesopt, the Gaussian-process
%   model, acquisition decisions, visited candidates, archive, budget,
%   trace, or provisional recommendation.
%
%   The original optimisation SolverResult remains without validation. A
%   copied SolverResult receives the ValidationResult for reporting.
%   Optimisation-time incumbent estimates remain search information and are
%   not replaced by validation estimates; validation estimates reside only
%   in ValidationResult.
%
%   Statistical observation-model assumptions internal to the optional
%   MathWorks bayesopt comparator are backend-specific limitations, not
%   assumptions of SBSO generally. This workflow makes no optimum-recovery,
%   superiority, convergence, exact-posterior, or exact statistical
%   guarantee claim.

options = localParseOptions(varargin{:});

optimisation = run_noisy_quadratic_gaussian_process_bo( ...
    'GlobalSeed', options.OptimisationGlobalSeed, ...
    'ConfidenceLevel', options.ConfidenceLevel, ...
    'NumReplicationsPerCandidate', ...
        options.NumReplicationsPerCandidate, ...
    'MaxOptimisationReplications', ...
        options.MaxOptimisationReplications, ...
    'SearchSeed', options.SearchSeed, ...
    'Verbose', options.Verbose);

optimisationResult = optimisation.solverResult;

if optimisationResult.hasValidationResult()
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:UnexpectedValidationResult', ...
        'The optimisation SolverResult already has a validation result.');
end

if ~optimisationResult.hasIncumbent()
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:MissingIncumbent', ...
        'The optimisation SolverResult has no provisional incumbent.');
end

if isempty(optimisationResult.IncumbentRecord) || ...
        ~isa(optimisationResult.IncumbentRecord, ...
            'sbso.archive.ArchiveRecord') || ...
        ~optimisationResult.Archive.contains(optimisationResult.IncumbentX)
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:IncumbentNotArchiveBacked', ...
        'The provisional incumbent must be backed by the optimisation archive.');
end

maxValidationReplications = localMaxValidationReplications(options);

validationProblem = makeNoisyQuadraticProblem( ...
    'GlobalSeed', options.ValidationGlobalSeed, ...
    'ConfidenceLevel', options.ConfidenceLevel, ...
    'Metadata', localValidationProblemMetadata(options));

validationProtocol = sbso.validation.ValidationProtocol( ...
    'Name', 'noisyQuadraticGaussianProcessBOValidation', ...
    'ProtocolId', 'noisyQuadraticGaussianProcessBOValidation_v1', ...
    'NumValidationReplications', options.NumValidationReplications, ...
    'MaxValidationReplications', maxValidationReplications, ...
    'ShortlistSize', 1, ...
    'CandidateSource', 'incumbent', ...
    'SelectionRule', 'min-objective', ...
    'AllowDiagnosticFallback', false, ...
    'Metadata', localValidationProtocolMetadata( ...
        options, maxValidationReplications));

validationResult = validationProtocol.validate( ...
    validationProblem, optimisationResult);

validatedSolverResult = ...
    optimisationResult.withValidationResult(validationResult);

if optimisationResult.hasValidationResult()
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:OriginalResultMutated', ...
        'The original optimisation SolverResult was mutated during validation.');
end

if ~validatedSolverResult.hasValidationResult()
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:ValidationAttachmentFailed', ...
        'The copied SolverResult does not contain the validation result.');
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
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:InvalidNameValuePairs', ...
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
        case 'numvalidationreplications'
            options.NumValidationReplications = localPositiveInteger( ...
                value, 'NumValidationReplications');
        case 'maxvalidationreplications'
            options.MaxValidationReplications = ...
                localOptionalValidationBudget( ...
                value, 'MaxValidationReplications');
        otherwise
            error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:UnknownOption', ...
                'Unknown option: %s.', rawName);
    end
end
end

function options = localDefaultOptions()
options = struct();
options.OptimisationGlobalSeed = 12345;
options.ValidationGlobalSeed = 67890;
options.ConfidenceLevel = 0.95;
options.NumReplicationsPerCandidate = 5;
options.MaxOptimisationReplications = 50;
options.SearchSeed = 5489;
options.Verbose = false;
options.NumValidationReplications = 100;
options.MaxValidationReplications = [];
end

function value = localMaxValidationReplications(options)
if isempty(options.MaxValidationReplications)
    value = options.NumValidationReplications;
else
    value = options.MaxValidationReplications;
end
end

function metadata = localValidationProblemMetadata(options)
metadata = struct();
metadata.exampleName = 'noisyQuadratic';
metadata.workflow = 'gaussianProcessBOPostOptimisationValidation';
metadata.phase = 'validation';
metadata.optimisationGlobalSeed = options.OptimisationGlobalSeed;
metadata.validationGlobalSeed = options.ValidationGlobalSeed;
metadata.optimisationRunner = ...
    'run_noisy_quadratic_gaussian_process_bo';
metadata.recommendationRule = ...
    'min-visited-upper-confidence-interval among bayesopt-visited points';
metadata.rngConfiguration = ...
    'separate validation Problem constructed with ValidationGlobalSeed';
end

function metadata = localValidationProtocolMetadata( ...
        options, maxValidationReplications)
metadata = struct();
metadata.exampleName = 'noisyQuadratic';
metadata.workflow = 'gaussianProcessBOPostOptimisationValidation';
metadata.optimisationRunner = ...
    'run_noisy_quadratic_gaussian_process_bo';
metadata.optimisationGlobalSeed = options.OptimisationGlobalSeed;
metadata.validationGlobalSeed = options.ValidationGlobalSeed;
metadata.candidateSource = 'incumbent';
metadata.shortlistSize = 1;
metadata.numValidationReplications = ...
    options.NumValidationReplications;
metadata.maxValidationReplications = maxValidationReplications;
metadata.selectionRule = 'min-objective';
metadata.allowDiagnosticFallback = false;
metadata.recommendationRule = ...
    'min-visited-upper-confidence-interval among bayesopt-visited points';
end

function name = localOptionName(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:InvalidOptionName', ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:InvalidOptionName', ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localSeed(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && value <= 2^32 - 1 && ...
        floor(value) == value)
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:InvalidSeed', ...
        '%s must be an integer scalar between 0 and 2^32 - 1.', name);
end

value = double(value);
end

function value = localConfidenceLevel(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value > 0 && value < 1)
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:InvalidConfidenceLevel', ...
        'ConfidenceLevel must be a finite scalar strictly between 0 and 1.');
end

value = double(value);
end

function value = localPositiveInteger(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:InvalidPositiveInteger', ...
        '%s must be a positive integer scalar.', name);
end

value = double(value);
end

function value = localNonnegativeInteger(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && floor(value) == value)
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:InvalidNonnegativeInteger', ...
        '%s must be a finite nonnegative integer scalar.', name);
end

value = double(value);
end

function value = localOptionalValidationBudget(value, name)
if isempty(value)
    value = [];
    return;
end

if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        value >= 0 && ...
        (isinf(value) || (isfinite(value) && floor(value) == value)))
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:InvalidValidationBudget', ...
        '%s must be empty, a nonnegative integer scalar, or Inf.', name);
end

value = double(value);
end

function value = localLogicalScalar(value, name)
validLogical = islogical(value) && isscalar(value);
validNumeric = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && ismember(value, [0 1]);

if ~(validLogical || validNumeric)
    error('SBSO:runNoisyQuadraticGaussianProcessBOValidation:InvalidLogical', ...
        '%s must be a scalar logical or numeric 0/1 value.', name);
end

value = logical(value);
end
