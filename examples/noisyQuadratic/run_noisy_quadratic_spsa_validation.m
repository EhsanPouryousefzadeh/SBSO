function outputs = run_noisy_quadratic_spsa_validation(varargin)
%RUN_NOISY_QUADRATIC_SPSA_VALIDATION Validate the final SPSA iterate.
%   SPSA optimisation is completed first through run_noisy_quadratic_spsa.
%   The final SPSA iterate is the frozen provisional recommendation, and it
%   has not been evaluated directly at optimisation time. Validation
%   therefore provides a separate validation-time Monte Carlo estimate for
%   that final iterate.
%
%   Validation uses a separately constructed noisyQuadratic Problem with a
%   separately configured ValidationGlobalSeed. Validation is reporting-only
%   and does not continue or modify the SPSA search. The original optimisation
%   SolverResult remains without validation, while a copied SolverResult
%   receives the ValidationResult for reporting.
%
%   The optimisation-time incumbent objective estimate and half-width remain
%   NaN even after validation is attached to the copied SolverResult.
%   Validation estimates reside in ValidationResult and are not substituted
%   into optimisation-time fields.
%
%   SPSA archive perturbation points are not screened or ranked for validation
%   in this first workflow. No archive-top-k mode is provided. The workflow
%   makes no convergence, global-optimality, optimum-recovery, superiority,
%   exact-unbiasedness, or exact statistical-guarantee claim.

options = localParseOptions(varargin{:});

optimisation = run_noisy_quadratic_spsa( ...
    'GlobalSeed', options.OptimisationGlobalSeed, ...
    'ConfidenceLevel', options.ConfidenceLevel, ...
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

if optimisation.solverResult.hasValidationResult()
    error('SBSO:runNoisyQuadraticSPSAValidation:UnexpectedValidationResult', ...
        'The optimisation SolverResult already has a validation result.');
end

if ~optimisation.solverResult.hasIncumbent()
    error('SBSO:runNoisyQuadraticSPSAValidation:NoProvisionalIncumbent', ...
        'The optimisation SolverResult has no provisional incumbent to validate.');
end

maxValidationReplications = localMaxValidationReplications(options);

validationMetadata = localValidationProblemMetadata(options);
validationProblem = makeNoisyQuadraticProblem( ...
    'GlobalSeed', options.ValidationGlobalSeed, ...
    'ConfidenceLevel', options.ConfidenceLevel, ...
    'Metadata', validationMetadata);

protocolMetadata = localValidationProtocolMetadata( ...
    options, maxValidationReplications);

validationProtocol = sbso.validation.ValidationProtocol( ...
    'Name', 'noisyQuadraticSPSAValidation', ...
    'ProtocolId', 'noisyQuadraticSPSAValidation_v1', ...
    'NumValidationReplications', options.NumValidationReplications, ...
    'MaxValidationReplications', maxValidationReplications, ...
    'ShortlistSize', 1, ...
    'CandidateSource', 'incumbent', ...
    'SelectionRule', 'min-objective', ...
    'AllowDiagnosticFallback', false, ...
    'Metadata', protocolMetadata);

validationResult = validationProtocol.validate( ...
    validationProblem, ...
    optimisation.solverResult);

validatedSolverResult = ...
    optimisation.solverResult.withValidationResult(validationResult);

if optimisation.solverResult.hasValidationResult()
    error('SBSO:runNoisyQuadraticSPSAValidation:OriginalResultMutated', ...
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
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidNameValuePairs', ...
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
        case 'numvalidationreplications'
            options.NumValidationReplications = localPositiveInteger( ...
                value, 'NumValidationReplications');
        case 'maxvalidationreplications'
            options.MaxValidationReplications = ...
                localOptionalValidationBudget( ...
                value, 'MaxValidationReplications');
        otherwise
            error('SBSO:runNoisyQuadraticSPSAValidation:UnknownOption', ...
                'Unknown option: %s.', rawName);
    end
end

if options.GainExponent - options.PerturbationExponent <= 0.5
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidGainRelationship', ...
        ['GainExponent - PerturbationExponent must be strictly ', ...
         'greater than 0.5.']);
end
end

function options = localDefaultOptions()
options = struct();
options.OptimisationGlobalSeed = 12345;
options.ValidationGlobalSeed = 67890;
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
metadata.workflow = 'spsaPostOptimisationValidation';
metadata.phase = 'validation';
metadata.optimisationGlobalSeed = options.OptimisationGlobalSeed;
metadata.validationGlobalSeed = options.ValidationGlobalSeed;
metadata.optimisationRunner = 'run_noisy_quadratic_spsa';
metadata.recommendationRule = 'final-iterate';
metadata.rngConfiguration = ...
    'separate validation Problem constructed with ValidationGlobalSeed';
end

function metadata = localValidationProtocolMetadata( ...
        options, maxValidationReplications)

metadata = struct();
metadata.exampleName = 'noisyQuadratic';
metadata.workflow = 'spsaPostOptimisationValidation';
metadata.optimisationRunner = 'run_noisy_quadratic_spsa';
metadata.optimisationGlobalSeed = options.OptimisationGlobalSeed;
metadata.validationGlobalSeed = options.ValidationGlobalSeed;
metadata.candidateSource = 'incumbent';
metadata.shortlistSize = 1;
metadata.numValidationReplications = options.NumValidationReplications;
metadata.maxValidationReplications = maxValidationReplications;
metadata.selectionRule = 'min-objective';
metadata.allowDiagnosticFallback = false;
metadata.recommendationRule = 'final-iterate';
end

function name = localOptionName(value)
if isstring(value)
    if ~isscalar(value)
        error('SBSO:runNoisyQuadraticSPSAValidation:InvalidOptionName', ...
            'Option names must be scalar strings or character vectors.');
    end
    value = char(value);
end

if ~(ischar(value) && ~isempty(strtrim(value)))
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidOptionName', ...
        'Option names must be scalar strings or character vectors.');
