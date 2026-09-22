classdef MeanEstimator < sbso.estimation.Estimator
    %MEANESTIMATOR Sample-mean Monte Carlo estimator.
    %
    %   MeanEstimator converts replication-level numeric observations into
    %   sample means, sample variances, standard errors, confidence
    %   half-widths, and sufficient statistics.
    %
    %   The estimator treats rows as simulation replications and columns as
    %   output components. For example, an N-by-p matrix represents N
    %   replications of p scalar outputs.
    %
    %   MeanEstimator does not run simulations, interpret feasibility, apply
    %   penalties, select incumbents, or update archives. It only computes
    %   statistical summaries from already generated replication-level
    %   observations.
    %
    %   Example:
    %
    %       estimator = sbso.estimation.MeanEstimator( ...
    %           'ConfidenceLevel', 0.95);
    %
    %       y = [1.0; 2.0; 3.0; 4.0];
    %       result = estimator.estimate(y);

    properties (SetAccess = private)
        ConfidenceLevel
        Name
        Metadata
    end

    methods
        function obj = MeanEstimator(varargin)
            %MEANESTIMATOR Construct a sample-mean estimator.
            %
            %   estimator = sbso.estimation.MeanEstimator()
            %
            %   estimator = sbso.estimation.MeanEstimator( ...
            %       'ConfidenceLevel', confidenceLevel, ...
            %       'Name', name, ...
            %       'Metadata', metadata)
            %
            %   ConfidenceLevel must lie strictly between 0 and 1.
            %   The default is 0.95.

            obj.ConfidenceLevel = 0.95;
            obj.Name = "MeanEstimator";
            obj.Metadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:MeanEstimator:InvalidNameValuePairs', ...
                        'Optional arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch lower(optionName)
                        case 'confidencelevel'
                            obj.ConfidenceLevel = obj.validateConfidenceLevel(optionValue);

                        case 'name'
                            obj.Name = obj.validateScalarText(optionValue, 'Name');

                        case 'metadata'
                            obj.Metadata = obj.validateMetadata(optionValue);

                        otherwise
                            error('SBSO:MeanEstimator:UnknownOption', ...
                                'Unknown MeanEstimator option: %s.', optionName);
                    end
                end
            end
        end

        function result = estimate(obj, observations)
            %ESTIMATE Estimate sample mean and uncertainty summaries.
            %
            %   result = estimate(estimator, observations)
            %
            %   observations must be a nonempty finite numeric vector or
            %   matrix. Rows are interpreted as independent simulation
            %   replications. Columns are interpreted as output components.
            %
            %   For N = 1, the mean is computed, but variance, standard error,
            %   and half-width are returned as NaN because there is no
            %   replication-based variance estimate.

            Y = obj.validateObservations(observations);

            n = size(Y, 1);
            p = size(Y, 2);

            estimate = mean(Y, 1);

            if n >= 2
                variance = var(Y, 0, 1);
                standardError = sqrt(variance ./ n);

                alpha = 1 - obj.ConfidenceLevel;
                degreesFreedom = n - 1;
                quantile = obj.studentTQuantile(1 - alpha / 2, degreesFreedom);

                halfWidth = quantile .* standardError;
            else
                variance = nan(1, p);
                standardError = nan(1, p);
                halfWidth = nan(1, p);
                degreesFreedom = 0;
                quantile = nan;
            end

            sufficientStatistics = struct();
            sufficientStatistics.sum = sum(Y, 1);
            sufficientStatistics.sumSquares = sum(Y.^2, 1);
            sufficientStatistics.numReplications = n;
            sufficientStatistics.numOutputs = p;

            estimatorMetadata = struct();
            estimatorMetadata.name = obj.Name;
            estimatorMetadata.confidenceLevel = obj.ConfidenceLevel;
            estimatorMetadata.degreesFreedom = degreesFreedom;
            estimatorMetadata.quantile = quantile;
            estimatorMetadata.assumption = ...
                ['Rows are treated as independent simulation replications. ', ...
                 'Confidence half-widths are approximate Student-t summaries.'];
            estimatorMetadata.userMetadata = obj.Metadata;

            result = sbso.estimation.EstimationResult( ...
                'Estimate', estimate, ...
                'Variance', variance, ...
                'StandardError', standardError, ...
                'HalfWidth', halfWidth, ...
                'NumReplications', n, ...
                'ConfidenceLevel', obj.ConfidenceLevel, ...
                'DegreesFreedom', degreesFreedom, ...
                'SufficientStatistics', sufficientStatistics, ...
                'EstimatorMetadata', estimatorMetadata);
        end

        function s = toStruct(obj)
            %TOSTRUCT Return estimator configuration as a struct.

            s = struct();
            s.name = obj.Name;
            s.confidenceLevel = obj.ConfidenceLevel;
            s.metadata = obj.Metadata;
        end
    end

    methods (Access = private)
        function Y = validateObservations(~, observations)
            if ~(isnumeric(observations) && isreal(observations) && ...
                    ~isempty(observations))
                error('SBSO:MeanEstimator:InvalidObservations', ...
                    ['Observations must be a nonempty real numeric ', ...
                     'vector or matrix.']);
            end

            if ~ismatrix(observations)
                error('SBSO:MeanEstimator:InvalidObservationShape', ...
                    'Observations must be a vector or a two-dimensional matrix.');
            end

            if any(~isfinite(observations(:)))
                error('SBSO:MeanEstimator:NonFiniteObservations', ...
                    'Observations must contain only finite numeric values.');
            end

            Y = double(observations);

            if isvector(Y)
                Y = Y(:);
            end
        end

        function q = studentTQuantile(~, probability, degreesFreedom)
            %STUDENTTQUANTILE Compute a Student-t quantile.
            %
            %   Uses MATLAB's tinv when available. Otherwise, it uses a
            %   normal-quantile approximation, which can understate the
            %   Student-t half-width for finite replication counts and becomes
            %   more accurate as the replication count increases.

            if exist('tinv', 'file') == 2 || exist('tinv', 'file') == 6
                q = tinv(probability, degreesFreedom);
                return;
            end

            q = sqrt(2) * erfinv(2 * probability - 1);
        end

        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:MeanEstimator:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end

                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:MeanEstimator:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function confidenceLevel = validateConfidenceLevel(~, value)
            if ~(isnumeric(value) && isscalar(value) && isfinite(value) && ...
                    value > 0 && value < 1)

                error('SBSO:MeanEstimator:InvalidConfidenceLevel', ...
                    'ConfidenceLevel must be a finite scalar strictly between 0 and 1.');
            end

            confidenceLevel = double(value);
        end

        function text = validateScalarText(~, value, name)
            if isstring(value)
                if ~isscalar(value)
                    identifier = ['SBSO:MeanEstimator:Invalid' char(name)];
                    error(identifier, ...
                        '%s must be a scalar string or character vector.', name);
                end

                text = strtrim(value);
                return;
            end

            if ischar(value) && ~isempty(strtrim(value))
                text = string(strtrim(value));
                return;
            end

            identifier = ['SBSO:MeanEstimator:Invalid' char(name)];
            error(identifier, ...
                '%s must be a nonempty scalar string or character vector.', name);
        end

        function metadata = validateMetadata(~, value)
            if ~isstruct(value)
                error('SBSO:MeanEstimator:InvalidMetadata', ...
                    'Metadata must be a struct.');
            end

            metadata = value;
        end
    end
end
