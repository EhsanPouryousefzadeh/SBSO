classdef (Abstract) DecisionSpace < handle
    %DECISIONSPACE Abstract deterministic decision-space interface.
    %   Decision-space implementations define admissible decision
    %   coordinates and domain-specific sampling, projection, validation,
    %   and encoding behaviour.

    methods (Abstract)
        tf = contains(obj, x)
        xProjected = project(obj, x)
        X = sample(obj, n, rngManager)
        z = encode(obj, x)
        x = decode(obj, z)
        key = key(obj, x)
    end
end
