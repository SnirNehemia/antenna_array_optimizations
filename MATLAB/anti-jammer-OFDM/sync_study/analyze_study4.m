function analyze_study4()
% ══════════════════════════════════════════════════════════════════
% ANALYZE_STUDY4
% [SYNC] The start-up sequence against the pass marks, for both settings,
% at the start and after the interruption.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════

[runs, design] = sync_load('study4_sequence');
cells = [[runs.array].', [runs.jammer].', [runs.snr].', [runs.jnr].'];
[cell_list, ~, cell_id] = unique(cells, 'rows');
parts = {'start', 'return'};
all_results = vertcat(runs.result);                              % (runs x settings)
for s = 1:numel(design.settings)
    results = all_results(:, s);
    fprintf('\n== %s ==\n', design.settings(s).name);
    for part = 1:2
        locked = pick(results, 'locked', part) == 1;
        time = pick(results, 'lock_packets', part);
        time(~locked) = inf;
        extra = pick(results, 'loss_db', part) - pick(results, 'synced_loss_db', part);
        whole = pick(results, 'whole_loss_db', part) - pick(results, 'whole_synced_loss_db', part);
        begun = pick(results, 'any_track_packets', part);
        in_time = time <= design.pass.lock_packets;
        fprintf('%-6s locked %.1f %% of %d runs (in time %.1f %%); packets to lock: median %.1f, 95 %% %.1f, max of the locked %.1f; first gap buffer median %.1f\n', ...
            parts{part}, 100 * mean(locked), numel(locked), 100 * mean(in_time), median(time), quantile_of(time, 0.95), ...
            max(time(locked)), median(begun));
        fprintf('       loss after lock minus synced (dB): median %.2f, 95 %% %.2f, worst %.2f; within %.1f dB in %.1f %% of locked runs; wrong buffers after lock %.2f %%\n', ...
            median(extra(locked)), quantile_of(extra(locked), 0.95), max(extra(locked)), design.pass.loss_db, ...
            100 * mean(extra(locked) <= design.pass.loss_db), 100 * mean(pick(results(locked), 'wrong_after_lock', part)));
        fprintf('       every run from packet %d on, locked or not, minus synced: median %.2f, 95 %% %.2f, worst %.2f; loss before lock median %.2f\n', ...
            design.pass.lock_packets + 1, median(whole), quantile_of(whole, 0.95), max(whole), ...
            median(pick(results, 'search_loss_db', part), 'omitnan'));
        by_cell = accumarray(cell_id(locked), extra(locked), [size(cell_list, 1), 1], @median, nan);
        lock_cell = accumarray(cell_id, double(in_time), [], @mean);
        [worst, w] = max(by_cell);
        fprintf('       cells (of %d): median loss over %.1f dB in %d (worst %.2f: array %d %s SNR %d JNR %d); lock in time under 95 %% in %d\n', ...
            size(cell_list, 1), design.pass.loss_db, nnz(by_cell > design.pass.loss_db), worst, cell_list(w, 1), ...
            design.jammers{cell_list(w, 2)}, cell_list(w, 3), cell_list(w, 4), nnz(lock_cell < design.pass.lock_share));
        for snr = design.snr_port_db
            for j = 1:numel(design.jammers)
                rows = cells(:, 3) == snr & cells(:, 2) == j;
                fprintf('         SNR %2d %-8s in time %5.1f %%, median %4.1f packets | extra loss median %5.2f, 95 %% %5.2f, worst %5.2f\n', ...
                    snr, design.jammers{j}, 100 * mean(in_time(rows)), median(time(rows)), median(extra(rows & locked)), ...
                    quantile_of(extra(rows & locked), 0.95), max(extra(rows & locked)));
            end
        end
    end
    errors = [results.end_error];
    fprintf('ends used after lock: %d, |error| <= 0.1 us %.1f %%, <= 4 us %.2f %%; fallbacks not due to the interruption: %d in %d runs\n', ...
        numel(errors), 100 * mean(abs(errors) <= 2), 100 * mean(abs(errors) <= 80), sum([results.fallbacks]), nnz([results.fallbacks]));
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function values = pick(results, field, part)
values = vertcat(results.(field));
values = values(:, part);
end

function q = quantile_of(x, share)
x = sort(x(:));
q = x(ceil(share * numel(x)));
end
