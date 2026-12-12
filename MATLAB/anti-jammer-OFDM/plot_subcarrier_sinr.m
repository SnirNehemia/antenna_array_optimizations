function figure_path = plot_subcarrier_sinr(results, settle_steps, ofdm, title_text, figure_path)
% ══════════════════════════════════════════════════════════════════
% PLOT_SUBCARRIER_SINR
% SINR across the 20 MHz band: the approaches against their two ceilings.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   figure_path = PLOT_SUBCARRIER_SINR(results, settle_steps, ofdm, ...
%                                      title_text, figure_path)
%
%   How to read it. A flat line is a null that holds across the band. A line
%   that sags at the edges is a single-frequency null filling in. The gap
%   between the dashed (best single weight) and dotted (best per-subcarrier
%   weights) ceilings is everything an algorithm change could ever buy here;
%   the gap between an approach and the dashed line is the algorithm's own
%   shortfall with the structure it already has.
%
%   The quiescent beam is left off: with the jammer on it sits 20+ dB lower
%   and would flatten every curve that matters. It is in the table.
%
%   Inputs:
%       results      : struct from run_ofdm_closed_loop.
%       settle_steps : first step averaged. Units: count.
%       ofdm         : struct from wifi_numerology.
%       title_text   : figure title.
%       figure_path  : output .png path.
%
%   Outputs:
%       figure_path : as given, after writing.

% Categorical slots 1, 2 (approaches); ceilings in neutral ink.
APPROACH_COLOURS = [0.165 0.471 0.839;     % #2a78d6  max_sinr
                    0.922 0.408 0.204];    % #eb6834  detect_and_null
CEILING_COLOUR   = [0.35 0.35 0.35];
FOREGROUND       = [0.15 0.15 0.15];

scored = settle_steps:size(results.centre_sinr_db, 1);
frequency_mhz = ofdm.used_bins * ofdm.subcarrier_spacing_hz / 1e6;
settled_db = @(sinr_db) 10 * log10(mean(10 .^ (sinr_db(scored, :) / 10), 1));

figure_handle = figure('Color', 'w', 'Position', [100 100 900 480], 'Visible', 'off');
axes_handle   = axes('Parent', figure_handle, 'Color', 'w', ...
                     'XColor', FOREGROUND, 'YColor', FOREGROUND);
hold(axes_handle, 'on');

approach_index = [find(strcmp(results.names, 'max_sinr')), ...
                  find(strcmp(results.names, 'detect_and_null'))];
handles = gobjects(1, 4);
for i = 1:2
    a = approach_index(i);
    handles(i) = plot(axes_handle, frequency_mhz, settled_db(results.subcarrier_sinr_db(:, :, a)), ...
        '-o', 'Color', APPROACH_COLOURS(i, :), 'LineWidth', 2, 'MarkerSize', 3, ...
        'MarkerFaceColor', APPROACH_COLOURS(i, :));
end
one_weight = find(strcmp(results.ceiling_names, 'oracle_one_weight'));
per_bin    = find(strcmp(results.ceiling_names, 'oracle_per_subcarrier'));
handles(3) = plot(axes_handle, frequency_mhz, settled_db(results.ceiling_subcarrier_sinr_db(:, :, one_weight)), ...
    '--', 'Color', CEILING_COLOUR, 'LineWidth', 1.5);
handles(4) = plot(axes_handle, frequency_mhz, settled_db(results.ceiling_subcarrier_sinr_db(:, :, per_bin)), ...
    ':', 'Color', CEILING_COLOUR, 'LineWidth', 2);

legend_handle = legend(handles, {'max SINR (approach 2)', 'detect and null (approach 1)', ...
    'ceiling: best single weight', 'ceiling: best weight per subcarrier'}, ...
    'Location', 'southoutside', 'Orientation', 'horizontal', 'Interpreter', 'none');
set(legend_handle, 'TextColor', FOREGROUND, 'Color', 'w', 'EdgeColor', [0.85 0.85 0.85]);

xlabel(axes_handle, 'subcarrier offset from carrier [MHz]', 'Color', FOREGROUND);
ylabel(axes_handle, 'output SINR per subcarrier [dB]', 'Color', FOREGROUND);
title(axes_handle, title_text, 'Color', FOREGROUND, 'FontWeight', 'normal', 'Interpreter', 'none');
grid(axes_handle, 'on');
set(axes_handle, 'GridColor', [0.85 0.85 0.85], 'Layer', 'top', 'Box', 'off');
xlim(axes_handle, [-8.5 8.5]);

exportgraphics(figure_handle, figure_path, 'BackgroundColor', 'white', 'Resolution', 150);
close(figure_handle);
end
