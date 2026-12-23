function [file_hz, listing] = folder_frequencies(folder)
% ══════════════════════════════════════════════════════════════════
% FOLDER_FREQUENCIES
% The frequency of each CST export in a folder, read from its file name.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [file_hz, listing] = FOLDER_FREQUENCIES(folder)
%
%   CST names its exports with the frequency in MHz in "(f=...)":
%       farfield_source_(f=2390)_[3].ffs
%       farfield (f=2390) [3]__name.txt
%   A folder whose files name more than one frequency holds a sweep
%   (array_load then takes the carrier's files for the pattern). Only the
%   names are read, so this is quick.
%
%   Inputs:
%       folder : an existing folder.
%
%   Outputs:
%       file_hz : (n x 1) each export's frequency, NaN when its name has none.
%                 Units: Hz.
%       listing : (n x 1) dir() entries of the .ffs and .txt files, in the
%                 order of file_hz.

% ────────────────────────── CONSTANTS ─────────────────────────────

FREQUENCY_IN_NAME = '\(f=([0-9.]+)\)';   % MHz
MHZ = 1e6;

% ────────────────────────── THE FILES ─────────────────────────────

listing = [dir(fullfile(folder, '*.ffs')); dir(fullfile(folder, '*.txt'))];
file_hz = nan(numel(listing), 1);
for n = 1:numel(listing)
    token = regexp(listing(n).name, FREQUENCY_IN_NAME, 'tokens', 'once');
    if ~isempty(token)
        file_hz(n) = str2double(token{1}) * MHZ;
    end
end
end
