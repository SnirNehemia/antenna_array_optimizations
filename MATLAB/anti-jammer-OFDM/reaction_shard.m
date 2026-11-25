function out_path = reaction_shard(array_index, cell_index, pair_limit)
% ══════════════════════════════════════════════════════════════════
% REACTION_SHARD
% [C3] E3.2 (switch-on / switch-off response) and E3.3 (duty-cycled jammer)
% in the delivered closed loop, one array x one power cell.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   out_path = REACTION_SHARD(array_index, cell_index)
%   out_path = REACTION_SHARD(array_index, cell_index, pair_limit)   % smoke
%
%   THE LOOP IS THE DELIVERED ONE: run_ofdm_closed_loop, lambda 0.90, loading
%   30, one weight update per packet, the algorithms unmodified. Extras: fix 1
%   and max SINR at loading 300. Only the jammer's timing changes
%   (make_pulsed_scenario):
%     onset        : off 60 packets (the cold-start phantom null is held for
%                    the first 30, see below), on 60, off post_steps (derived);
%                    3 seeds.
%     steady       : d = 1, the published case; 2 seeds.
%     packet_pulse : 4 packets on, duty 0.5 / 0.1 / 0.01, 8 cycles; 2 seeds.
%     sample_pulse : 100-sample pulses, duty 0.5 / 0.1 / 0.01; 2 seeds.
%
%   POST_STEPS IS DERIVED, from the predicted time the detector needs to see
%   the jammer gone: its eigenvalue J ||e_j||^2 decays by -10 log10(lambda)
%   per packet down to the Marchenko-Pastur edge, then the classifier's window
%   (3 horizons) must empty; two horizons of margin on top.
%
%   TWO LATENCIES, per packet t and method a (decided 2026-11-23):
%     same : weights formed from packet t, applied to packet t (buffered
%            receiver; every published number);
%     next : weights formed from packet t-1, applied to packet t (causal
%            hardware). Packet 1 uses the quiescent beam.
%   Both scored by predict_gated_cw_mer_db (ideal-channel MER, exact for a
%   gated tone), against the one-weight wideband oracle of that packet (the
%   oracle with the jammer on whenever it transmits in the packet). The
%   LTF-equalised MER the loop measures is kept for the same latency.
%
%   SAVES per run the per-packet series (single precision), so the analysis
%   can take any metric without re-running:
%     mer_same, mer_next : (n_steps x 6) quiescent, d&n, max SINR 30, fix 1,
%                          max SINR 300, oracle (oracle identical in both).
%     ltf_same           : (n_steps x 5) the five methods.
%     detected           : (n_steps x 1) MUSIC found a second source.
%     null_held          : (n_steps x 2) d&n / fix 1 weights differ from
%                          the quiescent beam.
%     jammer_on, score_on, score_off, pulse_index : the scenario's masks.
%
%   Launch: matlab -batch "cd <this folder>; reaction_shard(1, 2)"
%
%   Inputs:
%       array_index : row of the design's arrays.
%       cell_index  : entry of the design's cells (1..4; the jammer-off cell
%                     is E3.1's only).
%       pair_limit  : OPTIONAL, positive integer: first pairs only (smoke).
%
%   Outputs:
%       out_path : results/reaction_time/loop_<array>_<cell>.mat, holding
%                  runs (struct array), pairs, design, done_pairs.

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
out_dir = fullfile(this_folder, 'results', 'reaction_time');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

% ────────────────── SETTINGS (as weak_signal_shard) ───────────────

FORGETTING_LAMBDA        = 0.90;
LOADING_FACTOR           = 30;
COVARIANCE_HORIZON_STEPS = round(1 / (1 - FORGETTING_LAMBDA));
PRE_STEPS                = 3 * COVARIANCE_HORIZON_STEPS;
CARRIER_HZ       = 2.4e9;
MODULATION_ORDER = 64;
N_DATA_SYMBOLS   = 20;
PHI_DEG          = 0;
TONE_SUBCARRIERS = 10.5;

[~, design] = reaction_time_design();
if cell_index > 4 || ~isfinite(design.cells(cell_index).jnr_port_db)
    error('reaction_shard:Cell', 'Cell %d is not a jammed cell.', cell_index);
