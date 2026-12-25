function out_path = run_chirp_study(workers, name, setting_index)
% ══════════════════════════════════════════════════════════════════
% RUN_CHIRP_STUDY
% [CHIRP] Every jammer of chirp_design, both arrays, every power, direction
% pair and hardware build, with the shipped CW and barrage as yardsticks.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          chirp study (chirp_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = RUN_CHIRP_STUDY(workers, name, setting_index)
%
%   Run k uses seed k with hardware build k, as the bench does. The CW and
%   barrage rows are the shipped bench_run, untouched.
%
%   Inputs:
%       workers       : pool size; 0 for a plain loop.
%       name          : results/<name>.mat is written.
%       setting_index : rows to run: 1 CW, 2 barrage, 2 + s chirp setting s.
%
%   Outputs:
%       out_path : the .mat, with design, rows (names, families) and runs
%                  (struct array: array, row, snr, jnr, pair, build, mer_db,
%                  sinr_db, rate_mbps (1 x 4), nojam_mer_db, packet_mer_db
%                  (n_steps x 4 single), jammed_share, gap_jammed_share,
%                  f1_share).

design = chirp_design();
context = chirp_context(design);
rows = struct('name', [{'CW tone (shipped)', 'barrage (shipped)'}, {design.settings.name}], ...
              'family', [{'reference', 'reference'}, {design.settings.family}]);
jobs = struct('array', {}, 'row', {}, 'snr', {}, 'jnr', {}, 'pair', {}, 'build', {});
for a = 1:numel(context.arrays)
    for row = setting_index
        for snr = design.snr_port_db
            for jnr = design.jnr_port_db
                for p = 1:design.n_pairs
                    for b = 1:numel(context.seeds)
                        jobs(end + 1) = struct('array', a, 'row', row, 'snr', snr, 'jnr', jnr, ...
                                               'pair', p, 'build', b); %#ok<AGROW>
                    end
                end
            end
        end
    end
end
shared = struct('design', design, 'context', context, 'jobs', jobs);
clock_start = tic;
runs = bench_dispatch(numel(jobs), @one_job, shared, workers, @(done, total) progress(done, total, clock_start));
runs = [runs{:}];
folder = fullfile(fileparts(mfilename('fullpath')), 'results');
if ~exist(folder, 'dir')
    mkdir(folder);
end
out_path = fullfile(folder, [name, '.mat']);
save(out_path, 'design', 'rows', 'runs', '-v7');
fprintf('%d runs in %.0f s: %s\n', numel(runs), toc(clock_start), out_path);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function out = one_job(shared, k)
job = shared.jobs(k);
design = shared.design;
a = shared.context.arrays(job.array);
pair = a.pairs(job.pair, :);
seed = shared.context.seeds(job.build);
truth = a.truths{job.build};
kinds = {'cw', 'barrage'};
if job.row <= 2
    cfg = chirp_config(a.path, kinds{job.row}, job.snr, job.jnr, design);
    run = bench_run(cfg, a.model, truth, pair, seed, a.loading(job.pair));
    switched = run.info.f1_switched;
else
    cfg = chirp_config(a.path, 'chirp', job.snr, job.jnr, design);
    options = struct('clock_seed_offset', design.clock_seed_offset, 'on_packet', 1, 'keep_samples', false, 'start_sample', []);
    run = chirp_run(cfg, a.model, truth, pair, seed, a.loading(job.pair), design.settings(job.row - 2), options);
    switched = run.f1_switched;
end
if ~isequal(run.methods, {'gap_mvdr', 'max_sinr', 'oracle', 'plain'})
    error('run_chirp_study:Methods', 'Unexpected methods.');
end
scored = design.settle_packets + 1:size(run.mer_db, 1);
out = job;
out.mer_db = -10 * log10(mean(10 .^ (-run.mer_db(scored, :) / 10), 1));         % as bench_run_stats
out.sinr_db = 10 * log10(2 .^ mean(log2(1 + 10 .^ (run.sinr_db(scored, :) / 10)), 1) - 1);
out.rate_mbps = mean(run.rate_mbps(scored, :), 1);
out.nojam_mer_db = run.nojam_mer_db;
out.packet_mer_db = single(run.mer_db);
out.jammed_share = mean(run.jammed_share(scored));
out.gap_jammed_share = mean(run.gap_jammed_share(scored));
out.f1_share = mean(switched(scored));
end

function keep_going = progress(done, total, clock_start)
if mod(done, 200) == 0 || done == total
    fprintf('  %d / %d runs, %.0f s\n', done, total, toc(clock_start));
end
keep_going = true;
end
