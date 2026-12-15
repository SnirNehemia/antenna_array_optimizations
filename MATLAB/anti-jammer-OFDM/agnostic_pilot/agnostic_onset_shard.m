function out_path = agnostic_onset_shard(array_index, cell_index, pair_limit)
% ══════════════════════════════════════════════════════════════════
% AGNOSTIC_ONSET_SHARD
% The protocol-agnostic beamformers (gap, spectral) on the loading study's
% onset runs (E3),
% replayed packet for packet: how fast they null a jammer that switches on.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = AGNOSTIC_ONSET_SHARD(array_index, cell_index)
%   out_path = AGNOSTIC_ONSET_SHARD(array_index, cell_index, pair_limit)   % smoke
%
%   THE RUN is loading_onset_shard's, unchanged: C3's 'onset' kind (jammer off
%   60 packets, on 60, off for a derived post segment), lambda 0.90, one update
%   per packet, both latencies (same: weights from packet t on t; next: from
%   t-1); cells s20_j20 / s20_j40 of reaction_time_design, its 8 pairs; clean
%   (3 seeds) and C2-combined hardware (3 builds). The algorithms see the clean
%   array.
%
%   The built-in columns (quiescent, detect & null, max SINR L30) are checked
%   equal to E3's stored runs; the analysis takes E3's L_rule / L_top / tau
%   columns from that file.
%
%   METHODS saved: quiescent, detect_and_null, max_sinr_l30, then
%   agnostic_extras' three, then the oracle of each packet.
%
%   Inputs:
%       array_index : 1 irregular_array_4, 2 patchs_with_monopoles.
%       cell_index  : 2 (s20_j20) or 3 (s20_j40).
%       pair_limit  : OPTIONAL positive integer: first pairs only (smoke).
%
%   Output:
%       out_path : agnostic_pilot/results/onset/<array>_<cell>.mat, with runs
%                  (struct array: mer_same, mer_next (n_steps x n_methods),
%                  jammer_on, pair, build, seed, ...), pairs, variants, METHODS.

this_folder    = fileparts(mfilename('fullpath'));
ofdm_folder    = fileparts(this_folder);
loading_folder = fullfile(ofdm_folder, 'loading_window');
addpath(this_folder);
addpath(ofdm_folder);
addpath(loading_folder);
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
out_dir = fullfile(this_folder, 'results', 'onset');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

% ── as loading_onset_shard ──
FORGETTING_LAMBDA = 0.90;
LOADING_FACTOR    = 30;
HORIZON           = round(1 / (1 - FORGETTING_LAMBDA));
PRE_STEPS         = 3 * HORIZON;
CARRIER_HZ        = 2.4e9;
PHI_DEG           = 0;
TONE_SUBCARRIERS  = 10.5;
CELLS_ALLOWED     = [2, 3];
PAIRING_TOL_DB    = 1e-4;          % E3 stored single precision

if ~ismember(cell_index, CELLS_ALLOWED)
    error('agnostic_onset_shard:Cell', 'cell_index must be 2 (s20_j20) or 3 (s20_j40); got %d.', cell_index);
end
lw_design = loading_ofdm_design();
[~, design] = reaction_time_design();
cell_spec = design.cells(cell_index);
ofdm    = wifi_numerology(lw_design.modulation_order, lw_design.n_data_symbols);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;

[measured, base, guard_deg] = load_measured_band_array(design.arrays(array_index, :), ofdm, ...
                                                       CARRIER_HZ, PHI_DEG);
n_el = measured.n_elements;
GAP_SEED_OFFSET   = 7919;         % the gap samples' own stream (agnostic_extras)
METHODS = [{'quiescent', 'detect_and_null', 'max_sinr_l30'}, agnostic_extras(), {'oracle'}];

pairs = reaction_time_design(guard_deg);
smoke = nargin >= 3 && ~isempty(pair_limit);
if smoke
    pairs = pairs(1:pair_limit, :);
end
variants = [zeros(numel(design.seeds), 1), design.seeds(:);
            (1:numel(lw_design.hardware_seeds)).', design.seeds(:)];
truths = cell(1, numel(lw_design.hardware_seeds) + 1);
truths{1} = measured;
for b = 1:numel(lw_design.hardware_seeds)
    truths{b + 1} = perturb_array_patterns(measured, lw_design.combined, lw_design.hardware_seeds(b));
end

e3_path = fullfile(loading_folder, 'results', 'onset', sprintf('%s_%s.mat', base.name, cell_spec.name));
if ~exist(e3_path, 'file')
    error('agnostic_onset_shard:NoE3', 'E3 onset result %s is missing; it is the comparison.', e3_path);
end
e3 = load(e3_path, 'runs', 'pairs', 'variants');
if ~isequal(e3.pairs(1:size(pairs, 1), :), pairs) || ~isequal(e3.variants, variants)
    error('agnostic_onset_shard:E3Design', 'E3''s onset file does not have this design.');
end

out_path = fullfile(out_dir, sprintf('%s_%s.mat', base.name, cell_spec.name));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
runs = [];
done_pairs = 0;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.variants, variants) && ...
       isequal(partial.METHODS, METHODS)
        runs = partial.runs;
        done_pairs = partial.done_pairs;
        fprintf('  resuming after %d finished pairs\n', done_pairs);
    end
end

