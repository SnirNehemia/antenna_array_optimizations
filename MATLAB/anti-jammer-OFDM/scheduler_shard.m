function out_path = scheduler_shard(array_index, cell_index, off_index, pair_limit, variant)
% ══════════════════════════════════════════════════════════════════
% SCHEDULER_SHARD
% [C4] One array x one power cell x one off gap of the re-scan scheduler
% study: every arm of run_scheduled_loop on the same hop runs.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   out_path = SCHEDULER_SHARD(array_index, cell_index, off_index)
%   out_path = SCHEDULER_SHARD(..., pair_limit)        % smoke: first pairs
%   out_path = SCHEDULER_SHARD(a, c, o, [], 'hardware') % follow-up
%
%   VARIANT 'hardware' (user, 2026-12-02): the same hops on hardware with the
%   [C2] combined error (design.hardware): truth = perturb_array_patterns of
%   the array per build, algorithms on the clean model. Packet seed seeds(1)
%   only, so every run pairs with a clean run of the main study; reduced arms;
%   off_index indexes design.hardware.off_kinds. Writes
%   results/scheduler_hw/sched_<array>_<cell>_<off>.mat, runs carrying 'build'.
%
%   Per pair and seed: one hop scenario (make_hop_scenario), first hop at the
%   pair's jammer, then 7 drawn hops; run_scheduled_loop scores every arm on
%   the same packets. Settings as point 3 (lambda 0.9, 20 MHz, CW tone at
%   +10.5 subcarriers, phi 0), clean hardware.
%
%   OFF GAPS (design.off_kinds):
%     relocate : 0 packets -- the jammer jumps between packets.
%     short    : 20 packets -- inside the null hold point 3 measured (73-155).
%     long     : DERIVED -- the predicted hold plus three horizons. The
%                jammer's eigenvalue at the ports is N * JNR_port (noise 1),
%                it decays by -10 log10(lambda) per packet to the
%                Marchenko-Pastur edge, then the classifier window
%                (3 horizons) must empty. Point 3's formula, per array/cell.
%
%   MAX SINR LOADING: 30 (delivered) and the [C5] rule
%   L = eps * N * SNR_port, eps = sqrt of the array's measured leak.
%
%   Launch: matlab -batch "cd <this folder>; scheduler_shard(1, 1, 3)"
%
%   Inputs:
%       array_index : row of design.arrays.
%       cell_index  : entry of design.cells.
%       off_index   : entry of design.off_kinds.
%       pair_limit  : OPTIONAL, first pairs only (smoke); [] for all.
%       variant     : OPTIONAL, 'clean' (default) or 'hardware'.
%
%   Outputs:
%       out_path : results/scheduler/sched_<array>_<cell>_<off>.mat with runs
%                  (struct array), pairs, design, settings, done_pairs.

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
if nargin < 5 || isempty(variant)
    variant = 'clean';
end
hardware = strcmp(variant, 'hardware');
if ~hardware && ~strcmp(variant, 'clean')
    error('scheduler_shard:Variant', 'variant must be ''clean'' or ''hardware'', not %s.', variant);
end
out_dir = fullfile(this_folder, 'results', 'scheduler');
if hardware
    out_dir = fullfile(this_folder, 'results', 'scheduler_hw');
end
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

% ────────────────── SETTINGS (as reaction_shard) ──────────────────

CARRIER_HZ       = 2.4e9;
MODULATION_ORDER = 64;
N_DATA_SYMBOLS   = 20;
PHI_DEG          = 0;
TONE_SUBCARRIERS = 10.5;
SEPARATION_DEG   = 10;          % sweep_statistics_design's in-scope rule

[~, design] = scheduler_design();
lambda  = design.forgetting_lambda;
horizon = round(1 / (1 - lambda));
cell_spec = design.cells(cell_index);
off_kind  = design.off_kinds{off_index};
if hardware
    off_kind = design.hardware.off_kinds{off_index};
end
ofdm    = wifi_numerology(MODULATION_ORDER, N_DATA_SYMBOLS);
tone_hz = TONE_SUBCARRIERS * ofdm.subcarrier_spacing_hz;

[measured, base, guard_deg] = load_measured_band_array(design.arrays(array_index, :), ofdm, ...
                                                       CARRIER_HZ, PHI_DEG);
pairs = scheduler_design(guard_deg);
smoke = nargin >= 4 && ~isempty(pair_limit);
if smoke
    pairs = pairs(1:pair_limit, :);
end
n_el = measured.n_elements;

rule_loading = 10 ^ (design.leak_eps2_db(array_index) / 20) * n_el * 10 ^ (cell_spec.snr_port_db / 10);
settings = struct('forgetting_lambda', lambda, 'horizon_steps', horizon, ...
                  'loadings', [30, round(rule_loading)], 'periods', design.periods, ...
                  'statistics', {design.statistics}, ...
                  'thresholds_db', design.thresholds_db, 'burst_steps', horizon, ...
                  'temp_lambda', design.temp_lambda, 'temp_steps', horizon, ...
                  'actions', {{'burst', 'reset', 'flush', 'lambda'}});
seeds  = design.seeds;
builds = 0;                                           % 0 = clean hardware
if hardware
    settings.periods       = design.hardware.periods;
    settings.statistics    = design.hardware.statistics;
    settings.thresholds_db = design.hardware.thresholds_db;
    settings.actions       = design.hardware.actions;
    seeds  = design.hardware.seed;
    builds = 1:numel(design.hardware.hardware_seeds);
