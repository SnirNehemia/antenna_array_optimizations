function out_path = fx_steady_shard(array_index, snr_index, pass, pair_limit)
% ══════════════════════════════════════════════════════════════════
% FX_STEADY_SHARD
% [M8-PRE fixes] F1-F3 on the E2 steady replay: w12_steady_shard's cases
% again (same packets and gaps), new contestants only, in a lean loop.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md, section "F1-F3")
% ══════════════════════════════════════════════════════════════════
%
%   out_path = FX_STEADY_SHARD(array_index, snr_index, pass)
%   out_path = FX_STEADY_SHARD(array_index, snr_index, pass, pair_limit)   % smoke
%
%   The stored replay keeps one MER per case, so this shard keeps the mean
%   error power of EVERY scored packet, per column, for the offline
%   selection: the pass's contestants, plus in the measuring pass max SINR
%   at the rule and the plain beam (F1's and F2's alternatives).
%
%   PAIRING. The case's MER over the scored packets (closed form, as
%   w12_steady_shard) must equal the stored w12_steady value for gap_guard
%   (both passes) and, in the measuring pass, for max_sinr_rule and the
%   quiescent beam (1e-9 dB), with the same case metadata.
%   HIGH SNR (snr_index 4..5: fx_design().high_snr_port_db, 25 / 30 dB):
%   nothing is stored, so the case runs UNPAIRED (measuring pass only) and
%   its metadata and oracle are computed here exactly as w12_steady_shard
%   does (wideband oracle at the last scored packet, closed-form MER).
%
%   Inputs:
%       array_index : 1 irregular_array_4, 2 patchs_with_monopoles.
%       snr_index   : 1, 2, 3 for port SNR 0, 5, 20 (the replayed SNRs);
%                     4, 5 for fx_design().high_snr_port_db (25, 30; unpaired).
%       pass        : 'measure' or 'live' (fx_design).
%       pair_limit  : OPTIONAL positive integer (smoke).
%
%   Output:
%       out_path : m8_prework/results/fx/<array>_steady_snr<SNR>_<pass>.mat with
%                  meta (E2's columns, oracle last), errors {n_cases x 1}
%                  (n_scored x n_columns mean error power per packet), fixlogs
%                  {n_cases x 1} (n_scored x 10 x n_logged), COLUMNS, LOGGED.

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
data_dir = fullfile(ofdm_folder, '..', '..', 'data');
out_dir  = fullfile(this_folder, 'results', 'fx');
if ~exist(out_dir, 'dir'), mkdir(out_dir); end

REPLAYED_SNR   = [0, 5, 20];
CARRIER_HZ     = 2.4e9;
PAIRING_TOL_DB = 1e-9;
GAP_SAMPLES    = 320;

design = loading_ofdm_design();
d = w12_design();
dx = fx_design();
if ~ismember(pass, fieldnames(dx.methods))
    error('fx_steady_shard:Pass', 'pass must be ''measure'' or ''live''; got ''%s''.', pass);
end
smoke = nargin >= 4 && ~isempty(pair_limit);

lambda   = design.forgetting_lambda;
horizon  = round(1 / (1 - lambda));
settle   = 3 * horizon;
phi_deg  = design.phi_deg;
snr_list = [REPLAYED_SNR, dx.high_snr_port_db];
if snr_index < 1 || snr_index > numel(snr_list) || snr_index ~= round(snr_index)
    error('fx_steady_shard:Snr', 'snr_index must be 1..%d.', numel(snr_list));
end
snr_port = snr_list(snr_index);
paired   = snr_index <= numel(REPLAYED_SNR);
if ~paired && ~strcmp(pass, 'measure')
    error('fx_steady_shard:Unpaired', 'Above the replayed SNRs only the measuring pass runs.');
end
n_jnr    = numel(design.jnr_port_db);
n_var    = size(design.variants, 1);
ofdm     = wifi_numerology(design.modulation_order, design.n_data_symbols);
tone_hz  = design.tone_subcarriers * ofdm.subcarrier_spacing_hz;

methods = dx.methods.(pass);
if strcmp(pass, 'measure')
    methods = [methods, {'max_sinr_rule'}];
    COLUMNS = [methods, {'plain'}];
else
    COLUMNS = methods;
end
LOGGED = find(~strcmp(methods, 'max_sinr_rule'));

% ── the array, measured band (as w12_steady_shard) ──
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
eps_1x = sqrt(10 ^ (d.eps2_1x_db.(base.name) / 10));
loading_rule = eps_1x * measured.n_elements * 10 ^ (snr_port / 10);

truths = cell(1, numel(design.hardware_seeds) + 1);
truths{1} = measured;
for b = 1:numel(design.hardware_seeds)
    truths{b + 1} = perturb_array_patterns(measured, design.combined, design.hardware_seeds(b));
end

META_COLUMNS = {'pair', 'set', 'signal_deg', 'jammer_deg', 'variant', 'scale', 'build', ...
                'noise_seed', 'snr_port_db', 'jnr_port_db', 'snr_iso_db', 'jnr_iso_db', 'oracle'};  % w12_steady_shard's
stored = [];
check = cell(0, 2);
if paired
    stored_path = fullfile(this_folder, 'results', 'w12_steady', sprintf('%s_snr%d.mat', base.name, snr_port));
    if ~exist(stored_path, 'file')
        error('fx_steady_shard:NoStored', 'The stored replay %s is the pairing check; it is missing.', stored_path);
    end
    stored = load(stored_path, 'meta', 'mer', 'names', 'pairs', 'row', 'loading_rule');
    if ~isequal(stored.pairs(1:n_pairs, :), pairs) || abs(stored.loading_rule - loading_rule) > 1e-12 || ...
       size(stored.meta, 2) ~= numel(META_COLUMNS)
        error('fx_steady_shard:StoredDesign', 'The stored replay has another design.');
    end
    check = {'gap_guard', 'gap_guard'};
    if strcmp(pass, 'measure')
        check = [check; {'max_sinr_rule', 'max_sinr_rule'; 'plain', 'quiescent'}];
    end
end

n_cases = n_pairs * n_var * n_jnr;
meta    = zeros(n_cases, numel(META_COLUMNS));
errors  = cell(n_cases, 1);
fixlogs = cell(n_cases, 1);
out_path = fullfile(out_dir, sprintf('%s_steady_snr%d_%s.mat', base.name, snr_port, pass));
if smoke
    out_path = strrep(out_path, '.mat', '_smoke.mat');
end
row = 0;
first_pair = 1;
if exist(out_path, 'file')
    partial = load(out_path);
    if isequal(partial.pairs, pairs) && isequal(partial.COLUMNS, COLUMNS) && isequal(partial.dx, dx) && ...
       mod(partial.row, n_var * n_jnr) == 0
        row = partial.row;
        meta(1:row, :) = partial.meta(1:row, :);
        errors(1:row)  = partial.errors(1:row);
        fixlogs(1:row) = partial.fixlogs(1:row);
        first_pair = row / (n_var * n_jnr) + 1;
        fprintf('  resuming after %d finished pairs\n', first_pair - 1);
    end
end

fprintf('%s, port SNR %d, %s: %d pairs x %d variants x %d JNR, L_rule %.1f, paired %d\n', ...
        base.name, snr_port, pass, n_pairs, n_var, n_jnr, loading_rule, paired);
clock_start = tic;
for p = first_pair:n_pairs
    signal_deg = pairs(p, 2);
    jammer_deg = pairs(p, 3);
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    measured.profile = profile;
    clean_signal = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    clean_jammer = steering_vector(base.element_patterns, base.theta_deg, base.phi_deg, jammer_deg, phi_deg);
    signal_centre = steering_vector(measured.element_patterns, measured.theta_deg, measured.phi_deg, ...
                                    signal_deg, phi_deg);
    plain = quiescent_weights(signal_centre);         % run_ofdm_closed_loop's quiescent beam
    snr_iso_db = snr_port - 10 * log10(mean(abs(clean_signal) .^ 2));
    for ji = 1:n_jnr
        jnr_iso_db = design.jnr_port_db(ji) - 10 * log10(mean(abs(clean_jammer) .^ 2));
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
            if ~paired                                   % as w12_steady_shard, before the noise stream
                oracle = predict_cw_mer_db(wideband_oracles(scenario, scored(end), truth, ofdm), ...
                                           scenario, scored(end), truth, ofdm);
            end
            scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
            factory = @() gap_source(scenario, truth, ofdm, GAP_SAMPLES, seed + d.gap_seed_offset);
            [extras, fix_logs] = fx_extras(dx, factory, loading_rule, methods);
            n_steps = scenario.n_steps;
            weights = complex(nan(truth.n_elements, n_steps, numel(COLUMNS)));
            for t = 1:n_steps
                packet = simulate_ofdm_packet(scenario, t, truth, ofdm);
                for m = 1:numel(methods)
                    weights(:, t, m) = extras(m).weights_fn(measured, [], [], packet.samples);
                end
            end
            if strcmp(pass, 'measure')
                weights(:, :, end) = repmat(plain, 1, n_steps);
            end
            err = zeros(numel(scored), numel(COLUMNS));
            for k = 1:numel(scored)
                for c = 1:numel(COLUMNS)
                    [~, subcarrier_db] = predict_cw_mer_db(weights(:, scored(k), c), scenario, scored(k), truth, ofdm);
                    err(k, c) = mean(10 .^ (-subcarrier_db / 10));
                end
            end
            row = row + 1;
            if paired
                meta(row, :) = stored.meta(row, :);
                if ~isequal(stored.meta(row, 1:8), [p, pairs(p, :), v, scale, build, seed]) || ...
                   stored.meta(row, 10) ~= design.jnr_port_db(ji)
                    error('fx_steady_shard:StoredOrder', 'Stored case %d is another case.', row);
                end
            else
                meta(row, :) = [p, pairs(p, :), v, scale, build, seed, snr_port, design.jnr_port_db(ji), ...
                                snr_iso_db, jnr_iso_db, oracle];
            end
            if ~all(isfinite(err(:))) || ~all(isfinite(weights(:))) || ~all(isfinite(meta(row, :)))
                error('fx_steady_shard:NonFinite', 'Non-finite score or weights: case %d.', row);
            end
            case_mer = -10 * log10(mean(err, 1));
            for c = 1:size(check, 1)
                mine = case_mer(strcmp(COLUMNS, check{c, 1}));
                theirs = stored.mer(row, strcmp(stored.names, check{c, 2}));
                if ~(abs(mine - theirs) <= PAIRING_TOL_DB)
                    error('fx_steady_shard:NotPaired', '%s differs from the stored case %d by %.3g dB.', ...
                          check{c, 1}, row, mine - theirs);
                end
            end
            entries = zeros(numel(scored), 10, numel(LOGGED));
            for m = 1:numel(LOGGED)
                log_all = fix_logs{LOGGED(m)}();
                entries(:, :, m) = log_all(scored, :);
            end
            errors{row} = single(err);
            fixlogs{row} = single(entries);
        end
    end
    fprintf('  pair %d/%d done, %d/%d cases, %.0f s\n', p, n_pairs, row, n_cases, toc(clock_start));
    save(out_path, 'row', 'meta', 'META_COLUMNS', 'errors', 'fixlogs', 'COLUMNS', 'LOGGED', 'pairs', 'dx', ...
         'loading_rule', 'snr_port', 'paired', '-v7');
end
save(out_path, 'row', 'meta', 'META_COLUMNS', 'errors', 'fixlogs', 'COLUMNS', 'LOGGED', 'pairs', 'dx', ...
     'loading_rule', 'snr_port', 'paired', '-v7');
fprintf('wrote %s in %.0f s\n', out_path, toc(clock_start));
end
