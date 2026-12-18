function out_path = w12_shard(array_index, study, cell_index, pair_limit)
% ══════════════════════════════════════════════════════════════════
% W12_SHARD
% [M8-PRE] W1 + W2: gap_guard and the fallback to max SINR, 2 x 2, on the
% gating study's cells and on the link study (continuous / gapped).
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = W12_SHARD(array_index, study, cell_index)
%   out_path = W12_SHARD(array_index, study, cell_index, pair_limit)   % smoke
%
%   Built as agnostic_pilot/gating_shard builds its runs (same pairs,
%   variants, scenarios, seeds, gap seeds), with w12_design's contestants in
%   place of the gating study's. Algorithms see the clean array.
%
%   PAIRING (gating studies only). The built-in columns and gap_edge are
%   checked equal, run by run, to the stored 2026-12-14 file
%   (agnostic_pilot/results/gating/): the same packets and the same gaps.
%   That file also supplies gap_flush and gap_ideal for the tables.
%
%   Scored per packet with predict_gated_cw_mer_db (same latency), plus the
%   oracle of the jammer state, as gating_shard. Every MER and every weight
%   is asserted finite (trap 1).
%
%   Inputs:
%       array_index : 1 irregular_array_4, 2 patchs_with_monopoles.
%       study       : one of w12_design().studies.
%       cell_index  : entry of design.cells.(study).
%       pair_limit  : OPTIONAL positive integer: first pairs only (smoke).
%
%   Output:
%       out_path : m8_prework/results/w12/<array>_<study>_<cell>.mat with
%                  runs (struct array: mer (n_steps x n_methods), diag, log
%                  (n_steps x 5 x n_logged), score, jammer_on, gap_on, pair,
%                  build, seed), METHODS, cell_spec, loading_rule.

this_folder    = fileparts(mfilename('fullpath'));
ofdm_folder    = fileparts(this_folder);
pilot_folder   = fullfile(ofdm_folder, 'agnostic_pilot');
loading_folder = fullfile(ofdm_folder, 'loading_window');
addpath(this_folder);
addpath(pilot_folder);
addpath(ofdm_folder);
addpath(loading_folder);
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
out_dir = fullfile(this_folder, 'results', 'w12');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

CARRIER_HZ       = 2.4e9;
PHI_DEG          = 0;
TONE_SUBCARRIERS = 10.5;
PAIRING_TOL_DB   = 1e-4;          % stored MER is single precision

d = w12_design();
gd = gating_design();
if ~ismember(study, d.studies)
    error('w12_shard:Study', 'study must be one of %s; got ''%s''.', strjoin(d.studies, ', '), study);
end
cells = d.cells.(study);
if cell_index < 1 || cell_index > numel(cells)
    error('w12_shard:Cell', 'cell_index must be 1..%d for ''%s''.', numel(cells), study);
end
cell_spec = cells(cell_index);
lambda  = d.forgetting_lambda;
horizon = round(1 / (1 - lambda));
gap_samples = d.gap_samples.(study);
paired = ismember(study, gd.studies);

lw_design = loading_ofdm_design();
[~, rt] = reaction_time_design();
ofdm    = wifi_numerology(lw_design.modulation_order, lw_design.n_data_symbols);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;

[measured, base, guard_deg] = load_measured_band_array(rt.arrays(array_index, :), ofdm, ...
                                                       CARRIER_HZ, PHI_DEG);
eps_1x = sqrt(10 ^ (d.eps2_1x_db.(base.name) / 10));
loading_rule = eps_1x * measured.n_elements * 10 ^ (cell_spec.snr_port_db / 10);
METHODS = [{'quiescent', 'detect_and_null', 'max_sinr_l30'}, d.methods, {'oracle'}];
n_extra = numel(d.methods);
logged = find(~strcmp(d.methods, 'max_sinr_rule'));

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

stored = [];
if paired
    stored_path = fullfile(pilot_folder, 'results', 'gating', ...
                           sprintf('%s_%s_%s.mat', base.name, study, cell_spec.name));
    if ~exist(stored_path, 'file')
        error('w12_shard:NoStored', 'The stored gating result %s is the pairing check; it is missing.', stored_path);
    end
    stored = load(stored_path);
    if ~isequal(stored.pairs(1:size(pairs, 1), :), pairs) || ~isequal(stored.variants, variants)
        error('w12_shard:StoredDesign', 'The stored gating result has other pairs / variants.');
    end
end
check_names = {'quiescent', 'detect_and_null', 'max_sinr_l30', 'gap_edge'};

out_path = fullfile(out_dir, sprintf('%s_%s_%s.mat', base.name, study, cell_spec.name));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
runs = [];
done_pairs = 0;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.variants, variants) && ...
       isequal(partial.METHODS, METHODS) && isequal(partial.cell_spec, cell_spec) && ...
       isequal(partial.design, d)
        runs = partial.runs;
        done_pairs = partial.done_pairs;
        fprintf('  resuming after %d finished pairs\n', done_pairs);
    end
end

