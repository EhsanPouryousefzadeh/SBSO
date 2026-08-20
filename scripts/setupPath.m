function setupPath()
%SETUPPATH Add the SBSO toolbox source folder to the MATLAB path.
%   Run this function from anywhere inside the repository.

    repoRoot = fileparts(fileparts(mfilename('fullpath')));
    srcPath = fullfile(repoRoot, 'src');

    if ~isfolder(srcPath)
        error('SBSO:SetupPath:MissingSourceFolder', ...
            'Source folder not found: %s', srcPath);
    end

    addpath(srcPath);
    fprintf('Added SBSO source folder to MATLAB path:\n  %s\n', srcPath);
end
