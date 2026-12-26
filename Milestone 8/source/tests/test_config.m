function checks = test_config(example_configs)
% ══════════════════════════════════════════════════════════════════
% TEST_CONFIG
% The configuration's contract, and the example arrays as loaded.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (tests)
% ══════════════════════════════════════════════════════════════════
%
%   checks = TEST_CONFIG(example_configs)
%
%   C1  The shipped bench_config.yaml and every example config validate.
%   C2  Every key is required: removing any one is an error naming it.
%   C3  A key the schema does not know is an error.
%   C4  Save and reload (write_config, read_config) gives the same
%       validated configuration, also when saved to another folder.
%   C5  The example arrays load as expected: elements, grid, the measured
%       band at -10 .. +10 MHz; the V/m export's assumed-power warning; the
%       linear band's fitted phase centres.
%   C6  The link presets: Wi-Fi 20 MHz through the configurable path is
%       wifi_numerology exactly (the validated link, no warning); 802.11n 40
%       MHz and 802.11ac 80 MHz have the standard's data and pilot
%       subcarriers, an 88 us packet, and are warned as not validated.
%   C7  A wrong link is an error naming its key: a sample rate that leaves
%       the block a fraction of a sample, a pilot outside the used
%       subcarriers, a rate table out of order or of unequal lengths, a
%       prefix longer than the FFT, a jammer outside the channel (and the
%       same offset accepted in a channel wide enough).
%   C8  One folder holding every frequency loads exactly as the two-folder
%       layout (the carrier's files as the pattern, the folder as the
%       sweep); a second sweep folder beside it, and a folder without the
%       carrier, are errors.
%   C9  The folder and the sweep folder checked against each other: by file
%       names (check_array_files), the example passes, and another array's
%       sweep, one frequency as a sweep, a wrong carrier and a narrow sweep
%       are each reported; two elements' files swapped pass by name and are
%       refused by the patterns (array_load).
%
%   C10 The chirp jammer: its two settings validate, a slow sweep lengthens
%       the run to cover jammer_periods_min sweeps; a setting missing, a
%       sweep too fast for the sample rate, another spectrum's setting left
%       in, and a chirp setting on another spectrum are errors naming it.
%
%   C11 power.reference: missing, the error names it and gives the line to
%       add; another value, or the setting it replaced, is an error saying
%       so; both values survive a save and a reload, and write_config gives
%       the shipped file's text exactly.
%
%   Inputs:
%       example_configs : cell of config paths, one per example array.
%
%   Outputs:
%       checks : struct array (name, ok, detail, skipped).

checks = struct('name', {}, 'ok', {}, 'detail', {}, 'skipped', {});
source = fileparts(fileparts(mfilename('fullpath')));

% ── C1 ──
shipped = fullfile(source, 'bench_config.yaml');
raw = read_config(shipped);
if exist(fullfile(source, raw.arrays{1}.folder), 'dir')
    [~, warnings] = validate_config(raw, source);
    checks(end + 1) = check('C1 the shipped config validates', isempty(warnings), ...
        sprintf('%d warnings', numel(warnings)));
else
    checks(end + 1) = skip('C1 the shipped config validates', ...
        sprintf('its example array %s is not beside the source (a development checkout)', raw.arrays{1}.folder));
end
for k = 1:numel(example_configs)
    [~, warnings] = validate_config(read_config(example_configs{k}), fileparts(example_configs{k}));
    [~, name] = fileparts(example_configs{k});
    checks(end + 1) = check(sprintf('C1 example config %s validates', name), isempty(warnings), ...
        sprintf('%d warnings', numel(warnings))); %#ok<AGROW>
end

% ── C2: every key required ──
raw = read_config(example_configs{1});
folder = fileparts(example_configs{1});
paths = key_paths(raw, {});
missed = {};
for p = 1:numel(paths)
    edited = remove_key(raw, paths{p});
    message = '';
    identifier = '';
    try
        validate_config(edited, folder);
    catch err
        message = err.message;
        identifier = err.identifier;
    end
    if ~strcmp(identifier, 'validate_config:Missing') || isempty(strfind(message, paths{p}{end})) %#ok<STREMP>
        missed{end + 1} = strjoin(paths{p}, '.'); %#ok<AGROW>
    end
end
checks(end + 1) = check('C2 every key is required, and its error names it', isempty(missed), ...
    sprintf('%d keys removed one at a time; not named: %s', numel(paths), strjoin(missed, ', ')));

% ── C3: unknown keys ──
edited = raw;
edited.jammer.duty_cycle = 0.5;
identifier = '';
try
    validate_config(edited, folder);
catch err
    identifier = err.identifier;
end
checks(end + 1) = check('C3 an unknown key is an error', strcmp(identifier, 'validate_config:Unknown'), ...
    'jammer.duty_cycle');

