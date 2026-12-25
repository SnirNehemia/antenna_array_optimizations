function analyze_study1(name)
% ══════════════════════════════════════════════════════════════════
% ANALYZE_STUDY1
% [SYNC] Gap MVDR's extra loss against its timing error: the tables.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   EXTRA LOSS = a run's loss to the oracle minus the same run's with no
%   timing error. A cell is one array, jammer, SNR and JNR (9 runs).

if nargin < 1
    name = 'study1_timing';
end
[runs, design] = sync_load(name);
if strcmp(name, 'study1_fine')
    design.offset_us = design.fine_offset_us;
    design.min_idle_us = 16;
end
cell_id = findgroups_of(runs);
fprintf('%d runs, %d cells\n', numel(runs), max(cell_id));
loss = vertcat(runs.loss_db);                       % (runs x variants); the random offsets differ per run
variants = runs(1).variants;
is_random = runs(1).is_random;
snr = [runs.snr];
fprintf('max SINR, synced: median %.2f dB (SNR 5), %.2f dB (SNR 20)\n', ...
        median([runs(snr == 5).max_sinr_loss_db]), median([runs(snr == 20).max_sinr_loss_db]));
for idle = design.min_idle_us
    for both = [1, 0]
        base = loss(:, variants(:, 1) == idle & variants(:, 2) == both & variants(:, 3) == 0 & ~is_random);
        fprintf('\nmin_idle %d us, %s shifted; loss at 0: median %.3f, worst run %.2f dB\n', idle, ...
                pick(both, 'start and end', 'start only'), median(base), max(base));
        fprintf('%8s %8s %8s %8s %8s | %8s %8s | %6s %6s\n', 'd (us)', 'median', '95 %', 'worst', 'worst cell', ...
                'SNR 5', 'SNR 20', 'susp', 'check');
        for d = design.offset_us
            v = find(variants(:, 1) == idle & variants(:, 2) == both & variants(:, 3) == d & ~is_random);
            show(sprintf('%g', d), loss(:, v) - base, cell_id, snr, runs, v);
        end
        if both && any(is_random)
            v = find(variants(:, 1) == idle & is_random);
            extra = loss(:, v) - base;
            show('random', extra(:), repmat(cell_id(:), numel(v), 1), repmat(snr, 1, numel(v)), runs, v);
        end
    end
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function show(label, extra, cell_id, snr, runs, v)
sorted = sort(extra);
suspicious = vertcat(runs.suspicious);
switched = vertcat(runs.switched);
fprintf('%8s %8.2f %8.2f %8.2f %8.2f   | %8.2f %8.2f | %5.0f%% %5.0f%%\n', label, median(extra), ...
    sorted(ceil(0.95 * numel(sorted))), sorted(end), max(accumarray(cell_id(:), extra, [], @median)), ...
    median(extra(snr == 5)), median(extra(snr == 20)), ...
    100 * mean(reshape(suspicious(:, v), [], 1)), 100 * mean(reshape(switched(:, v), [], 1)));
end

function id = findgroups_of(runs)
[~, ~, id] = unique([[runs.array].', [runs.jammer].', [runs.snr].', [runs.jnr].'], 'rows');
end

function text = pick(condition, a, b)
if condition
    text = a;
else
    text = b;
end
end
