function out_path = w5_shard(array_index, setting_index, snr_index, pair_limit)
% ══════════════════════════════════════════════════════════════════
% W5_SHARD
% [M8-PRE W5] One jammer setting at one port SNR: gap MVDR (the W1 x W2
% variants) and max SINR at the rule on the continuous-timeline link, scored
% with m8_score against the oracle, the plain beam and the no-jammer reference.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = W5_SHARD(array_index, setting_index, snr_index)
%   out_path = W5_SHARD(array_index, setting_index, snr_index, pair_limit)   % smoke
%
%   PER RUN (JNR x pair x variant): the scenario (make_scenario 'steady' +
%   make_ofdm_scenario with the setting's spectrum, run length from
%   w5_design), the gate (period, duty, start phase uniform from the seed),
%   link_timeline (gap = the setting's actual gap; the methods are told only
%   the configured minimum, 320), m8_loop over w12_extras' contestants, then
%   per packet m8_score of the five methods, the oracle of that packet (the
%   jammer-on oracle if any sample of the packet is jammed, else the
%   jammer-off one) and the plain beam. The no-jammer reference (the oracle
%   at zero jammer power, scored without the jammer) is one number per run.
%   Algorithms see the clean array; packets, oracles and scores the truth.
%   MER, SINR and weights are asserted finite (trap 1).
%
%   Inputs:
%       array_index   : 1 irregular_array_4, 2 patchs_with_monopoles.
%       setting_index : entry of w5_design().settings.
%       snr_index     : entry of w5_design().snr_port_db.
%       pair_limit    : OPTIONAL positive integer (smoke).
%
%   Output:
%       out_path : m8_prework/results/w5/<array>_<setting>_s<SNR>.mat, with
%                  runs (struct array: jnr, pair, build, seed, phase, mer /
%                  sinr (n_steps x 7, single), log (n_steps x 5 x 4), packet_on
%                  and gap_on (n_steps x 1, share of jammed samples),
%                  nojam_mer, nojam_sinr), METHODS, setting, loading_rule.

this_folder    = fileparts(mfilename('fullpath'));
ofdm_folder    = fileparts(this_folder);
addpath(this_folder);
addpath(fullfile(ofdm_folder, 'agnostic_pilot'));
addpath(ofdm_folder);
addpath(fullfile(ofdm_folder, 'loading_window'));
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
out_dir = fullfile(this_folder, 'results', 'w5');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

CARRIER_HZ = 2.4e9;
PHI_DEG    = 0;

d5 = w5_design();
d12 = w12_design();
d12.contrast_db = d5.contrast_db;            % the W5 threshold governs
setting = d5.settings(setting_index);
snr_port = d5.snr_port_db(snr_index);
lambda  = d12.forgetting_lambda;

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
METHODS = [d12.methods, d5.references];
logged = find(~strcmp(d12.methods, 'max_sinr_rule'));

pairs = reaction_time_design(guard_deg);
smoke = nargin >= 4 && ~isempty(pair_limit);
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

out_path = fullfile(out_dir, sprintf('%s_%s_s%d.mat', base.name, setting.name, snr_port));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
jobs = [];                                   % [jnr index, pair, variant]
for ji = 1:numel(d5.jnr_port_db)
    for p = 1:size(pairs, 1)
        for v = 1:size(variants, 1)
            jobs(end + 1, :) = [ji, p, v]; %#ok<AGROW>
        end
    end
end
runs = [];
done = 0;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.jobs, jobs) && isequal(partial.METHODS, METHODS) && isequal(partial.setting, setting) ...
            && isequal(partial.d5, d5)
        runs = partial.runs;
        done = partial.done;
        fprintf('  resuming after %d of %d runs\n', done, size(jobs, 1));
    end
end