end
cell_spec = design.cells(cell_index);
ofdm    = wifi_numerology(MODULATION_ORDER, N_DATA_SYMBOLS);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;
extra_loading = design.loadings(2);

EXTRAS = struct('name', {'frequency_aware_null', sprintf('max_sinr_l%d', extra_loading)}, ...
    'weights_fn', {@(arr, js, cov, smp) frequency_aware_null(arr, js, cov, smp, ofdm), ...
                   @(arr, js, cov, smp) loaded_max_sinr(arr, cov, extra_loading)});
METHODS = {'quiescent', 'detect_and_null', 'max_sinr_l30', 'frequency_aware_null', ...
           sprintf('max_sinr_l%d', extra_loading), 'oracle'};

[measured, base, guard_deg] = load_measured_band_array(design.arrays(array_index, :), ofdm, ...
                                                       CARRIER_HZ, PHI_DEG);
pairs = reaction_time_design(guard_deg);
smoke = nargin >= 3 && ~isempty(pair_limit);
if smoke
    pairs = pairs(1:pair_limit, :);
end

% The runs of one pair: {kind, duty, seed}.
run_list = {};
for seed = design.seeds
    run_list(end + 1, :) = {'onset', 1, seed}; %#ok<AGROW>
end
for seed = design.pulse_seeds
    run_list(end + 1, :) = {'steady', 1, seed}; %#ok<AGROW>
    for duty = design.duty
        run_list(end + 1, :) = {'packet_pulse', duty, seed}; %#ok<AGROW>
    end
    for duty = design.duty
        run_list(end + 1, :) = {'sample_pulse', duty, seed}; %#ok<AGROW>
    end
end

out_path = fullfile(out_dir, sprintf('loop_%s_%s.mat', base.name, cell_spec.name));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end

% Resume: keep the pairs a partial file of the same design has finished.
runs = [];
done_pairs = 0;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.run_list, run_list)
        runs = partial.runs;
        done_pairs = partial.done_pairs;
        fprintf('  resuming after %d finished pairs\n', done_pairs);
    end
