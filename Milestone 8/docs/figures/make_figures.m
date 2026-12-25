function make_figures(examples_folder, with_app)
% ══════════════════════════════════════════════════════════════════
% MAKE_FIGURES
% Every figure of the description pages, drawn from the source and the
% example arrays, into this folder.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (docs)
% ══════════════════════════════════════════════════════════════════
%
%   MAKE_FIGURES                     % the examples beside the package
%   MAKE_FIGURES(examples_folder)    % another folder of example configs
%   MAKE_FIGURES(examples_folder, false)   % the plots only, not the app
%
%   gap_buffer.png        gap MVDR's detector on one buffer of a run
%   max_sinr_window.png   the loading window and the estimated loss
%   max_sinr_loading.png  the exact loss against the loading
%   sim_timeline.png      gaps, packets and a pulsed jammer on one clock
%   sim_spectra.png       the three steady jammer spectra against the subcarriers
%   sim_chirp.png         two chirps' frequency over time against the channel
%   gui_*.png             the app's five tabs, a run in progress, and the single run's weights
%                         and summary table (R2020b or newer: exportapp), in the app's
%                         default theme (dark from R2025a)
%   plot_*.png            each of the app's plots on its own, in the light
%                         theme, for the "Reading the figures" page: packets,
%                         strip, beam_map, beam_cut, window, loss, mc,
%                         sweep_gap, sweep_max, map_gap, map_oracle (the
%                         normalised jammer map's loss to no jammer, MER),
%                         map_level_1, map_level_2 (gap MVDR's MER on the
%                         real-gain map of both CST arrays, one scale),
%                         weights_amplitude, weights_phase, weights_dials, weights_tiles,
%                         spectrogram_jammer, spectrogram_received, spectrogram_after
%
%   Uses irregular_array_4.yaml from the examples folder, and
%   patchs_with_monopoles.yaml for the maps of two arrays. About four minutes,
%   plus two minutes for the app screenshots.

here = fileparts(mfilename('fullpath'));
source = fullfile(here, '..', '..', 'source');
if exist(source, 'dir')                                  % else the source must be on the path
    addpath(genpath(source));
end
if nargin < 1 || isempty(examples_folder)
    examples_folder = fullfile(here, '..', '..', 'examples');
end
if nargin < 2
    with_app = true;
end
config_path = fullfile(examples_folder, 'irregular_array_4.yaml');
raw = read_config(config_path);
cfg = validate_config(raw, examples_folder);
model = array_load(cfg.arrays(1), cfg.carrier_hz);

figure_gap_buffer(raw, examples_folder, model, here);
figure_window(cfg, model, here);
figure_loading(cfg, model, here);
figure_timeline(raw, examples_folder, model, here);
figure_spectra(cfg, here);
figure_chirp(cfg, here);
figure_map_arrays(raw, examples_folder, here);
if ~with_app
    return
elseif ~verLessThan('matlab', '9.9')                   % [MATLAB] exportapp: R2020b+
    figure_app(raw, examples_folder, here);
    figure_weights(raw, examples_folder, here);
    figure_elements(raw, examples_folder, here);
    figure_run(raw, examples_folder, here);
else
    fprintf('make_figures: the app screenshots need R2020b or newer (exportapp); skipped.\n');
end
end

% ════════════════════════════════════════════════════════════════════
% GAP MVDR
% ════════════════════════════════════════════════════════════════════

function figure_gap_buffer(raw, folder, model, out)
% One buffer of a run with a pulsed jammer: block powers at the previous
% gap weights, the quiet decision, and what the buffer held.
raw.jammer.period_us = 100;
raw.jammer.duty = 0.5;
raw.jammer.phase_us = 0;
raw.power.snr_port_db = 20;
raw.power.jnr_port_db = 20;
cfg = validate_config(raw, folder);
pair = [cfg.geometry.signal, cfg.geometry.jammer];
truth = hardware_build(model, cfg.hardware, cfg.hardware.build_seeds(1));
profile = array_profile(model, pair(1), pair(2));
loading = bench_loading(cfg, model, profile, cfg.loading.snr_top_db);
params = bench_params(cfg, pair, loading);
link = link_timeline(cfg, model, truth, pair, cfg.run.seeds(1));
state = gap_mvdr_init(model, params.gap_mvdr);
G = link.gap_samples;
block = params.gap_mvdr.block_samples;
for k = 1:cfg.run.n_steps
    step = link.next();
    previous = state.previous;
    [~, state, info] = gap_mvdr_step(state, step.buffer, model, params.gap_mvdr);
    jammed = [step.gap_mask, step.packet_mask];
    % a settled buffer whose jammer covers the end of the gap and part of the packet
    if k > cfg.run.settle_packets && jammed(1) == 0 && any(jammed(1:G)) && any(step.packet_mask) && ~all(step.packet_mask)
        break
    end
end
n = size(step.buffer, 2);
n_blocks = n / block;
output = abs(previous' * step.buffer) .^ 2;
power = mean(reshape(output, block, n_blocks), 1);
level = 10 * log10(power / min(power));
t_us = ((1:n_blocks) - 0.5) * block / 20;

fig = new_figure([100, 100, 900, 460]);
top = subplot(2, 1, 1);
hold(top, 'on');
head = params.gap_mvdr.min_idle_samples / 20;
patch(top, [0, head, head, 0], [0, 0, 1, 1] * (max(level) + 3), [0.93, 0.93, 0.85], 'EdgeColor', 'none');
quiet = info.quiet;
bar(top, t_us(quiet), level(quiet), 1, 'FaceColor', [0.00, 0.45, 0.70], 'EdgeColor', 'w');
bar(top, t_us(~quiet), level(~quiet), 1, 'FaceColor', [0.65, 0.65, 0.65], 'EdgeColor', 'w');
plot(top, [0, n / 20], [1, 1] * params.gap_mvdr.quiet_threshold_db, 'k--');
legend(top, {'head (always learned)', 'quiet block', 'busy block', '3 dB threshold'}, 'Location', 'eastoutside');
ylabel(top, 'block power over the quietest (dB)');
xlim(top, [0, n / 20]);
ylim(top, [0, max(level) + 3]);
title(top, sprintf('Packet %d: the output of the previous gap weights, block by block (4 us)', k), ...
      'FontWeight', 'normal');
box(top, 'on');
bottom = subplot(2, 1, 2);
hold(bottom, 'on');
draw_runs(bottom, [false(1, G), true(1, n - G)], 1.1, 0.8, [0.30, 0.60, 0.30]);
draw_runs(bottom, logical(jammed), 0, 0.8, [0.80, 0.15, 0.15]);
set(bottom, 'YTick', [0.4, 1.5], 'YTickLabel', {'jammer on', 'packet (signal)'});
xlim(bottom, [0, n / 20]);
ylim(bottom, [-0.1, 2.0]);
xlabel(bottom, 'time in the buffer (us)');
title(bottom, 'What the buffer held (the simulator''s truth; the method is not told)', 'FontWeight', 'normal');
legend(bottom, 'off');
bottom.Position([1, 3]) = top.Position([1, 3]);         % the same time axis as the panel above
box(bottom, 'on');
save_figure(fig, fullfile(out, 'gap_buffer.png'));
end

% ════════════════════════════════════════════════════════════════════
% MAX SINR
% ════════════════════════════════════════════════════════════════════

function figure_window(cfg, model, out)
calc = loading_calculator(model, cfg.geometry.signal, cfg.loading.assumed, 20, 20, -10:0.5:60);
fig = new_figure([100, 100, 900, 640]);
gui_plots('window', subplot(2, 1, 1), calc);
gui_plots('loss', subplot(2, 1, 2), calc);
save_figure(fig, fullfile(out, 'max_sinr_window.png'));
end

function figure_loading(cfg, model, out)
% The exact narrowband loss against the loading, one hardware build.
pair = [cfg.geometry.signal, cfg.geometry.jammer];
truth = hardware_build(model, cfg.hardware, cfg.hardware.build_seeds(1));
e_s = steering(model, pair(1), pair(2));
t_s = steering(truth, pair(1), pair(2));
t_j = steering(truth, pair(3), pair(4));
profile = array_profile(model, pair(1), pair(2));
loadings = logspace(-1, 4, 300);
snrs = [5, 20];
jnrs = [10, 40];
colours = [0.00, 0.45, 0.70; 0.84, 0.37, 0.00];
fig = new_figure([100, 100, 900, 380]);
for j = 1:numel(jnrs)
    ax = subplot(1, 2, j);
    hold(ax, 'on');
    names = cell(1, 0);
    for i = 1:numel(snrs)
        [p_s, p_j] = link_powers(model, pair, snrs(i), jnrs(j));
        interference = p_j * (t_j * t_j') + eye(numel(e_s));
        R = p_s * (t_s * t_s') + interference;
        floor_power = noise_floor(R);
        best = real(p_s * (t_s' * (interference \ t_s)));
        loss = zeros(size(loadings));
        for k = 1:numel(loadings)
            w = (R + loadings(k) * floor_power * eye(numel(e_s))) \ e_s;
            loss(k) = 10 * log10(best / (p_s * abs(w' * t_s) ^ 2 / real(w' * interference * w)));
        end
        semilogx(ax, loadings, loss, '-', 'Color', colours(i, :), 'LineWidth', 1.6);
        rule = loading_rule(model.n_elements, profile.element_spread, cfg.loading.assumed, snrs(i));
        at_rule = interp1(log10(loadings), loss, log10(rule));
        plot(ax, rule, at_rule, 'o', 'MarkerFaceColor', colours(i, :), 'MarkerEdgeColor', 'k', ...
             'HandleVisibility', 'off');
        names{end + 1} = sprintf('SNR %d dB (rule L = %.3g)', snrs(i), rule); %#ok<AGROW>
    end
    set(ax, 'XScale', 'log');
    xlim(ax, [loadings(1), loadings(end)]);
    grid(ax, 'on');
    xlabel(ax, 'loading L (noise floors)');
    ylabel(ax, 'loss to the oracle (dB)');
    title(ax, sprintf('JNR %d dB', jnrs(j)), 'FontWeight', 'normal');
    legend(ax, names, 'Location', 'north');
    ylim(ax, [0, 20]);
end
save_figure(fig, fullfile(out, 'max_sinr_loading.png'));
end

% ════════════════════════════════════════════════════════════════════
% SIMULATOR
% ════════════════════════════════════════════════════════════════════

function figure_timeline(raw, folder, model, out)
raw.jammer.period_us = 100;
raw.jammer.duty = 0.5;
raw.jammer.phase_us = 30;
cfg = validate_config(raw, folder);
pair = [cfg.geometry.signal, cfg.geometry.jammer];
link = link_timeline(cfg, model, model, pair, cfg.run.seeds(1));
G = link.gap_samples;
P = link.packet_samples;
fig = new_figure([100, 100, 900, 230]);
ax = axes(fig);
hold(ax, 'on');
for k = 1:4
    [gap_mask, packet_mask] = link.masks(k);
    start = (k - 1) * (G + P);
    patch(ax, ([start, start + G, start + G, start]) / 20, [0, 0, 1, 1], [0.85, 0.85, 0.85], 'EdgeColor', 'none');
    patch(ax, ([start + G, start + G + P, start + G + P, start + G]) / 20, [0, 0, 1, 1], [0.35, 0.55, 0.80], ...
          'EdgeColor', 'none');
    t = (start + (0:G + P - 1)) / 20;
    plot(ax, t, 1.25 + 0.6 * [gap_mask, packet_mask], 'Color', [0.80, 0.15, 0.15], 'LineWidth', 1.5);
    text(ax, (start + G / 2) / 20, 0.5, 'gap', 'HorizontalAlignment', 'center', 'FontSize', 8);
    text(ax, (start + G + P / 2) / 20, 0.5, sprintf('packet %d', k), 'HorizontalAlignment', 'center', ...
         'Color', 'w');
end
set(ax, 'YTick', [0.5, 1.55], 'YTickLabel', {'link', 'jammer'});
xlim(ax, [0, 4 * (G + P) / 20]);
ylim(ax, [-0.1, 2.05]);
xlabel(ax, 'time (us)');
title(ax, 'Gap 16 us, packet 88 us; jammer pulsed every 100 us, duty 0.5', 'FontWeight', 'normal');
box(ax, 'on');
save_figure(fig, fullfile(out, 'sim_timeline.png'));
end

function figure_spectra(cfg, out)
ofdm = ofdm_numerology(cfg.link);
cases = {'cw', 3.28125e6, 'CW tone at +3.28 MHz (between subcarriers)'; ...
         'partial_band', [-2.5e6, 2.5e6], 'partial band [-2.5, +2.5] MHz'; ...
         'barrage', [], 'barrage (the whole 20 MHz)'};
fig = new_figure([100, 100, 900, 420]);
edge = max(abs(ofdm.used_bins)) * ofdm.subcarrier_spacing_hz / 1e6;
for c = 1:size(cases, 1)
    ax = subplot(3, 1, c);
    hold(ax, 'on');
    patch(ax, [-edge, edge, edge, -edge], [0, 0, 1.2, 1.2], [0.90, 0.93, 0.98], 'EdgeColor', 'none');
    f_sub = ofdm.used_bins * ofdm.subcarrier_spacing_hz / 1e6;
    plot(ax, [f_sub, f_sub].', repmat([0; 0.25], 1, numel(f_sub)), 'Color', [0.55, 0.65, 0.85]);
    [line_hz, line_power] = jammer_lines(cases{c, 1}, cases{c, 2}, 1, ofdm);
    stem(ax, line_hz / 1e6, line_power / max(line_power), 'Color', [0.80, 0.15, 0.15], 'Marker', 'none', ...
         'LineWidth', 1);
    xlim(ax, [-10, 10]);
    ylim(ax, [0, 1.2]);
    set(ax, 'YTick', []);
    title(ax, sprintf('%s: %d line(s), equal power', cases{c, 3}, numel(line_hz)), 'FontWeight', 'normal');
    box(ax, 'on');
end
xlabel(ax, 'offset from the carrier (MHz); shaded: the 52 used subcarriers');
save_figure(fig, fullfile(out, 'sim_spectra.png'));
end

function figure_chirp(cfg, out)
% The tone's offset from the carrier over time, for two chirps.
fs = cfg.link.sample_rate_hz;
half = fs / 2e6;
index = 0:0.25:60 * fs / 1e6;
cases = {20, 9, 'the typical chirp: 20 MHz in 9 us'; 60, 27, 'wider than the channel: 60 MHz in 27 us'};
fig = new_figure([100, 100, 900, 400]);
for c = 1:2
    ax = subplot(2, 1, c);
    hold(ax, 'on');
    width = cases{c, 1};
    chirp = struct('band_hz', 1e6 * width * [-0.5, 0.5], 'period_samples', cases{c, 2} * fs / 1e6, ...
                   'start_sample', 0, 'start_phase_rad', 0);
    [~, inside, frequency_hz] = chirp_waveform(index, chirp, fs);
    patch(ax, [0, 60, 60, 0], half * [-1, -1, 1, 1], [0.90, 0.93, 0.98], 'EdgeColor', 'none');
    all_of_it = frequency_hz / 1e6;
    all_of_it([diff(frequency_hz) < 0, false]) = NaN;             % no line for the jump back
    received = all_of_it;
    received(~inside) = NaN;
    plot(ax, index / fs * 1e6, all_of_it, ':', 'Color', [0.55, 0.55, 0.55], 'LineWidth', 1.2);
    plot(ax, index / fs * 1e6, received, '-', 'Color', [0.80, 0.15, 0.15], 'LineWidth', 2);
    xlim(ax, [0, 60]);
    ylim(ax, [-32, 32]);
    ylabel(ax, 'offset (MHz)');
    title(ax, cases{c, 3}, 'FontWeight', 'normal');
    box(ax, 'on');
end
xlabel(ax, 'time (us); shaded: the 20 MHz channel; solid: received, dotted: outside the channel');
save_figure(fig, fullfile(out, 'sim_chirp.png'));
end

% ════════════════════════════════════════════════════════════════════
% THE JAMMER MAP OF TWO ARRAYS
% ════════════════════════════════════════════════════════════════════

function figure_map_arrays(raw, folder, out)
% Gap MVDR's MER at every jammer direction, real element gain: the two CST
% arrays on one colour scale, and their summary printed.
other = read_config(fullfile(folder, 'patchs_with_monopoles.yaml'));
raw.arrays = [raw.arrays(:); other.arrays(:)];
raw.jammer_map.element_gain = 'real';
[cfg, warnings] = validate_config(raw, folder);
models = arrayfun(@(a) array_load(a, cfg.carrier_hz), cfg.arrays, 'UniformOutput', false);
map = bench_jammer_map(cfg, warnings, models, []);
for a = 1:numel(models)
    fig = new_figure([100, 100, 820, 440]);
    ax = axes(fig);
    gui_plots('jammer_map', ax, map, a, 1, 'mer', 'level');
    title(ax, sprintf('gap MVDR, %s (preview)', map.arrays(a).name), 'FontWeight', 'normal', 'Interpreter', 'none');
    save_figure(fig, fullfile(out, sprintf('plot_map_level_%d.png', a)));
end
disp(bench_map_table(map, 'mer', 'level', false));
end

% ════════════════════════════════════════════════════════════════════
% THE APP
% ════════════════════════════════════════════════════════════════════

function figure_app(raw, folder, out)
% The five tabs, after a check, a calculation, a single run with a pulsed
% jammer, a preview sweep and a jammer map. The configuration is written beside the
% examples, so the array table shows their relative folders. Two windows,
% three pictures each: exportapp takes a window's renderer to 3-4 GB, and
% a fourth picture in one window can end it.
raw.jammer.period_us = 1000;
raw.jammer.duty = 0.3;
raw.jammer.phase_us = 'random';
config = fullfile(folder, 'not_my_jam_figures.yaml');
write_config(raw, config, folder);
cleanup = onCleanup(@() delete(config));

app = open_app(config);
closer = onCleanup(@() delete(app.fig));
app.test_do('section', 'jammer', true);
drawnow;
app.test_do('check_geometry');
app.test_do('compute');
app.test_do('single_run');
app.test_do('mc');
picture_of_tab(app, 1, fullfile(out, 'gui_setup.png'));
picture_of_tab(app, 2, fullfile(out, 'gui_calc.png'));
picture_of_tab(app, 3, fullfile(out, 'gui_single.png'));
t = app.test_access();                                     % its results outlive the window
clear closer;

app = open_app(config);
closer = onCleanup(@() delete(app.fig)); %#ok<NASGU>
app.test_do('single_run');
app.test_do('sweep', 'preview');
app.test_do('edit', {'jammer_map', 'element_gain'}, 'normalised');   % the loss pictures: to compare algorithms
app.test_do('map');
normalised_map = app.test_access().map_result;
app.test_do('edit', {'jammer_map', 'element_gain'}, 'real');
app.test_do('map');
picture_of_tab(app, 4, fullfile(out, 'gui_sweep.png'));
picture_of_tab(app, 5, fullfile(out, 'gui_map.png'));
app.test_do('view', 'Summary table');
picture_of_tab(app, 3, fullfile(out, 'gui_single_table.png'));
second = app.test_access();
t.sweep_result = second.sweep_result;
t.map_result = normalised_map;
% Each plot on its own, light, for the "Reading the figures" page: the
% app's results drawn by the app's own plotting function.
r = t.single_result;
w = r.weights(:, 60, strcmp(r.methods, 'gap_mvdr'));
label = sprintf('gap MVDR, packet 60, seed %d', r.seeds(1));
plots = {'packets', [900, 380], @(ax) gui_plots('packets', ax, r, 1, 'mer'); ...
         'strip', [900, 230], @(ax) gui_plots('strip', ax, r, 1); ...
         'beam_map', [780, 430], @(ax) gui_plots('beam_map', ax, t.single_model, w, r.pair, label); ...
         'beam_cut', [780, 430], @(ax) gui_plots('cut', ax, t.single_model, w, r.pair, 'phi', r.pair(4), ...
                                                 label, 'gap_mvdr'); ...
         'window', [780, 400], @(ax) gui_plots('window', ax, t.calc); ...
         'loss', [780, 360], @(ax) gui_plots('loss', ax, t.calc); ...
         'mc', [620, 380], @(ax) gui_plots('mc', ax, t.calc_mc); ...
         'sweep_gap', [600, 500], @(ax) gui_plots('heatmap', ax, t.sweep_result, 1, 1, 'mer', 'oracle', 'mean'); ...
         'sweep_max', [600, 500], @(ax) gui_plots('heatmap', ax, t.sweep_result, 1, 2, 'mer', 'oracle', 'mean'); ...
         'map_gap', [820, 440], @(ax) gui_plots('jammer_map', ax, t.map_result, 1, 1, 'mer', 'nojam'); ...
         'map_oracle', [820, 440], @(ax) gui_plots('jammer_map', ax, t.map_result, 1, 3, 'mer', 'nojam')};   % the methods' scale
for k = 1:size(plots, 1)
    fig = new_figure([100, 100, plots{k, 2}]);
    plots{k, 3}(axes(fig));
    save_figure(fig, fullfile(out, ['plot_', plots{k, 1}, '.png']));
end
end

function figure_weights(raw, folder, out)
% The player and the weights, on a run whose jammer switches on after the
% settle. In a window of its own: exportapp takes the window's renderer to
% 3-4 GB, and a sixth picture in one window can end it.
raw.jammer.on_us = 5000;
config = fullfile(folder, 'not_my_jam_figures.yaml');
write_config(raw, config, folder);
cleanup = onCleanup(@() delete(config));
app = NotMyJamApp(config, 'test', true);
closer = onCleanup(@() delete(app.fig));
app.fig.Position = [20, 20, 1360, 860];
drawnow;
app.test_do('single_run');
tabs = app.test_access().tabs;
tabs.SelectedTab = tabs.Children(3);
app.test_do('view', 'Weights');
drawnow;
pause(1);
exportapp(app.fig, fullfile(out, 'gui_single_weights.png'));
r = app.test_access().single_result;
w = r.weights(:, :, strcmp(r.methods, 'gap_mvdr'), 1);
for quantity = {'amplitude', 'phase'}
    fig = new_figure([100, 100, 900, 320]);
    ax = axes(fig);
    gui_plots('weights_at', ax, gui_plots('weights', ax, r, w, quantity{1}), find(r.jammed_share(1, :) > 0, 1));
    save_figure(fig, fullfile(out, ['plot_weights_', quantity{1}, '.png']));
end
end

function figure_elements(raw, folder, out)
% A chirp that switches on after the settle, at packet 60: the spectrograms,
% the dials and the tiles, in the app and on their own. Its own window, as
% figure_weights.
PACKET = 60;
j = raw.jammer;
[j.spectrum, j.cw_offset_mhz, j.chirp_width_mhz, j.chirp_period_us, j.on_us] = deal('chirp', [], 20, 9, 5000);
raw.jammer = j;
config = fullfile(folder, 'not_my_jam_figures.yaml');
write_config(raw, config, folder);
cleanup = onCleanup(@() delete(config));
app = NotMyJamApp(config, 'test', true);
closer = onCleanup(@() delete(app.fig));
app.fig.Position = [20, 20, 1360, 860];
drawnow;
app.test_do('single_run');
t = app.test_access();
t.tabs.SelectedTab = t.tabs.Children(3);
app.test_do('view', 'Weights');
app.test_do('left_plot', 'spectrogram: received at element 1', 'the packet shown');
for view = {'dials', 'gap MVDR'; 'tiles', 'max SINR'}.'
    app.test_do('weight_view', [view{1}, ': the packet shown']);
    app.test_do('beam', view{2}, PACKET);
    drawnow;
    pause(1);
    app.test_do('step', 0);                              % drawn for the space it has now
    drawnow;
    exportapp(app.fig, fullfile(out, ['gui_single_', view{1}, '.png']));
end
r = t.single_result;
SIZE = [620, 400];
for form = {'dials', 'tiles'}
    fig = new_figure([100, 100, SIZE + [20, 60]]);
    ax = axes(fig, 'Units', 'pixels', 'Position', [10, 6, SIZE]);
    player = gui_plots('elements', ax, form{1}, r.weights(:, :, 2, 1), r.oracle_weights(:, :, 1), 'max_sinr', SIZE);
    gui_plots('elements_at', ax, player, PACKET, sprintf('max SINR, packet %d', PACKET));
    save_figure(fig, fullfile(out, ['plot_weights_', form{1}, '.png']));
end
s = app.test_access().left.signals;
signals = {'jammer', s.jammer, 'the jammer alone, at element 1'; ...
           'received', s.received, 'received at element 1: signal, jammer and noise'; ...
           'after', s.outputs(1, :), 'after gap MVDR: the array''s output'};
range = (PACKET - 1) * s.step_samples + [1, s.step_samples];
for k = 1:size(signals, 1)
    fig = new_figure([100, 100, 900, 300]);
    gui_plots('spectrogram', axes(fig), spectrogram_db(signals{k, 2}, s.sample_rate_hz, 'fine', range), s.limits_db, ...
              sprintf('packet %d and its gap: %s', PACKET, signals{k, 3}), 'us', s.gap_samples / s.sample_rate_hz * 1e6);
    save_figure(fig, fullfile(out, ['plot_spectrogram_', signals{k, 1}, '.png']));
end
end

function figure_run(raw, folder, out)
% The window while a jammer map runs: the bar at the top, the last single
% run still open.
config = fullfile(folder, 'not_my_jam_figures.yaml');
write_config(raw, config, folder);
cleanup = onCleanup(@() delete(config));
app = NotMyJamApp(config, 'test', true);
closer = onCleanup(@() delete(app.fig));
app.fig.Position = [20, 20, 1360, 860];
drawnow;
app.test_do('single_run');
tabs = app.test_access().tabs;
tabs.SelectedTab = tabs.Children(3);
taken = containers.Map({'done'}, {false});
app.test_do('during', @(a) picture_at(a, taken, 0.35, fullfile(out, 'gui_run.png')));
app.test_do('map');
end

function app = open_app(config)
% The app on this configuration, in the size of the pages' pictures.
app = NotMyJamApp(config, 'test', true);                 % the default window, not a remembered one
app.fig.Position = [20, 20, 1360, 860];
drawnow;
end

function picture_of_tab(app, k, file)
if exist('gcp', 'file')                                  % the runs are done: the pool's memory (2 GB) for the renderer
    delete(gcp('nocreate'));
end
tabs = app.test_access().tabs;
tabs.SelectedTab = tabs.Children(k);
drawnow;
pause(1);
exportapp(app.fig, file);                                % [MATLAB] exportapp: R2020b+
end

function picture_at(app, taken, share, file)
% One picture, once the run has done this share of its jobs; then cancel.
counts = sscanf(regexprep(app.test_access().run_text, '^.*: ', ''), '%d of %d');
if ~taken('done') && numel(counts) == 2 && counts(1) >= share * counts(2)
    taken('done') = true;
    drawnow;
    exportapp(app.fig, file);
    app.test_do('cancel');
end
end

function fig = new_figure(position)
fig = figure('Visible', 'off', 'Color', 'w', 'Position', position);
if isprop(fig, 'Theme')                                    % [MATLAB] themes: R2025a+; drawn for light
    fig.Theme = 'light';
end
end

function draw_runs(ax, mask, y0, height, colour)
% One rectangle per run of true samples (20 samples per us).
edges = diff([false, mask(:).', false]);
starts = find(edges == 1) - 1;
stops = find(edges == -1) - 1;
for k = 1:numel(starts)
    x = [starts(k), stops(k), stops(k), starts(k)] / 20;
    patch(ax, x, y0 + [0, 0, height, height], colour, 'EdgeColor', 'none');
end
end

function save_figure(fig, file)
exportgraphics(fig, file, 'Resolution', 130);                % [MATLAB] exportgraphics: R2020a+
close(fig);
end
