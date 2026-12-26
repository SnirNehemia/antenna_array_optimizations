function checks = test_gui(example_configs)
% ══════════════════════════════════════════════════════════════════
% TEST_GUI
% The window built for real and driven through its own actions: edits, the
% geometry check, the calculator, a single run, a preview sweep, the
% exports, save and reload; the sections, presets, error marks, help links,
% shortcuts and theme. Opened in test mode: the user's remembered window
% is neither read nor changed, and no browser opens.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (tests)
% ══════════════════════════════════════════════════════════════════
%
%   checks = TEST_GUI(example_configs)
%
%   G1  The example config opens valid; an invalid edit shows the error and
%       turns the run buttons off; undoing it turns them on again.
%   G2  The geometry check reports the guard sector; a jammer moved into
%       the main beam is a warning in the status bar. Run > Check the
%       geometry opens the Directions section on its result, and the closed
%       section's title then says what the check found.
%   G3  The calculator computes eps^2 and L; the Monte-Carlo check gives a
%       verdict and fills its table; "use this loading" sets the loading as
%       a value.
%   G4  A single run (short) fills the plots, the tiles, every row of the
%       summary, the seed menu with each run's build, and the beam display in
%       each of its views (the map, a cut at
%       constant theta through the jammer, at constant phi through the
%       signal, at a typed angle); the CSV and HTML exports are written.
%   G5  A preview sweep fills the heatmaps; every view toggle draws. The
%       loading choices read 'as in Setup' and 'rule at each SNR' (stored
%       as fixed and rule), the line under them gives L in numbers once the
%       array is loaded, and the pairs table names its columns.
%   G6  The theme switches and the plots are drawn again in its colours
%       (R2025a+; skipped before).
%   G7  Save as, then reload: the same configuration, and the old results
%       cleared; Ctrl+S saves.
%   G8  The sections: Arrays and Directions open at start, the others show
%       their settings; an error in a closed section opens it and marks its
%       field, and the run buttons say why they are off; every field has a
%       tooltip.
%   G9  Every jammer preset gives a valid configuration, and the Jammer
%       summary says what it set.
%   G10 An array folder that does not exist: the error names Setup > Arrays,
%       marks the table cell and says how to fix it; Change folder fixes it.
%   G11 Every section's and tab's help opens an existing page at an
%       existing section; every page of the Help menu exists; every plot's
%       "?" opens its own page.
%   G12 The sections are grouped and tinted: every section has a group, its
%       header the group's tint (redone by the theme switch, R2025a+), and
%       the key names the four groups and the error colour.
%   G13 The link presets: 802.11n 40 MHz gives a valid configuration that is
%       warned and summarized as not validated, and the Link section shows
%       its numbers (the example array's +-10 MHz sweep is then reported as
%       too narrow); Wi-Fi 20 MHz is the validated link again.
%   G14 The plots' interactions: the beam map spans the grid only (theta
%       0-180); hovering reads the packet's and the pattern's values into
%       the titles; a click on the map opens the cut through that point; the
%       sweep's colour scale takes a chosen min and max (a min above the max
%       is refused), kept apart for the dB and the Mb/s views, and goes back
%       to automatic; the sweep's HTML report has every map; a click on a
%       sweep cell runs it as a single run.
%   G15 The layout, on a visible maximized window with every section open
%       and every tab filled: no text cut off or wider than its control, no
%       table hiding rows (tests/layout_problems). Skipped on a screen
%       smaller than 1280 x 720.
%   G16 A sweep list from a range: a step and a number of points give the
%       expected lists in the configuration; a max below the min, too many
%       points and one point between two ends are refused; the range dialog
%       lays out with nothing cut off.
%   G17 Help > Search: a question in words finds the user guide's Run menu
%       section among the first results; opening a result opens its page at
%       its section; the search window lays out with nothing cut off.
%
%   G18 The jammer map: a coarse map of the example array fills its four
%       maps and the summary table (the whole sphere, weights summing to
%       4 pi); every view toggle redraws and retitles the table; leaving
%       out the guard sector says so; hovering names a direction, its angle
%       to the signal and the guard sector; the CSV has one row per
%       direction and the HTML report every map; a wrong step is an error
%       naming Jammer map; a direction clicked runs as a single run with
%       the jammer there.
%
%   G19 Two arrays: every array dropdown lists both, a map runs both and its
%       table has a row per array and method. The note under the array table
%       says what each folder holds; a sweep folder of another array is an
%       error there and in the status bar, with the runs still on; Check
%       files loads both and says all matches.
%
%   G20 The player: a run whose jammer switches on opens at that packet; the
%       weights' element list shows what element_weights gives there, and
%       those settings rebuild the weights; a step moves the slider, the
%       packet box and the line on the plots; Play runs to the last packet
%       and stops, Pause stops it on the way; the beam map moved to a packet
%       is the map drawn for it; the CSV has every element's settings.
%
%   G22 The packet plot and the jammer strip under it: their left and right
%       edges are at the same pixels, and zooming one zooms the other.
%   G23 The spectrograms: over the run the plot keeps the strip's edges beside
%       its colour bar; over a packet it follows the player; its samples are
%       the run's own (the link built again with the whole hardware, to the
%       bit); a packet before the switch-on says the jammer is off; the CW
%       tone is seen at element 1 in the gap and not after gap MVDR;
%       hovering reads time, frequency and level; its "?" opens its page.
%   G24 The dials and the tiles show what element_weights gives, at the
%       packet shown and after a step; the best setting is the oracle's up to
%       a common gain and phase, and is hidden when the oracle is shown.
%   G25 The line over each tab's results names the jammer they ran with, says
%       which Setup section changed since, and stops saying so when the
%       change is undone; Setup > Jammer's preview follows the settings.
%   G26 The SNR and JNR reference: every label and note follows it, with the
%       levels both ways; the calculator converts its SNR top; a sweep's cell
%       brings its own; the CSV and the report name it; a sweep saved without
%       it counts as per port; a file without it, or with another value, is
%       refused with what to write and leaves the open configuration alone.
%   G21 A run leaves the window usable: while a sweep runs, its bar shows,
%       the run buttons are off, a second run and another configuration are
%       refused, the last single run can be read on its tab, and a Setup
%       edit neither changes the run nor is lost; the player plays while a
%       map runs, and the map finishes. Cancel stops a run and
%       keeps what is finished; with a pool, the window's events are
%       handled while the jobs run; closing the window stops the run.
%
%   G14, G15 and G18 run after G5, while every tab holds results; the
%   checks are reported in their numbered order.
%
%   Inputs:
%       example_configs : cell of config paths; the first is used.
%
%   Outputs:
%       checks : struct array (name, ok, detail, skipped).

checks = struct('name', {}, 'ok', {}, 'detail', {}, 'skipped', {});
folder = tempname;
mkdir(folder);
cleanup_folder = onCleanup(@() rmdir(folder, 's'));
copy = fullfile(folder, 'start.yaml');
raw = read_config(example_configs{1});
raw.run.seeds = raw.run.seeds(1);                   % one seed, a short run: a GUI test, not physics
if ~isempty(raw.hardware.build_seeds)
    raw.hardware.build_seeds = raw.hardware.build_seeds(1);
end
raw.run.settle_packets = 30;
raw.run.scored_packets_min = 10;
raw.sweep.snr_port_db = [5, 20];
raw.sweep.jnr_port_db = [10, 40];
raw.jammer_map.step_deg = 30;                       % 7 x 12 directions: seconds
write_config(raw, copy, fileparts(example_configs{1}));

app = NotMyJamApp(copy, 'test', true);
cleanup_app = onCleanup(@() delete(app.fig));
drawnow;

