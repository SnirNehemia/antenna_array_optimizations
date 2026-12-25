function [runs, design] = sync_load(name)
% ══════════════════════════════════════════════════════════════════
% SYNC_LOAD
% [SYNC] One study's shards together, in case order.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   [runs, design] = SYNC_LOAD(name)            % 'study1_timing', ...

folder = fullfile(fileparts(mfilename('fullpath')), 'results');
files = dir(fullfile(folder, [name, '_*_of_*.mat']));
files = files(~contains({files.name}, 'trial'));
if isempty(files)
    error('sync_load:None', 'No results of %s.', name);
end
runs = [];
for k = 1:numel(files)
    part = load(fullfile(folder, files(k).name));
    runs = [runs, part.runs]; %#ok<AGROW>
end
design = part.design;
[~, order] = unique([runs.index]);
if numel(order) ~= numel(runs)
    error('sync_load:Twice', 'Some cases are there twice.');
end
runs = runs(order);
end
