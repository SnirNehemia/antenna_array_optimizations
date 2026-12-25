function out_path = run_locked_scan(workers)
% ══════════════════════════════════════════════════════════════════
% RUN_LOCKED_SCAN
% [CHIRP] The two packet-locked sweeps at 26 start times across the packet
% step: run_chirp_study has only three, one per seed, and for a sweep that
% repeats with the packets the start time decides everything.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          chirp study (chirp_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_path = RUN_LOCKED_SCAN(workers)
%
%   Both arrays, port SNR 20, port JNR 20 and 40, direction pairs 1 and 2,
%   hardware build 1, seed 7. Prints, per sweep and JNR, the losses split by
%   whether the jammer is ever inside the 16 us gap and the packet.
%
%   Outputs:
%       out_path : results/locked_scan.mat with runs (struct array).

STEP_SAMPLES = 2080;
N_STARTS = 26;                                   % every 80 samples, 4 us

design = chirp_design();
context = chirp_context(design);
locked = find([design.settings.period_samples] == STEP_SAMPLES);
jobs = struct('array', {}, 'setting', {}, 'jnr', {}, 'pair', {}, 'start_sample', {});
for a = 1:2
    for s = locked
        for jnr = [20, 40]
            for p = 1:2
                for start = (0:N_STARTS - 1) * STEP_SAMPLES / N_STARTS
                    jobs(end + 1) = struct('array', a, 'setting', s, 'jnr', jnr, 'pair', p, ...
                                           'start_sample', start); %#ok<AGROW>
                end
            end
        end
    end
end
shared = struct('design', design, 'context', context, 'jobs', jobs);
runs = bench_dispatch(numel(jobs), @one_job, shared, workers, []);
runs = [runs{:}];
folder = fullfile(fileparts(mfilename('fullpath')), 'results');
out_path = fullfile(folder, 'locked_scan.mat');
save(out_path, 'design', 'runs', '-v7');

fprintf('%-36s %4s %-26s %5s %-22s %-22s %8s\n', 'jammer (SNR 20)', 'JNR', 'jammer reaches', 'runs', ...
        'gap MVDR median / max', 'max SINR median / max', 'check on');
loss = vertcat(runs.loss_db);
in_gap = [runs.gap_jammed_share] > 0;
in_packet = [runs.jammed_share] > 0;
labels = {'gap and packet', 'packet only (never the gap)', 'gap only'};
groups = {in_gap & in_packet, ~in_gap & in_packet, in_gap & ~in_packet};
for s = locked
    for jnr = [20, 40]
        for g = 1:3
            in = [runs.setting] == s & [runs.jnr] == jnr & groups{g};
            if any(in)
                fprintf('%-36s %4d %-26s %5d %9.2f / %-10.2f %9.2f / %-10.2f %7.2f\n', design.settings(s).name, ...
                    jnr, labels{g}, sum(in), median(loss(in, 1)), max(loss(in, 1)), median(loss(in, 2)), ...
                    max(loss(in, 2)), mean([runs(in).f1_share]));
            end
        end
    end
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function out = one_job(shared, k)
out = shared.jobs(k);
design = shared.design;
a = shared.context.arrays(out.array);
cfg = chirp_config(a.path, 'chirp', 20, out.jnr, design);
options = struct('clock_seed_offset', design.clock_seed_offset, 'on_packet', 1, 'keep_samples', false, ...
                 'start_sample', out.start_sample);
run = chirp_run(cfg, a.model, a.truths{1}, a.pairs(out.pair, :), 7, a.loading(out.pair), ...
                design.settings(out.setting), options);
scored = design.settle_packets + 1:size(run.mer_db, 1);
mer = -10 * log10(mean(10 .^ (-run.mer_db(scored, :) / 10), 1));
out.loss_db = mer(3) - mer([1, 2, 4]);
out.jammed_share = mean(run.jammed_share(scored));
out.gap_jammed_share = mean(run.gap_jammed_share(scored));
out.f1_share = mean(run.f1_switched(scored));
end
