function plot_timing(file)
% ══════════════════════════════════════════════════════════════════
% PLOT_TIMING
% [SYNC] The figure of the Gap MVDR page: extra loss against the timing
% error, for the shipped minimum idle time and for half of it.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   PLOT_TIMING(file)
%
%   The whole cut shifted (start and end). Solid: the median run; dashed: the
%   worst of the 24 cells' medians (array, jammer and JNR) at that SNR. Straight
%   lines join the tested errors: nothing was run between 8 and 16 us.

[coarse, design] = sync_load('study1_timing');
fine = sync_load('study1_fine');
colours = [0.00, 0.45, 0.70; 0.84, 0.37, 0.00];              % as make_figures
ok_us = {[-0.1, 0.1], [0, 8]};
fig = figure('Visible', 'off', 'Color', 'w', 'Position', [100, 100, 900, 420]);
for i = 1:2
    idle = design.min_idle_us(i);
    ax = axes(fig, 'Position', [0.07 + 0.48 * (i - 1), 0.30, 0.42, 0.62]); %#ok<LAXES>
    hold(ax, 'on');
    patch(ax, ok_us{i}([1, 2, 2, 1]), [0, 0, 12, 12], [0.86, 0.93, 0.86], 'EdgeColor', 'none', ...
          'DisplayName', 'at most 0.5 dB in every case');
    for s = 1:2
        snr = design.snr_port_db(s);
        [d, middle, worst] = curve(coarse, idle, snr);
        if idle == 16
            [d2, middle2, worst2] = curve(fine, idle, snr);
            [d, order] = unique([d, d2]);
            middle = [middle, middle2];
            worst = [worst, worst2];
            middle = middle(order);
            worst = worst(order);
        end
        plot(ax, d, middle, '-o', 'Color', colours(s, :), 'LineWidth', 1.6, 'MarkerSize', 4, ...
             'MarkerFaceColor', colours(s, :), 'DisplayName', sprintf('SNR %d dB, median run', snr));
        plot(ax, d, worst, '--', 'Color', colours(s, :), 'LineWidth', 1.2, ...
             'DisplayName', sprintf('SNR %d dB, worst case', snr));
    end
    grid(ax, 'on');
    box(ax, 'on');
    xlim(ax, [-16, 16]);
    ylim(ax, [0, 12]);
    set(ax, 'XTick', -16:4:16, 'Layer', 'top');
    xlabel(ax, 'buffer start after the true packet end (us)');
    ylabel(ax, 'extra loss (dB)');
    if i == 1
        title(ax, 'Told 16 us of a 16 us gap (shipped)', 'FontWeight', 'normal');
        text(ax, 0.6, 11.4, '\pm0.1 us', 'FontSize', 9);
    else
        title(ax, 'Told 8 us of a 16 us gap', 'FontWeight', 'normal');
        text(ax, 1.6, 11.4, '0 to 8 us late', 'FontSize', 9);
        key = legend(ax, 'NumColumns', 3);
        key.Units = 'normalized';
        key.Position(1:2) = [0.5 - key.Position(3) / 2, 0.01];
    end
end
exportgraphics(fig, file, 'Resolution', 130);                % [MATLAB] exportgraphics: R2020a+
close(fig);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function [d, middle, worst] = curve(runs, idle, snr)
% The extra loss at each fixed offset, start and end shifted.
runs = runs([runs.snr] == snr);
v = runs(1).variants;
keep = v(:, 1) == idle & v(:, 2) == 1 & ~runs(1).is_random;
loss = vertcat(runs.loss_db);
extra = loss(:, keep) - loss(:, keep & v(:, 3) == 0);
d = v(keep, 3).';
[~, ~, cell_id] = unique([[runs.array].', [runs.jammer].', [runs.jnr].'], 'rows');
middle = median(extra, 1);
worst = zeros(size(middle));
for k = 1:numel(d)
    worst(k) = max(accumarray(cell_id, extra(:, k), [], @median));
end
end