fprintf('%s, %s: %d pairs x %d variants\n', base.name, cell_spec.name, size(pairs, 1), size(variants, 1));
clock_start = tic;
for p = done_pairs + 1:size(pairs, 1)
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, PHI_DEG);
    measured.profile = profile;
    snr_iso_db = cell_spec.snr_port_db - port_gain_db(base, signal_deg, PHI_DEG);
    jnr_iso_db = cell_spec.jnr_port_db - port_gain_db(base, jammer_deg, PHI_DEG);
    steady = make_ofdm_scenario( ...
        make_scenario(profile, 'steady', signal_deg, PHI_DEG, jammer_deg - signal_deg, ...
                      snr_iso_db, jnr_iso_db, FORGETTING_LAMBDA), 'cw', tone_hz, ofdm);
    quiescent = quiescent_weights(steering_vector(measured.element_patterns, measured.theta_deg, ...
                                                  measured.phi_deg, signal_deg, PHI_DEG));
    jammer_eigenvalue = steady.jammer_power * ...
        sum(abs(wideband_steering(measured, jammer_deg, PHI_DEG, tone_hz)) .^ 2);
    edge = (1 + sqrt(n_el / ofdm.packet_length)) ^ 2;
    decay_db = -10 * log10(FORGETTING_LAMBDA);
    hold_steps = ceil(max(0, 10 * log10(jammer_eigenvalue / edge)) / decay_db) + 3 * HORIZON;
    post_steps = max(3 * HORIZON, hold_steps + 2 * HORIZON);
    spec = struct('kind', 'onset', 'pre_steps', 2 * PRE_STEPS, ...
                  'on_steps', design.onset_on_steps, 'post_steps', post_steps);

    for v = 1:size(variants, 1)
        truth = truths{variants(v, 1) + 1};
        truth.profile = profile;
        oracle_on = wideband_oracles(steady, 1, truth, ofdm);
        silent = steady;
        silent.jammer_on(:) = false;
        oracle_off = wideband_oracles(silent, 1, truth, ofdm);
        scenario = make_pulsed_scenario(steady, spec, ofdm, FORGETTING_LAMBDA);
        scenario.random_stream = RandStream('mt19937ar', 'Seed', variants(v, 2));
        extras = agnostic_extras(FORGETTING_LAMBDA, scenario, truth, ofdm, variants(v, 2) + GAP_SEED_OFFSET);
        loop = run_ofdm_closed_loop(measured, scenario, ofdm, FORGETTING_LAMBDA, HORIZON, ...
                                    LOADING_FACTOR, extras, truth);
        n_steps = scenario.n_steps;
        n_app = numel(METHODS) - 1;
        mer_same = zeros(n_steps, numel(METHODS));
        mer_next = zeros(n_steps, numel(METHODS));
        for t = 1:n_steps
            for a = 1:n_app
                mer_same(t, a) = predict_gated_cw_mer_db(loop.weights(:, t, a), scenario, t, truth, ofdm);
                if t == 1
                    previous = quiescent;
                else
                    previous = loop.weights(:, t - 1, a);
                end
                mer_next(t, a) = predict_gated_cw_mer_db(previous, scenario, t, truth, ofdm);
            end
            if scenario.jammer_on(t)
                oracle = oracle_on;
            else
                oracle = oracle_off;
            end
            mer_same(t, end) = predict_gated_cw_mer_db(oracle, scenario, t, truth, ofdm);
            mer_next(t, end) = mer_same(t, end);
        end
        if ~all(isfinite(mer_same(:))) || ~all(isfinite(mer_next(:)))
            error('agnostic_onset_shard:NonFinite', 'Non-finite result: pair %d, variant %d.', p, v);
        end
        % Pairing: the same packets as E3, so the same built-in series.
        k = (p - 1) * size(variants, 1) + v;
        reference = double(e3.runs(k).mer_same(:, 1:3));
        if e3.runs(k).pair ~= p || e3.runs(k).seed ~= variants(v, 2) || ...
           ~isequal(size(reference), [n_steps, 3]) || ...
           max(abs(reference(:) - double(single(reshape(mer_same(:, 1:3), [], 1))))) > PAIRING_TOL_DB
            error('agnostic_onset_shard:NotPaired', 'Run %d (pair %d, variant %d) differs from E3''s.', k, p, v);
        end
        entry = struct('pair', p, 'set', pairs(p, 1), 'signal_deg', signal_deg, ...
            'jammer_deg', jammer_deg, 'build', variants(v, 1), 'seed', variants(v, 2), ...
            'post_steps', post_steps, 'hold_predicted', hold_steps, ...
            'mer_same', single(mer_same), 'mer_next', single(mer_next), ...
            'jammer_on', scenario.jammer_on, 'e3_run', k);
        if isempty(runs)
            runs = entry;
        else
            runs(end + 1) = entry; %#ok<AGROW>
        end
    end
    done_pairs = p;
    fprintf('  pair %d (%d -> %d deg) done, %.0f s\n', p, signal_deg, jammer_deg, toc(clock_start));
    save(out_path, 'runs', 'pairs', 'variants', 'done_pairs', 'METHODS', 'guard_deg', ...
         'cell_spec', '-v7');
end
save(out_path, 'runs', 'pairs', 'variants', 'done_pairs', 'METHODS', 'guard_deg', 'cell_spec', '-v7');
fprintf('wrote %s\n', out_path);
end

% ────────────────────────── HELPERS ───────────────────────────────

function gain_db = port_gain_db(array, theta_deg, phi_deg)
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end
