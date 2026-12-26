function export_html(result, file_path, model, raw_config, limits)
% ══════════════════════════════════════════════════════════════════
% EXPORT_HTML
% A single run or a sweep as one self-contained HTML page: the summary,
% the warnings, the plots (embedded PNG) and the configuration. Opens
% offline.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   EXPORT_HTML(result, file_path, model, raw_config)          % a single run
%   EXPORT_HTML(sweep, file_path, [], raw_config, limits)      % a sweep
%   EXPORT_HTML(map, file_path, [], raw_config, limits)        % a jammer map
%
%   Inputs:
%       result     : struct from bench_single, bench_sweep or bench_jammer_map.
%       file_path  : the .html to write.
%       model      : the array (array_load), for the beam display; [] for
%                    a sweep.
%       raw_config : the configuration the run used, as read_config returns
%                    it (the page shows it as the YAML file); [] when it is
%                    not known (a sweep loaded from a file).
%       limits     : a sweep's (or map's) colour scales, struct with fields dB and Mbps,
%                    each [min, max] or [] for the automatic scale.

if isfield(result, 'weights_sr')
    write_page(file_path, map_page(result, raw_config, limits));
    return
end
if isfield(result, 'arrays')
    write_page(file_path, sweep_page(result, raw_config, limits));
    return
end
FIGURE_SIZE = [900, 380];

pair = result.pair;
title_text = sprintf('not_my_jam single run: %s, SNR %g dB, JNR %g dB %s', result.array, ...
                     result.config.power.snr_port_db, result.config.power.jnr_port_db, ...
                     power_reference(result.config).where);
images = {};
images{end + 1} = {'Per-packet MER, first seed', picture(@(ax) gui_plots('packets', ax, result, 1, 'mer'), FIGURE_SIZE)};
images{end + 1} = {'Per-packet output SINR, first seed', picture(@(ax) gui_plots('packets', ax, result, 1, 'sinr'), ...
                   FIGURE_SIZE)};
images{end + 1} = {'The jammer and gap MVDR''s decisions, first seed', ...
                   picture(@(ax) gui_plots('strip', ax, result, 1), [900, 260])};
for c = 1:size(result.weights, 3)
    w = result.weights(:, :, c, 1);
    name = gui_plots('label', result.methods{c});
    for quantity = {'amplitude', 'phase'}
        images{end + 1} = {sprintf('%s: the %s each element is set to, first seed', name, quantity{1}), ...
            picture(@(ax) gui_plots('weights', ax, result, w, quantity{1}), [900, 300])}; %#ok<AGROW>
    end
end
last = size(result.weights, 2);
for c = 1:size(result.weights, 3)
    w = result.weights(:, last, c, 1);
    name = gui_plots('label', result.methods{c});
    images{end + 1} = {sprintf('%s: adapted pattern at the last packet (o signal, x jammer)', name), ...
        picture(@(ax) gui_plots('beam_map', ax, model, w, pair, name), FIGURE_SIZE)}; %#ok<AGROW>
    images{end + 1} = {sprintf('%s: the cut at constant theta through the jammer', name), ...
        picture(@(ax) gui_plots('cut', ax, model, w, pair, 'theta', pair(3), name, result.methods{c}), ...
                FIGURE_SIZE)}; %#ok<AGROW>
end

html = opening(title_text);
if ~result.validated
    html{end + 1} = '<p class="warn">Advanced values outside the validated settings: see the configuration.</p>';
end
for k = 1:numel(result.warnings)
    html{end + 1} = ['<p class="warn">', escape(result.warnings{k}), '</p>']; %#ok<AGROW>
end
html{end + 1} = '<h2>Summary</h2>';
html{end + 1} = sprintf(['<p>%d runs (seeds %s), %d packets each, the first %d not scored. Signal (%g, %g) deg, ' ...
    'jammer (%g, %g) deg: %.1f deg apart, guard sector %.1f deg. Max SINR loading L = %.4g (%s).</p>'], ...
    result.summary.n_runs, mat2str(result.seeds), numel(result.scored), sum(~result.scored), pair, ...
    result.profile.separation_deg, result.profile.guard_deg, result.loading, result.loading_detail.source);