end
fprintf('%s, %s: %d pairs x %d runs\n', base.name, cell_spec.name, size(pairs, 1), size(run_list, 1));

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

    oracle_on = wideband_oracles(steady, 1, measured, ofdm);
    silent = steady;
    silent.jammer_on(:) = false;
    oracle_off = wideband_oracles(silent, 1, measured, ofdm);
    quiescent = quiescent_weights(steering_vector(measured.element_patterns, measured.theta_deg, ...
                                                  measured.phi_deg, signal_deg, PHI_DEG));

    % Derived switch-off segment (see header).
    jammer_eigenvalue = steady.jammer_power * ...
        sum(abs(wideband_steering(measured, jammer_deg, PHI_DEG, tone_hz)) .^ 2);
    edge = (1 + sqrt(measured.n_elements / ofdm.packet_length)) ^ 2;
    decay_db = -10 * log10(FORGETTING_LAMBDA);
    hold_steps = ceil(max(0, 10 * log10(jammer_eigenvalue / edge)) / decay_db) ...
                 + 3 * COVARIANCE_HORIZON_STEPS;
    post_steps = max(3 * COVARIANCE_HORIZON_STEPS, hold_steps + 2 * COVARIANCE_HORIZON_STEPS);

    for r = 1:size(run_list, 1)
        [kind, duty, seed] = run_list{r, :};
        switch kind
            case 'onset'
                % Twice the usual settle: packet 1 has no covariance memory,
                % the detector reads a phantom on it and the classifier holds
                % that null for its whole window (3 horizons). Three clean
                % horizons follow before the jammer appears.
                spec = struct('kind', kind, 'pre_steps', 2 * PRE_STEPS, ...
                              'on_steps', design.onset_on_steps, 'post_steps', post_steps);
            case 'steady'
                spec = struct('kind', kind, 'pre_steps', PRE_STEPS);
            case 'packet_pulse'
                spec = struct('kind', kind, 'pre_steps', PRE_STEPS, 'duty', duty, ...
                              'on_packets', design.long_on_packets, 'n_cycles', design.n_cycles);
            case 'sample_pulse'
                period = design.short_pulse_samples / duty;
                spec = struct('kind', kind, 'pre_steps', PRE_STEPS, 'duty', duty, ...
                              'pulse_samples', design.short_pulse_samples, ...
                              'n_cycles', design.n_cycles, ...
                              'offset_samples', mod(seed * 7919, round(period)));
        end
        scenario = make_pulsed_scenario(steady, spec, ofdm, FORGETTING_LAMBDA);
        scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);

        loop = run_ofdm_closed_loop(measured, scenario, ofdm, FORGETTING_LAMBDA, ...
                                    COVARIANCE_HORIZON_STEPS, LOADING_FACTOR, EXTRAS);

        n_steps = scenario.n_steps;
        n_app = numel(METHODS) - 1;
        mer_same = zeros(n_steps, numel(METHODS));
        mer_next = zeros(n_steps, numel(METHODS));
        for t = 1:n_steps
            for a = 1:n_app
                mer_same(t, a) = predict_gated_cw_mer_db(loop.weights(:, t, a), scenario, t, measured, ofdm);
                if t == 1
                    previous = quiescent;
                else
                    previous = loop.weights(:, t - 1, a);
                end
                mer_next(t, a) = predict_gated_cw_mer_db(previous, scenario, t, measured, ofdm);
            end
            if scenario.jammer_on(t)
                oracle = oracle_on;
            else
                oracle = oracle_off;
            end
            mer_same(t, end) = predict_gated_cw_mer_db(oracle, scenario, t, measured, ofdm);
            mer_next(t, end) = mer_same(t, end);
        end
        ltf_same = -10 * log10(squeeze(mean(loop.error_power, 2)));
        null_held = [vecnorm(squeeze(loop.weights(:, :, 2)) - quiescent).' > 1e-9, ...
                     vecnorm(squeeze(loop.weights(:, :, 4)) - quiescent).' > 1e-9];

        % Trap 1: a run that completes is not a run that worked.
        if ~all(isfinite(mer_same(:))) || ~all(isfinite(mer_next(:))) || ~all(isfinite(ltf_same(:)))
            error('reaction_shard:NonFinite', 'Non-finite MER: pair %d, run %d (%s).', p, r, kind);
        end

        entry = struct('pair', p, 'set', pairs(p, 1), 'signal_deg', signal_deg, ...
            'jammer_deg', jammer_deg, 'kind', kind, 'duty', duty, 'seed', seed, ...
            'post_steps', post_steps, 'hold_predicted', hold_steps, ...
            'mer_same', single(mer_same), 'mer_next', single(mer_next), ...
            'ltf_same', single(ltf_same), 'detected', isfinite(loop.music_theta_deg), ...
            'null_held', null_held, 'jammer_on', scenario.jammer_on, ...
            'score_on', scenario.score_on, 'score_off', scenario.score_off, ...
            'pulse_index', scenario.pulse_index);
        fprintf('    %-12s d=%.2f seed %d: %d packets, %.0f s\n', kind, duty, seed, n_steps, ...
                toc(clock_start));
        if isempty(runs)
            runs = entry;
        else
            runs(end + 1) = entry; %#ok<AGROW>
        end
    end
    done_pairs = p;
    fprintf('  pair %d (%d -> %d deg) done, %.0f s\n', p, signal_deg, jammer_deg, toc(clock_start));
    save(out_path, 'runs', 'pairs', 'design', 'done_pairs', 'run_list', 'METHODS', 'guard_deg', '-v7');
end
save(out_path, 'runs', 'pairs', 'design', 'done_pairs', 'run_list', 'METHODS', 'guard_deg', '-v7');
fprintf('wrote %s\n', out_path);
end


% ────────────────────────── HELPERS ───────────────────────────────

function [weights, diagnostic] = loaded_max_sinr(array, covariance, loading_factor)
% antijam_clear's max_sinr_weights at another loading, as an extra approach.
weights = max_sinr_weights(covariance, array, loading_factor);
diagnostic = [NaN, NaN];
end

function gain_db = port_gain_db(array, theta_deg, phi_deg)
% Mean realized gain of the elements toward one direction. Units: dBi.
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end
