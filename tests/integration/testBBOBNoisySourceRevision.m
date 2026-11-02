function tests = testBBOBNoisySourceRevision
%TESTBBOBNOISYSOURCEREVISION Verify official source-state checks.

tests = functiontests(localfunctions);
end

function setupOnce(testCase)
repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
originalPath = path();
addTeardown(testCase, @() path(originalPath));
addpath(fullfile(repoRoot, 'examples', 'bbobNoisy'));
end

function testCleanMatchingRepositoryIsAccepted(testCase)
[repositoryRoot, commit] = localCreateRepository(testCase);

observedCommit = verifyBBOBNoisyOfficialSource( ...
    repositoryRoot, commit);

verifyEqual(testCase, observedCommit, commit);
end

function testMismatchedRevisionIsRejected(testCase)
[repositoryRoot, commit] = localCreateRepository(testCase);
mismatchedCommit = repmat('0', 1, 40);
if commit == mismatchedCommit
    mismatchedCommit = repmat('1', 1, 40);
end

verifyError(testCase, @() verifyBBOBNoisyOfficialSource( ...
    repositoryRoot, mismatchedCommit), ...
    'SBSO:BBOBNoisyTierC:SourceRevisionMismatch');
end

function testDirtyTrackedAndUntrackedStateIsRejected(testCase)
[repositoryRoot, commit] = localCreateRepository(testCase);
trackedPath = fullfile(repositoryRoot, 'source.txt');
localWriteText(trackedPath, "modified source");

verifyError(testCase, @() verifyBBOBNoisyOfficialSource( ...
    repositoryRoot, commit), ...
    'SBSO:BBOBNoisyTierC:DirtySourceTree');

localGit(repositoryRoot, 'checkout -- source.txt');
localWriteText(fullfile(repositoryRoot, 'untracked.txt'), ...
    "untracked source");

verifyError(testCase, @() verifyBBOBNoisyOfficialSource( ...
    repositoryRoot, commit), ...
    'SBSO:BBOBNoisyTierC:DirtySourceTree');
end

function [repositoryRoot, commit] = localCreateRepository(testCase)
repositoryRoot = tempname();
mkdir(repositoryRoot);
addTeardown(testCase, @() localRemoveDirectory(repositoryRoot));

localGit(repositoryRoot, 'init --quiet');
localGit(repositoryRoot, 'config user.name "SBSO Test"');
localGit(repositoryRoot, 'config user.email "sbso-test@example.invalid"');
localWriteText(fullfile(repositoryRoot, 'source.txt'), "initial source");
localGit(repositoryRoot, 'add source.txt');
localGit(repositoryRoot, 'commit --quiet -m "Initial fixture"');
commit = lower(string(localGit(repositoryRoot, ...
    'rev-parse --verify HEAD')));
end

function output = localGit(repositoryRoot, arguments)
command = sprintf('git -C "%s" %s', repositoryRoot, arguments);
[status, output] = system(command);
output = strtrim(output);
assert(status == 0, 'Git fixture command failed: %s', output);
end

function localWriteText(filePath, contents)
fileId = fopen(filePath, 'wt');
assert(fileId >= 0, 'Could not create Git fixture file.');
cleanup = onCleanup(@() fclose(fileId));
fprintf(fileId, '%s\n', contents);
clear cleanup;
end

function localRemoveDirectory(directory)
if isfolder(directory)
    rmdir(directory, 's');
end
end
