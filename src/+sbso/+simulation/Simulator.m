classdef (Abstract) Simulator < handle
    %SIMULATOR Abstract simulator interface.

    methods (Abstract)
        output = simulate(obj, x, context)
    end
end
