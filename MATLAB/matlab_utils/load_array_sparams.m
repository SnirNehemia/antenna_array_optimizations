function sparams = load_array_sparams(patterns_dir, element_ports, pattern_frequency_hz, element_power_w, sparams_cfg)
% LOAD_ARRAY_SPARAMS  Find, read and check the S-parameter file of an array folder.
%
%   sparams = LOAD_ARRAY_SPARAMS(patterns_dir, element_ports, ...
%                                pattern_frequency_hz, element_power_w, sparams_cfg)
%
%   Looks for one Touchstone file (*.s<N>p or a literal *.snp) next to the element
%   patterns. Returns [] when there is none. Otherwise reads it (read_touchstone),
%   maps its ports onto the elements, checks that it fits the patterns, and
%   evaluates S at the pattern frequency. Every check that fails raises an error
%   with an identifier and a message that says what to fix; the tuner catches it
%   and disables the S-parameter features (tuner_sparams_plan.md D2/D3, WP4).
%
%   CHECKS, in order:
%     1. Exactly one S-parameter file in the folder.
%     2. sparams_cfg has every required key (CLAUDE.md rule 4).
%     3. Port count == element count (D2).
%     4. Port numbers: the file's "Ports:" list (CST comment) must equal the
%        elements' [N] numbers; without that list, the elements must be 1..N.
%        S is reordered to element order.
%     5. Pattern frequency: from the .ffs header, or sparams.pattern_frequency_hz
%        for .txt folders. It must lie inside the S band in the unit used
%        (header unit, or sparams.freq_unit_override) (D3).
%   Then S(f0) is linearly interpolated in Re/Im between the bracketing samples,
%   and, for .ffs folders, each element's Accepted/Stimulated power is compared
%   with 1 - |S_nn(f0)|^2 (consistency of patterns and S-parameters).
%
%   Inputs:
%       patterns_dir         : folder of the element patterns.
%       element_ports        : (N x 1) [N] numbers of the elements, in element order.
%       pattern_frequency_hz : scalar from the .ffs header, NaN for .txt.
%       element_power_w      : (N x 3) [radiated accepted stimulated] W; NaN for .txt.
%       sparams_cfg          : the config's 'sparams' struct ([] if absent).
%
%   Outputs:
%       sparams : [] (no file) or struct with fields
%           file, z0_ohm, header_unit, unit_used, port_ids_source
%           f_hz          (F x 1)      band [Hz]
%           S_band        (N x N x F)  S in ELEMENT order
%           f0_hz         scalar       pattern frequency [Hz]
%           S0            (N x N)      S at f0, element order
%           f0_bracket_hz (1 x 2)      samples f0 was interpolated between
%           consistency_db (N x 1)     10log10[(Pacc/Pstim) / (1-|Snn|^2)]; NaN for .txt
%           consistency_level          'ok' | 'minor' | 'warn' | 'n/a'
%           cfg                        the validated sparams_cfg
%
%   Part of: Antenna Array Pattern Optimization Tool (tuner S-parameter work, WP4).

REQUIRED_KEYS = {'freq_unit_override', 'pattern_frequency_hz', 'vswr_flag_threshold', ...
                 'flag_min_port_power_frac', 'consistency_minor_db', 'consistency_warn_db', ...
                 'sweep_theta_max_deg', 'sweep_theta_step_deg', 'sweep_phi_step_deg'};
NULLABLE_KEYS = {'freq_unit_override', 'pattern_frequency_hz'};

% ── 1. find the file ──
listing = dir(fullfile(patterns_dir, '*.s*p'));
keep = false(numel(listing), 1);
for k = 1:numel(listing)
    keep(k) = ~isempty(regexp(lower(listing(k).name), '\.s(\d+|n)p$', 'once'));
end
listing = listing(keep);
sparams = [];
if isempty(listing)
    return;
end
if numel(listing) > 1
    error('load_array_sparams:SeveralFiles', ...
        'Found %d S-parameter files in %s (%s). Keep exactly one per data folder.', ...
        numel(listing), patterns_dir, strjoin({listing.name}, ', '));
end
file = fullfile(listing(1).folder, listing(1).name);

% ── 2. config ──
if isempty(sparams_cfg) || ~isstruct(sparams_cfg)
    error('load_array_sparams:MissingKey', ...
        ['Found %s but the config has no ''sparams:'' section. Add it (see ' ...
         'MATLAB/scripts/matlab_config.yaml for the keys).'], listing(1).name);
end
for k = 1:numel(REQUIRED_KEYS)
    key = REQUIRED_KEYS{k};
    if ~isfield(sparams_cfg, key)
        error('load_array_sparams:MissingKey', ...
            'Required config key ''sparams.%s'' is missing (needed because %s is present).', ...
            key, listing(1).name);
    end
    if isempty(sparams_cfg.(key)) && ~ismember(key, NULLABLE_KEYS)
        error('load_array_sparams:MissingKey', 'Config key ''sparams.%s'' must have a value.', key);
    end
