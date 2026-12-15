function summary = analyze_agnostic_pilot(suffix)
% ══════════════════════════════════════════════════════════════════
% ANALYZE_AGNOSTIC_PILOT
% Pools the protocol-agnostic pilot's shards with the loading study's stored
% results and the preamble pilot's, paired case by case, and prints the
% comparison tables.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   summary = ANALYZE_AGNOSTIC_PILOT()
%   summary = ANALYZE_AGNOSTIC_PILOT('_smoke')     % the smoke files
%
%   STEADY (E2 cases). Per array x port SNR x hardware (clean / C2 combined) x
%   port JNR, over pairs x seeds: the median and the 90th percentile of the gap
%   to the one-weight wideband oracle (closed-form MER on the truth), for
%       no nulling, detect & null, max SINR L30          (this pilot's run)
%       max SINR at the D5 rule L = eps N SNR             (E2, interpolated in log L)
%       max SINR at the best L of the cell, in hindsight  (E2; an upper bound
%                                                          no fixed rule reaches)
%       selective null tau = 300                          (E2)
%       preamble mvdr_l1, mmse_l1                         (preamble pilot)
%       gap_l1, gap_ideal_l1, spectral_l1                 (this pilot)
%   plus the share of cases with MER >= 16 dB (24 Mb/s), and the gap
%   detector's and the spectral finder's diagnostics.
%
%   ONSET (E3 runs). Per array x cell x hardware: the mean gap over the first
%   10 jammed packets, both latencies, and the packets until the gap is within
%   3 dB and stays there for the rest of the on segment (same latency), for
%   the built-ins, E3's L_rule and tau_const, preamble mvdr_l1 / mmse_l1, and
%   this pilot's three.
%
%   Writes results/agnostic_pilot.mat and .json.

if nargin < 1
    suffix = '';
end
this_folder    = fileparts(mfilename('fullpath'));
loading_folder = fullfile(fileparts(this_folder), 'loading_window');
preamble_folder = fullfile(fileparts(this_folder), 'preamble_pilot');
PREAMBLE   = {'mvdr_l1', 'mmse_l1'};
addpath(loading_folder);

ARRAYS     = {'irregular_array_4', 'patchs_with_monopoles'};
N_EL       = [8, 6];
EPS2_DB    = [-23.5, -29.6];       % D5: eps^2 at 1x per array (loading_onset_shard)
SNRS       = [5, 20];
CELLS      = {'s20_j20', 's20_j40'};
SELECTIVE  = 'selective_t300';
RATE_DB    = 16;
FIRST      = 10;                   % packets after onset
TOL_DB     = 3;

% ────────────────────────── STEADY ────────────────────────────────
steady = struct('array', {}, 'snr', {}, 'hardware', {}, 'jnr', {}, 'methods', {}, ...
                'median_gap', {}, 'p90_gap', {}, 'rate16', {}, 'oracle_mer', {}, ...
                'gap_diag', {}, 'spectral_diag', {}, 'best_l', {}, 'rule_l', {}, 'n', {});
for a = 1:numel(ARRAYS)
    for snr = SNRS
        pilot_path = fullfile(this_folder, 'results', 'steady', sprintf('%s_snr%d%s.mat', ARRAYS{a}, snr, suffix));
        if ~exist(pilot_path, 'file')
            fprintf('(missing %s)\n', pilot_path);
            continue
        end
        P  = load(pilot_path);
        Q  = load(fullfile(preamble_folder, 'results', 'steady', sprintf('%s_snr%d.mat', ARRAYS{a}, snr)));
        take_q = cellfun(@(n) find(strcmp(Q.names, n)), PREAMBLE);
        E2 = load(fullfile(loading_folder, 'results', 'ofdm', sprintf('%s_snr%d.mat', ARRAYS{a}, snr)));
        rows = 1:P.row;
        if max(max(abs(P.meta(rows, :) - E2.meta(rows, :)))) > 1e-9 || ...
           max(max(abs(P.mer(rows, 1:3) - E2.mer(rows, 1:3)))) > 1e-9
            error('analyze_agnostic_pilot:NotPaired', '%s is not paired with E2.', pilot_path);
        end
        if Q.row < P.row || max(max(abs(Q.meta(rows, :) - P.meta(rows, :)))) > 1e-9
            error('analyze_agnostic_pilot:NotPaired', 'The preamble pilot is not paired with %s.', pilot_path);
        end
        loads = E2.design.loading_factors;
        e2_loading = E2.mer(rows, E2.loading_columns);                    % n x 7
        rule_l = 10 ^ ((EPS2_DB(a) / 2 + 10 * log10(N_EL(a)) + snr) / 10);
        rule_mer = interpolate_log(loads, e2_loading, rule_l);
        selective = E2.mer(rows, strcmp(E2.names, SELECTIVE));
        oracle = P.meta(rows, 13);
        hardware = P.meta(rows, 7) > 0;
        jnr = P.meta(rows, 10);
        for h = [false, true]
            for j = unique(jnr).'
                in = hardware == h & jnr == j;
                % best L of the cell: least median gap
                [~, best] = min(median(oracle(in) - e2_loading(in, :), 1));
                mer = [P.mer(rows(in), 1:3), rule_mer(in), e2_loading(in, best), selective(in), ...
                       Q.mer(rows(in), take_q), P.mer(rows(in), 4:end)];
                gap = oracle(in) - mer;
                entry = struct('array', ARRAYS{a}, 'snr', snr, 'hardware', hw_name(h), 'jnr', j, ...
                    'methods', {[{'no_nulling', 'detect_and_null', 'max_sinr_l30', 'max_sinr_rule', ...
                                  'max_sinr_best_l', SELECTIVE}, strcat('pre_', PREAMBLE), P.names(4:end)]}, ...
                    'median_gap', median(gap, 1), 'p90_gap', prctile_90(gap), ...
                    'rate16', mean(mer >= RATE_DB, 1), 'oracle_mer', median(oracle(in)), ...
                    'gap_diag', mean(P.gap_diag(rows(in), :), 1), ...
                    'spectral_diag', mean(P.spectral_diag(rows(in), :), 1), 'best_l', loads(best), ...
                    'rule_l', rule_l, 'n', nnz(in));
                steady(end + 1) = entry; %#ok<AGROW>
            end
        end
    end
end

if ~isempty(steady)
    fprintf('\nSTEADY: median gap to the oracle, dB (p90 in the worst-case table)\n');
    fprintf('%-6s %-4s %-8s %4s %6s | %s\n', 'array', 'SNR', 'hardware', 'JNR', 'oracle', ...
            strjoin(cellfun(@(s) sprintf('%9s', short(s)), steady(1).methods, 'UniformOutput', false), ''));
    for e = steady
        fprintf('%-6s %4d %-8s %4d %6.1f | %s\n', short(e.array), e.snr, e.hardware, e.jnr, e.oracle_mer, ...
                sprintf('%9.2f', e.median_gap));
    end
    fprintf('\nSTEADY: 90th percentile gap, dB\n');
    for e = steady
        fprintf('%-6s %4d %-8s %4d        | %s\n', short(e.array), e.snr, e.hardware, e.jnr, ...
                sprintf('%9.2f', e.p90_gap));
    end
    fprintf('\nDIAGNOSTICS: gap blocks / packet blocks taken as silent; spectral jammer bins, jammer dB\n');
    for e = steady
        fprintf('%-6s %4d %-8s %4d | %5.2f %5.2f | %4.1f %6.1f\n', short(e.array), e.snr, e.hardware, e.jnr, ...
                e.gap_diag, e.spectral_diag);
    end
end

% ────────────────────────── ONSET ─────────────────────────────────
onset = struct('array', {}, 'cell', {}, 'hardware', {}, 'methods', {}, 'first10_same', {}, ...
               'first10_next', {}, 'settle_median', {}, 'settle_never', {}, 'n', {});
for a = 1:numel(ARRAYS)
    for c = 1:numel(CELLS)
        pilot_path = fullfile(this_folder, 'results', 'onset', sprintf('%s_%s%s.mat', ARRAYS{a}, CELLS{c}, suffix));
        if ~exist(pilot_path, 'file')
            fprintf('(missing %s)\n', pilot_path);
            continue
        end
        P  = load(pilot_path);
        Q  = load(fullfile(preamble_folder, 'results', 'onset', sprintf('%s_%s.mat', ARRAYS{a}, CELLS{c})));
        take_q = cellfun(@(n) find(strcmp(Q.METHODS, n)), PREAMBLE);
        E3 = load(fullfile(loading_folder, 'results', 'onset', sprintf('%s_%s.mat', ARRAYS{a}, CELLS{c})));
        take_e3 = find(ismember(E3.METHODS, {'L_rule', 'tau_const'}));
        methods = [P.METHODS(1:3), E3.METHODS(take_e3), strcat('pre_', PREAMBLE), P.METHODS(4:end - 1)];
        n_m = numel(methods);
        builds = [P.runs.build];
        for h = [false, true]
            pick = find((builds > 0) == h);
            first_same = zeros(numel(pick), n_m);
            first_next = zeros(numel(pick), n_m);
            settle = zeros(numel(pick), n_m);
            for k = 1:numel(pick)
                R  = P.runs(pick(k));
                R3 = E3.runs(R.e3_run);
                RQ = Q.runs(pick(k));
                if RQ.e3_run ~= R.e3_run
                    error('analyze_agnostic_pilot:NotPaired', 'Onset run %d is not paired with the preamble pilot.', pick(k));
                end
                same = double([R.mer_same(:, 1:3), R3.mer_same(:, take_e3), RQ.mer_same(:, take_q), R.mer_same(:, 4:end - 1)]);
                next = double([R.mer_next(:, 1:3), R3.mer_next(:, take_e3), RQ.mer_next(:, take_q), R.mer_next(:, 4:end - 1)]);
                oracle = double(R.mer_same(:, end));
                on = find(R.jammer_on);                  % the first on segment
                segment_end = find(diff(on) > 1, 1, 'first');
                if ~isempty(segment_end)
                    on = on(1:segment_end);
                end
                gap_same = oracle(on) - same(on, :);
                gap_next = oracle(on) - next(on, :);
                first_same(k, :) = mean(gap_same(1:FIRST, :), 1);
                first_next(k, :) = mean(gap_next(1:FIRST, :), 1);
                for m = 1:n_m
                    bad = find(gap_same(:, m) > TOL_DB, 1, 'last');
                    if isempty(bad)
                        settle(k, m) = 0;
                    elseif bad == numel(on)
                        settle(k, m) = Inf;
                    else
                        settle(k, m) = bad;
                    end
                end
            end
            onset(end + 1) = struct('array', ARRAYS{a}, 'cell', CELLS{c}, 'hardware', hw_name(h), ...
                'methods', {methods}, 'first10_same', mean(first_same, 1), ...
                'first10_next', mean(first_next, 1), 'settle_median', median(settle, 1), ...
                'settle_never', mean(isinf(settle), 1), 'n', numel(pick)); %#ok<AGROW>
        end
    end
end

if ~isempty(onset)
    fprintf('\nONSET: mean gap over the first %d jammed packets, dB, same / next latency; packets to settle\n', FIRST);
    fprintf('%-6s %-8s %-8s | %s\n', 'array', 'cell', 'hardware', ...
            strjoin(cellfun(@(s) sprintf('%17s', short(s)), onset(1).methods, 'UniformOutput', false), ''));
    for e = onset
        fprintf('%-6s %-8s %-8s | %s\n', short(e.array), e.cell, e.hardware, ...
                sprintf('%7.1f/%4.1f %4.0f', [e.first10_same; e.first10_next; e.settle_median]));
    end
end

summary = struct('steady', steady, 'onset', onset, 'created', datestr(now, 31)); %#ok<DATST,TNOW1>
if isempty(suffix)
    save(fullfile(this_folder, 'results', 'agnostic_pilot.mat'), 'summary', '-v7');
    fid = fopen(fullfile(this_folder, 'results', 'agnostic_pilot.json'), 'w');
    fprintf(fid, '%s', jsonencode(summary));                     % [MATLAB] R2020a: no PrettyPrint
    fclose(fid);
end
end

% ────────────────────────── HELPERS ───────────────────────────────

function mer = interpolate_log(loads, mer_grid, l)
% MER at loading l per case, linear in log10 L between grid points; clamped
% to the grid's ends (the rule's L can fall below 1 at low SNR).
x = log10(loads);
xl = min(max(log10(l), x(1)), x(end));
mer = zeros(size(mer_grid, 1), 1);
for r = 1:size(mer_grid, 1)
    mer(r) = interp1(x, mer_grid(r, :), xl);
