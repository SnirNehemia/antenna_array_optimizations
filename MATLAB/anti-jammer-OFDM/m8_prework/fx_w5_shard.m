function out_path = fx_w5_shard(array_index, setting_index, snr_index, pass, pair_limit)
% ══════════════════════════════════════════════════════════════════
% FX_W5_SHARD
% [M8-PRE fixes] F1-F3 on the W5 grid: the runs of w5_shard again (same
% seeds, phases, packets and gaps), with only the new contestants.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md, section "F1-F3")
% ══════════════════════════════════════════════════════════════════
%
%   out_path = FX_W5_SHARD(array_index, setting_index, snr_index, pass)
%   out_path = FX_W5_SHARD(array_index, setting_index, snr_index, pass, pair_limit)   % smoke
%
%   SETTINGS 1..21 are w5_design's. They are PAIRED with the stored W5 shard
%   (results/w5/): gap_guard is run again and its MER must equal the stored
%   column on every packet of every run (1e-4 dB; stored in single), so the
%   stored oracle, plain-beam and max SINR columns belong to the same
%   packets. Only fx_design().methods.(pass) are run and scored.
%   SETTINGS 22..23 are fx_design's tail settings (F3's check, a fixed start
%   phase). Nothing is stored for them, so max SINR at the rule, the oracle
%   and the plain beam are run and scored here too, as w5_shard does.
%   HIGH SNR: snr_index 3..4 are fx_design().high_snr_port_db (25, 30 dB),
%   for F1's margin above the stored grid. Nothing is stored there either,
%   so every setting runs unpaired, as the tail settings do.
%
%   Per run: link_timeline, m8_loop over fx_extras' contestants, m8_score per
%   packet. Every MER, SINR and weight is asserted finite (trap 1).
%
%   Inputs:
%       array_index   : 1 irregular_array_4, 2 patchs_with_monopoles.
%       setting_index : 1..21 (w5_design) or 22..23 (fx_design tail settings).
%       snr_index     : 1..2 entry of w5_design().snr_port_db (5, 20 dB);
%                       3..4 entry of fx_design().high_snr_port_db (25, 30 dB).
%       pass          : 'measure' or 'live' (fx_design).
%       pair_limit    : OPTIONAL positive integer (smoke).
%
%   Output:
%       out_path : m8_prework/results/fx/<array>_<setting>_s<SNR>_<pass>.mat
%                  with runs (struct array: jnr, pair, build, seed, phase, mer
%                  and sinr (n_steps x n_columns, single), fixlog (n_steps x
%                  10 x n_logged, single), head_on / tail_on / packet_on /
%                  gap_on (n_steps x 1, share of jammed samples), and for the
%                  tail settings nojam_mer / nojam_sinr), COLUMNS, LOGGED,
%                  setting, loading_rule, paired.

this_folder    = fileparts(mfilename('fullpath'));
ofdm_folder    = fileparts(this_folder);
addpath(this_folder);
addpath(fullfile(ofdm_folder, 'agnostic_pilot'));
addpath(ofdm_folder);
addpath(fullfile(ofdm_folder, 'loading_window'));
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
out_dir = fullfile(this_folder, 'results', 'fx');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

CARRIER_HZ     = 2.4e9;
PHI_DEG        = 0;
PAIRING_TOL_DB = 1e-4;            % stored MER is single precision

d5 = w5_design();
d12 = w12_design();
dx = fx_design();
if ~ismember(pass, fieldnames(dx.methods))
    error('fx_w5_shard:Pass', 'pass must be ''measure'' or ''live''; got ''%s''.', pass);
end
w5_settings = d5.settings;
[w5_settings.phase_samples] = deal(NaN);          % drawn from the seed, as w5_shard
settings = [w5_settings, dx.tail_settings];
if setting_index < 1 || setting_index > numel(settings)
    error('fx_w5_shard:Setting', 'setting_index must be 1..%d.', numel(settings));
end
setting = settings(setting_index);
snr_list = [d5.snr_port_db, dx.high_snr_port_db];
if snr_index < 1 || snr_index > numel(snr_list) || snr_index ~= round(snr_index)
    error('fx_w5_shard:Snr', 'snr_index must be 1..%d.', numel(snr_list));
end
snr_port = snr_list(snr_index);
paired = setting_index <= numel(d5.settings) && snr_index <= numel(d5.snr_port_db);
lambda  = d12.forgetting_lambda;
min_idle = dx.min_idle_samples;

lw_design = loading_ofdm_design();
[~, rt] = reaction_time_design();
ofdm = wifi_numerology(lw_design.modulation_order, lw_design.n_data_symbols);
P = ofdm.packet_length;
step_samples = setting.gap_samples + P;
if isinf(setting.period_samples)
    n_steps = d5.settle_steps + d5.scored_steps_min;
else
    n_steps = d5.settle_steps + max(d5.scored_steps_min, ...
              d5.periods_scored * ceil(setting.period_samples / step_samples));
end

