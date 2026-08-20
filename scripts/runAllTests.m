function results = runAllTests()
%RUNALLTESTS Run all SBSO unit and integration tests.
%   The tests are expected to use MATLAB's unit-testing framework.

    repoRoot = fileparts(fileparts(mfilename('fullpath')));
    srcPath = fullfile(repoRoot, 'src');
    testsPath = fullfile(repoRoot, 'tests');

    if ~isfolder(srcPath)
        error('SBSO:RunAllTests:MissingSourceFolder', ...
            'Source folder not found: %s', srcPath);
    end

    if ~isfolder(testsPath)
        error('SBSO:RunAllTests:MissingTestsFolder', ...
            'Tests folder not found: %s', testsPath);
    end

    addpath(srcPath);
    suite = testsuite(testsPath, 'IncludeSubfolders', true);
    results = run(suite);
    disp(table(results));
end
