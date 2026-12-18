function build_app()
% ══════════════════════════════════════════════════════════════════
% BUILD_APP
% Compile "Milestone 8/source/not_my_jam.m" into "Milestone 8/app/not_my_jam.exe".
%
% Part of: not_my_jam -- Milestone 8 delivery tooling (not shipped)
% ══════════════════════════════════════════════════════════════════
%
%   matlab -batch "cd docs/milestone8/tools; build_app"
%
%   Needs MATLAB R2026a with MATLAB Compiler and the Parallel Computing
%   Toolbox (the exe's pool). Builds into source/build (not shipped), copies
%   the exe to app/, and prints the Runtime products the exe declares, which
%   app/RUNTIME.md lists.

here = fileparts(mfilename('fullpath'));
package = fullfile(here, '..', '..', '..', 'Milestone 8');
source = fullfile(package, 'source');
build = fullfile(source, 'build');
if exist(build, 'dir')
    rmdir(build, 's');
end
mkdir(build);
addpath(genpath(source));
rmpath(build);
mcc('-m', fullfile(source, 'not_my_jam.m'), '-o', 'not_my_jam', '-d', build);
copyfile(fullfile(build, 'not_my_jam.exe'), fullfile(package, 'app', 'not_my_jam.exe'));
fprintf('Built %s\n', fullfile(package, 'app', 'not_my_jam.exe'));
fprintf('Runtime products: %s\n', strtrim(fileread(fullfile(build, 'requiredMCRProducts.txt'))));
end
