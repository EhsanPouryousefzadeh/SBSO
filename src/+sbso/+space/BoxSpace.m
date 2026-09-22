classdef BoxSpace < sbso.space.DecisionSpace
    %BOXSPACE Continuous bounded decision space.
    %
    %   BoxSpace represents a deterministic continuous box:
    %
    %       X = {x in R^d : lowerBound <= x <= upperBound}.
    %
    %   This class handles deterministic admissibility only. Stochastic
    %   feasibility constraints must be handled by the evaluation oracle and
    %   feasibility-audit components.

    properties (SetAccess = private)
        LowerBound
        UpperBound
        Range
        Dimension
        Tolerance
    end

    methods
        function obj = BoxSpace(lowerBound, upperBound, varargin)
            %BOXSPACE Construct a continuous bounded decision space.
            %
            %   space = sbso.space.BoxSpace(lowerBound, upperBound)
            %
            %   space = sbso.space.BoxSpace(..., 'Tolerance', tol)

            if nargin < 2
                error('SBSO:BoxSpace:MissingBounds', ...
                    'BoxSpace requires lowerBound and upperBound.');
            end

            lb = obj.validateBoundVector(lowerBound, 'lowerBound');
            ub = obj.validateBoundVector(upperBound, 'upperBound');

            if numel(lb) ~= numel(ub)
                error('SBSO:BoxSpace:DimensionMismatch', ...
                    'lowerBound and upperBound must have the same number of elements.');
            end

            if any(ub <= lb)
                error('SBSO:BoxSpace:InvalidBounds', ...
                    'Each upper bound must be strictly greater than the corresponding lower bound.');
            end

            tolerance = 1e-10;

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:BoxSpace:InvalidNameValuePairs', ...
                        'Optional arguments must be provided as name-value pairs.');
                end

                for i = 1:2:numel(varargin)
                    name = varargin{i};
                    value = varargin{i + 1};

                    if isstring(name)
                        name = char(name);
                    end

                    if ~ischar(name)
                        error('SBSO:BoxSpace:InvalidOptionName', ...
                            'Option names must be character vectors or strings.');
                    end

                    switch lower(name)
                        case 'tolerance'
                            tolerance = obj.validateTolerance(value);
                        otherwise
                            error('SBSO:BoxSpace:UnknownOption', ...
                                'Unknown BoxSpace option: %s.', name);
                    end
                end
            end

            obj.LowerBound = lb;
            obj.UpperBound = ub;
            obj.Range = ub - lb;
            obj.Dimension = numel(lb);
            obj.Tolerance = tolerance;
        end

        function tf = contains(obj, x)
            %CONTAINS Return true if x belongs to the deterministic box.

            try
                xRow = obj.validateDecisionVector(x, 'x');
            catch
                tf = false;
                return;
            end

            tf = all(xRow >= obj.LowerBound - obj.Tolerance) && ...
                 all(xRow <= obj.UpperBound + obj.Tolerance);
        end

        function xProjected = project(obj, x)
            %PROJECT Clip x to the deterministic box.
            %
            %   Projection is deterministic clipping. If project is used
            %   before evaluation, the caller should record both the original
            %   and projected candidate for auditability.

            xRow = obj.validateDecisionVector(x, 'x');

            xProjected = min(max(xRow, obj.LowerBound), obj.UpperBound);
        end

        function X = sample(obj, n, rngInput)
            %SAMPLE Draw n random points uniformly from the box.
            %
            %   X = sample(space, n)
            %   X = sample(space, n, stream)
            %   X = sample(space, n, seed)
            %
            %   The third argument may be omitted or supplied as a RandStream
            %   object or scalar numeric seed.

            if nargin < 3
                rngInput = [];
            end

            n = obj.validateSampleCount(n);

            if isempty(rngInput)
                U = rand(n, obj.Dimension);
            elseif isa(rngInput, 'RandStream')
                U = rand(rngInput, n, obj.Dimension);
            elseif isnumeric(rngInput) && isscalar(rngInput)
                seed = obj.validateSeed(rngInput);
                stream = RandStream('mt19937ar', 'Seed', seed);
                U = rand(stream, n, obj.Dimension);
            else
                error('SBSO:BoxSpace:UnsupportedRNGInput', ...
                    ['The third sample argument must be empty, a RandStream, ', ...
                     'or a scalar numeric seed.']);
            end

            X = bsxfun(@plus, obj.LowerBound, ...
                bsxfun(@times, U, obj.Range));
        end

        function z = encode(obj, x)
            %ENCODE Map a decision vector from the box to [0,1]^d.

            if ~obj.contains(x)
                error('SBSO:BoxSpace:EncodeOutOfBounds', ...
                    'Cannot encode a point outside the deterministic box.');
            end

            xProjected = obj.project(x);
            z = (xProjected - obj.LowerBound) ./ obj.Range;
        end

        function x = decode(obj, z)
            %DECODE Map a vector from [0,1]^d back to the original box.

            zRow = obj.validateDecisionVector(z, 'z');

            if any(zRow < -obj.Tolerance) || any(zRow > 1 + obj.Tolerance)
                error('SBSO:BoxSpace:DecodeOutOfBounds', ...
                    'Encoded coordinates must lie in [0,1], up to tolerance.');
            end

            zProjected = min(max(zRow, 0), 1);
            x = obj.LowerBound + zProjected .* obj.Range;
        end

        function keyString = key(obj, x)
            %KEY Return a stable duplicate-detection key for x.
            %
            %   The key is based on the projected in-box representation and
            %   uses 17 significant digits. It is intended for exact
            %   duplicate detection, not for clustering nearby continuous
            %   points.

            if ~obj.contains(x)
                error('SBSO:BoxSpace:KeyOutOfBounds', ...
                    'Cannot generate a key for a point outside the deterministic box.');
            end

            xProjected = obj.project(x);
            parts = arrayfun(@(v) sprintf('%.17g', v), ...
                xProjected, 'UniformOutput', false);

            keyString = ['BoxSpace:' strjoin(parts, '|')];
        end
    end

    methods (Access = private)
        function v = validateBoundVector(~, value, name)
            if ~(isnumeric(value) && isreal(value) && ...
                    isvector(value) && ~isempty(value))
                error('SBSO:BoxSpace:InvalidBoundVector', ...
                    '%s must be a nonempty real numeric vector.', name);
            end

            if any(~isfinite(value(:)))
                error('SBSO:BoxSpace:NonFiniteBound', ...
                    '%s must contain only finite values.', name);
            end

            v = double(value(:).');
        end

        function xRow = validateDecisionVector(obj, value, name)
            if ~(isnumeric(value) && isreal(value) && isvector(value))
                error('SBSO:BoxSpace:InvalidDecisionVector', ...
                    '%s must be a real numeric vector.', name);
            end

            if numel(value) ~= obj.Dimension
                error('SBSO:BoxSpace:InvalidDecisionDimension', ...
                    '%s must have dimension %d.', name, obj.Dimension);
            end

            if any(~isfinite(value(:)))
                error('SBSO:BoxSpace:NonFiniteDecision', ...
                    '%s must contain only finite values.', name);
            end

            xRow = double(value(:).');
        end

        function tolerance = validateTolerance(~, value)
            if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
                    isfinite(value) && value >= 0)
                error('SBSO:BoxSpace:InvalidTolerance', ...
                    'Tolerance must be a finite nonnegative real scalar.');
            end

            tolerance = double(value);
        end

        function n = validateSampleCount(~, n)
            if ~(isnumeric(n) && isreal(n) && isscalar(n) && ...
                    isfinite(n) && n >= 0 && floor(n) == n)
                error('SBSO:BoxSpace:InvalidSampleCount', ...
                    'Sample count n must be a nonnegative integer scalar.');
            end

            n = double(n);
        end

        function seed = validateSeed(~, value)
            if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
                    isfinite(value) && ...
                    value >= 0 && value <= 2^32 - 1 && floor(value) == value)
                error('SBSO:BoxSpace:InvalidSeed', ...
                    'Seed must be an integer scalar between 0 and 2^32 - 1.');
            end

            seed = double(value);
        end
    end
end
