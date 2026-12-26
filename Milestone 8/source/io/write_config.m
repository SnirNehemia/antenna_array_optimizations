function write_config(config, file_path, source_folder)
% ══════════════════════════════════════════════════════════════════
% WRITE_CONFIG
% Write a configuration back to YAML, every key with the schema's comments.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   WRITE_CONFIG(config, file_path, source_folder)
%
%   The layout and comments are the shipped bench_config.yaml's, held below
%   as a template: write_config(read_config('bench_config.yaml'), ...)
%   reproduces that file exactly (tests/test_config checks it). Comments a
%   user added by hand are not kept.
%
%   PATHS. Relative folder paths are relative to the config file. When the
%   file is written to another folder than the one it was read from, they
%   are written as absolute paths so they still point at the same folders.
%
%   Inputs:
%       config        : struct as read_config returns it (the GUI edits this).
%       file_path     : where to write.
%       source_folder : the folder the config was read from (its relative
%                       paths' base).

% ────────────────────────── VALUES ────────────────────────────────

[target_folder, ~, ~] = fileparts(file_path);
if isempty(target_folder)
    target_folder = pwd;
end
same_folder = strcmpi(canonical(target_folder), canonical(source_folder));

arrays = config.arrays;
if isstruct(arrays)
    arrays = num2cell(arrays);
end
array_lines = {};
for k = 1:numel(arrays)
    a = arrays{k};
    array_lines = [array_lines, { ...
        sprintf('  - name: %s', text(a.name)), ...
        pad(sprintf('    folder: %s', folder_text(a.folder, same_folder, source_folder)), ...
            '# CST exports, one file per element (.txt or .ffs)'), ...
        pad(sprintf('    sweep_folder: %s', folder_text(a.sweep_folder, same_folder, source_folder)), ...
            '# CST frequency sweep in its own folder; null: the array folder is the sweep if it holds several frequencies, else a linear-phase band'), ...
        pad(sprintf('    component: %s', text(a.component)), ...
            '# polarization component read from the exports')}]; %#ok<AGROW>
end

g = config.geometry;
pair_lines = {};
if isempty(g.pairs)
    pairs_value = 'null';
else
    pairs_value = '';
    rows = g.pairs;
    if isnumeric(rows)
        rows = num2cell(rows, 2);
    end
    for p = 1:numel(rows)
        pair_lines{end + 1} = sprintf('    - %s', value(rows{p})); %#ok<AGROW>
    end
end

v = @(x) value(x);
lines = [{ ...
'# not_my_jam bench configuration. Every key is required; there are no defaults.'
'# Times are in microseconds; each must be a whole number of samples at link.sample_rate_mhz.'
'# Angles are in degrees, CST convention: theta from the z axis, phi from the x axis.'
'# Relative paths are relative to this file''s folder.'
''
'arrays:                             # one or more; the sweep shows one at a time'}.', ...
array_lines, {
pad(['carrier_hz: ' v(config.carrier_hz)], '# the channel''s centre frequency')
''
'geometry:'
sprintf('  signal: {theta_deg: %s, phi_deg: %s}', v(g.signal.theta_deg), v(g.signal.phi_deg))
sprintf('  jammer: {theta_deg: %s, phi_deg: %s}', v(g.jammer.theta_deg), v(g.jammer.phi_deg))
pad(['  pairs: ' pairs_value], '# sweep only. null: the pair above. Or a list of')
'                                    # [theta_s, phi_s, theta_j, phi_j]; each pair multiplies the run time'}.', ...
pair_lines, {
''
pad('link:', '# the protocol: OFDM packets with idle gaps between them')
pad(['  name: ' v(config.link.name)], '# a label; the numbers below are the link [validated: Wi-Fi 20 MHz (802.11a/g)]')
pad(['  sample_rate_mhz: ' v(config.link.sample_rate_mhz)], '# the receiver''s sample rate = the channel''s width [20]')
pad(['  fft_size: ' v(config.link.fft_size)], '# subcarrier spacing = sample rate / FFT size [64: 312.5 kHz]')
pad(['  cp_samples: ' v(config.link.cp_samples)], '# cyclic prefix; a symbol is fft_size + cp_samples samples [16: 4 us]')
pad(['  subcarriers: ' v(config.link.subcarriers)], '# used subcarriers [first, last] each side of DC [[1, 26]]')
pad(['  pilots: ' v(config.link.pilots)], '# pilot subcarriers, not scored; null: none [[-21, -7, 7, 21]]')
pad(['  modulation_order: ' v(config.link.modulation_order)], '# QAM order of the data subcarriers: 4, 16, 64, 256, 1024 [64]')
pad(['  data_symbols: ' v(config.link.data_symbols)], '# data symbols per packet, after 2 training symbols [20: 88 us]')
pad(['  gap_us: ' v(config.link.gap_us)], '# the simulated idle time before each packet; 0: a continuous link')
pad(['  min_idle_us: ' v(config.link.min_idle_us)], '# what the receiver is told: the guaranteed quiet time before each')
'                                    # packet. 0: continuous link, max SINR only. A positive multiple of'
'                                    # advanced.block_us. Larger than gap_us: warned (gap MVDR then learns signal)'
pad('  rate_table:', '# a packet carries the highest rate whose MER it meets [802.11a/g]')
pad(['    mer_db: ' v(config.link.rate_table.mer_db)], '# the MER thresholds, increasing')
pad(['    rate_mbps: ' v(config.link.rate_table.rate_mbps)], '# the rate at each threshold')
''
'power:'
pad(['  reference: ' v(config.power.reference)], '# what every SNR and JNR below refers to: single run, sweep, jammer map, SNR top.')
'                                    # port: one element port''s level, the element gain divided out; to compare algorithms.'
'                                    # isotropic: the same incoming signal for every array, as a 0 dBi antenna would'
'                                    # receive it; each array''s gain counts; to compare arrays'
pad(['  snr_port_db: ' v(config.power.snr_port_db)], '# signal power over the noise, as reference says (the name dates from port only)')
pad(['  jnr_port_db: ' v(config.power.jnr_port_db)], '# jammer power over the noise, likewise')
''
'jammer:'
pad(['  spectrum: ' v(config.jammer.spectrum)], '# cw | partial_band | barrage | chirp')
pad(['  cw_offset_mhz: ' v(config.jammer.cw_offset_mhz)], '# cw: the tone''s offset from the carrier, |offset| < half the sample rate; else null')
pad(['  band_mhz: ' v(config.jammer.band_mhz)], '# partial_band: [low, high] inside the channel (+-half the sample rate); else null')
pad(['  chirp_width_mhz: ' v(config.jammer.chirp_width_mhz)], '# chirp: the width the tone sweeps, centred on the carrier; may exceed the channel; else null')
pad(['  chirp_period_us: ' v(config.jammer.chirp_period_us)], '# chirp: the time one sweep takes, then it starts again; else null')
pad(['  period_us: ' v(config.jammer.period_us)], '# null: continuous. Else the pulse period')
pad(['  duty: ' v(config.jammer.duty)], '# pulsed: the on-time share, in (0, 1]; else null')
pad(['  phase_us: ' v(config.jammer.phase_us)], '# pulsed: start of the first pulse, or random (drawn per seed); else null')
pad(['  on_us: ' v(config.jammer.on_us)], '# switch-on time')
pad(['  off_us: ' v(config.jammer.off_us)], '# switch-off time; null: never')
''
'hardware:                           # the simulated hardware''s calibration errors (the truth)'
['  phase_rms_deg: ' v(config.hardware.phase_rms_deg)]
['  gain_rms_db: ' v(config.hardware.gain_rms_db)]
['  pattern_noise_db: ' v(config.hardware.pattern_noise_db)]
['  pattern_correlation_deg: ' v(config.hardware.pattern_correlation_deg)]
pad(['  build_seeds: ' v(config.hardware.build_seeds)], '# one simulated build per run seed (run k uses build k);')
'                                    # null when every error is 0; else as many as run.seeds'
''
'methods:'
['  gap_mvdr: ' v(config.methods.gap_mvdr)]
['  max_sinr: ' v(config.methods.max_sinr)]
'  max_sinr_loading:                 # also F1''s loading inside gap MVDR'
pad(['    source: ' v(config.methods.max_sinr_loading.source)], '# rule: from snr_top_db and the assumed errors; value: the number below')
pad(['    value: ' v(config.methods.max_sinr_loading.value)], '# source value: L in noise-floor units; else null')
pad(['    snr_top_db: ' v(config.methods.max_sinr_loading.snr_top_db)], '# the top of the link''s expected SNR range, as power.reference says')
'    assumed:                        # the errors the rule assumes (loading calculator); not the simulated ones'
['      phase_rms_deg: ' v(config.methods.max_sinr_loading.assumed.phase_rms_deg)]
['      gain_rms_db: ' v(config.methods.max_sinr_loading.assumed.gain_rms_db)]
['      pattern_noise_db: ' v(config.methods.max_sinr_loading.assumed.pattern_noise_db)]
pad(['      pattern_correlation_deg: ' v(config.methods.max_sinr_loading.assumed.pattern_correlation_deg)], ...
    '# used by the calculator''s Monte-Carlo check only')
''
'run:'
pad(['  seeds: ' v(config.run.seeds)], '# one run per seed per pair; the seeds of every study since September')
pad(['  settle_packets: ' v(config.run.settle_packets)], '# not scored; at least 3 / (1 - lambda) packets, else a warning')
['  scored_packets_min: ' v(config.run.scored_packets_min)]
pad(['  jammer_periods_min: ' v(config.run.jammer_periods_min)], '# scored packets cover at least this many pulse (or chirp) periods')
pad(['  packets_max: ' v(config.run.packets_max)], '# a run that would need more packets (settle + scored) is refused')
'                                    # before it starts; 1000 covers periods up to about 30 ms'
''
'sweep:'
pad(['  snr_port_db: ' v(config.sweep.snr_port_db)], '# dB, as power.reference says')
['  jnr_port_db: ' v(config.sweep.jnr_port_db)]
pad(['  loading: ' v(config.sweep.loading)], '# fixed: the loading above in every cell; rule: the rule at each cell''s SNR')
pad(['  workers: ' v(config.sweep.workers)], '# 0: a plain loop. More: a pool, when the Parallel Computing Toolbox is present')
''
'jammer_map:                         # the Jammer map tab: a jammer at every direction, the signal at geometry.signal'
pad(['  theta_deg: ' v(config.jammer_map.theta_deg)], '# the jammer''s theta range, [min, max]')
pad(['  phi_deg: ' v(config.jammer_map.phi_deg)], '# its phi range; at most 360 degrees (min + 360 is min again, counted once)')
pad(['  step_deg: ' v(config.jammer_map.step_deg)], '# one direction every step in theta and in phi')
pad(['  snr_db: ' v(config.jammer_map.snr_db)], '# the map''s own SNR, as power.reference says')
pad(['  jnr_db: ' v(config.jammer_map.jnr_db)], '# and its JNR')
''
'advanced:                           # [validated value]. Any other value flags every result'
pad(['  forgetting_lambda: ' v(config.advanced.forgetting_lambda)], '# [0.9] both methods'' memory, about 1/(1 - lambda) = 10 packets')
pad(['  block_us: ' v(config.advanced.block_us)], '# [4] gap MVDR''s detector block (80 samples at 20 MS/s: one Wi-Fi symbol)')
pad(['  quiet_threshold_db: ' v(config.advanced.quiet_threshold_db)], '# [3] a block is quiet within this of the quietest')
pad(['  gap_mvdr_loading: ' v(config.advanced.gap_mvdr_loading)], '# [1] gap MVDR''s diagonal loading, in noise-floor units')
pad(['  f1_threshold_db: ' v(config.advanced.f1_threshold_db)], '# [2] the per-packet check''s switch threshold, per block')
}.'];

% ────────────────────────── WRITE ─────────────────────────────────

handle = fopen(file_path, 'w');
if handle < 0
    error('write_config:Open', 'Cannot write the configuration to %s', file_path);
end
closer = onCleanup(@() fclose(handle));
fprintf(handle, '%s\n', lines{:});
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function line = pad(line, comment)
% The value, then its comment from column 37 (two spaces after a longer
% value), as in the shipped file.
COMMENT_COLUMN = 37;
line = [line, repmat(' ', 1, max(2, COMMENT_COLUMN - 1 - numel(line))), comment];
end

function out = value(x)
% A YAML scalar or inline list.
if isempty(x)
    out = 'null';
elseif islogical(x)
    names = {'false', 'true'};
    out = names{x + 1};
elseif ischar(x)
    out = text(x);
elseif isnumeric(x) && isscalar(x)
    out = number(x);
elseif isnumeric(x)
    parts = arrayfun(@number, x(:).', 'UniformOutput', false);
    out = ['[' strjoin(parts, ', ') ']'];
else
    error('write_config:Value', 'Cannot write a value of class %s.', class(x));
end
end

function out = number(x)
% The shorter of the plain and the exponent form that reads back exactly
% (2.4e9, not 2400000000; 20261104, not 2.0261104e7).
if ~isfinite(x)
    error('write_config:Value', 'Cannot write the non-finite number %g.', x);
end
for digits = 15:17                                % the fewest digits that read back exactly
    out = sprintf('%.*g', digits, x);
    if str2double(out) == x
        break
    end
end
out = regexprep(out, 'e\+?0*(\d)', 'e$1');
if x ~= 0 && x == round(x)
    exponent = floor(log10(abs(x)));
    if exponent >= 3
        candidate = sprintf('%se%d', sprintf('%.15g', x / 10 ^ exponent), exponent);
        if numel(candidate) < numel(out) && str2double(candidate) == x
            out = candidate;
        end
    end
end
end

function out = text(x)
% Quote a string the reader would otherwise misread.
if any(x == '#') || any(x == '''') || ~strcmp(strtrim(x), x) || any(strcmp(x, {'null', '~', 'true', 'false'})) ...
        || ~isnan(str2double(x)) || any(x(1) == '[{"')
    out = ['"' x '"'];
else
    out = x;
end
end

function out = folder_text(x, same_folder, source_folder)
if isempty(x)
    out = 'null';
    return;
end
if ~same_folder && isempty(regexp(x, '^([A-Za-z]:[\\/]|[\\/])', 'once'))
    x = canonical(fullfile(source_folder, x));
end
out = text(x);
end

function out = canonical(path)
out = full_path(path);                               % resolve "..": no Java in the compiled app
end
