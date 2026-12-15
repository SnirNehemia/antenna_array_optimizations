function summary = analyze_gating()
% ══════════════════════════════════════════════════════════════════
% ANALYZE_GATING
% Tables of the gap-detector stress study (gating_shard). [2026-12-13]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   summary = ANALYZE_GATING()
%
%   SPARSE / PULSE. Per array x cell x hardware (clean / combined): per run,
%   MER over the scored packets (mean error ratio), then the gap to the oracle;
%   median and p90 over the 24 runs. Plus each gap detector's mean share of
%   gap blocks and of packet blocks taken as silent.
%
%   ONSET. Per array x cell x hardware: the mean gap over the first 10 jammed
%   packets, and the packets until the gap is within 3 dB and stays there for
%   the rest of the on segment (as analyze_agnostic_pilot); Inf = never.
%
%   Writes results/gating_summary.mat and .json.

this_folder = fileparts(mfilename('fullpath'));
in_dir = fullfile(this_folder, 'results', 'gating');
gd = gating_design();
ARRAYS = {'irregular_array_4', 'patchs_with_monopoles'};
FIRST  = 10;
TOL_DB = 3;

rows = struct('study', {}, 'array', {}, 'cell', {}, 'hardware', {}, 'methods', {}, ...
              'median_gap', {}, 'p90_gap', {}, 'first10', {}, 'settle_median', {}, ...
              'settle_never', {}, 'silent_gap', {}, 'silent_packet', {}, 'n', {});
for s = 1:numel(gd.studies)
    study = gd.studies{s};
    cells = gd.cells.(study);
    for a = 1:numel(ARRAYS)
        for c = 1:numel(cells)
            path = fullfile(in_dir, sprintf('%s_%s_%s.mat', ARRAYS{a}, study, cells(c).name));
            if ~exist(path, 'file')
                error('analyze_gating:Missing', 'Shard result %s is missing.', path);
            end
            S = load(path);
            if S.done_pairs ~= size(S.pairs, 1)
                error('analyze_gating:Partial', '%s is partial (%d of %d pairs).', path, ...
                      S.done_pairs, size(S.pairs, 1));
            end
            methods = S.METHODS(1:end - 1);
            n_m = numel(methods);
            builds = [S.runs.build];
            for h = [false, true]
                pick = find((builds > 0) == h);
                gap = zeros(numel(pick), n_m);
                first = zeros(numel(pick), n_m);
                settle = zeros(numel(pick), n_m);
                silent = zeros(numel(pick), size(S.runs(1).diag, 2), 2);
                for k = 1:numel(pick)
                    R = S.runs(pick(k));
                    mer = double(R.mer);
                    sc = R.score;
                    silent(k, :, :) = mean(double(R.diag(sc, :, :)), 1);
                    if strcmp(study, 'onset')
                        on = find(R.jammer_on);
                        g = mer(on, end) - mer(on, 1:end - 1);
                        first(k, :) = mean(g(1:FIRST, :), 1);
                        gap(k, :) = mean(g, 1);
                        for m = 1:n_m
                            bad = find(g(:, m) > TOL_DB, 1, 'last');
                            if isempty(bad)
                                settle(k, m) = 0;
                            elseif bad == numel(on)
                                settle(k, m) = Inf;
                            else
                                settle(k, m) = bad;
                            end
                        end
                    else
                        e = mean(10 .^ (-mer(sc, :) / 10), 1);
                        m_db = -10 * log10(e);
                        gap(k, :) = m_db(end) - m_db(1:end - 1);
                    end
                end
                rows(end + 1) = struct('study', study, 'array', ARRAYS{a}, 'cell', cells(c).name, ...
                    'hardware', hw_name(h), 'methods', {methods}, ...
                    'median_gap', median(gap, 1), 'p90_gap', prctile90(gap), ...
                    'first10', mean(first, 1), 'settle_median', median(settle, 1), ...
                    'settle_never', mean(isinf(settle), 1), ...
                    'silent_gap', mean(silent(:, :, 1), 1), 'silent_packet', mean(silent(:, :, 2), 1), ...
                    'n', numel(pick)); %#ok<AGROW>
            end
        end
    end
end

% ── print ──
for s = 1:numel(gd.studies)
    study = gd.studies{s};
    R = rows(strcmp({rows.study}, study));
    if strcmp(study, 'onset')
        fprintf('\nONSET: mean gap over the first %d jammed packets, dB / packets to settle (Inf never)\n', FIRST);
        val = @(r) sprintf('%6.1f/%4.0f', [r.first10; r.settle_median]);
    else
        fprintf('\n%s: median gap to the oracle over the scored packets, dB (p90)\n', upper(study));
        val = @(r) sprintf('%6.2f(%5.1f)', [r.median_gap; r.p90_gap]);
    end
    fprintf('%-6s %-14s %-8s | %s\n', 'array', 'cell', 'hardware', strjoin(R(1).methods, ' | '));
    for r = R
        fprintf('%-6s %-14s %-8s | %s   silent gap/pkt: %s\n', short(r.array), r.cell, r.hardware, val(r), ...
                sprintf('%4.2f/%4.2f ', [r.silent_gap; r.silent_packet]));
    end
end

summary = struct('rows', rows, 'design', gd, 'created', datestr(now, 31)); %#ok<DATST,TNOW1>
save(fullfile(this_folder, 'results', 'gating_summary.mat'), 'summary', '-v7');
json = jsonencode(summary);          % [MATLAB] R2020a: no PrettyPrint; Inf -> null
fid = fopen(fullfile(this_folder, 'results', 'gating_summary.json'), 'w');
fprintf(fid, '%s', json);
fclose(fid);
end

% ────────────────────────── HELPERS ───────────────────────────────

function name = hw_name(combined)
if combined
    name = 'combined';
else
    name = 'clean';
end
end

function s = short(name)
s = name(1:min(6, end));
end

function p = prctile90(x)
% 90th percentile per column, base MATLAB (no Statistics Toolbox).
x = sort(x, 1);
n = size(x, 1);
idx = min(n, max(1, ceil(0.9 * n)));
p = x(idx, :);
end
