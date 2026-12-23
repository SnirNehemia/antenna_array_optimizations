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
%   GUI_PLOTS('beam_map', ax, model, weights, pair, title_text)
%       The adapted pattern |w' e(theta, phi)|^2 at the carrier, dB from its
%       maximum, signal (o) and jammer (x) marked.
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
%   limits = GUI_PLOTS('jammer_map', ax, map, array_index, column, metric, reference[, chosen])
%       One column's loss (or rate) at every jammer direction of a map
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
%       The loading window against the JNR: signal leak, loading, jammer.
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
    case 'beam_map'
        plot_beam_map(ax, varargin{:});
    case 'cut'
        plot_cut(ax, varargin{:});
    case 'heatmap'
        varargout{1} = plot_heatmap(ax, varargin{:});
    case 'jammer_map'
        varargout{1} = plot_jammer_map(ax, varargin{:});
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
labels{end + 1} = 'jammer on, share of the packet';
if any(result.gap_jammed_share(run_index, :))
    handles(end + 1) = stairs(ax, t_ms, result.gap_jammed_share(run_index, :), ':', 'Color', p.red, ...
                              'LineWidth', 1.2);
    labels{end + 1} = 'jammer on, share of the gap';
end
if ~isempty(result.info)
    info = result.info(run_index);
    on_ms = find(info.f1_switched);
    if ~isempty(on_ms)
        handles(end + 1) = plot(ax, t_ms(on_ms), 1.1 * ones(size(on_ms)), 'v', 'Color', column_style('max_sinr', p.dark), ...
                                'MarkerFaceColor', column_style('max_sinr', p.dark), 'MarkerSize', 5);
        labels{end + 1} = 'gap MVDR on max SINR (per-packet check)';
    end
    suspect = find(info.suspicious);
    if ~isempty(suspect)
        handles(end + 1) = plot(ax, t_ms(suspect), 1.2 * ones(size(suspect)), 's', 'Color', p.muted, ...
                                'MarkerSize', 4);
        labels{end + 1} = 'suspicious packet: learned from the head only';
    end
end
hold(ax, 'off');
xlim(ax, [0, t_ms(end)]);
ylim(ax, [-0.05, 1.3]);
yticks(ax, [0, 0.5, 1]);
xlabel(ax, 'time (ms)');
ylabel(ax, 'share');
legend(ax, handles, labels, 'Location', 'eastoutside');
grid(ax, 'on');
box(ax, 'on');
end

function pattern_db = adapted_pattern(model, weights)
% |w' e(theta, phi)|^2 at the carrier, dB from its maximum.
gain = abs(reshape(sum(conj(weights(:)) .* model.element_patterns, 1), ...
                   numel(model.theta_deg), numel(model.phi_deg))) .^ 2;
pattern_db = 10 * log10(gain / max(gain(:)) + 1e-12);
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
legend(ax, [h1, h2, h3], {'jammer eigenvalue, N\cdotJNR', sprintf('signal leak, \\epsilon N SNR (SNR %g dB)', ...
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

function [values, label, is_rate] = jammer_map_values(map, array_index, column, metric, reference)
A = map.arrays(array_index);
is_rate = strcmp(metric, 'rate');
if is_rate
    values = A.rate_mean(:, :, column);                % a preview is one packet: the mean is its rate
    label = 'rate (Mb/s)';
    return
end
values = A.(sprintf('gap_%s_%s', reference, metric))(:, :, column);
label = sprintf('loss to %s, %s (dB)', pick(strcmp(reference, 'oracle'), 'the oracle', 'no jammer'), upper(metric));
end

function limits = plot_jammer_map(ax, map, array_index, column, metric, reference, chosen)
% chosen: the colour scale's [min, max]; empty or absent for the automatic one.
MARK = [0, 0.72, 1];                                   % seen on white, red and black alike
A = map.arrays(array_index);
[values, label, is_rate] = jammer_map_values(map, array_index, column, metric, reference);
if is_rate
    limits = [0, max(map.config.link.rate_table.rate_mbps)];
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