[measured, base, guard_deg] = load_measured_band_array(rt.arrays(array_index, :), ofdm, CARRIER_HZ, PHI_DEG);
eps_1x = sqrt(10 ^ (d12.eps2_1x_db.(base.name) / 10));
loading_rule = eps_1x * measured.n_elements * 10 ^ (snr_port / 10);
methods = dx.methods.(pass);
if ~paired
    methods = [methods, {'max_sinr_rule'}];
end
LOGGED = find(~strcmp(methods, 'max_sinr_rule'));
COLUMNS = methods;
if ~paired
    COLUMNS = [methods, d5.references];       % + oracle, plain
end

pairs = reaction_time_design(guard_deg);
smoke = nargin >= 5 && ~isempty(pair_limit);
if smoke
    pairs = pairs(1:pair_limit, :);
end
variants = [zeros(numel(rt.seeds), 1), rt.seeds(:);
            (1:numel(lw_design.hardware_seeds)).', rt.seeds(:)];
truths = cell(1, numel(lw_design.hardware_seeds) + 1);
truths{1} = measured;
for b = 1:numel(lw_design.hardware_seeds)
    truths{b + 1} = perturb_array_patterns(measured, lw_design.combined, lw_design.hardware_seeds(b));
end

jobs = [];                                   % [jnr index, pair, variant], as w5_shard
for ji = 1:numel(d5.jnr_port_db)
    for p = 1:size(pairs, 1)
        for v = 1:size(variants, 1)
            jobs(end + 1, :) = [ji, p, v]; %#ok<AGROW>
        end
    end
end

stored = [];
if paired
    stored_path = fullfile(this_folder, 'results', 'w5', sprintf('%s_%s_s%d.mat', base.name, setting.name, snr_port));
    if ~exist(stored_path, 'file')
        error('fx_w5_shard:NoStored', 'The stored W5 shard %s is the pairing check; it is missing.', stored_path);
    end
    stored = load(stored_path, 'runs', 'jobs', 'done', 'METHODS', 'setting', 'loading_rule', 'n_steps');
    [found, stored_index] = ismember(jobs, stored.jobs, 'rows');
    if ~all(found) || stored.done ~= size(stored.jobs, 1) || ...
       ~isequal(stored.setting, d5.settings(setting_index)) || stored.n_steps ~= n_steps || ...
       abs(stored.loading_rule - loading_rule) > 1e-12
        error('fx_w5_shard:StoredDesign', 'The stored W5 shard has another design.');
    end
    stored_guard = find(strcmp(stored.METHODS, 'gap_guard'));
end

out_path = fullfile(out_dir, sprintf('%s_%s_s%d_%s.mat', base.name, setting.name, snr_port, pass));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
runs = [];
done = 0;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.jobs, jobs) && isequal(partial.COLUMNS, COLUMNS) && isequal(partial.setting, setting) ...
            && isequal(partial.dx, dx)
        runs = partial.runs;
        done = partial.done;
        fprintf('  resuming after %d of %d runs\n', done, size(jobs, 1));
    end
end

fprintf('%s, %s, port SNR %d, %s: %d runs of %d packets, L_rule %.1f, paired %d\n', base.name, ...
        setting.name, snr_port, pass, size(jobs, 1), n_steps, loading_rule, paired);
