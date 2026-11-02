classdef FeasibilityResult
    %FEASIBILITYRESULT Result object for stochastic feasibility assessment.
    %
    %   FeasibilityResult stores the outcome of applying a feasibility rule
    %   to estimated simulator-derived constraints. It is a value object. It
    %   does not estimate constraints, run simulations, update archives, or
    %   select optimisation candidates.
    %
    %   Constraints follow the canonical residual convention:
    %
    %       g_j(x) <= 0
    %
    %   A physical constraint r_j(x) <= b_j can be represented by mapping
    %   it through ConstraintMap to g_j(x) = r_j(x) - b_j. Stored constraint
    %   estimates therefore refer to this residual. FeasibilityAudit may
    %   apply a finite, nonnegative tolerance epsilon_j, with default 0:
    %
    %       g_j(x) <= epsilon_j.
    %
    %   FeasibilityAudit is responsible for constructing the quantities
    %   stored here. This class only validates and stores the resulting
    %   feasibility diagnostics.
    %
    %   Core fields:
    %
    %       IsFeasible
    %       ConstraintEstimates
    %       ConstraintMargins
    %       ViolationAmounts
    %       FeasibilityRule
    %       ConstraintNames
    %       Diagnostics
    %       Metadata
    %
    %   Interpretation:
    %
    %   - ConstraintEstimates stores estimated residual values.
    %   - ConstraintMargins stores feasibility margins. Positive margins
    %     indicate remaining slack under the applied rule; negative margins
    %     indicate violation.
    %   - ViolationAmounts stores nonnegative violation magnitudes.
    %   - IsFeasible is true only when all applied violations are zero,
    %     subject to the rule used by FeasibilityAudit.

    properties (SetAccess = private)
        IsFeasible
        ConstraintEstimates
        ConstraintMargins
        ViolationAmounts
        FeasibilityRule
        ConstraintNames
        Diagnostics
        Metadata
    end

    methods
        function obj = FeasibilityResult(varargin)
            %FEASIBILITYRESULT Construct a feasibility-result object.
            %
            %   result = sbso.constraints.FeasibilityResult()
            %
            %   result = sbso.constraints.FeasibilityResult( ...
            %       'IsFeasible', isFeasible, ...
            %       'ConstraintEstimates', estimates, ...
            %       'ConstraintMargins', margins, ...
            %       'ViolationAmounts', violations, ...
            %       'FeasibilityRule', rule, ...
            %       'ConstraintNames', names, ...
            %       'Diagnostics', diagnostics, ...
            %       'Metadata', metadata)
            %
            %   The zero-argument constructor is allowed for placeholder
            %   construction and object-array preallocation.

            isFeasible = [];
            constraintEstimates = [];
            constraintMargins = [];
            violationAmounts = [];
            feasibilityRule = "";
            constraintNames = strings(1, 0);
            diagnostics = struct();
            metadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:FeasibilityResult:InvalidNameValuePairs', ...
                        'Arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch lower(optionName)
                        case 'isfeasible'
                            isFeasible = obj.validateLogicalScalarOrEmpty( ...
                                optionValue, 'IsFeasible');

                        case 'constraintestimates'
                            constraintEstimates = obj.validateNumericVectorOrEmpty( ...
                                optionValue, 'ConstraintEstimates', true);

                        case 'constraintmargins'
                            constraintMargins = obj.validateNumericVectorOrEmpty( ...
                                optionValue, 'ConstraintMargins', true);

                        case 'violationamounts'
                            violationAmounts = obj.validateViolationVectorOrEmpty( ...
                                optionValue);

                        case 'feasibilityrule'
                            feasibilityRule = obj.validateScalarTextOrEmpty( ...
                                optionValue, 'FeasibilityRule');

                        case 'constraintnames'
                            constraintNames = obj.validateConstraintNames( ...
                                optionValue);

                        case 'diagnostics'
                            diagnostics = obj.validateStruct(optionValue, ...
                                'Diagnostics');

                        case 'metadata'
                            metadata = obj.validateStruct(optionValue, ...
                                'Metadata');

                        otherwise
                            error('SBSO:FeasibilityResult:UnknownOption', ...
                                'Unknown FeasibilityResult option: %s.', optionName);
                    end
                end
            end

            obj.validateCompatibleSizes( ...
                constraintEstimates, ...
                constraintMargins, ...
                violationAmounts, ...
                constraintNames);

            obj.IsFeasible = isFeasible;
            obj.ConstraintEstimates = constraintEstimates;
            obj.ConstraintMargins = constraintMargins;
            obj.ViolationAmounts = violationAmounts;
            obj.FeasibilityRule = feasibilityRule;
            obj.ConstraintNames = constraintNames;
            obj.Diagnostics = diagnostics;
            obj.Metadata = metadata;
        end

        function n = numConstraints(obj)
            %NUMCONSTRAINTS Return the number of stored constraints.

            p = [ ...
                numel(obj.ConstraintEstimates), ...
                numel(obj.ConstraintMargins), ...
                numel(obj.ViolationAmounts), ...
                numel(obj.ConstraintNames)];

            n = max(p);
        end

        function tf = hasConstraints(obj)
            %HASCONSTRAINTS Return true if the result contains constraints.

            tf = obj.numConstraints() > 0;
        end

        function v = maxViolation(obj)
            %MAXVIOLATION Return the largest recorded violation.
            %
            %   For unconstrained or empty results, maxViolation returns 0.

            if isempty(obj.ViolationAmounts)
                v = 0;
            else
                v = max(obj.ViolationAmounts);
            end
        end

        function s = toStruct(obj)
            %TOSTRUCT Convert the feasibility result to a plain struct.

            s = struct();
            s.isFeasible = obj.IsFeasible;
            s.constraintEstimates = obj.ConstraintEstimates;
            s.constraintMargins = obj.ConstraintMargins;
            s.violationAmounts = obj.ViolationAmounts;
            s.feasibilityRule = obj.FeasibilityRule;
            s.constraintNames = obj.ConstraintNames;
            s.diagnostics = obj.Diagnostics;
            s.metadata = obj.Metadata;
        end

        function T = toTable(obj)
            %TOTABLE Convert constraint-level diagnostics to a table.
            %
            %   The table is intended for diagnostics and export. It is not
            %   used by optimisation algorithms.

            p = obj.numConstraints();

            if p == 0
                T = table();
                return;
            end

            names = obj.ConstraintNames;
            if isempty(names)
                names = strings(1, p);
                for j = 1:p
                    names(j) = "constraint_" + string(j);
                end
            end

            estimates = obj.padNumericRow(obj.ConstraintEstimates, p);
            margins = obj.padNumericRow(obj.ConstraintMargins, p);
            violations = obj.padNumericRow(obj.ViolationAmounts, p);

            T = table( ...
                names(:), ...
                estimates(:), ...
                margins(:), ...
                violations(:), ...
                'VariableNames', { ...
                    'ConstraintName', ...
                    'ConstraintEstimate', ...
                    'ConstraintMargin', ...
                    'ViolationAmount'});
        end
    end

    methods (Access = private)
        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:FeasibilityResult:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:FeasibilityResult:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function value = validateLogicalScalarOrEmpty(~, value, name)
            if isempty(value)
                return;
            end

            if ~(islogical(value) && isscalar(value))
                identifier = ['SBSO:FeasibilityResult:Invalid' char(name)];
                error(identifier, '%s must be empty or a logical scalar.', name);
            end

            value = logical(value);
        end

        function value = validateNumericVectorOrEmpty(~, value, name, requireFinite)
            if isempty(value)
                return;
            end

            if ~(isnumeric(value) && isreal(value) && isvector(value))
                identifier = ['SBSO:FeasibilityResult:Invalid' char(name)];
                error(identifier, ...
                    '%s must be empty or a real numeric vector.', name);
            end

            if requireFinite && any(~isfinite(value(:)))
                identifier = ['SBSO:FeasibilityResult:NonFinite' char(name)];
                error(identifier, '%s must contain only finite values.', name);
            end

            value = double(value(:).');
        end

        function value = validateViolationVectorOrEmpty(~, value)
            if isempty(value)
                return;
            end

            if ~(isnumeric(value) && isreal(value) && isvector(value))
                error('SBSO:FeasibilityResult:InvalidViolationAmounts', ...
                    ['ViolationAmounts must be empty or a real numeric ', ...
                     'vector.']);
            end

            if any(~isfinite(value(:)))
                error('SBSO:FeasibilityResult:NonFiniteViolationAmounts', ...
                    'ViolationAmounts must contain only finite values.');
            end

            if any(value(:) < 0)
                error('SBSO:FeasibilityResult:NegativeViolationAmounts', ...
                    'ViolationAmounts must be nonnegative.');
            end

            value = double(value(:).');
        end

        function text = validateScalarTextOrEmpty(~, value, name)
            if isempty(value)
                text = "";
                return;
            end

            if ischar(value)
                if isempty(strtrim(value))
                    text = "";
                else
                    text = string(strtrim(value));
                end
                return;
            end

            if isstring(value) && isscalar(value)
                text = strtrim(value);
                return;
            end

            identifier = ['SBSO:FeasibilityResult:Invalid' char(name)];
            error(identifier, ...
                '%s must be empty, a character vector, or a scalar string.', name);
        end

        function names = validateConstraintNames(~, value)
            if isempty(value)
                names = strings(1, 0);
                return;
            end

            if isstring(value)
                if ~isvector(value)
                    error('SBSO:FeasibilityResult:InvalidConstraintNames', ...
                        'ConstraintNames must be a string vector or a cell array of character vectors.');
                end

                names = strtrim(value(:).');
                return;
            end

            if iscellstr(value)
                names = string(value(:).');
                names = strtrim(names);
                return;
            end

            error('SBSO:FeasibilityResult:InvalidConstraintNames', ...
                'ConstraintNames must be empty, a string vector, or a cell array of character vectors.');
        end

        function s = validateStruct(~, value, name)
            if ~isstruct(value)
                identifier = ['SBSO:FeasibilityResult:Invalid' char(name)];
                error(identifier, '%s must be a struct.', name);
            end

            s = value;
        end

        function validateCompatibleSizes(~, estimates, margins, violations, names)
            sizes = [];

            if ~isempty(estimates)
                sizes(end + 1) = numel(estimates); %#ok<AGROW>
            end

            if ~isempty(margins)
                sizes(end + 1) = numel(margins); %#ok<AGROW>
            end

            if ~isempty(violations)
                sizes(end + 1) = numel(violations); %#ok<AGROW>
            end

            if ~isempty(names)
                sizes(end + 1) = numel(names); %#ok<AGROW>
            end

            if isempty(sizes)
                return;
            end

            if any(sizes ~= sizes(1))
                error('SBSO:FeasibilityResult:SizeMismatch', ...
                    ['ConstraintEstimates, ConstraintMargins, ', ...
                     'ViolationAmounts, and ConstraintNames must have ', ...
                     'compatible lengths when provided.']);
            end
        end

        function row = padNumericRow(~, value, p)
            if isempty(value)
                row = nan(1, p);
            else
                row = value(:).';
            end
        end
    end
end
