function summary = analyze_fx(stage, t1_db, t2_db, statistic)
% ══════════════════════════════════════════════════════════════════
% ANALYZE_FX
% [M8-PRE fixes] F1-F3: the threshold pass (distributions of F1's and F2's
% statistics) and the variants scored from the measuring pass.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md, section "F1-F3")
% ══════════════════════════════════════════════════════════════════
%
%   summary = ANALYZE_FX('calibrate')
%   summary = ANALYZE_FX('score', t1_db, t2_db, statistic)
%
%   DATA. The measuring pass (results/fx/*_measure.mat) gives per packet
%   gap_guard's and guard+F3's MER and guard+F3's fix log; the stored runs
%   give max SINR at the rule, the plain beam and the oracle for the SAME
%   packets (the shards checked the pairing). Only scored packets are kept:
%   W5 after the 30-packet settle; W1 / W2 the stored score mask (onset: the
%   jammed packets); the steady replay its scored packets.
%
%   SELECTION. F1 and F2 never change R_in (fx_design), so per packet:
%     F2 drops      = R_in top > T2  and  head along it < T2
%     F1 statistic  = the tail ratio of the weights F2 leaves (gap or plain
%                     beam) over max SINR, statistic 'tail_mean' / 'block_max'
%     F1 switches   = statistic > T1
%     guard+F3+F1    : max SINR if F1 switches, else guard+F3
%     guard+F3+F1+F2 : max SINR if F1 switches, else plain if F2 drops, else guard+F3
%   The live pass checks this against the code (analyze_fx_live).
%
%   CELLS, as analyze_w5 / analyze_w12: W5 per array x setting x SNR x JNR
%   x hardware (24 runs), gap = MER_oracle - MER with error powers averaged
%   over the scored packets, median over runs; rate = mean per-packet rate and
%   rate at the median packet MER. W1 / W2 per array x study x cell x
%   hardware; onset: mean per-packet gap on the jammed packets. Steady replay
%   per array x SNR x hardware x JNR, gap to the case's oracle.
%
%   Writes results/fx_calibration.mat or results/fx_summary.{mat,json}.

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(fileparts(this_folder), 'agnostic_pilot'));
runs = load_runs(this_folder);
fprintf('%d runs loaded (%d W5, %d W1/W2, %d steady cases)\n', numel(runs), sum(strcmp({runs.src}, 'w5')), ...
        sum(strcmp({runs.src}, 'w12')), sum(strcmp({runs.src}, 'steady')));
switch stage
    case 'calibrate'
        summary = calibrate(runs);
        save(fullfile(this_folder, 'results', 'fx_calibration.mat'), 'summary', '-v7');
    case 'score'
        if ~(isscalar(t1_db) && isscalar(t2_db) && ismember(statistic, {'tail_mean', 'block_max'}))
            error('analyze_fx:Thresholds', 'score needs t1_db, t2_db and statistic.');
        end
        summary = score(runs, t1_db, t2_db, statistic);
        save(fullfile(this_folder, 'results', 'fx_summary.mat'), 'summary', '-v7');
        fid = fopen(fullfile(this_folder, 'results', 'fx_summary.json'), 'w');
        fprintf(fid, '%s', jsonencode(summary));          % [MATLAB] R2020a: no PrettyPrint
        fclose(fid);
    otherwise
        error('analyze_fx:Stage', 'stage must be ''calibrate'' or ''score''.');
end
end

% ═════════════════════════ LOADING ════════════════════════════════

function runs = load_runs(this_folder)
% Every run of the measuring pass, scored packets only. mer columns:
% [gap_guard, guard_f3, max_sinr_rule, plain, oracle]; stat columns:
% [f3_added, rin_top_db, head_db, r_gap_mean, r_gap_block, r_plain_mean, r_plain_block].
ARRAYS = {'irregular_array_4', 'patchs_with_monopoles'};
STAT = [1:3, 5:8];
d5 = w5_design();
d12 = w12_design();
dx = fx_design();
w5_settings = d5.settings;
[w5_settings.phase_samples] = deal(NaN);
settings = [w5_settings, dx.tail_settings];
template = struct('src', '', 'array', '', 'group', '', 'family', '', 'cell', '', 'snr', NaN, 'jnr', NaN, ...
                  'hw', false, 'q', NaN, 'seed', NaN, 'phase', NaN, 'mer', [], 'stat', [], ...
                  'packet_on', [], 'head_on', [], 'onset', [], 'case_oracle', NaN);
runs = repmat(template, 0, 1);
fx_dir = fullfile(this_folder, 'results', 'fx');

% ── W5 grid and the tail settings ──
for a = 1:numel(ARRAYS)
    for k = 1:numel(settings)
        setting = settings(k);
        for snr = d5.snr_port_db
            F = load(fullfile(fx_dir, sprintf('%s_%s_s%d_measure.mat', ARRAYS{a}, setting.name, snr)));
            if F.done ~= size(F.jobs, 1)
                error('analyze_fx:Partial', '%s %s SNR %d is partial.', ARRAYS{a}, setting.name, snr);
            end
            paired = k <= numel(d5.settings);
            if paired
                S = load(fullfile(this_folder, 'results', 'w5', sprintf('%s_%s_s%d.mat', ARRAYS{a}, setting.name, snr)), ...
                         'runs', 'jobs', 'METHODS');
                [found, index] = ismember(F.jobs, S.jobs, 'rows');
                if ~all(found)
                    error('analyze_fx:Pairing', 'W5 jobs differ: %s %s.', ARRAYS{a}, setting.name);
                end
                ref_cols = cellfun(@(n) find(strcmp(S.METHODS, n)), {'max_sinr_rule', 'plain', 'oracle'});
            else
                own_cols = cellfun(@(n) find(strcmp(F.COLUMNS, n)), ...
                                   {'gap_guard', 'guard_f3m', 'max_sinr_rule', 'plain', 'oracle'});
            end
            scored = (1:F.n_steps).' > d5.settle_steps;
            m_log = find(strcmp(F.COLUMNS(F.LOGGED), 'guard_f3m'));
            for j = 1:numel(F.runs)
                R = F.runs(j);
                if paired
                    ref = S.runs(index(j));
                    if ref.seed ~= R.seed || ref.phase ~= R.phase || ref.jnr ~= R.jnr
                        error('analyze_fx:Pairing', 'W5 run %d is not the stored run.', j);
                    end
                    mer = [R.mer(:, 1:2), ref.mer(:, ref_cols)];
                else
                    mer = R.mer(:, own_cols);
                end
                gap_on = double(R.gap_on) > 0;
                last_gap = cummax((1:numel(gap_on)).' .* gap_on);      % last jammed gap so far (0: none)
                onset = double(R.packet_on) > 0 & ((1:numel(gap_on)).' - last_gap > 10 | last_gap == 0);
                e = template;
                e.src = 'w5'; e.array = ARRAYS{a}; e.group = setting.name; e.family = setting.family;
                e.cell = setting.name; e.snr = snr; e.jnr = R.jnr; e.hw = R.build > 0; e.seed = R.seed;
                e.phase = R.phase; e.mer = single(mer(scored, :));
                e.stat = single(R.fixlog(scored, STAT, m_log));
                e.packet_on = single(R.packet_on(scored)); e.head_on = single(R.head_on(scored));
                e.onset = onset(scored);
                runs(end + 1, 1) = e; %#ok<AGROW>
            end
        end
    end
end

% ── W1 / W2 studies ──
for a = 1:numel(ARRAYS)
    for study = {'onset', 'sparse', 'pulse', 'gapped'}
        cells = d12.cells.(study{1});
        for c = 1:numel(cells)
            name = sprintf('%s_%s_%s', ARRAYS{a}, study{1}, cells(c).name);
            F = load(fullfile(fx_dir, [name, '_measure.mat']));
            S = load(fullfile(this_folder, 'results', 'w12', [name, '.mat']), 'runs', 'METHODS');
            if F.done_pairs ~= size(F.pairs, 1) || numel(F.runs) ~= numel(S.runs)
                error('analyze_fx:Partial', '%s is partial.', name);
            end
            ref_cols = cellfun(@(n) find(strcmp(S.METHODS, n)), {'max_sinr_rule', 'quiescent', 'oracle'});
            m_log = find(strcmp(F.METHODS, 'guard_f3m'));
            for j = 1:numel(F.runs)
                R = F.runs(j);
                ref = S.runs(j);
                if ref.pair ~= R.pair || ref.seed ~= R.seed
                    error('analyze_fx:Pairing', '%s run %d is not the stored run.', name, j);
                end
                if strcmp(study{1}, 'onset')
                    scored = R.jammer_on(:);
                else
                    scored = R.score(:);
                end
                mer = [R.mer(:, 1:2), ref.mer(:, ref_cols)];
                e = template;
                e.src = 'w12'; e.array = ARRAYS{a}; e.group = study{1}; e.family = study{1};
                e.cell = cells(c).name; e.snr = cells(c).snr_port_db; e.jnr = cells(c).jnr_port_db;
                e.hw = R.build > 0; e.q = cells(c).q; e.seed = R.seed;
                e.mer = single(mer(scored, :));
                e.stat = single(R.fixlog(scored, STAT, m_log));
                e.packet_on = single(R.jammer_on(scored)); e.head_on = single(R.gap_on(scored));
                e.onset = false(nnz(scored), 1);
                runs(end + 1, 1) = e; %#ok<AGROW>
            end
        end
    end
end

% ── steady replay ──
for a = 1:numel(ARRAYS)
    for snr = [0, 5, 20]
        F = load(fullfile(fx_dir, sprintf('%s_steady_snr%d_measure.mat', ARRAYS{a}, snr)));
        cols = cellfun(@(n) find(strcmp(F.COLUMNS, n)), {'gap_guard', 'guard_f3m', 'max_sinr_rule', 'plain'});
        m_log = find(strcmp(F.COLUMNS(F.LOGGED), 'guard_f3m'));
        for r = 1:F.row
            err = double(F.errors{r});
            e = template;
            e.src = 'steady'; e.array = ARRAYS{a}; e.group = 'steady'; e.family = 'steady';
            e.cell = sprintf('snr%d', snr); e.snr = snr; e.jnr = F.meta(r, 10); e.hw = F.meta(r, 7) > 0;
            e.seed = F.meta(r, 8);
            e.mer = single([-10 * log10(err(:, cols)), nan(size(err, 1), 1)]);
            e.stat = single(F.fixlogs{r}(:, STAT, m_log));
            e.packet_on = ones(size(err, 1), 1, 'single'); e.head_on = ones(size(err, 1), 1, 'single');
            e.onset = false(size(err, 1), 1);
            e.case_oracle = F.meta(r, 13);
            runs(end + 1, 1) = e; %#ok<AGROW>
        end
    end
end
end

% ═════════════════════════ CALIBRATION ════════════════════════════

function out = calibrate(runs)
% F1: the ratio on packets that must not switch (steady replay, W5 spectrum
% and gap640) against the target packets (locked, p200000_d10 onset,
% sparse q = 0). F2: the head statistic with the head clean / jammed.
src = {runs.src};
family = {runs.family};
group = {runs.group};
no_switch = strcmp(src, 'steady') | (strcmp(src, 'w5') & ismember(family, {'spectrum', 'longgap'}));
targets = struct('name', {'locked (jammed packets)', 'p200000_d10 onset packets', 'sparse q = 0 (jammed)'}, ...
                 'runs', {strcmp(family, 'locked'), strcmp(group, 'p200000_d10'), ...
                          strcmp(src, 'w12') & strcmp(family, 'sparse') & [runs.q] == 0}, ...
                 'packets', {@(e) e.packet_on > 0, @(e) e.onset, @(e) e.packet_on > 0});

out = struct();
for s = [4, 5]
    label = {'', '', '', 'tail_mean', 'block_max'};
    fprintf('\n=== F1 statistic %s (gap weights / max SINR on the tail, dB) ===\n', label{s});
    fprintf('Must not switch (steady replay; W5 spectrum + gap640): max per array x SNR x hardware\n');
    fprintf('| array | SNR | hardware | max | p99.9 | packets |\n|---|---|---|---|---|---|\n');
    worst = -Inf;
    for a = unique({runs(no_switch).array})
        for snr = [0, 5, 20]
            for h = [false, true]
                pick = no_switch & strcmp({runs.array}, a{1}) & [runs.snr] == snr & [runs.hw] == h;
                if ~any(pick), continue, end
                x = double(cell2mat(arrayfun(@(e) e.stat(:, s), runs(pick), 'UniformOutput', false)));
                worst = max(worst, max(x));
                fprintf('| %s | %d | %s | %.2f | %.2f | %d |\n', short(a{1}), snr, hw_name(h), max(x), ...
                        prctile_(x, 99.9), numel(x));
            end
        end
    end
    fprintf('Overall max: %.2f dB\n', worst);
    out.(label{s}).no_switch_max = worst;
    for t = 1:numel(targets)
        fprintf('\nTarget: %s. Share above T1 = 1 / 1.5 / 2 / 3 / 6 dB; median; MER gain if switched (median, dB)\n', ...
                targets(t).name);
        fprintf('| array | SNR | JNR | hardware | >1 | >1.5 | >2 | >3 | >6 | median | gain |\n');
        fprintf('|---|---|---|---|---|---|---|---|---|---|---|\n');
        tr = runs(targets(t).runs);
        for a = unique({tr.array})
            for snr = unique([tr.snr])
                for jnr = unique([tr.jnr])
                    for h = [false, true]
                        pick = tr(strcmp({tr.array}, a{1}) & [tr.snr] == snr & [tr.jnr] == jnr & [tr.hw] == h);
                        x = []; gain = [];
                        for e = pick.'
                            in = targets(t).packets(e);
                            x = [x; double(e.stat(in, s))]; %#ok<AGROW>
                            gain = [gain; double(e.mer(in, 3) - e.mer(in, 2))]; %#ok<AGROW>
                        end
                        if isempty(x), continue, end
                        fprintf('| %s | %d | %d | %s | %.2f | %.2f | %.2f | %.2f | %.2f | %.2f | %.2f |\n', ...
                                short(a{1}), snr, jnr, hw_name(h), mean(x > 1), mean(x > 1.5), mean(x > 2), ...
                                mean(x > 3), mean(x > 6), median(x), median(gain));
                    end
                end
            end
        end
    end
end

% ── F2: the head along R_in's top eigenvector, over the floor ──
fprintf('\n=== F2 statistic (head along R_in''s top eigenvector over the floor, dB) ===\n');
fprintf('| population | packets | min | p0.1 | median | p99.9 | max |\n|---|---|---|---|---|---|---|\n');
pops = {'head clean, R_in top > 3 dB (W5, W1/W2)', @(e) e.head_on == 0 & e.stat(:, 2) > 3, ~strcmp(src, 'steady');
        'head partly jammed (W5, 0 < share < 1)', @(e) e.head_on > 0 & e.head_on < 1, strcmp(src, 'w5');
        'head fully jammed (W5, W1/W2)', @(e) e.head_on >= 1, ~strcmp(src, 'steady');
        'steady replay (always jammed)', @(e) true(size(e.head_on)), strcmp(src, 'steady')};
for p = 1:size(pops, 1)
    x = [];
    for e = runs(pops{p, 3}).'
        x = [x; double(e.stat(pops{p, 2}(e), 3))]; %#ok<AGROW>
    end
    fprintf('| %s | %d | %.2f | %.2f | %.2f | %.2f | %.2f |\n', pops{p, 1}, numel(x), min(x), prctile_(x, 0.1), ...
            median(x), prctile_(x, 99.9), max(x));
    out.f2(p).name = pops{p, 1};
    out.f2(p).values = [min(x), prctile_(x, 0.1), median(x), prctile_(x, 99.9), max(x)];
end
fprintf('\nJammed heads by JNR (W5 + W1/W2 + steady): min head statistic per JNR and head share\n');
fprintf('| JNR | share < 0.25 | share 0.25-1 | share 1 |\n|---|---|---|---|\n');
for jnr = unique([runs.jnr])
    v = nan(1, 3);
    for e = runs([runs.jnr] == jnr).'
        bins = {e.head_on > 0 & e.head_on < 0.25, e.head_on >= 0.25 & e.head_on < 1, e.head_on >= 1};
        for b = 1:3
            if any(bins{b})
                v(b) = min([v(b), double(min(e.stat(bins{b}, 3)))]);
            end
        end
    end
    fprintf('| %d | %.2f | %.2f | %.2f |\n', jnr, v);
end
fprintf('\nR_in top over its floor where the head is clean and R_in holds no jammer (W5 before any jammer): ');
x = [];
for e = runs(strcmp(src, 'w5')).'
    x = [x; double(e.stat(e.head_on == 0 & e.packet_on == 0 & e.stat(:, 2) < 3, 2))]; %#ok<AGROW>
end
fprintf('max %.2f dB over %d packets\n', max([x; -Inf]), numel(x));
end

% ═════════════════════════ SCORING ════════════════════════════════

function summary = score(runs, t1, t2, statistic)
VARIANTS = {'gap_guard', 'guard_f3', 'guard_f3_f1', 'guard_f3_f1_f2', 'max_sinr_rule', 'plain', 'oracle'};
s_gap = 4 + strcmp(statistic, 'block_max');
for k = 1:numel(runs)
    e = runs(k);
    st = double(e.stat);
    mer = double(e.mer);
    drop = st(:, 2) > t2 & st(:, 3) < t2;
    switch1 = st(:, s_gap) > t1;
    stat2 = st(:, s_gap);
    stat2(drop) = st(drop, s_gap + 2);
    switch2 = stat2 > t1;
    f1 = mer(:, 2);
    f1(switch1) = mer(switch1, 3);
    f12 = mer(:, 2);
    f12(drop) = mer(drop, 4);
    f12(switch2) = mer(switch2, 3);
    runs(k).v = [mer(:, 1:2), f1, f12, mer(:, 3:5)];
    runs(k).flags = [switch1, drop, switch2];
end

% ── per run, then per cell ──
src = {runs.src};
cells = struct('src', {}, 'array', {}, 'group', {}, 'family', {}, 'cell', {}, 'snr', {}, 'jnr', {}, ...
               'hw', {}, 'q', {}, 'gap', {}, 'gap_p90', {}, 'rate_mean', {}, 'rate_median', {}, ...
               'switch1', {}, 'drop', {}, 'switch2', {}, 'n', {});
keys = arrayfun(@(e) sprintf('%s|%s|%s|%s|%d|%d|%d', e.src, e.array, e.group, e.cell, e.snr, e.jnr, e.hw), ...
                runs, 'UniformOutput', false);
[unique_keys, ~, which] = unique(keys, 'stable');
for c = 1:numel(unique_keys)
    members = runs(which == c);
    n = numel(members);
    gap = zeros(n, numel(VARIANTS));
    r_mean = zeros(n, numel(VARIANTS));
    r_med = zeros(n, numel(VARIANTS));
    flags = zeros(n, 3);
    for r = 1:n
        e = members(r);
        v = e.v;
        if strcmp(e.src, 'steady')
            m_db = -10 * log10(mean(10 .^ (-v / 10), 1));
            gap(r, :) = e.case_oracle - m_db;
        elseif strcmp(e.group, 'onset') && strcmp(e.src, 'w12')
            gap(r, :) = mean(v(:, end) - v, 1);
        else
            m_db = -10 * log10(mean(10 .^ (-v / 10), 1));
            gap(r, :) = m_db(end) - m_db;
        end
        r_mean(r, :) = mean(m8_score('rate', v), 1);
        r_med(r, :) = m8_score('rate', median(v, 1));
        flags(r, :) = mean(e.flags, 1);
    end
    e = members(1);
    cells(end + 1) = struct('src', e.src, 'array', e.array, 'group', e.group, 'family', e.family, ...
        'cell', e.cell, 'snr', e.snr, 'jnr', e.jnr, 'hw', e.hw, 'q', e.q, 'gap', median(gap, 1), ...
        'gap_p90', p90(gap), 'rate_mean', mean(r_mean, 1), 'rate_median', median(r_med, 1), ...
        'switch1', mean(flags(:, 1)), 'drop', mean(flags(:, 2)), 'switch2', mean(flags(:, 3)), 'n', n); %#ok<AGROW>
end
G = cell2mat({cells.gap}.');
csrc = {cells.src};
cfam = {cells.family};
cgroup = {cells.group};
fprintf('\nThresholds: T1 = %.2f dB (%s), T2 = %.2f dB\n', t1, statistic, t2);

% ── acceptance 1: steady replay ──
st = strcmp(csrc, 'steady');
snr = [cells.snr];
fprintf('\n### Steady replay: cells within 0.30 dB of the oracle\n\n');
fprintf('| Variant | SNR 5 / 20 (48) | SNR 0 (24) | worst, dB | where | F1 switch share (max cell) |\n|---|---|---|---|---|---|\n');
for m = 1:5
    g = G(st, m);
    [worst, at] = max(g);
    sc = cells(st);
    sw = [sc.switch1; sc.switch2];
    sw_max = NaN;
    if m == 3, sw_max = max(sw(1, :)); elseif m == 4, sw_max = max(sw(2, :)); end
    fprintf('| %s | %d | %d | %.2f | %s SNR %d %s J%d | %.4f |\n', VARIANTS{m}, sum(g(snr(st) > 0) <= 0.30), ...
            sum(g(snr(st) == 0) <= 0.30), worst, short(sc(at).array), sc(at).snr, hw_name(sc(at).hw), sc(at).jnr, sw_max);
end
steady_cells = cells(st);
summary_steady = struct('variants', {VARIANTS}, 'within_030_snr520', sum(G(st & snr > 0, :) <= 0.30, 1), ...
                        'within_030_snr0', sum(G(st & snr == 0, :) <= 0.30, 1), 'worst', max(G(st, :), [], 1), ...
                        'switch1_total', sum([steady_cells.switch1] > 0), 'drop_total', sum([steady_cells.drop] > 0));

% ── acceptance 2: regression families, against gap_guard ──
fams = struct('name', {'W5 spectrum', 'W5 gap640', 'W5 fast pulses (p160, p2000)', 'W5 duty 0.9 (p20000, p200000)', ...
                       'W1/W2 onset', 'W1/W2 sparse q > 0', 'W1/W2 gapped', 'W1/W2 pulse', ...
                       'W5 p20000 / p200000 d10 / d50', 'W5 locked', 'W5 locked, gap-tail phase', 'W1/W2 sparse q = 0'}, ...
              'pick', {strcmp(csrc, 'w5') & strcmp(cfam, 'spectrum'), strcmp(csrc, 'w5') & strcmp(cfam, 'longgap'), ...
                       strcmp(csrc, 'w5') & (startsWith(cgroup, 'p160_') | startsWith(cgroup, 'p2000_')), ...
                       strcmp(csrc, 'w5') & ismember(cgroup, {'p20000_d90', 'p200000_d90'}), ...
                       strcmp(csrc, 'w12') & strcmp(cgroup, 'onset'), ...
                       strcmp(csrc, 'w12') & strcmp(cgroup, 'sparse') & [cells.q] > 0, ...
                       strcmp(csrc, 'w12') & strcmp(cgroup, 'gapped'), strcmp(csrc, 'w12') & strcmp(cgroup, 'pulse'), ...
                       strcmp(csrc, 'w5') & ismember(cgroup, {'p20000_d10', 'p20000_d50', 'p200000_d10', 'p200000_d50'}), ...
                       strcmp(csrc, 'w5') & strcmp(cfam, 'locked'), strcmp(csrc, 'w5') & strcmp(cfam, 'locked_tail'), ...
                       strcmp(csrc, 'w12') & strcmp(cgroup, 'sparse') & [cells.q] == 0});
fprintf('\n### Change against gap_guard per family: cells worse by > 0.05 dB / better by > 0.05 dB; worst change, dB\n\n');
fprintf('| Family | cells | guard+F3 | +F1 | +F1+F2 |\n|---|---|---|---|---|\n');
regress = struct('name', {}, 'worse', {}, 'better', {}, 'worst', {}, 'best', {});
for f = 1:numel(fams)
    d = G(fams(f).pick, 2:4) - G(fams(f).pick, 1);
    txt = arrayfun(@(m) sprintf('%d / %d; %+.2f', sum(d(:, m) > 0.05), sum(d(:, m) < -0.05), max(d(:, m))), ...
                   1:3, 'UniformOutput', false);
    fprintf('| %s | %d | %s |\n', fams(f).name, nnz(fams(f).pick), strjoin(txt, ' | '));
    regress(f) = struct('name', fams(f).name, 'worse', sum(d > 0.05, 1), 'better', sum(d < -0.05, 1), ...
                        'worst', max(d, [], 1), 'best', min(d, [], 1));
end
fprintf('\nCells worse than gap_guard by > 0.05 dB (any variant, regression families only):\n');
for f = 1:8
    idx = find(fams(f).pick);
    for i = idx
        d = G(i, 2:4) - G(i, 1);
        if any(d > 0.05)
            c = cells(i);
            fprintf('  %s %s %s SNR %d J%d %s: guard %.2f -> F3 %.2f, F1 %.2f, F1+F2 %.2f (max SINR %.2f); switch %.3f / %.3f, drop %.3f\n', ...
                    c.src, short(c.array), c.cell, c.snr, c.jnr, hw_name(c.hw), G(i, 1:4), G(i, 5), c.switch1, c.switch2, c.drop);
        end
    end
end

% ── the W5 table: worst cell per setting x array ──
fprintf('\n### W5: worst cell per setting x array, median gap to the oracle, dB (fail > 1 dB in bold)\n\n');
fprintf('| Setting | Array | gap_guard | guard+F3 | +F1 | +F1+F2 | max SINR | Fails guard / F3 / F1 / F1+F2 (of 12) | F1 switch / F2 drop share (worst cell, F1+F2) |\n');
fprintf('|---|---|---|---|---|---|---|---|---|\n');
w5 = strcmp(csrc, 'w5');
groups = unique(cgroup(w5), 'stable');
for g = groups
    for a = {'irregular_array_4', 'patchs_with_monopoles'}
        pick = w5 & strcmp(cgroup, g{1}) & strcmp({cells.array}, a{1});
        Gp = G(pick, :);
        sub = cells(pick);
        worst = max(Gp(:, 1:5), [], 1);
        fails = sum(Gp(:, 1:4) > 1, 1);
        [~, at] = max(Gp(:, 4));
        txt = arrayfun(@(x) bold(x), worst, 'UniformOutput', false);
        fprintf('| %s | %s | %s | %s | %.2f / %.2f |\n', g{1}, short(a{1}), strjoin(txt, ' | '), ...
                sprintf('%d / %d / %d / %d', fails), sub(at).switch2, sub(at).drop);
    end
end
fprintf('\nFailing W5 cells (median gap > 1 dB), of %d: %s\n', nnz(w5), ...
        strjoin(arrayfun(@(m) sprintf('%s %d', VARIANTS{m}, sum(G(w5, m) > 1)), 1:5, 'UniformOutput', false), ', '));

% ── targets, cell by cell ──
fprintf('\n### Targets, per cell: median gap to the oracle, dB, and rate (mean / at median MER, Mb/s)\n\n');
fprintf('| Cell | SNR | JNR | hw | gap_guard | guard+F3 | +F1 | +F1+F2 | max SINR | rate guard | rate +F1 | rate +F1+F2 | rate oracle | switch / drop |\n');
fprintf('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|\n');
target_groups = {'locked2080_d10', 'locked2080_d50', 'locked2080_d10_tail', 'locked2080_d50_tail', ...
                 'p200000_d10', 'p200000_d50', 'p20000_d10'};
for g = target_groups
    for a = {'irregular_array_4', 'patchs_with_monopoles'}
        idx = find(w5 & strcmp(cgroup, g{1}) & strcmp({cells.array}, a{1}));
        for i = idx
            c = cells(i);
            fprintf('| %s %s | %d | %d | %s | %.2f | %.2f | %.2f | %.2f | %.2f | %.1f / %.0f | %.1f / %.0f | %.1f / %.0f | %.1f / %.0f | %.2f / %.2f |\n', ...
                    short(c.array), c.cell, c.snr, c.jnr, hw_name(c.hw), G(i, 1:5), c.rate_mean(1), c.rate_median(1), ...
                    c.rate_mean(3), c.rate_median(3), c.rate_mean(4), c.rate_median(4), c.rate_mean(7), c.rate_median(7), ...
                    c.switch2, c.drop);
        end
    end
end
fprintf('\nW1/W2 sparse q = 0 (reactive):\n');
for i = find(strcmp(csrc, 'w12') & strcmp(cgroup, 'sparse') & [cells.q] == 0)
    c = cells(i);
    fprintf('  %s %s %s: %s (max SINR %.2f); switch %.2f / %.2f\n', short(c.array), c.cell, hw_name(c.hw), ...
            sprintf('%.2f ', G(i, 1:4)), G(i, 5), c.switch1, c.switch2);
end

% ── onset packets of p200000_d10 (mean gap over those packets) ──
fprintf('\n### p200000_d10 onset packets (jammed, last jammed gap > 10 steps back): mean gap, dB\n\n');
fprintf('| array | SNR | JNR | hw | packets | gap_guard | guard+F3 | +F1 | +F1+F2 | max SINR |\n|---|---|---|---|---|---|---|---|---|---|\n');
for a = {'irregular_array_4', 'patchs_with_monopoles'}
    for s_ = [5, 20]
        for jnr = [10, 20, 40]
            for h = [false, true]
                pick = runs(strcmp(src, 'w5') & strcmp({runs.group}, 'p200000_d10') & strcmp({runs.array}, a{1}) & ...
                            [runs.snr] == s_ & [runs.jnr] == jnr & [runs.hw] == h);
                g = [];
                for e = pick.'
                    g = [g; e.v(e.onset, end) - e.v(e.onset, 1:5)]; %#ok<AGROW>
                end
                fprintf('| %s | %d | %d | %s | %d | %s |\n', short(a{1}), s_, jnr, hw_name(h), size(g, 1), ...
                        sprintf('%.2f | ', mean(double(g), 1)));
            end
        end
    end
end

% ── SNR independence (W5 cell pairs SNR 5 / 20) ──
fprintf('\n### SNR independence: W5 cell pairs (SNR 5 vs 20), |difference| of the median gap\n\n');
fprintf('| Variant | pairs | > 0.01 dB | largest, dB |\n|---|---|---|---|\n');
w5c = cells(w5);
G5 = G(w5, :);
key = arrayfun(@(c) sprintf('%s|%s|%d|%d', c.array, c.cell, c.jnr, c.hw), w5c, 'UniformOutput', false);
lo = find([w5c.snr] == 5);
[~, hi] = ismember(key(lo), key([w5c.snr] == 20));
hi_idx = find([w5c.snr] == 20);
hi = hi_idx(hi);
snr_pairs = struct('variant', {}, 'pairs', {}, 'over', {}, 'largest', {});
for m = 1:5
    d = abs(G5(lo, m) - G5(hi, m));
    fprintf('| %s | %d | %d | %.2f |\n', VARIANTS{m}, numel(d), sum(d > 0.01), max(d));
    snr_pairs(m) = struct('variant', VARIANTS{m}, 'pairs', numel(d), 'over', sum(d > 0.01), 'largest', max(d));
end

summary = struct('t1_db', t1, 't2_db', t2, 'statistic', statistic, 'variants', {VARIANTS}, ...
                 'cells', cells, 'steady', summary_steady, 'regression', regress, 'snr_pairs', snr_pairs, ...
                 'created', datestr(now, 31)); %#ok<DATST,TNOW1>
end

% ═════════════════════════ HELPERS ════════════════════════════════

function txt = bold(x)
if x > 1
    txt = sprintf('**%.2f**', x);
else
    txt = sprintf('%.2f', x);
end
end

function name = short(array)
if startsWith(array, 'irregular')
    name = 'irr4';
else
    name = 'patchs';
end
end

function name = hw_name(combined)
if combined
    name = 'combined';
else
    name = 'clean';
end
end

function p = p90(x)
x = sort(x, 1);
p = x(min(size(x, 1), max(1, ceil(0.9 * size(x, 1)))), :);
end

function v = prctile_(x, pct)
% Base MATLAB percentile (no Statistics Toolbox): nearest rank.
x = sort(x(:));
if isempty(x)
    v = NaN;
    return
end
v = x(min(numel(x), max(1, ceil(pct / 100 * numel(x)))));
end
