function out_path = gating_shard(array_index, study, cell_index, pair_limit)
% ══════════════════════════════════════════════════════════════════
% GATING_SHARD
% The gap detectors against a jammer that is not always in the gap, that
% pulses inside it, or that swamps the signal at onset. [2026-12-13]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = GATING_SHARD(array_index, study, cell_index)
%   out_path = GATING_SHARD(array_index, study, cell_index, pair_limit)   % smoke
%
%   One cell of gating_design on one array: 8 pairs x 6 variants (clean, 3
%   seeds; C2-combined, 3 builds), built as agnostic_onset_shard builds its
%   runs. Contestants (gating_design.methods): agnostic_beamformer's gap
%   modes at L = 1, each with its own scheduled_gap_source (same seed: the same
%   gap samples). The built-in columns (quiescent, detect & null, max SINR
%   L30) come along for reference. Algorithms see the clean array.
%
%   Scored per packet with predict_gated_cw_mer_db (same latency: the weights
%   of packet t on packet t), plus the oracle of the jammer state.
%
%   Inputs:
%       array_index : 1 irregular_array_4, 2 patchs_with_monopoles.
%       study       : 'sparse', 'pulse' or 'onset'.
%       cell_index  : entry of design.cells.(study).
%       pair_limit  : OPTIONAL positive integer: first pairs only (smoke).
%
%   Output:
%       out_path : agnostic_pilot/results/gating/<array>_<study>_<cell>.mat,
%                  with runs (struct array: mer (n_steps x n_methods), diag
%                  (n_steps x n_gap_methods x 2), score, jammer_on, pair,
%                  build, seed), METHODS, cell_spec.

this_folder    = fileparts(mfilename('fullpath'));
ofdm_folder    = fileparts(this_folder);
loading_folder = fullfile(ofdm_folder, 'loading_window');
addpath(this_folder);
addpath(ofdm_folder);
addpath(loading_folder);
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
out_dir = fullfile(this_folder, 'results', 'gating');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

CARRIER_HZ       = 2.4e9;
PHI_DEG          = 0;
TONE_SUBCARRIERS = 10.5;
LOADING_GAP      = 1;

gd = gating_design();
if ~ismember(study, gd.studies)
    error('gating_shard:Study', 'study must be one of %s; got ''%s''.', strjoin(gd.studies, ', '), study);
end
cells = gd.cells.(study);
if cell_index < 1 || cell_index > numel(cells)
    error('gating_shard:Cell', 'cell_index must be 1..%d for ''%s''.', numel(cells), study);
end
cell_spec = cells(cell_index);
lambda  = gd.forgetting_lambda;
horizon = round(1 / (1 - lambda));

lw_design = loading_ofdm_design();
[~, rt] = reaction_time_design();
ofdm    = wifi_numerology(lw_design.modulation_order, lw_design.n_data_symbols);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;

[measured, base, guard_deg] = load_measured_band_array(rt.arrays(array_index, :), ofdm, ...
                                                       CARRIER_HZ, PHI_DEG);
METHODS = [{'quiescent', 'detect_and_null', 'max_sinr_l30'}, gd.methods, {'oracle'}];
n_gap_methods = numel(gd.methods);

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

out_path = fullfile(out_dir, sprintf('%s_%s_%s.mat', base.name, study, cell_spec.name));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
runs = [];
done_pairs = 0;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.variants, variants) && ...
       isequal(partial.METHODS, METHODS) && isequal(partial.cell_spec, cell_spec)
        runs = partial.runs;
        done_pairs = partial.done_pairs;
        fprintf('  resuming after %d finished pairs\n', done_pairs);
    end
end