fprintf('%s, %s, port SNR %d: %d runs of %d packets, L_rule %.1f\n', base.name, setting.name, ...
        snr_port, size(jobs, 1), n_steps, loading_rule);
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
        phase_stream = RandStream('mt19937ar', 'Seed', seed + d5.phase_seed_offset);
        phase = floor(rand(phase_stream) * setting.period_samples);
    end
    gate = struct('period_samples', setting.period_samples, 'duty', setting.duty, ...
                  'phase_samples', phase, 'window_samples', [0, Inf]);
    timeline = link_timeline(scenario, truth, ofdm, setting.gap_samples, gate, seed + d5.gap_seed_offset);
    result = m8_loop(timeline, model, @(gap_fn) w12_extras(d12, @() gap_fn, loading_rule));

    oracle_on = wideband_oracles(scenario, 1, truth, ofdm);
    silent = scenario;
    silent.jammer_on(:) = false;
    oracle_off = wideband_oracles(silent, 1, truth, ofdm);
    plain = quiescent_weights(steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, ...
                                              signal_deg, PHI_DEG));
    scorer = m8_score('prepare', truth, scenario, ofdm);
    nojam = m8_score('score', oracle_off, scorer, false(1, P));
    mer = zeros(n_steps, numel(METHODS));
    sinr = zeros(n_steps, numel(METHODS));
    for k = 1:n_steps
        mask = result.packet_mask(k, :);
        if any(mask)
            oracle = oracle_on;
        else
            oracle = oracle_off;
        end
        out = m8_score('score', [reshape(result.weights(:, k, :), [], numel(d12.methods)), oracle, plain], ...
                       scorer, mask);
        mer(k, :) = out.mer_db;
        sinr(k, :) = out.sinr_db;
    end
    if ~all(isfinite([mer(:); sinr(:); nojam.mer_db; nojam.sinr_db])) || ~all(isfinite(result.weights(:)))
        error('w5_shard:NonFinite', 'Non-finite score or weights: run %d.', j);
    end
    decisions = zeros(n_steps, 5, numel(logged));
    for k = 1:numel(logged)
        decisions(:, :, k) = result.logs{logged(k)};
    end
    entry = struct('jnr', d5.jnr_port_db(ji), 'pair', p, 'signal_deg', signal_deg, 'jammer_deg', jammer_deg, ...
        'build', variants(v, 1), 'seed', seed, 'phase', phase, 'mer', single(mer), 'sinr', single(sinr), ...
        'log', single(decisions), 'packet_on', single(mean(result.packet_mask, 2)), ...
        'gap_on', single(mean(result.gap_mask, 2)), 'nojam_mer', nojam.mer_db, 'nojam_sinr', nojam.sinr_db);
    if isempty(runs)
        runs = entry;
    else
        runs(end + 1) = entry; %#ok<AGROW>
    end
    done = j;
    if mod(j, size(variants, 1)) == 0 || j == size(jobs, 1)
        fprintf('  run %d/%d, %.0f s\n', j, size(jobs, 1), toc(clock_start));
        save(out_path, 'runs', 'jobs', 'done', 'pairs', 'variants', 'METHODS', 'setting', 'd5', ...
             'snr_port', 'loading_rule', 'n_steps', '-v7');
    end
end
save(out_path, 'runs', 'jobs', 'done', 'pairs', 'variants', 'METHODS', 'setting', 'd5', ...
     'snr_port', 'loading_rule', 'n_steps', '-v7');
fprintf('wrote %s in %.0f s\n', out_path, toc(clock_start));
end

% ────────────────────────── HELPERS ───────────────────────────────

function scenario = set_length(scenario, n_steps)
% A steady scenario of n_steps packets (the per-step fields follow).
scenario.n_steps = n_steps;
scenario.jammer_theta_deg = repmat(scenario.jammer_theta_deg(1), n_steps, 1);
scenario.jammer_phi_deg   = repmat(scenario.jammer_phi_deg(1), n_steps, 1);
scenario.jammer_on        = true(n_steps, 1);
end

function gain_db = port_gain_db(array, theta_deg, phi_deg)
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end
