function study = analyze_scheduler_hw(clean_dir, hw_dir)
% ══════════════════════════════════════════════════════════════════
% ANALYZE_SCHEDULER_HW
% [C4] follow-up: does the scheduler's verdict survive hardware errors?
% Paired comparison of the hardware runs with the clean runs on the same hops.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   study = ANALYZE_SCHEDULER_HW()
%   study = ANALYZE_SCHEDULER_HW(clean_dir, hw_dir)
%
%   PAIRING. A hardware run (scheduler_shard variant 'hardware') uses packet
%   seed design.seeds(1) and the same hop seed as the clean run of that pair
%   and seed, so its hops and noise are the clean run's; only the truth
%   differs (the [C2] combined point, 3 builds). The clean side is the main
%   study's seed-1 runs; the arms are matched by output name (the hardware
%   run builds a subset of the clean arms).
%
%   PER ARM (method x schedule), per latency, over hops 2..8 as
%   analyze_scheduler: track (share of jammed packets within 3 dB of the
%   oracle ON THAT RUN'S TRUTH), % of hops never re-acquired, mean MER, and
%   the hardware-minus-clean track difference with a 90 % cluster bootstrap
%   over the 8 pairs. Also mean oracle MER, the held-null cost on the
%   20-packet gaps, and the trigger's hit % / false triggers per second.
%
%   Output: results/scheduler_hw/scheduler_hw.json (+ .mat), and
%   results/scheduler/scheduler_report.json (the clean study + this, for
%   build_cw_report with scheduler_report_template.html).

this_folder = fileparts(mfilename('fullpath'));
if nargin < 1 || isempty(clean_dir)
    clean_dir = fullfile(this_folder, 'results', 'scheduler');
end
if nargin < 2 || isempty(hw_dir)
    hw_dir = fullfile(this_folder, 'results', 'scheduler_hw');
end
[~, design] = scheduler_design();
hw = design.hardware;
horizon = round(1 / (1 - design.forgetting_lambda));
PACKET_S = 88e-6;
GAP_OK_DB = 3;
N_BOOT = 1000;
array_names = {'irregular_array_4', 'patchs_with_monopoles'};
boot_stream = RandStream('mt19937ar', 'Seed', 5);

entries = [];
for a = 1:2
    for c = 1:numel(design.cells)
        for o = 1:numel(hw.off_kinds)
            name = sprintf('sched_%s_%s_%s.mat', array_names{a}, design.cells(c).name, hw.off_kinds{o});
            H = load(fullfile(hw_dir, name));
            C = load(fullfile(clean_dir, name));
            for S = {H, C}
                if S{1}.done_pairs ~= size(S{1}.pairs, 1)
                    error('analyze_scheduler_hw:Incomplete', '%s is incomplete.', name);
                end
            end
            clean_runs = C.runs([C.runs.seed] == hw.seed);
            hw_names = {H.outputs.name};
            clean_names = {C.outputs.name};
            [found, clean_index] = ismember(hw_names, clean_names);
            if ~all(found)
                error('analyze_scheduler_hw:Unmatched', 'Arms missing from the clean run: %s', ...
                      strjoin(hw_names(~found), ', '));
            end
            for r = 1:numel(H.runs)        % pairing check: same hops as the clean run
                twin = clean_runs([clean_runs.pair] == H.runs(r).pair);
                if ~isequal(twin.hop_theta_deg, H.runs(r).hop_theta_deg) || ...
                   ~isequal(twin.hop_start, H.runs(r).hop_start)
                    error('analyze_scheduler_hw:Pairing', '%s pair %d: hops differ.', name, H.runs(r).pair);
                end
            end

            entry = struct('array', array_names{a}, 'cell', design.cells(c).name, ...
                           'off', hw.off_kinds{o}, 'n_hw_runs', numel(H.runs), ...
                           'n_clean_runs', numel(clean_runs), 'loadings', H.settings.loadings, ...
                           'arms', {describe(H.outputs, H.settings)});
            for lat = {'same', 'next'}
                [ck, cd, cnev, cmer, corc, cheld] = metrics(clean_runs, clean_index, lat{1}, design, GAP_OK_DB);
                [hk, hd, hnev, hmer, horc, hheld] = metrics(H.runs, 1:numel(hw_names), lat{1}, design, GAP_OK_DB);
                L = struct();
                L.clean_track = round(sum(ck, 1) / sum(cd), 4);
                L.hw_track    = round(sum(hk, 1) / sum(hd), 4);
                L.clean_never = round(100 * cnev, 1);
                L.hw_never    = round(100 * hnev, 1);
                L.clean_mer   = round(cmer, 2);
                L.hw_mer      = round(hmer, 2);
                L.clean_oracle = round(corc, 2);
                L.hw_oracle    = round(horc, 2);
                L.clean_held  = round(cheld, 2);
                L.hw_held     = round(hheld, 2);
                [L.diff_lo, L.diff_hi] = diff_ci(ck, cd, [clean_runs.pair], hk, hd, [H.runs.pair], ...
                                                 N_BOOT, boot_stream);
                entry.(lat{1}) = L;
            end

            % trigger quality on the hardware runs, per unit
            n_units = numel(H.unit_names);
            hit = zeros(1, n_units); false_ps = zeros(1, n_units); n_edges = 0;
            for r = 1:numel(H.runs)
                run = H.runs(r);
                n_steps = numel(run.jammer_on);
                near_edge = false(n_steps, 1);
                for e = run.hop_start.'
                    near_edge(e:min(n_steps, e + 2 * horizon - 1)) = true;
                end
                for e = run.hop_start(2:end).'
                    hit = hit + any(run.trigger_steps(e:e + horizon - 1, :), 1);
                    n_edges = n_edges + 1;
                end
                false_ps = false_ps + sum(run.trigger_steps(~near_edge, :), 1) / (n_steps * PACKET_S) / numel(H.runs);
            end
            entry.units = H.unit_names;
            entry.hit_pct = round(100 * hit / n_edges, 1);
            entry.false_ps = round(false_ps, 2);
            entries = [entries, entry]; %#ok<AGROW>
            fprintf('%s %s %s: %d hardware runs vs %d clean\n', array_names{a}, design.cells(c).name, ...
                    hw.off_kinds{o}, numel(H.runs), numel(clean_runs));
        end
    end
end

study = struct('settings', struct('knobs', hw.knobs, 'n_builds', numel(hw.hardware_seeds), ...
                   'threshold_db', hw.thresholds_db, 'n_boot', N_BOOT, 'gap_ok_db', GAP_OK_DB), ...
               'entries', entries);
save(fullfile(hw_dir, 'scheduler_hw.mat'), 'study');
file_id = fopen(fullfile(hw_dir, 'scheduler_hw.json'), 'w', 'n', 'UTF-8');
fprintf(file_id, '%s', jsonencode(study));
fclose(file_id);
fprintf('wrote %s\n', fullfile(hw_dir, 'scheduler_hw.json'));

% The report reads one JSON: the clean study (analyze_scheduler) with this
% one attached as its 'hardware' field.
clean = load(fullfile(clean_dir, 'scheduler.mat'));
report = clean.study;
report.hardware = study;
file_id = fopen(fullfile(clean_dir, 'scheduler_report.json'), 'w', 'n', 'UTF-8');
fprintf(file_id, '%s', jsonencode(report));
fclose(file_id);
fprintf('wrote %s\n', fullfile(clean_dir, 'scheduler_report.json'));
end


% ────────────────────────── HELPERS ───────────────────────────────

function [track_n, track_d, never, mer, oracle_mean, held] = metrics(runs, index, lat, design, ok_db)
% Per run: packets within ok_db over hops 2..8 (track_n, track_d); pooled:
% share of hops never re-acquired, mean MER, mean oracle, held cost on gaps.
n_runs = numel(runs);
n_out = numel(index);
track_n = zeros(n_runs, n_out); track_d = zeros(n_runs, 1);
n_never = zeros(1, n_out); n_hops = 0;
mer_sum = zeros(1, n_out); oracle_sum = 0;
held_sum = zeros(1, n_out); held_d = 0;
for r = 1:n_runs
    run = runs(r);
    m = double(run.(['mer_' lat])(:, index));
    oracle = double(run.mer_oracle);
    gap = oracle - m;
    scored = false(numel(oracle), 1);
    for h = 2:design.n_hops
        idx = run.hop_start(h) + (0:design.on_steps - 1);
        scored(idx) = true;
        n_never = n_never + (gap(idx(end), :) > ok_db);
        n_hops = n_hops + 1;
    end
    track_n(r, :) = sum(gap(scored, :) <= ok_db, 1);
    track_d(r) = nnz(scored);
    mer_sum = mer_sum + sum(m(scored, :), 1);
    oracle_sum = oracle_sum + sum(oracle(scored));
    off = ~run.jammer_on;
    off(1:run.hop_start(2) - 1) = false;
    held_sum = held_sum + sum(gap(off, :), 1);
    held_d = held_d + nnz(off);
end
never = n_never / n_hops;
mer = mer_sum / sum(track_d);
oracle_mean = oracle_sum / sum(track_d);
if held_d > 0
    held = held_sum / held_d;
else
    held = [];
end
end

function [lo, hi] = diff_ci(cn, cd, cpair, hn, hd, hpair, n_boot, stream)
% 90 % cluster bootstrap of (hardware track - clean track), resampling pairs.
ids = unique(cpair);
n_c = numel(ids);
draws = zeros(n_boot, size(cn, 2));
for b = 1:n_boot
    pick = ids(randi(stream, n_c, n_c, 1));
    crow = []; hrow = [];
    for p = pick(:).'
        crow = [crow, find(cpair == p)]; %#ok<AGROW>
        hrow = [hrow, find(hpair == p)]; %#ok<AGROW>
    end
    draws(b, :) = sum(hn(hrow, :), 1) / sum(hd(hrow)) - sum(cn(crow, :), 1) / sum(cd(crow));
end
draws = sort(draws, 1);
lo = round(draws(max(1, round(0.05 * n_boot)), :), 4);
hi = round(draws(round(0.95 * n_boot), :), 4);
end

function list = describe(outputs, settings)
% One record per arm, keyed as analyze_scheduler (method | arm).
list = cell(1, numel(outputs));
for k = 1:numel(outputs)
    o = outputs(k);
    method = o.method;
    if strcmp(method, 'max_sinr')
        if o.loading == settings.loadings(1)
            method = 'max_sinr_l30';
        else
            method = 'max_sinr_rule';
        end
    end
    switch o.schedule
        case 'every',    arm = 'every';
        case 'periodic', arm = sprintf('p%d', o.period);
        case 'trigger',  arm = o.on_trigger;
    end
    list{k} = struct('key', sprintf('%s|%s', method, arm), 'method', method, 'arm', arm, ...
                     'unit', o.unit - 1);
end
list = [list{:}];
end