fprintf('%s, %s %s: %d pairs x %d variants, L_rule %.1f\n', base.name, study, cell_spec.name, ...
        size(pairs, 1), size(variants, 1), loading_rule);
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
    if ismember(study, {'sparse', 'gapped'})
        steady.n_steps = d.pre_steps + d.on_steps;   % make_pulsed_scenario rebuilds the per-step fields
    end
    spec = study_spec(study, cell_spec, d, steady);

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
        gap_seed = variants(v, 2) + d.gap_seed_offset;
        if gap_samples == 0
            n_el = truth.n_elements;
            factory = @() @() zeros(n_el, 0);
        else
            factory = @() scheduled_gap_source(scenario, truth, ofdm, gap_samples, gap_seed, gap_on);
        end
        [extras, log_fns] = w12_extras(d, factory, loading_rule);
        loop = run_ofdm_closed_loop(measured, scenario, ofdm, lambda, horizon, ...
                                    d.loading_builtin, extras, truth);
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
        if ~all(isfinite(mer(:))) || ~all(isfinite(loop.weights(:)))
            error('w12_shard:NonFinite', 'Non-finite MER or weights: pair %d, variant %d.', p, v);
        end
        decisions = zeros(n_steps, 5, numel(logged));
        for k = 1:numel(logged)
            entries = log_fns{logged(k)}();
            if size(entries, 1) ~= n_steps
                error('w12_shard:Log', 'The decision log of %s has %d rows, not %d.', ...
                      d.methods{logged(k)}, size(entries, 1), n_steps);
            end
            decisions(:, :, k) = entries;
        end
        if paired
            check_pairing(stored, p, v, mer, METHODS, check_names, PAIRING_TOL_DB);
        end
        if strcmp(study, 'onset') || strcmp(study, 'continuous')
            score = scenario.jammer_on;
        else
            score = (1:n_steps).' > d.pre_steps;
        end
        entry = struct('pair', p, 'signal_deg', signal_deg, 'jammer_deg', jammer_deg, ...
            'build', variants(v, 1), 'seed', variants(v, 2), 'mer', single(mer), ...
            'diag', single(loop.extra_diagnostic), 'log', single(decisions), 'score', score, ...
            'jammer_on', scenario.jammer_on, 'gap_on', gap_on);
        if isempty(runs)
            runs = entry;
        else
            runs(end + 1) = entry; %#ok<AGROW>
        end
    end
    done_pairs = p;
    fprintf('  pair %d (%d -> %d deg) done, %.0f s\n', p, signal_deg, jammer_deg, toc(clock_start));
    design = d; %#ok<NASGU>
    save(out_path, 'runs', 'pairs', 'variants', 'done_pairs', 'METHODS', 'cell_spec', 'study', ...
         'loading_rule', 'design', '-v7');
end
design = d; %#ok<NASGU>
save(out_path, 'runs', 'pairs', 'variants', 'done_pairs', 'METHODS', 'cell_spec', 'study', ...
     'loading_rule', 'design', '-v7');
fprintf('wrote %s\n', out_path);
end

% ────────────────────────── HELPERS ───────────────────────────────

function check_pairing(stored, p, v, mer, methods, names, tol_db)
% The same packets and gaps as the stored gating run: equal MER, column by column.
n_var = size(stored.variants, 1);
ref = stored.runs((p - 1) * n_var + v);
if ref.pair ~= p || ref.seed ~= stored.variants(v, 2)
    error('w12_shard:StoredOrder', 'Stored run order differs at pair %d, variant %d.', p, v);
end
for k = 1:numel(names)
    a = strcmp(methods, names{k});
    b = strcmp(stored.METHODS, names{k});
    worst = max(abs(double(single(mer(:, a))) - double(ref.mer(:, b))));
    if ~(worst <= tol_db)
        error('w12_shard:NotPaired', '%s differs from the stored run by %.3g dB (pair %d, variant %d).', ...
              names{k}, worst, p, v);
    end
end
worst = max(abs(double(single(mer(:, end))) - double(ref.mer(:, end))));
if ~(worst <= tol_db)
    error('w12_shard:NotPaired', 'The oracle differs from the stored run by %.3g dB.', worst);
end
end

function spec = study_spec(study, cell_spec, d, steady)
% make_pulsed_scenario's spec for this study.
switch study
    case {'sparse', 'gapped'}
        spec = struct('kind', 'steady', 'pre_steps', d.pre_steps);
        if steady.n_steps ~= d.pre_steps + d.on_steps
            error('w12_shard:Length', 'The run must be %d steps; got %d.', ...
                  d.pre_steps + d.on_steps, steady.n_steps);
        end
    case 'pulse'
        period = 320;                      % gating_design.period_samples
        spec = struct('kind', 'sample_pulse', 'pre_steps', d.pre_steps, ...
                      'pulse_samples', round(cell_spec.duty * period), ...
                      'duty', round(cell_spec.duty * period) / period, ...
                      'n_cycles', 8, 'offset_samples', 0);
    case {'onset', 'continuous'}
        spec = struct('kind', 'onset', 'pre_steps', d.pre_steps, ...
                      'on_steps', d.on_steps, 'post_steps', d.post_steps);
end
end

function gap_on = gap_schedule(study, cell_spec, scenario)
% Which gaps hold the jammer (truth, simulator side), as gating_shard.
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
