function summary = analyze_fx_snr()
% ══════════════════════════════════════════════════════════════════
% ANALYZE_FX_SNR
% [M8-PRE fixes] F1 above SNR 20: the no-switch population at port SNR
% 25 / 30 beside the calibration's 0 / 5 / 20, what a switch there would
% cost, and whether F1 still catches the targets at 25 / 30.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md, section "F1-F3",
%          "F1 above SNR 20")
% ══════════════════════════════════════════════════════════════════
%
%   summary = ANALYZE_FX_SNR()
%
%   DATA (results/fx/*_measure.mat; guard+F3 with F1 / F2 measuring only):
%     no-switch population : the steady replay (SNR 0 / 5 / 20 paired, 25 / 30
%                            unpaired) and the W5 spectrum settings + gap640
%                            (SNR 5 / 20 paired, 25 / 30 unpaired), scored
%                            packets only, as analyze_fx('calibrate');
%     targets (25 / 30)    : locked2080_d10 / d50 (jammed packets) and the
%                            p200000_d10 onset packets, as analyze_fx.
%   Thresholds are fx_design's (T1 = 2 dB, 'block_max'); nothing is tuned.
%
%   COST. At 25 / 30 the shards score guard+F3, max SINR at the rule, the
%   oracle and the plain beam per packet, so +F1 is the exact per-packet
%   selection (max SINR where the statistic > T1). Cells as analyze_fx: W5
%   per array x setting x SNR x JNR x hardware, gap = oracle - MER with error
%   powers averaged over the scored packets, median over runs; steady replay
%   per array x SNR x hardware x JNR, gap to the case's oracle.
%
%   Writes results/fx_snr_summary.{mat,json}.

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(fileparts(this_folder), 'agnostic_pilot'));
ARRAYS = {'irregular_array_4', 'patchs_with_monopoles'};
SHORT  = {'irr4', 'patchs'};
HW     = {'clean', 'combined'};
STEADY_SNR = [0, 5, 20, 25, 30];
d5 = w5_design();
dx = fx_design();
t1 = dx.t1_db;
COL = struct('tail_mean', 5, 'block_max', 6);        % fix-log columns of the gap-weight ratios
s_used = COL.(dx.f1_statistic);
fx_dir = fullfile(this_folder, 'results', 'fx');
no_switch_settings = [find(strcmp({d5.settings.family}, 'spectrum')), find(strcmp({d5.settings.family}, 'longgap'))];
snrs_w5 = [d5.snr_port_db, dx.high_snr_port_db];
summary = struct('t1_db', t1, 'statistic', dx.f1_statistic, 'population', [], 'cost', [], 'targets', []);

% ═══════════════ 1. the no-switch population per array x hardware x SNR ═══════════════
pop = struct('array', {}, 'hw', {}, 'snr', {}, 'packets', {}, 'block_max', {}, 'block_p999', {}, ...
             'tail_max', {}, 'tail_p999', {}, 'margin_db', {}, 'switches', {});
cells = struct('src', {}, 'array', {}, 'setting', {}, 'snr', {}, 'jnr', {}, 'hw', {}, 'gap', {}, ...
               'switch_share', {});                   % [guard_f3, +F1, max SINR]
for a = 1:2
    for snr = STEADY_SNR
        stat = {[], []};                               % per hardware: [tail_mean, block_max]
        % steady replay
        S = load(fullfile(fx_dir, sprintf('%s_steady_snr%d_measure.mat', ARRAYS{a}, snr)));
        m_log = find(strcmp(S.COLUMNS(S.LOGGED), 'guard_f3m'));
        cols = cellfun(@(n) find(strcmp(S.COLUMNS, n)), {'guard_f3m', 'max_sinr_rule'});
        jnrs = unique(S.meta(1:S.row, 10)).';
        case_gap = nan(S.row, 3);
        case_switch = nan(S.row, 1);
        for r = 1:S.row
            h = (S.meta(r, 7) > 0) + 1;
            st = double(S.fixlogs{r}(:, [5, 6], m_log));
            stat{h} = [stat{h}; st];
            if snr > 20
                err = double(S.errors{r}(:, cols));
                switched = st(:, s_used - 4) > t1;
                f1 = err(:, 1);
                f1(switched) = err(switched, 2);
                case_gap(r, :) = S.meta(r, 13) + 10 * log10(mean([err(:, 1), f1, err(:, 2)], 1));
                case_switch(r) = mean(switched);
            end
        end
        if snr > 20
            for h = 1:2
                for jnr = jnrs
                    pick = (S.meta(1:S.row, 7) > 0) + 1 == h & S.meta(1:S.row, 10) == jnr;
                    cells(end + 1) = struct('src', 'steady', 'array', SHORT{a}, 'setting', 'steady', 'snr', snr, ...
                        'jnr', jnr, 'hw', h, 'gap', median(case_gap(pick, :), 1), ...
                        'switch_share', mean(case_switch(pick))); %#ok<AGROW>
                end
            end
        end
        % W5 spectrum + gap640
        if ismember(snr, snrs_w5)
            for k = no_switch_settings
                F = load(fullfile(fx_dir, sprintf('%s_%s_s%d_measure.mat', ARRAYS{a}, d5.settings(k).name, snr)));
                check_complete(F);
                m_log = find(strcmp(F.COLUMNS(F.LOGGED), 'guard_f3m'));
                scored = (1:F.n_steps).' > d5.settle_steps;
                gaps = nan(numel(F.runs), 3);
                sw = nan(numel(F.runs), 1);
                for j = 1:numel(F.runs)
                    R = F.runs(j);
                    h = (R.build > 0) + 1;
                    st = double(R.fixlog(scored, [5, 6], m_log));
                    stat{h} = [stat{h}; st];
                    if ~F.paired
                        [gaps(j, :), sw(j)] = run_gap(R, F.COLUMNS, scored, st(:, s_used - 4) > t1);
                    end
                end
                if ~F.paired
                    cells = add_w5_cells(cells, F, gaps, sw, SHORT{a}, d5.settings(k).name, snr);
                end
            end
        end
        for h = 1:2
            x = stat{h};
            pop(end + 1) = struct('array', SHORT{a}, 'hw', HW{h}, 'snr', snr, 'packets', size(x, 1), ...
                'block_max', max(x(:, 2)), 'block_p999', prctile_(x(:, 2), 99.9), 'tail_max', max(x(:, 1)), ...
                'tail_p999', prctile_(x(:, 1), 99.9), 'margin_db', t1 - max(x(:, s_used - 4)), ...
                'switches', sum(x(:, s_used - 4) > t1)); %#ok<AGROW>
        end
    end
end
summary.population = pop;

fprintf('\nF1 above SNR 20. T1 = %.2f dB on %s (fx_design); nothing is tuned here.\n', t1, dx.f1_statistic);
fprintf('\n### No-switch population (steady replay; W5 spectrum + gap640 at SNR 5 / 20 / 25 / 30)\n\n');
fprintf('| Array | Hardware | SNR | Packets | block_max: max / p99.9 | tail_mean: max / p99.9 | Margin to T1, dB | Packets > T1 |\n');
fprintf('|---|---|---|---|---|---|---|---|\n');
for e = pop
    fprintf('| %s | %s | %d | %d | %.2f / %.2f | %.2f / %.2f | %.2f | %d |\n', e.array, e.hw, e.snr, e.packets, ...
            e.block_max, e.block_p999, e.tail_max, e.tail_p999, e.margin_db, e.switches);
end
for snr = STEADY_SNR
    e = pop([pop.snr] == snr);
    fprintf('SNR %d: largest %s %.2f dB, margin %.2f dB, %d of %d packets above T1\n', snr, dx.f1_statistic, ...
            max([e.block_max]), t1 - max([e.block_max]), sum([e.switches]), sum([e.packets]));
end

% ═══════════════ 2. what a switch costs at 25 / 30 (no-switch cells) ═══════════════
summary.cost = cells;
G = cell2mat({cells.gap}.');
change = G(:, 2) - G(:, 1);
fprintf('\n### Cost of F1 on the no-switch cells at SNR 25 / 30 (gap to the oracle, dB, median over runs)\n\n');
fprintf('| Family | SNR | Cells | Cells with a switch | +F1 worse than guard+F3 by > 0.05 dB | Largest change, dB | guard+F3 worst | max SINR worst |\n');
fprintf('|---|---|---|---|---|---|---|---|\n');
fam = {'steady', 'W5 spectrum + gap640'};
for f = 1:2
    for snr = dx.high_snr_port_db
        pick = strcmp({cells.src}, 'steady') == (f == 1) & [cells.snr] == snr;
        fprintf('| %s | %d | %d | %d | %d | %+.2f | %.2f | %.2f |\n', fam{f}, snr, sum(pick), ...
                sum([cells(pick).switch_share] > 0), sum(change(pick) > 0.05), max([change(pick); -Inf]), ...
                max(G(pick, 1)), max(G(pick, 3)));
    end
end
hit = find([cells.switch_share] > 0);
if ~isempty(hit)
    fprintf('\nCells where F1 switches at all:\n');
    for c = hit
        e = cells(c);
        fprintf('  %s %s %s SNR %d J%d %s: switch share %.4f; guard+F3 %.2f -> +F1 %.2f (max SINR %.2f)\n', ...
                e.src, e.array, e.setting, e.snr, e.jnr, HW{e.hw}, e.switch_share, e.gap(1), e.gap(2), e.gap(3));
    end
end

% ═══════════════ 3. the targets at 25 / 30 ═══════════════
targets = struct('array', {}, 'setting', {}, 'snr', {}, 'jnr', {}, 'hw', {}, 'share', {}, 'median_stat', {}, ...
                 'gap', {}, 'onset_gap', {});
fprintf('\n### Targets at SNR 25 / 30: share of target packets above T1, median %s (dB), cell gap and onset-packet gap\n\n', ...
        dx.f1_statistic);
fprintf('| Cell | SNR | Hardware | > T1, J10 / J20 / J40 | Median stat | Cell gap guard+F3 | +F1 | max SINR | Onset gap guard+F3 / +F1 / max SINR (J40) |\n');
fprintf('|---|---|---|---|---|---|---|---|---|\n');
target_settings = {'locked2080_d10', 'locked2080_d50', 'p200000_d10'};
for a = 1:2
    for t = 1:numel(target_settings)
        name = target_settings{t};
        for snr = dx.high_snr_port_db
            F = load(fullfile(fx_dir, sprintf('%s_%s_s%d_measure.mat', ARRAYS{a}, name, snr)));
            check_complete(F);
            m_log = find(strcmp(F.COLUMNS(F.LOGGED), 'guard_f3m'));
            scored = (1:F.n_steps).' > d5.settle_steps;
            for h = 1:2
                share = nan(1, 3); med = nan(1, 3); gap = nan(3, 3); onset = nan(3, 3);
                for ji = 1:3
                    jnr = d5.jnr_port_db(ji);
                    runs = F.runs([F.runs.jnr] == jnr & ([F.runs.build] > 0) + 1 == h);
                    x = []; g = nan(numel(runs), 3); og = [];
                    for j = 1:numel(runs)
                        R = runs(j);
                        st = double(R.fixlog(scored, s_used, m_log));
                        switched = st > t1;
                        idx = (1:F.n_steps).';
                        gap_on = double(R.gap_on) > 0;
                        last_gap = cummax(idx .* gap_on);
                        is_onset = double(R.packet_on) > 0 & (idx - last_gap > 10 | last_gap == 0);
                        if startsWith(name, 'p200000')
                            in = is_onset(scored);
                        else
                            in = double(R.packet_on(scored)) > 0;
                        end
                        x = [x; st(in)]; %#ok<AGROW>
                        g(j, :) = run_gap(R, F.COLUMNS, scored, switched);
                        v = selected_mer(R, F.COLUMNS, scored, switched);
                        og = [og; v.oracle(is_onset(scored)) - v.cols(is_onset(scored), :)]; %#ok<AGROW>
                    end
                    share(ji) = mean(x > t1);
                    med(ji) = median(x);
                    gap(ji, :) = median(g, 1);
                    if ~isempty(og)
                        onset(ji, :) = mean(og, 1);
                    end
                end
                targets(end + 1) = struct('array', SHORT{a}, 'setting', name, 'snr', snr, 'jnr', d5.jnr_port_db, ...
                    'hw', HW{h}, 'share', share, 'median_stat', med, 'gap', gap, 'onset_gap', onset); %#ok<AGROW>
                onset_txt = '—';
                if startsWith(name, 'p200000')
                    onset_txt = sprintf('%.2f / %.2f / %.2f', onset(3, :));
                end
                fprintf('| %s %s | %d | %s | %.2f / %.2f / %.2f | %.2f / %.2f / %.2f | %.2f / %.2f / %.2f | %.2f / %.2f / %.2f | %.2f / %.2f / %.2f | %s |\n', ...
                        SHORT{a}, name, snr, HW{h}, share, med, gap(:, 1), gap(:, 2), gap(:, 3), onset_txt);
            end
        end
    end
end
summary.targets = targets;

save(fullfile(this_folder, 'results', 'fx_snr_summary.mat'), 'summary', '-v7');
fid = fopen(fullfile(this_folder, 'results', 'fx_snr_summary.json'), 'w');
fprintf(fid, '%s', jsonencode(summary));          % [MATLAB] R2020a: no PrettyPrint
fclose(fid);
end

% ═════════════════════════ HELPERS ════════════════════════════════

function check_complete(F)
% A finished measuring shard, unpaired where nothing is stored.
if F.done ~= size(F.jobs, 1)
    error('analyze_fx_snr:Partial', '%s SNR %d is partial.', F.setting.name, F.snr_port);
end
end

function v = selected_mer(R, COLUMNS, scored, switched)
% Per scored packet: [guard+F3, +F1, max SINR] MER (dB) and the oracle.
pick = @(n) double(R.mer(scored, strcmp(COLUMNS, n)));
g = pick('guard_f3m');
ms = pick('max_sinr_rule');
f1 = g;
f1(switched) = ms(switched);
v = struct('cols', [g, f1, ms], 'oracle', pick('oracle'));
end

function [gap, share] = run_gap(R, COLUMNS, scored, switched)
% One run's gap to the oracle (error powers averaged over the scored packets).
v = selected_mer(R, COLUMNS, scored, switched);
m_db = -10 * log10(mean(10 .^ (-[v.cols, v.oracle] / 10), 1));
gap = m_db(end) - m_db(1:3);
share = mean(switched);
end

function cells = add_w5_cells(cells, F, gaps, sw, array, setting, snr)
% Median over runs per JNR x hardware.
jnr = [F.runs.jnr];
hw = ([F.runs.build] > 0) + 1;
for j = unique(jnr)
    for h = 1:2
        pick = jnr == j & hw == h;
        cells(end + 1) = struct('src', 'w5', 'array', array, 'setting', setting, 'snr', snr, 'jnr', j, ...
            'hw', h, 'gap', median(gaps(pick, :), 1), 'switch_share', mean(sw(pick))); %#ok<AGROW>
    end
end
end

function q = prctile_(x, p)
% Percentile without the Statistics Toolbox (linear interpolation).
x = sort(x(:));
if isempty(x), q = NaN; return, end
r = 1 + (numel(x) - 1) * p / 100;
q = x(floor(r)) + (r - floor(r)) * (x(min(ceil(r), numel(x))) - x(floor(r)));
end
