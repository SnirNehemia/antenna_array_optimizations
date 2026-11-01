function repository_root = setup_room_paths()
% ══════════════════════════════════════════════════════════════════
% SETUP_ROOM_PATHS
% Put this folder's dependencies on the MATLAB path.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   repository_root = SETUP_ROOM_PATHS()
%
%   Room-optimization reuses, unmodified:
%     MATLAB/antijam_clear  -- load_array / load_ffs_array (CST parsing, realized
%                              gain) and steering_vector (gate G3 cross-check);
%     MATLAB/matlab_utils   -- the .txt parser load_array calls.
%
%   Outputs:
%       repository_root : absolute path of the repository. Units: none.

here = fileparts(mfilename('fullpath'));
repository_root = fileparts(fileparts(here));
addpath(here, ...
        fullfile(repository_root, 'MATLAB', 'antijam_clear'), ...
        fullfile(repository_root, 'MATLAB', 'matlab_utils'));
end
