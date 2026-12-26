function [cfg, warnings] = validate_config(config, config_folder)
% ══════════════════════════════════════════════════════════════════
% VALIDATE_CONFIG
% Check a configuration read by read_config against the bench's schema and
% turn it into the numbers the bench uses (samples, Hz, matrices).
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [cfg, warnings] = VALIDATE_CONFIG(config, config_folder)
%
%   EVERY KEY IS REQUIRED, and a key the schema does not know is an error
%   too, so a typo cannot be silently ignored. null is a value with a stated
%   meaning (no sweep folder, a continuous jammer, ...), never "use a
%   default". Every error names the key and the rule it broke.
%
%   WARNINGS, NOT ERRORS (the bench runs and every result carries them):
%     - a link other than the validated Wi-Fi 20 MHz one (cfg.link.validated
%       false);
%     - a minimum idle time longer than the simulated gap (gap MVDR then
%       learns signal);
%     - a continuous link (min_idle_us 0) with gap MVDR enabled: it is not run;
%     - an advanced value other than the validated one (cfg.validated false);
%     - a settle shorter than three memory lengths, 3 / (1 - lambda);
%     - a switch-on time outside the scored packets.
%   The checks that need the array (illumination, guard sector, the sweep's
%   band) are check_geometry's, run once the array is loaded.
%
%   Inputs:
%       config        : struct from read_config.
%       config_folder : folder of the config file; relative paths in it are
%                       relative to this folder.
%
%   Outputs:
%       cfg      : struct, the schema's sections with times in samples (at the
%                  link's sample rate), frequencies in Hz, angles in degrees
%                  (phi in [0, 360)), plus derived fields: link.sample_rate_hz,
%                  link.samples_per_us, link.packet_samples, link.step_samples,
%                  link.validated, run.n_scored, run.n_steps, validated.
%       warnings : {cell} of text.

% ────────────────────────── CONSTANTS ─────────────────────────────