end
end

function p = prctile_90(values)
% 90th percentile per column, base MATLAB (no Statistics Toolbox).
sorted = sort(values, 1);
n = size(sorted, 1);
position = 1 + 0.9 * (n - 1);
low = floor(position);
high = min(low + 1, n);
p = sorted(low, :) + (position - low) * (sorted(high, :) - sorted(low, :));
end

function name = hw_name(is_combined)
if is_combined
    name = 'combined';
else
    name = 'clean';
end
end

function s = short(name)
map = {'irregular_array_4', 'irr4'; 'patchs_with_monopoles', 'patchs'; 'no_nulling', 'none'; ...
       'detect_and_null', 'd&n'; 'max_sinr_l30', 'mS L30'; 'max_sinr_rule', 'mS rule'; ...
       'max_sinr_best_l', 'mS bestL'; 'selective_t300', 'sel300'; 'L_rule', 'mS rule'; ...
       'tau_const', 'sel300'; 'quiescent', 'none'; 'pre_mvdr_l1', 'preMVDR'; 'pre_mmse_l1', 'preMMSE'; ...
       'gap_l1', 'gap'; 'gap_ideal_l1', 'gapIdeal'; 'spectral_l1', 'spectral'};
k = find(strcmp(map(:, 1), name), 1);
if isempty(k)
    s = name;
else
    s = map{k, 2};
end
end