html{end + 1} = levels_line(result.config, sprintf(' Toward the signal %s has a mean element gain of %.1f dBi and an array gain of %.1f dBi.', ...
    escape(result.array), result.profile.element_gain_dbi, result.profile.array_gain_dbi));
html{end + 1} = summary_table(result);
html{end + 1} = '<h2>Plots</h2>';
for k = 1:numel(images)
    html{end + 1} = sprintf('<h3>%s</h3><img alt="%s" src="data:image/png;base64,%s">', escape(images{k}{1}), ...
                            escape(images{k}{1}), images{k}{2}); %#ok<AGROW>
end
html = [html, closing(raw_config)];
write_page(file_path, html);
end

% ────────────────────────── THE SWEEP ─────────────────────────────

function html = sweep_page(sweep, raw_config, limits)
% The settings, the warnings, and for every array three rows of maps:
% the loss to the oracle and to no jammer (MER), and the mean rate.
MAP_SIZE = [440, 380];
engine = pick_text(strcmp(sweep.engine, 'preview'), 'preview (steady state, continuous jammer)', ...
                   'simulation, packet by packet');
title_text = sprintf('not_my_jam sweep: %s', strjoin({sweep.arrays.name}, ', '));
html = opening(title_text);
if strcmp(sweep.engine, 'preview')
    html{end + 1} = ['<p class="warn">A preview: the steady state of a continuous jammer, from the covariances. ' ...
                     'The validation page gives its accuracy against the simulation.</p>'];
end
if ~sweep.validated
    html{end + 1} = '<p class="warn">Advanced values outside the validated settings: see the configuration.</p>';
end
for k = 1:numel(sweep.warnings)
    html{end + 1} = ['<p class="warn">', escape(sweep.warnings{k}), '</p>']; %#ok<AGROW>
end
if sweep.cancelled
    html{end + 1} = '<p class="warn">Cancelled: the cells show the runs that finished.</p>';
end
pairs = arrayfun(@(p) sprintf('(%g, %g; %g, %g)', sweep.pairs(p, :)), 1:size(sweep.pairs, 1), ...
                 'UniformOutput', false);
html{end + 1} = '<h2>Settings</h2>';
html{end + 1} = sprintf(['<p>Engine: %s. SNR %s dB, JNR %s dB, %s. Direction pairs ' ...
    '(&theta;<sub>s</sub>, &phi;<sub>s</sub>; &theta;<sub>j</sub>, &phi;<sub>j</sub>), pooled in each cell: %s. ' ...
    'Max SINR loading per cell: %s. Each cell is the median over its runs. %.0f s.</p>'], engine, ...
    mat2str(sweep.snr_port_db), mat2str(sweep.jnr_port_db), power_reference(sweep.config).where, ...
    strjoin(pairs, ', '), loading_words(sweep), sweep.seconds);
html{end + 1} = levels_line(sweep.config, '');
measures = {'mer', 'oracle', 'Loss to the oracle, MER (dB)', 'dB'; ...
            'mer', 'nojam', 'Loss to no jammer, MER (dB)', 'dB'; ...
            'rate', 'oracle', 'Mean per-packet rate (Mb/s)', 'Mbps'};
for a = 1:numel(sweep.arrays)
    html{end + 1} = sprintf('<h2>%s</h2>', escape(sweep.arrays(a).name)); %#ok<AGROW>
    n_methods = numel(sweep.arrays(a).methods) - 2;
    for m = 1:size(measures, 1)
        chosen = limits.(measures{m, 4});
        image = picture(@(axes_list) arrayfun(@(k) gui_plots('heatmap', axes_list(k), sweep, a, k, ...
            measures{m, 1}, measures{m, 2}, 'mean', chosen), 1:n_methods, 'UniformOutput', false), ...
            [MAP_SIZE(1) * n_methods, MAP_SIZE(2)], n_methods);
        scale = 'automatic colour scale';
        if ~isempty(chosen)
            scale = sprintf('colour scale %g to %g', chosen);
        end
        html{end + 1} = sprintf('<h3>%s (%s)</h3><img alt="%s" src="data:image/png;base64,%s">', ...
            measures{m, 3}, scale, measures{m, 3}, image); %#ok<AGROW>
    end
