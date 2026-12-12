function plot_room_narrowband(results_folder)
% ══════════════════════════════════════════════════════════════════
% PLOT_ROOM_NARROWBAND
% Figures for the stage-1 results: output-SNR distributions and the
% sample-count sweep.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   PLOT_ROOM_NARROWBAND(results_folder) reads narrowband_raw.mat written by
%   run_room_narrowband and saves, in the same folder:
%
%     cdf_snr_ref_<x>dB.png -- for each reference SNR in PLOT_SNR_REF_DB, the
%         distribution of output SNR per receiver, one panel per array and
%         orientation, LOS above NLOS. Plotted as P(SNR < x) on a log scale so
%         the fade tail -- what a link actually fails on -- is readable.
%     snapshot_sweep.png    -- the eigen-beam's loss to the true-channel
%         ceiling against the number of samples, at the lowest reference SNR.
%
%   Plotting only; nothing is computed that the summary tables do not hold.
%
%   Inputs:
%       results_folder : folder written by run_room_narrowband.

% ────────────────────────── STYLE ─────────────────────────────────

% Reference SNRs to draw. Units: dB.
PLOT_SNR_REF_DB = [0 -10];
% Categorical slots 1-4 of the dataviz reference palette, light mode, in
% their validated order; the oracle is a reference line in neutral ink.
% (Hex strings, not 0x literals: those are uint8, and uint8 / 255 rounds to 0 or 1.)
SERIES_COLOR = struct( ...
    'eigen',    hex_color('2a78d6'), ...   % slot 1, blue   -- the proposed receiver
    'steering', hex_color('eb6834'), ...   % slot 2, orange
    'best',     hex_color('1baf7a'), ...   % slot 3, aqua
    'single',   hex_color('eda100'));      % slot 4, yellow
TEXT_PRIMARY = hex_color('0b0b0b');
TEXT_SECONDARY = hex_color('52514e');
GRID_COLOR = [0.85 0.85 0.84];
LINE_WIDTH = 2;
EXPORT_DPI = 150;
% Lowest probability shown: 4000 draws resolve about 2.5e-4.
MIN_PROBABILITY = 1e-3;

loaded = load(fullfile(results_folder, 'narrowband_raw.mat'));
configurations = loaded.configurations;
settings = loaded.settings;

% Receiver order in the data: single, best, steering, eigen, oracle.
receiver_style = {
    'single element', SERIES_COLOR.single,   '-';
    'best element',   SERIES_COLOR.best,     '-';
    'steering',       SERIES_COLOR.steering, '-';
    'eigen-beam',     SERIES_COLOR.eigen,    '-';
    'oracle (true channel)', TEXT_SECONDARY, '--'};

panel_order = {'spacing0.6', 'face_up'; 'spacing0.6', 'upright_x'; ...
               'irregular_array_4', 'face_up'; 'irregular_array_4', 'upright_x'};
orientation_label = struct('face_up', 'face-up', 'upright_x', 'upright, facing +x');
channel_order = {'LOS', 'NLOS'};
channel_label = struct('LOS', 'LOS · CDL-D, K 7 dB', 'NLOS', 'NLOS · CDL-A');

% ────────────────────────── OUTPUT-SNR DISTRIBUTIONS ──────────────

for snr_ref_db = PLOT_SNR_REF_DB
    snr_index = find(settings.snr_ref_db == snr_ref_db, 1);
    figure_handle = figure('Color', 'w', 'Position', [100 100 1500 760], 'Visible', 'off');
    layout = tiledlayout(figure_handle, 2, 4, 'TileSpacing', 'compact', 'Padding', 'compact');
    for c = 1:numel(channel_order)
        for p = 1:size(panel_order, 1)
            match = strcmp({configurations.array}, panel_order{p, 1}) & ...
                    strcmp({configurations.orientation}, panel_order{p, 2}) & ...
                    strcmp({configurations.channel}, channel_order{c});
            configuration = configurations(match);
            axes_handle = nexttile(layout);
            hold(axes_handle, 'on');
            line_handles = gobjects(1, size(receiver_style, 1));
            for k = 1:size(receiver_style, 1)
                values = sort(configuration.output_snr_db(:, snr_index, k));
                probability = (1:numel(values)).' / numel(values);
                line_handles(k) = plot(axes_handle, values, probability, ...
                    'Color', receiver_style{k, 2}, 'LineStyle', receiver_style{k, 3}, ...
                    'LineWidth', LINE_WIDTH);
            end
            style_axes(axes_handle, TEXT_PRIMARY, TEXT_SECONDARY, GRID_COLOR);
            set(axes_handle, 'YScale', 'log', 'YLim', [MIN_PROBABILITY 1], ...
                'YTick', [1e-3 1e-2 1e-1 1], 'YTickLabel', {'0.1%', '1%', '10%', '100%'});
            xlim(axes_handle, [snr_ref_db - 30, snr_ref_db + 22]);
            title(axes_handle, sprintf('%s · %s', panel_order{p, 1}, ...
                  orientation_label.(panel_order{p, 2})), 'Color', TEXT_PRIMARY, ...
                  'FontWeight', 'normal', 'Interpreter', 'none');
            if p == 1
                ylabel(axes_handle, {channel_label.(channel_order{c}), 'P(output SNR < x)'}, ...
                       'Color', TEXT_PRIMARY);
            end
            if c == 1 && p == 1
                legend_handle = legend(axes_handle, line_handles, receiver_style(:, 1), ...
                                       'Location', 'northwest', 'Box', 'off');
                set(legend_handle, 'TextColor', TEXT_PRIMARY);
            end
        end
    end
    xlabel(layout, 'output SNR x [dB]', 'Color', TEXT_PRIMARY);
    title(layout, sprintf(['Output SNR across %d room positions per panel · reference SNR %d dB ' ...
                           '(an isotropic antenna''s mean) · %d samples'], ...
                          settings.n_realizations, snr_ref_db, settings.n_snapshots), ...
          'Color', TEXT_PRIMARY);
    exportgraphics(figure_handle, fullfile(results_folder, ...
        sprintf('cdf_snr_ref_%ddB.png', snr_ref_db)), 'Resolution', EXPORT_DPI, ...
        'BackgroundColor', 'white');
    close(figure_handle);
