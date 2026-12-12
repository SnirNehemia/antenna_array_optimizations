function apply_app_icon(fig)
% ══════════════════════════════════════════════════════════════════
% APPLY_APP_ICON
% Set the app icon (MATLAB/assets/optimizer_app_icon.png) on a uifigure.
%
%   apply_app_icon(fig)
%
%   The uifigure Icon property exists from R2020b. On R2020a this does
%   nothing and the window keeps MATLAB's icon. A missing icon file gives a
%   warning, not an error: the icon is cosmetic and the app works without it.
%
%   Inputs:
%       fig : uifigure handle
%
%   Part of: Antenna Array Pattern Optimization Tool.
% ══════════════════════════════════════════════════════════════════

if ~isprop(fig, 'Icon')
    return;   % R2020a
end

% matlab_utils/ and assets/ are siblings under MATLAB/, from source and inside
% the compiled exe (mcc -a MATLAB/assets/optimizer_app_icon.png keeps that layout).
icon_path = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'assets', 'optimizer_app_icon.png');
if ~isfile(icon_path)
    warning('apply_app_icon:NotFound', 'App icon not found: %s', icon_path);
    return;
end
fig.Icon = icon_path;
end