end
html = [html, closing(raw_config)];
end

% ────────────────────────── THE JAMMER MAP ────────────────────────

function html = map_page(map, raw_config, limits)
% The settings, the warnings, and for every array the maps and the
% summary of the MER, its loss to no jammer and to the oracle, and the rate.
MAP_SIZE = [460, 300];
c = map.config;
title_text = sprintf('not_my_jam jammer map: %s', strjoin({map.arrays.name}, ', '));
html = opening(title_text);
html{end + 1} = ['<p class="warn">A preview at every direction: the steady state of a continuous jammer, from ' ...
                 'the covariances. The validation page gives its accuracy against the simulation.</p>'];
if ~map.validated
    html{end + 1} = '<p class="warn">Advanced values outside the validated settings: see the configuration.</p>';
end
for k = 1:numel(map.warnings)
    html{end + 1} = ['<p class="warn">', escape(map.warnings{k}), '</p>']; %#ok<AGROW>
end
if map.cancelled
    html{end + 1} = '<p class="warn">Cancelled: the directions not computed are blank and not counted.</p>';
end
loadings = arrayfun(@(A) sprintf('%s %.4g', escape(A.name), A.loading), map.arrays, 'UniformOutput', false);
html{end + 1} = '<h2>Settings</h2>';
html{end + 1} = sprintf(['<p>Signal at &theta; %g&deg;, &phi; %g&deg;. Jammer: &theta; %g to %g&deg;, &phi; %g to ' ...
    '%g&deg;, every %g&deg; (%d directions). SNR %g dB, JNR %g dB %s. Each direction is the median over ' ...
    '%d hardware builds. Max SINR loading L = %s. %.0f s.</p>'], map.signal_deg, ...
    c.jammer_map.theta_deg, c.jammer_map.phi_deg, c.jammer_map.step_deg, numel(map.weights_sr), ...
    map.snr_db, map.jnr_db, power_reference(map.power_reference).where, numel(c.run.seeds), strjoin(loadings, '; '), map.seconds);
html{end + 1} = ['<p>The line around the signal (o) is its guard sector, half the wider 3 dB beamwidth: no ' ...
                 'method can null a jammer inside it without losing the signal. A diamond and a dotted line ' ...
                 'mark the signal''s &theta;-mirror on an array that cannot tell the two apart.</p>'];
html{end + 1} = levels_line(map.config, '');
html{end + 1} = '<h2>The arrays before any jammer</h2>';
html{end + 1} = ['<p>Toward the signal: the array gain (the realized gain of the best beam there), the mean ' ...
                 'element gain, the MER with no jammer and the guard sector.</p>'];
[array_rows, array_columns] = bench_map_arrays(map);
html{end + 1} = table_html(array_rows, array_columns);
ports = arrayfun(@(A) sprintf('%s %.1f dB', escape(A.name), A.snr_port_db), map.arrays, 'UniformOutput', false);
html{end + 1} = ['<p>The signal''s SNR per element port: ', strjoin(ports, '; '), '.</p>'];
measures = {'mer', 'level', 'MER (dB)', 'level'; ...
            'mer', 'nojam', 'Loss to no jammer, MER (dB)', 'dB'; ...
            'mer', 'oracle', 'Loss to the oracle, MER (dB)', 'dB'; ...
            'rate', 'nojam', 'Rate (Mb/s)', 'Mbps'};
