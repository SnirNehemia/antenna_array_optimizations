function [problems, note, warnings] = check_array_files(array_cfg, carrier_hz, sample_rate_hz)
% ══════════════════════════════════════════════════════════════════
% CHECK_ARRAY_FILES
% Do an array's folder and sweep folder fit together? From the file names
% alone, so it is instant; nothing is loaded.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [problems, note, warnings] = CHECK_ARRAY_FILES(array_cfg, carrier_hz, sample_rate_hz)
%
%   THE TWO FOLDERS. folder holds every element at the carrier. The sweep
%   is every element at several frequencies, the carrier among them: in
%   the folder itself, or in a sweep_folder of its own. The checks:
%     - every file names its element, "[3]", and a sweep's its frequency;
%     - the folder holds the carrier, and only one of the two is a sweep;
%     - the sweep has 3 frequencies or more, the carrier among them, and
%       the folder's elements at every one.
%   array_load refuses each of these too, and also compares the patterns:
%   names cannot show that two folders hold different arrays with the same
%   number of elements.
%
%   Inputs:
%       array_cfg      : one of cfg.arrays (validate_config).
%       carrier_hz     : Units: Hz.
%       sample_rate_hz : the receiver's sample rate, for the band. Units: Hz.
%
%   Outputs:
%       problems : {cell} of text; loading this array would fail. {}: none.
%       note     : what was found, in words.
%       warnings : {cell} of text (the sweep narrower than the receiver's
%                  band: check_geometry refuses the run).

% ────────────────────────── CONSTANTS ─────────────────────────────

MIN_SWEEP_FREQUENCIES = 3;                               % as array_load
FREQUENCY_TOLERANCE_HZ = 1;
MHZ = 1e6;

problems = {};
warnings = {};
note = '';
at = @(hz) abs(hz - carrier_hz) <= FREQUENCY_TOLERANCE_HZ;

% ────────────────────────── THE FOLDER ────────────────────────────

[file_hz, element] = files_of(array_cfg.folder);
if isempty(file_hz)
    problems = {'folder has no .ffs or .txt files'};
    return
end
if any(isnan(element))
    problems = {sprintf('%d files in folder do not name their element, "[3]"', sum(isnan(element)))};
    return
end
named = unique(file_hz(~isnan(file_hz)));
is_sweep = numel(named) > 1;
if is_sweep && any(isnan(file_hz))
    problems{end + 1} = sprintf(['folder holds several frequencies, but %d of its files do not name theirs, ' ...
        '"(f=2400)"'], sum(isnan(file_hz)));
end
if ~isempty(named) && ~any(at(named))
    problems{end + 1} = sprintf('folder holds %s, not the carrier, %g MHz', span(named), carrier_hz / MHZ);
end
carrier_files = isnan(file_hz) | at(file_hz);
elements = unique(element(carrier_files));
note = sprintf('%d elements', numel(elements));

% ────────────────────────── THE SWEEP ─────────────────────────────

if isempty(array_cfg.sweep_folder)
    if ~is_sweep
        note = [note, '; no sweep (a linear-phase band)'];
        return
    end
    place = 'folder';
    where = 'in the folder';
elseif is_sweep && ~strcmpi(full_path(array_cfg.sweep_folder), full_path(array_cfg.folder))
    problems{end + 1} = sprintf(['folder already holds a sweep (%s) and a sweep folder is set too: clear the ' ...
        'sweep folder, or keep only the carrier''s files in folder'], span(named));
    return
else
    place = 'sweep folder';
    where = 'in the sweep folder';
    [file_hz, element] = files_of(array_cfg.sweep_folder);
    if isempty(file_hz)
        problems{end + 1} = 'sweep folder has no .ffs or .txt files';
        return
    end
    unnamed = isnan(file_hz) | isnan(element);
    if any(unnamed)
        problems{end + 1} = sprintf(['%d files in sweep folder do not name their frequency and element, ' ...
            '"(f=2400) [3]"'], sum(unnamed));
        return
    end
    named = unique(file_hz);
    if ~any(at(named))
        problems{end + 1} = sprintf('sweep folder holds %s, without the carrier, %g MHz', span(named), ...
                                    carrier_hz / MHZ);
    end
end
if numel(named) < MIN_SWEEP_FREQUENCIES
    problems{end + 1} = sprintf('%s holds %d frequencies; a sweep needs at least %d', place, numel(named), ...
                                MIN_SWEEP_FREQUENCIES);
end
for hz = named(:).'
    here = unique(element(file_hz == hz));
    if ~isequal(here, elements)
        problems{end + 1} = sprintf(['the elements do not match: %d at the carrier in folder (%s), %d at ' ...
            '%g MHz in %s (%s)'], numel(elements), list(elements), numel(here), hz / MHZ, place, list(here)); %#ok<AGROW>
        break                                            % one frequency names the fault
    end
end
note = sprintf('%s; sweep %s: %s', note, where, span(named));
half = sample_rate_hz / 2;
if isempty(problems) && (named(1) > carrier_hz - half + FREQUENCY_TOLERANCE_HZ || ...
                         named(end) < carrier_hz + half - FREQUENCY_TOLERANCE_HZ)
    warnings{end + 1} = sprintf('the sweep covers %s, less than the channel, %g to %g MHz: runs will be refused', ...
                                span(named), (carrier_hz - half) / MHZ, (carrier_hz + half) / MHZ);
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function [file_hz, element] = files_of(folder)
% Each export's frequency and element, from its name (NaN: not there).
[file_hz, listing] = folder_frequencies(folder);
element = nan(numel(listing), 1);
for n = 1:numel(listing)
    token = regexp(listing(n).name, '\[(\d+)\]', 'tokens', 'once');
    if ~isempty(token)
        element(n) = str2double(token{1});
    end
end
end

function text = span(hz)
% '2400 MHz', or '5 frequencies, 2390 to 2410 MHz'.
if numel(hz) == 1
    text = sprintf('%g MHz', hz / 1e6);
else
    text = sprintf('%d frequencies, %g to %g MHz', numel(hz), hz(1) / 1e6, hz(end) / 1e6);
end
end

function text = list(elements)
if isempty(elements)
    text = 'none';
elseif numel(elements) > 2 && all(diff(elements) == 1)
    text = sprintf('%d to %d', elements(1), elements(end));
else
    text = strjoin(arrayfun(@(e) sprintf('%d', e), elements(:).', 'UniformOutput', false), ', ');
end
end