end

% ────────────────────────── SAMPLE-COUNT SWEEP ────────────────────

sweep = loaded.snapshot_sweep;
array_names = unique(sweep.array, 'stable');
array_colors = {SERIES_COLOR.eigen, SERIES_COLOR.steering};
figure_handle = figure('Color', 'w', 'Position', [100 100 760 460], 'Visible', 'off');
axes_handle = axes(figure_handle);
hold(axes_handle, 'on');
legend_handles = gobjects(1, 2 * numel(array_names));
legend_text = cell(1, 2 * numel(array_names));
for a = 1:numel(array_names)
    rows = sweep(strcmp(sweep.array, array_names{a}), :);
    legend_handles(2 * a - 1) = plot(axes_handle, rows.n_snapshots, rows.median_gap_to_oracle_db, ...
        '-o', 'Color', array_colors{a}, 'LineWidth', LINE_WIDTH, 'MarkerSize', 8, ...
        'MarkerFaceColor', array_colors{a});
    legend_handles(2 * a) = plot(axes_handle, rows.n_snapshots, rows.p95_gap_to_oracle_db, ...
        '--o', 'Color', array_colors{a}, 'LineWidth', LINE_WIDTH, 'MarkerSize', 8);
    legend_text{2 * a - 1} = sprintf('%s · median', array_names{a});
    legend_text{2 * a} = sprintf('%s · 95th percentile', array_names{a});
end
style_axes(axes_handle, TEXT_PRIMARY, TEXT_SECONDARY, GRID_COLOR);
set(axes_handle, 'XScale', 'log', 'XTick', unique(sweep.n_snapshots), 'YLim', [0 inf]);
xlabel(axes_handle, 'samples used for the covariance, K', 'Color', TEXT_PRIMARY);
ylabel(axes_handle, 'eigen-beam loss to true-channel ceiling [dB]', 'Color', TEXT_PRIMARY);
title(axes_handle, sprintf('How many samples the blind receiver needs · face-up, LOS, reference SNR %d dB', ...
      sweep.snr_ref_db(1)), 'Color', TEXT_PRIMARY, 'FontWeight', 'normal');
legend_handle = legend(axes_handle, legend_handles, legend_text, 'Location', 'northeast', ...
                       'Box', 'off', 'Interpreter', 'none');
set(legend_handle, 'TextColor', TEXT_PRIMARY);
exportgraphics(figure_handle, fullfile(results_folder, 'snapshot_sweep.png'), ...
               'Resolution', EXPORT_DPI, 'BackgroundColor', 'white');
close(figure_handle);
end

function rgb = hex_color(hex_text)
% 'rrggbb' -> [r g b] in 0..1, as double.
rgb = double(sscanf(hex_text, '%2x').') / 255;
end

function style_axes(axes_handle, text_primary, text_secondary, grid_color)
% Recessive axes and grid, explicit colors so a dark MATLAB theme cannot
% leak into the exported image.
set(axes_handle, 'Color', 'w', 'XColor', text_secondary, 'YColor', text_secondary, ...
    'GridColor', grid_color, 'MinorGridColor', grid_color, 'GridAlpha', 1, ...
    'MinorGridAlpha', 0.5, 'XGrid', 'on', 'YGrid', 'on', 'Box', 'off', 'FontSize', 10, ...
    'TickDir', 'out');
axes_handle.Title.Color = text_primary;
end
