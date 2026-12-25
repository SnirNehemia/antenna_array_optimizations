function varargout = gui_plots(kind, ax, varargin)
% ══════════════════════════════════════════════════════════════════
% GUI_PLOTS
% Every plot of the bench, drawn into a given axes: the app's tabs and the
% HTML export draw the same pictures.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   GUI_PLOTS('packets', ax, result, run_index, metric)
%       Per-packet MER or output SINR ('mer' | 'sinr') of each method, the
%       oracle and the plain beam, the no-jammer level dashed, the settle
%       shaded.
%   GUI_PLOTS('strip', ax, result, run_index)
%       The jammer's share of each packet (and of the gap before it), gap
%       MVDR's packets on max SINR (the per-packet check) and suspicious
%       packets.
%   player = GUI_PLOTS('weights', ax, result, weights, quantity)
%       What each element is set to over the run (element_weights): quantity
%       'amplitude' (dB from the strongest element) or 'phase' (deg from
%       element 1), one line per element of weights (n_el x n_steps). The
%       jammer's switch-on and switch-off are marked when they fall inside
%       the run.
%   GUI_PLOTS('weights_at', ax, player, packet)
%       Move that plot's cursor and markers to a packet, and write the
%       packet's values into its element list: one step of the player.
%   player = GUI_PLOTS('elements', ax, form, weights, best, method, size_px)
%       One packet's settings, element by element (weights and best, the
%       oracle's, n_el x n_steps). form 'dials': an arrow per element, its
%       length the amplitude and its direction the phase, over the best
%       setting's wide, see-through arrow. form 'tiles': a tile per element coloured by its amplitude,
%       and beside them one coloured by its phase, fainter for a weaker
%       element. size_px: the axes' [width, height], to choose the columns.
%   GUI_PLOTS('elements_at', ax, player, packet, title_text)
%       Show a packet in it: one step of the player.
%   GUI_PLOTS('spectrogram', ax, picture, limits_db, title_text, time_scale, marks_us)
%       Power over time and frequency (spectrogram_db), the time in 'ms' or
%       'us', packet starts marked at marks_us.
%   GUI_PLOTS('spectrogram_at', ax, picture, title_text)
%       Another packet in a spectrogram already drawn: faster.
%   GUI_PLOTS('beam_map', ax, model, weights, pair, title_text)
%       The adapted pattern |w' e(theta, phi)|^2 at the carrier, dB from its
%       maximum, signal (o) and jammer (x) marked.
%   GUI_PLOTS('beam_map_at', ax, model, weights, title_text)
%       Other weights in a map already drawn, for the same pair: faster.
%   GUI_PLOTS('cut', ax, model, weights, pair, constant, value, title_text, method)
%       The same pattern on one cut: constant 'theta' (phi from 0 to 360) or
%       'phi' (theta from 0 to 180), at the grid angle nearest value. The
%       signal and the jammer are marked, with their level, when they lie on
%       the cut. method: the line's colour (a method's name).
%   limits = GUI_PLOTS('heatmap', ax, sweep, array_index, column, metric, reference, rate_measure[, chosen])
%       One method's SNR x JNR map: metric 'mer' | 'sinr' | 'rate'; for MER
%       and SINR the loss to reference 'oracle' | 'nojam', for rate the rate
%       ('mean' | 'median_mer'). The number is written in each cell; the
%       colour scale is shared by the methods, so maps side by side compare:
%       chosen [min, max], or automatic (losses 0 to the largest, at least
%       6 dB; rates 0 to the link's top rate). Returns the scale drawn.
%   text = GUI_PLOTS('map_mode', [], element_gain)
%       What the jammer map's element gain mode ('real' | 'normalised') is
%       for, in words: the app and the report say the same.
%   limits = GUI_PLOTS('jammer_map', ax, map, array_index, column, metric, reference[, chosen])
%       One column's level (reference 'level'), loss or rate at every jammer direction of a map
%       (bench_jammer_map), theta against phi: metric and reference as the
%       heatmap's, the colour scale likewise. The signal (o) and its guard
%       sector (the line around it) are marked; for an array that cannot
%       tell theta from 180 - theta, the signal's mirror (diamond) and its
%       sector too (dotted). Directions not computed are left blank. The
%       automatic scale: losses from 0 to the methods' largest outside those
%       sectors (at least 6 dB, at most 30).
%   [values, label, is_rate] = GUI_PLOTS('map_values', [], map, array_index, column, metric, reference)
%       The map's values for one column, and the colour bar's label.
%   GUI_PLOTS('window', ax, calc)
%       The loading window against the JNR: signal cancellation level, loading, jammer.
%   GUI_PLOTS('loss', ax, calc)
%       The estimated loss against the JNR at that loading.
%   GUI_PLOTS('mc', ax, check)
%       The Monte-Carlo check (loading_check_mc): each build's eps^2, the
%       average of the first k builds, and the formula.
%   label = GUI_PLOTS('label', name)
%       A method's display name ('gap_mvdr' -> 'gap MVDR').
%   colour = GUI_PLOTS('colour', name, dark)
%       A method's line colour, for a light or a dark background.
%
%   Works with axes and uiaxes. R2020a: caxis, not clim. The colours follow
%   the figure's theme (R2025a+): an axes in a dark figure gets the dark
%   palette.

switch kind
    case 'packets'
        plot_packets(ax, varargin{:});
    case 'strip'
        plot_strip(ax, varargin{:});
    case 'weights'
        varargout{1} = plot_weights(ax, varargin{:});
    case 'weights_at'
        move_weights(varargin{:});
    case 'elements'
        varargout{1} = plot_elements(ax, varargin{:});
    case 'elements_at'
        move_elements(ax, varargin{:});
    case 'spectrogram'
        plot_spectrogram(ax, varargin{:});
    case 'spectrogram_at'
        move_spectrogram(ax, varargin{:});
    case 'beam_map'
        plot_beam_map(ax, varargin{:});
    case 'beam_map_at'
        move_beam_map(ax, varargin{:});
    case 'cut'
        plot_cut(ax, varargin{:});
    case 'heatmap'
        varargout{1} = plot_heatmap(ax, varargin{:});
    case 'jammer_map'
        varargout{1} = plot_jammer_map(ax, varargin{:});
    case 'map_mode'
        varargout{1} = map_mode_text(varargin{1});
    case 'map_values'
        [varargout{1:3}] = jammer_map_values(varargin{:});
    case 'window'
        plot_window(ax, varargin{:});
    case 'loss'
        plot_loss(ax, varargin{:});
    case 'mc'
        plot_mc(ax, varargin{:});
    case 'label'
        [~, varargout{1}] = column_style(ax);       % here ax is the method's name
    case 'colour'
        varargout{1} = column_style(ax, varargin{1});
    otherwise
        error('gui_plots:Kind', 'Unknown plot ''%s''.', kind);
end
end

% ────────────────────────── COLOURS AND NAMES ─────────────────────

function [colour, label, style] = column_style(name, dark)
if nargin < 2
    dark = false;
end
switch name
    case 'gap_mvdr'
        colour = pick(dark, [0.35, 0.70, 1.00], [0.00, 0.45, 0.70]); label = 'gap MVDR'; style = '-';
    case 'max_sinr'
        colour = pick(dark, [1.00, 0.60, 0.20], [0.84, 0.37, 0.00]); label = 'max SINR'; style = '-';
    case 'oracle'
        colour = pick(dark, [0.92, 0.92, 0.92], [0.25, 0.25, 0.25]); label = 'oracle'; style = ':';
    case 'plain'
        colour = pick(dark, [0.62, 0.62, 0.62], [0.60, 0.60, 0.60]); label = 'plain beam'; style = '-';
    otherwise
        colour = pick(dark, [1, 1, 1], [0, 0, 0]); label = name; style = '-';
end
end

function p = palette(ax)
% The colours that are not a method's, for the axes' theme.
dark = is_dark(ax);
p.dark = dark;
p.muted = pick(dark, [0.70, 0.70, 0.70], [0.40, 0.40, 0.40]);
p.shade = pick(dark, [0.24, 0.24, 0.24], [0.93, 0.93, 0.93]);
p.green = pick(dark, [0.45, 0.85, 0.45], [0.20, 0.60, 0.20]);
p.red = pick(dark, [1.00, 0.40, 0.40], [0.75, 0.10, 0.10]);
p.pink = pick(dark, [0.95, 0.60, 0.80], [0.80, 0.47, 0.65]);
p.ink = pick(dark, [0.92, 0.92, 0.92], [0.15, 0.15, 0.15]);
p.surface = pick(dark, [0.07, 0.07, 0.07], [1, 1, 1]);
p.window = pick(dark, [0.20, 0.38, 0.20], [0.85, 0.92, 0.85]);
end

function dark = is_dark(ax)
% True in a figure with a dark theme (R2025a+; older releases are light).
dark = false;
figure_handle = ancestor(ax, 'figure');
if isprop(figure_handle, 'Theme') && ~isempty(figure_handle.Theme)   % [MATLAB] themes: R2025a+
    dark = strcmpi(figure_handle.Theme.BaseColorStyle, 'dark');
end
end

function value = pick(condition, if_true, if_false)
if condition
    value = if_true;
else
    value = if_false;
end
end

% ────────────────────────── SINGLE RUN ────────────────────────────

function plot_packets(ax, result, run_index, metric)
p = palette(ax);
cla(ax);
colorbar(ax, 'off');                            % after a spectrogram
set(ax, 'Layer', 'bottom');
hold(ax, 'on');
if strcmp(metric, 'sinr')
    values = squeeze(result.sinr_db(run_index, :, :));
    nojam = result.nojam_sinr_db(run_index);
    y_label = 'output SINR (dB)';
else
    values = squeeze(result.mer_db(run_index, :, :));
    nojam = result.nojam_mer_db(run_index);
    y_label = 'MER (dB)';
end
values = reshape(values, numel(result.packet_end_us), []);
t_ms = result.packet_end_us / 1e3;
settle = find(~result.scored, 1, 'last');
y_range = [min([values(:); nojam]) - 3, max([values(:); nojam]) + 3];
if ~isempty(settle)
    patch(ax, [0, t_ms(settle), t_ms(settle), 0], y_range([1, 1, 2, 2]), p.shade, ...
          'EdgeColor', 'none', 'HandleVisibility', 'off');
    text(ax, t_ms(settle) / 2, y_range(2) - 1, 'settle (not scored)', 'HorizontalAlignment', 'center', ...
         'VerticalAlignment', 'top', 'FontSize', 9, 'Color', p.muted);
end
handles = gobjects(0);
labels = {};
for c = 1:numel(result.methods)
    [colour, label, style] = column_style(result.methods{c}, p.dark);
    handles(end + 1) = plot(ax, t_ms, values(:, c), style, 'Color', colour, 'LineWidth', 1.5); %#ok<AGROW>
    labels{end + 1} = label; %#ok<AGROW>
end
handles(end + 1) = plot(ax, t_ms([1, end]), [nojam, nojam], '--', 'Color', p.green, 'LineWidth', 1.2);
labels{end + 1} = 'no jammer';
hold(ax, 'off');
xlim(ax, [0, t_ms(end)]);
ylim(ax, y_range);
xlabel(ax, 'time (ms), end of each packet');
ylabel(ax, y_label);
legend(ax, handles, labels, 'Location', 'southeast');
grid(ax, 'on');
box(ax, 'on');
end

function plot_strip(ax, result, run_index)
p = palette(ax);
cla(ax);
hold(ax, 'on');
t_ms = result.packet_end_us / 1e3;
handles = gobjects(0);
labels = {};
handles(end + 1) = stairs(ax, t_ms, result.jammed_share(run_index, :), 'Color', p.red, 'LineWidth', 1.2);
labels{end + 1} = 'share of the packet';
if any(result.gap_jammed_share(run_index, :))
    handles(end + 1) = stairs(ax, t_ms, result.gap_jammed_share(run_index, :), ':', 'Color', p.red, ...
                              'LineWidth', 1.2);
    labels{end + 1} = 'share of the gap';
end
if ~isempty(result.info)
    info = result.info(run_index);
    on_ms = find(info.f1_switched);
    if ~isempty(on_ms)
        handles(end + 1) = plot(ax, t_ms(on_ms), 1.1 * ones(size(on_ms)), 'v', 'Color', column_style('max_sinr', p.dark), ...
                                'MarkerFaceColor', column_style('max_sinr', p.dark), 'MarkerSize', 5);
        labels{end + 1} = 'gap MVDR on max SINR';
    end
    suspect = find(info.suspicious);
    if ~isempty(suspect)
        handles(end + 1) = plot(ax, t_ms(suspect), 1.2 * ones(size(suspect)), 's', 'Color', p.muted, ...
                                'MarkerSize', 4);
        labels{end + 1} = 'suspicious packet';
    end
end
hold(ax, 'off');
xlim(ax, [0, t_ms(end)]);
ylim(ax, [-0.05, 2.4]);                         % the legend's row is above the marks (1.1, 1.2)
yticks(ax, [0, 0.5, 1]);
xlabel(ax, 'time (ms)');
ylabel(ax, 'jammer on');
legend(ax, handles, labels, 'Location', 'north', 'Orientation', 'horizontal', 'FontSize', 8);
grid(ax, 'on');
box(ax, 'on');
end

function player = plot_weights(ax, result, weights, quantity)
FLOOR_DB = -40;                                 % an element turned lower than this is off
ROWS = 8;                                       % the element list: rows per column
LIST_WIDTH = 0.24;                              % a column's width, in lengths of the run
p = palette(ax);
[amplitude_db, phase_deg] = element_weights(weights);
n_el = size(weights, 1);
t_ms = result.packet_end_us(:).' / 1e3;
t_end = t_ms(end);
cla(ax);
hold(ax, 'on');
if strcmp(quantity, 'amplitude')
    values = max(amplitude_db, FLOOR_DB);
    y_range = [min(-10, 5 * floor(min(values(:)) / 5)), 1.5];
    y_label = 'dB';
    unit = ' dB';
    name = 'amplitude, dB from the strongest element';
else
    values = phase_deg;
    y_range = [-190, 190];
    y_label = 'deg';
    unit = char(176);
    name = 'phase, deg from element 1';
end
edges_ms = result.config.jammer.window_samples / result.config.link.samples_per_us / 1e3;
edges_ms = edges_ms(edges_ms > 0 & edges_ms < t_end);
for edge = edges_ms
    plot(ax, [edge, edge], y_range, '--', 'Color', p.red, 'LineWidth', 1);
end
if ~isempty(edges_ms)
    name = [name, ' (red: the jammer switches)'];
end
cursor = plot(ax, t_ms([1, 1]), y_range, '-', 'Color', p.muted, 'LineWidth', 1, 'Visible', 'off');
% The element list beside the lines: colour, number and the shown packet's
% value. Text, not a legend: rewriting a legend takes 0.1 s, too slow to play.
n_columns = ceil(n_el / ROWS);
x_end = t_end * (1 + LIST_WIDTH * n_columns);
patch(ax, [t_end, x_end, x_end, t_end], y_range([1, 1, 2, 2]), p.surface, 'EdgeColor', p.muted);
dots = gobjects(1, n_el);
texts = gobjects(1, n_el);
rows = max(min(n_el, ROWS), 4);
for e = 1:n_el
    [colour, style] = element_style(e, p.dark);
    [x, y] = deal(t_ms, values(e, :));
    if strcmp(quantity, 'phase')
        [x, y] = break_wraps(x, y);
    end
    plot(ax, x, y, style, 'Color', colour, 'LineWidth', 1.6);
    dots(e) = plot(ax, t_ms(1), values(e, 1), 'o', 'MarkerSize', 7, 'MarkerFaceColor', colour, ...
                   'MarkerEdgeColor', p.surface, 'Visible', 'off');
    left = t_end * (1 + LIST_WIDTH * floor((e - 1) / ROWS));
    row_y = y_range(2) - diff(y_range) * (mod(e - 1, ROWS) + 0.5) / rows;
    plot(ax, left + t_end * [0.02, 0.06], [row_y, row_y], style, 'Color', colour, 'LineWidth', 2);
    texts(e) = text(ax, left + 0.075 * t_end, row_y, sprintf('%d', e), 'FontSize', 9, 'Color', p.ink, ...
                    'VerticalAlignment', 'middle');
end
hold(ax, 'off');
legend(ax, 'off');
xlim(ax, [0, x_end]);
ylim(ax, y_range);
xticks(ax, 'auto');
ticks = xticks(ax);
xticks(ax, ticks(ticks <= t_end));
if strcmp(quantity, 'phase')
    yticks(ax, -180:90:180);
end
xlabel(ax, 'time (ms), end of each packet');
ylabel(ax, y_label);
title(ax, name, 'FontWeight', 'normal', 'FontSize', 9);
grid(ax, 'on');
box(ax, 'on');
player = struct('t_ms', t_ms, 'values', values, 'unit', unit, 'cursor', cursor, 'dots', dots, 'texts', texts);
end

function move_weights(player, packet)
set(player.cursor, 'XData', player.t_ms([packet, packet]), 'Visible', 'on');
for e = 1:numel(player.dots)
    value = player.values(e, packet);
    set(player.dots(e), 'XData', player.t_ms(packet), 'YData', value, 'Visible', 'on');
    player.texts(e).String = sprintf('%d:  %.1f%s', e, value, player.unit);
end
end

function [x, y] = break_wraps(x, y)
% A gap where the phase passes +-180 deg, so no line crosses the plot.
at = find(abs(diff(y)) > 180);
for k = fliplr(at)
    x = [x(1:k), NaN, x(k + 1:end)];
    y = [y(1:k), NaN, y(k + 1:end)];
end
end

function [colour, style] = element_style(element, dark)
% Eight colours in a fixed order; elements 9 to 16 repeat them dashed, 17 to
% 24 dotted, 25 to 32 dash-dotted.
LIGHT = [37, 125, 224; 244, 114, 48; 0, 184, 148; 242, 166, 0; 238, 127, 172; 0, 138, 23; 106, 76, 226; ...
         236, 70, 71] / 255;
DARK = [51, 140, 237; 231, 102, 36; 0, 168, 136; 210, 142, 5; 226, 77, 139; 10, 172, 35; 152, 135, 239; ...
        235, 98, 99] / 255;
STYLES = {'-', '--', ':', '-.'};
colours = pick(dark, DARK, LIGHT);
colour = colours(mod(element - 1, 8) + 1, :);
style = STYLES{mod(floor((element - 1) / 8), 4) + 1};
end

% ────────────────────────── ONE PACKET'S WEIGHTS, PER ELEMENT ─────

function player = plot_elements(ax, form, weights, best, method, size_px)
% form 'dials' or 'tiles'. Both show the settings conj(w) from the strongest
% element's amplitude and element 1's phase, and the best ones (the oracle's)
% brought to the same common gain and phase, which change nothing at the output.
p = palette(ax);
n_el = size(weights, 1);
is_best = strcmp(method, 'oracle');
scale = sum(conj(best) .* weights, 1) ./ sum(abs(best) .^ 2, 1);        % the nearest c best to each w
reference = max(abs(weights), [], 1) .* exp(-1i * angle(weights(1, :)));
settings = conj(weights) ./ reference;
best_settings = conj(scale .* best) ./ reference;
player = struct('form', form, 'settings', settings, 'best', best_settings, 'is_best', is_best, ...
                'colour', column_style(method, p.dark), 'surface', p.surface, 'ink', p.ink, 'size_px', size_px, ...
                'centres', zeros(n_el, 2));
for part = {'arrows', 'best_arrows', 'values', 'numbers', 'patches', 'best_values'}
    player.(part{1}) = gobjects(0);                     % [MATLAB] a handle put into [] becomes a number
end
cla(ax);
legend(ax, 'off');
colorbar(ax, 'off');
hold(ax, 'on');
if strcmp(form, 'dials')
    player = draw_dials(ax, player, p, n_el);
else
    player = draw_tiles(ax, player, p, n_el);
end
hold(ax, 'off');
daspect(ax, [1, 1, 1]);                          % not axis equal: it moves the limits, and the key out of view
axis(ax, 'off');
end

function player = draw_dials(ax, player, p, n_el)
CELL = [2.9, 3.5];                               % a dial of radius 1, its angles, its number and its values
CELL_SMALL = [2.5, 3.05];                        % without the angles' numbers
MIN_ANGLES_PX = 34;                              % the smallest radius that leaves them room
KEY_PX = 34;                                    % two lines of text, whatever the dials' size
space = player.size_px - [0, KEY_PX];
cell_size = CELL;
[columns, unit_px] = best_columns(n_el, @(c, r) [c, r] .* CELL, space);
with_angles = unit_px >= MIN_ANGLES_PX;
if ~with_angles
    cell_size = CELL_SMALL;
    [columns, unit_px] = best_columns(n_el, @(c, r) [c, r] .* CELL_SMALL, space);
end
rows = ceil(n_el / columns);
font = min(max(round(unit_px / 6), 7), 11);
angles = linspace(0, 2 * pi, 73);
marks = {0, 'left', 'middle'; 90, 'center', 'bottom'; 180, 'right', 'middle'; -90, 'center', 'top'};
for e = 1:n_el
    x = (mod(e - 1, columns) + 0.5) * cell_size(1);
    y = -(floor((e - 1) / columns) + 0.5) * cell_size(2) + 0.2;
    patch(ax, x + cos(angles), y + sin(angles), p.shade, 'EdgeColor', p.muted, 'LineWidth', 0.75);
    plot(ax, x + 0.5 * cos(angles), y + 0.5 * sin(angles), ':', 'Color', p.muted);
    plot(ax, [x - 1, x + 1, NaN, x, x], [y, y, NaN, y - 1, y + 1], ':', 'Color', p.muted);   % 0, 90, 180, -90 deg
    for k = 1:4 * with_angles
        text(ax, x + 1.06 * cosd(marks{k, 1}), y + 1.06 * sind(marks{k, 1}), ...
             sprintf('%d%s', marks{k, 1}, char(176)), 'FontSize', 7, 'Color', p.muted, 'HorizontalAlignment', marks{k, 2}, 'VerticalAlignment', marks{k, 3});
    end
    text(ax, x - 1.08, y + 0.98, sprintf('%d', e), 'FontSize', font + 1, 'FontWeight', 'bold', 'Color', p.ink, ...
         'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');
    player.best_arrows(e) = patch(ax, x, y, p.ink, 'FaceAlpha', 0.3, 'EdgeColor', p.ink, 'EdgeAlpha', 0.7, ...
                                  'LineWidth', 0.75, 'Visible', pick(player.is_best, 'off', 'on'));
    player.arrows(e) = patch(ax, x, y, player.colour, 'EdgeColor', 'none');
    player.values(e) = text(ax, x, y - 1.18 - with_angles * 12 / unit_px, '', 'FontSize', font, 'Color', p.ink, ...
                            'HorizontalAlignment', 'center', 'VerticalAlignment', 'top');
    player.centres(e, :) = [x, y];
end
bottom = -rows * cell_size(2) - KEY_PX / unit_px;
width = columns * cell_size(1);
key = {['length: amplitude (rim: strongest, dotted ring: half);  direction: phase', ...
        pick(with_angles, '', ' (0 deg right, 90 deg up)')]};
if ~player.is_best
    key{2} = 'pale wide arrow behind: the best setting for this packet (the oracle)';
end
text(ax, width / 2, bottom, key, 'FontSize', 9, 'Color', p.muted, 'HorizontalAlignment', 'center', ...
     'VerticalAlignment', 'bottom');
xlim(ax, [0, width]);
ylim(ax, [bottom, 0]);
end

function [x, y] = arrow_outline(at, z, half_width, head)
% The outline of an arrow from at to at + z (complex), head: its [length,
% half width]. The 4th point is the tip. An arrow shorter than its head is
% drawn smaller, not longer.
size_factor = min(1, abs(z) / (1.5 * head(1)));
neck = max(abs(z) - size_factor * head(1), 0);
w = size_factor * [half_width, half_width, head(2)];
outline = [1i * w(1), neck + 1i * w(2), neck + 1i * w(3), abs(z)];
outline = [outline, conj(fliplr(outline(1:3)))] * exp(1i * angle(z));
x = at(1) + real(outline);
y = at(2) + imag(outline);
end

function player = draw_tiles(ax, player, p, n_el)
TILE = [1.75, 1];                               % a tile; the two charts side by side, GAP apart
GAP = 0.5;
HEAD_PX = 22;                                   % the charts' titles
KEY_PX = 72;                                    % the ramp and the ring, whatever the tiles' size
[columns, unit_px] = best_columns(n_el, @(c, r) [2 * c * TILE(1) + GAP, r * TILE(2)], ...
                                  player.size_px - [0, HEAD_PX + KEY_PX]);
rows = ceil(n_el / columns);
HEAD = HEAD_PX / unit_px;
font = min(max(round(unit_px / 5), 7), 12);
titles = {'amplitude', 'phase (fainter: weaker element)'};
for chart = 1:2
    left = (chart - 1) * (columns * TILE(1) + GAP);
    text(ax, left, 0, titles{chart}, 'FontSize', 10, 'FontWeight', 'bold', 'Color', p.ink, ...
         'VerticalAlignment', 'top');
    for e = 1:n_el
        x = left + mod(e - 1, columns) * TILE(1);
        y = -HEAD - (floor((e - 1) / columns) + 1) * TILE(2);
        w = TILE(1) - 0.06;
        h = TILE(2) - 0.06;
        player.patches(chart, e) = patch(ax, x + [0, w, w, 0], y + [0, 0, h, h], p.surface, ...
                                         'EdgeColor', p.muted, 'LineWidth', 0.5);
        player.numbers(chart, e) = text(ax, x + 0.08, y + h - 0.05, sprintf('%d', e), 'FontSize', max(font - 2, 7), ...
             'FontWeight', 'bold', 'VerticalAlignment', 'top');
        player.values(chart, e) = text(ax, x + w / 2, y + 0.55 * h, '', 'FontSize', font, ...
             'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');
        player.best_values(chart, e) = text(ax, x + w / 2, y + 0.06, '', 'FontSize', max(font - 3, 7), ...
             'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', ...
             'Visible', pick(player.is_best, 'off', 'on'));
    end
end
% The keys: a ramp for the amplitude, a ring for the phase.
width = 2 * columns * TILE(1) + GAP;
bottom = -HEAD - rows * TILE(2) - KEY_PX / unit_px;
px = 1 / unit_px;
ramp = linspace(0, 1, 25);
for k = 1:24
    patch(ax, (28 + 90 * ramp([k, k + 1, k + 1, k])) * px, bottom + [26, 26, 40, 40] * px, ...
          fade(player.colour, ramp(k + 1), p.surface), 'EdgeColor', 'none');
end
text(ax, 24 * px, bottom + 33 * px, 'off', 'FontSize', 9, 'Color', p.muted, 'HorizontalAlignment', 'right');
text(ax, 122 * px, bottom + 33 * px, '0 dB', 'FontSize', 9, 'Color', p.muted);
centre = [columns * TILE(1) + GAP + 52 * px, bottom + 33 * px];
for a = 0:15:345
    arc = (a + [-7.5, 0, 7.5]) * pi / 180;
    patch(ax, centre(1) + px * [20 * cos(arc), 11 * cos(fliplr(arc))], ...
          centre(2) + px * [20 * sin(arc), 11 * sin(fliplr(arc))], phase_colour(a), 'EdgeColor', 'none');
end
marks = {0, 'left', 'middle'; 90, 'center', 'bottom'; 180, 'right', 'middle'; -90, 'center', 'top'};
for k = 1:4
    text(ax, centre(1) + 22 * px * cosd(marks{k, 1}), centre(2) + 22 * px * sind(marks{k, 1}), ...
         sprintf('%d%s', marks{k, 1}, char(176)), 'FontSize', 8, 'Color', p.muted, ...
         'HorizontalAlignment', marks{k, 2}, 'VerticalAlignment', marks{k, 3});
end
if ~player.is_best
    text(ax, width, bottom + 33 * px, {'small: the best', '(the oracle)'}, 'FontSize', 9, 'Color', p.muted, ...
         'HorizontalAlignment', 'right');
end
xlim(ax, [0, width]);
ylim(ax, [bottom, 0]);
end

function move_elements(ax, player, packet, title_text)
FLOOR_DB = -40;
z = player.settings(:, packet);
b = player.best(:, packet);
level = @(v) round(max(20 * log10(abs(v)), FLOOR_DB), 1) + 0;   % + 0: the strongest reads 0.0, never -0.0
degrees_of = @(v) mod(angle(v) * 180 / pi + 180, 360) - 180;
for e = 1:numel(z)
    if strcmp(player.form, 'dials')
        at = player.centres(e, :);
        [x, y] = arrow_outline(at, z(e), 0.04, [0.26, 0.12]);
        set(player.arrows(e), 'XData', x, 'YData', y);
        [x, y] = arrow_outline(at, b(e), 0.09, [0.3, 0.21]);
        set(player.best_arrows(e), 'XData', x, 'YData', y);
        set(player.values(e), 'String', sprintf('%.1f dB  %.0f%s', level(z(e)), degrees_of(z(e)), char(176)));
        continue
    end
    share = min(abs(z(e)), 1);
    colours = [fade(player.colour, share, player.surface); ...
               fade(phase_colour(degrees_of(z(e))), max(share, 0.08), player.surface)];
    words = {sprintf('%.1f dB', level(z(e))), sprintf('%.0f%s', degrees_of(z(e)), char(176))};
    best_words = {sprintf('%.1f', level(b(e))), sprintf('%.0f%s', degrees_of(b(e)), char(176))};
    for chart = 1:2
        c = colours(chart, :);
        ink = pick(c * [0.299; 0.587; 0.114] > 0.5, [0, 0, 0], [1, 1, 1]);
        set(player.patches(chart, e), 'FaceColor', c);
        set(player.numbers(chart, e), 'Color', ink);
        set(player.values(chart, e), 'String', words{chart}, 'Color', ink);
        set(player.best_values(chart, e), 'String', best_words{chart}, 'Color', ink);
    end
end
title(ax, title_text, 'FontWeight', 'normal', 'FontSize', 10);
end

function [columns, unit_px] = best_columns(n, extent, size_px)
% The number of columns that draws n cells largest in size_px, and the size
% of one unit then.
scales = zeros(1, n);
for c = 1:n
    scales(c) = min(size_px ./ extent(c, ceil(n / c)));
end
[~, columns] = max(round(scales, 6));
unit_px = max(scales(columns), 1);              % an axes not laid out yet has no size
end

function colour = fade(colour, share, surface)
colour = surface + share * (colour - surface);
end

function rgb = phase_colour(phase_deg)
% A hue circle of equal lightness and strength (OKLCH), so that no phase
% looks stronger than another: that is the amplitude's to say.
LIGHTNESS = 0.72;
CHROMA = 0.12;
hue = (phase_deg + 30) * pi / 180;                      % 0 deg: red to orange
lms = ([1, 0.3963377774, 0.2158037573; 1, -0.1055613458, -0.0638541728; 1, -0.0894841775, -1.2914855480] ...
       * [LIGHTNESS; CHROMA * cos(hue); CHROMA * sin(hue)]) .^ 3;
rgb = [4.0767416621, -3.3077115913, 0.2309699292; -1.2684380046, 2.6097574011, -0.3413193965; ...
       -0.0041960863, -0.7034186147, 1.7076147010] * lms;
rgb = min(max(rgb.', 0), 1);
low = rgb <= 0.0031308;
rgb(low) = 12.92 * rgb(low);
rgb(~low) = 1.055 * rgb(~low) .^ (1 / 2.4) - 0.055;
end

% ────────────────────────── SPECTROGRAMS ──────────────────────────

function plot_spectrogram(ax, picture, limits_db, title_text, time_scale, marks_us)
% time_scale 'ms' or 'us'; marks_us: the packet starts to mark, [] for none.
p = palette(ax);
per_unit = pick(strcmp(time_scale, 'ms'), 1e3, 1);
cla(ax);
legend(ax, 'off');
half_step = diff(picture.frequency_mhz(1:2)) / 2;
imagesc(ax, picture.time_us([1, end]) / per_unit, picture.frequency_mhz([1, end]), picture.db);
set(ax, 'YDir', 'normal', 'Layer', 'top');
caxis(ax, limits_db);                           % [MATLAB] caxis: clim is R2022a+
colormap(ax, parula(256));
bar = colorbar(ax);
bar.Label.String = 'dB over the noise';
hold(ax, 'on');
for mark = marks_us(:).' / per_unit
    plot(ax, [mark, mark], [-1, 1] * 1e3, '--', 'Color', [1, 1, 1], 'LineWidth', 1.2, 'PickableParts', 'none');
end
hold(ax, 'off');
grid(ax, 'off');
box(ax, 'on');
xlim(ax, picture.time_us([1, end]) / per_unit);
ylim(ax, [picture.frequency_mhz(1) - half_step, picture.frequency_mhz(end) + half_step]);
yticks(ax, 'auto');
xlabel(ax, pick(strcmp(time_scale, 'ms'), 'time (ms)', sprintf('time (%ss)', char(181))));
ylabel(ax, 'MHz from the carrier');
title(ax, title_text, 'FontWeight', 'normal', 'FontSize', 9, 'Color', p.ink);
end

function move_spectrogram(ax, picture, title_text)
image = findobj(ax, 'Type', 'image');
image.CData = picture.db;
ax.Title.String = title_text;
end

% ────────────────────────── BEAM PATTERN ──────────────────────────

function pattern_db = adapted_pattern(model, weights)
% |w' e(theta, phi)|^2 at the carrier, dB from its maximum.
gain = abs(reshape(sum(conj(weights(:)) .* model.element_patterns, 1), ...
                   numel(model.theta_deg), numel(model.phi_deg))) .^ 2;
pattern_db = 10 * log10(gain / max(gain(:)) + 1e-12);
end

function move_beam_map(ax, model, weights, title_text)
image = findobj(ax, 'Type', 'image');
image.CData = max(adapted_pattern(model, weights), ax.CLim(1));
ax.Title.String = title_text;
end

function plot_beam_map(ax, model, weights, pair, title_text)
FLOOR_DB = -50;
pattern_db = max(adapted_pattern(model, weights), FLOOR_DB);
cla(ax);
legend(ax, 'off');
imagesc(ax, model.phi_deg, model.theta_deg, pattern_db);
set(ax, 'YDir', 'normal');
caxis(ax, [FLOOR_DB, 0]);                   % [MATLAB] caxis: clim is R2022a+
colormap(ax, parula(256));
bar = colorbar(ax);
bar.Label.String = 'dB from the maximum';
hold(ax, 'on');
% Clipping off: a direction on the map's edge (phi 0, theta 0 or 180) keeps its whole marker.
plot(ax, pair(2), pair(1), 'o', 'MarkerSize', 10, 'LineWidth', 2, 'Color', [1, 1, 1], 'PickableParts', 'none', ...
     'Clipping', 'off');
plot(ax, pair(4), pair(3), 'x', 'MarkerSize', 12, 'LineWidth', 2.5, 'Color', [1, 0.2, 0.2], 'PickableParts', 'none', ...
     'Clipping', 'off');
hold(ax, 'off');
xlim(ax, [min(model.phi_deg), max(model.phi_deg)]);            % the grid's range: theta 0..180, phi 0..360
ylim(ax, [min(model.theta_deg), max(model.theta_deg)]);
xlabel(ax, '\phi (deg)');
ylabel(ax, '\theta (deg)');
title(ax, title_text, 'FontWeight', 'normal');
end

function plot_cut(ax, model, weights, pair, constant, value, title_text, method)
FLOOR_DB = -60;
p = palette(ax);
pattern_db = max(adapted_pattern(model, weights), FLOOR_DB);
theta = model.theta_deg(:).';
phi = model.phi_deg(:).';
theta_step = median(diff(theta));
phi_step = median(diff(phi));
wrap = @(a) mod(a + 180, 360) - 180;                          % an angle difference in [-180, 180)
if strcmp(constant, 'theta')
    [~, index] = min(abs(theta - value));
    used = theta(index);
    x = phi;
    y = pattern_db(index, :);
    x_label = '\phi (deg)';
    cut_name = sprintf('\\theta = %g%s', used, char(176));
    on_cut = @(t, f) abs(t - used) <= theta_step / 2 + 1e-9;
    position = @(t, f) f;
else
    [~, index] = min(abs(wrap(phi - value)));
    used = phi(index);
    x = theta;
    y = pattern_db(:, index).';
    x_label = '\theta (deg)';
    cut_name = sprintf('\\phi = %g%s', used, char(176));
    pole = @(t) t <= theta_step / 2 + 1e-9 | t >= 180 - theta_step / 2 - 1e-9;
    on_cut = @(t, f) abs(wrap(f - used)) <= phi_step / 2 + 1e-9 | pole(t);
    position = @(t, f) t;
end
cla(ax);
colorbar(ax, 'off');
legend(ax, 'off');
hold(ax, 'on');
handles = plot(ax, x, y, 'Color', column_style(method, p.dark), 'LineWidth', 1.6);
labels = {'pattern on the cut'};
marks = {'signal', pair(1), pair(2), 'o', p.green; 'jammer', pair(3), pair(4), 'x', p.red};
off = {};
for k = 1:2
    if ~on_cut(marks{k, 2}, marks{k, 3})
        off{end + 1} = marks{k, 1}; %#ok<AGROW>
        continue
    end
    at = position(marks{k, 2}, marks{k, 3});
    [~, nearest] = min(abs(x - at));
    level = y(nearest);
    plot(ax, [at, at], [FLOOR_DB, 3], '--', 'Color', marks{k, 5}, 'HandleVisibility', 'off');
    handles(end + 1) = plot(ax, at, level, marks{k, 4}, 'Color', marks{k, 5}, 'MarkerSize', 10, ...
                            'LineWidth', 2, 'Clipping', 'off'); %#ok<AGROW>   % whole on the edge or the floor
    labels{end + 1} = sprintf('%s at %g%s: %.1f dB', marks{k, 1}, at, char(176), level); %#ok<AGROW>
end
hold(ax, 'off');
xlim(ax, [min(x), max(x)]);
ylim(ax, [FLOOR_DB, 3]);
xlabel(ax, x_label);
ylabel(ax, 'dB from the maximum');
subtitle_text = sprintf('cut at %s', cut_name);
if numel(off) == 1
    subtitle_text = sprintf('%s; the %s is not on this cut', subtitle_text, off{1});
elseif numel(off) == 2
    subtitle_text = sprintf('%s; neither the signal nor the jammer is on this cut', subtitle_text);
end
title(ax, {title_text, subtitle_text}, 'FontWeight', 'normal');
legend(ax, handles, labels, 'Location', 'southeast');
grid(ax, 'on');
box(ax, 'on');
end

% ────────────────────────── SWEEP ─────────────────────────────────

function limits = plot_heatmap(ax, sweep, array_index, column, metric, reference, rate_measure, chosen)
% chosen: the colour scale's [min, max]; empty or absent for the automatic
% one. limits: the scale drawn.
A = sweep.arrays(array_index);
switch metric
    case 'rate'
        if strcmp(rate_measure, 'median_mer')
            values = A.rate_median_mer(:, :, column);
            label = 'rate at the median MER (Mb/s)';
        else
            values = A.rate_mean(:, :, column);
            label = 'mean per-packet rate (Mb/s)';
        end
        limits = [0, max(sweep.config.link.rate_table.rate_mbps)];      % the link's top rate
        map = parula(256);
        format = '%.0f';
    otherwise
        field = sprintf('gap_%s_%s', reference, metric);
        values = A.(field)(:, :, column);
        if strcmp(reference, 'oracle')
            label = sprintf('loss to the oracle, %s (dB)', upper(metric));
        else
            label = sprintf('loss to no jammer, %s (dB)', upper(metric));
        end
        every = A.(field)(:, :, 1:end - 2);          % the methods, not the oracle and plain beam
        limits = [0, max(6, min(30, max(every(:))))];
        map = flipud(hot(256));
        format = '%.1f';
end
if nargin >= 8 && ~isempty(chosen)
    limits = chosen;
end
cla(ax);
imagesc(ax, 1:numel(sweep.jnr_port_db), 1:numel(sweep.snr_port_db), values);
set(ax, 'YDir', 'normal');
caxis(ax, limits);                           % [MATLAB] caxis: clim is R2022a+
colormap(ax, map);
bar = colorbar(ax);
bar.Label.String = label;
for i = 1:numel(sweep.snr_port_db)
    for j = 1:numel(sweep.jnr_port_db)
        v = values(i, j);
        if isnan(v)
            continue
        end
        shade = min(max((v - limits(1)) / max(diff(limits), eps), 0), 1);
        colour = [0, 0, 0];
        if shade > 0.6 && ~strcmp(metric, 'rate')
            colour = [1, 1, 1];
        end
        text(ax, j, i, sprintf(format, v), 'HorizontalAlignment', 'center', 'FontSize', 9, 'Color', colour, ...
             'PickableParts', 'none');                   % a click reaches the cell
    end
end
xlim(ax, [0.5, numel(sweep.jnr_port_db) + 0.5]);
ylim(ax, [0.5, numel(sweep.snr_port_db) + 0.5]);
xticks(ax, 1:numel(sweep.jnr_port_db));
xticklabels(ax, arrayfun(@(x) sprintf('%g', x), sweep.jnr_port_db, 'UniformOutput', false));
yticks(ax, 1:numel(sweep.snr_port_db));
yticklabels(ax, arrayfun(@(x) sprintf('%g', x), sweep.snr_port_db, 'UniformOutput', false));
xlabel(ax, 'JNR per port (dB)');
ylabel(ax, 'SNR per port (dB)');
[~, name] = column_style(A.methods{column});
if strcmp(sweep.engine, 'preview')
    name = [name, ' (preview)'];
end
title(ax, name, 'FontWeight', 'normal');
end

% ────────────────────────── LOADING CALCULATOR ────────────────────

function plot_window(ax, calc)
p = palette(ax);
cla(ax);
hold(ax, 'on');
x = calc.jnr_db;
h1 = plot(ax, x, calc.jammer_db, 'Color', p.red, 'LineWidth', 1.8);
h2 = plot(ax, x([1, end]), calc.leak_db * [1, 1], 'Color', p.green, 'LineWidth', 1.8);
h3 = plot(ax, x([1, end]), calc.loading_db * [1, 1], '--', 'Color', column_style('max_sinr', p.dark), 'LineWidth', 1.8);
open = calc.jammer_db > max(calc.leak_db, calc.loading_db);
if any(open)
    first = find(open, 1);
    patch(ax, [x(first), x(end), x(end), x(first)], [calc.loading_db, calc.loading_db, ...
          calc.jammer_db(end), calc.jammer_db(first)], p.window, 'EdgeColor', 'none', ...
          'FaceAlpha', 0.5, 'HandleVisibility', 'off');
end
hold(ax, 'off');
xlabel(ax, 'JNR per port (dB)');
ylabel(ax, 'dB over the noise floor');
legend(ax, [h1, h2, h3], {'jammer eigenvalue, N\cdotJNR', sprintf('signal cancellation level, \\epsilon N SNR (SNR %g dB)', ...
       calc.snr_db), sprintf('max SINR loading, 1 + L (L = %.3g)', calc.loading)}, 'Location', 'northwest');
grid(ax, 'on');
box(ax, 'on');
end

function plot_loss(ax, calc)
dark = is_dark(ax);
cla(ax);
hold(ax, 'on');
h1 = plot(ax, calc.jnr_db, calc.loss_max_sinr_db, 'Color', column_style('max_sinr', dark), 'LineWidth', 1.8);
h2 = plot(ax, calc.jnr_db, calc.loss_gap_mvdr_db, 'Color', column_style('gap_mvdr', dark), 'LineWidth', 1.8);
hold(ax, 'off');
ylim(ax, [0, max(3, min(25, max([calc.loss_max_sinr_db, calc.loss_gap_mvdr_db]) + 1))]);
xlabel(ax, 'JNR per port (dB)');
ylabel(ax, 'estimated loss to the oracle (dB)');
legend(ax, [h1, h2], {sprintf('max SINR at L = %.3g', calc.loading), 'gap MVDR (L = 1, no signal learned)'}, ...
       'Location', 'northeast');
title(ax, sprintf('SNR %g dB; a schematic (jammer in an average sidelobe), not a prediction', calc.snr_db), ...
      'FontWeight', 'normal', 'FontSize', 9);
grid(ax, 'on');
box(ax, 'on');
end

function plot_mc(ax, check)
% Each build's eps^2, the running average of the builds, the formula.
p = palette(ax);
db = @(x) 10 * log10(x);
n = numel(check.eps2_builds);
running = cumsum(check.eps2_builds) ./ (1:n);
cla(ax);
hold(ax, 'on');
h1 = plot(ax, 1:n, db(check.eps2_builds), 'o', 'Color', p.muted, 'MarkerFaceColor', p.muted, 'MarkerSize', 5);
h2 = plot(ax, 1:n, db(running), '-', 'Color', column_style('max_sinr', p.dark), 'LineWidth', 1.8);
h3 = plot(ax, [0.5, n + 0.5], db(check.eps2_formula) * [1, 1], '--', 'Color', column_style('oracle', p.dark), ...
          'LineWidth', 1.5);
hold(ax, 'off');
xlim(ax, [0.5, n + 0.5]);
values = [db(check.eps2_builds(:)); db(check.eps2_formula)];
span = max(max(values) - min(values), 1);
ylim(ax, [min(values) - 0.6 * span, max(values) + 0.1 * span]);   % room under the points for the legend
xlabel(ax, 'simulated builds');
ylabel(ax, sprintf('%s%s toward the signal (dB)', char(949), char(178)));
legend(ax, [h1, h2, h3], {'one build', 'average of the first k builds', 'the formula (sets L)'}, ...
       'Location', 'southeast');
title(ax, 'Monte-Carlo check: the builds against the formula', 'FontWeight', 'normal', ...
      'FontSize', 9);
grid(ax, 'on');
box(ax, 'on');
end

% ────────────────────────── JAMMER MAP ────────────────────────────

function text = map_mode_text(element_gain)
if strcmp(element_gain, 'real')
    text = ['To compare ARRAYS. SNR and JNR are what a 0 dBi antenna would receive there; each array adds its own ' ...
            'element gain toward the signal and the jammer.'];
else
    text = ['To compare ALGORITHMS, not arrays. SNR and JNR are per port, the same for every array and ' ...
            'direction: the element gain is divided out.'];
end
end

function [values, label, is_rate] = jammer_map_values(map, array_index, column, metric, reference)
A = map.arrays(array_index);
is_rate = strcmp(metric, 'rate');
if is_rate
    values = A.rate_mean(:, :, column);                % a preview is one packet: the mean is its rate
    label = 'rate (Mb/s)';
    return
end
if strcmp(reference, 'level')
    values = A.([metric, '_db'])(:, :, column);
    label = [upper(metric), ' (dB)'];
    return
end
values = A.(sprintf('gap_%s_%s', reference, metric))(:, :, column);
label = sprintf('loss to %s, %s (dB)', pick(strcmp(reference, 'oracle'), 'the oracle', 'no jammer'), upper(metric));
end

function limits = plot_jammer_map(ax, map, array_index, column, metric, reference, chosen)
% chosen: the colour scale's [min, max]; empty or absent for the automatic one.
LEVEL_SPAN_DB = [6, 30];                               % the automatic level scale's least and most
MARK = [0, 0.72, 1];                                   % seen on white, red and black alike
A = map.arrays(array_index);
[values, label, is_rate] = jammer_map_values(map, array_index, column, metric, reference);
if is_rate
    limits = [0, max(map.config.link.rate_table.rate_mbps)];
    colours = parula(256);
elseif strcmp(reference, 'level')
    % One scale for every array of the map, so arrays compare by colour: up
    % to the best level with no jammer, down to the methods' lowest outside
    % the sectors no method can null.
    top = -Inf;
    low = Inf;
    for other = map.arrays
        if isempty(other.methods)                      % cancelled before any direction
            continue
        end
        top = max([top; other.(sprintf('nojam_%s_db', metric))(:)]);
        outside = ~other.in_guard & ~(other.is_mirror_ambiguous & other.near_mirror);
        every = other.([metric, '_db'])(:, :, 1:end - 2);
        low = min([low; every(repmat(outside, 1, 1, size(every, 3)))]);
    end
    limits = [min(max(low, top - LEVEL_SPAN_DB(2)), top - LEVEL_SPAN_DB(1)), top];
    colours = parula(256);
else
    % The methods' largest loss (as the sweep's), outside the sectors no
    % method can null: there the loss is large whatever the method.
    outside = ~A.in_guard;
    if A.is_mirror_ambiguous
        outside = outside & ~A.near_mirror;
    end
    every = A.(sprintf('gap_%s_%s', reference, metric))(:, :, 1:end - 2);
    every = every(repmat(outside, 1, 1, size(every, 3)));
    limits = [0, min(30, max([6; every(:)]))];
    colours = flipud(hot(256));
end
if nargin >= 7 && ~isempty(chosen)
    limits = chosen;
end
step = map.config.jammer_map.step_deg;
phi0 = map.phi_deg(1);
cla(ax);
legend(ax, 'off');
picture = imagesc(ax, map.phi_deg, map.theta_deg, values);
picture.AlphaData = double(~isnan(values));            % a direction not computed: blank
set(ax, 'YDir', 'normal');
caxis(ax, limits);                                     % [MATLAB] caxis: clim is R2022a+
colormap(ax, colours);
bar = colorbar(ax);
bar.Label.String = label;
hold(ax, 'on');
marks = {map.signal_deg, '-', 'o'};
if A.is_mirror_ambiguous && abs(map.signal_deg(1) - 90) > A.guard_deg
    marks(end + 1, :) = {A.mirror_deg, ':', 'd'};
end
for k = 1:size(marks, 1)
    [theta, phi] = circle_on_sky(marks{k, 1}, A.guard_deg, phi0);
    plot(ax, phi, theta, marks{k, 2}, 'Color', MARK, 'LineWidth', 1.4, 'PickableParts', 'none');
    plot(ax, mod(marks{k, 1}(2) - phi0, 360) + phi0, marks{k, 1}(1), marks{k, 3}, 'Color', MARK, ...
         'MarkerSize', 9, 'LineWidth', 2, 'PickableParts', 'none', 'Clipping', 'off');
end
hold(ax, 'off');
xlim(ax, [map.phi_deg(1) - step / 2, map.phi_deg(end) + step / 2]);
ylim(ax, [map.theta_deg(1) - step / 2, map.theta_deg(end) + step / 2]);
xlabel(ax, '\phi_j (deg)');
ylabel(ax, '\theta_j (deg)');
[~, name] = column_style(A.methods{column});
title(ax, [name, ' (preview)'], 'FontWeight', 'normal');
end

function [theta, phi] = circle_on_sky(centre, radius_deg, phi0)
% The directions radius_deg from centre (theta, phi in degrees), as a line
% on the theta-phi map: phi in [phi0, phi0 + 360), broken where it wraps.
u = [sind(centre(1)) * cosd(centre(2)), sind(centre(1)) * sind(centre(2)), cosd(centre(1))];
if abs(u(3)) < 0.9
    other = [0, 0, 1];
else
    other = [1, 0, 0];
end
e1 = cross(u, other);
e1 = e1 / norm(e1);
e2 = cross(u, e1);
alpha = linspace(0, 360, 721).';
p = cosd(radius_deg) * u + sind(radius_deg) * (cosd(alpha) * e1 + sind(alpha) * e2);
theta = acosd(max(-1, min(1, p(:, 3))));
phi = mod(atan2d(p(:, 2), p(:, 1)) - phi0, 360) + phi0;
jumps = find(abs(diff(phi)) > 180);
for k = numel(jumps):-1:1                              % a gap where the line wraps around phi
    theta = [theta(1:jumps(k)); NaN; theta(jumps(k) + 1:end)];
    phi = [phi(1:jumps(k)); NaN; phi(jumps(k) + 1:end)];
end
end
