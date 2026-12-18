function summary = analyze_w5(fail_db, smoke)
% ══════════════════════════════════════════════════════════════════
% ANALYZE_W5
% [M8-PRE W5] Tables of the validation grid: gap to the oracle and to the
% no-jammer reference, rate, fallback and guard activity, failures.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   summary = ANALYZE_W5()          % fail threshold 1 dB (approved)
%   summary = ANALYZE_W5(fail_db)
%   summary = ANALYZE_W5(fail_db, true)   % the *_smoke.mat files that exist
%
%   PER RUN, over the scored packets (after the 30-packet settle):
%     MER   = -10 log10(mean error ratio over packets)  (per method, oracle, plain)
%     SINR  = capacity-equivalent over packets: 2^mean(log2(1 + sinr)) - 1
%     rate  = mean of the per-packet rate; and the rate at the median packet MER
%     gap to the oracle = MER_oracle - MER;  gap to no jammer = MER_nojam - MER
%   PER CELL (array x setting x SNR x JNR x hardware): median and p90 over
%   the 24 runs. A cell FAILS for a method if its median gap to the oracle
%   exceeds fail_db.
%   Writes results/w5_summary.{mat,json} (smoke: w5_summary_smoke.*).

if nargin < 1 || isempty(fail_db)
    fail_db = 1;
end
smoke = nargin >= 2 && smoke;
suffix = '';
if smoke
    suffix = '_smoke';
end
this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(fileparts(this_folder), 'agnostic_pilot'));   % gating_design
d5 = w5_design();
ARRAYS = {'irregular_array_4', 'patchs_with_monopoles'};
rows = struct('array', {}, 'setting', {}, 'family', {}, 'snr', {}, 'jnr', {}, 'hardware', {}, ...
              'methods', {}, 'gap_oracle', {}, 'gap_oracle_p90', {}, 'gap_nojam', {}, ...
              'sinr_gap_oracle', {}, 'rate_mean', {}, 'rate_median_mer', {}, 'oracle_mer', {}, ...
              'nojam_mer', {}, 'fallback_share', {}, 'suspicious_share', {}, 'packet_on', {}, ...
              'gap_on', {}, 'fails', {}, 'n', {});
for a = 1:numel(ARRAYS)
    for k = 1:numel(d5.settings)
        setting = d5.settings(k);
        for snr = d5.snr_port_db
            path = fullfile(this_folder, 'results', 'w5', sprintf('%s_%s_s%d%s.mat', ARRAYS{a}, setting.name, snr, suffix));
            if ~exist(path, 'file') && smoke
                continue
            elseif ~exist(path, 'file')
                error('analyze_w5:Missing', 'Shard result %s is missing.', path);
            end
            S = load(path);
            if S.done ~= size(S.jobs, 1)
                error('analyze_w5:Partial', '%s is partial (%d of %d runs).', path, S.done, size(S.jobs, 1));
            end
            names = S.METHODS;                         % 5 methods, oracle, plain
            n_m = numel(names);
            i_oracle = find(strcmp(names, 'oracle'));
            scored = (1:S.n_steps).' > d5.settle_steps;
            for jnr = d5.jnr_port_db
                for h = [false, true]
                    pick = find([S.runs.jnr] == jnr & ([S.runs.build] > 0) == h);
                    g_or = zeros(numel(pick), n_m);
                    g_nj = zeros(numel(pick), n_m);
                    s_or = zeros(numel(pick), n_m);
                    r_mean = zeros(numel(pick), n_m);
                    r_med = zeros(numel(pick), n_m);
                    o_mer = zeros(numel(pick), 1);
                    nj = zeros(numel(pick), 1);
                    fb = zeros(numel(pick), 4);
                    sp = zeros(numel(pick), 4);
                    pk = zeros(numel(pick), 1);
                    gp = zeros(numel(pick), 1);
                    for r = 1:numel(pick)
                        R = S.runs(pick(r));
                        mer = double(R.mer(scored, :));
                        sinr = 10 .^ (double(R.sinr(scored, :)) / 10);
                        m_db = -10 * log10(mean(10 .^ (-mer / 10), 1));
                        c_db = 10 * log10(2 .^ mean(log2(1 + sinr), 1) - 1);
                        g_or(r, :) = m_db(i_oracle) - m_db;
                        g_nj(r, :) = R.nojam_mer - m_db;
                        s_or(r, :) = c_db(i_oracle) - c_db;
                        r_mean(r, :) = mean(m8_score('rate', mer), 1);
                        r_med(r, :) = m8_score('rate', median(mer, 1));
                        o_mer(r) = m_db(i_oracle);
                        nj(r) = R.nojam_mer;
                        L = double(R.log(scored, :, :));
                        fb(r, :) = reshape(mean(L(:, 2, :), 1), 1, []);
                        sp(r, :) = reshape(mean(L(:, 3, :), 1), 1, []);
                        pk(r) = mean(R.packet_on(scored));
                        gp(r) = mean(R.gap_on(scored));
                    end
                    med = median(g_or, 1);
                    rows(end + 1) = struct('array', ARRAYS{a}, 'setting', setting.name, ...
                        'family', setting.family, 'snr', snr, 'jnr', jnr, 'hardware', hw_name(h), ...
                        'methods', {names}, 'gap_oracle', med, 'gap_oracle_p90', p90(g_or), ...
                        'gap_nojam', median(g_nj, 1), 'sinr_gap_oracle', median(s_or, 1), ...
                        'rate_mean', mean(r_mean, 1), 'rate_median_mer', median(r_med, 1), ...
                        'oracle_mer', median(o_mer), 'nojam_mer', median(nj), ...
                        'fallback_share', mean(fb, 1), 'suspicious_share', mean(sp, 1), ...
                        'packet_on', mean(pk), 'gap_on', mean(gp), ...
                        'fails', med(1:5) > fail_db, 'n', numel(pick)); %#ok<AGROW>
                end
            end
        end
    end
