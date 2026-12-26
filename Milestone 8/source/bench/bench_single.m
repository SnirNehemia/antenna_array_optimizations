function result = bench_single(cfg, cfg_warnings, model, workers, progress_fn)
% ══════════════════════════════════════════════════════════════════
% BENCH_SINGLE
% A single run of the bench: the configured pair of directions, SNR and
% JNR, once per seed (each seed with its hardware build), every packet.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   result = BENCH_SINGLE(cfg, cfg_warnings, model, workers, progress_fn)
%
%   The array is checked (check_geometry: a signal direction the array
%   cannot receive is an error, a jammer inside the main beam a warning), the loading is set (bench_loading at the configured SNR top),
%   and each seed's run goes to bench_dispatch (a pool when there is one).
%   The hardware is built at the pair's two directions only.
%
%   Inputs:
%       cfg          : struct from validate_config.
%       cfg_warnings : its warnings, carried into the result.
%       model        : the array (array_load of one of cfg.arrays).
%       workers      : 0 for a loop, more for a pool.
%       progress_fn  : handle, keep_going = progress_fn(done, total), or [].
%
%   Outputs:
%       result : struct (interface section 5) with fields
%           config, validated, warnings, array, profile, loading, loading_detail,
%           pair, seeds, build_seeds, methods,
%           mer_db, sinr_db, rate_mbps : (runs x n_steps x (m + 2)), every packet,
%           scored          : (1 x n_steps) logical, the packets after the settle,
%           packet_end_us   : (1 x n_steps) end of each packet on the link's clock,
%           nojam_mer_db, nojam_sinr_db : (runs x 1),
%           jammed_share, gap_jammed_share : (runs x n_steps),
%           info            : (runs x 1) gap MVDR's per packet, or [],
%           weights         : (n_el x n_steps x m x runs), every packet's weights w
%                             (the output is w' x: element_weights gives what each
%                             element is set to),
%           oracle_weights  : (n_el x n_steps x runs) the oracle's,
%           truths          : (1 x runs) cell, each run's hardware at the pair's two
%                             directions only: what replay_signals needs to give
%                             the run's samples again,
%           stats           : (runs x 1) bench_run_stats,
%           summary         : bench_summary over the runs,
%           cancelled, used_pool, seconds.

clock_start = tic;
pair = [cfg.geometry.signal, cfg.geometry.jammer];
[profile, geometry_warnings] = check_geometry(model, pair, 1e6 * cfg.link.samples_per_us);
[loading, loading_detail] = bench_loading(cfg, model, profile, cfg.loading.snr_top_db);
seeds = cfg.run.seeds;
truths = cell(1, numel(seeds));
model_at_pair = array_at_directions(model, pair);              % a build of the whole sphere takes seconds
for k = 1:numel(seeds)
    if cfg.hardware.is_clean
        truths{k} = model_at_pair;
    else
        truths{k} = hardware_build(model_at_pair, cfg.hardware, cfg.hardware.build_seeds(k));
    end
end
shared = struct('cfg', cfg, 'model', model, 'truths', {truths}, 'pair', pair, 'seeds', seeds, ...
                'loading', loading);
[runs, cancelled, used_pool] = bench_dispatch(numel(seeds), @single_job, shared, workers, progress_fn);
done = find(~cellfun(@isempty, runs));
if isempty(done)
    error('bench_single:Cancelled', 'The run was cancelled before any seed finished.');
end
runs = [runs{done}];

n = cfg.run.n_steps;
stats = arrayfun(@(r) bench_run_stats(r, cfg), runs);
result = struct();
result.config = cfg;
result.validated = cfg.validated;
result.warnings = unique([cfg_warnings(:).', model.warnings(:).', gain_warnings(cfg, model), ...
                          geometry_warnings(:).'], 'stable');
result.array = model.name;
result.profile = profile;
result.loading = loading;
result.loading_detail = loading_detail;
result.pair = pair;
result.seeds = seeds(done);
if cfg.hardware.is_clean
    result.build_seeds = [];
else
    result.build_seeds = cfg.hardware.build_seeds(done);
end
result.methods = runs(1).methods;
result.mer_db = permute(cat(3, runs.mer_db), [3, 1, 2]);
result.sinr_db = permute(cat(3, runs.sinr_db), [3, 1, 2]);
result.rate_mbps = permute(cat(3, runs.rate_mbps), [3, 1, 2]);
result.scored = (1:n) > cfg.run.settle_packets;
result.packet_end_us = (1:n) * cfg.link.step_samples / cfg.link.samples_per_us;
result.nojam_mer_db = [runs.nojam_mer_db].';
result.nojam_sinr_db = [runs.nojam_sinr_db].';
result.jammed_share = [runs.jammed_share].';
result.gap_jammed_share = [runs.gap_jammed_share].';
if cfg.methods.gap_mvdr
    result.info = [runs.info].';
else
    result.info = [];
end
result.weights = cat(4, runs.weights);
result.oracle_weights = cat(3, runs.oracle_weights);
result.truths = truths(done);
result.stats = stats(:);
result.summary = bench_summary(stats, result.methods);
result.cancelled = cancelled;
result.used_pool = used_pool;
result.seconds = toc(clock_start);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function run = single_job(shared, k)
run = bench_run(shared.cfg, shared.model, shared.truths{k}, shared.pair, shared.seeds(k), shared.loading);
end