t = app.test_access();
start_open = {t.sections([t.sections.open]).key};
start_headers = {t.sections(~[t.sections.open]).header};

% ── G1 ──
valid_at_start = isempty(t.cfg_error) && all(strcmp(get(t.run_buttons, 'Enable'), 'on'));
app.test_do('edit', {'link', 'min_idle_us'}, 6);           % not a multiple of the 4 us block
t = app.test_access();
error_shown = ~isempty(t.cfg_error) && contains(t.status, 'min_idle_us') && ...
              all(strcmp(get(t.run_buttons, 'Enable'), 'off'));
app.test_do('edit', {'link', 'min_idle_us'}, 16);
t = app.test_access();
checks(end + 1) = check('G1 an invalid edit shows its error and stops the runs; undoing it restores them', ...
    valid_at_start && error_shown && isempty(t.cfg_error) && all(strcmp(get(t.run_buttons, 'Enable'), 'on')), ...
    'link.min_idle_us 6 -> 16');

% ── G2 ──
app.test_do('check_geometry');
t = app.test_access();
reported = contains(t.geometry, 'guard sector');
signal = t.raw.geometry.signal;
app.test_do('edit', {'geometry', 'jammer', 'theta_deg'}, double(signal.theta_deg) + 2);
t = app.test_access();
warned = contains(t.status, 'main beam');
app.test_do('edit', {'geometry', 'jammer', 'theta_deg'}, raw.geometry.jammer.theta_deg);
app.test_do('section', 'directions', false);
menu = findall(app.fig, 'Type', 'uimenu', 'Text', 'Check the geometry');
menu.MenuSelectedFcn(menu, []);                            % from the Run menu: the section opens
t = app.test_access();
revealed = t.sections(strcmp({t.sections.key}, 'directions')).open && t.tabs.SelectedTab == t.tabs.Children(1);
app.test_do('section', 'directions', false);
header = app.test_access().sections(strcmp({t.sections.key}, 'directions')).header;
app.test_do('section', 'directions', true);
checks(end + 1) = check('G2 the geometry check; a jammer in the main beam is warned; the Run menu shows the result', ...
    reported && warned && revealed && contains(header, 'checked: outside the main beam'), ...
    sprintf('%s | closed: %s', t.geometry, header));

% ── G3 ──
app.test_do('compute');
t = app.test_access();
computed = ~isempty(t.calc) && t.calc.loading > 0 && isfinite(t.calc.eps2);
app.test_do('mc');
t = app.test_access();
verdict = regexp(t.mc_verdict, '^(Agrees|Close|Disagrees):', 'once');
table_filled = size(t.mc_table, 1) == 4 && ~any(strcmp(t.mc_table(:, 2), '-'));
app.test_do('use_loading');
t = app.test_access();
checks(end + 1) = check('G3 the calculator, the Monte-Carlo check, and "use this loading"', computed && ...
    ~isempty(verdict) && table_filled && strcmp(t.raw.methods.max_sinr_loading.source, 'value') && ...
    t.raw.methods.max_sinr_loading.value == round(t.calc.loading, 4, 'significant'), ...
    sprintf('%s | %s', t.calc_out, t.mc_verdict));

% ── G4 ──
app.test_do('single_run');
t = app.test_access();
r = t.single_result;
ran = ~isempty(r) && size(r.mer_db, 2) == 40 && all(isfinite(r.mer_db(:)));
app.test_do('beam', 'max SINR', 35);
app.test_do('beam', 'oracle', 40);
app.test_do('beam', 'plain beam', 1);
app.test_do('beam', 'gap MVDR', 40);
t = app.test_access();
map_ok = strcmp(t.beam_controls, 'off');
app.test_do('beam_view', 'cut at constant theta', 'the jammer');
t = app.test_access();
cut_jammer = any(startsWith(t.beam_legend, 'jammer at')) && t.beam_angle == raw.geometry.jammer.theta_deg && ...
             strcmp(t.beam_controls, 'on');
app.test_do('beam_view', 'cut at constant phi', 'the signal');
t = app.test_access();
cut_signal = any(startsWith(t.beam_legend, 'signal at')) && t.beam_angle == raw.geometry.signal.phi_deg;
app.test_do('beam_view', 'cut at constant phi', 'the jammer', 123);
t = app.test_access();
cut_value = t.beam_angle == 123 && contains(strjoin(cellstr(t.beam_title), ' '), '123');
app.test_do('beam_view', '2D map (theta, phi)', 'the jammer');
views_ok = map_ok && cut_jammer && cut_signal && cut_value;
csv = fullfile(folder, 'single.csv');
html = fullfile(folder, 'single.html');
app.test_do('export_single', 'csv', csv);
app.test_do('export_single', 'html', html);
lines = strsplit(strtrim(fileread(csv)), newline);
page = fileread(html);
tiles = t.tiles;
checks(end + 1) = check('G4 a single run: plots, tiles, summary, beam views, CSV and HTML', ran && ...
    numel(lines) == 41 && numel(strfind(page, 'data:image/png;base64')) >= 5 && ...
    isequal(t.seed_items, {sprintf('seed %d, build %d', raw.run.seeds(1), raw.hardware.build_seeds(1))}) && ...
    numel(tiles) == numel(r.methods) && contains(tiles{1}, 'loss to the oracle') && t.table_rows == 10 && ...
    views_ok, sprintf('%d CSV rows, %d embedded plots, %d tiles, %d summary rows; beam views %d %d %d %d; %.1f s', ...
    numel(lines) - 1, numel(strfind(page, 'data:image/png;base64')), numel(tiles), t.table_rows, map_ok, ...
    cut_jammer, cut_signal, cut_value, r.seconds));

% ── G22 ── (here, while the single run is drawn)
time_axes = t.player.time_axes;
drawnow;
above = getpixelposition(time_axes(1));
below = getpixelposition(time_axes(2));
edges_px = [below(1) - above(1), below(1) + below(3) - above(1) - above(3)];
time_axes(1).XLim = [1, 2];                                % zoom one
together = isequal(time_axes(2).XLim, [1, 2]);
time_axes(1).XLim = [0, r.packet_end_us(end) / 1e3];
aligned_check = check('G22 the packet plot and the jammer strip share one time axis', ...
    max(abs(edges_px)) < 0.5 && together && isequal(time_axes(1).XLim, time_axes(2).XLim), ...
    sprintf('left edges %.2f px apart, right %.2f px; zoomed together %d', edges_px, together));

