function analyze_study3()
% ══════════════════════════════════════════════════════════════════
% ANALYZE_STUDY3
% [SYNC] Missed packet ends, false ones and the timing error, by case.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════

[runs, design] = sync_load('study3_detection');
fprintf('%d runs\n%-22s %7s %8s %12s | error of the found ends (us): %6s %6s %6s %6s | %s\n', numel(runs), ...
        'case', 'ends', 'missed', 'false / 100', 'median', '|95 %|', '|99 %|', '|max|', 'within 0.1 us, -4..+4 us');
show('all', runs);
for snr = design.snr_port_db
    show(sprintf('SNR %d', snr), runs([runs.snr] == snr));
end
for jnr = design.jnr_port_db
    show(sprintf('JNR %d', jnr), runs([runs.jnr] == jnr));
end
for j = 1:numel(design.jammers)
    show(design.jammers{j}, runs([runs.jammer] == j));
end
for a = unique([runs.array])
    show(sprintf('array %d', a), runs([runs.array] == a));
end
% runs with trouble
for r = runs
    missed = nnz(~r.truth(:, 2));
    false_ends = nnz(~r.found(:, 2));
    if missed + false_ends > 0
        fprintf('  array %d %-7s SNR %2d JNR %2d pair %d build %d: missed %d, false %d of %d\n', r.array, ...
                design.jammers{r.jammer}, r.snr, r.jnr, r.pair, r.build, missed, false_ends, size(r.truth, 1));
    end
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function show(name, runs)
US = 20;
truth = vertcat(runs.truth);
found = vertcat(runs.found);
matched = found(:, 2) == 1;
error_us = found(matched, 3) / US;
size_us = sort(abs(error_us));
at = @(share) size_us(ceil(share * numel(size_us)));
fprintf('%-22s %7d %7.3f%% %12.3f | %37.2f %6.2f %6.2f %6.2f | %.1f %%, %.2f %%\n', name, size(truth, 1), ...
    100 * mean(~truth(:, 2)), 100 * nnz(~matched) / size(truth, 1), median(error_us), at(0.95), at(0.99), ...
    size_us(end), 100 * mean(abs(error_us) <= 0.1 + 1e-9), 100 * mean(abs(error_us) <= 4));
end
