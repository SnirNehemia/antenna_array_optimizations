function rules = analyze_loading_rules()
% ══════════════════════════════════════════════════════════════════
% ANALYZE_LOADING_RULES
% E3: choose the deployment rule for the loading (and the selective null's
% threshold) from E1 and E2, and score it under a misconfigured SNR.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   rules = ANALYZE_LOADING_RULES()
%
%   Reads results/loading_window.mat (E1) and results/loading_ofdm.mat (E2);
%   runs no simulation.
%
%   A RULE maps configured quantities -- the array's N and the NOMINAL port
%   SNR -- to one setting. It never reads the live covariance (adaptive
%   loading is closed, brief section 3.1). Candidates:
%     L30          the delivered constant L = 30.
%     L_const      the single constant L with the least worst regret.
%     L_rule       L = c N SNR_nom, one c for every array (plan D5).
%     L_rule_rob   the same, c fitted with the SNR misconfigured by +-10 dB.
%     L_rule_top   the same, c fitted for a nominal SNR at the TOP of a 10 dB
%                  range (actual = nominal - 0 / 5 / 10 dB). Under-loading
%                  cancels the signal, over-loading only costs depth, so a
%                  deployment that knows its SNR range should quote its top.
%     tau_rule_top the selective null's rule fitted the same way.
%     L_rule_arr   L = c N SNR_nom, c per array (needs per-array tuning).
%     tau_const    the selective null at one constant tau.
%     tau_rule     the selective null at tau = c N SNR_nom, one c.
%   FITTED on E1 at the C2 calibration class (1x), over all 7 arrays, to
%   minimise the worst regret. SCORED everywhere else: E1 at clean / 1/2x /
%   2x (a wrong calibration class), and E2 (packets).
%
%   REGRET of a rule in a cell = its median loss minus the median loss of the
%   best loading in that cell (plan rule (d)). Negative is possible for the
%   selective null (it beats every loading there).
%
%   MISCONFIGURATION: the deployment's nominal SNR is actual + delta,
%   delta in {-10, 0, +10} dB; the rule computes its setting from the nominal
%   while the cell is at the actual.
%
%   L between grid points is interpolated in log L (the loss is smooth in L).
%   tau is snapped to the nearest grid point in log tau: the selective null
%   is a switch, and interpolating across its cliff would invent a loss
%   nobody gets.
%
%   Output:
%       rules : struct, also saved to results/loading_rules.{mat,json}.

this_folder = fileparts(mfilename('fullpath'));
results_dir = fullfile(this_folder, 'results');
e1 = load(fullfile(results_dir, 'loading_window.mat'));  e1 = e1.summary;
e2 = load(fullfile(results_dir, 'loading_ofdm.mat'));    e2 = e2.summary;

DELTAS_DB      = [-10, 0, 10];
TOP_DELTAS_DB  = [-10, -5, 0];      % nominal = actual + 0 .. 10 dB  <=>  actual below nominal
FIT_SCALE      = 1;
OFFSETS_DB     = -30:0.5:10;
CONST_LOG10    = 0:0.125:3;          % candidate constant L, 1 .. 1000

% ── the surfaces: one per (study, array, hardware level) ──
surfaces = struct('study', {}, 'array', {}, 'n_el', {}, 'scale', {}, 'snr_db', {}, ...
                  'loads', {}, 'taus', {}, 'loading', {}, 'selective', {}, 'best', {});
for a = 1:numel(e1.arrays)
    for level = e1.arrays{a}.levels
        surfaces(end + 1) = make_surface('E1', e1.arrays{a}, level.scale, e1.design, ...
            level.median_max_sinr, level.median_selective); %#ok<AGROW>
    end
end
for a = 1:numel(e2.arrays)
    for hw = e2.arrays{a}.hardware
        surfaces(end + 1) = make_surface('E2', e2.arrays{a}, hw.scale, e2.design, ...
            hw.median_loading, hw.median_selective); %#ok<AGROW>
    end
end
fit_set = find(strcmp({surfaces.study}, 'E1') & [surfaces.scale] == FIT_SCALE);

% ── fit ──
rule_fn = @(c_db) @(n_el, snr_nom_db) 10 .^ ((c_db + 10 * log10(n_el) + snr_nom_db) / 10);
const_fn = @(value) @(n_el, snr_nom_db) value + 0 * snr_nom_db;