for m = 1:size(measures, 1)
    html{end + 1} = sprintf('<h2>%s</h2>', measures{m, 3}); %#ok<AGROW>
    [rows, columns, note] = bench_map_table(map, measures{m, 1}, measures{m, 2}, false);
    html{end + 1} = ['<p>', escape(note), '</p>']; %#ok<AGROW>
    html{end + 1} = table_html(rows, columns); %#ok<AGROW>
    chosen = limits.(measures{m, 4});
    for a = 1:numel(map.arrays)
        n_columns = numel(map.arrays(a).methods);
        if n_columns == 0
            continue
        end
        grid = [ceil(n_columns / 2), min(2, n_columns)];
        image = picture(@(axes_list) arrayfun(@(k) gui_plots('jammer_map', axes_list(k), map, a, k, ...
            measures{m, 1}, measures{m, 2}, chosen), 1:n_columns, 'UniformOutput', false), ...
            MAP_SIZE .* fliplr(grid), n_columns, grid);
        scale = 'automatic colour scale';
        if ~isempty(chosen)
            scale = sprintf('colour scale %g to %g', chosen);
        end
        html{end + 1} = sprintf('<h3>%s (%s)</h3><img alt="%s, %s" src="data:image/png;base64,%s">', ...
            escape(map.arrays(a).name), scale, escape(map.arrays(a).name), measures{m, 3}, image); %#ok<AGROW>
    end
end
html = [html, closing(raw_config)];
end

function text = table_html(rows, columns)
text = ['<table><tr>', sprintf('<th>%s</th>', columns{:}), '</tr>'];
for r = 1:size(rows, 1)
    text = [text, '<tr>', sprintf('<td>%s</td>', rows{r, :}), '</tr>']; %#ok<AGROW>
end
text = [text, '</table>'];
text = strrep(text, char(8804), '&le;');
end

% ────────────────────────── THE PAGE ──────────────────────────────

function html = opening(title_text)
html = {'<!DOCTYPE html>', '<html lang="en"><head><meta charset="utf-8">', ...
    ['<title>', escape(title_text), '</title>'], ...
    ['<style>body{font-family:Segoe UI,Arial,sans-serif;max-width:960px;margin:24px auto;color:#222}', ...
     'table{border-collapse:collapse;margin:8px 0}td,th{border:1px solid #ccc;padding:3px 8px;text-align:right}', ...
     'th:first-child,td:first-child{text-align:left}.warn{background:#fff4d6;border-left:4px solid #e0a000;', ...
     'padding:6px 10px;margin:4px 0}pre{background:#f6f6f6;padding:10px;font-size:12px;overflow:auto}', ...
     'img{max-width:100%}</style></head><body>'], ...
    ['<h1>', escape(title_text), '</h1>']};
end

function html = closing(raw_config)
html = {'<h2>Configuration</h2>'};
if isempty(raw_config)
    html{end + 1} = '<p>Not known: the results were loaded from a file, which does not keep the configuration.</p>';
else
    html{end + 1} = ['<pre>', escape(config_text(raw_config)), '</pre>'];
end
html{end + 1} = sprintf('<p>Written %s by not_my_jam.</p></body></html>', datestr(now, 'yyyy-mm-dd HH:MM'));
end

function write_page(file_path, html)
file = fopen(file_path, 'w', 'n', 'UTF-8');
if file < 0
    error('export_html:Open', 'Cannot write %s.', file_path);
end
fprintf(file, '%s\n', html{:});
fclose(file);
end

function out = pick_text(condition, a, b)
if condition
    out = a;
else
    out = b;
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function text = levels_line(cfg, extra)
% What the SNR and JNR refer to, and what that choice is for.
words = power_reference(cfg);
text = sprintf('<p>SNR and JNR are %s. %s%s</p>', words.where, escape(words.purpose), extra);
end

function text = loading_words(sweep)
% The sweep's max SINR loading, in words and numbers (L per array).
c = sweep.config;
if strcmp(c.sweep.loading, 'rule')
    text = 'the rule at each cell''s own SNR, with the assumed errors';