% The values every stated result was measured at (plan §8, interface #20).
VALIDATED = struct('forgetting_lambda', 0.9, 'block_us', 4, 'quiet_threshold_db', 3, ...
                   'gap_mvdr_loading', 1, 'f1_threshold_db', 2);
QAM_ORDERS = [4, 16, 64, 256, 1024];
SETTLE_MEMORY_LENGTHS = 3;             % settle >= 3 / (1 - lambda) packets
CHIRP_CROSSING_SAMPLES = 10;           % a faster sweep is not a sweep at this sample rate

% ────────────────────────── TOP LEVEL ─────────────────────────────

warnings = {};
require_struct(config, 'the configuration');
require_keys(config, '', {'arrays', 'carrier_hz', 'geometry', 'link', 'power', 'jammer', ...
                          'hardware', 'methods', 'run', 'sweep', 'jammer_map', 'advanced'});
cfg = struct();

% ────────────────────────── ARRAYS ────────────────────────────────

arrays = config.arrays;
if isstruct(arrays) && isscalar(arrays)
    arrays = {arrays};
end
if ~iscell(arrays) || isempty(arrays)
    fail('arrays', 'must be a list of one or more arrays ("- name: ...")');
end
cfg.arrays = struct('name', {}, 'folder', {}, 'sweep_folder', {}, 'component', {});
for k = 1:numel(arrays)
    path = sprintf('arrays[%d]', k);
    require_struct(arrays{k}, path);
    require_keys(arrays{k}, path, {'name', 'folder', 'sweep_folder', 'component'});
    entry.name = text_value(arrays{k}.name, [path '.name']);
    entry.folder = existing_folder(arrays{k}.folder, [path '.folder'], config_folder);
    if isempty(arrays{k}.sweep_folder)
        entry.sweep_folder = '';
    else
        entry.sweep_folder = existing_folder(arrays{k}.sweep_folder, [path '.sweep_folder'], config_folder);
    end
    entry.component = one_of(arrays{k}.component, [path '.component'], {'Copol', 'Cross', 'Theta', 'Phi'});
    if any(strcmp({cfg.arrays.name}, entry.name))
        fail([path '.name'], sprintf('"%s" is used by two arrays; names must be unique', entry.name));
    end
    cfg.arrays(k) = entry;
end
cfg.carrier_hz = number(config.carrier_hz, 'carrier_hz', @(x) x > 0, 'a positive frequency in Hz');

% ────────────────────────── LINK: THE PROTOCOL (every time below) ─

l = config.link;
require_keys(l, 'link', {'name', 'sample_rate_mhz', 'fft_size', 'cp_samples', 'subcarriers', 'pilots', ...
                         'modulation_order', 'data_symbols', 'gap_us', 'min_idle_us', 'rate_table'});
cfg.link.name = text_value(l.name, 'link.name');
cfg.link.sample_rate_hz = 1e6 * number(l.sample_rate_mhz, 'link.sample_rate_mhz', @(x) x > 0, ...
                                       'a positive rate in MHz');
per_us = cfg.link.sample_rate_hz / 1e6;
cfg.link.samples_per_us = per_us;
half_band_mhz = per_us / 2;                        % the channel is the sample rate wide
cfg.link.fft_size = integer(l.fft_size, 'link.fft_size', 8);
cfg.link.cp_samples = integer(l.cp_samples, 'link.cp_samples', 0);
if cfg.link.cp_samples >= cfg.link.fft_size
    fail('link.cp_samples', sprintf('must be shorter than link.fft_size (%d)', cfg.link.fft_size));
end
sub = l.subcarriers;
if ~(isnumeric(sub) && numel(sub) == 2 && all(sub == round(sub)) && sub(1) >= 1 && sub(1) <= sub(2) ...
     && sub(2) < cfg.link.fft_size / 2)
    fail('link.subcarriers', sprintf(['must be [first, last], whole numbers with 1 <= first <= last < ' ...
         'fft_size / 2 (%d): the used subcarriers -last..-first and first..last'], cfg.link.fft_size / 2));
end
cfg.link.subcarriers = double(sub(:).');
used = [-sub(2):-sub(1), sub(1):sub(2)];
pilots = l.pilots;
if isempty(pilots)
    pilots = zeros(1, 0);
end
if ~(isnumeric(pilots) && all(ismember(pilots, used)) && numel(unique(pilots)) == numel(pilots))
    fail('link.pilots', 'must be null or a list of distinct used subcarriers (see link.subcarriers)');
end
if numel(pilots) >= numel(used)
    fail('link.pilots', 'leave at least one used subcarrier for data');
end
cfg.link.pilots = sort(double(pilots(:).'));
cfg.link.modulation_order = number(l.modulation_order, 'link.modulation_order', ...
                                   @(x) any(x == QAM_ORDERS), '4, 16, 64, 256 or 1024');
cfg.link.data_symbols = integer(l.data_symbols, 'link.data_symbols', 1);
rates = l.rate_table;
require_keys(rates, 'link.rate_table', {'mer_db', 'rate_mbps'});
mer_list = number_list(rates.mer_db, 'link.rate_table.mer_db');
rate_list = number_list(rates.rate_mbps, 'link.rate_table.rate_mbps');
if any(diff(mer_list) <= 0)
    fail('link.rate_table.mer_db', 'must increase from one rate to the next');
end
if numel(rate_list) ~= numel(mer_list)
    fail('link.rate_table.rate_mbps', sprintf('must hold one rate per MER threshold (%d)', numel(mer_list)));
end
if any(rate_list <= 0) || any(diff(rate_list) <= 0)
    fail('link.rate_table.rate_mbps', 'must be positive and increase from one rate to the next');
end
cfg.link.rate_table = struct('mer_db', mer_list, 'rate_mbps', rate_list);
reference = link_presets();
reference = reference(1);                          % the validated link: every study's
cfg.link.validated = per_us == reference.sample_rate_mhz && cfg.link.fft_size == reference.fft_size && ...
    cfg.link.cp_samples == reference.cp_samples && isequal(cfg.link.subcarriers, reference.subcarriers) && ...
    isequal(cfg.link.pilots, reference.pilots) && isequal(cfg.link.rate_table, reference.rate_table);
if ~cfg.link.validated
    warnings{end + 1} = sprintf(['The link (%s) is not the validated %s: the methods run unchanged, but no ' ...
        'study has validated their results on it.'], cfg.link.name, reference.name);
end

% ────────────────────────── ADVANCED (needed below) ───────────────

a = config.advanced;
require_keys(a, 'advanced', fieldnames(VALIDATED).');
cfg.advanced.lambda = number(a.forgetting_lambda, 'advanced.forgetting_lambda', ...
                             @(x) x > 0 && x < 1, 'in (0, 1)');
block_us = number(a.block_us, 'advanced.block_us', @(x) x > 0, 'positive');
cfg.advanced.block_samples = samples(block_us, 'advanced.block_us', per_us);
cfg.advanced.quiet_threshold_db = number(a.quiet_threshold_db, 'advanced.quiet_threshold_db', ...
                                         @(x) x > 0, 'positive');
cfg.advanced.gap_mvdr_loading = number(a.gap_mvdr_loading, 'advanced.gap_mvdr_loading', ...
                                       @(x) x > 0, 'positive');
cfg.advanced.f1_threshold_db = number(a.f1_threshold_db, 'advanced.f1_threshold_db', ...
                                      @(x) x > 0, 'positive');
cfg.validated = true;
for name = fieldnames(VALIDATED).'
    if a.(name{1}) ~= VALIDATED.(name{1})
        cfg.validated = false;
        warnings{end + 1} = sprintf(['advanced.%s is %g; the validated value is %g. Results ' ...
            'are outside the validated settings.'], name{1}, a.(name{1}), VALIDATED.(name{1})); %#ok<AGROW>
    end
end

% ────────────────────────── GEOMETRY ──────────────────────────────

g = config.geometry;
require_keys(g, 'geometry', {'signal', 'jammer', 'pairs'});
cfg.geometry.signal = direction(g.signal, 'geometry.signal');
cfg.geometry.jammer = direction(g.jammer, 'geometry.jammer');
if isempty(g.pairs)
    cfg.geometry.pairs = [cfg.geometry.signal, cfg.geometry.jammer];
else
    rows = g.pairs;
    if isnumeric(rows) && size(rows, 2) == 4
        rows = num2cell(rows, 2);
    end
    if ~iscell(rows)
        fail('geometry.pairs', 'must be null or a list of [theta_s, phi_s, theta_j, phi_j] rows');
    end
    cfg.geometry.pairs = zeros(numel(rows), 4);
    for p = 1:numel(rows)
        row = rows{p};
        path = sprintf('geometry.pairs[%d]', p);
        if ~(isnumeric(row) && numel(row) == 4 && all(isfinite(row)))
            fail(path, 'must be [theta_s, phi_s, theta_j, phi_j], four numbers in degrees');
        end
        cfg.geometry.pairs(p, :) = [direction_values(row(1:2), path), direction_values(row(3:4), path)];
    end
end

% ────────────────────────── LINK ──────────────────────────────────

ofdm = ofdm_numerology(cfg.link);
cfg.link.gap_samples = samples(number(l.gap_us, 'link.gap_us', @(x) x >= 0, '>= 0'), 'link.gap_us', per_us);
cfg.link.min_idle_samples = samples(number(l.min_idle_us, 'link.min_idle_us', @(x) x >= 0, '>= 0'), ...
                                    'link.min_idle_us', per_us);
B = cfg.advanced.block_samples;
if mod(cfg.link.gap_samples, B) ~= 0
    fail('link.gap_us', sprintf('must be a multiple of advanced.block_us (%g us)', block_us));
end
if mod(cfg.link.min_idle_samples, B) ~= 0
    fail('link.min_idle_us', sprintf('must be a multiple of advanced.block_us (%g us)', block_us));
end
if cfg.link.min_idle_samples > cfg.link.gap_samples
    warnings{end + 1} = sprintf(['link.min_idle_us (%g us) is longer than the simulated gap ' ...
        '(%g us): gap MVDR learns from the head of the buffer without checking it, so it will ' ...
        'learn signal.'], l.min_idle_us, l.gap_us);
end
cfg.link.packet_samples = ofdm.packet_length;
cfg.link.step_samples = cfg.link.gap_samples + ofdm.packet_length;

% ────────────────────────── POWER ─────────────────────────────────

p = config.power;
require_keys(p, 'power', {'reference', 'snr_port_db', 'jnr_port_db'});
cfg.power.reference = one_of(p.reference, 'power.reference', {'port', 'isotropic'});
cfg.power.snr_port_db = number(p.snr_port_db, 'power.snr_port_db', @(x) true, '');
cfg.power.jnr_port_db = number(p.jnr_port_db, 'power.jnr_port_db', @(x) true, '');

% ────────────────────────── JAMMER ────────────────────────────────

j = config.jammer;
require_keys(j, 'jammer', {'spectrum', 'cw_offset_mhz', 'band_mhz', 'chirp_width_mhz', 'chirp_period_us', ...
                           'period_us', 'duty', ...
                           'phase_us', 'on_us', 'off_us'});
cfg.jammer.spectrum = one_of(j.spectrum, 'jammer.spectrum', {'cw', 'partial_band', 'barrage', 'chirp'});
cfg.jammer.chirp_period_samples = Inf;
switch cfg.jammer.spectrum
    case 'cw'
        offset_hz = 1e6 * number(j.cw_offset_mhz, 'jammer.cw_offset_mhz', @(x) abs(x) < half_band_mhz, ...
                                 sprintf('inside the channel, (%g, %g) MHz', -half_band_mhz, half_band_mhz));
        must_be_null(j.band_mhz, 'jammer.band_mhz', 'a cw jammer');
        cfg.jammer.spec_hz = offset_hz;
    case 'partial_band'
        must_be_null(j.cw_offset_mhz, 'jammer.cw_offset_mhz', 'a partial_band jammer');
        band = j.band_mhz;
        if ~(isnumeric(band) && numel(band) == 2 && all(isfinite(band)) && band(1) < band(2) ...
             && band(1) >= -half_band_mhz && band(2) <= half_band_mhz)
            fail('jammer.band_mhz', sprintf('must be [low, high] with %g <= low < high <= %g (MHz), inside the channel', ...
                 -half_band_mhz, half_band_mhz));
        end
        cfg.jammer.spec_hz = 1e6 * band(:).';
    case 'barrage'
        must_be_null(j.cw_offset_mhz, 'jammer.cw_offset_mhz', 'a barrage jammer');
        must_be_null(j.band_mhz, 'jammer.band_mhz', 'a barrage jammer');
        cfg.jammer.spec_hz = [];
    case 'chirp'
        must_be_null(j.cw_offset_mhz, 'jammer.cw_offset_mhz', 'a chirp jammer');
        must_be_null(j.band_mhz, 'jammer.band_mhz', 'a chirp jammer');
        width_mhz = number(j.chirp_width_mhz, 'jammer.chirp_width_mhz', @(x) x > 0, 'positive');
        cfg.jammer.spec_hz = 1e6 * width_mhz * [-0.5, 0.5];
        sweep_samples = samples(number(j.chirp_period_us, 'jammer.chirp_period_us', @(x) x > 0, 'positive'), ...
                                'jammer.chirp_period_us', per_us);
        crossing = sweep_samples * min(1, 2 * half_band_mhz / width_mhz);
        if crossing < CHIRP_CROSSING_SAMPLES
            fail('jammer.chirp_period_us', sprintf(['must give the tone at least %d samples inside the channel ' ...
                 'per sweep; %g MHz in %g us gives %.3g'], CHIRP_CROSSING_SAMPLES, width_mhz, j.chirp_period_us, ...
                 crossing));
        end
        cfg.jammer.chirp_period_samples = sweep_samples;
end
if ~strcmp(cfg.jammer.spectrum, 'chirp')
    must_be_null(j.chirp_width_mhz, 'jammer.chirp_width_mhz', 'a jammer that is not a chirp');
    must_be_null(j.chirp_period_us, 'jammer.chirp_period_us', 'a jammer that is not a chirp');
end
if isempty(j.period_us)
    must_be_null(j.duty, 'jammer.duty', 'a continuous jammer (period_us null)');
    must_be_null(j.phase_us, 'jammer.phase_us', 'a continuous jammer (period_us null)');
    cfg.jammer.period_samples = Inf;
    cfg.jammer.duty = 1;
    cfg.jammer.phase_random = false;
    cfg.jammer.phase_samples = 0;
else
    cfg.jammer.period_samples = samples(number(j.period_us, 'jammer.period_us', @(x) x > 0, ...
                                               'positive, or null for a continuous jammer'), 'jammer.period_us', ...
                                        per_us);
    cfg.jammer.duty = number(j.duty, 'jammer.duty', @(x) x > 0 && x <= 1, 'in (0, 1]');
    if ischar(j.phase_us) && strcmp(j.phase_us, 'random')
        cfg.jammer.phase_random = true;
        cfg.jammer.phase_samples = NaN;
    else
        cfg.jammer.phase_random = false;
        cfg.jammer.phase_samples = samples(number(j.phase_us, 'jammer.phase_us', @(x) x >= 0, ...
                                                  '>= 0 or random'), 'jammer.phase_us', per_us);
    end
end
on_samples = samples(number(j.on_us, 'jammer.on_us', @(x) x >= 0, '>= 0'), 'jammer.on_us', per_us);
if isempty(j.off_us)
    off_samples = Inf;
else
    off_samples = samples(number(j.off_us, 'jammer.off_us', @(x) x > j.on_us, ...
                                 'later than jammer.on_us, or null'), 'jammer.off_us', per_us);
end
cfg.jammer.window_samples = [on_samples, off_samples];

% ────────────────────────── HARDWARE ──────────────────────────────

h = config.hardware;
require_keys(h, 'hardware', {'phase_rms_deg', 'gain_rms_db', 'pattern_noise_db', ...
                             'pattern_correlation_deg', 'build_seeds'});
cfg.hardware = error_model(h, 'hardware');

% ────────────────────────── METHODS ───────────────────────────────

m = config.methods;
require_keys(m, 'methods', {'gap_mvdr', 'max_sinr', 'max_sinr_loading'});
cfg.methods.gap_mvdr = logical_value(m.gap_mvdr, 'methods.gap_mvdr');
cfg.methods.max_sinr = logical_value(m.max_sinr, 'methods.max_sinr');
if cfg.methods.gap_mvdr && cfg.link.min_idle_samples == 0
    cfg.methods.gap_mvdr = false;
    warnings{end + 1} = ['link.min_idle_us is 0, a continuous link: gap MVDR needs a ' ...
                         'guaranteed quiet time and is not run.'];
end
if ~cfg.methods.gap_mvdr && ~cfg.methods.max_sinr
    fail('methods', 'no method is enabled (gap MVDR needs link.min_idle_us > 0)');
end
ld = m.max_sinr_loading;
require_keys(ld, 'methods.max_sinr_loading', {'source', 'value', 'snr_top_db', 'assumed'});
cfg.loading.source = one_of(ld.source, 'methods.max_sinr_loading.source', {'rule', 'value'});
if strcmp(cfg.loading.source, 'value')
    cfg.loading.value = number(ld.value, 'methods.max_sinr_loading.value', @(x) x > 0, ...
                               'a positive loading in noise-floor units');
else
    must_be_null(ld.value, 'methods.max_sinr_loading.value', 'source rule');
    cfg.loading.value = NaN;
end
cfg.loading.snr_top_db = number(ld.snr_top_db, 'methods.max_sinr_loading.snr_top_db', @(x) true, '');
assumed = ld.assumed;
require_keys(assumed, 'methods.max_sinr_loading.assumed', {'phase_rms_deg', 'gain_rms_db', ...
             'pattern_noise_db', 'pattern_correlation_deg'});
assumed.build_seeds = [];
cfg.loading.assumed = error_model(assumed, 'methods.max_sinr_loading.assumed');

% ────────────────────────── RUN ───────────────────────────────────

r = config.run;
require_keys(r, 'run', {'seeds', 'settle_packets', 'scored_packets_min', 'jammer_periods_min', ...
                        'packets_max'});
seeds = r.seeds;
if ~(isnumeric(seeds) && ~isempty(seeds) && all(seeds == round(seeds)) && all(seeds >= 0) ...
     && numel(unique(seeds)) == numel(seeds))
    fail('run.seeds', 'must be a list of distinct non-negative integers');
end
cfg.run.seeds = seeds(:).';
cfg.run.settle_packets = integer(r.settle_packets, 'run.settle_packets', 0);
cfg.run.scored_packets_min = integer(r.scored_packets_min, 'run.scored_packets_min', 1);
cfg.run.jammer_periods_min = integer(r.jammer_periods_min, 'run.jammer_periods_min', 1);
cfg.run.packets_max = integer(r.packets_max, 'run.packets_max', 1);
if ~cfg.hardware.is_clean && numel(cfg.hardware.build_seeds) ~= numel(cfg.run.seeds)
    fail('hardware.build_seeds', sprintf(['must hold one seed per run seed (%d); build k goes ' ...
         'with seed k'], numel(cfg.run.seeds)));
end

% Run length: derived, never waited for (interface §8.6). The scored packets
% cover jammer_periods_min whole periods, counted in packets as the studies did.
step = cfg.link.step_samples;
cfg.run.n_scored = cfg.run.scored_packets_min;
periods = [cfg.jammer.period_samples, cfg.jammer.chirp_period_samples];      % the pulses', the sweeps'
longest = max([0, periods(~isinf(periods))]);
if longest > 0
    cfg.run.n_scored = max(cfg.run.scored_packets_min, cfg.run.jammer_periods_min * ceil(longest / step));
end
cfg.run.n_steps = cfg.run.settle_packets + cfg.run.n_scored;
if cfg.run.n_steps > cfg.run.packets_max
    fail('run.packets_max', sprintf(['a run would need %d packets (%d settle + %d scored, set by ' ...
         '%d jammer periods of %g us), more than %d. Raise run.packets_max or lower ' ...
         'run.jammer_periods_min'], cfg.run.n_steps, cfg.run.settle_packets, cfg.run.n_scored, ...
         cfg.run.jammer_periods_min, longest / cfg.link.samples_per_us, ...
         cfg.run.packets_max));
end
% 1 - 0.9 is 0.0999...98 in floating point, so 3 / (1 - 0.9) is 30.000000000000004.
settle_needed = ceil(SETTLE_MEMORY_LENGTHS / (1 - cfg.advanced.lambda) - 1e-9);
if cfg.run.settle_packets < settle_needed
    warnings{end + 1} = sprintf(['run.settle_packets is %d, below three memory lengths ' ...
        '(3 / (1 - lambda) = %d packets): scoring starts before the methods have settled.'], ...
        cfg.run.settle_packets, settle_needed);
end
run_end = cfg.run.n_steps * step;
scored_start = cfg.run.settle_packets * step;
if on_samples >= run_end
    warnings{end + 1} = sprintf(['jammer.on_us (%g us) is after the end of the run (%g us): ' ...
        'the jammer never switches on.'], j.on_us, run_end / cfg.link.samples_per_us);
elseif on_samples > 0 && on_samples < scored_start
    warnings{end + 1} = sprintf(['jammer.on_us (%g us) falls in the unscored settle (which ends ' ...
        'at %g us): the switch-on is not scored and the time to null is not measured.'], ...
        j.on_us, scored_start / cfg.link.samples_per_us);
end

% ────────────────────────── SWEEP ─────────────────────────────────

s = config.sweep;
require_keys(s, 'sweep', {'snr_port_db', 'jnr_port_db', 'loading', 'workers'});
cfg.sweep.snr_port_db = number_list(s.snr_port_db, 'sweep.snr_port_db');
cfg.sweep.jnr_port_db = number_list(s.jnr_port_db, 'sweep.jnr_port_db');
cfg.sweep.loading = one_of(s.loading, 'sweep.loading', {'fixed', 'rule'});
cfg.sweep.workers = integer(s.workers, 'sweep.workers', 0);

% ────────────────────────── JAMMER MAP ────────────────────────────

m = config.jammer_map;
require_struct(m, 'jammer_map');
require_keys(m, 'jammer_map', {'theta_deg', 'phi_deg', 'step_deg', 'snr_db', 'jnr_db'});
cfg.jammer_map.theta_deg = angle_range(m.theta_deg, 'jammer_map.theta_deg');
if cfg.jammer_map.theta_deg(1) < 0 || cfg.jammer_map.theta_deg(2) > 180
    fail('jammer_map.theta_deg', sprintf('must lie in [0, 180]; got [%g, %g]', cfg.jammer_map.theta_deg));
end
cfg.jammer_map.phi_deg = angle_range(m.phi_deg, 'jammer_map.phi_deg');
if diff(cfg.jammer_map.phi_deg) > 360
    fail('jammer_map.phi_deg', sprintf('must span at most 360 degrees; got [%g, %g]', cfg.jammer_map.phi_deg));
end
cfg.jammer_map.step_deg = number(m.step_deg, 'jammer_map.step_deg', @(x) x > 0 && x <= 90, 'in (0, 90]');
cfg.jammer_map.snr_db = number(m.snr_db, 'jammer_map.snr_db', @(x) true, 'a number');
cfg.jammer_map.jnr_db = number(m.jnr_db, 'jammer_map.jnr_db', @(x) true, 'a number');
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function fail(path, rule)
error('validate_config:Key', 'Config key ''%s'': %s.', path, rule);
end

function require_struct(value, path)
if ~(isstruct(value) && isscalar(value))
    error('validate_config:Key', 'Config key ''%s'': must be a mapping of keys.', path);
end
end

function require_keys(s, path, names)
% Every named key present, and no other.
if isempty(path)
    label = @(k) k;
else
    label = @(k) [path '.' k];
end
require_struct(s, path);
for k = 1:numel(names)
    if ~isfield(s, names{k})
        error('validate_config:Missing', '%s', missing_key_text(label(names{k})));
    end
end
extra = setdiff(fieldnames(s), names);
if ~isempty(extra)
    reason = 'is not part of the schema (a typo?).';
    if strcmp(label(extra{1}), 'jammer_map.element_gain')
        reason = ['was replaced by power.reference, which sets every run: isotropic for its "real", port for its ' ...
                  '"normalised". Delete the line.'];
    end
    error('validate_config:Unknown', 'Config key ''%s'' %s', label(extra{1}), reason);
end
end

function value = number(value, path, test, rule)
if ~(isnumeric(value) && isscalar(value) && isreal(value) && ~isnan(value) && isfinite(value))
    fail(path, 'must be one finite number');
end
if ~test(value)
    fail(path, sprintf('must be %s; got %g', rule, value));
end
value = double(value);
end

function value = integer(value, path, minimum)
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && value == round(value) && value >= minimum)
    fail(path, sprintf('must be an integer >= %d', minimum));
end
value = double(value);
end

function value = number_list(value, path)
if ~(isnumeric(value) && ~isempty(value) && all(isfinite(value(:))))
    fail(path, 'must be a list of one or more finite numbers');
end
value = double(value(:).');
end

function value = logical_value(value, path)
if ~(islogical(value) && isscalar(value))
    fail(path, 'must be true or false');
end
end

function value = text_value(value, path)
if ~(ischar(value) && ~isempty(value))
    fail(path, 'must be a text value');
end
end

function value = one_of(value, path, options)
if ~(ischar(value) && any(strcmp(value, options)))
    fail(path, sprintf('must be one of: %s', strjoin(options, ', ')));
end
end

function must_be_null(value, path, context)
if ~isempty(value)
    fail(path, sprintf('must be null for %s', context));
end
end

function n = samples(time_us, path, per_us)
% A time in us as a whole number of samples at the link's sample rate.
n = time_us * per_us;
if abs(n - round(n)) > 1e-9 * max(1, abs(n))
    fail(path, sprintf(['%g us is %.6g samples at %g MS/s, not a whole number (the nearest whole number, ' ...
         '%d samples, is %.6g us)'], time_us, n, per_us, max(1, round(n)), max(1, round(n)) / per_us));
end
n = round(n);
end

function folder = existing_folder(value, path, config_folder)
value = text_value(value, path);
if isempty(regexp(value, '^([A-Za-z]:[\\/]|[\\/])', 'once'))
    value = fullfile(config_folder, value);
end
folder = full_path(value);                               % resolve ".." in the path
if ~exist(folder, 'dir')
    fail(path, sprintf('the folder %s does not exist', folder));
end
end

function out = angle_range(value, path)
% [min, max] in degrees, min <= max.
if ~(isnumeric(value) && numel(value) == 2 && all(isfinite(value(:))))
    fail(path, 'must be [min, max], two finite numbers');
end
out = double(value(:).');
if out(1) > out(2)
    fail(path, sprintf('its min must not be above its max; got [%g, %g]', out));
end
end

function out = direction(value, path)
require_keys(value, path, {'theta_deg', 'phi_deg'});
out = direction_values([value.theta_deg, value.phi_deg], path);
end

function out = direction_values(pair, path)
if ~(isnumeric(pair) && numel(pair) == 2 && all(isfinite(pair)))
    fail(path, 'theta_deg and phi_deg must be finite numbers');
end
if pair(1) < 0 || pair(1) > 180
    fail(path, sprintf('theta_deg must be in [0, 180]; got %g', pair(1)));
end
out = [double(pair(1)), mod(double(pair(2)), 360)];
end

function model = error_model(h, path)
% A calibration-error model: phase and gain RMS, pattern noise (null: none)
% and its correlation length, and the build seeds (hardware only).
model.phase_rms_deg = number(h.phase_rms_deg, [path '.phase_rms_deg'], @(x) x >= 0, '>= 0');
model.gain_rms_db = number(h.gain_rms_db, [path '.gain_rms_db'], @(x) x >= 0, '>= 0');
if isempty(h.pattern_noise_db)
    model.pattern_noise_db = -Inf;
else
    model.pattern_noise_db = number(h.pattern_noise_db, [path '.pattern_noise_db'], @(x) true, ...
                                    'a level in dB, or null for none');
end
model.correlation_deg = number(h.pattern_correlation_deg, [path '.pattern_correlation_deg'], ...
                               @(x) x > 0, 'positive');
model.is_clean = model.phase_rms_deg == 0 && model.gain_rms_db == 0 && isinf(model.pattern_noise_db);
if strcmp(path, 'hardware')
    if model.is_clean
        must_be_null(h.build_seeds, 'hardware.build_seeds', 'clean hardware (every error 0)');
        model.build_seeds = [];
    else
        seeds = h.build_seeds;
        if ~(isnumeric(seeds) && ~isempty(seeds) && all(seeds == round(seeds)) && all(seeds >= 0))
            fail('hardware.build_seeds', 'must be a list of non-negative integers, one per run seed');
        end
        model.build_seeds = double(seeds(:).');
    end
end
end