end

name = lower(strrep(strrep(strtrim(value), '_', ''), '-', ''));
end

function value = localSeed(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && value <= 2^32 - 1 && ...
        floor(value) == value)
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidSeed', ...
        '%s must be an integer scalar between 0 and 2^32 - 1.', name);
end

value = double(value);
end

function value = localConfidenceLevel(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value > 0 && value < 1)
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidConfidenceLevel', ...
        'ConfidenceLevel must be a finite scalar strictly between 0 and 1.');
end

value = double(value);
end

function value = localInitialPoint(value)
if ~(isnumeric(value) && isreal(value) && isvector(value) && ...
        ~isempty(value) && all(isfinite(value(:))))
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidInitialPoint', ...
        'InitialPoint must be a nonempty finite numeric vector.');
end

value = double(value(:).');
end

function value = localPositiveScalar(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value > 0)
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidPositiveScalar', ...
        '%s must be a finite positive scalar.', name);
end

value = double(value);
end

function value = localNonnegativeScalar(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0)
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidNonnegativeScalar', ...
        '%s must be a finite nonnegative scalar.', name);
end

value = double(value);
end

function value = localGainExponent(value)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value > 0 && value <= 1)
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidGainExponent', ...
        'GainExponent must be a finite scalar in (0, 1].');
end

value = double(value);
end

function value = localPositiveInteger(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 1 && floor(value) == value)
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidPositiveInteger', ...
        '%s must be a positive integer scalar.', name);
end

value = double(value);
end

function value = localNonnegativeInteger(value, name)
if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
        isfinite(value) && value >= 0 && floor(value) == value)
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidNonnegativeInteger', ...
        '%s must be a finite nonnegative integer scalar.', name);
end

value = double(value);
end

function value = localOptionalValidationBudget(value, name)
if isempty(value)
    value = [];
    return;
end

if ~(isnumeric(value) && isreal(value) && isscalar(value) && value >= 0 && ...
        (isinf(value) || (isfinite(value) && floor(value) == value)))
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidValidationBudget', ...
        '%s must be empty, a nonnegative integer scalar, or Inf.', name);
end

value = double(value);
end

function value = localLogicalScalar(value, name)
validLogical = islogical(value) && isscalar(value);
validNumeric = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && ismember(value, [0 1]);

if ~(validLogical || validNumeric)
    error('SBSO:runNoisyQuadraticSPSAValidation:InvalidLogical', ...
        '%s must be a scalar logical or numeric 0/1 value.', name);
end

value = logical(value);
end
