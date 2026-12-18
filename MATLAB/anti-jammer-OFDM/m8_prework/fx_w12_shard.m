function out_path = fx_w12_shard(array_index, study, cell_index, pass, pair_limit)
% ══════════════════════════════════════════════════════════════════
% FX_W12_SHARD
% [M8-PRE fixes] F1-F3 on the W1 / W2 studies (onset, sparse, pulse,
% gapped): w12_shard's runs again, new contestants only, in a lean loop.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md, section "F1-F3")
% ══════════════════════════════════════════════════════════════════
%
%   out_path = FX_W12_SHARD(array_index, study, cell_index, pass)
%   out_path = FX_W12_SHARD(array_index, study, cell_index, pass, pair_limit)   % smoke
%
%   Built as w12_shard builds its runs (same pairs, variants, scenarios,
%   seeds and gap seeds). The loop is lean: per step simulate_ofdm_packet
%   (the only draw from the scenario's stream, as in run_ofdm_closed_loop)
%   and the contestants; no built-ins, no demodulation.
%
%   PAIRING. gap_guard runs again and its MER must equal the stored
%   w12_shard column on every packet (1e-4 dB; stored in single), so the
%   stored quiescent (the plain beam), max_sinr_rule and oracle columns
%   belong to the same packets.
%
%   The continuous study is not run: a link configured with no idle time
%   uses max SINR (user's decision, 2026-12-16), not gap_guard.
%
%   Inputs:
%       array_index : 1 irregular_array_4, 2 patchs_with_monopoles.
%       study       : 'onset', 'sparse', 'pulse' or 'gapped'.
%       cell_index  : entry of w12_design().cells.(study).
%       pass        : 'measure' or 'live' (fx_design).
%       pair_limit  : OPTIONAL positive integer (smoke).
%
%   Output:
%       out_path : m8_prework/results/fx/<array>_<study>_<cell>_<pass>.mat with
%                  runs (struct array: mer (n_steps x n_methods, single),
%                  fixlog (n_steps x 10 x n_methods, single), score,
%                  jammer_on, gap_on, pair, build, seed), METHODS, cell_spec,
%                  loading_rule.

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
out_dir = fullfile(this_folder, 'results', 'fx');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

CARRIER_HZ       = 2.4e9;
PHI_DEG          = 0;
TONE_SUBCARRIERS = 10.5;
PAIRING_TOL_DB   = 1e-4;          % stored MER is single precision

d = w12_design();
dx = fx_design();
if ~ismember(study, {'onset', 'sparse', 'pulse', 'gapped'})
    error('fx_w12_shard:Study', 'study must be onset, sparse, pulse or gapped; got ''%s''.', study);
end
if ~ismember(pass, fieldnames(dx.methods))
    error('fx_w12_shard:Pass', 'pass must be ''measure'' or ''live''; got ''%s''.', pass);
end
cells = d.cells.(study);
if cell_index < 1 || cell_index > numel(cells)
    error('fx_w12_shard:Cell', 'cell_index must be 1..%d for ''%s''.', numel(cells), study);
end
cell_spec = cells(cell_index);
lambda  = d.forgetting_lambda;
gap_samples = d.gap_samples.(study);
METHODS = dx.methods.(pass);

lw_design = loading_ofdm_design();
[~, rt] = reaction_time_design();
ofdm    = wifi_numerology(lw_design.modulation_order, lw_design.n_data_symbols);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;

[measured, base, guard_deg] = load_measured_band_array(rt.arrays(array_index, :), ofdm, ...
                                                       CARRIER_HZ, PHI_DEG);
eps_1x = sqrt(10 ^ (d.eps2_1x_db.(base.name) / 10));
loading_rule = eps_1x * measured.n_elements * 10 ^ (cell_spec.snr_port_db / 10);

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

stored_path = fullfile(this_folder, 'results', 'w12', sprintf('%s_%s_%s.mat', base.name, study, cell_spec.name));
if ~exist(stored_path, 'file')
    error('fx_w12_shard:NoStored', 'The stored w12 shard %s is the pairing check; it is missing.', stored_path);
end
stored = load(stored_path, 'runs', 'pairs', 'variants', 'done_pairs', 'METHODS', 'cell_spec', 'loading_rule');
if ~isequal(stored.pairs(1:size(pairs, 1), :), pairs) || ~isequal(stored.variants, variants) || ...
   stored.done_pairs ~= size(stored.pairs, 1) || ~isequal(stored.cell_spec, cell_spec) || ...
   abs(stored.loading_rule - loading_rule) > 1e-12
    error('fx_w12_shard:StoredDesign', 'The stored w12 shard has another design.');
end
stored_guard = find(strcmp(stored.METHODS, 'gap_guard'));

out_path = fullfile(out_dir, sprintf('%s_%s_%s_%s.mat', base.name, study, cell_spec.name, pass));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
runs = [];
done_pairs = 0;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.variants, variants) && ...
       isequal(partial.METHODS, METHODS) && isequal(partial.cell_spec, cell_spec) && isequal(partial.dx, dx)
        runs = partial.runs;
        done_pairs = partial.done_pairs;
        fprintf('  resuming after %d finished pairs\n', done_pairs);
    end
end

fprintf('%s, %s %s, %s: %d pairs x %d variants, L_rule %.1f\n', base.name, study, cell_spec.name, ...
        pass, size(pairs, 1), size(variants, 1), loading_rule);
clock_start = tic;
n_var = size(variants, 1);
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

    for v = 1:n_var
        truth = truths{variants(v, 1) + 1};
        truth.profile = profile;
        scenario = make_pulsed_scenario(steady, spec, ofdm, lambda);
        scenario.random_stream = RandStream('mt19937ar', 'Seed', variants(v, 2));
        gap_on = gap_schedule(study, cell_spec, scenario);
        gap_seed = variants(v, 2) + d.gap_seed_offset;
        factory = @() scheduled_gap_source(scenario, truth, ofdm, gap_samples, gap_seed, gap_on);
        [extras, fix_logs] = fx_extras(dx, factory, loading_rule, METHODS);
        n_steps = scenario.n_steps;
        weights = complex(nan(truth.n_elements, n_steps, numel(METHODS)));
        for t = 1:n_steps
            packet = simulate_ofdm_packet(scenario, t, truth, ofdm);
            for m = 1:numel(METHODS)
                weights(:, t, m) = extras(m).weights_fn(measured, [], [], packet.samples);
            end
        end
        mer = zeros(n_steps, numel(METHODS));
        for t = 1:n_steps
            for m = 1:numel(METHODS)
                mer(t, m) = predict_gated_cw_mer_db(weights(:, t, m), scenario, t, truth, ofdm);
            end
        end
        if ~all(isfinite(mer(:))) || ~all(isfinite(weights(:)))
            error('fx_w12_shard:NonFinite', 'Non-finite MER or weights: pair %d, variant %d.', p, v);
        end
        ref = stored.runs((p - 1) * n_var + v);
        if ref.pair ~= p || ref.seed ~= variants(v, 2)
            error('fx_w12_shard:StoredOrder', 'Stored run order differs at pair %d, variant %d.', p, v);
        end
        worst = max(abs(double(single(mer(:, strcmp(METHODS, 'gap_guard')))) - double(ref.mer(:, stored_guard))));
        if ~(worst <= PAIRING_TOL_DB)
            error('fx_w12_shard:NotPaired', 'gap_guard differs from the stored run by %.3g dB (pair %d, variant %d).', ...
                  worst, p, v);
        end
        fixlog = zeros(n_steps, 10, numel(METHODS));
        for m = 1:numel(METHODS)
            entries = fix_logs{m}();
            if ~isequal(size(entries), [n_steps, 10])
                error('fx_w12_shard:Log', 'The fix log of %s is %s.', METHODS{m}, mat2str(size(entries)));
            end
            fixlog(:, :, m) = entries;
        end
        entry = struct('pair', p, 'signal_deg', signal_deg, 'jammer_deg', jammer_deg, ...
            'build', variants(v, 1), 'seed', variants(v, 2), 'mer', single(mer), ...
            'fixlog', single(fixlog), 'score', ref.score, 'jammer_on', scenario.jammer_on, 'gap_on', gap_on);
        if ~isequal(entry.jammer_on, ref.jammer_on) || ~isequal(entry.gap_on, ref.gap_on)
            error('fx_w12_shard:StoredSchedule', 'The jammer schedule differs from the stored run.');
        end
        if isempty(runs)
            runs = entry;
        else
            runs(end + 1) = entry; %#ok<AGROW>
        end
    end
    done_pairs = p;
    fprintf('  pair %d (%d -> %d deg) done, %.0f s\n', p, signal_deg, jammer_deg, toc(clock_start));
    save(out_path, 'runs', 'pairs', 'variants', 'done_pairs', 'METHODS', 'cell_spec', 'study', ...
         'loading_rule', 'dx', '-v7');
end
save(out_path, 'runs', 'pairs', 'variants', 'done_pairs', 'METHODS', 'cell_spec', 'study', ...
     'loading_rule', 'dx', '-v7');
fprintf('wrote %s in %.0f s\n', out_path, toc(clock_start));
end

% ────────────────────────── HELPERS (as w12_shard) ────────────────

function spec = study_spec(study, cell_spec, d, steady)
switch study
    case {'sparse', 'gapped'}
        spec = struct('kind', 'steady', 'pre_steps', d.pre_steps);
        if steady.n_steps ~= d.pre_steps + d.on_steps
            error('fx_w12_shard:Length', 'The run must be %d steps; got %d.', ...
                  d.pre_steps + d.on_steps, steady.n_steps);
        end
    case 'pulse'
        period = 320;                      % gating_design.period_samples
        spec = struct('kind', 'sample_pulse', 'pre_steps', d.pre_steps, ...
                      'pulse_samples', round(cell_spec.duty * period), ...
                      'duty', round(cell_spec.duty * period) / period, ...
                      'n_cycles', 8, 'offset_samples', 0);
    case 'onset'
        spec = struct('kind', 'onset', 'pre_steps', d.pre_steps, ...
                      'on_steps', d.on_steps, 'post_steps', d.post_steps);
end
end

function gap_on = gap_schedule(study, cell_spec, scenario)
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
