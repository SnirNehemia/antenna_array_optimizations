function summary = analyze_w12()
% ══════════════════════════════════════════════════════════════════
% ANALYZE_W12
% [M8-PRE] Tables of W1 (gap_guard) x W2 (fallback): the gating study, the
% link study (continuous / gapped) and the E2 steady replay.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   summary = ANALYZE_W12()
%
%   GAP to the oracle, dB, per run:
%     sparse / pulse / gapped : MER over the scored packets (mean error
%                               ratio), oracle minus method;
%     onset / continuous      : mean over the jammed packets of the per-packet
%                               gap ("on segment"), and over the first 10.
%   Per cell x hardware: median and p90 over the 24 runs. gap_flush and
%   gap_ideal come from the stored 2026-12-14 gating files (paired).
%   FALLBACK: share of packets on which a _fb variant fell back (scored
%   packets; onset: count per run, and where). CONTRAST: per run, the lowest
%   contrast after the settle (gapped links) and the highest over the run
%   (continuous link): the threshold's margin.
%   STEADY: per array x SNR x hardware x JNR, median gap over the cases,
%   against the pilot's gap_l1 (SNR 5 / 20).
%   Writes results/w12_summary.{mat,json}.

this_folder = fileparts(mfilename('fullpath'));
pilot_folder = fullfile(fileparts(this_folder), 'agnostic_pilot');
addpath(this_folder); addpath(pilot_folder);
in_dir = fullfile(this_folder, 'results', 'w12');
d = w12_design();
ARRAYS = {'irregular_array_4', 'patchs_with_monopoles'};
FIRST = 10;
STORED = {'gap_flush', 'gap_ideal'};

rows = struct('study', {}, 'array', {}, 'cell', {}, 'hardware', {}, 'methods', {}, ...
              'median_gap', {}, 'p90_gap', {}, 'first10', {}, 'fallback_share', {}, ...
              'fallback_on', {}, 'fallback_off', {}, 'suspicious_share', {}, ...
              'contrast_low', {}, 'contrast_high', {}, 'n', {});
for s = 1:numel(d.studies)
    study = d.studies{s};
    cells = d.cells.(study);
    for a = 1:numel(ARRAYS)
        for c = 1:numel(cells)
            path = fullfile(in_dir, sprintf('%s_%s_%s.mat', ARRAYS{a}, study, cells(c).name));
            if ~exist(path, 'file')
                error('analyze_w12:Missing', 'Shard result %s is missing.', path);
            end
            S = load(path);
            if S.done_pairs ~= size(S.pairs, 1)
                error('analyze_w12:Partial', '%s is partial.', path);
            end
            stored = [];
            if ismember(study, {'sparse', 'pulse', 'onset'})
                stored = load(fullfile(pilot_folder, 'results', 'gating', ...
                              sprintf('%s_%s_%s.mat', ARRAYS{a}, study, cells(c).name)));
            end
            methods = S.METHODS(1:end - 1);
            if ~isempty(stored)
                methods = [methods, STORED]; %#ok<AGROW>
            end
            logged = find(~strcmp(d.methods, 'max_sinr_rule'));
            builds = [S.runs.build];
            for h = [false, true]
                pick = find((builds > 0) == h);
                n_m = numel(methods);
                gap = zeros(numel(pick), n_m);
                first = zeros(numel(pick), n_m);
                fb_share = zeros(numel(pick), numel(logged));
                fb_on = zeros(numel(pick), numel(logged));
                fb_off = zeros(numel(pick), numel(logged));
                susp = zeros(numel(pick), numel(logged));
                c_low = nan(numel(pick), numel(logged));
                c_high = nan(numel(pick), numel(logged));
                for k = 1:numel(pick)
                    R = S.runs(pick(k));
                    mer = double(R.mer);
                    if ~isempty(stored)
                        ref = stored.runs(pick(k));
                        cols = cellfun(@(n) find(strcmp(stored.METHODS, n)), STORED);
                        mer = [mer(:, 1:end - 1), double(ref.mer(:, cols)), mer(:, end)];
                    end
                    sc = R.score;
                    if ismember(study, {'onset', 'continuous'})
                        on = find(R.jammer_on);
                        g = mer(on, end) - mer(on, 1:end - 1);
                        gap(k, :) = mean(g, 1);
                        first(k, :) = mean(g(1:FIRST, :), 1);
                    else
                        e = mean(10 .^ (-mer(sc, :) / 10), 1);
                        m_db = -10 * log10(e);
                        gap(k, :) = m_db(end) - m_db(1:end - 1);
                    end
                    L = double(R.log);
                    after = (1:size(L, 1)).' > d.pre_steps;
                    fb_share(k, :) = mean(L(sc, 2, :), 1);
                    fb_on(k, :) = sum(L(R.jammer_on, 2, :), 1);
                    fb_off(k, :) = sum(L(~R.jammer_on, 2, :), 1);
                    susp(k, :) = mean(L(sc, 3, :), 1);
                    c_low(k, :) = min(L(after, 1, :), [], 1);
                    c_high(k, :) = max(L(:, 1, :), [], 1);
                end
                rows(end + 1) = struct('study', study, 'array', ARRAYS{a}, 'cell', cells(c).name, ...
                    'hardware', hw_name(h), 'methods', {methods}, 'median_gap', median(gap, 1), ...
                    'p90_gap', p90(gap), 'first10', median(first, 1), ...
                    'fallback_share', mean(fb_share, 1), 'fallback_on', mean(fb_on, 1), ...
                    'fallback_off', mean(fb_off, 1), 'suspicious_share', mean(susp, 1), ...
                    'contrast_low', min(c_low, [], 1), 'contrast_high', max(c_high, [], 1), ...
                    'n', numel(pick)); %#ok<AGROW>
            end
        end
    end
