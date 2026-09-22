classdef (Abstract) DecisionSpace < handle
    %DECISIONSPACE Abstract deterministic decision-space interface.
    %   First-release SBSO decision coordinates are real-valued. Concrete
    %   spaces define their additional domain, projection, and encoding
    %   requirements.

    methods (Abstract)
        tf = contains(obj, x)
        xProjected = project(obj, x)
        X = sample(obj, n, rngManager)
        z = encode(obj, x)
        x = decode(obj, z)
        key = key(obj, x)
    end
end