fprintf('%s, %s %s: %d pairs x %d variants\n', base.name, study, cell_spec.name, ...
        size(pairs, 1), size(variants, 1));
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
                      snr_iso_db, jnr_iso_db, lambda), 'cw', tone_hz, ofdm);
    if strcmp(study, 'sparse')
        steady.n_steps = gd.pre_steps + gd.on_steps;   % make_pulsed_scenario rebuilds the per-step fields
    end
    spec = study_spec(study, cell_spec, gd, steady);

    for v = 1:size(variants, 1)
        truth = truths{variants(v, 1) + 1};
        truth.profile = profile;
        oracle_on = wideband_oracles(steady, 1, truth, ofdm);
        silent = steady;
        silent.jammer_on(:) = false;
        oracle_off = wideband_oracles(silent, 1, truth, ofdm);
        scenario = make_pulsed_scenario(steady, spec, ofdm, lambda);
        scenario.random_stream = RandStream('mt19937ar', 'Seed', variants(v, 2));
        gap_on = gap_schedule(study, cell_spec, scenario);

        extras = struct('name', {}, 'weights_fn', {});
        for m = 1:n_gap_methods
            gaps = scheduled_gap_source(scenario, truth, ofdm, gd.gap_samples, ...
                                        variants(v, 2) + gd.gap_seed_offset, gap_on);
            extras(m).name = gd.methods{m};
            extras(m).weights_fn = agnostic_beamformer(gd.methods{m}, LOADING_GAP, lambda, gaps);
        end
        loop = run_ofdm_closed_loop(measured, scenario, ofdm, lambda, horizon, ...
                                    gd.loading_builtin, extras, truth);
        n_steps = scenario.n_steps;
        n_app = numel(METHODS) - 1;
        mer = zeros(n_steps, numel(METHODS));
        for t = 1:n_steps
            for a = 1:n_app
                mer(t, a) = predict_gated_cw_mer_db(loop.weights(:, t, a), scenario, t, truth, ofdm);
            end
            if scenario.jammer_on(t)
                oracle = oracle_on;
            else
                oracle = oracle_off;
            end
            mer(t, end) = predict_gated_cw_mer_db(oracle, scenario, t, truth, ofdm);
        end
        if ~all(isfinite(mer(:)))
            error('gating_shard:NonFinite', 'Non-finite MER: pair %d, variant %d.', p, v);
        end
        if strcmp(study, 'onset')
            score = scenario.jammer_on;
        else
            score = (1:n_steps).' > gd.pre_steps;
        end
        entry = struct('pair', p, 'signal_deg', signal_deg, 'jammer_deg', jammer_deg, ...
            'build', variants(v, 1), 'seed', variants(v, 2), 'mer', single(mer), ...
            'diag', single(loop.extra_diagnostic), 'score', score, ...
            'jammer_on', scenario.jammer_on, 'gap_on', gap_on);
        if isempty(runs)
            runs = entry;
        else
            runs(end + 1) = entry; %#ok<AGROW>
        end
    end
    done_pairs = p;
    fprintf('  pair %d (%d -> %d deg) done, %.0f s\n', p, signal_deg, jammer_deg, toc(clock_start));
    save(out_path, 'runs', 'pairs', 'variants', 'done_pairs', 'METHODS', 'cell_spec', 'study', '-v7');
end
save(out_path, 'runs', 'pairs', 'variants', 'done_pairs', 'METHODS', 'cell_spec', 'study', '-v7');
fprintf('wrote %s\n', out_path);
end

% ────────────────────────── HELPERS ───────────────────────────────

function spec = study_spec(study, cell_spec, gd, steady)
% make_pulsed_scenario's spec for this study.
switch study
    case 'sparse'
        % Length set by the caller (steady.n_steps = pre + on): 60 scored
        % packets, so q = 0.1 sees the jammer in 6 gaps.
        spec = struct('kind', 'steady', 'pre_steps', gd.pre_steps);
        if steady.n_steps ~= gd.pre_steps + gd.on_steps
            error('gating_shard:Length', 'The sparse run must be %d steps; got %d.', ...
                  gd.pre_steps + gd.on_steps, steady.n_steps);
        end
    case 'pulse'
        spec = struct('kind', 'sample_pulse', 'pre_steps', gd.pre_steps, ...
                      'pulse_samples', round(cell_spec.duty * gd.period_samples), ...
                      'duty', round(cell_spec.duty * gd.period_samples) / gd.period_samples, ...
                      'n_cycles', 8, 'offset_samples', 0);
    case 'onset'
        spec = struct('kind', 'onset', 'pre_steps', gd.pre_steps, ...
                      'on_steps', gd.on_steps, 'post_steps', gd.post_steps);
end
end

function gap_on = gap_schedule(study, cell_spec, scenario)
% Which gaps hold the jammer (truth, simulator side).
gap_on = scenario.jammer_on(:);
if strcmp(study, 'sparse')
    k = (1:scenario.n_steps).';
    if cell_spec.q == 0
        gap_on(:) = false;
    else
        gap_on = gap_on & mod(k - 1, round(1 / cell_spec.q)) == 0;
    end
end
end

function gain_db = port_gain_db(array, theta_deg, phi_deg)
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end
