classdef EstimationResult
    %ESTIMATIONRESULT Result object for Monte Carlo estimation.
    %
    %   EstimationResult stores the statistical summaries produced by an
    %   estimator from replication-level observations. It is a value object:
    %   it does not run simulations, update archives, interpret feasibility,
    %   or perform optimisation.
    %
    %   The result object is designed for sample-mean estimation but can also
    %   represent outputs from other estimators.
    %
    %   Core fields:
    %
    %       Estimate              sample estimate, usually a row vector
    %       Variance              sample variance summary
    %       StandardError         standard error of the estimate
    %       HalfWidth             confidence half-width summary
    %       NumReplications       number of replications used
    %       ConfidenceLevel       nominal confidence level
    %       DegreesFreedom        degrees of freedom used for uncertainty
    %       SufficientStatistics  sufficient statistics for pooling/export
    %       EstimatorMetadata     estimator configuration and provenance
    %
    %   Example:
    %
    %       result = sbso.estimation.EstimationResult( ...
    %           'Estimate', 10.2, ...
    %           'Variance', 4.0, ...
    %           'StandardError', 0.5, ...
    %           'HalfWidth', 1.1, ...
    %           'NumReplications', 16, ...
    %           'ConfidenceLevel', 0.95);

    properties (SetAccess = private)
        Estimate
        Variance
        StandardError
        HalfWidth
        NumReplications
        ConfidenceLevel
        DegreesFreedom
        SufficientStatistics
        EstimatorMetadata
    end

    methods
        function obj = EstimationResult(varargin)
            %ESTIMATIONRESULT Construct an estimation-result object.
            %
            %   result = sbso.estimation.EstimationResult()
            %
            %   result = sbso.estimation.EstimationResult( ...
            %       'Estimate', estimate, ...
            %       'Variance', variance, ...
            %       'StandardError', standardError, ...
            %       'HalfWidth', halfWidth, ...
            %       'NumReplications', numReplications, ...
            %       'ConfidenceLevel', confidenceLevel, ...
            %       'DegreesFreedom', degreesFreedom, ...
            %       'SufficientStatistics', sufficientStatistics, ...
            %       'EstimatorMetadata', estimatorMetadata)
            %
            %   The zero-argument constructor is allowed to support object
            %   preallocation and simple placeholder construction. When fields
            %   are provided, they are validated.

            estimate = [];
            variance = [];
            standardError = [];
            halfWidth = [];
            numReplications = [];
            confidenceLevel = [];
            degreesFreedom = [];
            sufficientStatistics = struct();
            estimatorMetadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:EstimationResult:InvalidNameValuePairs', ...
                        'Arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch lower(optionName)
                        case 'estimate'
                            estimate = obj.validateEstimate(optionValue);

                        case 'variance'
                            variance = obj.validateSummaryVector( ...
                                optionValue, 'Variance', true);

                        case 'standarderror'
                            standardError = obj.validateSummaryVector( ...
                                optionValue, 'StandardError', true);

                        case 'halfwidth'
                            halfWidth = obj.validateSummaryVector( ...
                                optionValue, 'HalfWidth', true);

                        case 'numreplications'
                            numReplications = obj.validatePositiveInteger( ...
                                optionValue, 'NumReplications');

                        case 'confidencelevel'
                            confidenceLevel = obj.validateConfidenceLevel( ...
                                optionValue);

                        case 'degreesfreedom'
                            degreesFreedom = obj.validateNonnegativeInteger( ...
                                optionValue, 'DegreesFreedom');

                        case 'sufficientstatistics'
                            sufficientStatistics = obj.validateStruct( ...
                                optionValue, 'SufficientStatistics');

                        case 'estimatormetadata'
                            estimatorMetadata = obj.validateStruct( ...
                                optionValue, 'EstimatorMetadata');

                        otherwise
                            error('SBSO:EstimationResult:UnknownOption', ...
                                'Unknown EstimationResult option: %s.', optionName);
                    end
                end
            end

            obj.validateCompatibleSizes( ...
                estimate, variance, standardError, halfWidth);

            obj.Estimate = estimate;
            obj.Variance = variance;
            obj.StandardError = standardError;
            obj.HalfWidth = halfWidth;
            obj.NumReplications = numReplications;
            obj.ConfidenceLevel = confidenceLevel;
            obj.DegreesFreedom = degreesFreedom;
            obj.SufficientStatistics = sufficientStatistics;
            obj.EstimatorMetadata = estimatorMetadata;
        end

        function n = numOutputs(obj)
            %NUMOUTPUTS Return the number of estimated output components.

            if isempty(obj.Estimate)
                n = 0;
            else
                n = numel(obj.Estimate);
            end
        end

        function tf = isScalarOutput(obj)
            %ISSCALAROUTPUT Return true when the estimate has one component.

            tf = obj.numOutputs() == 1;
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert the estimation result to a plain struct.

            s = struct();
            s.estimate = obj.Estimate;
            s.variance = obj.Variance;
            s.standardError = obj.StandardError;
            s.halfWidth = obj.HalfWidth;
            s.numReplications = obj.NumReplications;
            s.confidenceLevel = obj.ConfidenceLevel;
            s.degreesFreedom = obj.DegreesFreedom;
            s.sufficientStatistics = obj.SufficientStatistics;
            s.estimatorMetadata = obj.EstimatorMetadata;
        end
    end

    methods (Access = private)
        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:EstimationResult:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end

                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:EstimationResult:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function estimate = validateEstimate(~, value)
            if ~(isnumeric(value) && isreal(value) && ...
                    ~isempty(value) && isvector(value))
                error('SBSO:EstimationResult:InvalidEstimate', ...
                    'Estimate must be a nonempty real numeric vector.');
            end

            if any(~isfinite(value(:)))
                error('SBSO:EstimationResult:NonFiniteEstimate', ...
                    'Estimate must contain only finite numeric values.');
            end

            estimate = double(value(:).');
        end

        function value = validateSummaryVector(~, value, name, allowNaN)
            if isempty(value)
                return;
            end

            if ~(isnumeric(value) && isreal(value) && isvector(value))
                identifier = ['SBSO:EstimationResult:Invalid' char(name)];
                error(identifier, ...
                    '%s must be empty or a real numeric vector.', name);
            end

            if allowNaN
                invalid = isinf(value(:));
            else
                invalid = ~isfinite(value(:));
            end

            if any(invalid)
                identifier = ['SBSO:EstimationResult:NonFinite' char(name)];
                error(identifier, ...
                    '%s must not contain infinite values.', name);
            end

            value = double(value(:).');
        end

        function value = validatePositiveInteger(~, value, name)
            if isempty(value)
                return;
            end

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 1 && floor(value) == value)

                identifier = ['SBSO:EstimationResult:Invalid' char(name)];
                error(identifier, ...
                    '%s must be empty or a positive integer scalar.', name);
            end

            value = double(value);
        end

        function value = validateNonnegativeInteger(~, value, name)
            if isempty(value)
                return;
            end

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value >= 0 && floor(value) == value)

                identifier = ['SBSO:EstimationResult:Invalid' char(name)];
                error(identifier, ...
                    '%s must be empty or a nonnegative integer scalar.', name);
            end

            value = double(value);
        end

        function confidenceLevel = validateConfidenceLevel(~, value)
            if isempty(value)
                confidenceLevel = [];
                return;
            end

            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value > 0 && value < 1)

                error('SBSO:EstimationResult:InvalidConfidenceLevel', ...
                    'ConfidenceLevel must be empty or a finite scalar strictly between 0 and 1.');
            end

            confidenceLevel = double(value);
        end

        function s = validateStruct(~, value, name)
            if ~isstruct(value)
                identifier = ['SBSO:EstimationResult:Invalid' char(name)];
                error(identifier, '%s must be a struct.', name);
            end

            s = value;
        end

        function validateCompatibleSizes(~, estimate, variance, standardError, halfWidth)
            if isempty(estimate)
                return;
            end

            p = numel(estimate);

            if ~isempty(variance) && numel(variance) ~= p
                error('SBSO:EstimationResult:VarianceSizeMismatch', ...
                    'Variance must have the same number of elements as Estimate.');
            end

            if ~isempty(standardError) && numel(standardError) ~= p
                error('SBSO:EstimationResult:StandardErrorSizeMismatch', ...
                    'StandardError must have the same number of elements as Estimate.');
            end

            if ~isempty(halfWidth) && numel(halfWidth) ~= p
                error('SBSO:EstimationResult:HalfWidthSizeMismatch', ...
                    'HalfWidth must have the same number of elements as Estimate.');
            end
        end
    end
end
