function out = full_path(path)
% ══════════════════════════════════════════════════════════════════
% FULL_PATH
% An absolute path with "." and ".." resolved, in plain MATLAB.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   out = FULL_PATH(path)
%
%   A relative path is taken from the current folder. Separators become
%   the system's; the letters' case is kept. The path need not exist. No
%   Java (the compiled app runs without it).
%
%   Inputs:
%       path : a file or folder path, absolute or relative.
%
%   Outputs:
%       out : the absolute path.

path = char(path);
if isempty(regexp(path, '^([A-Za-z]:[\\/]|[\\/])', 'once'))
    path = fullfile(pwd, path);
end
parts = regexp(path, '[\\/]+', 'split');
if ~isempty(regexp(path, '^[\\/]{2}[^\\/]', 'once'))            % \\server\share\...
    root = [filesep, filesep, parts{3}, filesep, parts{4}];
    parts = parts(5:end);
elseif ~isempty(regexp(path, '^[A-Za-z]:', 'once'))             % C:\...
    root = parts{1};
    parts = parts(2:end);
else                                                            % /...
    root = '';
    parts = parts(2:end);
end
kept = {};
for k = 1:numel(parts)
    switch parts{k}
        case {'', '.'}
        case '..'
            if ~isempty(kept)
                kept(end) = [];
            end
        otherwise
            kept{end + 1} = parts{k}; %#ok<AGROW>
    end
end
out = [root, filesep, strjoin(kept, filesep)];
end