% ── C4: save and reload ──
cfg = validate_config(raw, folder);
other = tempname;
mkdir(other);
cleanup = onCleanup(@() rmdir(other, 's'));
same_folder = fullfile(other, 'copy.yaml');
write_config(raw, same_folder, folder);
reloaded = validate_config(read_config(same_folder), other);
checks(end + 1) = check('C4 save to another folder and reload: the same configuration', ...
    isequaln(reloaded, cfg), 'paths written absolute');
clear cleanup

% ── C5: the example arrays ──
for k = 1:numel(example_configs)
    cfg = validate_config(read_config(example_configs{k}), fileparts(example_configs{k}));
    a = cfg.arrays(1);
    model = array_load(a, cfg.carrier_hz);
    grid_ok = numel(model.theta_deg) == 181 && numel(model.phi_deg) == 360 && ...
              isequal(size(model.element_patterns), [model.n_elements, 181, 360]) && ...
              all(isfinite(model.element_patterns(:)));
    band_ok = strcmp(model.band, 'measured') && abs(model.sweep_offsets_hz(1) + 10e6) < 1 && ...
              abs(model.sweep_offsets_hz(end) - 10e6) < 1;
    linear_cfg = a;
    linear_cfg.sweep_folder = '';
    linear = array_load(linear_cfg, cfg.carrier_hz);
    centres_ok = all(isfinite(linear.phase_centres_wavelengths(:))) && ...
                 all(linear.phase_centre_coherence > 0 & linear.phase_centre_coherence <= 1 + 1e-9);
    checks(end + 1) = check(sprintf('C5 %s loads', a.name), grid_ok && band_ok && centres_ok, ...
        sprintf(['%d elements, grid %d x %d, sweep %.0f..%.0f MHz from the carrier; linear band: ' ...
        'phase-centre coherence %.3f..%.3f; %d load warnings'], model.n_elements, numel(model.theta_deg), ...
        numel(model.phi_deg), model.sweep_offsets_hz(1) / 1e6, model.sweep_offsets_hz(end) / 1e6, ...
        min(linear.phase_centre_coherence), max(linear.phase_centre_coherence), numel(model.warnings))); %#ok<AGROW>
end

% ── C6 ──
presets = link_presets();
expected = [48, 4; 108, 6; 234, 8];                      % data and pilot subcarriers
details = {};
ok = numel(presets) == 3;
for k = 1:numel(presets)
    raw = with_link(read_config(example_configs{1}), presets(k));
    [cfg, warnings] = validate_config(raw, fileparts(example_configs{1}));
    ofdm = ofdm_numerology(cfg.link);
    packet_us = ofdm.packet_length / cfg.link.samples_per_us;
    ok = ok && numel(ofdm.data_bins) == expected(k, 1) && numel(ofdm.pilot_bins) == expected(k, 2) && ...
         abs(packet_us - 88) < 1e-9 && cfg.link.validated == (k == 1) && numel(warnings) == (k > 1);
    if k == 1
        ok = ok && isequal(ofdm, wifi_numerology(cfg.link.modulation_order, cfg.link.data_symbols));
    end
    details{end + 1} = sprintf('%s: %d data + %d pilots, %.0f us packet, top rate %g Mb/s, validated %d', ...
        presets(k).name, numel(ofdm.data_bins), numel(ofdm.pilot_bins), packet_us, ...
        presets(k).rate_table.rate_mbps(end), cfg.link.validated); %#ok<AGROW>
end
checks(end + 1) = check('C6 the link presets', ok, strjoin(details, '; '));

% ── C7 ──
wide = presets(2);
cases = {'link.sample_rate_mhz', 15.36, 'advanced.block_us'; ...
         'link.pilots', [-21, -7, 7, 30], 'link.pilots'; ...
         'link.rate_table.mer_db', [5, 8, 8, 13, 16, 19, 22, 25], 'link.rate_table.mer_db'; ...
         'link.rate_table.rate_mbps', [6, 9, 12], 'link.rate_table.rate_mbps'; ...
         'link.cp_samples', 64, 'link.cp_samples'; ...
         'link.subcarriers', [1, 32], 'link.subcarriers'; ...
         'jammer.cw_offset_mhz', 12, 'jammer.cw_offset_mhz'};
