function analyze_study2()
% ══════════════════════════════════════════════════════════════════
% ANALYZE_STUDY2
% [SYNC] Max SINR on fixed-length chunks: loss to the oracle, and chunks
% to settle.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════

[runs, design] = sync_load('study2_max_sinr');
loss = vertcat(runs.loss_db);
first = vertcat(runs.first_loss_db);
chunks = vertcat(runs.settle_chunks);
synced = [runs.synced_loss_db].';
fprintf('%d runs. Loss to the oracle (dB), median / 95 %% / worst run\n', numel(runs));
for snr = design.snr_port_db
    for j = 0:numel(design.jammers)
        rows = [runs.snr].' == snr & (j == 0 | [runs.jammer].' == j);
        name = 'all';
        if j > 0
            name = design.jammers{j};
        end
        fprintf('SNR %2d %-8s synced %5.2f / %5.2f / %5.2f', snr, name, summary(synced(rows)));
        for i = 1:numel(design.chunk_us)
            fprintf(' | %3d us %5.2f / %5.2f / %5.2f', design.chunk_us(i), summary(loss(rows, i)));
        end
        fprintf('\n');
    end
end
for i = 1:numel(design.chunk_us)
    c = chunks(:, i);
    settled = ~isnan(c);
    fprintf('%3d us: minus synced, median %+.2f, worst run %+.2f dB; first chunk minus settled: median %+.2f, 95 %% %+.2f dB; settled in %.1f %% of runs, chunks median %d, 95 %% %d, max %d\n', ...
        design.chunk_us(i), median(loss(:, i) - synced), max(loss(:, i) - synced), ...
        median(first(:, i) - loss(:, i)), quantile_of(first(:, i) - loss(:, i), 0.95), ...
        100 * mean(settled), median(c(settled)), quantile_of(c(settled), 0.95), max(c));
    for j = 1:numel(design.jammers)
        rows = settled & [runs.jammer].' == j;
        fprintf('     %-8s settled %.1f %%, chunks median %d, 95 %% %d\n', design.jammers{j}, ...
            100 * mean(settled([runs.jammer].' == j)), median(c(rows)), quantile_of(c(rows), 0.95));
    end
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function values = summary(x)
values = [median(x), quantile_of(x, 0.95), max(x)];
end

function q = quantile_of(x, share)
x = sort(x(:));
q = x(ceil(share * numel(x)));
end