clock_start = tic;
for j = done + 1:size(jobs, 1)
    ji = jobs(j, 1); p = jobs(j, 2); v = jobs(j, 3);
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, PHI_DEG);
    model = measured;
    model.profile = profile;
    truth = truths{variants(v, 1) + 1};
    truth.profile = profile;
    seed = variants(v, 2);
    snr_iso_db = snr_port - port_gain_db(base, signal_deg, PHI_DEG);
    jnr_iso_db = d5.jnr_port_db(ji) - port_gain_db(base, jammer_deg, PHI_DEG);
    scenario = make_ofdm_scenario( ...
        make_scenario(profile, 'steady', signal_deg, PHI_DEG, jammer_deg - signal_deg, ...
                      snr_iso_db, jnr_iso_db, lambda), setting.jammer_type, setting.spec_hz, ofdm);
    scenario = set_length(scenario, n_steps);
    scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);

    phase = 0;
    if ~isinf(setting.period_samples)
        if isnan(setting.phase_samples)
            phase_stream = RandStream('mt19937ar', 'Seed', seed + d5.phase_seed_offset);
            phase = floor(rand(phase_stream) * setting.period_samples);
        else
            phase = setting.phase_samples;
        end
    end
    gate = struct('period_samples', setting.period_samples, 'duty', setting.duty, ...
                  'phase_samples', phase, 'window_samples', [0, Inf]);
    timeline = link_timeline(scenario, truth, ofdm, setting.gap_samples, gate, seed + d5.gap_seed_offset);
    result = m8_loop(timeline, model, @(gap_fn) fx_extras(dx, @() gap_fn, loading_rule, methods));

    scorer = m8_score('prepare', truth, scenario, ofdm);
    weights = result.weights;                % n_el x n_steps x n_methods
    nojam = struct('mer_db', NaN, 'sinr_db', NaN);
    if ~paired
        oracle_on = wideband_oracles(scenario, 1, truth, ofdm);
        silent = scenario;
        silent.jammer_on(:) = false;
        oracle_off = wideband_oracles(silent, 1, truth, ofdm);
        plain = quiescent_weights(steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, ...
                                                  signal_deg, PHI_DEG));
        nojam = m8_score('score', oracle_off, scorer, false(1, P));
    end
    mer = zeros(n_steps, numel(COLUMNS));
    sinr = zeros(n_steps, numel(COLUMNS));
    for k = 1:n_steps
        mask = result.packet_mask(k, :);
        columns = reshape(weights(:, k, :), [], numel(methods));
        if ~paired
            if any(mask)
                oracle = oracle_on;
            else
                oracle = oracle_off;
            end
            columns = [columns, oracle, plain]; %#ok<AGROW>
        end
        out = m8_score('score', columns, scorer, mask);
        mer(k, :) = out.mer_db;
        sinr(k, :) = out.sinr_db;
    end
    if ~all(isfinite([mer(:); sinr(:)])) || ~all(isfinite(result.weights(:))) || ...
       (~paired && ~all(isfinite([nojam.mer_db, nojam.sinr_db])))
        error('fx_w5_shard:NonFinite', 'Non-finite score or weights: run %d.', j);
    end
    if paired
        ref = stored.runs(stored_index(j));
        if ref.seed ~= seed || ref.phase ~= phase || ref.pair ~= p || ref.jnr ~= d5.jnr_port_db(ji) || ...
           ref.build ~= variants(v, 1)
            error('fx_w5_shard:StoredOrder', 'Stored run %d is another run.', j);
        end
        worst = max(abs(double(single(mer(:, strcmp(COLUMNS, 'gap_guard')))) - double(ref.mer(:, stored_guard))));
        if ~(worst <= PAIRING_TOL_DB)
            error('fx_w5_shard:NotPaired', 'gap_guard differs from the stored run %d by %.3g dB.', j, worst);
        end
    end
    fixlog = zeros(n_steps, 10, numel(LOGGED));
    for m = 1:numel(LOGGED)
        entries = result.logs{LOGGED(m)};
        if ~isequal(size(entries), [n_steps, 10])
            error('fx_w5_shard:Log', 'The fix log of %s is %s, not %d x 10.', methods{LOGGED(m)}, ...
                  mat2str(size(entries)), n_steps);
        end
        fixlog(:, :, m) = entries;
    end
    tail_jammed = sum(result.gap_mask(:, min_idle + 1:end), 2) + sum(result.packet_mask, 2);
    entry = struct('jnr', d5.jnr_port_db(ji), 'pair', p, 'signal_deg', signal_deg, 'jammer_deg', jammer_deg, ...
        'build', variants(v, 1), 'seed', seed, 'phase', phase, 'mer', single(mer), 'sinr', single(sinr), ...
        'fixlog', single(fixlog), 'head_on', single(mean(result.gap_mask(:, 1:min_idle), 2)), ...
        'tail_on', single(tail_jammed / (setting.gap_samples - min_idle + P)), ...
        'packet_on', single(mean(result.packet_mask, 2)), 'gap_on', single(mean(result.gap_mask, 2)), ...
        'nojam_mer', nojam.mer_db, 'nojam_sinr', nojam.sinr_db);
    if isempty(runs)
        runs = entry;
    else
        runs(end + 1) = entry; %#ok<AGROW>
    end
    done = j;
    if mod(j, size(variants, 1)) == 0 || j == size(jobs, 1)
        fprintf('  run %d/%d, %.0f s\n', j, size(jobs, 1), toc(clock_start));
        save(out_path, 'runs', 'jobs', 'done', 'pairs', 'variants', 'COLUMNS', 'LOGGED', 'setting', 'd5', ...
             'dx', 'snr_port', 'loading_rule', 'n_steps', 'paired', '-v7');
    end
end
save(out_path, 'runs', 'jobs', 'done', 'pairs', 'variants', 'COLUMNS', 'LOGGED', 'setting', 'd5', ...
     'dx', 'snr_port', 'loading_rule', 'n_steps', 'paired', '-v7');
fprintf('wrote %s in %.0f s\n', out_path, toc(clock_start));
end

% ────────────────────────── HELPERS ───────────────────────────────

function scenario = set_length(scenario, n_steps)
% A steady scenario of n_steps packets (the per-step fields follow), as w5_shard.
scenario.n_steps = n_steps;
scenario.jammer_theta_deg = repmat(scenario.jammer_theta_deg(1), n_steps, 1);
scenario.jammer_phi_deg   = repmat(scenario.jammer_phi_deg(1), n_steps, 1);
scenario.jammer_on        = true(n_steps, 1);
end

function gain_db = port_gain_db(array, theta_deg, phi_deg)
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end