missed = {};
for c = 1:size(cases, 1)
    try
        case_config(example_configs{1}, cases(c, 1:2));
        missed{end + 1} = [cases{c, 1}, ' (accepted)']; %#ok<AGROW>
    catch err
        if ~contains(err.message, ['''', cases{c, 3}, ''''])
            missed{end + 1} = [cases{c, 1}, ': ', err.message]; %#ok<AGROW>
        end
    end
end
raw = with_link(read_config(example_configs{1}), wide);
raw.jammer.cw_offset_mhz = 12;
try
    validate_config(raw, fileparts(example_configs{1}));
catch err
    missed{end + 1} = ['12 MHz in a 40 MHz channel: ', err.message];
end
checks(end + 1) = check('C7 a wrong link is an error naming its key', isempty(missed), ...
    sprintf('%d cases; wrong: %s', size(cases, 1) + 1, strjoin(missed, ' | ')));

% ── C8: one folder ──
details = {};
ok = true;
for k = 1:numel(example_configs)
    cfg = validate_config(read_config(example_configs{k}), fileparts(example_configs{k}));
    two = cfg.arrays(1);
    one = two;
    one.folder = two.sweep_folder;
    one.sweep_folder = '';
    a = array_load(two, cfg.carrier_hz);
    b = array_load(one, cfg.carrier_hz);
    same = isequal(a.element_patterns, b.element_patterns) && isequal(a.sweep_patterns, b.sweep_patterns) && ...
           isequal(a.sweep_offsets_hz, b.sweep_offsets_hz) && strcmp(b.band, 'measured') && ...
           strcmp(b.band_source, 'array folder') && strcmp(a.band_source, 'sweep folder');
    ok = ok && same;
    details{end + 1} = sprintf('%s: identical %d', two.name, same); %#ok<AGROW>
end
refused = {};
second = one;
second.sweep_folder = two.folder;                      % a sweep folder beside a folder that is one
refused{end + 1} = load_error(second, cfg.carrier_hz);
refused{end + 1} = load_error(one, cfg.carrier_hz + 15e6);   % the carrier not among its files
ok = ok && isequal(refused, {'array_load:TwoSweeps', 'array_load:FolderCarrier'});
checks(end + 1) = check('C8 one folder holding every frequency', ok, ...
    sprintf('%s; refused: %s', strjoin(details, ', '), strjoin(refused, ', ')));

% ── C9: do the two folders match? ──
cfg = validate_config(read_config(example_configs{1}), fileparts(example_configs{1}));
for k = 2:numel(example_configs)                       % the first config of another array
    other = validate_config(read_config(example_configs{k}), fileparts(example_configs{k}));
    if ~strcmp(other.arrays(1).name, cfg.arrays(1).name)
        break
    end
end
base = cfg.arrays(1);
fs = cfg.link.sample_rate_hz;
[clean, ~, no_warnings] = check_array_files(base, cfg.carrier_hz, fs);
mixed = base;
mixed.sweep_folder = other.arrays(1).sweep_folder;     % another array's sweep: 6 elements, not 8
single = base;
single.sweep_folder = base.folder;
found = [check_array_files(mixed, cfg.carrier_hz, fs), check_array_files(single, cfg.carrier_hz, fs), ...
         check_array_files(base, cfg.carrier_hz + 15e6, fs)];
[wide, ~, narrow] = check_array_files(base, cfg.carrier_hz, 2 * fs);
swapped = base;
swapped.folder = tempname;
copyfile(base.folder, swapped.folder);
cleanup = onCleanup(@() rmdir(swapped.folder, 's'));
listing = dir(fullfile(swapped.folder, '*.ffs'));
files = fullfile(swapped.folder, {listing(1:2).name});
movefile(files{1}, [files{1}, '.tmp']);
movefile(files{2}, files{1});
movefile([files{1}, '.tmp'], files{2});
by_name = check_array_files(swapped, cfg.carrier_hz, fs);
by_pattern = load_error(swapped, cfg.carrier_hz);
ok = isempty(clean) && isempty(no_warnings) && any(contains(found, 'elements do not match')) && ...
     any(contains(found, 'needs at least 3')) && any(contains(found, 'not the carrier')) && isempty(wide) && ...
     numel(narrow) == 1 && isempty(by_name) && strcmp(by_pattern, 'array_load:NotTheSameArray');
checks(end + 1) = check('C9 the folder against the sweep folder: by names, then by patterns', ok, ...
    sprintf('%s; swapped elements: %s', strjoin(found, ' | '), by_pattern));
clear cleanup

% ── C10: the chirp jammer ──
chirp = {'jammer.spectrum', 'chirp', 'jammer.cw_offset_mhz', [], 'jammer.band_mhz', [], ...
         'jammer.chirp_width_mhz', 20, 'jammer.chirp_period_us', 9};
cfg = case_config(example_configs{1}, chirp);
slow = case_config(example_configs{1}, [chirp, {'jammer.chirp_period_us', 10000}]);
step = slow.link.step_samples;
ok = isequal(cfg.jammer.spec_hz, [-10e6, 10e6]) && cfg.jammer.chirp_period_samples == 180 && ...
     slow.run.n_scored == slow.run.jammer_periods_min * ceil(200000 / step);
cases = {'jammer.chirp_width_mhz', [chirp, {'jammer.chirp_width_mhz', []}]; ...
         'jammer.chirp_period_us', [chirp, {'jammer.chirp_period_us', []}]; ...
         'jammer.chirp_period_us', [chirp, {'jammer.chirp_width_mhz', 100, 'jammer.chirp_period_us', 1}]; ...
         'jammer.cw_offset_mhz', [chirp, {'jammer.cw_offset_mhz', 1}]; ...
         'jammer.chirp_width_mhz', {'jammer.chirp_width_mhz', 20}};
wrong = {};
for c = 1:size(cases, 1)
    message = 'accepted';
    try
        case_config(example_configs{1}, cases{c, 2});
    catch err
        message = err.message;
    end
    if ~contains(message, cases{c, 1})
        wrong{end + 1} = sprintf('%s: %s', cases{c, 1}, message); %#ok<AGROW>
    end
end
checks(end + 1) = check('C10 the chirp jammer''s settings, and their mistakes named', ok && isempty(wrong), ...
    sprintf('%d scored packets for a 10 ms sweep; %d mistakes; wrong: %s', slow.run.n_scored, size(cases, 1), ...
    strjoin(wrong, ' | ')));

% ── C11 ──
raw = read_config(shipped);
folder = fileparts(example_configs{1});
good = read_config(example_configs{1});
old = good;
old.power = rmfield(old.power, 'reference');
other = good;
other.power.reference = 'element';
replaced = good;
replaced.jammer_map.element_gain = 'real';
cases = {old, 'reference: port'; other, 'power.reference'; replaced, 'replaced by power.reference'};
said = cell(1, size(cases, 1));
for k = 1:size(cases, 1)
    said{k} = '(accepted)';
    try
        validate_config(cases{k, 1}, folder);
    catch err
        said{k} = err.message;
    end
end
named = all(cellfun(@(text, words) contains(text, words) && contains(text, 'power.reference'), said, cases(:, 2).'));
kept = true;
other_folder = tempname;
mkdir(other_folder);
cleanup = onCleanup(@() rmdir(other_folder, 's'));
for reference = {'port', 'isotropic'}
    good.power.reference = reference{1};
    copy = fullfile(other_folder, [reference{1}, '.yaml']);
    write_config(good, copy, folder);
    kept = kept && strcmp(validate_config(read_config(copy), other_folder).power.reference, reference{1});
end
copy = fullfile(source, 'test_config_copy.yaml');         % beside it: the paths stay relative
write_config(raw, copy, source);
plain_text = @(file) strrep(fileread(file), char(13), '');
same_text = strcmp(plain_text(copy), plain_text(shipped));
delete(copy);
clear cleanup
checks(end + 1) = check('C11 power.reference: required, two values, written back; the shipped text reproduced', ...
    named && kept && same_text && strcmp(raw.power.reference, 'port'), sprintf(['errors named %d, kept %d, text the ' ...
    'same %d; "%s"'], named, kept, same_text, said{1}));
end

function identifier = load_error(array_cfg, carrier_hz)
% The identifier of the error array_load raises, or 'accepted'.
identifier = 'accepted';
try
    array_load(array_cfg, carrier_hz);
catch err
    identifier = err.identifier;
end
end

function raw = with_link(raw, preset)
% The configuration with a preset's protocol (its other link keys as set).
for f = fieldnames(preset).'
    raw.link.(f{1}) = preset.(f{1});
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function paths = key_paths(s, prefix)
% Every key of the raw config as a path (cell of names); list items by index.
paths = {};
names = fieldnames(s);
for k = 1:numel(names)
    path = [prefix, names(k)];
    paths{end + 1} = path; %#ok<AGROW>
    value = s.(names{k});
    if isstruct(value) && isscalar(value)
        paths = [paths, key_paths(value, path)]; %#ok<AGROW>
    elseif iscell(value)
        for i = 1:numel(value)
            if isstruct(value{i})
                paths = [paths, key_paths(value{i}, [path, {sprintf('#%d', i)}])]; %#ok<AGROW>
            end
        end
    end
end
paths = paths(~cellfun(@(p) strncmp(p{end}, '#', 1), paths));
end

function s = remove_key(s, path)
if numel(path) == 1
    s = rmfield(s, path{1});
elseif strncmp(path{2}, '#', 1)
    i = str2double(path{2}(2:end));
    s.(path{1}){i} = remove_key(s.(path{1}){i}, path(3:end));
else
    s.(path{1}) = remove_key(s.(path{1}), path(2:end));
end
end

function c = check(name, ok, detail)
c = struct('name', name, 'ok', logical(ok), 'detail', detail, 'skipped', false);
end

function c = skip(name, detail)
c = struct('name', name, 'ok', true, 'detail', detail, 'skipped', true);
end
