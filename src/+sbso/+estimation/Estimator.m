classdef (Abstract) Estimator < handle
    %ESTIMATOR Abstract Monte Carlo estimator interface.

    methods (Abstract)
        result = estimate(obj, observations)
    end
end
