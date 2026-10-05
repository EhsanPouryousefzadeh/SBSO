function transformed = bbobNoisyMonotoneTransform(values)
%BBOBNOISYMONOTONETRANSFORM Apply the historical oscillatory transform.

transformed = values;
positive = values > 0;
logValues = log(values(positive)) / 0.1;
transformed(positive) = exp(logValues + 0.49 * ( ...
    sin(logValues) + sin(0.79 * logValues))).^0.1;

negative = values < 0;
logValues = log(-values(negative)) / 0.1;
transformed(negative) = -exp(logValues + 0.49 * ( ...
    sin(0.55 * logValues) + sin(0.31 * logValues))).^0.1;
end
