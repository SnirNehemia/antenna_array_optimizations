function study = analyze_scheduler(res_dir)
% ══════════════════════════════════════════════════════════════════
% ANALYZE_SCHEDULER
% [C4] Re-scan scheduler: per-hop re-acquisition, track score and compute
% per arm, from the scheduler_shard files; writes the report JSON.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   study = ANALYZE_SCHEDULER()
%   study = ANALYZE_SCHEDULER(res_dir)     % another results folder (dry runs)
%
%   SCORED HOPS are hops 2..8 of every run. Hop 1 is the first appearance
%   after the cold start (point 3's onset), not a re-acquisition.
%
%   PER OUTPUT (arm x method) AND LATENCY ('same' buffered, 'next' causal),
%   over the 8 pairs x 2 seeds x 7 hops = 112 hops of a cell:
%     rec       : packets after the hop's first packet until the gap to the
%                 oracle is <= 3 dB and stays so for the rest of the hop
%                 (point 3's recover_3db). Inf = never within the 60-packet
%                 hop. Reported as median, p75 and % never.
%     gap10     : mean gap over the hop's first 10 packets. Units: dB.
%     track     : fraction of jammed packets (hops 2..8) within 3 dB.
%     mer, oracle : mean MER over the same packets. Units: dB.
%     held      : mean gap to the jammer-free oracle on the off packets
%                 between hops (the cost of a held null). Units: dB.
%     CI        : 90 % cluster bootstrap over the 8 pairs (1000 draws) for
%                 gap10 and track.
%   PER UNIT (the memory an output reads):
%     scans_ps  : MUSIC scans per second at 88 us per packet.
%     hit_pct   : % of hop edges (2..8) with a trigger within one horizon.
%     false_ps  : triggers per second NOT within two horizons after an edge.
%
%   Output: results/scheduler/scheduler.json (+ .mat), the study struct.

this_folder = fileparts(mfilename('fullpath'));
if nargin < 1 || isempty(res_dir)
    res_dir = fullfile(this_folder, 'results', 'scheduler');
end
[~, design] = scheduler_design();
horizon = round(1 / (1 - design.forgetting_lambda));
PACKET_S = 88e-6;
GAP_OK_DB = 3;
FIRST_K = 10;
N_BOOT = 1000;
array_names = {'irregular_array_4', 'patchs_with_monopoles'};
boot_stream = RandStream('mt19937ar', 'Seed', 4);

entries = [];
traces = [];
for a = 1:2
    for c = 1:numel(design.cells)
        for o = 1:numel(design.off_kinds)
            path = fullfile(res_dir, sprintf('sched_%s_%s_%s.mat', array_names{a}, ...
                                             design.cells(c).name, design.off_kinds{o}));
            S = load(path);
            if S.done_pairs ~= size(S.pairs, 1)
                error('analyze_scheduler:Incomplete', '%s has %d of %d pairs.', path, ...
                      S.done_pairs, size(S.pairs, 1));
            end
            runs = S.runs;
            outputs = S.outputs;
            n_out = numel(outputs);
            n_runs = numel(runs);
            pair_of_run = [runs.pair];

            entry = struct('array', array_names{a}, 'cell', design.cells(c).name, ...
                           'off', design.off_kinds{o}, 'off_steps', runs(1).off_steps, ...
                           'n_runs', n_runs, 'n_hops', n_runs * (design.n_hops - 1), ...
                           'loadings', S.settings.loadings, 'outputs', {describe(outputs, S.settings)}, ...
                           'units', {S.unit_names});

            % ── per unit: compute and trigger quality ──
            n_units = numel(S.unit_names);
            scans_ps = zeros(1, n_units); hit = zeros(1, n_units); false_ps = zeros(1, n_units);
            n_edges = 0;
            for r = 1:n_runs
                n_steps = numel(runs(r).jammer_on);
                scans_ps = scans_ps + sum(runs(r).scan_steps, 1) / (n_steps * PACKET_S) / n_runs;
                edges = runs(r).hop_start(2:end);
                n_edges = n_edges + numel(edges);
                near_edge = false(n_steps, 1);
                for e = runs(r).hop_start.'
                    near_edge(e:min(n_steps, e + 2 * horizon - 1)) = true;
                end
                trig = runs(r).trigger_steps;
                for e = edges.'
                    hit = hit + any(trig(e:e + horizon - 1, :), 1);
                end
                false_ps = false_ps + sum(trig(~near_edge, :), 1) / (n_steps * PACKET_S) / n_runs;
            end
            entry.scans_ps = round(scans_ps, 1);
            entry.hit_pct  = round(100 * hit / n_edges, 1);
            entry.false_ps = round(false_ps, 2);

            % ── per output and latency ──
            for lat = {'same', 'next'}
                rec = nan(n_runs, design.n_hops - 1, n_out);
                gap10 = nan(n_runs, design.n_hops - 1, n_out);
                track_n = zeros(n_runs, n_out); track_d = zeros(n_runs, 1);
                mer_sum = zeros(n_runs, n_out); oracle_sum = zeros(n_runs, 1);
                held_sum = zeros(n_runs, n_out); held_d = zeros(n_runs, 1);
                quiet_sum = zeros(n_runs, 1);
                for r = 1:n_runs
                    run = runs(r);
                    mer = double(run.(['mer_' lat{1}]));
                    oracle = double(run.mer_oracle);
                    gap = oracle - mer;
                    scored = false(numel(oracle), 1);
                    for h = 2:design.n_hops
                        idx = run.hop_start(h) + (0:design.on_steps - 1);
                        scored(idx) = true;
                        g = gap(idx, :);
                        for k = 1:n_out
                            last_bad = find(g(:, k) > GAP_OK_DB, 1, 'last');
                            if isempty(last_bad)
                                rec(r, h - 1, k) = 0;
                            elseif last_bad == design.on_steps
                                rec(r, h - 1, k) = Inf;
                            else
                                rec(r, h - 1, k) = last_bad;
                            end
                        end
                        gap10(r, h - 1, :) = mean(g(1:FIRST_K, :), 1);
                    end
                    track_n(r, :) = sum(gap(scored, :) <= GAP_OK_DB, 1);
                    track_d(r) = nnz(scored);
                    mer_sum(r, :) = sum(mer(scored, :), 1);
                    oracle_sum(r) = sum(oracle(scored));
                    off = ~run.jammer_on;
                    off(1:run.hop_start(2) - 1) = false;     % only gaps between scored hops
                    held_sum(r, :) = sum(gap(off, :), 1);
                    held_d(r) = nnz(off);
                    quiet_sum(r) = sum(oracle(off) - double(run.mer_quiescent(off)));
                end
                L = struct();
                rec_flat = reshape(rec, [], n_out);
                L.rec_med   = finite_or_null(median(rec_flat, 1));
                L.rec_p75   = finite_or_null(percentile_columns(rec_flat, 75));
                L.never_pct = round(100 * mean(isinf(rec_flat), 1), 1);
                g10_run = squeeze(mean(gap10, 2));                         % (n_runs x n_out)
                L.gap10 = round(mean(g10_run, 1), 2);
                L.track = round(sum(track_n, 1) / sum(track_d), 4);
                L.mer = round(sum(mer_sum, 1) / sum(track_d), 2);
                L.oracle = round(sum(oracle_sum) / sum(track_d), 2);
                if sum(held_d) > 0
                    L.held = round(sum(held_sum, 1) / sum(held_d), 2);
                    L.held_quiescent = round(sum(quiet_sum) / sum(held_d), 2);
                else
                    L.held = []; L.held_quiescent = [];
                end
                [L.gap10_lo, L.gap10_hi] = cluster_ci(g10_run, ones(n_runs, 1), pair_of_run, ...
                                                      N_BOOT, boot_stream, 'mean');
                [L.track_lo, L.track_hi] = cluster_ci(track_n, track_d, pair_of_run, ...
                                                      N_BOOT, boot_stream, 'ratio');
                entry.(lat{1}) = L;
            end
            entries = [entries, entry]; %#ok<AGROW>

            % ── one example trace per array x off gap (J20 only) ──
            if c == 1
                pick = trace_outputs(outputs, S.settings);
                run = runs(1);
                tr = struct('array', array_names{a}, 'off', design.off_kinds{o}, ...
                    'signal_deg', run.signal_deg, 'hop_theta_deg', run.hop_theta_deg.', ...
                    'hop_start', run.hop_start.', 'on_steps', design.on_steps, ...
                    'oracle', round(double(run.mer_oracle.'), 1), ...
                    'quiescent', round(double(run.mer_quiescent.'), 1), ...
                    'keys', {pick.keys}, 'same', round(double(run.mer_same(:, pick.index).'), 1), ...
                    'next', round(double(run.mer_next(:, pick.index).'), 1));
                traces = [traces, tr]; %#ok<AGROW>
            end
            fprintf('%s %s %s: %d runs\n', array_names{a}, design.cells(c).name, design.off_kinds{o}, n_runs);
        end
    end
end

study = struct('settings', struct('lambda', design.forgetting_lambda, 'horizon', horizon, ...
                   'on_steps', design.on_steps, 'n_hops', design.n_hops, 'min_hop_deg', design.min_hop_deg, ...
                   'periods', design.periods, 'thresholds_db', design.thresholds_db, ...
                   'statistics', {design.statistics}, 'temp_lambda', design.temp_lambda, ...
                   'packet_us', PACKET_S * 1e6, 'gap_ok_db', GAP_OK_DB, 'first_k', FIRST_K, ...
                   'leak_eps2_db', design.leak_eps2_db, 'n_boot', N_BOOT), ...
               'entries', entries, 'traces', traces);
save(fullfile(res_dir, 'scheduler.mat'), 'study');
file_id = fopen(fullfile(res_dir, 'scheduler.json'), 'w', 'n', 'UTF-8');
fprintf(file_id, '%s', jsonencode(study));
fclose(file_id);
fprintf('wrote %s\n', fullfile(res_dir, 'scheduler.json'));
end


% ────────────────────────── HELPERS ───────────────────────────────

function list = describe(outputs, settings)
% One short record per output, with a stable key for the report.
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
    stat = o.statistic; if isempty(stat), stat = ''; end
    X = o.threshold_db; if ~isfinite(X), X = []; end
    list{k} = struct('key', sprintf('%s|%s|%s|%s', method, arm, stat, num2str(X)), ...
                     'method', method, 'arm', arm, 'statistic', stat, 'x', X, 'unit', o.unit - 1);
end
list = [list{:}];
end

function pick = trace_outputs(outputs, settings)
% Outputs shown in the example trace: delivered vs innovation-triggered flush.
want = {'every', 'detect_and_null', '', NaN;
        'trigger', 'detect_and_null', 'flush', 6;
        'periodic', 'detect_and_null', '', NaN;
        'every', 'max_sinr', '', settings.loadings(2);
        'trigger', 'max_sinr', 'flush', 6;
        'every', 'frequency_aware_null', '', NaN;
        'trigger', 'frequency_aware_null', 'flush', 6};
pick = struct('index', [], 'keys', {{}});
for w = 1:size(want, 1)
    for k = 1:numel(outputs)
        o = outputs(k);
        if ~strcmp(o.schedule, want{w, 1}) || ~strcmp(o.method, want{w, 2}), continue; end
        if strcmp(o.schedule, 'trigger') && (~strcmp(o.on_trigger, want{w, 3}) || ...
                o.threshold_db ~= want{w, 4} || ~strcmp(o.statistic, 'innovation')), continue; end
        if strcmp(o.schedule, 'periodic') && o.period ~= 100, continue; end
        if strcmp(o.method, 'max_sinr') && o.loading ~= settings.loadings(2), continue; end
        pick.index(end + 1) = k;
        key = sprintf('%s|%s', o.method, o.schedule);
        if strcmp(o.schedule, 'trigger'), key = [key '|' o.on_trigger]; end
        if strcmp(o.schedule, 'periodic'), key = [key '|100']; end
        pick.keys{end + 1} = key;
        break
    end
end
end

function v = finite_or_null(x)
% JSON has no Inf: never-recovered medians become -1 (shown as "never").
v = x;
v(isinf(v)) = -1;
end

function [lo, hi] = cluster_ci(num, den, cluster, n_boot, stream, kind)
% 90 % bootstrap CI, resampling whole pairs (clusters).
ids = unique(cluster);
n_c = numel(ids);
n_out = size(num, 2);
draws = zeros(n_boot, n_out);
for b = 1:n_boot
    pick = ids(randi(stream, n_c, n_c, 1));
    rows = [];
    for p = pick(:).'
        rows = [rows, find(cluster == p)]; %#ok<AGROW>
    end
    if strcmp(kind, 'ratio')
        draws(b, :) = sum(num(rows, :), 1) / sum(den(rows));
    else
        draws(b, :) = mean(num(rows, :), 1);
    end
end
lo = round(percentile_columns(draws, 5), 4);
hi = round(percentile_columns(draws, 95), 4);
end

function q = percentile_columns(values, p)
% Per column: linear interpolation between order statistics at (n-1)p/100.
% Inf is an order statistic like any other (never recovered sorts last).
% [MATLAB] prctile needs the Statistics Toolbox; this does not.
q = nan(1, size(values, 2));
for k = 1:size(values, 2)
    v = sort(values(~isnan(values(:, k)), k));
    n = numel(v);
    if n == 0, continue; end
    position = 1 + (n - 1) * p / 100;
    low = floor(position);
    high = min(low + 1, n);
    if position == low
        q(k) = v(low);
    elseif isinf(v(high))
        q(k) = Inf;
    else
        q(k) = v(low) + (position - low) * (v(high) - v(low));
    end
end
end
