classdef FeasibilityAudit
    %FEASIBILITYAUDIT Feasibility assessment for estimated constraints.
    %
    %   FeasibilityAudit converts estimated simulator-derived constraint
    %   residuals into feasibility diagnostics. Constraints follow the
    %   canonical convention:
    %
    %       g_j(x) <= 0.
    %
    %   A physical constraint r_j(x) <= b_j can be represented by mapping
    %   it through ConstraintMap to the residual g_j(x) = r_j(x) - b_j.
    %   Estimated constraint quantities therefore refer to this residual.
    %   Tolerance is a finite, nonnegative allowance epsilon_j, applied as
    %   g_j(x) <= epsilon_j. It defaults to 0 and may be scalar or have one
    %   value per constraint.
    %
    %   The audit supports two rules:
    %
    %   1. "point-estimate"
    %      Feasibility is assessed using estimated constraint values:
    %
    %          ghat_j <= epsilon_j.
    %
    %   2. "uncertainty-aware"
    %      Feasibility is assessed using an upper uncertainty margin:
    %
    %          ghat_j + halfWidth_j <= epsilon_j.
    %
    %   FeasibilityAudit does not estimate constraints, run simulations,
    %   apply penalties, update archives, or select optimisation candidates.
    %   It only interprets already estimated constraint quantities.
    %
    %   Example:
    %
    %       audit = sbso.constraints.FeasibilityAudit( ...
    %           'Rule', 'point-estimate', ...
    %           'Tolerance', [0 0]);
    %
    %       result = audit.audit([0.1 -0.2], ...
    %           'ConstraintNames', ["service" "budget"]);

    properties (SetAccess = private)
        Rule
        Tolerance
        ConstraintNames
        Name
        Metadata
    end

    methods
        function obj = FeasibilityAudit(varargin)
            %FEASIBILITYAUDIT Construct a feasibility-audit object.
            %
            %   audit = sbso.constraints.FeasibilityAudit()
            %
            %   audit = sbso.constraints.FeasibilityAudit( ...
            %       'Rule', rule, ...
            %       'Tolerance', tolerance, ...
            %       'ConstraintNames', names, ...
            %       'Name', name, ...
            %       'Metadata', metadata)
            %
            %   Rule defaults to "point-estimate".
            %   Tolerance defaults to 0 and must be a finite, nonnegative
            %   numeric scalar or vector.

            obj.Rule = "point-estimate";
            obj.Tolerance = 0;
            obj.ConstraintNames = strings(1, 0);
            obj.Name = "FeasibilityAudit";
            obj.Metadata = struct();

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:FeasibilityAudit:InvalidNameValuePairs', ...
                        'Optional arguments must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch lower(optionName)
                        case 'rule'
                            obj.Rule = obj.validateRule(optionValue);

                        case 'tolerance'
                            obj.Tolerance = obj.validateTolerance(optionValue);

                        case 'constraintnames'
                            obj.ConstraintNames = obj.validateConstraintNames(optionValue);

                        case 'name'
                            obj.Name = obj.validateScalarText(optionValue, 'Name');

                        case 'metadata'
                            obj.Metadata = obj.validateMetadata(optionValue);

                        otherwise
                            error('SBSO:FeasibilityAudit:UnknownOption', ...
                                'Unknown FeasibilityAudit option: %s.', optionName);
                    end
                end
            end
        end

        function result = audit(obj, constraintEstimates, varargin)
            %AUDIT Apply the configured feasibility rule.
            %
            %   result = audit(auditObj, constraintEstimates)
            %
            %   result = audit(auditObj, constraintEstimates, ...
            %       'HalfWidth', halfWidth, ...
            %       'Tolerance', tolerance, ...
            %       'Rule', rule, ...
            %       'ConstraintNames', names, ...
            %       'Diagnostics', diagnostics, ...
            %       'Metadata', metadata)
            %
            %   Inputs
            %   ------
            %   constraintEstimates : numeric vector
            %       Estimated values of the mapped residuals g_j(x).
            %
            %   HalfWidth : numeric vector, optional
            %       Nonnegative uncertainty half-widths. Required when the
            %       selected rule is "uncertainty-aware".
            %
            %   Tolerance : numeric scalar or vector, optional
            %       Finite, nonnegative allowance that overrides the audit
            %       object's stored tolerance.
            %
            %   Rule : char or string, optional
            %       Overrides the audit object's stored rule.
            %
            %   ConstraintNames : string vector or cellstr, optional
            %       Overrides the audit object's stored names.

            estimates = obj.validateConstraintEstimates(constraintEstimates);

            rule = obj.Rule;
            tolerance = obj.Tolerance;
            halfWidth = [];
            names = obj.ConstraintNames;
            diagnostics = struct();
            metadata = obj.Metadata;

            if ~isempty(varargin)
                if mod(numel(varargin), 2) ~= 0
                    error('SBSO:FeasibilityAudit:InvalidAuditNameValuePairs', ...
                        'Audit options must be provided as name-value pairs.');
                end

                for k = 1:2:numel(varargin)
                    optionName = obj.validateOptionName(varargin{k});
                    optionValue = varargin{k + 1};

                    switch lower(optionName)
                        case 'halfwidth'
                            halfWidth = obj.validateHalfWidth(optionValue);

                        case 'tolerance'
                            tolerance = obj.validateTolerance(optionValue);

                        case 'rule'
                            rule = obj.validateRule(optionValue);

                        case 'constraintnames'
                            names = obj.validateConstraintNames(optionValue);

                        case 'diagnostics'
                            diagnostics = obj.validateStruct(optionValue, 'Diagnostics');

                        case 'metadata'
                            metadata = obj.validateStruct(optionValue, 'Metadata');

                        otherwise
                            error('SBSO:FeasibilityAudit:UnknownAuditOption', ...
                                'Unknown FeasibilityAudit audit option: %s.', optionName);
                    end
                end
            end

            p = numel(estimates);

            tolerance = obj.expandToLength(tolerance, p, 'Tolerance');

            if ~isempty(names)
                obj.validateNameCount(names, p);
            else
                names = obj.defaultConstraintNames(p);
            end

            switch char(rule)
                case 'point-estimate'
                    adjustedEstimates = estimates;
                    effectiveHalfWidth = zeros(1, p);

                case 'uncertainty-aware'
                    if isempty(halfWidth)
                        error('SBSO:FeasibilityAudit:MissingHalfWidth', ...
                            ['HalfWidth is required when Rule is ', ...
                             '"uncertainty-aware".']);
                    end

                    effectiveHalfWidth = obj.expandToLength(halfWidth, p, 'HalfWidth');
                    adjustedEstimates = estimates + effectiveHalfWidth;

                otherwise
                    error('SBSO:FeasibilityAudit:InvalidInternalRule', ...
                        'Unsupported internal feasibility rule: %s.', char(rule));
            end

            margins = tolerance - adjustedEstimates;
            violations = max(0, adjustedEstimates - tolerance);
            isFeasible = all(violations <= 0);

            auditDiagnostics = diagnostics;
            auditDiagnostics.rule = rule;
            auditDiagnostics.tolerance = tolerance;
            auditDiagnostics.adjustedConstraintEstimates = adjustedEstimates;
            auditDiagnostics.halfWidthUsed = effectiveHalfWidth;
            auditDiagnostics.convention = "g_j(x) <= tolerance_j";
            auditDiagnostics.note = ...
                ['Feasibility diagnostics are based on estimated ', ...
                 'constraint quantities and do not imply exact feasibility ', ...
                 'under finite Monte Carlo sampling.'];

            result = sbso.constraints.FeasibilityResult( ...
                'IsFeasible', isFeasible, ...
                'ConstraintEstimates', estimates, ...
                'ConstraintMargins', margins, ...
                'ViolationAmounts', violations, ...
                'FeasibilityRule', rule, ...
                'ConstraintNames', names, ...
                'Diagnostics', auditDiagnostics, ...
                'Metadata', metadata);
        end

        function s = toStruct(obj)
            %TOSTRUCT Return the audit configuration as a struct.

            s = struct();
            s.rule = obj.Rule;
            s.tolerance = obj.Tolerance;
            s.constraintNames = obj.ConstraintNames;
            s.name = obj.Name;
            s.metadata = obj.Metadata;
        end
    end

    methods (Access = private)
        function optionName = validateOptionName(~, value)
            if isstring(value)
                if ~isscalar(value)
                    error('SBSO:FeasibilityAudit:InvalidOptionName', ...
                        'Option names must be scalar strings or character vectors.');
                end
                value = char(value);
            end

            if ~(ischar(value) && ~isempty(strtrim(value)))
                error('SBSO:FeasibilityAudit:InvalidOptionName', ...
                    'Option names must be nonempty character vectors or scalar strings.');
            end

            optionName = strtrim(value);
        end

        function rule = validateRule(obj, value)
            text = obj.validateScalarText(value, 'Rule');
            text = lower(strtrim(text));

            switch char(text)
                case {'point', 'point-estimate', 'pointestimate'}
                    rule = "point-estimate";

                case {'uncertainty-aware', 'uncertaintyaware', ...
                      'conservative', 'ucb', 'upper-confidence'}
                    rule = "uncertainty-aware";

                otherwise
                    error('SBSO:FeasibilityAudit:InvalidRule', ...
                        ['Rule must be "point-estimate" or ', ...
                         '"uncertainty-aware".']);
            end
        end

        function estimates = validateConstraintEstimates(~, value)
            if isempty(value)
                estimates = zeros(1, 0);
                return;
            end

            if ~(isnumeric(value) && isreal(value) && isvector(value))
                error('SBSO:FeasibilityAudit:InvalidConstraintEstimates', ...
                    ['Constraint estimates must be empty or a real ', ...
                     'numeric vector.']);
            end

            if any(~isfinite(value(:)))
                error('SBSO:FeasibilityAudit:NonFiniteConstraintEstimates', ...
                    'Constraint estimates must contain only finite values.');
            end

            estimates = double(value(:).');
        end

        function tolerance = validateTolerance(~, value)
            if isempty(value)
                tolerance = 0;
                return;
            end

            if ~(isnumeric(value) && isreal(value) && isvector(value))
                error('SBSO:FeasibilityAudit:InvalidTolerance', ...
                    'Tolerance must be a real numeric scalar or vector.');
            end

            if any(~isfinite(value(:)))
                error('SBSO:FeasibilityAudit:NonFiniteTolerance', ...
                    'Tolerance must contain only finite values.');
            end

            if any(value(:) < 0)
                error('SBSO:FeasibilityAudit:NegativeTolerance', ...
                    'Tolerance values must be nonnegative.');
            end

            tolerance = double(value(:).');
        end

        function halfWidth = validateHalfWidth(~, value)
            if isempty(value)
                halfWidth = [];
                return;
            end

            if ~(isnumeric(value) && isreal(value) && isvector(value))
                error('SBSO:FeasibilityAudit:InvalidHalfWidth', ...
                    ['HalfWidth must be empty or a real numeric ', ...
                     'scalar/vector.']);
            end

            if any(~isfinite(value(:)))
                error('SBSO:FeasibilityAudit:NonFiniteHalfWidth', ...
                    'HalfWidth must contain only finite values.');
            end

            if any(value(:) < 0)
                error('SBSO:FeasibilityAudit:NegativeHalfWidth', ...
                    'HalfWidth values must be nonnegative.');
            end

            halfWidth = double(value(:).');
        end

        function value = expandToLength(~, value, p, name)
            if p == 0
                value = zeros(1, 0);
                return;
            end

            if isempty(value)
                value = zeros(1, p);
                return;
            end

            if isscalar(value)
                value = repmat(double(value), 1, p);
                return;
            end

            if numel(value) ~= p
                identifier = ['SBSO:FeasibilityAudit:' char(name) 'SizeMismatch'];
                error(identifier, ...
                    '%s must be scalar or have one element per constraint.', name);
            end

            value = double(value(:).');
        end

        function names = validateConstraintNames(~, value)
            if isempty(value)
                names = strings(1, 0);
                return;
            end

            if isstring(value)
                if ~isvector(value)
                    error('SBSO:FeasibilityAudit:InvalidConstraintNames', ...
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

            error('SBSO:FeasibilityAudit:InvalidConstraintNames', ...
                'ConstraintNames must be empty, a string vector, or a cell array of character vectors.');
        end

        function validateNameCount(~, names, p)
            if numel(names) ~= p
                error('SBSO:FeasibilityAudit:ConstraintNameSizeMismatch', ...
                    'ConstraintNames must contain one name per constraint.');
            end
        end

        function names = defaultConstraintNames(~, p)
            names = strings(1, p);

            for j = 1:p
                names(j) = "constraint_" + string(j);
            end
        end

        function text = validateScalarText(~, value, name)
            if isstring(value)
                if ~isscalar(value)
                    identifier = ['SBSO:FeasibilityAudit:Invalid' char(name)];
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

            identifier = ['SBSO:FeasibilityAudit:Invalid' char(name)];
            error(identifier, ...
                '%s must be a nonempty scalar string or character vector.', name);
        end

        function metadata = validateMetadata(~, value)
            metadata = validateStructStatic(value, 'Metadata');
        end

        function s = validateStruct(~, value, name)
            s = validateStructStatic(value, name);
        end
    end
end

function s = validateStructStatic(value, name)
    if ~isstruct(value)
        identifier = ['SBSO:FeasibilityAudit:Invalid' char(name)];
        error(identifier, '%s must be a struct.', name);
    end

    s = value;
end
