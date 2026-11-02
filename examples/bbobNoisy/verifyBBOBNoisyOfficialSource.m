function observedCommit = verifyBBOBNoisyOfficialSource( ...
        repositoryRoot, declaredCommit)
%VERIFYBBOBNOISYOFFICIALSOURCE Verify the source state for official execution.

repositoryRoot = localRepositoryRoot(repositoryRoot);
declaredCommit = localCommit(declaredCommit);

observedCommit = lower(string(localGitOutput( ...
    repositoryRoot, 'rev-parse --verify HEAD')));
if isempty(regexp(char(observedCommit), '^[0-9a-f]{40}$', 'once'))
    error('SBSO:BBOBNoisyTierC:SourceRevisionUnavailable', ...
        'Git did not return a full source revision for %s.', repositoryRoot);
end
if observedCommit ~= declaredCommit
    error('SBSO:BBOBNoisyTierC:SourceRevisionMismatch', ...
        'Declared SourceCommit %s does not match Git HEAD %s.', ...
        declaredCommit, observedCommit);
end

workingTreeStatus = localGitOutput( ...
    repositoryRoot, 'status --porcelain=v1 --untracked-files=all');
if strlength(string(workingTreeStatus)) > 0
    error('SBSO:BBOBNoisyTierC:DirtySourceTree', ...
        ['Official execution requires a clean source checkout with no ' ...
        'staged, tracked, or untracked changes.']);
end
end

function repositoryRoot = localRepositoryRoot(value)
if isstring(value) && isscalar(value)
    value = char(value);
end
if ~(ischar(value) && ~isempty(strtrim(value)) && isfolder(value))
    error('SBSO:BBOBNoisyTierC:InvalidSourceRepository', ...
        'repositoryRoot must identify an existing directory.');
end
repositoryRoot = char(java.io.File(value).getCanonicalPath());
end

function commit = localCommit(value)
if ischar(value)
    value = string(value);
end
if ~(isstring(value) && isscalar(value) && ...
        ~isempty(regexp(char(value), '^[0-9A-Fa-f]{40}$', 'once')))
    error('SBSO:BBOBNoisyTierC:InvalidSourceCommit', ...
        'SourceCommit must be a 40-character hexadecimal Git commit.');
end
commit = lower(value);
end

function output = localGitOutput(repositoryRoot, arguments)
command = sprintf('git -C "%s" %s', repositoryRoot, arguments);
[status, output] = system(command);
output = strtrim(output);
if status ~= 0
    error('SBSO:BBOBNoisyTierC:SourceRevisionUnavailable', ...
        'Could not verify Git source state for %s: %s', ...
        repositoryRoot, output);
end
end
