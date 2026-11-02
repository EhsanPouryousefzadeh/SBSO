function verifyFileIntegrity(filePath, expectedBytes, expectedSHA256)
%VERIFYFILEINTEGRITY Verify a file against an expected size and SHA-256.

if isstring(filePath) && isscalar(filePath)
    filePath = char(filePath);
end
if ~(ischar(filePath) && ~isempty(strtrim(filePath)))
    error('SBSO:FileIntegrity:InvalidPath', ...
        'filePath must be a nonempty character vector or scalar string.');
end
if ~(isnumeric(expectedBytes) && isreal(expectedBytes) && ...
        isscalar(expectedBytes) && isfinite(expectedBytes) && ...
        expectedBytes >= 0 && expectedBytes == fix(expectedBytes))
    error('SBSO:FileIntegrity:InvalidExpectedBytes', ...
        'expectedBytes must be a nonnegative integer scalar.');
end
expectedSHA256 = upper(string(expectedSHA256));
if ~isscalar(expectedSHA256) || isempty(regexp(char(expectedSHA256), ...
        '^[0-9A-F]{64}$', 'once'))
    error('SBSO:FileIntegrity:InvalidExpectedSHA256', ...
        'expectedSHA256 must be a 64-character hexadecimal digest.');
end
if ~isfile(filePath)
    error('SBSO:FileIntegrity:MissingFile', ...
        'Required evidence file is missing: %s', filePath);
end

listing = dir(filePath);
if numel(listing) ~= 1 || listing.isdir
    error('SBSO:FileIntegrity:MissingFile', ...
        'Required evidence file is unavailable: %s', filePath);
end
if listing.bytes ~= double(expectedBytes)
    error('SBSO:FileIntegrity:SizeMismatch', ...
        'Evidence file byte length differs from its ledger value: %s', ...
        filePath);
end

fileId = fopen(filePath, 'rb');
if fileId < 0
    error('SBSO:FileIntegrity:ReadFailed', ...
        'Evidence file cannot be read: %s', filePath);
end
cleanup = onCleanup(@() fclose(fileId));
data = fread(fileId, Inf, '*uint8');
digest = java.security.MessageDigest.getInstance('SHA-256');
digest.update(typecast(data, 'int8'));
digestBytes = typecast(digest.digest(), 'uint8');
actualSHA256 = upper(string(reshape(dec2hex(digestBytes, 2).', 1, [])));

if actualSHA256 ~= expectedSHA256
    error('SBSO:FileIntegrity:SHA256Mismatch', ...
        'Evidence file SHA-256 differs from its ledger value: %s', filePath);
end
end
