function tests = testFileIntegrity
%TESTFILEINTEGRITY Verify internal byte-level file-integrity checks.

tests = functiontests(localfunctions);
end

function testMatchingDigestIsAccepted(testCase)
filePath = [tempname, '.bin'];
addTeardown(testCase, @() delete(filePath));
fileId = fopen(filePath, 'wb');
verifyGreaterThanOrEqual(testCase, fileId, 0);
cleanup = onCleanup(@() fclose(fileId));
fwrite(fileId, uint8('abc'), 'uint8');
clear cleanup;

expectedSHA256 = ...
    "BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD";
verifyWarningFree(testCase, @() ...
    sbso.internal.verifyFileIntegrity(filePath, 3, expectedSHA256));
end

function testSameLengthTamperingIsRejected(testCase)
filePath = [tempname, '.bin'];
addTeardown(testCase, @() delete(filePath));
fileId = fopen(filePath, 'wb');
verifyGreaterThanOrEqual(testCase, fileId, 0);
cleanup = onCleanup(@() fclose(fileId));
fwrite(fileId, uint8('abc'), 'uint8');
clear cleanup;

fileId = fopen(filePath, 'r+b');
verifyGreaterThanOrEqual(testCase, fileId, 0);
cleanup = onCleanup(@() fclose(fileId));
fseek(fileId, 2, 'bof');
fwrite(fileId, uint8('d'), 'uint8');
clear cleanup;

listing = dir(filePath);
verifyEqual(testCase, listing.bytes, 3);
expectedSHA256 = ...
    "BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD";
verifyError(testCase, @() ...
    sbso.internal.verifyFileIntegrity(filePath, 3, expectedSHA256), ...
    'SBSO:FileIntegrity:SHA256Mismatch');
end