end

% ── print the gating / link tables ──
log_names = d.methods(~strcmp(d.methods, 'max_sinr_rule'));
for s = 1:numel(d.studies)
    study = d.studies{s};
    R = rows(strcmp({rows.study}, study));
    if ismember(study, {'onset', 'continuous'})
        fprintf('\n%s: median over runs of the mean gap on the jammed packets, dB (first 10)\n', upper(study));
        val = @(r) sprintf('%5.2f(%4.1f)', [r.median_gap; r.first10]);
    else
        fprintf('\n%s: median gap to the oracle over the scored packets, dB (p90)\n', upper(study));
        val = @(r) sprintf('%5.2f(%4.1f)', [r.median_gap; r.p90_gap]);
    end
    fprintf('%-6s %-12s %-8s | %s\n', 'array', 'cell', 'hardware', strjoin(R(1).methods, ' | '));
    for r = R
        fprintf('%-6s %-12s %-8s | %s | fb share %s on/off %s susp %s | C low %s high %s\n', ...
            r.array(1:6), r.cell, r.hardware, val(r), sprintf('%.2f ', r.fallback_share(3:4)), ...
            sprintf('%.1f/%.1f ', [r.fallback_on(3:4); r.fallback_off(3:4)]), ...
            sprintf('%.2f ', r.suspicious_share([2, 4])), sprintf('%5.1f ', r.contrast_low(3:4)), ...
            sprintf('%5.1f ', r.contrast_high(3:4)));
    end
end

steady = analyze_steady(this_folder, pilot_folder, ARRAYS);