worst = @(fn, kind, set, deltas) max(arrayfun(@(s) score(surfaces(s), fn, kind, deltas, 'worst'), set));

c_nominal = fit_offset(@(c) worst(rule_fn(c), 'L', fit_set, 0), OFFSETS_DB);
c_robust  = fit_offset(@(c) worst(rule_fn(c), 'L', fit_set, DELTAS_DB), OFFSETS_DB);
const_L   = 10 ^ fit_offset(@(x) worst(const_fn(10 ^ x), 'L', fit_set, 0), CONST_LOG10);
taus = e1.design.thresholds;
tau_scores = arrayfun(@(t) worst(const_fn(t), 'tau', fit_set, 0), taus);
[~, best_tau] = min(tau_scores);
const_tau = taus(best_tau);
c_tau = fit_offset(@(c) worst(rule_fn(c), 'tau', fit_set, 0), OFFSETS_DB);
c_top     = fit_offset(@(c) worst(rule_fn(c), 'L', fit_set, -TOP_DELTAS_DB), OFFSETS_DB);
c_tau_top = fit_offset(@(c) worst(rule_fn(c), 'tau', fit_set, -TOP_DELTAS_DB), OFFSETS_DB);

% Per-array c: fitted on that array's E1 1x surface (E2 surfaces of the same
% array use it too).
array_names = unique({surfaces.array}, 'stable');
c_per_array = zeros(1, numel(array_names));
for k = 1:numel(array_names)
    own = find(strcmp({surfaces.array}, array_names{k}) & strcmp({surfaces.study}, 'E1') & ...
               [surfaces.scale] == FIT_SCALE);
    c_per_array(k) = fit_offset(@(c) worst(rule_fn(c), 'L', own, 0), OFFSETS_DB);
end

candidates = struct( ...
    'name', {'L30', 'L_const', 'L_rule', 'L_rule_rob', 'L_rule_arr', 'L_rule_top', ...
             'tau_const', 'tau_rule', 'tau_rule_top'}, ...
    'kind', {'L', 'L', 'L', 'L', 'L', 'L', 'tau', 'tau', 'tau'}, ...
    'setting', {'L = 30', sprintf('L = %.0f', const_L), ...
                sprintf('L = %+.1f dB * N * SNR_nom', c_nominal), ...
                sprintf('L = %+.1f dB * N * SNR_nom', c_robust), 'c per array', ...
                sprintf('L = %+.1f dB * N * SNR_top', c_top), ...
                sprintf('tau = %g', const_tau), sprintf('tau = %+.1f dB * N * SNR_nom', c_tau), ...
                sprintf('tau = %+.1f dB * N * SNR_top', c_tau_top)});
fns = {const_fn(30), const_fn(const_L), rule_fn(c_nominal), rule_fn(c_robust), [], ...
       rule_fn(c_top), const_fn(const_tau), rule_fn(c_tau), rule_fn(c_tau_top)};

% ── score every candidate on every surface and delta ──
% (deltas: DELTAS_DB, then the top-of-range set as one pooled column)
n_cand = numel(candidates);
n_surf = numel(surfaces);
worst_regret  = nan(n_cand, n_surf, numel(DELTAS_DB) + 1);
median_regret = nan(n_cand, n_surf, numel(DELTAS_DB) + 1);
for ci = 1:n_cand
    for s = 1:n_surf
        fn = fns{ci};
        if strcmp(candidates(ci).name, 'L_rule_arr')
            fn = rule_fn(c_per_array(strcmp(array_names, surfaces(s).array)));
        end
        for d = 1:numel(DELTAS_DB)
            worst_regret(ci, s, d)  = score(surfaces(s), fn, candidates(ci).kind, DELTAS_DB(d), 'worst');
            median_regret(ci, s, d) = score(surfaces(s), fn, candidates(ci).kind, DELTAS_DB(d), 'median');
        end
        top = -TOP_DELTAS_DB;
        worst_regret(ci, s, end)  = score(surfaces(s), fn, candidates(ci).kind, top, 'worst');
        median_regret(ci, s, end) = score(surfaces(s), fn, candidates(ci).kind, top, 'median');
    end
end