end
truths = cell(1, numel(builds));
for b = 1:numel(builds)
    if builds(b) == 0
        truths{b} = measured;
    else
        truths{b} = perturb_array_patterns(measured, design.hardware.knobs, ...
                                           design.hardware.hardware_seeds(builds(b)));
    end
end

switch off_kind
    case 'relocate'
        off_steps = 0;
    case 'short'
        off_steps = design.short_off_steps;
    case 'long'
        edge = (1 + sqrt(n_el / ofdm.packet_length)) ^ 2;
        excess_db = 10 * log10(n_el * 10 ^ (cell_spec.jnr_port_db / 10) / edge);
        hold_steps = ceil(excess_db / (-10 * log10(lambda))) + 3 * horizon;
        off_steps = hold_steps + 3 * horizon;
end

out_path = fullfile(out_dir, sprintf('sched_%s_%s_%s.mat', base.name, cell_spec.name, off_kind));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
runs = [];
done_pairs = 0;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.settings, settings)
        runs = partial.runs;
        done_pairs = partial.done_pairs;
        outputs = partial.outputs; %#ok<NASGU>
        unit_names = partial.unit_names; %#ok<NASGU>
        fprintf('  resuming after %d finished pairs\n', done_pairs);
    end
end
fprintf('%s, %s, %s (off %d): %d pairs x %d seeds, loadings %s\n', base.name, cell_spec.name, ...
        off_kind, off_steps, size(pairs, 1), numel(seeds) * numel(builds), mat2str(settings.loadings));

clock_start = tic;
for p = done_pairs + 1:size(pairs, 1)
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, PHI_DEG);
    measured.profile = profile;

    candidate_deg = 0:90;
    keep = abs(candidate_deg - signal_deg) >= SEPARATION_DEG & ...
           abs(candidate_deg - signal_deg) > guard_deg(signal_deg + 1);
    candidate_deg = candidate_deg(keep);
    candidate_gain_db = arrayfun(@(j) port_gain_db(base, j, PHI_DEG), candidate_deg);

    snr_iso_db = cell_spec.snr_port_db - port_gain_db(base, signal_deg, PHI_DEG);
    jnr_iso_db = cell_spec.jnr_port_db - port_gain_db(base, jammer_deg, PHI_DEG);
    steady = make_ofdm_scenario( ...
        make_scenario(profile, 'steady', signal_deg, PHI_DEG, jammer_deg - signal_deg, ...
                      snr_iso_db, jnr_iso_db, lambda), 'cw', tone_hz, ofdm);

    for seed = seeds
    for b = 1:numel(builds)
        truth = truths{b};
        truth.profile = profile;
        spec = struct('pre_steps', 6 * horizon, 'on_steps', design.on_steps, ...
                      'off_steps', off_steps, 'n_hops', design.n_hops, ...
                      'min_hop_deg', design.min_hop_deg, 'candidate_deg', candidate_deg, ...
                      'candidate_gain_db', candidate_gain_db, 'hop_seed', seed + 1000 * p);
        scenario = make_hop_scenario(steady, spec, ofdm, lambda);
        scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);

        loop = run_scheduled_loop(measured, scenario, ofdm, settings, truth);

        entry = struct('pair', p, 'set', pairs(p, 1), 'signal_deg', signal_deg, 'seed', seed, ...
            'build', builds(b), ...
            'hop_theta_deg', scenario.hop_theta_deg, 'hop_start', scenario.hop_start, ...
            'hop_index', scenario.hop_index, 'jammer_on', scenario.jammer_on, ...
            'off_steps', off_steps, 'mer_same', loop.mer_same, 'mer_next', loop.mer_next, ...
            'mer_quiescent', loop.mer_quiescent, 'mer_oracle', loop.mer_oracle, ...
            'jump_db', loop.jump_db, 'music_theta_deg', loop.music_theta_deg, ...
            'scan_steps', [loop.units.scan_steps], 'trigger_steps', [loop.units.trigger_steps], ...
            'seconds', loop.seconds);
        if isempty(runs)
            runs = entry;
        else
            runs(end + 1) = entry; %#ok<AGROW>
        end
        outputs = loop.outputs; %#ok<NASGU>
        unit_names = {loop.units.name}; %#ok<NASGU>
        fprintf('    pair %d seed %d build %d: %d packets, hops %s, %.0f s [sim %.0f scan %.0f w %.0f score %.0f]\n', ...
                p, seed, builds(b), scenario.n_steps, mat2str(scenario.hop_theta_deg.'), toc(clock_start), ...
                loop.seconds);
    end
    end
    done_pairs = p;
    save(out_path, 'runs', 'pairs', 'design', 'settings', 'done_pairs', 'outputs', ...
         'unit_names', 'guard_deg', '-v7');
end
save(out_path, 'runs', 'pairs', 'design', 'settings', 'done_pairs', 'outputs', ...
     'unit_names', 'guard_deg', '-v7');
fprintf('wrote %s (%.0f s)\n', out_path, toc(clock_start));
end


% ────────────────────────── HELPERS ───────────────────────────────

function gain_db = port_gain_db(array, theta_deg, phi_deg)
% Mean realized gain of the elements toward one direction. Units: dBi.
steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, theta_deg, phi_deg);
gain_db = 10 * log10(mean(abs(steering) .^ 2));
end