% ── G20 ── (here, on the short run)
app.test_do('edit', {'jammer', 'on_us'}, 3500);             % in packet 34
app.test_do('single_run');
t = app.test_access();
r = t.single_result;
on_packet = find(r.jammed_share(1, :) > 0, 1);
opened = t.player.packet == on_packet && on_packet == 34;
app.test_do('view', 'Weights');
app.test_do('step', 1);
app.test_do('step', 1);
app.test_do('step', -1);
t = app.test_access();
k = on_packet + 1;
[amplitude, phase] = element_weights(r.weights(:, k, 1, 1));
n_el = numel(amplitude);
wanted = {arrayfun(@(e) sprintf('%d:  %.1f dB', e, amplitude(e)), (1:n_el).', 'UniformOutput', false), ...
          arrayfun(@(e) sprintf('%d:  %.1f%s', e, phase(e), char(176)), (1:n_el).', 'UniformOutput', false)};
listed = isequal(t.player.legends, wanted);
moved = t.player.packet == k && t.player.slider == k && all(abs(t.player.cursors - r.packet_end_us(k) / 1e3) < 1e-9);
rebuilt = 10 .^ (amplitude / 20) .* exp(1i * phase * pi / 180);
applied = conj(r.weights(:, k, 1, 1));
faithful = abs(abs(rebuilt' * applied) / (norm(rebuilt) * norm(applied)) - 1) < 1e-12;
app.test_do('play', 'fast');                                % blocks until the last packet
t = app.test_access();
played = t.player.packet == 40 && ~t.player.playing && strcmp(t.player.button, 'Play');
stopper = timer('StartDelay', 1, 'TimerFcn', @(~, ~) app.test_do('pause'));
start(stopper);
app.test_do('play', 'slow');                                % from the start again
t = app.test_access();
paused = t.player.packet > 1 && t.player.packet < 40 && ~t.player.playing && strcmp(t.player.button, 'Play');
delete(stopper);
app.test_do('view', 'Beam pattern');
app.test_do('beam', 'max SINR', 20);
app.test_do('step', 1);
stepped = findobj(app.fig, 'Type', 'image', 'Parent', t.player.beam_ax);
stepped = {stepped.CData, app.test_access().beam_title{1}};
app.test_do('beam', 'max SINR', 21);                        % the same packet, drawn from nothing
fresh = findobj(app.fig, 'Type', 'image', 'Parent', t.player.beam_ax);
followed = isequal(stepped{1}, fresh.CData) && contains(stepped{2}, 'packet 21');
app.test_do('export_single', 'csv', csv);
rows = strsplit(strtrim(fileread(csv)), newline);
columns = strsplit(strtrim(rows{1}), ',');
values = str2double(strsplit(strtrim(rows{k + 1}), ','));
in_csv = abs(values(strcmp(columns, 'gap_mvdr_element3_phase_deg')) - phase(3)) < 1e-3 && ...
         abs(values(strcmp(columns, 'gap_mvdr_element3_amplitude_db')) - amplitude(3)) < 1e-3 && ...
         sum(contains(columns, '_element')) == 3 * 2 * n_el && numel(values) == numel(columns);

% ── G23 ── (here, on the run whose jammer switches on in packet 34)
plots = app.test_access().left_items;
spans = {'the whole run', 'the packet shown'};
app.test_do('left_plot', plots{3}, spans{1});
drawnow;
above = getpixelposition(time_axes(1));
below = getpixelposition(time_axes(2));
edges_px = [below(1) - above(1), below(1) + below(3) - above(1) - above(3)];
kept = max(abs(edges_px)) < 0.5 && isequal(time_axes(1).XLim, time_axes(2).XLim) && numel(app.test_access().player.cursors) == 2;
app.test_do('left_plot', plots{3}, spans{2});
app.test_do('beam', 'gap MVDR', 39);
level = @() mean(mean(getfield(findobj(time_axes(1), 'Type', 'image'), 'CData', {42:44, 10:70}))); %#ok<GFLD>  % 3.28 MHz, in the gap
before_step = getfield(findobj(time_axes(1), 'Type', 'image'), 'CData'); %#ok<GFLD>
app.test_do('step', 1);
follows = ~isequal(before_step, getfield(findobj(time_axes(1), 'Type', 'image'), 'CData')) && ...
          contains(time_axes(1).Title.String, 'packet 40'); %#ok<GFLD>
at_element = level();
app.test_do('hover', 'packets', 50, 3);
read = contains(time_axes(1).Title.String, 'packet 40, 50.0') && contains(time_axes(1).Title.String, '+3.0 MHz');
app.test_do('left_plot', plots{4}, spans{2});
after = level();
app.test_do('left_plot', plots{2}, spans{2});
app.test_do('beam', 'gap MVDR', 20);
silent = contains(time_axes(1).Title.String, 'the jammer is off');
t = app.test_access();
helped = strcmp(t.left.help, 'figure_spectrogram.html');
cfg = r.config;
link = link_timeline(cfg, t.single_model, hardware_build(t.single_model, cfg.hardware, r.build_seeds(1)), r.pair, r.seeds(1));
L = cfg.link.step_samples;
same = true;
for n = 1:40
    step = link.next();
    y = r.weights(:, n, 1, 1)' * step.buffer / norm(r.weights(:, n, 1, 1));
    same = same && isequal(t.left.signals.received((n - 1) * L + (1:L)), single(step.buffer(1, :))) && ...
           isequal(t.left.signals.outputs(1, (n - 1) * L + (1:L)), single(y));
end
app.test_do('left_plot', plots{1}, spans{2});
restored = isequal(time_axes(1).XLim, time_axes(2).XLim) && isempty(findobj(time_axes(1), 'Type', 'image')) && ...
           strcmp(app.test_access().left.help, 'figure_packets.html');
spectrogram_check = check('G23 the spectrograms: the run''s own samples, over the run or the packet shown', kept && follows && ...
    read && silent && helped && same && restored && at_element > 25 && after < 6, sprintf(['edges %.2f, %.2f px apart; follows ' ...
    'the player %d; read %d; the run''s samples %d; the tone in the gap: %.0f dB at element 1, %.0f dB after gap MVDR; ' ...
    'jammer off said %d; back to MER %d'], edges_px, follows, read, same, at_element, after, silent, restored));

% ── G24 ──
app.test_do('view', 'Weights');
app.test_do('beam', 'max SINR', 36);
[amplitude, phase] = element_weights(r.weights(:, :, 2, 1));
applied = conj(r.oracle_weights(:, 37, 1));
wanted = 10 .^ (amplitude(:, 37) / 20) .* exp(1i * phase(:, 37) * pi / 180);
app.test_do('weight_view', 'dials: the packet shown');
app.test_do('step', 1);
e = app.test_access().element_player;
tips = arrayfun(@(k) complex(e.arrows(k).XData(4) - e.centres(k, 1), e.arrows(k).YData(4) - e.centres(k, 2)), (1:n_el).');
ghosts = arrayfun(@(k) complex(e.best_arrows(k).XData(4) - e.centres(k, 1), e.best_arrows(k).YData(4) - e.centres(k, 2)), (1:n_el).');
common = ghosts ./ applied;
dials_ok = max(abs(tips - wanted)) < 1e-9 && max(abs(common / common(1) - 1)) < 1e-9 && ...
           norm(ghosts - wanted) <= norm(wanted) && strcmp(e.best_arrows(1).Visible, 'on');
app.test_do('weight_view', 'tiles: the packet shown');
e = app.test_access().element_player;
tiles_ok = isequal(get(e.values(1, :), 'String'), arrayfun(@(v) sprintf('%.1f dB', v), amplitude(:, 37), 'UniformOutput', false)) && ...
    isequal(get(e.values(2, :), 'String'), arrayfun(@(v) sprintf('%.0f%s', v, char(176)), phase(:, 37), 'UniformOutput', false));
strength = arrayfun(@(k) norm(e.patches(2, k).FaceColor - e.surface), 1:n_el);
[~, weakest] = min(amplitude(:, 37));
[~, strongest] = max(amplitude(:, 37));
faded = strength(weakest) < strength(strongest);
app.test_do('beam', 'oracle', 37);
e = app.test_access().element_player;
hidden = strcmp(e.best_values(1).Visible, 'off');
app.test_do('weight_view', 'lines: over the run');
elements_check = check('G24 the dials and the tiles show each element''s setting and the best one', ...
    dials_ok && tiles_ok && faded && hidden, sprintf('dials %d, tiles %d, a weak element''s phase fainter %d, best hidden for the oracle %d', ...
    dials_ok, tiles_ok, faded, hidden));
app.test_do('view', 'Beam pattern');
app.test_do('edit', {'jammer', 'on_us'}, 0);
app.test_do('single_run');
player_check = check('G20 the player: opens at the switch-on, steps, plays, pauses; the weights as set, in the CSV too', ...
    opened && listed && moved && faithful && played && paused && followed && in_csv, sprintf(['opened %d at packet ' ...
    '%d, list %d, step %d, settings %d, played %d, paused %d at %d, beam follows %d, CSV %d (%d columns)'], opened, ...
    on_packet, listed, moved, faithful, played, paused, t.player.packet, followed, in_csv, numel(columns)));

% ── G5 ──
app.test_do('sweep', 'preview');
views = {'oracle', 'MER', 'mean per-packet rate'; 'no jammer', 'SINR', 'mean per-packet rate'; ...
         'oracle', 'rate', 'rate at the median MER'};
for v = 1:size(views, 1)
    app.test_do('sweep_view', views{v, :});
end
t = app.test_access();
s = t.sweep_result;
loading_shown = isequal(t.loading_items, {'as in Setup', 'rule at each SNR'}) && ...
    ~isempty(regexp(t.sweep_loading, 'L = \d', 'once')) && strcmp(t.pairs_columns{1}, sprintf('signal %s', char(952)));
checks(end + 1) = check('G5 a preview sweep and every view; the loading in words and numbers', ~isempty(s) && ...
    strcmp(s.engine, 'preview') && all(isfinite(s.arrays(1).mer_db(:))) && contains(t.sweep_hover, 'PREVIEW') && ...
    loading_shown, sprintf('%d x %d cells in %.1f s; %s', numel(s.snr_port_db), numel(s.jnr_port_db), s.seconds, ...
    t.sweep_loading));

% ── G18 ── (here, so that G15 sees the map tab filled)
app.test_do('edit', {'power', 'reference'}, 'isotropic');
stale_sweep = app.test_access().ran.sweep{2};              % G5's sweep ran per port
t = app.test_access();
listed = isequal(t.map_items, {raw.arrays{1}.name}) && contains(t.map_signal, raw.arrays{1}.name) && ...
         contains(t.map_hover, 'No map yet');      % the array is named before any map
app.test_do('map');
t = app.test_access();
m = t.map_result;
n_dir = numel(m.theta_deg) * numel(m.phi_deg);
A = m.arrays(1);
filled = listed && ~isempty(m) && n_dir == 7 * 12 && abs(sum(m.weights_sr(:)) - 4 * pi) < 1e-9 && ...
    all(isfinite(A.gap_nojam_mer(:))) && all(strcmp(t.map_visible, 'on')) && ...
    contains(t.map_titles{1}, 'gap MVDR') && size(t.map_table, 1) == numel(A.methods) && ...
    contains(t.map_note, 'whole sphere') && contains(t.map_estimate, '84 directions') && ...
    contains(t.map_signal, sprintf('theta %g', raw.geometry.signal.theta_deg));
views = {'oracle', 'SINR'; 'nojam', 'rate'};
retitled = strcmp(t.map_reference, 'level') && strcmp(t.map_columns{3}, 'no jammer');   % isotropic opens on the level
for v = 1:size(views, 1)
    app.test_do('map_view', views{v, :});
    t = app.test_access();
    retitled = retitled && strcmp(views{v, 2}, 'rate') == strcmp(t.map_columns{3}, 'mean');
end
app.test_do('map_view', 'level', 'MER');
app.test_do('map_guard', true);
guard_note = app.test_access().map_note;
app.test_do('map_guard', false);
app.test_do('map_hover', 120, 60);
far_read = app.test_access().map_hover;
app.test_do('map_hover', raw.geometry.signal.theta_deg, raw.geometry.signal.phi_deg);
near_read = app.test_access().map_hover;
read = contains(far_read, sprintf('%s 120%s,  %s 60%s', char(952), char(176), char(966), char(176))) && contains(far_read, 'from the signal') && ...
       contains(near_read, 'Inside the guard sector') && contains(guard_note, 'left out');
map_csv = fullfile(folder, 'map.csv');
map_html = fullfile(folder, 'map.html');
app.test_do('export_map', 'csv', map_csv);
app.test_do('export_map', 'html', map_html);
csv_rows = numel(strsplit(strtrim(fileread(map_csv)), newline)) - 1;
html_maps = numel(strfind(fileread(map_html), 'data:image/png;base64'));
exported = csv_rows == n_dir && html_maps == 4 * numel(m.arrays);
app.test_do('edit', {'jammer_map', 'step_deg'}, 0);
t = app.test_access();
named = contains(t.status, 'Jammer map > step');
app.test_do('edit', {'jammer_map', 'step_deg'}, 30);
app.test_do('map_direction', 120, 60);
t = app.test_access();
direction_run = t.raw.geometry.jammer.theta_deg == 120 && t.raw.geometry.jammer.phi_deg == 60 && ...
    t.raw.power.snr_port_db == m.snr_db && t.raw.power.jnr_port_db == m.jnr_db && ...
    strcmp(t.raw.power.reference, m.power_reference) && ~isempty(t.single_result) && t.tabs.SelectedTab == t.tabs.Children(3);
for key = {'snr_port_db', 'jnr_port_db'}
    app.test_do('edit', {'power', key{1}}, raw.power.(key{1}));
end
for key = {'theta_deg', 'phi_deg'}
    app.test_do('edit', {'geometry', 'jammer', key{1}}, raw.geometry.jammer.(key{1}));
end
app.test_do('edit', {'power', 'reference'}, 'port');
stale_map = app.test_access().ran.map{2};
app.test_do('map');
t = app.test_access();
modes = strcmp(t.map_reference, 'nojam') && contains(t.map_mode, 'ALGORITHMS') && ...
        all(contains(t.reference_labels, 'per port')) && all(t.map_result.arrays(1).jnr_port_db(:) == m.jnr_db);
app.test_do('edit', {'power', 'reference'}, 'isotropic');
app.test_do('map');
t = app.test_access();
modes = modes && strcmp(t.map_reference, 'level') && contains(t.map_mode, 'ARRAYS') && ...
        all(contains(t.reference_labels, 'isotropic')) && contains(far_read, 'dBi') && ...
        contains(stale_map, 'refer to') && contains(stale_sweep, 'refer to');
t.tabs.SelectedTab = t.map_tab;                     % G15 sees the map
map_check = check('G18 the jammer map: maps, summary, views, hover, exports, an error named, a direction run', ...
    filled && retitled && read && exported && named && direction_run && modes, sprintf(['%d directions in %.1f s; ' ...
    'gap MVDR: %s with no jammer; views %d; hover "%s"; CSV %d rows, %d maps in the report; ' ...
    'error named %d; direction run %d; references %d'], n_dir, m.seconds, t.map_table{1, 3}, retitled, far_read, csv_rows, ...
    html_maps, named, direction_run, modes));

% ── G14 ── (here, while every tab holds results)
app.test_do('beam', 'gap MVDR', 40);
app.test_do('beam_view', 'cut at constant theta', 'the jammer');   % a click opens the cut last shown
app.test_do('beam_view', '2D map (theta, phi)', 'the jammer');
t = app.test_access();
grid_limits = [min(t.single_model.phi_deg), max(t.single_model.phi_deg), min(t.single_model.theta_deg), ...
               max(t.single_model.theta_deg)];
tight = isequal(t.beam_limits, grid_limits) && grid_limits(3) >= 0 && grid_limits(4) <= 180;
app.test_do('hover', 'beam', 100, 60);                     % phi, theta: the map's x and y
beam_read = app.test_access().readouts{2};
app.test_do('hover', 'packets', mean(t.packets_limits(1:2)), mean(t.packets_limits(3:4)));
packet_read = app.test_access().readouts{1};
read = startsWith(packet_read, 'packet ') && contains(packet_read, 'no jammer') && ...
       contains(beam_read, '100') && endsWith(beam_read, 'dB');
app.test_do('map_click', 60, 100);                         % theta, phi
t = app.test_access();
clicked = strcmp(t.beam_view, 'cut at constant theta') && strcmp(t.beam_through, 'the clicked point') && ...
          t.beam_angle == 60;
app.test_do('beam_view', 'cut at constant phi', 'the clicked point');
t = app.test_access();
clicked = clicked && t.beam_angle == 100 && t.beam_limits(3) == -60;
app.test_do('beam_view', '2D map (theta, phi)', 'the jammer');

app.test_do('sweep_view', 'oracle', 'MER', 'mean per-packet rate');
automatic = app.test_access().sweep_clim;
app.test_do('scale', 'chosen');
app.test_do('scale_field', 'max', 3);
app.test_do('scale_field', 'min', 5);                      % above the max: refused
t = app.test_access();
chosen = isequal(t.sweep_clim, [0, 3]) && isequal(t.sweep_limits.dB, [0, 3]) && ~t.sweep_auto && ...
         t.sweep_scale(1) == 0 && contains(t.sweep_hover, 'must be below');
app.test_do('sweep_view', 'oracle', 'rate', 'mean per-packet rate');
t = app.test_access();
apart = t.sweep_auto && isempty(t.sweep_limits.Mbps);      % the Mb/s view keeps its own, automatic
app.test_do('sweep_view', 'oracle', 'MER', 'mean per-packet rate');
apart = apart && isequal(app.test_access().sweep_clim, [0, 3]);
report = fullfile(folder, 'sweep.html');
app.test_do('export_sweep', report);
report_maps = numel(strfind(fileread(report), 'data:image/png;base64'));
app.test_do('scale', 'auto');
t = app.test_access();
scale_ok = chosen && apart && isequal(t.sweep_clim, automatic) && isempty(t.sweep_limits.dB) && ...
           report_maps == 3 * numel(s.arrays);

app.test_do('sweep_cell', 2, 1, 1);                        % SNR 20, JNR 10, the Setup pair
t = app.test_access();
cell_run = t.raw.power.snr_port_db == s.snr_port_db(2) && t.raw.power.jnr_port_db == s.jnr_port_db(1) && ...
           ~isempty(t.single_result) && t.tabs.SelectedTab == t.tabs.Children(3);
app.test_do('edit', {'power', 'snr_port_db'}, raw.power.snr_port_db);
app.test_do('edit', {'power', 'jnr_port_db'}, raw.power.jnr_port_db);
interactions = check('G14 hover readouts, a click on the map, the sweep''s colour scale and report, a cell to a single run', ...
    tight && read && clicked && scale_ok && cell_run, sprintf(['map %s; readouts "%s" / "%s"; click %d; ' ...
    'scale %d %d (auto %s), %d maps in the report; cell run %d'], mat2str(grid_limits), packet_read, beam_read, ...
    clicked, chosen, apart, mat2str(automatic, 3), report_maps, cell_run));

% ── G25 ── (here, while every tab holds results)
app.test_do('edit', {'power', 'reference'}, 'isotropic');  % as the map ran; the sweep with it
app.test_do('sweep', 'preview');
jnr = app.test_access().raw.power.jnr_port_db;
app.test_do('single_run');
t = app.test_access();
cw = 'CW at +3.28125 MHz, continuous';
named = contains(t.ran.single{1}, cw) && contains(t.ran.sweep{1}, cw) && contains(t.ran.map{1}, cw) && isempty(t.ran.single{2});
app.test_do('edit', {'power', 'jnr_port_db'}, jnr + 1);
t = app.test_access();
told = contains(t.ran.single{2}, 'Power') && ~contains(t.ran.sweep{2}, 'Power');
app.test_do('edit', {'power', 'jnr_port_db'}, jnr);
undone = isempty(app.test_access().ran.single{2});
app.test_do('section', 'jammer', true);
preview = @() getfield(findobj(app.test_access().preview_ax, 'Type', 'image'), 'CData'); %#ok<GFLD>
steady_tone = preview();
before = app.test_access().raw.jammer;
app.test_do('preset', 'Chirp: 20 MHz in 9 us, over and over (typical)');
t = app.test_access();
told = told && all(cellfun(@(x) strcmp(x{2}, 'Setup has changed since: Jammer'), {t.ran.single, t.ran.sweep, t.ran.map}));
swept = preview();
followed = std(max(steady_tone, [], 2)) > 5 && std(max(swept, [], 2)) < 3;     % one row of 64, then all of them
app.test_do('preset', 'CW tone at +3.28 MHz, continuous');
followed = followed && isequal(preview(), steady_tone) && isequaln(app.test_access().raw.jammer, before);
app.test_do('section', 'jammer', false);
ran_check = check('G25 each tab names the jammer its results ran with, and what changed since; Setup previews it', ...
    named && told && undone && followed, sprintf('named %d, change told %d, undone %d, preview follows %d; "%s"', named, told, ...
    undone, followed, t.ran.single{1}));

% ── G15 ── (here too, while every tab holds results)
screen = get(0, 'ScreenSize');
if screen(3) < 1280 || screen(4) < 720
    layout = skip('G15 the layout: nothing cut off on a maximized window', ...
                  sprintf('the screen is %d x %d; the layout is checked from 1280 x 720', screen(3), screen(4)));
else
    app.test_do('edit', {'power', 'reference'}, 'isotropic');   % its labels and notes are the longer ones
    app.test_do('compute');
    t = app.test_access();
    for k = 1:numel(t.sections)
        app.test_do('section', t.sections(k).key, true);
    end
    app.fig.WindowState = 'maximized';
    drawnow;
    pause(2);
    problems = {};
    places = {};
    for tab = t.tabs.Children.'
        t.tabs.SelectedTab = tab;
        views = findobj(tab, 'Type', 'uitabgroup');        % tabs inside: the whole tab with each
        inner = {[]};
        if ~isempty(views)
            inner = num2cell(views(1).Children.');
        end
        for view = inner
            name = tab.Title;
            if ~isempty(view{1})
                views(1).SelectedTab = view{1};
                name = sprintf('%s > %s', tab.Title, view{1}.Title);
            end
            drawnow;
            pause(1);
            found = layout_problems(tab);
            for attempt = 1:8                              % a busy machine lays out late; a fault stays
                if isempty(found)
                    break
                end
                drawnow;
                pause(2);
                found = layout_problems(tab);
            end
            problems = [problems, found]; %#ok<AGROW>
            places{end + 1} = name; %#ok<AGROW>
        end
    end
    problems = unique(problems, 'stable');
    t.tabs.SelectedTab = t.tabs.Children(1);
    app.fig.WindowState = 'normal';
    for k = 1:numel(t.sections)
        app.test_do('section', t.sections(k).key, t.sections(k).open);
    end
    drawnow;
    layout = check('G15 the layout: nothing cut off on a maximized window', isempty(problems), ...
        sprintf('%s at %s; %d problems%s', strjoin(places, ', '), mat2str(app.fig.Position(3:4)), ...
        numel(problems), pick_text(isempty(problems), '', [': ', strjoin(problems, ' | ')])));
end

% ── G6 ──
if ~isprop(app.fig, 'Theme')                                 % [MATLAB] themes: R2025a+
    checks(end + 1) = skip('G6 the theme switch redraws the plots', 'MATLAB themes need R2025a or newer');
else
    colours = struct();
    for name = {'light', 'dark'}
        app.test_do('theme', name{1});
        oracle = findobj(app.fig, 'Type', 'line', 'LineStyle', ':', 'LineWidth', 1.5);
        colours.(name{1}) = oracle(1).Color;
    end
    checks(end + 1) = check('G6 the theme switch redraws the plots', strcmp(app.test_access().theme, 'dark') && ...
        mean(colours.dark) > 0.8 && mean(colours.light) < 0.3, sprintf('oracle line: light %s, dark %s', ...
        mat2str(colours.light, 2), mat2str(colours.dark, 2)));
end
% ── G7 ──
before = app.test_access().cfg;
saved = fullfile(folder, 'saved.yaml');
app.test_do('save_as', saved);
t = app.test_access();
reloaded = isequaln(t.cfg, before) && ~t.modified && isempty(t.single_result) && isempty(t.tiles);
app.test_do('edit', {'power', 'jnr_port_db'}, 25);
modified = app.test_access().modified;
app.test_do('key', 's', {'control'});
t = app.test_access();
saved_jnr = read_config(saved).power.jnr_port_db;
checks(end + 1) = check('G7 save as and reload: the same configuration, results cleared; Ctrl+S saves', ...
    reloaded && modified && ~t.modified && saved_jnr == 25, saved);
app.test_do('edit', {'power', 'jnr_port_db'}, raw.power.jnr_port_db);

% ── G8 ──
t = app.test_access();
keys = {t.sections.key};
start_ok = isequal(sort(start_open), {'arrays', 'directions'}) && all(cellfun(@(h) contains(h, ':'), start_headers));
app.test_do('section', 'run', false);
app.test_do('edit', {'run', 'settle_packets'}, -1);
t = app.test_access();
run_open = t.sections(strcmp({t.sections.key}, 'run')).open;
marked = isequal(t.marked, {'run.settle_packets'}) && contains(t.status, 'Setup > Run length and seeds > settle packets') ...
    && startsWith(t.run_tooltip, 'Fix the configuration first');
app.test_do('edit', {'run', 'settle_packets'}, raw.run.settle_packets);
t = app.test_access();
cleared = isempty(t.marked) && isempty(t.cfg_error) && ~startsWith(t.run_tooltip, 'Fix');
untipped = arrayfun(@(b) isempty(b.widget.Tooltip), t.bindings);
checks(end + 1) = check('G8 sections, summaries, an error opens its section and marks its field, tooltips', ...
    start_ok && run_open && marked && cleared && ~any(untipped), ...
    sprintf('%d sections; %d fields, %d without a tooltip', numel(keys), numel(t.bindings), sum(untipped)));
app.test_do('section', 'run', false);

% ── G9 ──
items = t.raw.jammer;                                       % continuous CW, as the first preset
presets = {'CW tone at +3.28 MHz, continuous', 'continuous'; ...
           'Partial band -2.5 to 2.5 MHz, continuous', 'partial band -2.5 to 2.5'; ...
           'Barrage (the whole channel), continuous', 'barrage'; ...
           'Chirp: 20 MHz in 9 us, over and over (typical)', 'chirp, 20 MHz in 9 us, continuous'; ...
           'CW pulses: 8 us period, duty 0.5', 'period 8 us, duty 0.5'; ...
           'CW pulses locked to the packets: 104 us, duty 0.5 (a known limit)', 'period 104 us'; ...
           'CW pulses: 10 ms period, duty 0.1', 'period 10000 us, duty 0.1'};
app.test_do('section', 'jammer', false);
good = false(1, size(presets, 1));
for k = 1:size(presets, 1)
    app.test_do('preset', presets{k, 1});
    t = app.test_access();
    header = t.sections(strcmp({t.sections.key}, 'jammer')).header;
    good(k) = isempty(t.cfg_error) && contains(header, presets{k, 2});
end
app.test_do('preset', presets{1, 1});                       % the example's own jammer
checks(end + 1) = check('G9 every jammer preset is valid and summarized', all(good) && ...
    isequaln(app.test_access().raw.jammer, items), sprintf('%d of %d presets', sum(good), numel(good)));

% ── G10 ──
folder_before = t.raw.arrays{1}.folder;
app.test_do('change_folder', 1, fullfile(folder, 'no_such_array'));
t = app.test_access();
shown = contains(t.status, 'Setup > Arrays > array 1 folder') && contains(t.status, 'Change folder') && ...
    isequal(t.marked, {'arrays[1].folder'}) && all(strcmp(get(t.run_buttons, 'Enable'), 'off'));
app.test_do('change_folder', 1, folder_before);
t = app.test_access();
checks(end + 1) = check('G10 a missing array folder: located, marked, fixed with Change folder', ...
    shown && isempty(t.cfg_error) && isempty(t.marked), 'arrays[1].folder');

% ── G11 ──
targets = {t.sections.help};
for tab = t.tabs.Children.'
    t.tabs.SelectedTab = tab;
    targets{end + 1} = app.test_access().tab_help; %#ok<AGROW>
end
t.tabs.SelectedTab = t.tabs.Children(1);
missing = {};
for k = 1:numel(targets)
    app.test_do('help', targets{k});
    url = app.test_access().last_help;
    parts = strsplit(targets{k}, '#');
    page = fullfile(t.home, 'docs', parts{1});
    if isempty(url) || ~isfile(page) || ~contains(fileread(page), sprintf('id="%s"', parts{2}))
        missing{end + 1} = targets{k}; %#ok<AGROW>
    end
end
help_menu = findobj(app.fig, 'Type', 'uimenu', 'Text', 'Help');
pages = 0;
for item = flipud(help_menu.Children).'                  % every page of the Help menu
    if isempty(regexp(item.Text, '^This tab|^Search|shortcuts|^About', 'once'))   % (Search: G17)
        item.MenuSelectedFcn(item, []);
        pages = pages + 1;
        if isempty(app.test_access().last_help)
            missing{end + 1} = item.Text; %#ok<AGROW>
        end
    end
end
plot_pages = {};
buttons = [findall(app.fig, 'Tag', 'plot_help'); findall(app.fig, 'Tag', 'help_link')];
for button = buttons.'                                     % the "?" of every plot, and other "?" links
    button.ButtonPushedFcn(button, []);
    plot_pages{end + 1} = button.UserData; %#ok<AGROW>
    parts = strsplit(button.UserData, '#');
    page = fullfile(t.home, 'docs', parts{1});
    if ~endsWith(app.test_access().last_help, ['/', button.UserData]) || (numel(parts) > 1 && ...
            ~contains(fileread(page), sprintf('id="%s"', parts{2})))
        missing{end + 1} = button.UserData; %#ok<AGROW>
    end
end
plot_pages = unique(plot_pages);
expected = {'figure_beam.html', 'figure_jammer.html', 'figure_loss.html', 'figure_monte_carlo.html', ...
            'figure_packets.html', 'figure_sweep.html', 'figure_window.html', 'figure_jammer_map.html', 'figure_weights.html', ...
            'figure_spectrogram.html', ...
            'user_guide.html#direction-pairs'};                                 % the tiles' "?" comes with a run
checks(end + 1) = check('G11 every help link opens an existing page and section', isempty(missing) && pages == 9 && ...
    all(ismember(expected, plot_pages)), sprintf('%d links, %d pages of the Help menu, %d plot pages; missing: %s', ...
    numel(targets), pages, numel(plot_pages), strjoin(missing, ', ')));

% ── G12 ──
t = app.test_access();
groups = {'array', 'array', 'scene', 'scene', 'scene', 'scene', 'methods', 'methods', 'run'};
grouped = isequal(t.groups, groups) && numel(t.key) == 5 && contains(t.key{end}, 'error');
tints = cellfun(@(c) mat2str(c, 3), t.header_colours, 'UniformOutput', false);
tinted = numel(unique(tints)) == 4 && strcmp(tints{1}, tints{2}) && ~strcmp(tints{1}, tints{3});
retinted = true;
if isprop(app.fig, 'Theme')                                  % [MATLAB] themes: R2025a+
    app.test_do('theme', 'light');
    light = app.test_access().header_colours;
    app.test_do('theme', 'dark');
    retinted = mean(light{1}) > mean(app.test_access().header_colours{1});
end
checks(end + 1) = check('G12 the sections are grouped, tinted by group, with a key', grouped && tinted && retinted, ...
    sprintf('groups %s; %d tints; key: %s', strjoin(t.groups, ' '), numel(unique(tints)), strjoin(t.key, ' | ')));

% ── G13 ──
presets = link_presets();
app.test_do('section', 'link', false);                     % closed: its header is the summary
app.test_do('link_preset', presets(2).name);
t = app.test_access();
header = t.sections(strcmp({t.sections.key}, 'link')).header;
wide = [isempty(t.cfg_error), ~isempty(t.cfg) && ~t.cfg.link.validated, contains(t.status, 'not the validated'), ...
        contains(header, 'not validated'), contains(t.link_note, '108 data and 6 pilot'), ...
        t.raw.link.data_symbols == raw.link.data_symbols];
wide_status = t.status;
app.test_do('link_preset', presets(1).name);
t = app.test_access();
back = [isempty(t.cfg_error), ~isempty(t.cfg) && t.cfg.link.validated, contains(t.link_note, 'The validated link'), ...
        isequaln(t.raw.link, raw.link)];
checks(end + 1) = check('G13 the link presets: 802.11n warned as not validated, Wi-Fi 20 validated again', ...
    all(wide) && all(back), sprintf('%d presets; checks %s / %s; %s', numel(presets), mat2str(wide), mat2str(back), ...
    pick_text(all(wide), t.link_note, wide_status)));
checks(end + 1) = interactions;
checks(end + 1) = layout;

% ── G16 ──
before_lists = {t.raw.sweep.snr_port_db, t.raw.sweep.jnr_port_db};
app.test_do('range', 'snr', 0, 20, 'step', 5);
app.test_do('range', 'jnr', -5, 40, 'points', 4);
t = app.test_access();
lists_ok = isequal(t.raw.sweep.snr_port_db, [0, 5, 10, 15, 20]) && isequal(t.raw.sweep.jnr_port_db, [-5, 10, 25, 40]) ...
    && isempty(t.cfg_error) && isequal(range_values(0, 1, 'step', 0.1), round((0:10) / 10 * 1e6) / 1e6);
refused = {};
for bad = {{10, 0, 'step', 5}, {0, 1000, 'step', 1}, {0, 10, 'points', 1}, {0, 10, 'step', 0}}
    try
        range_values(bad{1}{:});
    catch err
        refused{end + 1} = err.identifier; %#ok<AGROW>
    end
end
app.test_do('range_open', 'snr');
dialog = app.test_access().range_dialog;
drawnow;
pause(1);
dialog_problems = layout_problems(dialog);
delete(dialog);
app.test_do('edit', {'sweep', 'snr_port_db'}, to_list(before_lists{1}));
app.test_do('edit', {'sweep', 'jnr_port_db'}, to_list(before_lists{2}));
checks(end + 1) = check('G16 a sweep list from a range: a step or a number of points; mistakes refused', ...
    lists_ok && numel(refused) == 4 && isempty(dialog_problems), sprintf('refused: %s; dialog: %d problems %s', ...
    strjoin(refused, ', '), numel(dialog_problems), strjoin(dialog_problems, ' | ')));

% ── G17 ──
app.test_do('search', 'what does check the geometry do');
t = app.test_access();
titles = {t.search_found.title};
targets = arrayfun(@(f) [f.page, '#', f.anchor], t.search_found, 'UniformOutput', false);
found_menu = any(strcmp(targets(1:min(3, end)), 'user_guide.html#the-run-menu'));
app.test_do('search_open', 1);
opened = ~isempty(t.search_found) && endsWith(app.test_access().last_help, ['/', targets{1}]);
drawnow;
pause(1);
search_problems = layout_problems(t.search_window);
delete(t.search_window);
checks(end + 1) = check('G17 Help > Search finds the Run menu''s section and opens a result at its section', ...
    found_menu && opened && isempty(search_problems), sprintf('%d results; first: %s; window: %d problems %s', ...
    numel(titles), strjoin(titles(1:min(3, end)), ' | '), numel(search_problems), strjoin(search_problems, ' | ')));
checks(end + 1) = map_check;

% ── G19 ──
first = app.test_access().raw.arrays{1};
for k = 2:numel(example_configs)                       % the first config of another array
    second_cfg = validate_config(read_config(example_configs{k}), fileparts(example_configs{k}));
    if ~strcmp(second_cfg.arrays(1).name, first.name)
        break
    end
end
second = second_cfg.arrays(1);
app.test_do('save_as', fullfile(folder, 'two.yaml'));       % a fresh configuration: no result shown
wrong = first;
wrong.sweep_folder = second.sweep_folder;
app.test_do('arrays', {wrong, second});
t = app.test_access();
refused = contains(t.files_note, 'ERROR') && contains(t.status, 'Array error') && ...
          contains(t.status, 'elements do not match') && all(strcmp(get(t.run_buttons, 'Enable'), 'on'));
app.test_do('arrays', {first, second});
app.test_do('edit', {'power', 'reference'}, 'isotropic');
app.test_do('check_files');
t = app.test_access();
names = {first.name, second.name};
matched = isempty(t.array_problems) && numel(strfind(t.files_note, 'all matches')) == 2 && ...
          ~contains(t.status, 'Array error') && isequal(t.map_items(:), names(:));
app.test_do('map');
t = app.test_access();
both = isequal({t.map_result.arrays.name}, names) && size(t.map_table, 1) == 8 && ...
       size(t.map_array_table, 1) == 2 && isequal(t.map_array_table(:, 1), names(:)) && ...
       all(contains(t.map_array_table(:, 2), 'dBi')) && contains(t.power_note, 'WARNING') && ...
       contains(t.status, 'Warnings:') && contains(t.status, '0.5 W');
app.test_do('edit', {'power', 'reference'}, 'port');
app.test_do('map');
port_note = app.test_access().map_note;
both = both && ~contains(app.test_access().status, '0.5 W');          % per port the assumption cancels
app.test_do('edit', {'power', 'reference'}, 'isotropic');
both = both && contains(port_note, 'not link strength') && ~contains(t.map_note, 'not link strength');
app.test_do('arrays', {first});
t = app.test_access();
stale = isequal(t.map_items(:), names(:)) && contains(t.map_hover, 'has changed since this map');
checks(end + 1) = check('G19 two arrays; folders that do not match are an error in Setup', ...
    refused && matched && both && stale, sprintf('refused %d, matched %d, map of both %d, change noted %d; %s', ...
    refused, matched, both, stale, t.files_note));
checks(end + 1) = player_check;

% ── G26 ── what the SNR and JNR refer to
app.test_do('arrays', {first});
app.test_do('sweep', 'preview');
isotropic_sweep = app.test_access().sweep_result;
app.test_do('edit', {'power', 'reference'}, 'port');
app.test_do('compute');
t = app.test_access();
port_top = t.calc.snr_top_db;
port_said = contains(t.power_note, 'ALGORITHMS') && contains(t.power_note, 'at an isotropic antenna.') && ...
            all(contains(t.reference_labels, 'per port'));
app.test_do('sweep_cell', 1, 1, 1);
t = app.test_access();
taken = strcmp(t.raw.power.reference, 'isotropic') && contains(t.ran.single{1}, 'CW');    % the cell's own reference
app.test_do('compute');
t = app.test_access();
gain = element_gain_dbi(t.single_model, t.cfg.geometry.signal);
isotropic_said = contains(t.power_note, 'ARRAYS') && contains(t.power_note, 'dB per port.') && ...
    numel(t.reference_labels) == 9 && all(contains(t.reference_labels, 'isotropic')) && ...
    abs(t.calc.snr_top_db - port_top - gain) < 1e-9 && contains(t.calc_out, 'element gain');
files = {fullfile(folder, 'reference.csv'), fullfile(folder, 'reference.html')};
older = isotropic_sweep;                                   % as saved before the setting: always per port
older.config.power = rmfield(older.config.power, 'reference');
headers = cell(1, 2);
pages = cell(1, 2);
shown = cell(1, 2);
both_sweeps = {isotropic_sweep, older};
for k = 1:2
    app.test_do('load_sweep', both_sweeps{k});
    shown{k} = app.test_access().ran.sweep{2};
    export_csv(both_sweeps{k}, files{1});
    export_html(both_sweeps{k}, files{2}, [], [], struct('dB', [], 'Mbps', []));
    headers{k} = strtok(fileread(files{1}), newline);
    pages{k} = fileread(files{2});
end
exported = contains(headers{1}, 'snr_isotropic_db,jnr_isotropic_db') && contains(headers{2}, 'snr_port_db,jnr_port_db') && ...
    contains(pages{1}, 'at an isotropic antenna') && ~contains(pages{2}, 'at an isotropic antenna') && ...
    ~contains(shown{1}, 'refer to') && contains(shown{2}, 'refer to');
before = app.test_access();
refusals = {'reference: port', 'must be one of port, isotropic'};
said = cell(1, 2);
for k = 1:2
    old = before.raw;
    if k == 1
        old.power.reference = 'REMOVED';
    else
        old.power.reference = 'element';
    end
    file = fullfile(folder, 'old.yaml');
    write_config(old, file, folder);
    if k == 1
        lines = strsplit(fileread(file), newline);
        handle = fopen(file, 'w');
        fprintf(handle, '%s\n', lines{~contains(lines, 'REMOVED')});
        fclose(handle);
    end
    try
        app.test_do('open', file);
        said{k} = '(opened)';
    catch err
        said{k} = err.message;
    end
end
t = app.test_access();
refused = all(cellfun(@contains, said, refusals)) && isequaln(t.raw, before.raw) && ~isempty(t.sweep_result);
checks(end + 1) = check('G26 what SNR and JNR refer to: labels, notes, loading, a cell run, exports, older files', ...
    port_said && isotropic_said && taken && exported && refused, sprintf(['per port %d, isotropic %d (%d labels), ' ...
    'cell run %d, exports %d, older files refused %d: "%s" / "%s"'], port_said, isotropic_said, ...
    numel(t.reference_labels), taken, exported, refused, said{:}));
app.test_do('edit', {'power', 'reference'}, 'port');       % as shipped, for the checks below

% ── G21 ──
app.test_do('edit', {'jammer_map', 'step_deg'}, 30);
app.test_do('edit', {'run', 'settle_packets'}, 5);
app.test_do('edit', {'run', 'scored_packets_min'}, 5);
app.test_do('edit', {'sweep', 'workers'}, 0);
app.test_do('single_run');
t = app.test_access();
snr_before = t.raw.power.snr_port_db;
seen = containers.Map({'calls', 'ok', 'text'}, {0, true, ''});
app.test_do('during', @(a) browse(a, seen, snr_before));
app.test_do('map');
app.test_do('during', []);
t = app.test_access();
browsed = seen('calls') > 0 && seen('ok') && ~t.busy && ~isempty(t.map_result) && ~t.map_result.cancelled && ...
    t.map_result.config.power.snr_port_db == snr_before && t.raw.power.snr_port_db == snr_before + 1 && ...
    strcmp(t.run_bar.cancel.Visible, 'off') && all(strcmp(get(t.run_buttons, 'Enable'), 'on'));
app.test_do('step', 1 - t.player.packet);               % the player, started while a map runs
first = containers.Map({'started'}, {false});
app.test_do('during', @(a) start_player(a, first));
app.test_do('map');
app.test_do('during', []);
t = app.test_access();
played = t.player.packet > 1 && ~t.map_result.cancelled && ~t.player.playing && strcmp(t.player.button, 'Play');
app.test_do('during', @(a) a.test_do('cancel'));
app.test_do('map');
app.test_do('during', []);
t = app.test_access();
cancelled = t.map_result.cancelled && ~t.busy;
app.test_do('during', @(a) a.test_do('edit', {'run', 'settle_packets'}, 6));
app.test_do('mc');                                    % Setup changed meanwhile: its result is not shown
app.test_do('during', []);
t = app.test_access();
dropped = isempty(regexp(t.mc_verdict, '^(Agrees|Close|Disagrees):', 'once')) && ~t.busy;
events = 'no pool here';
handled = true;
if ~isempty(ver('parallel'))                          % ticks between two redraws of the bar while a pool works
    app.test_do('edit', {'run', 'settle_packets'}, 30);   % long enough to count redraws: 10 packets end with 2 or 3
    app.test_do('edit', {'run', 'scored_packets_min'}, 60);
    app.test_do('edit', {'sweep', 'workers'}, 2);
    if isempty(gcp('nocreate'))
        parpool(2);
    end
    ticks = containers.Map({'last', 'longest', 'n'}, {[], 0, 0});
    app.test_do('during', @(a) tick(ticks));
    app.test_do('single_run');
    app.test_do('during', []);
    handled = ticks('n') >= 3 && ticks('longest') < 2;
    events = sprintf('%d redraws, at most %.1f s apart', ticks('n'), ticks('longest'));
end
app.test_do('edit', {'sweep', 'workers'}, 0);
app.test_do('during', @(a) a.test_do('close'));
app.test_do('map');
closed = ~isvalid(app.fig);
checks(end + 1) = check('G21 a run leaves the window usable; Cancel and closing stop it', ...
    browsed && played && cancelled && dropped && handled && closed, sprintf(['browsed %d (%d looks, "%s"), player to packet %d, cancelled %d, outdated check dropped %d, closed %d; ' ...
    'events with a pool: %s'], browsed, seen('calls'), seen('text'), t.player.packet, cancelled, dropped, closed, events));
checks(end + 1) = aligned_check;
checks(end + 1) = spectrogram_check;
checks(end + 1) = elements_check;
checks(end + 1) = ran_check;
end

function browse(app, seen, snr_before)
% What a user may do while a run goes on, tried once.
seen('calls') = seen('calls') + 1;
if seen('calls') > 1
    return
end
t = app.test_access();
off = all(strcmp(get(t.run_buttons, 'Enable'), 'off')) && t.busy && strcmp(t.run_bar.cancel.Enable, 'on');
app.test_do('run_tab');                               % refused: no second run
t.tabs.SelectedTab = t.tabs.Children(3);
app.test_do('hover', 'packets', 3, 20);
app.test_do('edit', {'power', 'snr_port_db'}, snr_before + 1);
t = app.test_access();
still = t.busy && ~isempty(t.single_result) && all(strcmp(get(t.run_buttons, 'Enable'), 'off'));
seen('ok') = off && still;
seen('text') = t.run_text;
end

function start_player(app, first)
if ~first('started')
    first('started') = true;
    app.test_do('play', 'fast');                      % returns at once: the run moves the player
end
end

function tick(ticks)
if ~isempty(ticks('last'))
    ticks('longest') = max(ticks('longest'), toc(ticks('last')));
end
ticks('last') = tic;
ticks('n') = ticks('n') + 1;
end

function text = to_list(values)
% A list as typed in its field.
text = strjoin(arrayfun(@(v) sprintf('%g', v), values, 'UniformOutput', false), ', ');
end

function c = check(name, ok, detail)
c = struct('name', name, 'ok', logical(ok), 'detail', detail, 'skipped', false);
end

function text = pick_text(condition, if_true, if_false)
if condition
    text = if_true;
else
    text = if_false;
end
end

function c = skip(name, detail)
c = struct('name', name, 'ok', true, 'detail', detail, 'skipped', true);
end