rules = struct('candidates', candidates, 'deltas_db', DELTAS_DB, 'top_deltas_db', TOP_DELTAS_DB, ...
    'fit_scale', FIT_SCALE, 'c_top_db', c_top, 'c_tau_top_db', c_tau_top, ...
    'c_nominal_db', c_nominal, 'c_robust_db', c_robust, 'const_L', const_L, ...
    'const_tau', const_tau, 'c_tau_db', c_tau, 'array_names', {array_names}, ...
    'c_per_array_db', c_per_array, ...
    'surfaces', {rmfield(surfaces, {'loading', 'selective', 'best'})}, ...
    'worst_regret_db', worst_regret, 'median_regret_db', median_regret);
save(fullfile(results_dir, 'loading_rules.mat'), 'rules', '-v7');
fid = fopen(fullfile(results_dir, 'loading_rules.json'), 'w');
fwrite(fid, jsonencode(rules), 'char');
fclose(fid);
print_rules(rules, surfaces);
end

% ══════════════════════════════════════════════════════════════════

function surface = make_surface(study, entry, scale, design, loading, selective)
surface = struct('study', study, 'array', entry.name, 'n_el', entry.n_el, 'scale', scale, ...
    'snr_db', design.snr_port_db, 'loads', design.loading_factors, 'taus', design.thresholds, ...
    'loading', loading, 'selective', selective, 'best', min(loading, [], 3));
end

function value = score(surface, fn, kind, deltas, statistic)
% Worst (or median) regret over cells and deltas of one rule on one surface.
regrets = [];
for delta = deltas
    for si = 1:numel(surface.snr_db)
        setting = fn(surface.n_el, surface.snr_db(si) + delta);
        if strcmp(kind, 'L')
            grid = surface.loads;
            curves = squeeze(surface.loading(si, :, :));          % jnr x L
            x = min(max(log10(setting), log10(grid(1))), log10(grid(end)));
            loss = interp1(log10(grid), curves.', x).';
        else
            grid = surface.taus;
            [~, k] = min(abs(log10(grid) - log10(setting)));
            loss = squeeze(surface.selective(si, :, k)).';
        end
        regrets = [regrets; loss(:) - surface.best(si, :).']; %#ok<AGROW>
    end
end
regrets = regrets(~isnan(regrets));
if strcmp(statistic, 'worst')
    value = max(regrets);
else
    value = median(regrets);
end
end

function best = fit_offset(objective, grid)
values = arrayfun(objective, grid);
[~, k] = min(values);
best = grid(k);
end

function print_rules(rules, surfaces)
fprintf('\n=== E3 rule choice (fitted on E1 at %gx, all 7 arrays) ===\n', rules.fit_scale);
fprintf('  global c, nominal SNR : %+.1f dB\n', rules.c_nominal_db);
fprintf('  global c, SNR +-10 dB : %+.1f dB\n', rules.c_robust_db);
fprintf('  best constant L       : %.0f\n', rules.const_L);
fprintf('  global c, SNR = top of a 10 dB range: %+.1f dB (tau rule: %+.1f dB)\n', ...
        rules.c_top_db, rules.c_tau_top_db);
fprintf('  best constant tau     : %g;  tau rule c %+.1f dB\n', rules.const_tau, rules.c_tau_db);
fprintf('  per-array c           :');
for k = 1:numel(rules.array_names)
    fprintf(' %s %+.1f', short(rules.array_names{k}), rules.c_per_array_db(k));
end
fprintf('\n');
names = {rules.candidates.name};
labels = [arrayfun(@(d) sprintf('SNR off by %+d dB', d), rules.deltas_db, 'UniformOutput', false), ...
          {'SNR = top of a 10 dB range'}];
classes = {'E1', 1; 'E1', 0; 'E1', 0.5; 'E1', 2; 'E2', 0; 'E2', 1};
for d = 1:numel(labels)
    fprintf('\n  %s: WORST regret over the class''s surfaces [dB] (worst of the per-surface medians)\n', labels{d});
    fprintf('  %-10s', 'class');
    fprintf('%15s', names{:});
    fprintf('\n');
    for k = 1:size(classes, 1)
        in = strcmp({surfaces.study}, classes{k, 1}) & [surfaces.scale] == classes{k, 2};
        fprintf('  %-10s', sprintf('%s %gx', classes{k, :}));
        for ci = 1:numel(names)
            fprintf('%8.1f (%4.1f)', max(rules.worst_regret_db(ci, in, d)), ...
                    max(rules.median_regret_db(ci, in, d)));
        end
        fprintf('\n');
    end
end
end

function s = short(name)
s = strrep(strrep(name, 'irregular_array_', 'irr'), 'patchs_with_monopoles', 'patchs');
end