% ── the threshold's margin ──
% Continuous link: the highest contrast over the run. Gapped link with the jammer
% nulled: the lowest after the settle in the gapped and pulse studies and in the
% steady replay. The sparse and onset studies are reported apart: their low
% contrasts are packets on which the previous weights did not null the jammer (the
% sparse cycle, the onset packet), which no threshold separates from a continuous link.
cont = rows(strcmp({rows.study}, 'continuous'));
gapped = rows(ismember({rows.study}, {'gapped', 'pulse'}));
unnulled = rows(ismember({rows.study}, {'sparse', 'onset'}));
high_cont = max(cell2mat({cont.contrast_high}.'), [], 1);
low_gapped = min([cell2mat({gapped.contrast_low}.'); cell2mat({steady.contrast_min}.')], [], 1);
low_unnulled = min(cell2mat({unnulled.contrast_low}.'), [], 1);
fprintf(['\nCONTRAST (fallback variants %s): continuous max %s dB; gapped, jammer nulled (gapped, ' ...
         'pulse, steady; after settle) min %s dB; sparse / onset min %s dB\n'], strjoin(log_names(3:4), ', '), ...
        sprintf('%.2f ', high_cont(3:4)), sprintf('%.2f ', low_gapped(3:4)), sprintf('%.2f ', low_unnulled(3:4)));
threshold = struct('continuous_max_db', high_cont(3:4), 'gapped_min_db', low_gapped(3:4), ...
                   'unnulled_min_db', low_unnulled(3:4), ...
                   'midpoint_db', (max(high_cont(3:4)) + min(low_gapped(3:4))) / 2);
fprintf('midpoint %.2f dB (used: %.2f dB)\n', threshold.midpoint_db, d.contrast_db);

summary = struct('rows', rows, 'steady', steady, 'threshold', threshold, 'design', d, ...
                 'created', datestr(now, 31)); %#ok<DATST,TNOW1>
save(fullfile(this_folder, 'results', 'w12_summary.mat'), 'summary', '-v7');
fid = fopen(fullfile(this_folder, 'results', 'w12_summary.json'), 'w');
fprintf(fid, '%s', jsonencode(summary));          % [MATLAB] R2020a: no PrettyPrint
fclose(fid);
end

% ────────────────────────── HELPERS ───────────────────────────────

function entries = analyze_steady(this_folder, pilot_folder, arrays)
% E2 replay: median gap per array x SNR x hardware x JNR, with the pilot's gap_l1.
entries = struct('array', {}, 'snr', {}, 'hardware', {}, 'jnr', {}, 'methods', {}, ...
                 'median_gap', {}, 'p90_gap', {}, 'fallback_rate', {}, 'suspicious_rate', {}, ...
                 'contrast_min', {}, 'pilot_gap', {});
fprintf('\nSTEADY (E2 replay): median gap to the oracle, dB\n');
for a = 1:numel(arrays)
    for snr = [0, 5, 20]
        path = fullfile(this_folder, 'results', 'w12_steady', sprintf('%s_snr%d.mat', arrays{a}, snr));
        if ~exist(path, 'file')
            error('analyze_w12:Missing', 'Steady result %s is missing.', path);
        end
        S = load(path);
        pilot = [];
        pilot_path = fullfile(pilot_folder, 'results', 'steady', sprintf('%s_snr%d.mat', arrays{a}, snr));
        if exist(pilot_path, 'file')
            pilot = load(pilot_path, 'mer', 'names', 'meta', 'row');
            if max(max(abs(pilot.meta(1:S.row, :) - S.meta(1:S.row, :)))) > 1e-9
                error('analyze_w12:NotPaired', 'The pilot steady file is not paired with %s.', path);
            end
        end
        rows = 1:S.row;
        oracle = S.meta(rows, 13);
        hardware = S.meta(rows, 7) > 0;
        jnr = S.meta(rows, 10);
        for h = [false, true]
            for j = unique(jnr).'
                in = hardware == h & jnr == j;
                gap = oracle(in) - S.mer(rows(in), :);
                pilot_gap = NaN;
                if ~isempty(pilot)
                    pilot_gap = median(oracle(in) - pilot.mer(rows(in), strcmp(pilot.names, 'gap_l1')));
                end
                e = struct('array', arrays{a}, 'snr', snr, 'hardware', hw_name(h), 'jnr', j, ...
                    'methods', {S.names}, 'median_gap', median(gap, 1), 'p90_gap', p90(gap), ...
                    'fallback_rate', mean(S.fallback_rate(rows(in), :), 1), ...
                    'suspicious_rate', mean(S.suspicious_rate(rows(in), :), 1), ...
                    'contrast_min', min(S.contrast_min(rows(in), :), [], 1), 'pilot_gap', pilot_gap);
                entries(end + 1) = e; %#ok<AGROW>
                fprintf('%-6s SNR %2d %-8s J%3d | %s | pilot gap %5.2f | fb %s | C min %s\n', ...
                        arrays{a}(1:6), snr, e.hardware, j, sprintf('%6.2f', e.median_gap(4:end)), pilot_gap, ...
                        sprintf('%.3f ', e.fallback_rate(3:4)), sprintf('%5.1f ', e.contrast_min(3:4)));
            end
        end
    end
end
names = entries(1).methods;
for m = 4:numel(names)
    g = arrayfun(@(e) e.median_gap(m), entries);
    snr = [entries.snr];
    fprintf('%-14s: cells <= 0.30 dB: SNR 5/20 %d of %d, SNR 0 %d of %d; worst %.2f dB\n', names{m}, ...
            sum(g(snr > 0) <= 0.30), sum(snr > 0), sum(g(snr == 0) <= 0.30), sum(snr == 0), max(g));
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
% 90th percentile per column, base MATLAB (as analyze_gating).
x = sort(x, 1);
p = x(min(size(x, 1), max(1, ceil(0.9 * size(x, 1)))), :);
end
