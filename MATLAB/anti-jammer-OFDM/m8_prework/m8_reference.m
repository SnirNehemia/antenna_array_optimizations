function out_path = m8_reference(out_path)
% ══════════════════════════════════════════════════════════════════
% M8_REFERENCE
% [M8] The pre-work numbers the Milestone 8 deliverable's reproduction
% tests check against, extracted from the stored shards into one file.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = M8_REFERENCE(out_path)
%
%   The deliverable (Milestone 8/source) refers to no research folder, so
%   its tests read this file instead of the shards. Nothing is recomputed:
%   every number is copied from a stored shard.
%
%   THE SHIPPED GAP MVDR IS DERIVED, as analyze_fx did: the measuring pass's
%   'guard_f3m' (F3, F1 measuring with T1 = Inf) has the shipped method's
%   gap weights, and its fix log holds F1's block-max ratio (column 6).
%   Where that ratio exceeds T1 = 2 dB the shipped method uses max SINR at
%   the rule, whose score is stored beside it. (test_fx T4: with F1 on, the
%   weights are max_sinr_buffer's exactly.)
%
%   CONTENTS
%     steady : the steady replay (fx_steady_shard, measuring pass): both
%              arrays x port SNR 0 / 5 / 20 x JNR 20 / 40 x pair 1 x clean
%              (variant 1) and combined (variant 4), plus SNR 25 / 30 at
%              JNR 40, combined. Per scored packet (30..60) the error ratio
%              mean_c r_c of [gap MVDR shipped, max SINR at the rule, plain],
%              and the F1 switches.
%     w5     : W5 cells (w5_shard + fx_w5_shard), both arrays, SNR 20,
%              JNR 20, pair 1, combined build 1 with seed 20260912:
%              partial_centre, p160_d50, locked2080_d50, p200000_d10. Per
%              packet MER and SINR of [gap MVDR shipped, max SINR, oracle,
%              plain], the no-jammer reference, the F1 switches, the phase.
%     w6     : the W6 table's formula rows at 1x for the two arrays, and the
%              signal directions it averaged over.
%     steady_grid : every case of the steady replay at port SNR 5 and 20,
%              both arrays (12 pairs x 6 variants x 6 JNRs each): its design
%              (pair, build, seed, loading) and the per-run MER over the
%              scored packets of [gap MVDR shipped, max SINR at the rule,
%              plain] and the stored oracle MER. For the deliverable's
%              validation report, which re-runs every case (added 2026-12-16).
%     knobs, hardware_seeds : the combined errors and the builds' seeds.
%
%   Input:
%       out_path : the .mat file to write.

this_folder = fileparts(mfilename('fullpath'));
ofdm_folder = fileparts(this_folder);
addpath(this_folder); addpath(ofdm_folder); addpath(fullfile(ofdm_folder, 'loading_window'));
addpath(fullfile(ofdm_folder, 'agnostic_pilot'));
addpath(fullfile(ofdm_folder, '..', 'antijam_clear')); addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');
results = fullfile(this_folder, 'results');
T1_DB = 2;
ARRAYS = {'irregular_array_4', 'Sparse_sweep', 'Copol'; ...
          'patchs_with_monopoles', 'patchs_with_monopoles_sweep', 'Cross'};
design = loading_ofdm_design();
d5 = w5_design();

% ────────────────────────── STEADY ────────────────────────────────

steady = struct('array', {}, 'sweep', {}, 'component', {}, 'snr_port_db', {}, 'jnr_port_db', {}, ...
                'pair', {}, 'build', {}, 'seed', {}, 'loading', {}, 'tone_hz', {}, 'n_steps', {}, ...
                'scored', {}, 'err', {}, 'switched', {});
cells = [0 20 1; 0 20 4; 0 40 1; 0 40 4; 5 20 1; 5 20 4; 5 40 1; 5 40 4; ...
         20 20 1; 20 20 4; 20 40 1; 20 40 4; 25 40 4; 30 40 4];
n_var = size(design.variants, 1);
n_jnr = numel(design.jnr_port_db);
for a = 1:size(ARRAYS, 1)
    for c = 1:size(cells, 1)
        [snr, jnr, v] = deal(cells(c, 1), cells(c, 2), cells(c, 3));
        s = load(fullfile(results, 'fx', sprintf('%s_steady_snr%d_measure.mat', ARRAYS{a, 1}, snr)));
        ji = find(design.jnr_port_db == jnr);
        row = (1 - 1) * n_var * n_jnr + (ji - 1) * n_var + v;      % pair 1
        m = s.meta(row, :);
        if m(1) ~= 1 || m(5) ~= v || m(9) ~= snr || m(10) ~= jnr
            error('m8_reference:Row', 'Steady row %d is another case.', row);
        end
        err = double(s.errors{row});                                % (31 x 4): COLUMNS
        logs = double(s.fixlogs{row});                              % (31 x 10 x 2): LOGGED
        f3m = find(strcmp(s.COLUMNS, 'guard_f3m'));
        ms = find(strcmp(s.COLUMNS, 'max_sinr_rule'));
        pl = find(strcmp(s.COLUMNS, 'plain'));
        switched = logs(:, 6, s.LOGGED == f3m) > T1_DB;
        shipped = err(:, f3m);
        shipped(switched) = err(switched, ms);
        steady(end + 1) = struct('array', ARRAYS{a, 1}, 'sweep', ARRAYS{a, 2}, 'component', ARRAYS{a, 3}, ...
            'snr_port_db', snr, 'jnr_port_db', jnr, 'pair', [m(3), 0, m(4), 0], 'build', m(7), ...
            'seed', m(8), 'loading', s.loading_rule, ...
            'tone_hz', design.tone_subcarriers * 312.5e3, 'n_steps', 60, 'scored', 30:60, ...
            'err', [shipped, err(:, ms), err(:, pl)], 'switched', switched); %#ok<AGROW>
    end
end

% ────────────────────────── STEADY GRID ───────────────────────────

steady_grid = struct('array', {}, 'snr_port_db', {}, 'jnr_port_db', {}, 'pair', {}, 'variant', {}, ...
                     'build', {}, 'seed', {}, 'loading', {}, 'mer', {}, 'oracle_mer', {}, 'n_switched', {});
for a = 1:size(ARRAYS, 1)
    for snr = [5, 20]
        s = load(fullfile(results, 'fx', sprintf('%s_steady_snr%d_measure.mat', ARRAYS{a, 1}, snr)));
        f3m = find(strcmp(s.COLUMNS, 'guard_f3m'));
        ms = find(strcmp(s.COLUMNS, 'max_sinr_rule'));
        pl = find(strcmp(s.COLUMNS, 'plain'));
        for row = 1:size(s.meta, 1)
            m = s.meta(row, :);
            err = double(s.errors{row});
            logs = double(s.fixlogs{row});
            switched = logs(:, 6, s.LOGGED == f3m) > T1_DB;
            shipped = err(:, f3m);
            shipped(switched) = err(switched, ms);
            mer = -10 * log10(mean([shipped, err(:, ms), err(:, pl)], 1));
            steady_grid(end + 1) = struct('array', ARRAYS{a, 1}, 'snr_port_db', m(9), 'jnr_port_db', m(10), ...
                'pair', [m(3), 0, m(4), 0], 'variant', m(5), 'build', m(7), 'seed', m(8), ...
                'loading', s.loading_rule, 'mer', mer, 'oracle_mer', m(13), ...
                'n_switched', sum(switched)); %#ok<AGROW>
        end
    end
end

% ────────────────────────── W5 ────────────────────────────────────

w5 = struct('array', {}, 'sweep', {}, 'component', {}, 'setting', {}, 'snr_port_db', {}, ...
            'jnr_port_db', {}, 'pair', {}, 'build', {}, 'seed', {}, 'phase', {}, 'loading', {}, ...
            'n_steps', {}, 'mer', {}, 'sinr', {}, 'nojam_mer', {}, 'nojam_sinr', {}, 'switched', {});
SETTINGS = {'partial_centre', 'p160_d50', 'locked2080_d50', 'p200000_d10'};
for a = 1:size(ARRAYS, 1)
    for k = 1:numel(SETTINGS)
        setting = d5.settings(strcmp({d5.settings.name}, SETTINGS{k}));
        w = load(fullfile(results, 'w5', sprintf('%s_%s_s20.mat', ARRAYS{a, 1}, SETTINGS{k})));
        f = load(fullfile(results, 'fx', sprintf('%s_%s_s20_measure.mat', ARRAYS{a, 1}, SETTINGS{k})));
        j = find([w.runs.jnr] == 20 & [w.runs.pair] == 1 & [w.runs.build] == 1 & [w.runs.seed] == 20260912);
        jf = find([f.runs.jnr] == 20 & [f.runs.pair] == 1 & [f.runs.build] == 1 & [f.runs.seed] == 20260912);
        if numel(j) ~= 1 || numel(jf) ~= 1 || w.runs(j).phase ~= f.runs(jf).phase
            error('m8_reference:W5', 'No unique W5 run for %s %s.', ARRAYS{a, 1}, SETTINGS{k});
        end
        r = w.runs(j);
        rf = f.runs(jf);
        f3m = find(strcmp(f.COLUMNS, 'guard_f3m'));
        cols = [find(strcmp(w.METHODS, 'max_sinr_rule')), find(strcmp(w.METHODS, 'oracle')), ...
                find(strcmp(w.METHODS, 'plain'))];
        switched = double(rf.fixlog(:, 6, f.LOGGED == f3m)) > T1_DB;
        mer = [double(rf.mer(:, f3m)), double(r.mer(:, cols))];
        sinr = [double(rf.sinr(:, f3m)), double(r.sinr(:, cols))];
        mer(switched, 1) = mer(switched, 2);
        sinr(switched, 1) = sinr(switched, 2);
        w5(end + 1) = struct('array', ARRAYS{a, 1}, 'sweep', ARRAYS{a, 2}, 'component', ARRAYS{a, 3}, ...
            'setting', setting, 'snr_port_db', 20, 'jnr_port_db', 20, 'pair', [r.signal_deg, 0, r.jammer_deg, 0], ...
            'build', r.build, 'seed', r.seed, 'phase', r.phase, 'loading', w.loading_rule, ...
            'n_steps', w.n_steps, 'mer', mer, 'sinr', sinr, 'nojam_mer', r.nojam_mer, ...
            'nojam_sinr', r.nojam_sinr, 'switched', switched); %#ok<AGROW>
    end
end

% ────────────────────────── W6 ────────────────────────────────────

t = load(fullfile(results, 'w6_eps_table_b20.mat'));
lw = loading_window_design();
w6 = struct('array', {}, 'formula_mean_db', {}, 'formula_median_db', {}, 'mc_median_db', {}, ...
            'signal_deg', {});
for a = 1:size(ARRAYS, 1)
    row = strcmp(t.T.array, ARRAYS{a, 1}) & t.T.scale == 1;
    base = make_array(fullfile(ofdm_folder, '..', '..', 'data', ARRAYS{a, 1}), ARRAYS{a, 3}, 0, lw.phi_deg);
    guard_deg = zeros(1, 61);
    for sd = 0:60
        pr = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, sd, lw.phi_deg);
        guard_deg(sd + 1) = pr.guard_deg;
        if ~pr.is_target_illuminated, guard_deg(sd + 1) = Inf; end
    end
    all_pairs = sweep_statistics_design(guard_deg);
    pairs = all_pairs(all_pairs(:, 1) == lw.pair_set, 2:3);
    w6(end + 1) = struct('array', ARRAYS{a, 1}, 'formula_mean_db', t.T.formula_mean_db(row), ...
        'formula_median_db', t.T.formula_median_db(row), 'mc_median_db', t.T.mc_median_db(row), ...
        'signal_deg', pairs(:, 1).'); %#ok<AGROW>
end

knobs = design.combined;
hardware_seeds = design.hardware_seeds;
provenance = sprintf('m8_reference, %s: fx steady (cases and grid) + W5 + fx W5 measuring shards, W6 table b20; T1 = %g dB', ...
                     datestr(now, 'yyyy-mm-dd'), T1_DB);
save(out_path, 'steady', 'steady_grid', 'w5', 'w6', 'knobs', 'hardware_seeds', 'provenance', '-v7');
fprintf('wrote %s: %d steady, %d grid cases, %d W5, %d W6\n', out_path, numel(steady), numel(steady_grid), ...
        numel(w5), numel(w6));
end