elseif strcmp(c.loading.source, 'value')
    text = 'as in Setup: the value set there, the same in every cell';
else
    text = sprintf('as in Setup: the rule at the SNR top, %g dB %s, the same in every cell', ...
                   c.loading.snr_top_db, power_reference(c).where);
end
numbers = cell(1, numel(sweep.arrays));
for a = 1:numel(sweep.arrays)
    L = sweep.arrays(a).loading(:);
    if max(L) - min(L) < 0.005 * max(L)
        numbers{a} = sprintf('%s %.4g', escape(sweep.arrays(a).name), L(1));
    else
        numbers{a} = sprintf('%s %.4g to %.4g', escape(sweep.arrays(a).name), min(L), max(L));
    end
end
text = sprintf('%s (L = %s)', text, strjoin(numbers, '; '));
end

function text = summary_table(result)
s = result.summary;
rows = {'MER (dB)', s.mer_db; 'output SINR (dB)', s.sinr_db; 'loss to the oracle, MER (dB)', s.gap_oracle_mer; ...
        'loss to the oracle, MER, p90 (dB)', s.gap_oracle_mer_p90; 'loss to no jammer, MER (dB)', s.gap_nojam_mer; ...
        'loss to the oracle, SINR (dB)', s.gap_oracle_sinr; 'loss to no jammer, SINR (dB)', s.gap_nojam_sinr; ...
        'mean per-packet rate (Mb/s)', s.rate_mean; 'rate at the median MER (Mb/s)', s.rate_median_mer};
m = numel(s.methods) - 2;
labels = cellfun(@(name) gui_plots('label', name), s.methods, 'UniformOutput', false);
text = ['<table><tr><th>median over runs</th>', ...
        sprintf('<th>%s</th>', labels{:}), '</tr>'];
for r = 1:size(rows, 1)
    text = [text, '<tr><td>', rows{r, 1}, '</td>', sprintf('<td>%.2f</td>', rows{r, 2}), '</tr>']; %#ok<AGROW>
end
times = cell(1, numel(s.methods));
times(:) = {'&ndash;'};
for c = 1:m
    if isnan(s.time_to_null_us(c))
        times{c} = sprintf('never (%d of %d runs)', s.n_never_null(c), s.n_runs);
    else
        times{c} = sprintf('%.0f &micro;s', s.time_to_null_us(c));
    end
end
text = [text, '<tr><td>time to null (within 1 dB of the oracle for 5 packets)</td>', ...
        sprintf('<td>%s</td>', times{:}), '</tr></table>'];
end

function encoded = picture(draw, size_px, n_axes, grid)
% Draw into a hidden figure, return the PNG as base64. With n_axes, draw
% gets that many axes side by side, or on a grid [rows, columns].
figure_handle = figure('Visible', 'off', 'Color', 'w', 'Position', [100, 100, size_px]);
if isprop(figure_handle, 'Theme')                    % [MATLAB] themes: R2025a+; a report is drawn light
    figure_handle.Theme = 'light';
end
closer = onCleanup(@() close(figure_handle));
if nargin < 3
    draw(axes(figure_handle));
else
    if nargin < 4
        grid = [1, n_axes];
    end
    axes_list = gobjects(1, n_axes);
    for k = 1:n_axes
        axes_list(k) = subplot(grid(1), grid(2), k, 'Parent', figure_handle);
    end
    draw(axes_list);
end
file = [tempname, '.png'];
print(figure_handle, file, '-dpng', '-r100');
handle = fopen(file, 'r');
bytes = fread(handle, Inf, '*uint8');
fclose(handle);
delete(file);
encoded = matlab.net.base64encode(bytes);
end

function text = config_text(raw_config)
file = [tempname, '.yaml'];
write_config(raw_config, file, tempdir);
text = fileread(file);
delete(file);
end

function out = escape(text)
out = strrep(strrep(strrep(text, '&', '&amp;'), '<', '&lt;'), '>', '&gt;');
end
