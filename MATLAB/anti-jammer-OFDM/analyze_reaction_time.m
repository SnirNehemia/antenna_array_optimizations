function study = analyze_reaction_time(allow_partial)
% ══════════════════════════════════════════════════════════════════
% ANALYZE_REACTION_TIME
% [C3] Reduce the block (E3.1) and loop (E3.2, E3.3) shards to the numbers
% the report shows, and write results/reaction_time.json.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   study = ANALYZE_REACTION_TIME()
%   study = ANALYZE_REACTION_TIME(true)   % accept missing / partial shards
%
%   GAP = oracle MER - method MER (dB), per packet, from the shards' closed-
%   form (ideal-channel) MER. Averages over packets are taken in POWER (mean
%   error ratio), as every published MER.
%
%   E3.1 (blocks), per array x cell x K x method: median and 90th-percentile
%   gap, fraction undefined; detection rate, median MUSIC angle error, median
%   |fix-1 tone error|. "Samples to settle" = the smallest K from which the
%   median gap stays within 3 dB of the oracle (and within 1 dB of the
%   method's own K = 1760 value) for every larger K.
%
%   E3.2 (onset runs), per case and method and latency:
%     gap_at[k]   : gap on packet t0 + k, k = 0..9 (t0 = first jammed packet).
%     recover_3db : packets after t0 until the gap is <= 3 dB and stays so for
%                   the rest of the on segment (NaN = never).
%     settle_1db  : the same, to within 1 dB of the method's own final level
%                   (median of the last 20 on packets).
%     after switch-off: detect_hold (packets until MUSIC stops seeing a
%     second source, for good), null_hold (d&n / fix 1 weights back to the
%     quiescent beam, for good), relax_0p5db (packets until the gap to the
%     jammer-free oracle is <= 0.5 dB, for good) and the mean gap while held.
%     pre-onset: false detection and false-null rates on the silent packets.
%   E3.3 (pulsed runs), per case and method and latency: the power-averaged
%   gap over the scored jammed packets (score_on), over the scored silent ones
%   (score_off: the price of a held null), the first-packet-of-pulse gap
%   (long pulses), and the MER itself.
%   Medians and 10/90th percentiles over cases (pairs x seeds).
%
%   Inputs:
%       allow_partial : OPTIONAL logical, default false.
%   Outputs:
%       study : struct written to results/reaction_time.json.

if nargin < 1
    allow_partial = false;
end
this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
in_dir = fullfile(this_folder, 'results', 'reaction_time');
[~, design] = reaction_time_design();
ofdm = wifi_numerology(64, 20);
array_names = {'irregular_array_4', 'patchs_with_monopoles'};
SAMPLE_RATES_HZ = [20e6, 40e6, 80e6];
PACKET_US = ofdm.packet_length / ofdm.sample_rate_hz * 1e6;
N_ONSET_PACKETS = 10;
FINAL_WINDOW = 20;

study = struct();
study.settings = struct('lambda', 0.9, 'loadings', design.loadings, ...
    'packet_samples', ofdm.packet_length, 'packet_us', PACKET_US, ...
    'sample_rates_hz', SAMPLE_RATES_HZ, 'block_lengths', design.block_lengths, ...
    'cells', design.cells, 'duty', design.duty, 'long_on_packets', design.long_on_packets, ...
    'short_pulse_samples', design.short_pulse_samples, 'n_cycles', design.n_cycles, ...
    'seeds', design.seeds, 'pulse_seeds', design.pulse_seeds);
study.settings.cells(5).jnr_port_db = 'off';           % jsonencode cannot write -Inf

% ────────────────────────── E3.1 ──────────────────────────────────

study.blocks = struct([]);
for a = 1:numel(array_names)
    path = fullfile(in_dir, sprintf('blocks_%s.mat', array_names{a}));
    if ~exist(path, 'file')
        if allow_partial, continue; end
        error('analyze_reaction_time:Missing', 'Missing %s', path);
    end
    S = load(path);
    rows = S.rows(1:S.row, :);
    column = @(name) rows(:, strcmp(S.columns, name));
    methods = S.METHODS;
    for c = 1:numel(design.cells)
        in_cell = column('cell') == c;
        entry = struct('array', array_names{a}, 'cell', design.cells(c).name, ...
                       'methods', {methods}, 'k', design.block_lengths, 'n_cases', 0);
        n_k = numel(design.block_lengths);
        entry.gap_median = nan(numel(methods), n_k);
        entry.gap_p90    = nan(numel(methods), n_k);
        entry.undefined  = nan(numel(methods), n_k);
        entry.detected = nan(1, n_k); entry.music_error_deg = nan(1, n_k);
        entry.tone_error_khz = nan(1, n_k); entry.fix1_theta_error_deg = nan(1, n_k);
        oracle_all = column('oracle');
        entry.oracle_mer = median(oracle_all(in_cell));
        for k_index = 1:n_k
            m = in_cell & column('k') == design.block_lengths(k_index);
            entry.n_cases = nnz(m);
            for i = 1:numel(methods)
                mer = column([methods{i} '_mer']);
                gap = column('oracle') - mer;
                gap = gap(m);
                entry.undefined(i, k_index) = mean(isnan(gap));
                gap = gap(~isnan(gap));
                if ~isempty(gap)
                    entry.gap_median(i, k_index) = median(gap);
                    entry.gap_p90(i, k_index) = prctile(gap, 90);
                end
            end
            detected = column('detected');
            entry.detected(k_index) = mean(detected(m), 'omitnan');
            values = column('music_error_deg');         entry.music_error_deg(k_index) = median(values(m), 'omitnan');
            values = abs(column('fix1_tone_error_khz')); entry.tone_error_khz(k_index) = median(values(m), 'omitnan');
            values = column('fix1_theta_error_deg');     entry.fix1_theta_error_deg(k_index) = median(values(m), 'omitnan');
        end
        entry.k_settle_3db = settle_k(entry.gap_median, design.block_lengths, 3, false);
        entry.k_settle_own_1db = settle_k(entry.gap_median, design.block_lengths, 1, true);
        if isempty(study.blocks), study.blocks = entry; else, study.blocks(end + 1) = entry; end
    end
end

% ────────────────────────── E3.2 and E3.3 ─────────────────────────

study.onset = struct([]);
study.pulsed = struct([]);
for a = 1:numel(array_names)
    for c = 1:4
        path = fullfile(in_dir, sprintf('loop_%s_%s.mat', array_names{a}, design.cells(c).name));
        if ~exist(path, 'file')
            if allow_partial, continue; end
            error('analyze_reaction_time:Missing', 'Missing %s', path);
        end
        S = load(path);
        if S.done_pairs < size(S.pairs, 1) && ~allow_partial
            error('analyze_reaction_time:Partial', '%s has %d of %d pairs.', path, S.done_pairs, size(S.pairs, 1));
        end
        methods = S.METHODS(1:end - 1);
        n_m = numel(methods);
        runs = S.runs;

        % ── E3.2 ──
        onset = runs(strcmp({runs.kind}, 'onset'));
        n_c = numel(onset);
        latencies = {'same', 'next'};
        o = struct('array', array_names{a}, 'cell', design.cells(c).name, 'methods', {methods}, ...
                   'n_cases', n_c, 'latencies', {latencies});
        for L = 1:2
            gap_at = nan(n_c, n_m, N_ONSET_PACKETS);
            recover = nan(n_c, n_m); settle = nan(n_c, n_m); relax = nan(n_c, n_m);
            held_gap = nan(n_c, n_m);
            for i = 1:n_c
                mer = double(onset(i).(['mer_' latencies{L}]));
                gap = mer(:, end) - mer(:, 1:n_m);
                on = find(onset(i).jammer_on);
                t0 = on(1); t_end = on(end);
                off_after = (t_end + 1:numel(onset(i).jammer_on)).';
                gap_at(i, :, :) = permute(gap(t0:t0 + N_ONSET_PACKETS - 1, :), [3, 2, 1]);
                for j = 1:n_m
                    g = gap(on, j);
                    recover(i, j) = first_from(g <= 3);
                    final = median(mer(t_end - FINAL_WINDOW + 1:t_end, j));
                    settle(i, j) = first_from(abs(mer(on, j) - final) <= 1);
                    relax(i, j) = first_from(gap(off_after, j) <= 0.5);
                    if relax(i, j) > 0
                        held_gap(i, j) = power_gap(mer(off_after(1:relax(i, j)), end), ...
                                                   mer(off_after(1:relax(i, j)), j));
                    else
                        held_gap(i, j) = 0;
                    end
                end
            end
            o.(latencies{L}) = struct( ...
                'gap_at_median', squeeze(median(gap_at, 1)), ...
                'gap_at_p90', squeeze(prctile(gap_at, 90, 1)), ...
                'recover_3db', summarize(recover), 'settle_1db', summarize(settle), ...
                'relax_0p5db', summarize(relax), 'held_gap_db', summarize(held_gap));
        end
        detect_hold = nan(n_c, 1); null_hold = nan(n_c, 2); pre_detect = nan(n_c, 1); pre_null = nan(n_c, 2);
        hold_predicted = nan(n_c, 1);
        cold_detect = nan(n_c, 1); cold_held = nan(n_c, 1);
        window = 3 * round(1 / (1 - study.settings.lambda));
        for i = 1:n_c
            on = find(onset(i).jammer_on);
            off_after = on(end) + 1:numel(onset(i).jammer_on);
            % Packet 1 has no covariance memory (cold start); its phantom is
            % held for one classifier window. False rates are read after it.
            pre = window + 1:on(1) - 1;
            cold_detect(i) = onset(i).detected(1);
            cold_held(i) = mean(onset(i).null_held(1:window, 1));
            detect_hold(i) = first_from(~onset(i).detected(off_after));
            for j = 1:2
                null_hold(i, j) = first_from(~onset(i).null_held(off_after, j));
                pre_null(i, j) = mean(onset(i).null_held(pre, j));
            end
            pre_detect(i) = mean(onset(i).detected(pre));
            hold_predicted(i) = onset(i).hold_predicted;
        end
        o.detect_hold = summarize(detect_hold);
        o.null_hold_dn = summarize(null_hold(:, 1));
        o.null_hold_fix1 = summarize(null_hold(:, 2));
        o.hold_predicted = summarize(hold_predicted);
        o.pre_false_detect = mean(pre_detect);
        o.pre_false_null = mean(pre_null, 1);
        o.cold_start_detect = mean(cold_detect);
        o.cold_start_held = mean(cold_held);
        o.oracle_mer_on = median(arrayfun(@(r) median(r.mer_same(r.jammer_on, end)), onset));
        if isempty(study.onset), study.onset = o; else, study.onset(end + 1) = o; end

        % ── E3.3 ──
        kinds = {'steady', 1; 'packet_pulse', design.duty(1); 'packet_pulse', design.duty(2); ...
                 'packet_pulse', design.duty(3); 'sample_pulse', design.duty(1); ...
                 'sample_pulse', design.duty(2); 'sample_pulse', design.duty(3)};
        for q = 1:size(kinds, 1)
            pick = runs(strcmp({runs.kind}, kinds{q, 1}) & abs([runs.duty] - kinds{q, 2}) < 1e-12);
            n_c = numel(pick);
            e = struct('array', array_names{a}, 'cell', design.cells(c).name, 'kind', kinds{q, 1}, ...
                       'duty', kinds{q, 2}, 'methods', {methods}, 'n_cases', n_c);
            for L = 1:2
                gap_on = nan(n_c, n_m); gap_off = nan(n_c, n_m); first_gap = nan(n_c, n_m);
                mer_on = nan(n_c, n_m + 1); ltf_on = nan(n_c, n_m);
                for i = 1:n_c
                    mer = double(pick(i).(['mer_' latencies{L}]));
                    on = pick(i).score_on; off = pick(i).score_off;
                    % Silent packets: the jammer-free oracle. For short pulses the
                    % shard's oracle column holds the jammed one on every packet
                    % (jammer_on is true throughout), so use the quiescent beam,
                    % which IS the jammer-free oracle (same direction, MER is
                    % scale-free; its gap reads 0 on every silent onset packet).
                    reference_off = mer(:, end);
                    if strcmp(kinds{q, 1}, 'sample_pulse')
                        reference_off = mer(:, 1);
                    end
                    for j = 1:n_m
                        gap_on(i, j) = power_gap(mer(on, end), mer(on, j));
                        if any(off)
                            gap_off(i, j) = power_gap(reference_off(off), mer(off, j));
                        end
                        mer_on(i, j) = power_mean_db(mer(on, j));
                        if L == 1
                            ltf_on(i, j) = power_mean_db(double(pick(i).ltf_same(on, j)));
                        end
                        if strcmp(kinds{q, 1}, 'packet_pulse')
                            starts = find(on & [true; ~pick(i).jammer_on(1:end - 1)]);
                            first_gap(i, j) = median(mer(starts, end) - mer(starts, j));
                        end
                    end
                    mer_on(i, end) = power_mean_db(mer(on, end));
                end
                e.(latencies{L}) = struct('gap_on', summarize(gap_on), 'gap_off', summarize(gap_off), ...
                    'first_packet_gap', summarize(first_gap), 'mer_on', summarize(mer_on), ...
                    'ltf_on', summarize(ltf_on));
            end
            e.detected_on = mean(arrayfun(@(r) mean(r.detected(r.score_on)), pick));
            e.null_held_off = mean(arrayfun(@(r) mean(r.null_held(r.score_off, 1)), pick(arrayfun(@(r) any(r.score_off), pick))));
            if isempty(e.null_held_off), e.null_held_off = NaN; end
            if isempty(study.pulsed), study.pulsed = e; else, study.pulsed(end + 1) = e; end
        end
    end
end

json_path = fullfile(this_folder, 'results', 'reaction_time.json');
text = jsonencode(study);
file_id = fopen(json_path, 'w', 'n', 'UTF-8');
fprintf(file_id, '%s', text);
fclose(file_id);
save(fullfile(this_folder, 'results', 'reaction_time.mat'), 'study');
fprintf('wrote %s\n', json_path);
end


% ────────────────────────── HELPERS ───────────────────────────────

function k = first_from(ok)
% Packets (0-based) until ok holds for good; NaN if it never does.
ok = ok(:);
last_bad = find(~ok, 1, 'last');
if isempty(last_bad)
    k = 0;
elseif last_bad == numel(ok)
    k = NaN;
else
    k = last_bad;
end
end

function s = summarize(values)
% Median and 10/90th percentiles over cases (rows), per column; NaN = never.
% 'Never' counts as +Inf for the order statistics; JSON then writes null.
never = mean(isnan(values), 1);
values(isnan(values)) = Inf;
s = struct('median', median(values, 1), 'p10', prctile(values, 10, 1), ...
           'p90', prctile(values, 90, 1), 'never', never);
end

function gap_db = power_gap(oracle_mer_db, method_mer_db)
% Gap between power-averaged MERs over a set of packets. Units: dB.
gap_db = power_mean_db(oracle_mer_db) - power_mean_db(method_mer_db);
end

function mer_db = power_mean_db(mer_db_per_packet)
mer_db = -10 * log10(mean(10 .^ (-mer_db_per_packet(:) / 10)));
end

function k = settle_k(gap_median, block_lengths, threshold_db, own)
% Smallest K from which every larger K meets the criterion; NaN if none.
n_m = size(gap_median, 1);
k = nan(1, n_m);
for i = 1:n_m
    g = gap_median(i, :);
    if own
        ok = abs(g - g(end)) <= threshold_db;
    else
        ok = g <= threshold_db;
    end
    ok(isnan(g)) = false;
    index = first_from(ok);
    if isfinite(index)
        k(i) = block_lengths(index + 1);
    end
end
end
