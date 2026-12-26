function sweep = bench_sweep(cfg, cfg_warnings, models, engine, workers, progress_fn)
% ══════════════════════════════════════════════════════════════════
% BENCH_SWEEP
% The SNR x JNR sweep: every array, every pair, every seed, every cell;
% medians over the runs per cell and method.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   sweep = BENCH_SWEEP(cfg, cfg_warnings, models, engine, workers, progress_fn)
%
%   ENGINES
%     'simulate' : bench_run per (array, pair, seed, SNR, JNR): the packet
%                  simulation, on a pool when there is one.
%     'preview'  : bench_preview per (array, pair, build, SNR, JNR): the
%                  analytic steady state, in seconds. Labelled a preview.
%   THE LOADING per cell (sweep.loading):
%     'fixed' : the configured loading in every cell (a value, or the rule
%               at the configured SNR top);
%     'rule'  : the rule at the cell's own SNR (as if the SNR top were
%               known exactly).
%
%   THE LEVELS. sweep.snr_port_db and jnr_port_db refer to what
%   power.reference says (power_reference; kept in the result's config).
%
%   Inputs:
%       cfg          : struct from validate_config.
%       cfg_warnings : its warnings, carried into the result.
%       models       : 1 x A cell, array_load of each of cfg.arrays, in order.
%       engine       : 'simulate' | 'preview'.
%       workers      : 0 for a loop, more for a pool ('simulate' only).
%       progress_fn  : handle, keep_going = progress_fn(done, total), or [].
%
%   Outputs:
%       sweep : struct with fields config, engine, validated, warnings,
%           snr_port_db (1 x S), jnr_port_db (1 x J), pairs (P x 4),
%           arrays (1 x A struct): name, methods, n_runs, loading (S x P),
%               median over runs, (S x J x columns): mer_db, sinr_db,
%               gap_oracle_mer, gap_oracle_mer_p90, gap_nojam_mer,
%               gap_oracle_sinr, gap_nojam_sinr, rate_median_mer, and the
%               mean rate_mean; nojam_mer_db, nojam_sinr_db (S x J);
%               switched_share (S x J), gap MVDR's packets on max SINR;
%               runs (S x J x n_runs) bench_run_stats;
%           cancelled, used_pool, seconds.

if ~ismember(engine, {'simulate', 'preview'})
    error('bench_sweep:Engine', 'engine must be ''simulate'' or ''preview''.');
end
clock_start = tic;
snrs = cfg.sweep.snr_port_db;
jnrs = cfg.sweep.jnr_port_db;
pairs = cfg.geometry.pairs;
seeds = cfg.run.seeds;
n_builds = numel(seeds);
warnings = cfg_warnings(:).';

% ────────────────────────── ARRAYS, TRUTHS, LOADINGS ──────────────

shared = struct('cfg', cfg, 'engine', engine, 'models', {{}}, 'truths', {{}}, 'loadings', {{}}, ...
                'pairs', pairs, 'seeds', seeds, 'jobs', []);
if numel(models) ~= numel(cfg.arrays)
    error('bench_sweep:Models', 'One model per configured array is needed.');
end
for a = 1:numel(cfg.arrays)
    model = models{a};
    warnings = [warnings, model.warnings(:).', gain_warnings(cfg, model)]; %#ok<AGROW>
    loadings = zeros(numel(snrs), size(pairs, 1));
    for p = 1:size(pairs, 1)
        [profile, geometry_warnings] = check_geometry(model, pairs(p, :), 1e6 * cfg.link.samples_per_us);
        warnings = [warnings, strcat(sprintf('%s, pair %d: ', model.name, p), geometry_warnings)]; %#ok<AGROW>
        for s = 1:numel(snrs)
            if strcmp(cfg.sweep.loading, 'rule')
                loadings(s, p) = bench_loading(setfield(cfg, 'loading', setfield(cfg.loading, ...
                    'source', 'rule')), model, profile, snrs(s)); %#ok<SFLD>
            else
                loadings(s, p) = bench_loading(cfg, model, profile, cfg.loading.snr_top_db);
            end
        end
    end
    truths = cell(1, n_builds);
    model_at_pairs = array_at_directions(model, pairs);     % a build of the whole sphere takes seconds
    for b = 1:n_builds
        if cfg.hardware.is_clean
            truths{b} = model_at_pairs;
        else
            truths{b} = hardware_build(model_at_pairs, cfg.hardware, cfg.hardware.build_seeds(b));
        end
    end
    shared.models{a} = model;
    shared.truths{a} = truths;
    shared.loadings{a} = loadings;
end

% ────────────────────────── THE JOBS ──────────────────────────────

[A, P, B, S, J] = ndgrid(1:numel(cfg.arrays), 1:size(pairs, 1), 1:n_builds, 1:numel(snrs), 1:numel(jnrs));
shared.jobs = [A(:), P(:), B(:), S(:), J(:)];
n_jobs = size(shared.jobs, 1);
if strcmp(engine, 'preview')
    workers = 0;                                % milliseconds a job: a pool would only add its start
end
[runs, cancelled, used_pool] = bench_dispatch(n_jobs, @sweep_job, shared, workers, progress_fn);

% ────────────────────────── MEDIANS PER CELL ──────────────────────

sweep = struct('config', cfg, 'engine', engine, 'validated', cfg.validated, ...
               'warnings', {unique(warnings, 'stable')}, 'snr_port_db', snrs, 'jnr_port_db', jnrs, ...
               'pairs', pairs, 'arrays', [], 'cancelled', cancelled, 'used_pool', used_pool, 'seconds', []);
arrays = struct([]);
for a = 1:numel(cfg.arrays)
    entry = struct('name', shared.models{a}.name, 'methods', {{}}, 'n_runs', zeros(numel(snrs), numel(jnrs)), ...
                   'loading', shared.loadings{a});
    for s = 1:numel(snrs)
        for j = 1:numel(jnrs)
            pick = find(shared.jobs(:, 1) == a & shared.jobs(:, 4) == s & shared.jobs(:, 5) == j ...
                        & ~cellfun(@isempty, runs(:)));
            if isempty(pick)
                continue
            end
            cell_runs = [runs{pick}];
            stats = arrayfun(@(r) bench_run_stats(r, cfg), cell_runs);
            summary = bench_summary(stats, cell_runs(1).methods);
            if isempty(entry.methods)
                entry.methods = summary.methods;
                n_c = numel(summary.methods);
                for f = {'mer_db', 'sinr_db', 'gap_oracle_mer', 'gap_oracle_mer_p90', 'gap_nojam_mer', ...
                         'gap_oracle_sinr', 'gap_nojam_sinr', 'rate_median_mer', 'rate_mean'}
                    entry.(f{1}) = nan(numel(snrs), numel(jnrs), n_c);
                end
                entry.nojam_mer_db = nan(numel(snrs), numel(jnrs));
                entry.nojam_sinr_db = nan(numel(snrs), numel(jnrs));
                entry.switched_share = nan(numel(snrs), numel(jnrs));
                entry.runs = cell(numel(snrs), numel(jnrs));
            end
            for f = {'mer_db', 'sinr_db', 'gap_oracle_mer', 'gap_oracle_mer_p90', 'gap_nojam_mer', ...
                     'gap_oracle_sinr', 'gap_nojam_sinr', 'rate_median_mer', 'rate_mean'}
                entry.(f{1})(s, j, :) = reshape(summary.(f{1}), 1, 1, []);
            end
            entry.nojam_mer_db(s, j) = median([cell_runs.nojam_mer_db]);
            entry.nojam_sinr_db(s, j) = median([cell_runs.nojam_sinr_db]);
            if cfg.methods.gap_mvdr
                switches = arrayfun(@(r) mean(r.info.f1_switched(scored_of(r, cfg))), cell_runs);
                entry.switched_share(s, j) = mean(switches);
            end
            entry.n_runs(s, j) = numel(cell_runs);
            entry.runs{s, j} = stats;
        end
    end
    if isempty(arrays)
        arrays = entry;
    else
        arrays(end + 1) = entry; %#ok<AGROW>
    end
end
sweep.arrays = arrays;
sweep.seconds = toc(clock_start);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function run = sweep_job(shared, k)
% One run of the sweep: its array, pair, build (with its seed), SNR and JNR.
job = shared.jobs(k, :);
[a, p, b, s, j] = deal(job(1), job(2), job(3), job(4), job(5));
cfg = shared.cfg;
cfg.power.snr_port_db = cfg.sweep.snr_port_db(s);
cfg.power.jnr_port_db = cfg.sweep.jnr_port_db(j);
loading = shared.loadings{a}(s, p);
if strcmp(shared.engine, 'preview')
    run = bench_preview(cfg, shared.models{a}, shared.truths{a}{b}, shared.pairs(p, :), loading);
else
    run = bench_run(cfg, shared.models{a}, shared.truths{a}{b}, shared.pairs(p, :), shared.seeds(b), loading);
    run.weights = [];                           % not kept for a sweep
    run.oracle_weights = [];
end
end

function scored = scored_of(run, cfg)
if numel(run.info.f1_switched) == 1
    scored = 1;
else
    scored = cfg.run.settle_packets + 1:numel(run.info.f1_switched);
end
end
