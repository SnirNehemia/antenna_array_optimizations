function out_path = agnostic_steady_shard(array_index, snr_index, pair_limit)
% ══════════════════════════════════════════════════════════════════
% AGNOSTIC_STEADY_SHARD
% The protocol-agnostic beamformers (gap, spectral) on the loading study's E2
% cases, replayed
% packet for packet.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = AGNOSTIC_STEADY_SHARD(array_index, snr_index)
%   out_path = AGNOSTIC_STEADY_SHARD(array_index, snr_index, pair_limit)   % smoke
%
%   Every pair x variant x port JNR of loading_ofdm_design at one port SNR,
%   built exactly as loading_ofdm_shard builds them (same pairs, hardware
%   builds, noise seeds, scenarios). The extra approaches draw no random
%   numbers, so the packets are the same packets: the built-in columns
%   (quiescent, detect & null, max SINR L30) are checked equal, case by case,
%   to E2's stored file, and the analysis takes max SINR at every other L and
%   the selective null from that file.
%
%   NEW COLUMNS (agnostic_extras; a fresh state and gap stream per run):
%       gap_l1                MVDR on the silent blocks a power detector finds
%       gap_ideal_l1          diagnostic: the same with perfect gap timing
%       spectral_l1           MVDR on the jammer's own FFT bins, signal subtracted
%   The gap samples come from their own random stream (seed + GAP_SEED_OFFSET),
%   so the packets are untouched and the pairing check still holds.
%
%   PER CASE it stores mer / ltf (closed-form MER on the truth / after the
%   Wi-Fi receiver's LTF equalisation, mean over the scored packets), the
%   meta row (E2's columns), and the mean over the scored packets of the
%   gap_l1 diagnostic (gap_diag: share of gap / packet blocks taken as silent)
%   and of the spectral_l1 diagnostic (spectral_diag: jammer bins, jammer dB).
%
%   RESUMES after the last finished pair of an existing file of this design.
%
%   Launch: matlab -batch "cd <this folder>; agnostic_steady_shard(1, 4)"
%
%   Inputs:
%       array_index : row of design.arrays (1 irregular_array_4, 2 patchs).
%       snr_index   : entry of design.snr_port_db ({0, 5, 10, 20}).
%       pair_limit  : OPTIONAL positive integer, or [].
%
%   Output:
%       out_path : agnostic_pilot/results/steady/<array>_snr<SNR>.mat.

this_folder    = fileparts(mfilename('fullpath'));
ofdm_folder    = fileparts(this_folder);
loading_folder = fullfile(ofdm_folder, 'loading_window');
addpath(this_folder);
addpath(ofdm_folder);
addpath(loading_folder);
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');   % stated in the E2 report
data_dir = fullfile(ofdm_folder, '..', '..', 'data');
out_dir  = fullfile(this_folder, 'results', 'steady');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

design = loading_ofdm_design();
smoke = nargin >= 3 && ~isempty(pair_limit);

CARRIER_HZ       = 2.4e9;
BUILT_IN_LOADING = 30;            % run_ofdm_closed_loop's own max SINR, as E2
PAIRING_TOL_DB   = 1e-9;          % built-in columns against E2's file

lambda   = design.forgetting_lambda;
horizon  = round(1 / (1 - lambda));
settle   = 3 * horizon;
phi_deg  = design.phi_deg;
snr_port = design.snr_port_db(snr_index);
n_jnr    = numel(design.jnr_port_db);
n_var    = size(design.variants, 1);

ofdm    = wifi_numerology(design.modulation_order, design.n_data_symbols);
tone_hz = design.tone_subcarriers * ofdm.subcarrier_spacing_hz;

GAP_SEED_OFFSET  = 7919;
extra_names = agnostic_extras();
names = [{'quiescent', 'detect_and_null', 'max_sinr_l30'}, extra_names];
n_app = numel(names);
GAP_EXTRA      = find(strcmp(extra_names, 'gap_l1'));
SPECTRAL_EXTRA = find(strcmp(extra_names, 'spectral_l1'));

% ── the array, measured band (as loading_ofdm_shard) ──
folder = design.arrays{array_index, 1};
base = make_array(fullfile(data_dir, folder), design.arrays{array_index, 3}, 0, phi_deg);
guard_deg = zeros(1, 61);
for signal_deg = 0:60
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    guard_deg(signal_deg + 1) = profile.guard_deg;
    if ~profile.is_target_illuminated
        guard_deg(signal_deg + 1) = Inf;
    end
end
pairs = pattern_noise_design(guard_deg);
if smoke
    pairs = pairs(1:pair_limit, :);
end
n_pairs = size(pairs, 1);

cache = load(fullfile(ofdm_folder, 'results', sprintf('phase_centres_%s.mat', base.name)), ...
             'offsets_wavelengths');
linear = add_wideband_geometry(base, cache.offsets_wavelengths, CARRIER_HZ, ofdm);
[cube, frequencies_hz, theta_deg, phi_grid] = ...
    load_ffs_sweep(fullfile(data_dir, design.arrays{array_index, 2}), design.arrays{array_index, 3});
measured = add_sweep_patterns(linear, cube, frequencies_hz, theta_deg, phi_grid);
clear cube linear

truths = cell(1, numel(design.hardware_seeds) + 1);   % {clean, build 1..3}
truths{1} = measured;
for b = 1:numel(design.hardware_seeds)
    truths{b + 1} = perturb_array_patterns(measured, design.combined, design.hardware_seeds(b));
end

% ── E2's file, for the pairing check ──
e2_path = fullfile(loading_folder, 'results', 'ofdm', sprintf('%s_snr%d.mat', base.name, snr_port));
if ~exist(e2_path, 'file')
    error('agnostic_steady_shard:NoE2', 'E2 result %s is missing; it is the comparison.', e2_path);
end
e2 = load(e2_path, 'meta', 'mer', 'names', 'pairs');
if ~isequal(e2.names(1:3), names(1:3)) || ~isequal(e2.pairs(1:n_pairs, :), pairs)
    error('agnostic_steady_shard:E2Design', 'E2''s file does not have this design''s pairs / approaches.');
end

meta_columns = {'pair', 'set', 'signal_deg', 'jammer_deg', 'variant', 'scale', 'build', ...
                'noise_seed', 'snr_port_db', 'jnr_port_db', 'snr_iso_db', 'jnr_iso_db', 'oracle'};
n_cases = n_pairs * n_var * n_jnr;
meta        = zeros(n_cases, numel(meta_columns));
mer         = zeros(n_cases, n_app);
ltf         = zeros(n_cases, n_app);
gap_diag      = zeros(n_cases, 2);
spectral_diag = zeros(n_cases, 2);

out_path = fullfile(out_dir, sprintf('%s_snr%d.mat', base.name, snr_port));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
row = 0;
first_pair = 1;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.names, names) && ...
       isequal(partial.design, design) && mod(partial.row, n_var * n_jnr) == 0
        row = partial.row;
        meta(1:row, :) = partial.meta(1:row, :);
        mer(1:row, :)  = partial.mer(1:row, :);
        ltf(1:row, :)  = partial.ltf(1:row, :);
        gap_diag(1:row, :)      = partial.gap_diag(1:row, :);
        spectral_diag(1:row, :) = partial.spectral_diag(1:row, :);
        first_pair = row / (n_var * n_jnr) + 1;
        fprintf('  resuming after %d finished pairs\n', first_pair - 1);
    end
end

fprintf('%s, port SNR %d: %d pairs x %d variants x %d JNR, %d approaches\n', ...
        base.name, snr_port, n_pairs, n_var, n_jnr, n_app);
clock_start = tic;
for p = first_pair:n_pairs
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    measured.profile = profile;
    clean_signal = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    clean_jammer = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, jammer_deg, phi_deg);
    signal_port_db = 10 * log10(mean(abs(clean_signal) .^ 2));
    jammer_port_db = 10 * log10(mean(abs(clean_jammer) .^ 2));
    snr_iso_db = snr_port - signal_port_db;
    for ji = 1:n_jnr
        jnr_iso_db = design.jnr_port_db(ji) - jammer_port_db;
        scenario0 = make_ofdm_scenario( ...
            make_scenario(profile, 'steady', signal_deg, phi_deg, jammer_deg - signal_deg, ...
                          snr_iso_db, jnr_iso_db, lambda), 'cw', tone_hz, ofdm);
        scored = settle:scenario0.n_steps;
        for v = 1:n_var
            scale = design.variants(v, 1);
            build = design.variants(v, 2);
            seed  = design.noise_seeds(design.variants(v, 3));
            truth = truths{build + 1};
            truth.profile = profile;
            scenario = scenario0;
            oracle = predict_cw_mer_db(wideband_oracles(scenario, scored(end), truth, ofdm), ...
                                       scenario, scored(end), truth, ofdm);
            scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
            extras = agnostic_extras(lambda, scenario, truth, ofdm, seed + GAP_SEED_OFFSET);   % fresh state
            run = run_ofdm_closed_loop(measured, scenario, ofdm, lambda, horizon, ...
                                       BUILT_IN_LOADING, extras, truth);
            if ~isequal(run.names(4:end), names(4:end))
                error('agnostic_steady_shard:Names', 'Approach order changed in run_ofdm_closed_loop.');
            end
            row = row + 1;
            for a = 1:n_app
                mer(row, a) = mer_over(run.weights(:, :, a), scored, scenario, truth, ofdm);
                error_power = run.error_power(scored, :, a);
                ltf(row, a) = -10 * log10(mean(error_power(:)));
            end
            gap_diag(row, :)      = mean(run.extra_diagnostic(scored, GAP_EXTRA, :), 1);
            spectral_diag(row, :) = mean(run.extra_diagnostic(scored, SPECTRAL_EXTRA, :), 1);
            meta(row, :) = [p, pairs(p, :), v, scale, build, seed, snr_port, ...
                            design.jnr_port_db(ji), snr_iso_db, jnr_iso_db, oracle];

            % Trap 1 of the rewrite brief: a run that completes is not a run that worked.
            if ~all(isfinite([oracle, mer(row, :), ltf(row, :), gap_diag(row, :), spectral_diag(row, :)]))
                error('agnostic_steady_shard:NonFinite', 'Non-finite score: pair %d, variant %d, JNR %d.', ...
                      p, v, design.jnr_port_db(ji));
            end
            % Pairing: the same packets as E2, so the same built-in scores.
            if max(abs([meta(row, :) - e2.meta(row, :), mer(row, 1:3) - e2.mer(row, 1:3)])) > PAIRING_TOL_DB
                error('agnostic_steady_shard:NotPaired', ...
                      'Case %d differs from E2''s (pair %d, variant %d, JNR %d): not the same packets.', ...
                      row, p, v, design.jnr_port_db(ji));
            end
        end
    end
    fprintf('  pair %d/%d done, %d/%d cases, %.0f s\n', p, n_pairs, row, n_cases, toc(clock_start));
    save(out_path, 'row', 'meta', 'meta_columns', 'mer', 'ltf', 'names', 'gap_diag', ...
         'spectral_diag', 'pairs', 'design', '-v7');                 % partial results survive
end
save(out_path, 'row', 'meta', 'meta_columns', 'mer', 'ltf', 'names', 'gap_diag', ...
     'spectral_diag', 'pairs', 'design', '-v7');
fprintf('wrote %s in %.0f s\n', out_path, toc(clock_start));
end

% ────────────────────────── HELPERS ───────────────────────────────

function mer_db = mer_over(weights, scored, scenario, array, ofdm)
% Closed-form MER of one approach's weights on one truth (as loading_ofdm_shard).
error_power = zeros(numel(scored), numel(ofdm.data_bins));
for k = 1:numel(scored)
    [~, subcarrier_db] = predict_cw_mer_db(weights(:, scored(k)), scenario, scored(k), array, ofdm);
    error_power(k, :) = 10 .^ (-subcarrier_db / 10);
end
mer_db = -10 * log10(mean(error_power(:)));
end
