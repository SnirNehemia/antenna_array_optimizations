function summary = analyze_chirp(name)
% ══════════════════════════════════════════════════════════════════
% ANALYZE_CHIRP
% [CHIRP] The chirp study's tables: the loss to the oracle per jammer,
% method, power and array, medians over the direction pairs and builds.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          chirp study (chirp_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   summary = ANALYZE_CHIRP(name)
%
%   A cell is jammer x array x SNR x JNR: 24 runs (8 pairs x 3 builds). A
%   cell fails when its median loss to the oracle exceeds 1 dB, the line
%   every earlier study used.
%
%   Inputs:
%       name : results/<name>.mat, from run_chirp_study.
%
%   Outputs:
%       summary : table, one row per cell; also written to results/<name>.csv.

FAIL_DB = 1;

folder = fullfile(fileparts(mfilename('fullpath')), 'results');
data = load(fullfile(folder, [name, '.mat']));
runs = data.runs;
mer = vertcat(runs.mer_db);                              % gap MVDR, max SINR, oracle, plain
if ~all(isfinite(mer(:)))
    error('analyze_chirp:NonFinite', 'A run is not finite.');
end
loss = mer(:, 3) - mer(:, [1, 2, 4]);
rate = vertcat(runs.rate_mbps);
nojam = [runs.nojam_mer_db].' - mer(:, 3);
keys = [[runs.row]; [runs.array]; [runs.snr]; [runs.jnr]].';
[cells, ~, index] = unique(keys, 'rows');
n = size(cells, 1);
medians = zeros(n, 3);
p90 = zeros(n, 3);
extra = zeros(n, 9);
for c = 1:n
    in = index == c;
    medians(c, :) = median(loss(in, :), 1);
    p90(c, :) = percentile90(loss(in, :));
    extra(c, :) = [median(nojam(in)), mean([runs(in).f1_share]), mean([runs(in).jammed_share]), ...
                   mean([runs(in).gap_jammed_share]), sum(in), median(rate(in, :), 1)];
end
array_names = {'irregular_array_4', 'patchs_with_monopoles'};
summary = table({data.rows(cells(:, 1)).name}.', {data.rows(cells(:, 1)).family}.', array_names(cells(:, 2)).', ...
    cells(:, 3), cells(:, 4), extra(:, 5), medians(:, 1), p90(:, 1), medians(:, 2), p90(:, 2), medians(:, 3), ...
    extra(:, 1), extra(:, 2), extra(:, 3), extra(:, 4), extra(:, 6), extra(:, 7), extra(:, 8), extra(:, 9), ...
    'VariableNames', {'jammer', 'family', 'array', 'snr_port_db', 'jnr_port_db', 'runs', 'gap_mvdr_loss_db', ...
    'gap_mvdr_p90_db', 'max_sinr_loss_db', 'max_sinr_p90_db', 'plain_loss_db', 'oracle_below_nojam_db', ...
    'check_switched_share', 'packet_jammed_share', 'gap_jammed_share', 'gap_mvdr_mbps', 'max_sinr_mbps', ...
    'oracle_mbps', 'plain_mbps'});
writetable(summary, fullfile(folder, [name, '.csv']));

fprintf('loss to the oracle in dB: worst cell''s median [median over cells] {cells over %g dB of %d}\n', FAIL_DB, ...
        sum(cells(:, 1) == cells(1, 1)));
fprintf('%-36s %-10s %-22s %-22s %-9s %-7s %-6s\n', 'jammer', 'family', 'gap MVDR', 'max SINR', 'plain', ...
        'on/gap', 'F1');
for row = unique(cells(:, 1)).'
    in = cells(:, 1) == row;
    fprintf('%-36s %-10s %-22s %-22s %-9.1f %.2f/%.2f %.3f\n', data.rows(row).name, data.rows(row).family, ...
        text_of(medians(in, 1), FAIL_DB), text_of(medians(in, 2), FAIL_DB), max(medians(in, 3)), ...
        mean(extra(in, 3)), mean(extra(in, 4)), mean(extra(in, 2)));
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function text = text_of(values, limit)
text = sprintf('%5.2f [%4.2f] {%d}', max(values), median(values), sum(values > limit));
end

function p = percentile90(x)
% [MATLAB] base MATLAB: prctile is in the Statistics Toolbox.
x = sort(x, 1);
p = x(ceil(0.9 * size(x, 1)), :);
end