end

sp = read_touchstone(file, sparams_cfg.freq_unit_override);

% ── 3. port count ──
n_elements = numel(element_ports);
if sp.n_ports ~= n_elements
    error('load_array_sparams:PortCount', ...
        ['%s has %d ports but the folder has %d element patterns. The S-parameter ' ...
         'features need the full %d x %d matrix of the same array.'], ...
        listing(1).name, sp.n_ports, n_elements, n_elements, n_elements);
end

% ── 4. port numbers -> element order ──
element_ports = element_ports(:);
[found, location] = ismember(element_ports, sp.port_ids);
if ~all(found) || numel(unique(sp.port_ids)) ~= sp.n_ports
    if strcmp(sp.port_ids_source, 'comment')
        detail = 'its "Ports:" comment lists';
    else
        detail = 'it has no "Ports:" comment, so its ports are taken as';
    end
    error('load_array_sparams:PortMapping', ...
        ['Cannot match ports to elements: the element files are numbered [%s], but %s %s [%s].'], ...
        num2str(element_ports.'), listing(1).name, detail, num2str(sp.port_ids.'));
end
S_band = sp.S(location, location, :);

% ── 5. pattern frequency inside the band ──
if isnan(pattern_frequency_hz)
    if isempty(sparams_cfg.pattern_frequency_hz)
        error('load_array_sparams:MissingKey', ...
            ['The element patterns are .txt exports, which do not state their frequency. ' ...
             'Set ''sparams.pattern_frequency_hz'' in the config.']);
    end
    f0_hz = sparams_cfg.pattern_frequency_hz;
else
    f0_hz = pattern_frequency_hz;
end
f_hz = sp.f_hz;
if f0_hz < f_hz(1) || f0_hz > f_hz(end)
    if strcmp(sp.unit_used, sp.header_unit)
        hint = ['If the file''s unit label is wrong, set ''sparams.freq_unit_override'' ' ...
                '(Hz, kHz, MHz or GHz) in the config.'];
    else
        hint = ['If this file''s header unit is right, set ''sparams.freq_unit_override'' ' ...
                'to null in the config.'];
    end
    error('load_array_sparams:FrequencyOutOfBand', ...
        'The pattern frequency %s lies outside the S-parameter band %s .. %s (frequency unit %s, %s). %s', ...
        format_hz(f0_hz), format_hz(f_hz(1)), format_hz(f_hz(end)), sp.unit_used, ...
        unit_origin(sp), hint);
end

% ── S(f0): linear interpolation in Re/Im ──
upper_idx = find(f_hz >= f0_hz, 1);
if f_hz(upper_idx) == f0_hz
    S0 = S_band(:, :, upper_idx);
    bracket = [f0_hz f0_hz];
else
    lower_idx = upper_idx - 1;
    t = (f0_hz - f_hz(lower_idx)) / (f_hz(upper_idx) - f_hz(lower_idx));
    S0 = (1 - t) * S_band(:, :, lower_idx) + t * S_band(:, :, upper_idx);
    bracket = [f_hz(lower_idx) f_hz(upper_idx)];
end

% ── consistency with the .ffs power block ──
consistency_db = NaN(n_elements, 1);
level = 'n/a';
if ~any(isnan(element_power_w(:)))
    accepted_fraction  = element_power_w(:, 2) ./ element_power_w(:, 3);
    predicted_fraction = 1 - abs(diag(S0)) .^ 2;
    consistency_db = 10 * log10(accepted_fraction ./ predicted_fraction);
    worst = max(abs(consistency_db));
    if worst > sparams_cfg.consistency_warn_db
        level = 'warn';
    elseif worst > sparams_cfg.consistency_minor_db
        level = 'minor';
    else
        level = 'ok';
    end
end

sparams = struct();
sparams.file              = file;
sparams.z0_ohm            = sp.z0_ohm;
sparams.header_unit       = sp.header_unit;
sparams.unit_used         = sp.unit_used;
sparams.port_ids_source   = sp.port_ids_source;
sparams.f_hz              = f_hz;
sparams.S_band            = S_band;
sparams.f0_hz             = f0_hz;
sparams.S0                = S0;
sparams.f0_bracket_hz     = bracket;
sparams.consistency_db    = consistency_db;
sparams.consistency_level = level;
sparams.cfg               = sparams_cfg;
end


function s = format_hz(f)
if f >= 1e9
    s = sprintf('%.6g GHz', f / 1e9);
elseif f >= 1e6
    s = sprintf('%.6g MHz', f / 1e6);
elseif f >= 1e3
    s = sprintf('%.6g kHz', f / 1e3);
else
    s = sprintf('%.6g Hz', f);
end
end


function s = unit_origin(sp)
if strcmp(sp.unit_used, sp.header_unit)
    s = 'from the file header';
else
    s = sprintf('from sparams.freq_unit_override; the header says %s', sp.header_unit);
end
end
