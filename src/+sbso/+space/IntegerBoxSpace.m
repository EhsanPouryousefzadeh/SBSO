classdef IntegerBoxSpace < sbso.space.DecisionSpace
    %INTEGERBOXSPACE Bounded integer decision space.
    %
    %   IntegerBoxSpace represents the finite lattice
    %
    %       X = {x in Z^d : lowerBound <= x <= upperBound}.
    %
    %   Decisions are represented as exactly representable, integer-valued
    %   MATLAB doubles. Bounds lie in [-flintmax, flintmax], and each
    %   componentwise span is at most 2^51 - 1 so decode(encode(x)) exactly
    %   recovers every lattice point. Singleton coordinates are permitted.

    properties (SetAccess = private)
        LowerBound
        UpperBound
        Range
        Dimension
    end

    methods
        function obj = IntegerBoxSpace(lowerBound, upperBound)
            %INTEGERBOXSPACE Construct a bounded integer decision space.

            if nargin < 2
                error('SBSO:IntegerBoxSpace:MissingBounds', ...
                    'IntegerBoxSpace requires lowerBound and upperBound.');
            end

            lb = obj.validateBoundVector(lowerBound, 'lowerBound');
            ub = obj.validateBoundVector(upperBound, 'upperBound');

            if numel(lb) ~= numel(ub)
                error('SBSO:IntegerBoxSpace:DimensionMismatch', ...
                    'lowerBound and upperBound must have the same number of elements.');
            end

            if any(ub < lb)
                error('SBSO:IntegerBoxSpace:InvalidBounds', ...
                    'Each upper bound must be greater than or equal to the corresponding lower bound.');
            end

            maxSpan = obj.maximumRoundTripSafeSpan();
            requiresSpanCheck = lb <= flintmax - maxSpan;
            unsafeRange = false(size(lb));
            unsafeRange(requiresSpanCheck) = ...
                ub(requiresSpanCheck) > lb(requiresSpanCheck) + maxSpan;
            if any(unsafeRange)
                error('SBSO:IntegerBoxSpace:UnsafeIntegerRange', ...
                    ['Each componentwise integer span must not exceed ', ...
                     '2^51 - 1 so encode/decode round trips remain exact.']);
            end

            obj.LowerBound = lb;
            obj.UpperBound = ub;
            obj.Range = ub - lb;
            obj.Dimension = numel(lb);
        end

        function tf = contains(obj, x)
            %CONTAINS Return true if x is a member of the integer box.

            try
                xRow = obj.validateDecisionVector(x, 'x');
            catch
                tf = false;
                return;
            end

            tf = all(xRow == round(xRow)) && ...
                all(xRow >= obj.LowerBound) && ...
                all(xRow <= obj.UpperBound);
        end

        function xProjected = project(obj, x)
            %PROJECT Round and clip x to the bounded integer lattice.

            xRow = obj.validateDecisionVector(x, 'x');
            xProjected = min(max(round(xRow), obj.LowerBound), ...
                obj.UpperBound);
        end

        function X = sample(obj, n, rngInput)
            %SAMPLE Draw n independent points uniformly from the lattice.
            %
            %   X = sample(space, n)
            %   X = sample(space, n, stream)
            %   X = sample(space, n, seed)

            if nargin < 3
                rngInput = [];
            end

            n = obj.validateSampleCount(n);

            if isempty(rngInput)
                stream = [];
            elseif isa(rngInput, 'RandStream')
                stream = rngInput;
            elseif isnumeric(rngInput) && isscalar(rngInput)
                seed = obj.validateSeed(rngInput);
                stream = RandStream('mt19937ar', 'Seed', seed);
            else
                error('SBSO:IntegerBoxSpace:UnsupportedRNGInput', ...
                    ['The third sample argument must be empty, a RandStream, ', ...
                     'or a scalar numeric seed.']);
            end

            X = zeros(n, obj.Dimension);
            for j = 1:obj.Dimension
                if obj.Range(j) == 0
                    X(:, j) = obj.LowerBound(j);
                elseif isempty(stream)
                    offset = randi([0, obj.Range(j)], n, 1);
                    X(:, j) = obj.LowerBound(j) + offset;
                else
                    offset = randi(stream, [0, obj.Range(j)], n, 1);
                    X(:, j) = obj.LowerBound(j) + offset;
                end
            end
        end

        function z = encode(obj, x)
            %ENCODE Map an integer decision to [0,1]^d.

            if ~obj.contains(x)
                error('SBSO:IntegerBoxSpace:EncodeOutOfBounds', ...
                    'Cannot encode a point outside the bounded integer lattice.');
            end

            xRow = reshape(double(x), 1, []);
            z = zeros(1, obj.Dimension);
            varying = obj.Range > 0;
            z(varying) = (xRow(varying) - obj.LowerBound(varying)) ./ ...
                obj.Range(varying);
        end

        function x = decode(obj, z)
            %DECODE Map [0,1]^d to the nearest bounded lattice point.

            zRow = obj.validateDecisionVector(z, 'z');
            tolerance = 1e-10;

            if any(zRow < -tolerance) || any(zRow > 1 + tolerance)
                error('SBSO:IntegerBoxSpace:DecodeOutOfBounds', ...
                    'Encoded coordinates must lie in [0,1], up to tolerance.');
            end

            zProjected = min(max(zRow, 0), 1);
            y = obj.LowerBound + zProjected .* obj.Range;
            x = obj.project(y);
        end

        function keyString = key(obj, x)
            %KEY Return a canonical exact-identity key for a lattice point.

            if ~obj.contains(x)
                error('SBSO:IntegerBoxSpace:KeyOutOfBounds', ...
                    'Cannot generate a key for a point outside the bounded integer lattice.');
            end

            xRow = reshape(double(x), 1, []);
            xRow(xRow == 0) = 0;
            parts = arrayfun(@(v) sprintf('%.0f', v), ...
                xRow, 'UniformOutput', false);
            keyString = ['IntegerBoxSpace:' strjoin(parts, '|')];
        end
    end

    methods (Access = private)
        function maxSpan = maximumRoundTripSafeSpan(~)
            % Binary64 division and multiplication contribute at most
            % Range*(2*u + u^2) error, where u = 2^-53. This span makes
            % that bound strictly less than one-half lattice unit.
            maxSpan = 2^51 - 1;
        end

        function v = validateBoundVector(obj, value, name)
            if ~(isnumeric(value) && isreal(value) && ...
                    isvector(value) && ~isempty(value))
                error('SBSO:IntegerBoxSpace:InvalidBoundVector', ...
                    '%s must be a nonempty real numeric vector.', name);
            end

            if obj.hasUnsafeIntegerClassValue(value)
                error('SBSO:IntegerBoxSpace:UnsafeIntegerBound', ...
                    ['%s must lie within [-flintmax, flintmax] before ', ...
                     'conversion to a MATLAB double.'], name);
            end

            if any(~isfinite(value(:)))
                error('SBSO:IntegerBoxSpace:NonFiniteBound', ...
                    '%s must contain only finite values.', name);
            end

            if any(value(:) ~= round(value(:)))
                error('SBSO:IntegerBoxSpace:NonIntegerBound', ...
                    '%s must contain only integer-valued elements.', name);
            end

            if any(abs(double(value(:))) > flintmax)
                error('SBSO:IntegerBoxSpace:UnsafeIntegerBound', ...
                    ['%s must lie within [-flintmax, flintmax] so every ', ...
                     'integer bound is exactly representable as a MATLAB double.'], ...
                    name);
            end

            v = double(value(:).');
        end

        function xRow = validateDecisionVector(obj, value, name)
            if ~(isnumeric(value) && isreal(value) && isvector(value))
                error('SBSO:IntegerBoxSpace:InvalidDecisionVector', ...
                    '%s must be a real numeric vector.', name);
            end

            if numel(value) ~= obj.Dimension
                error('SBSO:IntegerBoxSpace:InvalidDecisionDimension', ...
                    '%s must have dimension %d.', name, obj.Dimension);
            end

            if any(~isfinite(value(:)))
                error('SBSO:IntegerBoxSpace:NonFiniteDecision', ...
                    '%s must contain only finite values.', name);
            end

            if obj.hasUnsafeIntegerClassValue(value)
                error('SBSO:IntegerBoxSpace:InvalidDecisionVector', ...
                    ['%s contains an integer-class value outside the ', ...
                     'exactly representable MATLAB double range.'], name);
            end

            xRow = double(value(:).');
        end

        function tf = hasUnsafeIntegerClassValue(~, value)
            if isa(value, 'int64')
                limit = int64(flintmax);
                tf = any(value(:) < -limit | value(:) > limit);
            elseif isa(value, 'uint64')
                tf = any(value(:) > uint64(flintmax));
            else
                tf = false;
            end
        end

        function n = validateSampleCount(~, value)
            if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
                    isfinite(value) && value >= 0 && floor(value) == value)
                error('SBSO:IntegerBoxSpace:InvalidSampleCount', ...
                    'Sample count n must be a nonnegative integer scalar.');
            end

            n = double(value);
        end

        function seed = validateSeed(~, value)
            if ~(isnumeric(value) && isreal(value) && isscalar(value) && ...
                    isfinite(value) && value >= 0 && ...
                    value <= 2^32 - 1 && floor(value) == value)
                error('SBSO:IntegerBoxSpace:InvalidSeed', ...
                    'Seed must be an integer scalar between 0 and 2^32 - 1.');
            end

            seed = double(value);
        end
    end
end