end

% ── print: per array, one line per setting x SNR x JNR x hardware ──
names = rows(1).methods;
fprintf('\nW5: median gap to the oracle, dB, over the scored packets (fail > %.1f dB marked *)\n', fail_db);
fprintf('%-6s %-16s %3s %3s %-8s | %s | oracle nojam | fb(edge,guard) susp(guard) | pkt/gap on\n', ...
        'array', 'setting', 'SNR', 'JNR', 'hw', strjoin(cellfun(@(n) sprintf('%9s', n(1:min(9, end))), ...
        names([1:5, 7]), 'UniformOutput', false), ' '));
for r = rows
    marks = repmat(' ', 1, 6);
    marks(r.fails) = '*';
    cells = arrayfun(@(m, c) sprintf('%8.2f%c', m, c), r.gap_oracle([1:5, 7]), marks, 'UniformOutput', false);
    fprintf('%-6s %-16s %3d %3d %-8s | %s | %5.1f %5.1f | %.2f %.2f %.2f | %.2f/%.2f\n', r.array(1:6), ...
            r.setting, r.snr, r.jnr, r.hardware, strjoin(cells, ' '), r.oracle_mer, r.nojam_mer, ...
            r.fallback_share(3), r.fallback_share(4), r.suspicious_share(4), r.packet_on, r.gap_on);
end
fails = cell2mat({rows.fails}.');
fprintf('\nCells failing (median gap > %.1f dB), of %d:\n', fail_db, numel(rows));
for m = 1:5
    fprintf('  %-14s %3d\n', names{m}, sum(fails(:, m)));
end

summary = struct('rows', rows, 'design', d5, 'fail_db', fail_db, 'created', datestr(now, 31)); %#ok<DATST,TNOW1>
save(fullfile(this_folder, 'results', ['w5_summary', suffix, '.mat']), 'summary', '-v7');
fid = fopen(fullfile(this_folder, 'results', ['w5_summary', suffix, '.json']), 'w');
fprintf(fid, '%s', jsonencode(summary));          % [MATLAB] R2020a: no PrettyPrint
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

function p = p90(x)
x = sort(x, 1);
p = x(min(size(x, 1), max(1, ceil(0.9 * size(x, 1)))), :);
end
