classdef NotMyJamApp < handle
% ══════════════════════════════════════════════════════════════════
% NOTMYJAMAPP
% The bench's window: one configuration behind four tabs (Setup, Loading
% calculator, Single run, Sweep), menus (File, View, Run, Help), and a
% status bar with every warning in force.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   app = NotMyJamApp(config_path)
%   app = NotMyJamApp(config_path, 'test', true)    % tests and figures
%   app = NotMyJamApp(config_path, 'theme', 'light')
%
%   THE STATE IS THE CONFIGURATION, as read_config returns it. Every field
%   on the Setup tab is bound to one key; a change is written into it and
%   the whole configuration is validated again (validate_config). Invalid:
%   the status bar shows the error and the run buttons are off. Save writes
%   it back with write_config (the shipped comments, every key).
%   Arrays are loaded only when something needs them (a geometry check, a
%   run, the calculator), and kept for the session.
%
%   THE SETUP TAB is a column of sections that open and close; a closed
%   one shows its settings in one line. A section's header is tinted by its
%   group (GROUPS: the array, the scene, the methods, the run). An error opens its section and
%   marks its field. Every field has a tooltip (meaning, unit, validated
%   value) and every section a "?" that opens its documentation.
%
%   A RUN DOES NOT LOCK THE WINDOW. Its progress and a Cancel button are in
%   the top bar (begin_run, progress, end_run); progress lets the window
%   handle its events, so results stay open to browse. A run works on the
%   configuration it started with. Until it ends nothing else can run and
%   no other configuration opens (refuse_busy); closing the window stops
%   it first. Reading an array's files still holds the window.
%
%   THE WINDOW REMEMBERS (MATLAB preferences, group not_my_jam): its
%   theme, size and place (maximized the first time), tab, open sections
%   and recent configurations. In test mode it opens at FIG_SIZE.
%   Dark theme: R2025a+ (MATLAB themes); older releases draw light. The
%   exports are always drawn light.
%
%   Programmatic uifigure, base MATLAB R2020a: caxis not clim, no uilabel
%   WordWrap, no uifigure Icon before R2020b.
%
%   Inputs:
%       config_path : the configuration to open.
%       options     : name-value pairs:
%           'test'  : true: preferences neither read nor written, and the
%                     help opens no browser (default false).
%           'theme' : 'dark' | 'light'; default the remembered one, else
%                     dark.

    properties (Constant, Access = private)
        REFERENCES = {'port', 'per port: compare algorithms'; 'isotropic', 'isotropic: compare arrays'};
        FIG_SIZE = [1360, 860];
        COMPONENTS = {'Copol', 'Cross', 'Theta', 'Phi'};
        VALIDATED = struct('forgetting_lambda', 0.9, 'block_us', 4, 'quiet_threshold_db', 3, ...
                           'gap_mvdr_loading', 1, 'f1_threshold_db', 2);
        SECONDS_PER_SAMPLE = 0.045 / 2080;   % measured: a Wi-Fi 20 MHz step (2080 samples), irregular_array_4, one worker
        SINGLE_SECONDS_PER_SAMPLE = 0.01 / 2080;   % measured: the same step in a single run's loop, 0.008 (CW) to 0.012 (chirp)
        POOL_WORTH_S = 30;                   % a single run shorter than this does not start the pool: the start takes 20 s or more
        SECONDS_PER_PREVIEW = 0.009;         % measured: one direction and build of a jammer map, irregular_array_4, one core
        PROGRESS_INTERVAL_S = 0.2;           % the progress bar's redraws, at most this often
        COLOURS = struct('error', [0.75, 0.1, 0.1], 'warning', [0.62, 0.42, 0], 'ok', [0.1, 0.45, 0.1], ...
                         'error_field', [1, 0.85, 0.85], 'muted', [0.35, 0.35, 0.35]);
        COLOURS_DARK = struct('error', [1, 0.45, 0.45], 'warning', [0.98, 0.75, 0.3], 'ok', [0.45, 0.85, 0.45], ...
                              'error_field', [0.45, 0.13, 0.13], 'muted', [0.75, 0.75, 0.75]);
        PREFS = 'not_my_jam';                % the MATLAB preference group
        HEADER_HEIGHT = 28;
        RUN_BAR_WIDTH = 560;                 % the run's label, bar and Cancel in the top bar (px)
        RUN_BAR_COLOUR = [0.16, 0.53, 0.86];
        PANEL_BORDER = 2;                    % a panel's border, top and bottom (px)
        N_RECENT = 8;
        BEAM_VIEWS = {'2D map (theta, phi)', 'cut at constant theta', 'cut at constant phi'};
        PLAYER_SPEEDS = {'slow', 3; 'normal', 8; 'fast', 15};     % the player's packets per second
        WEIGHT_VIEWS = {'lines: over the run', 'dials: the packet shown', 'tiles: the packet shown'};
        LEFT_PLOTS = {'MER or SINR per packet', 'spectrogram: the jammer alone', ...
                      'spectrogram: received at element 1', 'spectrogram: after the method shown'};
        LEFT_SPANS = {'the whole run', 'the packet shown'};       % a spectrogram's time span
        BEAM_THROUGH = {'the jammer', 'the signal', 'a value', 'the clicked point'};
        % The Setup tab's section groups: the header's tint and the key's text,
        % light and dark. Red is kept for errors.
        GROUPS = struct( ...
            'array',   struct('label', 'array and its errors', 'tint', [211, 239, 229] / 255, ...
                              'tint_dark', [15, 74, 59] / 255, 'text', [15, 110, 86] / 255, ...
                              'text_dark', [93, 202, 165] / 255), ...
            'scene',   struct('label', 'scene: directions, power, jammer, link', 'tint', [228, 226, 251] / 255, ...
                              'tint_dark', [54, 48, 106] / 255, 'text', [83, 74, 183] / 255, ...
                              'text_dark', [175, 169, 236] / 255), ...
            'methods', struct('label', 'methods', 'tint', [248, 220, 230] / 255, ...
                              'tint_dark', [90, 34, 56] / 255, 'text', [153, 53, 86] / 255, ...
                              'text_dark', [237, 147, 177] / 255), ...
            'run',     struct('label', 'run', 'tint', [230, 230, 230] / 255, ...
                              'tint_dark', [58, 58, 58] / 255, 'text', [94, 94, 94] / 255, ...
                              'text_dark', [179, 179, 179] / 255));
    end

    properties (Access = public)
        fig
    end

    properties (Access = private)
        raw = struct()
        config_path = ''
        config_folder = ''
        cfg = []
        cfg_warnings = {}
        cfg_error = ''
        geometry_note = ''
        geometry_warnings = {}
        geometry_verdict = ''                % after a check: whether the jammer is inside the main beam
        sweep_loading_note                   % the L the sweep's max SINR uses
        sweep_pairs_note                     % what a direction pair is
        range_dialog = []                    % the last range dialog (tests)
        search_window = []                   % Help > Search
        search_parts = []                    % its query field, result list and preview
        search_index = []                    % the docs' sections (docs/search_index.json)
        search_found = []                    % the results shown
        modified = false
        models
        bindings = struct('path', {}, 'widget', {}, 'kind', {})
        single_result = []
        single_model = []
        sweep_result = []
        calc = []
        seconds_per_sample
        single_seconds_per_sample

        title_label
        status_label
        tabs
        setup_tab
        calc_tab
        single_tab
        sweep_tab
        array_table
        geometry_label
        run_label
        pairs_table
        sweep_estimate
        calc_array
        calc_signal
        calc_snr
        calc_out
        calc_mc_label
        calc_mc_table
        calc_mc_ax
        calc_mc = []
        calc_window_ax
        calc_loss_ax
        single_array
        single_estimate
        single_metric
        single_seed
        single_method
        single_packet
        single_slider                        % the player: the packet the patterns and the weights show
        single_play
        single_speed
        single_views                         % the tab group: beam pattern, weights, summary table
        playing = false                      % the player runs (on_play's loop)
        weight_axes                          % [amplitude, phase]
        weight_players = {}                  % what gui_plots('weights_at') moves, one per axes
        weight_view                          % lines, dials or tiles
        weight_holders                       % the panels of the lines and of the dials and tiles
        element_ax                           % the dials or the tiles
        element_player = []                  % what gui_plots('elements_at') moves
        packet_cursors = gobjects(0)         % the player's packet on the two plots on the left
        left_plot                            % what the upper plot on the left shows
        left_span                            % a spectrogram's time span
        left_help                            % its "?"
        signals = []                         % the shown run's samples (single_signals)
        preview_ax                           % Setup > Jammer's spectrogram
        preview_key = {}                     % the settings it was drawn for
        ran_lines                            % what each result ran with: single, sweep, map
        single_packets_ax
        single_strip_ax
        single_beam_ax
        single_view
        single_through
        single_angle
        single_point = []                    % [theta, phi] clicked on the 2D map (deg)
        last_cut = 'cut at constant theta'   % the cut a click on the map opens
        single_table
        sweep_array
        sweep_reference
        sweep_metric
        sweep_rate
        sweep_axes
        sweep_hover
        sweep_auto                           % the colour scale: automatic, or min and max
        sweep_min
        sweep_max
        sweep_unit
        sweep_limits = struct('dB', [], 'Mbps', [])   % chosen [min, max] per unit; [] automatic
        sweep_raw = []                       % the configuration the sweep ran with
        map_tab
        map_result = []
        map_raw = []                         % the configuration the map ran with
        map_array
        map_reference
        map_metric
        map_axes
        map_panels                           % the panels under the maps (show_map_readout)
        files_note                           % what the arrays' folders hold, and whether they match
        array_problems = {}                  % the folders do not match, or a load failed
        array_warnings = {}
        load_errors                          % model_key -> why the last load failed
        map_auto                             % the colour scale: automatic, or min and max
        map_min
        map_max
        map_unit
        map_mode_note                        % what the SNR and JNR refer to, and what that is for
        map_array_table                      % one row per array: its gains, its MER with no jammer
        map_limits = struct('dB', [], 'level', [], 'Mbps', [])   % chosen [min, max] of a loss, a level, a rate; [] automatic
        map_table
        map_table_note
        map_guard_box
        map_estimate
        map_signal_note
        single_raw = []                      % the configuration the single run ran with
        run_buttons = gobjects(0)
        progress_clock = []                  % tic of the progress bar's last redraw
        busy = false                         % a run is in progress
        run_title = ''                       % its name in the bar
        cancel_requested = false
        close_pending = false                % close the window once the run has stopped
        run_bar                              % the bar's widgets: label, track, grid, fill, cancel
        play_looping = false                 % on_play's loop is active, or suspended under a run
        play_clock = []                      % tic of the player's last packet, during a run
        during_run = []                      % tests: called at each redraw of the bar

        test_mode = false
        prefs
        home = ''                            % the package folder (docs/, examples/), '' if unknown
        theme = 'light'
        sections = struct('key', {}, 'title', {}, 'note', {}, 'header', {}, 'panel', {}, ...
                          'column', {}, 'row', {}, 'height', {}, 'help', {}, 'group', {}, 'buttons', {})
        key_labels = struct('group', {}, 'label', {})   % the Setup tab's colour key
        marked = {}                          % widgets and table cells marked with the error
        last_help = ''
        menu_examples
        menu_recent
        menu_dark
        tiles_grid
        tiles = struct('name', {}, 'value', {}, 'detail', {})
        jammer_preset
        link_preset
        link_note
        power_note                           % Setup > Power: the choice's purpose, each array's levels both ways
        reference_labels = struct('label', {}, 'format', {})   % labels naming what SNR and JNR refer to
        single_tab_grid
    end

    % ══════════════════════════════════════════════════════════════
    methods (Access = public)

        function obj = NotMyJamApp(config_path, varargin)
            options = struct('test', false, 'theme', '');
            for k = 1:2:numel(varargin)
                if ~isfield(options, varargin{k})
                    error('NotMyJamApp:Option', 'Unknown option %s.', varargin{k});
                end
                options.(varargin{k}) = varargin{k + 1};
            end
            obj.test_mode = options.test;
            obj.models = containers.Map();
            obj.load_errors = containers.Map();
            obj.seconds_per_sample = NotMyJamApp.SECONDS_PER_SAMPLE;
            obj.single_seconds_per_sample = NotMyJamApp.SINGLE_SECONDS_PER_SAMPLE;
            obj.prefs = obj.load_prefs();
            obj.theme = 'light';
            if themes_supported()
                obj.theme = obj.prefs.theme;
                if ~isempty(options.theme)
                    obj.theme = options.theme;
                end
            end
            obj.home = find_home(config_path);
            obj.build_window();
            try
                obj.open_config(config_path);
            catch err
                delete(obj.fig);                     % no empty window left behind
                rethrow(err);
            end
            obj.restore_window();
        end

        function run(obj)
        % Block until the window is closed.
            if isvalid(obj.fig)
                uiwait(obj.fig);
            end
        end
    end

    % ══════════════════════════════════════════════════════════════
    % HIDDEN: TEST ACCESS (tests/test_gui only)
    % ══════════════════════════════════════════════════════════════
    methods (Hidden)

        function t = test_access(obj)
        % The app's state and actions, for a headless test.
            text = @(area) strjoin(cellstr(area.Value), ' ');
            t = struct('raw', obj.raw, 'cfg', obj.cfg, 'cfg_error', obj.cfg_error, ...
                'status', text(obj.status_label), 'geometry', text(obj.geometry_label), ...
                'single_result', obj.single_result, 'sweep_result', obj.sweep_result, 'calc', obj.calc, ...
                'sweep_limits', obj.sweep_limits, 'sweep_scale', [obj.sweep_min.Value, obj.sweep_max.Value], ...
                'sweep_auto', obj.sweep_auto.Value, 'sweep_clim', obj.sweep_axes(1).CLim, ...
                'calc_out', text(obj.calc_out), 'modified', obj.modified, 'bindings', {obj.bindings}, ...
                'busy', obj.busy, 'run_text', obj.run_bar.label.Text, 'run_bar', obj.run_bar, ...
                'run_buttons', obj.run_buttons, 'sweep_hover', text(obj.sweep_hover), ...
                'theme', obj.theme, 'home', obj.home, 'last_help', obj.last_help, ...
                'sections', struct('key', {obj.sections.key}, 'open', arrayfun(@(x) strcmp(x.panel.Visible, 'on'), ...
                    obj.sections, 'UniformOutput', false), 'header', arrayfun(@(x) x.header.Text, obj.sections, ...
                    'UniformOutput', false), 'help', {obj.sections.help}), ...
                'tab_help', obj.tab_help(), 'tabs', obj.tabs, ...
                'marked', {cellfun(@(m) m.path, obj.marked, 'UniformOutput', false)}, ...
                'tiles', {arrayfun(@(x) sprintf('%s: %s (%s)', x.name.Text, x.value.Text, x.detail.Text), ...
                    obj.tiles, 'UniformOutput', false)}, ...
                'estimate', obj.single_estimate.Text, 'run_tooltip', obj.run_buttons(1).Tooltip, ...
                'example_items', {get(obj.menu_examples.Children, 'Text')}, ...
                'beam_title', {obj.single_beam_ax.Title.String}, 'beam_legend', {beam_legend(obj.single_beam_ax)}, ...
                'beam_angle', obj.single_angle.Value, 'beam_controls', obj.single_angle.Enable, ...
                'beam_view', obj.single_view.Value, 'beam_through', obj.single_through.Value, ...
                'beam_limits', [obj.single_beam_ax.XLim, obj.single_beam_ax.YLim], ...
                'packets_limits', [obj.single_packets_ax.XLim, obj.single_packets_ax.YLim], ...
                'readouts', {{readout_text(obj.single_packets_ax), readout_text(obj.single_beam_ax)}}, ...
                'packets_title', {cellstr(obj.single_packets_ax.Title.String)}, ...
                'mc_verdict', text(obj.calc_mc_label), 'mc_table', {obj.calc_mc_table.Data}, ...
                'window_state', obj.fig.WindowState, 'key', {arrayfun(@(x) x.label.Text, obj.key_labels, ...
                    'UniformOutput', false)}, 'header_colours', {arrayfun(@(x) x.header.BackgroundColor, ...
                    obj.sections, 'UniformOutput', false)}, 'groups', {{obj.sections.group}}, ...
                'table_rows', size(obj.single_table.Data, 1), ...
                'link_note', text(obj.link_note), 'link_items', {obj.link_preset.Items}, ...
                'calc_mc', obj.calc_mc, 'single_model', obj.single_model, ...
                'range_dialog', obj.range_dialog, 'sweep_loading', text(obj.sweep_loading_note), ...
                'search_window', obj.search_window, 'search_found', obj.search_found, ...
                'seed_items', {obj.single_seed.Items}, 'pairs_columns', {obj.pairs_table.ColumnName}, ...
                'loading_items', {obj.bindings(arrayfun(@(b) isequal(b.path, {'sweep', 'loading'}), ...
                    obj.bindings)).widget.Items}, ...
                'player', struct('packet', obj.single_packet.Value, 'slider', obj.single_slider.Value, ...
                    'limits', obj.single_slider.Limits, 'button', obj.single_play.Text, 'playing', obj.playing, ...
                    'axes', obj.weight_axes, 'time_axes', [obj.single_packets_ax, obj.single_strip_ax], ...
                    'cursors', {arrayfun(@(h) h.XData(1), obj.packet_cursors)}, ...
                    'legends', {cellfun(@(p) get(p.texts, 'String'), obj.weight_players, 'UniformOutput', false)}, ...
                    'views', obj.single_views, 'beam_ax', obj.single_beam_ax), ...
                'left', struct('plot', obj.left_plot.Value, 'span', obj.left_span.Value, 'help', obj.left_help.UserData, ...
                    'span_on', obj.left_span.Enable, 'signals', obj.signals), ...
                'left_items', {obj.left_plot.Items}, 'weight_view', obj.weight_view.Value, 'element_player', obj.element_player, ...
                'element_ax', obj.element_ax, 'preview_ax', obj.preview_ax, ...
                'ran', structfun(@(x) {x.text.Text, x.changed.Text}, obj.ran_lines, 'UniformOutput', false), ...
                'map_result', obj.map_result, 'map_table', {obj.map_table.Data}, ...
                'map_columns', {obj.map_table.ColumnName}, 'map_note', text(obj.map_table_note), ...
                'map_hover', obj.map_read_text(), 'map_items', {obj.map_array.Items}, ...
                'files_note', text(obj.files_note), 'array_problems', {obj.array_problems}, 'map_estimate', text(obj.map_estimate), ...
                'map_signal', text(obj.map_signal_note), 'map_clim', obj.map_axes(1).CLim, ...
                'map_mode', text(obj.map_mode_note), 'power_note', text(obj.power_note), ...
                'reference_labels', {arrayfun(@(x) x.label.Text, obj.reference_labels, 'UniformOutput', false)}, ...
                'map_array_table', {obj.map_array_table.Data}, ...
                'map_reference', obj.map_reference.Value, ...
                'map_titles', {arrayfun(@(ax) strjoin(cellstr(ax.Title.String), ' '), obj.map_axes, ...
                    'UniformOutput', false)}, 'map_visible', {arrayfun(@(ax) ax.Visible, obj.map_axes, ...
                    'UniformOutput', false)}, 'map_tab', obj.map_tab);
        end

        function test_do(obj, action, varargin)
        % Run one of the app's actions as its button would.
            switch action
                case 'edit'                     % a bound field's new entry: path (cell), entry
                    k = find(arrayfun(@(b) isequal(b.path, varargin{1}), obj.bindings), 1);
                    widget = obj.bindings(k).widget;
                    widget.Value = varargin{2};
                    obj.on_bound_change(widget, obj.bindings(k).path, obj.bindings(k).kind);
                case 'check_geometry'
                    obj.on_check_geometry();
                case 'compute'
                    obj.on_compute();
                case 'use_loading'
                    obj.on_use_loading();
                case 'single_run'
                    obj.on_single_run();
                case 'beam'                     % method item, packet
                    obj.single_method.Value = varargin{1};
                    obj.on_shown_weights();
                    obj.show_packet(varargin{2});
                    obj.draw_beam();
                case 'view'                     % 'Beam pattern' | 'Weights' | 'Summary table'
                    titles = get(obj.single_views.Children, 'Title');
                    obj.single_views.SelectedTab = obj.single_views.Children(strcmp(titles, varargin{1}));
                    obj.on_single_view();
                case 'left_plot'                % plot item, span item
                    obj.left_plot.Value = varargin{1};
                    obj.left_span.Value = varargin{2};
                    obj.draw_left();
                case 'weight_view'              % view item
                    obj.weight_view.Value = varargin{1};
                    obj.draw_weights();
                case 'play'                     % speed item: from the packet shown to the end, or to 'pause'
                    obj.single_speed.Value = varargin{1};
                    obj.on_play();
                case 'pause'
                    obj.set_playing(false);
                case 'step'                     % packets, + or -
                    obj.on_step(varargin{1});
                case 'beam_view'                % view item, through item[, angle]
                    obj.single_view.Value = varargin{1};
                    obj.single_through.Value = varargin{2};
                    if numel(varargin) > 2
                        obj.single_angle.Value = varargin{3};
                        obj.on_beam_angle();
                    else
                        obj.draw_beam();
                    end
                case 'sweep_cell'               % snr index, jnr index, pair index
                    obj.run_cell(varargin{:});
                case 'scale'                    % 'auto' | 'chosen': the checkbox
                    obj.sweep_auto.Value = strcmp(varargin{1}, 'auto');
                    obj.on_scale('auto');
                case 'scale_field'              % 'min' | 'max', the value typed
                    field = ['sweep_', varargin{1}];
                    previous = obj.(field).Value;
                    obj.(field).Value = varargin{2};
                    obj.on_scale(varargin{1}, previous);
                case 'range'                    % 'snr' | 'jnr', min, max, 'step' | 'points', amount: as Use it
                    obj.apply_range([], {'sweep', [varargin{1}, '_port_db']}, varargin{2:5});
                case 'search'                   % the words: Help > Search, its window left open
                    obj.on_search();
                    obj.search_parts.query.Value = varargin{1};
                    obj.run_search(varargin{1});
                case 'search_open'              % the k-th result, as Open
                    obj.search_parts.list.Value = varargin{1};
                    obj.open_found();
                case 'range_open'               % 'snr' | 'jnr': the dialog, left open (range_dialog)
                    obj.on_range(varargin{1});
                case 'export_sweep'             % path of the .html
                    export_html(obj.sweep_result, varargin{1}, [], obj.sweep_raw, obj.sweep_limits);
                case 'map_click'                % theta, phi (deg)
                    obj.on_map_click([varargin{2}, varargin{1}]);
                case 'hover'                    % 'packets' or 'beam', x, y in the plot's units
                    if strcmp(varargin{1}, 'packets')
                        obj.show_readout(obj.single_packets_ax, obj.packet_readout([varargin{2}, varargin{3}]));
                    else
                        obj.show_readout(obj.single_beam_ax, obj.beam_readout([varargin{2}, varargin{3}]));
                    end
                case 'mc'
                    obj.on_mc();
                case 'sweep'
                    obj.on_sweep(varargin{1});
                case 'map'
                    obj.on_map();
                case 'load_sweep'               % a sweep struct, as loaded from a file
                    obj.show_loaded_sweep(varargin{1});
                case 'open'                     % path, as File > Open
                    obj.open_config(varargin{1});
                case 'map_view'                 % 'level' | 'nojam' | 'oracle', metric item
                    obj.map_reference.Value = varargin{1};
                    obj.map_metric.Value = varargin{2};
                    obj.draw_map();
                case 'map_guard'                % true | false: leave out the guard sector
                    obj.map_guard_box.Value = varargin{1};
                    obj.fill_map_table();
                case 'map_hover'                % theta, phi (deg)
                    obj.show_map_readout(obj.map_readout(varargin{1}, varargin{2}), '');
                case 'sweep_folder'             % row, folder ([]: none)
                    obj.raw.arrays{varargin{1}}.sweep_folder = varargin{2};
                    obj.changed();
                case 'arrays'                   % the list of arrays (cell of struct)
                    obj.raw.arrays = varargin{1};
                    obj.changed();
                case 'during'                   % handle f(app), called while a run goes on; [] for none
                    obj.during_run = varargin{1};
                case 'cancel'
                    obj.on_cancel_run();
                case 'close'
                    obj.modified = false;
                    obj.on_close();
                case 'run_tab'                  % as Ctrl+R
                    obj.run_this_tab();
                case 'check_files'
                    obj.on_check_files();
                case 'map_direction'            % theta, phi (deg): as Run in the click's dialog
                    obj.run_map_direction(varargin{1}, varargin{2});
                case 'export_map'               % kind, path
                    if strcmp(varargin{1}, 'csv')
                        export_csv(obj.map_result, varargin{2});
                    else
                        export_html(obj.map_result, varargin{2}, [], obj.map_raw, obj.map_limits);
                    end
                case 'sweep_view'               % reference, metric, rate
                    obj.sweep_reference.Value = varargin{1};
                    obj.sweep_metric.Value = varargin{2};
                    obj.sweep_rate.Value = varargin{3};
                    obj.draw_sweep();
                case 'export_single'            % kind, path
                    if strcmp(varargin{1}, 'csv')
                        export_csv(obj.single_result, varargin{2});
                    else
                        export_html(obj.single_result, varargin{2}, obj.single_model, obj.single_raw);
                    end
                case 'save_as'                  % path
                    write_config(obj.raw, varargin{1}, obj.config_folder);
                    obj.open_config(varargin{1});
                case 'add_pair'
                    obj.on_add_pair();
                case 'section'                  % key, open (true | false)
                    obj.set_section(varargin{1}, varargin{2});
                case 'preset'                   % the preset's item text
                    obj.on_preset(varargin{1});
                case 'link_preset'              % the link preset's name
                    obj.on_link_preset(varargin{1});
                case 'change_folder'            % row, folder
                    obj.set_array_folder(varargin{1}, varargin{2});
                case 'theme'                    % 'dark' | 'light'
                    obj.set_theme(varargin{1});
                case 'help'                     % page.html#anchor
                    obj.open_help(varargin{1});
                case 'key'                      % key, modifiers (cell)
                    obj.on_key(struct('Key', varargin{1}, 'Modifier', {varargin{2}}));
                otherwise
                    error('NotMyJamApp:TestAction', 'Unknown action %s.', action);
            end
        end
    end

    % ══════════════════════════════════════════════════════════════
    % CONFIGURATION: open, bind, validate, save
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function open_config(obj, config_path)
            raw = read_config(config_path);
            obj.require_fields(raw);                 % else the open configuration stays
            obj.raw = raw;
            obj.config_path = full_path(config_path);
            obj.config_folder = fileparts(obj.config_path);
            obj.modified = false;
            obj.clear_results();
            obj.geometry_note = '';
            obj.geometry_warnings = {};
            if isempty(obj.home)
                obj.home = find_home(obj.config_path);
            end
            obj.populate();
            obj.revalidate();
            obj.add_recent(obj.config_path);
        end

        function require_fields(obj, raw)
        % Every key a field shows is in the file: a file saved by an earlier
        % version may lack one, and its error says what to write.
            paths = [{{'arrays'}, {'geometry', 'pairs'}}, {obj.bindings.path}];
            for k = 1:numel(paths)
                value = raw;
                for name = paths{k}
                    if ~isstruct(value) || ~isfield(value, name{1})
                        error('validate_config:Missing', '%s', missing_key_text(strjoin(paths{k}, '.')));
                    end
                    value = value.(name{1});
                end
            end
            for b = obj.bindings(strcmp({obj.bindings.kind}, 'choice'))    % a list cannot show another value
                value = get_key(raw, b.path);
                choices = b.widget.ItemsData;
                if isempty(choices)
                    choices = b.widget.Items;
                end
                if ~ischar(value) || ~ismember(value, choices)
                    error('validate_config:Key', 'Config key ''%s'': must be one of %s; got ''%s''.', ...
                          strjoin(b.path, '.'), strjoin(choices, ', '), to_text(value));
                end
            end
        end

        function clear_results(obj)
        % No plot, tile or table left from another configuration.
            obj.set_playing(false);
            obj.single_result = [];
            obj.sweep_result = [];
            obj.calc = [];
            obj.calc_mc = [];
            obj.signals = [];
            obj.element_player = [];
            for ax = [obj.single_packets_ax, obj.single_strip_ax, obj.single_beam_ax, obj.weight_axes, obj.element_ax, ...
                      obj.calc_window_ax, obj.calc_loss_ax, obj.calc_mc_ax, obj.sweep_axes]
                cla(ax);
                legend(ax, 'off');
                colorbar(ax, 'off');
                title(ax, '');
            end
            title(obj.calc_window_ax, 'Loading: above cancellation, below the jammer');
            obj.single_table.Data = {};
            obj.single_seed.Items = {'(no run)'};
            obj.single_method.Items = {'(no run)'};
            obj.weight_players = {};
            obj.packet_cursors = gobjects(0);
            delete(obj.tiles_grid.Children);
            obj.tiles = struct('name', {}, 'value', {}, 'detail', {});
            obj.tiles_grid.ColumnWidth = {'1x'};
            uilabel(obj.tiles_grid, 'Text', 'Run to see each method''s result at a glance.', ...
                'HorizontalAlignment', 'center', 'FontAngle', 'italic');
            obj.calc_out.Value = '';
            obj.calc_mc_label.Value = '';
            obj.calc_mc_table.Data = {};
            obj.sweep_hover.Value = 'Run a preview or a simulation.';
            obj.map_result = [];
            for ax = obj.map_axes
                cla(ax);
                colorbar(ax, 'off');
                title(ax, '');
            end
            obj.map_table.Data = {};
            obj.map_array_table.Data = {};
            obj.map_table_note.Value = '';
            obj.show_map_readout([], obj.map_idle_note());
            obj.update_ran_lines();
        end

        function populate(obj)
        % Every bound widget from the configuration.
            for k = 1:numel(obj.bindings)
                b = obj.bindings(k);
                value = get_key(obj.raw, b.path);
                switch b.kind
                    case 'number'
                        b.widget.Value = double(value);
                    case 'logical'
                        b.widget.Value = logical(value);
                    case 'choice'
                        b.widget.Value = char(value);
                    otherwise
                        b.widget.Value = to_text(value);
                end
            end
            obj.populate_arrays();
            obj.populate_pairs();
            obj.update_headers();
        end

        function populate_arrays(obj)
            arrays = obj.raw.arrays;
            data = cell(numel(arrays), 4);
            for k = 1:numel(arrays)
                data(k, :) = {to_text(arrays{k}.name), to_text(arrays{k}.folder), ...
                              to_text(arrays{k}.sweep_folder), to_text(arrays{k}.component)};
            end
            obj.array_table.Data = data;
            names = cellfun(@(a) to_text(a.name), arrays, 'UniformOutput', false);
            if isempty(names)
                names = {'(no array)'};
            end
            % A tab showing results keeps the arrays they were made with.
            dropdowns = [obj.single_array, obj.calc_array];
            if isempty(obj.sweep_result)
                dropdowns(end + 1) = obj.sweep_array;
            end
            if isempty(obj.map_result)
                dropdowns(end + 1) = obj.map_array;
            end
            for dropdown = dropdowns
                previous = dropdown.Value;
                dropdown.Items = names;
                if ismember(previous, names)
                    dropdown.Value = previous;
                else
                    dropdown.Value = names{1};
                end
            end
        end

        function populate_pairs(obj)
            pairs = obj.raw.geometry.pairs;
            if isempty(pairs)
                obj.pairs_table.Data = zeros(0, 4);
            elseif iscell(pairs)
                obj.pairs_table.Data = cell2mat(cellfun(@(r) double(r(:).'), pairs(:), 'UniformOutput', false));
            else
                obj.pairs_table.Data = double(pairs);
            end
        end

        function bind(obj, widget, path, kind)
            obj.bindings(end + 1) = struct('path', {path}, 'widget', widget, 'kind', kind);
            widget.ValueChangedFcn = @(source, ~) obj.on_bound_change(source, path, kind);
            [~, tip] = field_text(strjoin(path, '.'));
            widget.Tooltip = tip;
        end

        function on_bound_change(obj, widget, path, kind)
            try
                value = from_widget(widget.Value, kind);
            catch err
                uialert(obj.fig, err.message, 'Not a valid entry');
                widget.Value = to_text(get_key(obj.raw, path));
                return
            end
            obj.raw = set_key(obj.raw, path, value);
            obj.changed();
        end

        function changed(obj)
            obj.modified = true;
            obj.populate();                         % fields bound to one key in two tabs agree
            obj.revalidate();
        end

        function revalidate(obj)
            try
                [obj.cfg, obj.cfg_warnings] = validate_config(obj.raw, obj.config_folder);
                obj.cfg_error = '';
            catch err
                obj.cfg = [];
                obj.cfg_warnings = {};
                obj.cfg_error = err.message;
            end
            obj.update_array_files();
            obj.show_map_readout([], obj.map_idle_note());
            obj.update_geometry();
            obj.update_estimates();
            obj.update_reference();
            obj.update_sweep_loading();
            obj.update_link_note();
            obj.update_status();
            obj.update_headers();
            obj.update_ran_lines();
            obj.update_jammer_preview();
        end

        function update_status(obj)
            [~, name, ext] = fileparts(obj.config_path);
            mark = '';
            if obj.modified
                mark = ' *';
            end
            obj.title_label.Text = sprintf('Configuration: %s%s%s', name, ext, mark);
            obj.fig.Name = sprintf('not_my_jam %s %s%s%s', char(8212), name, ext, mark);
            enable = ~isempty(obj.cfg) && ~obj.busy;
            set(obj.run_buttons, 'Enable', on_off(enable));
            obj.clear_marks();
            if ~isempty(obj.cfg_error)
                key = error_key(obj.cfg_error);
                where = obj.location(key);
                text = sprintf('Configuration error (%s): %s', where, obj.cfg_error);
                if ~isempty(regexp(key, '^arrays\[\d+\]\.(sweep_)?folder$', 'once'))
                    text = [text, ' Point the array at its CST exports: select its row and press Change folder... ' ...
                            '(or Sweep folder...).'];
                end
                obj.status_label.Value = text;
                obj.status_label.FontColor = obj.colour('error');
                obj.mark_error(key, obj.cfg_error);
                for b = obj.run_buttons(arrayfun(@(x) isa(x, 'matlab.ui.control.Button'), obj.run_buttons))
                    b.Tooltip = ['Fix the configuration first: ', where, '.'];
                end
                return
            end
            for b = obj.run_buttons(arrayfun(@(x) isa(x, 'matlab.ui.control.Button'), obj.run_buttons))
                b.Tooltip = pick(obj.busy, 'A run is in progress: wait for it, or cancel it (top bar).', b.UserData);
            end
            notes = [obj.cfg_warnings(:).', obj.array_warnings(:).', obj.geometry_warnings(:).'];
            for a = obj.cfg.arrays                           % an assumed gain counts with isotropic levels
                if isKey(obj.models, obj.model_key(a))
                    notes = [notes, gain_warnings(obj.cfg, obj.models(obj.model_key(a)))]; %#ok<AGROW>
                end
            end
            if ~obj.cfg.validated
                notes = [{'Advanced values outside the validated settings: every result is flagged.'}, notes];
            end
            if ~isempty(obj.array_problems)                  % the other arrays can still run: no buttons off
                obj.status_label.Value = ['Array error (Setup > Arrays): ', strjoin(obj.array_problems, '  |  ')];
                obj.status_label.FontColor = obj.colour('error');
            elseif isempty(notes)
                obj.status_label.Value = 'Configuration valid. No warnings.';
                obj.status_label.FontColor = obj.colour('ok');
            else
                obj.status_label.Value = ['Warnings: ', strjoin(notes, '  |  ')];
                obj.status_label.FontColor = obj.colour('warning');
            end
        end

        function where = location(obj, key)
        % Where a configuration key is set: 'Setup > Jammer > pulse period (us)'.
            if isempty(key)
                where = 'the configuration file';
                return
            end
            [name, ~] = field_text(key);
            section = section_of(key);
            if ~isempty(section)
                k = find(strcmp({obj.sections.key}, section), 1);
                where = sprintf('Setup > %s', obj.sections(k).title);
            elseif startsWith(key, 'methods.max_sinr_loading.assumed')
                where = 'Loading calculator';
            elseif startsWith(key, 'sweep') || startsWith(key, 'geometry.pairs')
                where = 'Sweep';
            elseif startsWith(key, 'jammer_map')
                where = 'Jammer map';
            else
                where = 'the configuration file';
            end
            if ~isempty(name)
                where = sprintf('%s > %s', where, name);
            end
        end

        function mark_error(obj, key, message)
        % Mark the field (or table cell) the error names, and open its section.
            if isempty(key)
                return
            end
            section = section_of(key);
            if ~isempty(section)
                obj.set_section(section, true);
            end
            tokens = regexp(key, '^(arrays|geometry\.pairs)\[(\d+)\]\.?(\w*)', 'tokens', 'once');
            if ~isempty(tokens)
                row = str2double(tokens{2});
                if strcmp(tokens{1}, 'arrays')
                    table = obj.array_table;
                    column = find(strcmp({'name', 'folder', 'sweep_folder', 'component'}, tokens{3}), 1);
                    if isempty(column)
                        column = 1:4;
                    end
                else
                    table = obj.pairs_table;
                    column = 1:4;
                end
                if row <= size(table.Data, 1)
                    style = uistyle('BackgroundColor', obj.colour('error_field'));   % [MATLAB] uistyle: R2019b+
                    cells = [repmat(row, numel(column), 1), column(:)];
                    addStyle(table, style, 'cell', cells);
                    obj.marked{end + 1} = struct('path', key, 'widget', table, 'kind', 'table');
                end
                return
            end
            for k = find(arrayfun(@(b) strcmp(strjoin(b.path, '.'), key), obj.bindings))
                w = obj.bindings(k).widget;
                if isprop(w, 'BackgroundColor')
                    w.BackgroundColor = obj.colour('error_field');
                end
                w.Tooltip = message;
                obj.marked{end + 1} = struct('path', key, 'widget', w, 'kind', 'field');
            end
        end

        function clear_marks(obj)
            for k = 1:numel(obj.marked)
                m = obj.marked{k};
                if ~isvalid(m.widget)
                    continue
                end
                if strcmp(m.kind, 'table')
                    removeStyle(m.widget);
                    continue
                end
                if isprop(m.widget, 'BackgroundColorMode')      % [MATLAB] R2025a+: back to the theme's colour
                    m.widget.BackgroundColorMode = 'auto';
                elseif isprop(m.widget, 'BackgroundColor')
                    m.widget.BackgroundColor = [1, 1, 1];
                end
                [~, m.widget.Tooltip] = field_text(m.path);
            end
            obj.marked = {};
        end

        function on_save(obj, ask)
            if ask && obj.refuse_busy()              % another name opens another configuration
                return
            end
            path = obj.config_path;
            if ask
                [file, folder] = uiputfile('*.yaml', 'Save the configuration as', path);
                figure(obj.fig);
                if isequal(file, 0)
                    return
                end
                path = fullfile(folder, file);
            end
            try
                write_config(obj.raw, path, obj.config_folder);
            catch err
                uialert(obj.fig, err.message, 'Not saved');
                return
            end
            if ~strcmp(path, obj.config_path)
                obj.open_config(path);           % relative paths now resolve from the new folder
            else
                obj.modified = false;
                obj.update_status();
            end
        end

        function on_load(obj)
            if obj.refuse_busy() || ~obj.may_discard()
                return
            end
            [file, folder] = uigetfile('*.yaml', 'Open a configuration', obj.config_folder);
            figure(obj.fig);
            if isequal(file, 0)
                return
            end
            try
                obj.open_config(fullfile(folder, file));
            catch err
                uialert(obj.fig, err.message, 'Cannot open the configuration');
            end
        end

        function yes = may_discard(obj)
            yes = true;
            if ~obj.modified
                return
            end
            answer = uiconfirm(obj.fig, 'The configuration has unsaved changes. Save them first?', ...
                               'Unsaved changes', 'Options', {'Save', 'Discard', 'Cancel'}, ...
                               'DefaultOption', 1, 'CancelOption', 3);
            switch answer
                case 'Save'
                    obj.on_save(false);
                    yes = ~obj.modified;
                case 'Discard'
                    yes = true;
                otherwise
                    yes = false;
            end
        end

        function on_close(obj)
            if ~obj.may_discard()
                return
            end
            obj.save_prefs();
            if obj.busy                              % end_run closes it, once the run has let go
                obj.close_pending = true;
                obj.on_cancel_run();
                return
            end
            delete(obj.fig);
        end

        function close_others(obj)
        % The search window and a range dialog go with the main window.
            for w = {obj.search_window, obj.range_dialog}
                if ~isempty(w{1}) && isvalid(w{1})
                    delete(w{1});
                end
            end
        end
    end

    % ══════════════════════════════════════════════════════════════
    % ARRAYS AND GEOMETRY
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function on_array_edit(obj, event)
            row = event.Indices(1);
            column = event.Indices(2);
            keys = {'name', 'folder', 'sweep_folder', 'component'};
            value = event.NewData;
            if column == 3 && isempty(strtrim(value))
                value = [];
            end
            obj.raw.arrays{row}.(keys{column}) = value;
            obj.populate_arrays();
            obj.changed();
        end

        function on_add_array(obj)
            folder = uigetdir(obj.config_folder, 'The folder of CST element exports (one file per element)');
            figure(obj.fig);
            if isequal(folder, 0)
                return
            end
            [~, name] = fileparts(folder);
            obj.raw.arrays{end + 1} = struct('name', name, 'folder', folder, 'sweep_folder', [], 'component', '');
            obj.populate_arrays();
            obj.changed();
            uialert(obj.fig, sprintf(['Added %s. Choose its polarization component in the table (Copol / ' ...
                'Cross for patch arrays, Theta / Phi for dipoles). If its frequency sweep is in another folder, ' ...
                'point to it with Sweep folder...'], name), 'Array added', 'Icon', 'info');
        end

        function on_browse_sweep(obj)
            row = obj.selected_array_row();
            if isempty(row)
                return
            end
            folder = uigetdir(obj.config_folder, 'The CST frequency sweep of this array (all frequencies in one folder)');
            figure(obj.fig);
            if isequal(folder, 0)
                return
            end
            obj.raw.arrays{row}.sweep_folder = folder;
            obj.populate_arrays();
            obj.changed();
        end

        function on_change_folder(obj)
            row = obj.selected_array_row();
            if isempty(row)
                return
            end
            start = obj.config_folder;
            current = to_text(obj.raw.arrays{row}.folder);
            if ~isempty(current) && exist(fileparts(fullfile(obj.config_folder, current)), 'dir')
                start = fileparts(fullfile(obj.config_folder, current));
            end
            folder = uigetdir(start, 'The folder of CST element exports (one file per element)');
            figure(obj.fig);
            if isequal(folder, 0)
                return
            end
            obj.set_array_folder(row, folder);
        end

        function set_array_folder(obj, row, folder)
            obj.raw.arrays{row}.folder = folder;
            obj.populate_arrays();
            obj.changed();
        end

        function on_remove_array(obj)
            row = obj.selected_array_row();
            if isempty(row)
                return
            end
            obj.raw.arrays(row) = [];
            obj.populate_arrays();
            obj.changed();
        end

        function row = selected_array_row(obj)
            row = [];
            selection = obj.array_table.Selection;          % [MATLAB] uitable Selection: R2019b+
            if ~isempty(selection)
                row = selection(1);
            elseif numel(obj.raw.arrays) == 1
                row = 1;
            else
                uialert(obj.fig, 'Select a row of the array table first.', 'Which array?');
            end
        end

        function index = array_index(obj, dropdown)
            index = find(strcmp({obj.cfg.arrays.name}, dropdown.Value), 1);
            if isempty(index)
                index = 1;
            end
        end

        function key = model_key(obj, a)
            key = sprintf('%s|%s|%s|%.12g', a.folder, a.sweep_folder, a.component, obj.cfg.carrier_hz);
        end

        function model = get_model(obj, index)
        % The array, loaded once per session (its folder, sweep and component).
        % A load that fails is remembered for the Arrays section's note.
            a = obj.cfg.arrays(index);
            key = obj.model_key(a);
            if isKey(obj.models, key)
                model = obj.models(key);
                return
            end
            if obj.busy                                          % part of a run: its bar says so
                obj.show_progress(0, sprintf('%s: reading %s', obj.run_title, a.name));
                drawnow;
            else
                obj.begin_run(sprintf('Reading %s', a.name), false);
                closer = onCleanup(@() obj.end_run());
            end
            try
                model = array_load(a, obj.cfg.carrier_hz);
            catch err
                obj.load_errors(key) = err.message;
                obj.update_array_files();
                obj.update_status();
                rethrow(err);
            end
            if isKey(obj.load_errors, key)
                remove(obj.load_errors, key);
            end
            obj.models(key) = model;
            obj.update_sweep_loading();                          % its L can now be given in numbers
            obj.update_reference();                              % and its levels both ways
            obj.update_array_files();
            obj.update_status();
        end

        function models = get_models(obj)
        % Every array of the configuration.
            models = cell(1, numel(obj.cfg.arrays));
            for a = 1:numel(models)
                models{a} = obj.get_model(a);
            end
        end

        function update_array_files(obj)
        % The note under the array table: what each array's folders hold, and
        % whether they fit together (check_array_files, by the file names;
        % once loaded, by the patterns too).
            obj.array_problems = {};
            obj.array_warnings = {};
            if isempty(obj.cfg)
                obj.files_note.Value = 'The folders are checked once the configuration has no error (see the status bar).';
                obj.files_note.FontColor = obj.colour('muted');
                return
            end
            lines = cell(1, numel(obj.cfg.arrays));
            for k = 1:numel(obj.cfg.arrays)
                a = obj.cfg.arrays(k);
                key = obj.model_key(a);
                [problems, note, warnings] = check_array_files(a, obj.cfg.carrier_hz, 1e6 * obj.cfg.link.samples_per_us);
                if isempty(problems) && isKey(obj.load_errors, key)
                    problems = {strrep(obj.load_errors(key), [a.name, ': '], '')};
                end
                named = @(texts) cellfun(@(x) sprintf('%s: %s', a.name, x), texts, 'UniformOutput', false);
                obj.array_problems = [obj.array_problems, named(problems)];
                obj.array_warnings = [obj.array_warnings, named(warnings)];
                if ~isempty(problems)
                    lines{k} = sprintf('%s: ERROR: %s.', a.name, strjoin(problems, '; '));
                else
                    state = 'names match, patterns not compared yet';
                    if isKey(obj.models, key)
                        state = 'all matches';
                    end
                    lines{k} = sprintf('%s: %s; %s.', a.name, note, state);
                    if ~isempty(warnings)
                        lines{k} = sprintf('%s: %s. WARNING: %s.', a.name, note, warnings{1});
                    end
                end
            end
            obj.files_note.Value = lines;
            if ~isempty(obj.array_problems)
                obj.files_note.FontColor = obj.colour('error');
            elseif ~isempty(obj.array_warnings)
                obj.files_note.FontColor = obj.colour('warning');
            else
                obj.files_note.FontColor = obj.colour('ok');
            end
        end

        function failed = on_check_files(obj)
        % Check files: read every array again and compare its folders.
            failed = {};
            if obj.refuse_busy()
                return
            end
            if isempty(obj.cfg)
                uialert(obj.fig, obj.cfg_error, 'Fix the configuration first');
                return
            end
            for k = 1:numel(obj.cfg.arrays)
                key = obj.model_key(obj.cfg.arrays(k));
                if isKey(obj.models, key)
                    remove(obj.models, key);                     % the files may have changed
                end
                try
                    obj.get_model(k);
                catch err
                    failed{end + 1} = err.message; %#ok<AGROW>
                end
            end
            if ~isempty(failed)
                uialert(obj.fig, strjoin(failed, newline), 'The arrays'' files');
            end
        end

        function update_geometry(obj)
        % The live check: needs the array, so it runs only when it is loaded
        % (or on Check).
            obj.geometry_warnings = {};
            obj.geometry_verdict = '';
            if isempty(obj.cfg)
                obj.geometry_label.Value = 'Geometry: the configuration has an error (see the status bar).';
                return
            end
            index = obj.array_index(obj.single_array);
            a = obj.cfg.arrays(index);
            key = sprintf('%s|%s|%s|%.12g', a.folder, a.sweep_folder, a.component, obj.cfg.carrier_hz);
            if ~isKey(obj.models, key)
                obj.geometry_label.Value = sprintf('Geometry of %s: press Check to load the array and check it.', a.name);
                return
            end
            obj.check_geometry_now(obj.models(key));
        end

        function on_check_geometry(obj, reveal)
        % Check: load the array and check the directions. From the Run menu
        % (reveal), the Directions section opens on its result.
            if isempty(obj.cfg)
                return
            end
            if nargin > 1 && reveal
                obj.reveal_section('directions');
            end
            try
                model = obj.get_model(obj.array_index(obj.single_array));
                obj.check_geometry_now(model);
            catch err
                uialert(obj.fig, err.message, 'Geometry');
            end
            obj.update_status();
            obj.update_headers();
        end

        function reveal_section(obj, key)
        % Open a section and scroll its column to it.
            obj.set_section(key, true);
            x = obj.sections(strcmp({obj.sections.key}, key));
            drawnow;
            try
                scroll(x.column, x.header);                      % [MATLAB] to a component: not in R2020a
            catch
                try
                    scroll(x.column, 'top');
                catch                                            % not a scrolling column: nothing to do
                end
            end
        end

        function check_geometry_now(obj, model)
            pair = [obj.cfg.geometry.signal, obj.cfg.geometry.jammer];
            try
                [profile, warnings] = check_geometry(model, pair, 1e6 * obj.cfg.link.samples_per_us);
            catch err
                obj.geometry_label.Value = ['Geometry: ', err.message];
                obj.geometry_warnings = {err.message};
                obj.geometry_verdict = 'checked: refused, see the section';
                return
            end
            obj.geometry_warnings = warnings;
            verdict = 'the jammer is outside the main beam';
            obj.geometry_verdict = 'checked: outside the main beam';
            if profile.is_jammer_in_beam
                verdict = 'JAMMER INSIDE THE MAIN BEAM';
                obj.geometry_verdict = 'checked: JAMMER INSIDE THE MAIN BEAM';
            end
            obj.geometry_label.Value = { ...
                sprintf('%s: signal and jammer %.1f deg apart; guard sector %.1f deg (3 dB beamwidths %.1f in theta, %.1f across): %s.', ...
                    model.name, profile.separation_deg, profile.guard_deg, profile.hpbw_theta_deg, ...
                    profile.hpbw_phi_deg, verdict), ...
                sprintf('Signal direction %.1f dB from the array''s best direction (refused below -40 dB); element spread s = %.2f of N = %d.', ...
                    profile.visibility_db, profile.element_spread, model.n_elements)};
        end

        function update_estimates(obj)
            if isempty(obj.cfg)
                obj.run_label.Value = '';
                obj.single_estimate.Text = '';
                obj.sweep_estimate.Value = '';
                obj.map_estimate.Value = '';
                obj.map_signal_note.Value = '';
                return
            end
            r = obj.cfg.run;
            n_runs = numel(r.seeds);
            per_packet = obj.cfg.link.step_samples * obj.seconds_per_sample;   % the run time grows with the samples
            [workers, seconds] = obj.single_workers(obj.cfg);
            seconds = seconds / max(1, min(n_runs, workers));
            obj.run_label.Value = sprintf(['Run length: %d packets (settle %d + scored %d) = %.1f ms of link. ' ...
                'A single run: %d seeds.'], r.n_steps, r.settle_packets, r.n_scored, ...
                r.n_steps * obj.cfg.link.step_samples / obj.cfg.link.samples_per_us / 1e3, n_runs);
            pool_note = '';
            if workers > 0 && ~pool_running()
                pool_note = ', plus 20 s or more to start the pool';
            end
            obj.single_estimate.Text = sprintf('%d runs x %d packets: about %s%s', n_runs, r.n_steps, ...
                                               duration_text(seconds), pool_note);
            n_cells = numel(obj.cfg.sweep.snr_port_db) * numel(obj.cfg.sweep.jnr_port_db);
            n_sweep = numel(obj.cfg.arrays) * size(obj.cfg.geometry.pairs, 1) * n_runs * n_cells;
            seconds = n_sweep * r.n_steps * per_packet / max(1, obj.cfg.sweep.workers);
            obj.sweep_estimate.Value = sprintf(['%d cells x %d pairs x %d seeds x %d arrays = %d runs of %d packets.' ...
                ' Simulate: about %s with %d workers (fewer if no pool). Preview: seconds.'], n_cells, ...
                size(obj.cfg.geometry.pairs, 1), n_runs, numel(obj.cfg.arrays), n_sweep, r.n_steps, ...
                duration_text(seconds), obj.cfg.sweep.workers);
            [theta, phi] = bench_map_directions(obj.cfg.jammer_map);
            n_previews = numel(theta) * numel(phi) * n_runs * numel(obj.cfg.arrays);
            obj.map_estimate.Value = sprintf(['%d directions (%d in theta x %d in phi) x %d builds x %d arrays = ' ...
                '%d previews: about %s.'], numel(theta) * numel(phi), numel(theta), numel(phi), n_runs, ...
                numel(obj.cfg.arrays), n_previews, duration_text(n_previews * NotMyJamApp.SECONDS_PER_PREVIEW));
            loading = 'loading as in Setup';
            if power_reference(obj.cfg).is_isotropic && strcmp(obj.cfg.loading.source, 'rule')
                loading = 'loading: the rule, at each array''s gain';
            end
            obj.map_signal_note.Value = { ...
                sprintf('Runs %s (Setup > Arrays).', strjoin({obj.cfg.arrays.name}, ', ')), ...
                sprintf('Signal at theta %g, phi %g deg; %s.', obj.cfg.geometry.signal, loading)};
        end

        function update_reference(obj)
        % What the SNR and JNR refer to (Setup > Power): on every label that
        % names one, and in the notes, with each loaded array's levels both ways.
            name = obj.raw.power.reference;
            if ~ismember(name, {'port', 'isotropic'})
                return                                           % the status bar names the error
            end
            words = power_reference(name);
            for x = obj.reference_labels
                x.label.Text = sprintf(x.format, words.short);
            end
            obj.map_mode_note.Value = words.purpose;
            lines = {words.purpose};
            if ~isempty(obj.cfg)
                for a = obj.cfg.arrays
                    lines{end + 1} = obj.levels_text(a, words); %#ok<AGROW>
                end
            end
            obj.power_note.Value = lines;
        end

        function text = levels_text(obj, a, words)
        % One array's mean element gains and Setup's SNR and JNR both ways.
            key = obj.model_key(a);
            if ~isKey(obj.models, key)
                text = sprintf('%s: its levels show once it is loaded (Directions > Check, or a run).', a.name);
                return
            end
            model = obj.models(key);
            gain = [element_gain_dbi(model, obj.cfg.geometry.signal), element_gain_dbi(model, obj.cfg.geometry.jammer)];
            set_level = [obj.cfg.power.snr_port_db, obj.cfg.power.jnr_port_db];
            if words.is_isotropic
                other = set_level + gain;
                where = 'per port';
            else
                other = set_level - gain;
                where = 'at an isotropic antenna';
            end
            text = sprintf(['%s: element gain %.1f dBi to the signal, %.1f to the jammer: SNR %g, JNR %g dB %s = ' ...
                'SNR %.1f, JNR %.1f dB %s.'], a.name, gain, set_level, words.where, other, where);
            if model.power_is_assumed
                text = [text, ' WARNING: a V/m export, its gain assumes CST''s default 0.5 W input; ', ...
                        pick(words.is_isotropic, 'an error moves its results dB for dB.', 'per port this cancels.')];
            end
        end

        function label = referred_label(obj, parent, format)
        % A label naming what the SNR or JNR refers to: %s in its format.
            label = uilabel(parent, 'Text', sprintf(format, 'per port'));
            obj.reference_labels(end + 1) = struct('label', label, 'format', format);
        end

        function on_pairs_edit(obj)
            data = obj.pairs_table.Data;
            if isempty(data)
                obj.raw.geometry.pairs = [];
            else
                obj.raw.geometry.pairs = num2cell(data, 2).';
            end
            obj.changed();
        end

        function on_add_pair(obj)
            data = obj.pairs_table.Data;
            if isempty(data)
                data = [obj.cfg_value('geometry.signal'), obj.cfg_value('geometry.jammer')];
            else
                data(end + 1, :) = data(end, :);
            end
            obj.pairs_table.Data = data;
            obj.on_pairs_edit();
        end

        function on_remove_pair(obj)
            data = obj.pairs_table.Data;
            selection = obj.pairs_table.Selection;
            if isempty(data)
                return
            end
            if isempty(selection)
                data(end, :) = [];
            else
                data(selection(1), :) = [];
            end
            obj.pairs_table.Data = data;
            obj.on_pairs_edit();
        end

        function value = cfg_value(obj, path)
            direction = get_key(obj.raw, strsplit(path, '.'));
            value = [double(direction.theta_deg), double(direction.phi_deg)];
        end

        function on_preset(obj, item)
        % Fill the jammer's fields with one of the measured settings.
            presets = jammer_presets();
            k = find(strcmp(presets(:, 1), item), 1);
            obj.jammer_preset.Value = obj.jammer_preset.Items{1};
            if isempty(k)
                return
            end
            values = presets{k, 2};
            for f = fieldnames(values).'
                obj.raw.jammer.(f{1}) = values.(f{1});
            end
            obj.changed();
        end

        function on_link_preset(obj, item)
        % Fill the protocol's fields with a known link: its numbers and its
        % rate table (the QAM order, packet length and gaps stay as set).
            presets = link_presets();
            k = find(strcmp({presets.name}, item), 1);
            obj.link_preset.Value = obj.link_preset.Items{1};
            if isempty(k)
                return
            end
            for f = fieldnames(presets(k)).'
                obj.raw.link.(f{1}) = presets(k).(f{1});
            end
            obj.changed();
        end

        function update_link_note(obj)
        % The link's derived numbers, and whether it is the validated one.
            if isempty(obj.cfg)
                obj.link_note.Value = 'The link''s numbers appear here once the configuration is valid.';
                return
            end
            l = obj.cfg.link;
            ofdm = ofdm_numerology(l);
            per_us = l.samples_per_us;
            if l.validated
                verdict = 'The validated link.';
            else
                verdict = 'Not the validated link (Wi-Fi 20 MHz): the methods run unchanged, the results are not validated.';
            end
            obj.link_note.Value = sprintf(['Subcarriers every %.4g kHz; a symbol is %d samples (%.4g us); a packet ' ...
                '%.4g us (2 training + %d data symbols); %d data and %d pilot subcarriers; rates %g to %g Mb/s. %s'], ...
                ofdm.subcarrier_spacing_hz / 1e3, ofdm.symbol_length, ofdm.symbol_length / per_us, ...
                ofdm.packet_length / per_us, ofdm.n_data_symbols, numel(ofdm.data_bins), numel(ofdm.pilot_bins), ...
                l.rate_table.rate_mbps(1), l.rate_table.rate_mbps(end), verdict);
        end

        function update_jammer_preview(obj)
        % Setup > Jammer's spectrogram: the configured jammer, before a run.
            section = obj.sections(strcmp({obj.sections.key}, 'jammer'));
            if isempty(section) || isempty(obj.preview_ax) || strcmp(section.panel.Visible, 'off')
                return
            end
            if isempty(obj.cfg)
                obj.preview_key = {};
                cla(obj.preview_ax);
                title(obj.preview_ax, 'the jammer appears here once the configuration is valid', 'FontWeight', 'normal');
                return
            end
            c = obj.cfg;
            key = {c.jammer, c.link, c.power.jnr_port_db, c.run.n_steps, c.run.seeds(1), obj.theme};
            if isequaln(key, obj.preview_key)
                return
            end
            [picture, span] = jammer_preview(c);
            if span.is_silent
                words = 'no jammer in this stretch';
            elseif span.n_steps == 1
                words = 'one gap and one packet';
            else
                words = sprintf('the first %d packets', span.n_steps);
            end
            if span.first_step > 1
                words = sprintf('%s, from packet %d', words, span.first_step);
            end
            marks = [];
            if span.n_steps <= 4
                marks = (0:span.n_steps - 1) * span.step_us + span.gap_us;
                words = [words, ' (dashed: a packet starts)'];
            end
            if c.jammer.phase_random
                words = [words, '; the pulses start at random in each run'];
            end
            gui_plots('spectrogram', obj.preview_ax, picture, [0, max(5 * ceil(max(picture.db(:)) / 5), 20)], words, ...
                      pick(span.length_us > 1000, 'ms', 'us'), marks);
            ylabel(obj.preview_ax, 'MHz');                       % a low plot: the full labels do not fit
            bar = colorbar(obj.preview_ax);
            bar.Label.String = 'dB';
            obj.preview_key = key;
        end

        function update_ran_lines(obj)
        % What each result ran with, and what has changed in Setup since: a
        % result stays on screen while Setup is edited.
            results = struct('single', {obj.single_result}, 'sweep', {obj.sweep_result}, 'map', {obj.map_result});
            for name = fieldnames(results).'
                r = results.(name{1});
                line = obj.ran_lines.(name{1});
                line.changed.Text = '';
                if isempty(r)
                    line.text.Text = 'Nothing run yet: a run takes Setup as it is when you start it.';
                    line.text.Tooltip = '';
                    line.detail.Text = '';
                    continue
                end
                c = r.config;
                jammer = jammer_summary(jammer_entry(c));
                steady = isinf(c.jammer.period_samples) && c.jammer.window_samples(1) == 0 && ...
                         isinf(c.jammer.window_samples(2));
                if ~steady && (strcmp(name{1}, 'map') || (strcmp(name{1}, 'sweep') && strcmp(r.engine, 'preview')))
                    jammer = [jammer, ' (previewed as always on)'];
                end
                detail = '';
                if strcmp(name{1}, 'single')
                    detail = sprintf('SNR %g dB, JNR %g dB %s;  signal (%g, %g), jammer (%g, %g) deg;  %s', ...
                        c.power.snr_port_db, c.power.jnr_port_db, power_reference(c).where, r.pair, r.array);
                else
                    detail = sprintf('SNR and JNR %s', power_reference(c).where);
                end
                line.text.Text = sprintf('Ran with:  %s', jammer);
                line.text.Tooltip = sprintf(['The jammer of the results on this tab (Setup > Jammer when the run ' ...
                    'started): %s.'], jammer);
                line.detail.Text = detail;
                line.detail.Tooltip = detail;
                if isempty(obj.cfg)
                    line.changed.Text = 'Setup has changed since, and has an error';
                    continue
                end
                changes = setup_changes(c, obj.cfg, name{1});
                if strcmp(name{1}, 'single') && ~strcmp(r.array, obj.single_array.Value)
                    changes = [{'array'}, changes];
                end
                if ~isempty(changes)
                    shown = strjoin(changes(1:min(2, end)), ', ');
                    if numel(changes) > 2
                        shown = sprintf('%s and %d more', shown, numel(changes) - 2);
                    end
                    line.changed.Text = sprintf('Setup has changed since: %s', shown);
                    line.changed.Tooltip = sprintf('Changed since this run: %s. Run again to use them.', ...
                                                   strjoin(changes, ', '));
                end
            end
            set([obj.ran_lines.single.changed, obj.ran_lines.sweep.changed, obj.ran_lines.map.changed], ...
                'FontColor', obj.colour('warning'));
        end
    end

    % ══════════════════════════════════════════════════════════════
    % SECTIONS OF THE SETUP TAB
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function panel = add_section(obj, column, key, title, note, help, group)
        % A section: a header (click to open or close; "?" for its help),
        % tinted by its group, and its panel. Sections fill a column's rows in
        % pairs. Its height comes from its contents (fit_sections).
            k = sum(arrayfun(@(x) x.column == column, obj.sections)) + 1;
            head = uigridlayout(column, [1, 2]);
            head.Layout.Row = 2 * k - 1;
            head.ColumnWidth = {'1x', 28};
            head.Padding = [0, 0, 0, 0];
            head.ColumnSpacing = 4;
            header = uibutton(head, 'Text', title, 'HorizontalAlignment', 'left', 'FontWeight', 'bold', ...
                'Tooltip', sprintf('Open or close this section (%s)', NotMyJamApp.GROUPS.(group).label), ...
                'ButtonPushedFcn', @(~, ~) obj.toggle_section(key));
            question = uibutton(head, 'Text', '?', 'Tooltip', 'Open this section''s documentation', ...
                'ButtonPushedFcn', @(~, ~) obj.open_help(help));
            panel = uipanel(column, 'Tag', title);
            panel.Layout.Row = 2 * k;
            column.RowHeight{2 * k - 1} = NotMyJamApp.HEADER_HEIGHT;
            column.RowHeight{2 * k} = 0;
            obj.sections(end + 1) = struct('key', key, 'title', title, 'note', note, 'header', header, ...
                'panel', panel, 'column', column, 'row', 2 * k, 'height', 0, 'help', help, ...
                'group', group, 'buttons', [header, question]);
            obj.colour_groups();
        end

        function ax = help_axes(obj, parent, page)
        % A plot with a "?" in its top-left corner (over the axes, where
        % nothing is drawn) that opens the plot's page of the documentation.
            holder = uigridlayout(parent, [2, 2]);
            holder.RowHeight = {22, '1x'};
            holder.ColumnWidth = {22, '1x'};
            holder.Padding = [0, 0, 0, 0];
            holder.RowSpacing = 0;
            holder.ColumnSpacing = 0;
            ax = uiaxes(holder);
            ax.Layout.Row = [1, 2];
            ax.Layout.Column = [1, 2];
            button = obj.help_button(holder, page);
            button.Layout.Row = 1;
            button.Layout.Column = 1;
        end

        function button = help_button(obj, parent, page)
            button = uibutton(parent, 'Text', '?', 'FontWeight', 'bold', 'Tag', 'plot_help', 'UserData', page, ...
                'Tooltip', 'What this plot shows and how to read it (opens its page of the documentation)', ...
                'ButtonPushedFcn', @(~, ~) obj.open_help(page));
        end

        function colour_groups(obj)
        % The headers' tints and the key's colours, for the theme.
            dark = strcmp(obj.theme, 'dark');
            for k = 1:numel(obj.sections)
                g = NotMyJamApp.GROUPS.(obj.sections(k).group);
                set(obj.sections(k).buttons, 'BackgroundColor', pick(dark, g.tint_dark, g.tint));
            end
            for k = 1:numel(obj.key_labels)
                if strcmp(obj.key_labels(k).group, 'error')
                    obj.key_labels(k).label.FontColor = obj.colour('error');
                else
                    g = NotMyJamApp.GROUPS.(obj.key_labels(k).group);
                    obj.key_labels(k).label.FontColor = pick(dark, g.text_dark, g.text);
                end
            end
        end

        function toggle_section(obj, key)
            k = find(strcmp({obj.sections.key}, key), 1);
            obj.set_section(key, strcmp(obj.sections(k).panel.Visible, 'off'));
        end

        function set_section(obj, key, open)
            k = find(strcmp({obj.sections.key}, key), 1);
            if isempty(k)
                error('NotMyJamApp:Section', 'No section %s.', key);
            end
            x = obj.sections(k);
            x.panel.Visible = on_off(open);
            if open
                x.column.RowHeight{x.row} = x.height;
            else
                x.column.RowHeight{x.row} = 0;
            end
            obj.update_headers();
            obj.update_jammer_preview();                     % drawn only while its section is open
        end

        function set_all_sections(obj, open)
            for k = 1:numel(obj.sections)
                obj.set_section(obj.sections(k).key, open);
            end
        end

        function update_headers(obj)
        % Open: the title and its note. Closed: the title and the settings.
            for k = 1:numel(obj.sections)
                x = obj.sections(k);
                if strcmp(x.panel.Visible, 'on')
                    x.header.Text = sprintf('%s  %s  %s', char(9662), x.title, x.note);
                else
                    x.header.Text = sprintf('%s  %s:  %s', char(9656), x.title, obj.section_summary(x.key));
                end
            end
        end

        function swept = folder_holds_sweep(obj, k)
        % True when array k's folder holds exports at several frequencies: it is its own sweep.
            swept = false;
            try
                if ~isempty(obj.cfg) && numel(obj.cfg.arrays) >= k
                    hz = folder_frequencies(obj.cfg.arrays(k).folder);
                    swept = numel(unique(hz(~isnan(hz)))) > 1;
                end
            catch
            end
        end

        function text = section_summary(obj, key)
        % One line of a section's settings, from the configuration as it is.
            r = obj.raw;
            try
                switch key
                    case 'arrays'
                        names = cell(1, numel(r.arrays));
                        for k = 1:numel(r.arrays)
                            a = r.arrays{k};
                            swept = ~isempty(a.sweep_folder) || obj.folder_holds_sweep(k);
                            names{k} = sprintf('%s (%s%s)', to_text(a.name), to_text(a.component), ...
                                pick(swept, ', with sweep', ''));
                        end
                        text = sprintf('%s; carrier %.4g GHz', strjoin(names, ', '), double(r.carrier_hz) / 1e9);
                    case 'directions'
                        g = r.geometry;
                        text = sprintf('signal %s %g, %s %g;  jammer %s %g, %s %g', char(952), g.signal.theta_deg, ...
                            char(966), g.signal.phi_deg, char(952), g.jammer.theta_deg, char(966), g.jammer.phi_deg);
                        if ~isempty(obj.cfg)
                            text = sprintf('%s  (%.1f deg apart%s)', text, angle_between(g.signal.theta_deg, ...
                                g.signal.phi_deg, g.jammer.theta_deg, g.jammer.phi_deg), ...
                                pick(isempty(obj.geometry_verdict), '', ['; ', obj.geometry_verdict]));
                        end
                    case 'link'
                        l = r.link;
                        text = sprintf('%s;  gap %g us, receiver told %g us;  %g-QAM, %g data symbols', ...
                            to_text(l.name), l.gap_us, l.min_idle_us, l.modulation_order, l.data_symbols);
                        if ~isempty(obj.cfg) && ~obj.cfg.link.validated
                            text = [text, '  (not validated)'];
                        end
                    case 'power'
                        text = sprintf('SNR %g dB, JNR %g dB %s', r.power.snr_port_db, r.power.jnr_port_db, ...
                                       power_reference(r.power.reference).where);
                    case 'methods'
                        m = r.methods;
                        names = {};
                        if m.gap_mvdr
                            names{end + 1} = 'gap MVDR';
                        end
                        if m.max_sinr
                            names{end + 1} = 'max SINR';
                        end
                        if strcmp(m.max_sinr_loading.source, 'rule')
                            loading = sprintf('rule (SNR top %g dB)', m.max_sinr_loading.snr_top_db);
                        else
                            loading = sprintf('L = %s', to_text(m.max_sinr_loading.value));
                        end
                        text = sprintf('%s;  max SINR loading: %s', strjoin(names, ' and '), loading);
                    case 'jammer'
                        text = jammer_summary(r.jammer);
                    case 'hardware'
                        h = r.hardware;
                        if h.phase_rms_deg == 0 && h.gain_rms_db == 0 && isempty(h.pattern_noise_db)
                            text = 'ideal (no calibration errors)';
                        else
                            text = sprintf('phase %g deg, gain %g dB RMS, pattern noise %s dB;  %d builds', ...
                                h.phase_rms_deg, h.gain_rms_db, pick(isempty(h.pattern_noise_db), 'none', ...
                                to_text(h.pattern_noise_db)), numel(h.build_seeds));
                        end
                    case 'run'
                        if isempty(obj.cfg)
                            text = sprintf('%d seeds;  settle %g + at least %g scored packets', numel(r.run.seeds), ...
                                r.run.settle_packets, r.run.scored_packets_min);
                        else
                            c = obj.cfg.run;
                            text = sprintf('%d seeds x %d packets (settle %d + scored %d)', numel(c.seeds), ...
                                c.n_steps, c.settle_packets, c.n_scored);
                        end
                    case 'advanced'
                        changed = {};
                        for f = fieldnames(NotMyJamApp.VALIDATED).'
                            if double(r.advanced.(f{1})) ~= NotMyJamApp.VALIDATED.(f{1})
                                changed{end + 1} = sprintf('%s %g', strrep(f{1}, '_', ' '), r.advanced.(f{1})); %#ok<AGROW>
                            end
                        end
                        if isempty(changed)
                            text = 'the validated values';
                        else
                            text = sprintf('CHANGED: %s (every result is flagged)', strjoin(changed, ', '));
                        end
                    otherwise
                        text = '';
                end
            catch
                text = '(see the fields)';
            end
        end
    end

    % ══════════════════════════════════════════════════════════════
    % LOADING CALCULATOR
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function on_copy_errors(obj)
            h = obj.raw.hardware;
            obj.raw.methods.max_sinr_loading.assumed = struct('phase_rms_deg', h.phase_rms_deg, ...
                'gain_rms_db', h.gain_rms_db, 'pattern_noise_db', h.pattern_noise_db, ...
                'pattern_correlation_deg', h.pattern_correlation_deg);
            obj.populate();
            obj.changed();
        end

        function on_compute(obj)
            if isempty(obj.cfg)
                return
            end
            try
                model = obj.get_model(obj.array_index(obj.calc_array));
                signal = obj.cfg.geometry.signal;
                words = power_reference(obj.cfg);
                to_port_db = 0;                      % the calculator works per port, as the receiver measures
                if words.is_isotropic
                    to_port_db = element_gain_dbi(model, signal);
                end
                obj.calc = loading_calculator(model, signal, obj.cfg.loading.assumed, ...
                    obj.cfg.loading.snr_top_db + to_port_db, obj.calc_snr.Value + to_port_db, -10:1:60);
            catch err
                uialert(obj.fig, err.message, 'Loading calculator');
                return
            end
            c = obj.calc;
            obj.calc_signal.Value = sprintf('Signal %s %g%s, %s %g%s (Setup); N = %d; element spread s = %.2f', ...
                char(952), signal(1), char(176), char(966), signal(2), char(176), c.n_elements, c.element_spread);
            e = char(949);
            obj.calc_out.Value = { ...
                sprintf('Mismatch toward the signal: %s%s = (1 %s s/N) v = %.2f dB, %s = %.4f', e, ...
                    char(178), char(8722), 10 * log10(c.eps2), e, c.eps), ...
                sprintf('Loading: L = %s N SNR_top = %.4f %s %d %s %.4g = %.4g noise floors', e, c.eps, ...
                    char(215), c.n_elements, char(215), 10 ^ (c.snr_top_db / 10), c.loading)};
            if words.is_isotropic
                obj.calc_out.Value = [obj.calc_out.Value(:).', {sprintf('SNR top: %g dB isotropic, element gain %.1f dBi = %.1f dB per port', ...
                    obj.cfg.loading.snr_top_db, to_port_db, c.snr_top_db)}];
            end
            obj.calc_mc = [];
            obj.show_mc();
            gui_plots('window', obj.calc_window_ax, c);
            gui_plots('loss', obj.calc_loss_ax, c);
        end

        function show_mc(obj)
        % The Monte-Carlo check: a verdict, the table, the plot ('not run'
        % until it is).
            c = obj.calc;
            db = @(x) 10 * log10(x);
            if isempty(obj.calc_mc)
                obj.calc_mc_label.Value = ['Monte-Carlo check: not run. It simulates 20 builds of your array with ' ...
                    'the assumed errors and compares their average mismatch with the formula (about a minute).'];
                obj.calc_mc_label.FontColor = obj.colour('muted');
                obj.calc_mc_table.Data = {'the formula (sets L)', sprintf('%.2f', db(c.eps2)), sprintf('%.4g', c.loading); ...
                    'average of the 20 builds', '-', '-'; 'difference', '-', '-'; ...
                    'one build: lowest to highest', '-', '-'};
                cla(obj.calc_mc_ax);
                legend(obj.calc_mc_ax, 'off');
                title(obj.calc_mc_ax, 'Monte-Carlo check: not run', 'FontWeight', 'normal', 'FontSize', 9);
                return
            end
            m = obj.calc_mc;
            builds = m.eps2_builds;
            n = numel(builds);
            loading_of = @(eps2) c.loading * sqrt(eps2 / m.eps2_formula);          % L grows as eps
            spread_db = db(exp(1)) * std(builds) / sqrt(n) / mean(builds);        % the average's own uncertainty
            change = loading_of(m.eps2_mean) / c.loading - 1;
            obj.calc_mc_table.Data = { ...
                'the formula (sets L)', sprintf('%.2f', db(m.eps2_formula)), sprintf('%.4g', c.loading); ...
                sprintf('average of the %d builds', n), sprintf('%.2f %s %.2f', db(m.eps2_mean), char(177), ...
                    spread_db), sprintf('%.4g', loading_of(m.eps2_mean)); ...
                'difference', sprintf('%+.2f dB', m.difference_db), sprintf('%+.0f%%', 100 * change); ...
                'one build: lowest to highest', sprintf('%.1f to %.1f', db(min(builds)), db(max(builds))), ...
                sprintf('%.3g to %.3g', loading_of(min(builds)), loading_of(max(builds)))};
            gap = abs(m.difference_db);
            if gap <= 1
                verdict = 'Agrees';
                obj.calc_mc_label.FontColor = obj.colour('ok');
            elseif gap <= 2
                verdict = 'Close';
                obj.calc_mc_label.FontColor = obj.colour('warning');
            else
                verdict = 'Disagrees';
                obj.calc_mc_label.FontColor = obj.colour('error');
            end
            text = sprintf(['%s: the formula is %.2f dB %s the average of %d simulated builds (the average ' ...
                'itself is uncertain by %s%.2f dB); L from the average would be %+.0f%%. A single unit can lie ' ...
                'anywhere in the range below; L is set for the average unit.'], ...
                verdict, gap, pick(m.difference_db >= 0, 'above', 'below'), n, char(177), spread_db, 100 * change);
            if gap > 1
                text = sprintf(['%s The validation found the formula within 0.8 dB of the average on 7 arrays: ' ...
                    'consider setting the loading value from the average (Setup > Methods).'], text);
            end
            obj.calc_mc_label.Value = text;
            gui_plots('mc', obj.calc_mc_ax, m);
        end

        function on_mc(obj)
            if isempty(obj.cfg)
                return
            end
            if ~obj.begin_run('Monte-Carlo check', true)
                return
            end
            closer = onCleanup(@() obj.end_run());
            cfg = obj.cfg;                                       % Setup may change while it runs
            raw = obj.raw;
            array = obj.calc_array.Value;
            try
                model = obj.get_model(obj.array_index(obj.calc_array));
                check = loading_check_mc(model, cfg.geometry.signal, cfg.loading.assumed, ...
                                         @(done, total) obj.progress(done, total));
            catch err
                uialert(obj.fig, err.message, 'Monte-Carlo check');
                return
            end
            if isempty(check)                                    % cancelled
                return
            end
            if ~isequal(raw, obj.raw) || ~strcmp(array, obj.calc_array.Value)
                uialert(obj.fig, ['Setup or the array changed while the check ran, so its result does not belong ' ...
                    'to the values shown. Run it again.'], 'Monte-Carlo check', 'Icon', 'warning');
                return
            end
            if isempty(obj.calc)
                obj.on_compute();
            end
            obj.calc_mc = check;
            obj.show_mc();
        end

        function on_use_loading(obj)
            if isempty(obj.calc)
                uialert(obj.fig, 'Compute first.', 'Loading calculator');
                return
            end
            obj.raw.methods.max_sinr_loading.source = 'value';
            obj.raw.methods.max_sinr_loading.value = round(obj.calc.loading, 4, 'significant');   % as shown
            obj.populate();
            obj.changed();
        end
    end

    % ══════════════════════════════════════════════════════════════
    % SINGLE RUN
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function [workers, loop_seconds] = single_workers(obj, cfg)
        % The workers a single run uses: Setup's when their pool is open (the
        % window then answers during the run) or the run is long enough to be
        % worth its start, else 0, a loop. loop_seconds: the loop's estimate.
            loop_seconds = numel(cfg.run.seeds) * cfg.run.n_steps * cfg.link.step_samples * obj.single_seconds_per_sample;
            workers = cfg.sweep.workers;
            if ~pool_running() && loop_seconds < NotMyJamApp.POOL_WORTH_S
                workers = 0;
            end
        end

        function on_single_run(obj)
            if isempty(obj.cfg)
                return
            end
            if ~obj.begin_run('Single run', true)
                return
            end
            closer = onCleanup(@() obj.end_run());
            cfg = obj.cfg;                                       % Setup may change while it runs
            warnings = obj.cfg_warnings;
            raw = obj.raw;
            try
                model = obj.get_model(obj.array_index(obj.single_array));
            catch err
                uialert(obj.fig, err.message, 'Cannot load the array');
                return
            end
            workers = obj.single_workers(cfg);
            obj.show_start(workers);
            progress = @(done, total) obj.progress(done, total);
            try
                clock_start = tic;
                result = bench_single(cfg, warnings, model, workers, progress);
                if ~result.used_pool
                    obj.single_seconds_per_sample = toc(clock_start) / (numel(result.seeds) * cfg.run.n_steps * ...
                                                                        cfg.link.step_samples);
                    if cfg.sweep.workers == 0                    % a sweep's loop runs at the same speed, its workers do not
                        obj.seconds_per_sample = obj.single_seconds_per_sample;
                    end
                end
            catch err
                uialert(obj.fig, err.message, 'The run stopped');
                return
            end
            if obj.close_pending
                return
            end
            obj.set_playing(false);                              % the player showed the run before this one
            obj.single_result = result;
            obj.signals = [];
            obj.element_player = [];
            obj.single_raw = raw;
            obj.single_point = [];
            obj.single_model = model;
            if isempty(result.build_seeds)                       % clean hardware: no builds
                obj.single_seed.Items = arrayfun(@(s) sprintf('seed %d', s), result.seeds, 'UniformOutput', false);
            else                                                 % run k goes with build k
                obj.single_seed.Items = arrayfun(@(s, b) sprintf('seed %d, build %d', s, b), result.seeds, ...
                                                 result.build_seeds, 'UniformOutput', false);
            end
            obj.single_seed.Value = obj.single_seed.Items{1};
            obj.single_method.Items = cellfun(@(m) gui_plots('label', m), result.methods, 'UniformOutput', false);
            obj.single_method.Value = obj.single_method.Items{1};
            n = size(result.mer_db, 2);
            first = n;                                           % the last packet: the weights as settled
            if result.config.jammer.window_samples(1) > 0                    % or the packet the jammer switches on in
                first = [find(result.jammed_share(1, :) > 0, 1), n];
            end
            obj.single_packet.Limits = [1, n];
            obj.single_slider.Limits = [1, n];
            obj.single_packet.Value = first(1);
            obj.single_slider.Value = first(1);
            obj.draw_single();
            obj.update_estimates();
            obj.update_ran_lines();
        end

        function started = begin_run(obj, title, cancellable)
        % The bar on, the run buttons off. false (and an alert) if a run is
        % already in progress.
            started = ~obj.refuse_busy();
            if ~started
                return
            end
            obj.busy = true;
            obj.run_title = title;
            obj.cancel_requested = false;
            obj.progress_clock = [];
            obj.show_progress(0, title);
            obj.run_bar.cancel.Text = 'Cancel';
            obj.run_bar.cancel.Enable = on_off(cancellable);
            obj.run_bar.box.Parent.ColumnWidth{2} = NotMyJamApp.RUN_BAR_WIDTH;
            set([obj.run_bar.label, obj.run_bar.track, obj.run_bar.cancel], 'Visible', 'on');
            obj.update_status();
            drawnow;
        end

        function end_run(obj)
        % The bar off, the run buttons back; the window closed if that was
        % asked for meanwhile.
            if ~isvalid(obj) || ~isvalid(obj.fig)
                return
            end
            obj.busy = false;
            if ~obj.play_looping                         % started during the run: nothing moves it now
                obj.set_playing(false);
            end
            if obj.close_pending
                delete(obj.fig);
                return
            end
            set([obj.run_bar.label, obj.run_bar.track, obj.run_bar.cancel], 'Visible', 'off');
            obj.run_bar.box.Parent.ColumnWidth{2} = 0;
            obj.update_status();
        end

        function refused = refuse_busy(obj)
            refused = obj.busy;
            if refused
                uialert(obj.fig, sprintf(['%s is in progress. Wait for it to finish, or cancel it at the top of ' ...
                    'the window. Until then you can browse every result.'], obj.run_title), 'A run is in progress', ...
                    'Icon', 'info');
            end
        end

        function on_cancel_run(obj)
            if ~obj.busy
                return
            end
            obj.cancel_requested = true;
            obj.run_bar.cancel.Enable = 'off';
            obj.run_bar.cancel.Text = 'Stopping';
        end

        function show_start(obj, workers)
        % Before the first job is done. Starting the pool holds the window.
            starting = '';
            if workers > 0 && ~pool_is_open()
                starting = ' the workers (once, up to a minute)';
            end
            obj.show_progress(0, sprintf('%s: starting%s', obj.run_title, starting));
            drawnow;
        end

        function show_progress(obj, share, text)
            obj.run_bar.label.Text = text;
            obj.run_bar.grid.ColumnWidth = {sprintf('%.4fx', max(share, 1e-3)), sprintf('%.4fx', max(1 - share, 1e-3))};
        end

        function keep_going = progress(obj, done, total)
        % The bar redrawn, and the window's events handled, at most every
        % PROGRESS_INTERVAL_S and at the end: a redraw costs more than a
        % preview, and a map has thousands.
            keep_going = isvalid(obj.fig) && ~obj.cancel_requested;
            if keep_going && obj.playing
                obj.play_during_run();
                keep_going = isvalid(obj.fig) && ~obj.cancel_requested;
            end
            if ~keep_going || (done < total && ~isempty(obj.progress_clock) && ...
                    toc(obj.progress_clock) < NotMyJamApp.PROGRESS_INTERVAL_S)
                return
            end
            if done > 0                                  % until then: what show_start says
                obj.show_progress(done / total, sprintf('%s: %d of %d', obj.run_title, done, total));
            end
            if ~isempty(obj.during_run)
                obj.during_run(obj);
            end
            drawnow;                                     % clicks, hovers and Cancel are handled here
            obj.progress_clock = tic;
            keep_going = isvalid(obj.fig) && ~obj.cancel_requested;
        end

        function draw_single(obj)
            r = obj.single_result;
            if isempty(r)
                return
            end
            k = find(strcmp(obj.single_seed.Items, obj.single_seed.Value), 1);
            gui_plots('strip', obj.single_strip_ax, r, k);
            obj.draw_left();
            obj.draw_weights();
            obj.draw_beam();
            obj.show_packet(obj.single_packet.Value);
            obj.fill_summary();
            obj.fill_tiles();
        end

        function draw_left(obj)
        % The upper plot on the left: the packets' MER or SINR, or a
        % spectrogram over the run or over the packet shown. Over the run it
        % shares the jammer strip's time axis.
            [which, whole] = obj.left_mode();
            obj.left_span.Enable = on_off(which > 1);
            obj.left_help.UserData = pick(which == 1, 'figure_packets.html', 'figure_spectrogram.html');
            r = obj.single_result;
            if isempty(r)
                return
            end
            both = [obj.single_packets_ax, obj.single_strip_ax];
            linkaxes(both, 'off');
            packet = round(obj.single_packet.Value);
            if which == 1
                k = find(strcmp(obj.single_seed.Items, obj.single_seed.Value), 1);
                gui_plots('packets', both(1), r, k, lower(obj.single_metric.Value));
                title(both(1), 'hover over a packet to read every line''s value', 'FontWeight', 'normal', 'FontSize', 9);
            else
                [picture, words, limits] = obj.left_picture(packet);
                marks = [];
                if ~whole && r.config.link.gap_samples > 0
                    marks = r.config.link.gap_samples / r.config.link.samples_per_us;
                end
                gui_plots('spectrogram', both(1), picture, limits, words, pick(whole, 'ms', 'us'), marks);
            end
            obj.keep_title(both(1));
            delete(obj.packet_cursors(isvalid(obj.packet_cursors)));
            obj.packet_cursors = gobjects(0);
            colours = {pick(which == 1, obj.colour('muted'), [1, 1, 1]), obj.colour('muted')};
            for k = pick(whole, 1:2, 2)
                obj.packet_cursors(end + 1) = line(both(k), r.packet_end_us([packet, packet]) / 1e3, both(k).YLim, ...
                    'Color', colours{k}, 'LineWidth', 1, 'HandleVisibility', 'off', 'PickableParts', 'none');
            end
            xlim(both(2), [0, r.packet_end_us(end) / 1e3]);
            if whole
                xlim(both(1), [0, r.packet_end_us(end) / 1e3]);
                linkaxes(both, 'x');
            end
        end

        function [which, whole] = left_mode(obj)
        % The upper plot's item, and whether it spans the whole run.
            which = find(strcmp(NotMyJamApp.LEFT_PLOTS, obj.left_plot.Value), 1);
            whole = which == 1 || strcmp(obj.left_span.Value, NotMyJamApp.LEFT_SPANS{1});
        end

        function [picture, words, limits] = left_picture(obj, packet)
        % The spectrogram chosen, over the run or over one packet and its gap.
            [which, whole] = obj.left_mode();
            s = obj.single_signals();
            switch which
                case 2
                    samples = s.jammer;
                    words = 'the jammer alone, at element 1';
                case 3
                    samples = s.received;
                    words = 'received at element 1: signal, jammer and noise';
                otherwise
                    [~, method] = obj.shown_weights();
                    samples = s.outputs(strcmp(obj.single_result.methods, method), :);
                    words = sprintf('after %s: the array''s output', gui_plots('label', method));
            end
            if whole
                picture = spectrogram_db(samples, s.sample_rate_hz, 'coarse');
            else
                at = (packet - 1) * s.step_samples;
                picture = spectrogram_db(samples, s.sample_rate_hz, 'fine', at + [1, s.step_samples]);
                words = sprintf('packet %d and its gap: %s', packet, words);
                if ~any(s.jammer(at + (1:s.step_samples)))
                    words = [words, ' (the jammer is off)'];
                end
            end
            limits = s.limits_db;
        end

        function s = single_signals(obj)
        % The shown run's samples (replay_signals), kept until another run or
        % seed is shown. One colour scale for all its spectrograms: from the
        % noise to the strongest cell of the first packet the jammer reaches.
            r = obj.single_result;
            k = find(strcmp(obj.single_seed.Items, obj.single_seed.Value), 1);
            if ~isempty(obj.signals) && obj.signals.run == k
                s = obj.signals;
                return
            end
            n = size(r.weights, 2);
            plain = plain_beam(steering(obj.single_model, r.pair(1), r.pair(2)));
            weights = cat(3, r.weights(:, :, :, k), r.oracle_weights(:, :, k), repmat(plain, 1, n));   % as r.methods
            s = replay_signals(r.config, obj.single_model, r.truths{k}, r.pair, r.seeds(k), weights, n);
            s.run = k;
            packet = find(r.jammed_share(k, :) > 0, 1);
            if isempty(packet)
                packet = n;
            end
            range = (packet - 1) * s.step_samples + [1, s.step_samples];
            peak = 0;
            for samples = {s.jammer, s.received}
                picture = spectrogram_db(samples{1}, s.sample_rate_hz, 'fine', range);
                peak = max(peak, max(picture.db(:)));
            end
            s.limits_db = [0, max(5 * ceil(peak / 5), 20)];
            obj.signals = s;
        end

        function fill_tiles(obj)
        % One tile per method: its loss to the oracle in large, coloured by
        % size; its MER or SINR, its rate and its loss to no jammer below.
            s = obj.single_result.summary;
            n = numel(s.methods);
            if numel(obj.tiles) ~= n
                delete(obj.tiles_grid.Children);
                obj.tiles_grid.ColumnWidth = repmat({'1x'}, 1, n);
                obj.tiles = struct('name', {}, 'value', {}, 'detail', {});
                for c = 1:n
                    panel = uipanel(obj.tiles_grid);
                    g = uigridlayout(panel, [3, 2]);
                    g.RowHeight = {20, 28, 16};                 % 20: room for the last tile's "?"
                    g.ColumnWidth = {'1x', 0};
                    g.RowSpacing = 2;
                    g.Padding = [8, 2, 8, 2];
                    obj.tiles(c).name = uilabel(g, 'Text', '', 'FontWeight', 'bold');
                    obj.tiles(c).value = uilabel(g, 'Text', '', 'FontSize', 22, 'FontWeight', 'bold');
                    obj.tiles(c).value.Layout.Row = 2;
                    obj.tiles(c).value.Layout.Column = [1, 2];
                    obj.tiles(c).detail = uilabel(g, 'Text', '', 'FontSize', 11);
                    obj.tiles(c).detail.Layout.Row = 3;
                    obj.tiles(c).detail.Layout.Column = [1, 2];
                    if c == n                                % one "?" for the tiles, on the last
                        g.ColumnWidth = {'1x', 20};
                        button = obj.help_button(g, 'figure_tiles.html');
                        button.Layout.Row = 1;
                        button.Layout.Column = 2;
                    end
                end
            end
            sinr = strcmp(obj.single_metric.Value, 'SINR');
            dark = strcmp(obj.theme, 'dark');
            for c = 1:n
                if sinr
                    loss = s.gap_oracle_sinr(c);
                    level = sprintf('SINR %.1f dB', s.sinr_db(c));
                    nojam = s.gap_nojam_sinr(c);
                else
                    loss = s.gap_oracle_mer(c);
                    level = sprintf('MER %.1f dB', s.mer_db(c));
                    nojam = s.gap_nojam_mer(c);
                end
                obj.tiles(c).name.FontColor = gui_plots('colour', s.methods{c}, dark);
                if strcmp(s.methods{c}, 'oracle')               % the reference itself: its level
                    obj.tiles(c).name.Text = 'oracle: the best fixed weights';
                    obj.tiles(c).value.Text = level;
                    obj.tiles(c).value.FontColor = gui_plots('colour', 'oracle', dark);
                    obj.tiles(c).detail.Text = sprintf('%.0f Mb/s  %s  %.2f dB to no jammer', s.rate_mean(c), ...
                        char(183), nojam);
                    continue
                end
                obj.tiles(c).name.Text = sprintf('%s: loss to the oracle', gui_plots('label', s.methods{c}));
                obj.tiles(c).value.Text = sprintf('%.2f dB', loss);
                if loss < 1
                    obj.tiles(c).value.FontColor = obj.colour('ok');
                elseif loss < 3
                    obj.tiles(c).value.FontColor = obj.colour('warning');
                else
                    obj.tiles(c).value.FontColor = obj.colour('error');
                end
                obj.tiles(c).detail.Text = sprintf('%s  %s  %.0f Mb/s  %s  %.2f dB to no jammer', level, char(183), ...
                    s.rate_mean(c), char(183), nojam);
            end
        end

        function draw_beam(obj, moved)
        % The pattern of the player's packet; moved: only the packet changed
        % since the last drawing.
            r = obj.single_result;
            if isempty(r)
                return
            end
            [w, method, run] = obj.shown_weights();
            t = round(obj.single_packet.Value);
            w = w(:, t);
            label = sprintf('%s, packet %d, %s', obj.single_method.Value, t, obj.single_seed.Value);
            if strcmp(method, 'oracle')
                states = {'jammer off', 'jammer on'};
                label = sprintf('oracle (%s), packet %d, %s', states{1 + (r.jammed_share(run, t) > 0)}, t, ...
                                obj.single_seed.Value);
            elseif strcmp(method, 'plain')
                label = 'plain beam';
            end
            view = find(strcmp(NotMyJamApp.BEAM_VIEWS, obj.single_view.Value), 1);
            set([obj.single_through, obj.single_angle], 'Enable', on_off(view > 1));
            if view == 1
                lines = {label, 'click a point for the cut through it'};
                if nargin > 1 && moved && ~isempty(findobj(obj.single_beam_ax, 'Type', 'image'))
                    gui_plots('beam_map_at', obj.single_beam_ax, obj.single_model, w, lines);
                    obj.keep_title(obj.single_beam_ax);
                    return
                end
                gui_plots('beam_map', obj.single_beam_ax, obj.single_model, w, r.pair, lines);
                image = findobj(obj.single_beam_ax, 'Type', 'image');
                image.ButtonDownFcn = @(~, ~) obj.on_map_click(obj.single_beam_ax.CurrentPoint(1, 1:2));
                obj.keep_title(obj.single_beam_ax);
                return
            end
            obj.last_cut = obj.single_view.Value;
            constant = pick(view == 2, 'theta', 'phi');
            switch obj.single_through.Value
                case 'the jammer'
                    obj.single_angle.Value = r.pair(pick(view == 2, 3, 4));
                case 'the signal'
                    obj.single_angle.Value = r.pair(pick(view == 2, 1, 2));
                case 'the clicked point'
                    if isempty(obj.single_point)
                        obj.single_point = r.pair(3:4);              % no click yet: the jammer
                    end
                    obj.single_angle.Value = obj.single_point(pick(view == 2, 1, 2));
            end
            gui_plots('cut', obj.single_beam_ax, obj.single_model, w, r.pair, constant, obj.single_angle.Value, ...
                      label, method);
            obj.keep_title(obj.single_beam_ax);
        end

        function [weights, method, run] = shown_weights(obj)
        % The weights the player shows (n_el x n_steps), their method's name
        % and the run they come from.
            r = obj.single_result;
            method = r.methods{find(strcmp(obj.single_method.Items, obj.single_method.Value), 1)};
            run = find(strcmp(obj.single_seed.Items, obj.single_seed.Value), 1);
            switch method
                case 'oracle'
                    weights = r.oracle_weights(:, :, run);
                case 'plain'
                    weights = repmat(plain_beam(steering(obj.single_model, r.pair(1), r.pair(2))), ...
                                     1, size(r.weights, 2));
                otherwise
                    weights = r.weights(:, :, strcmp(r.methods, method), run);
            end
        end

        function draw_weights(obj)
        % The weights in the view chosen: lines over the whole run, or one
        % packet's dials or tiles. show_packet moves them.
            view = find(strcmp(NotMyJamApp.WEIGHT_VIEWS, obj.weight_view.Value), 1);
            obj.weight_holders(1).Visible = on_off(view == 1);
            obj.weight_holders(2).Visible = on_off(view > 1);
            obj.element_player = [];
            if isempty(obj.single_result)
                return
            end
            if view > 1
                if strcmp(obj.single_views.SelectedTab.Title, 'Weights')   % else when the tab opens
                    obj.draw_elements();
                end
                return
            end
            weights = obj.shown_weights();
            quantities = {'amplitude', 'phase'};
            for k = 1:2
                obj.weight_players{k} = gui_plots('weights', obj.weight_axes(k), obj.single_result, weights, ...
                                                  quantities{k});
                gui_plots('weights_at', obj.weight_axes(k), obj.weight_players{k}, round(obj.single_packet.Value));
            end
            xlabel(obj.weight_axes(1), '');                      % the axis below has it
        end

        function draw_elements(obj)
        % The dials or the tiles at the player's packet, drawn again when their
        % space changed (their columns depend on it), else only moved.
            r = obj.single_result;
            [weights, method, run] = obj.shown_weights();
            place = getpixelposition(obj.element_ax);
            size_px = max(place(3:4) - [12, 34], 50);            % the title's line
            if isempty(obj.element_player) || any(abs(obj.element_player.size_px - size_px) > 10)
                form = strtok(obj.weight_view.Value, ':');       % 'dials' or 'tiles'
                obj.element_player = gui_plots('elements', obj.element_ax, form, weights, r.oracle_weights(:, :, run), ...
                                               method, size_px);
            end
            packet = round(obj.single_packet.Value);
            words = sprintf('%s, packet %d', gui_plots('label', method), packet);
            if ~strcmp(method, 'oracle')
                loss = r.mer_db(run, packet, strcmp(r.methods, 'oracle')) - r.mer_db(run, packet, strcmp(r.methods, method));
                words = sprintf('%s: MER %.1f dB below the best weights', words, max(loss, 0));
            end
            gui_plots('elements_at', obj.element_ax, obj.element_player, packet, words);
        end

        function on_shown_weights(obj)
        % Another method in the player.
            if ~isempty(obj.single_result)
                obj.draw_weights();
                obj.draw_beam();
                if obj.left_mode() == 4                          % the spectrogram after this method
                    obj.draw_left();
                end
            end
        end

        function show_packet(obj, packet)
        % The player at a packet: the cursors, and the view that is open.
            if isempty(obj.single_result)
                return
            end
            n = obj.single_packet.Limits(2);
            packet = min(max(round(packet), 1), n);
            obj.single_packet.Value = packet;
            obj.single_slider.Value = packet;
            set(obj.packet_cursors, 'XData', obj.single_result.packet_end_us([packet, packet]) / 1e3);
            [~, whole] = obj.left_mode();
            if ~whole
                [picture, words] = obj.left_picture(packet);
                gui_plots('spectrogram_at', obj.single_packets_ax, picture, words);
                obj.keep_title(obj.single_packets_ax);
            end
            obj.on_single_view();
        end

        function on_single_view(obj)
        % Bring the open view to the player's packet.
            if isempty(obj.single_result)
                return
            end
            switch obj.single_views.SelectedTab.Title
                case 'Beam pattern'
                    obj.draw_beam(true);
                case 'Weights'
                    if ~strcmp(obj.weight_view.Value, NotMyJamApp.WEIGHT_VIEWS{1})
                        obj.draw_elements();
                        return
                    end
                    for k = 1:2
                        gui_plots('weights_at', obj.weight_axes(k), obj.weight_players{k}, obj.single_packet.Value);
                    end
            end
        end

        function on_step(obj, packets)
            obj.set_playing(false);
            obj.show_packet(obj.single_packet.Value + packets);
        end

        function on_play(obj)
        % Play from the packet shown to the last one (from the last: from the
        % start), or pause. A loop with pauses, not a timer: other callbacks
        % run during the pauses, and it needs no Java. During a run this
        % returns at once, else the run would wait for it: progress moves
        % the player (play_during_run).
            if obj.playing
                obj.set_playing(false);
                return
            end
            if isempty(obj.single_result)
                return
            end
            n = obj.single_packet.Limits(2);
            if obj.single_packet.Value >= n
                obj.show_packet(1);
            end
            obj.set_playing(true);
            if obj.busy
                return
            end
            obj.play_looping = true;
            while isvalid(obj.fig) && obj.playing && obj.single_packet.Value < n
                clock_start = tic;
                obj.show_packet(obj.single_packet.Value + 1);
                drawnow;
                if ~isvalid(obj.fig)
                    return                                       % the window was closed while playing
                end
                pause(max(1 / obj.play_speed() - toc(clock_start), 0.005));
            end
            obj.play_looping = false;
            if isvalid(obj.fig)
                obj.set_playing(false);
            end
        end

        function set_playing(obj, on)
            obj.playing = on;
            obj.play_clock = [];
            obj.single_play.Text = pick(on, 'Pause', 'Play');
        end

        function speed = play_speed(obj)
        % Packets per second.
            speed = NotMyJamApp.PLAYER_SPEEDS{strcmp(NotMyJamApp.PLAYER_SPEEDS(:, 1), obj.single_speed.Value), 2};
        end

        function play_during_run(obj)
        % The next packet, if its time has come (progress calls it).
            if ~isempty(obj.play_clock) && toc(obj.play_clock) < 1 / obj.play_speed()
                return
            end
            obj.show_packet(obj.single_packet.Value + 1);
            if obj.single_packet.Value >= obj.single_packet.Limits(2)
                obj.set_playing(false);
            end
            obj.play_clock = tic;
            drawnow;
        end

        function on_map_click(obj, point)
        % A click on the 2D map (point = [phi, theta]): the cut through it,
        % of the kind last shown.
            obj.single_point = [point(2), point(1)];
            obj.single_view.Value = obj.last_cut;
            obj.single_through.Value = 'the clicked point';
            obj.draw_beam();
        end

        function single_hover(obj)
        % The readouts of the packet plot and the beam pattern under the
        % mouse.
            obj.show_readout(obj.single_packets_ax, obj.packet_readout(obj.single_packets_ax.CurrentPoint(1, 1:2)));
            obj.show_readout(obj.single_beam_ax, obj.beam_readout(obj.single_beam_ax.CurrentPoint(1, 1:2)));
        end

        function text = packet_readout(obj, point)
        % "packet k, t ms" and every line's value at the packet nearest point.
            text = '';
            r = obj.single_result;
            ax = obj.single_packets_ax;
            if isempty(r) || ~inside(ax, point)
                return
            end
            [which, whole] = obj.left_mode();
            if which > 1
                image = findobj(ax, 'Type', 'image');
                [rows, columns] = size(image.CData);
                nearest = @(ends, value, n) min(max(round((value - ends(1)) / (ends(end) - ends(1)) * (n - 1)) + 1, 1), n);
                level = image.CData(nearest(image.YData, point(2), rows), nearest(image.XData, point(1), columns));
                if whole
                    [~, k] = max(r.packet_end_us / 1e3 >= point(1));
                    where = sprintf('packet %d, %.2f ms', k, point(1));
                else
                    where = sprintf('packet %d, %.1f %ss', round(obj.single_packet.Value), point(1), char(181));
                end
                text = sprintf('%s, %+.1f MHz: %.0f dB over the noise', where, point(2), level);
                return
            end
            run = find(strcmp(obj.single_seed.Items, obj.single_seed.Value), 1);
            t_ms = r.packet_end_us / 1e3;
            [~, k] = min(abs(t_ms - point(1)));
            if strcmp(obj.single_metric.Value, 'SINR')
                values = r.sinr_db(run, k, :);
                nojam = r.nojam_sinr_db(run);
            else
                values = r.mer_db(run, k, :);
                nojam = r.nojam_mer_db(run);
            end
            parts = arrayfun(@(c) sprintf('%s %.1f', gui_plots('label', r.methods{c}), values(c)), ...
                             1:numel(r.methods), 'UniformOutput', false);
            text = sprintf('packet %d, %.2f ms%s: %s | no jammer %.1f dB', k, t_ms(k), ...
                pick(r.scored(k), '', ' (settle)'), strjoin(parts, ' | '), nojam);
        end

        function text = beam_readout(obj, point)
        % The pattern's level under the mouse: on the map, or on a cut.
            text = '';
            ax = obj.single_beam_ax;
            if isempty(obj.single_result) || ~inside(ax, point)
                return
            end
            image = findobj(ax, 'Type', 'image');
            if ~isempty(image)
                x = image.XData;
                y = image.YData;
                [rows, columns] = size(image.CData);
                j = min(max(round((point(1) - x(1)) / (x(end) - x(1)) * (columns - 1)) + 1, 1), columns);
                i = min(max(round((point(2) - y(1)) / (y(end) - y(1)) * (rows - 1)) + 1, 1), rows);
                text = sprintf('%s %.0f%s, %s %.0f%s: %.1f dB', char(952), y(1) + (i - 1) * (y(end) - y(1)) / ...
                    (rows - 1), char(176), char(966), x(1) + (j - 1) * (x(end) - x(1)) / (columns - 1), ...
                    char(176), image.CData(i, j));
                return
            end
            lines = findobj(ax, 'Type', 'line');
            [~, longest] = max(arrayfun(@(h) numel(h.XData), lines));
            pattern = lines(longest);
            [~, k] = min(abs(pattern.XData - point(1)));
            variable = pick(strcmp(obj.single_view.Value, 'cut at constant theta'), char(966), char(952));
            text = sprintf('%s %.0f%s: %.1f dB', variable, pattern.XData(k), char(176), pattern.YData(k));
        end

        function show_readout(~, ax, text)
        % The readout replaces the last line of the plot's title (kept in
        % UserData when the plot is drawn), so it never covers the data; an
        % empty text puts the title back.
            if isempty(ax.UserData)
                return                                       % nothing drawn yet
            end
            lines = cellstr(ax.UserData);
            if ~isempty(text)
                lines{end} = text;
            end
            if ~isequal(cellstr(ax.Title.String), lines)
                ax.Title.String = lines;
            end
        end

        function keep_title(~, ax)
        % The title the readouts return to.
            ax.UserData = ax.Title.String;
        end

        function on_beam_angle(obj)
            obj.single_through.Value = 'a value';
            obj.draw_beam();
        end

        function fill_summary(obj)
            s = obj.single_result.summary;
            rows = {'MER (dB)', s.mer_db; 'output SINR (dB)', s.sinr_db; 'loss to the oracle, MER (dB)', ...
                    s.gap_oracle_mer; 'loss to the oracle, MER, p90 (dB)', s.gap_oracle_mer_p90; ...
                    'loss to no jammer, MER (dB)', s.gap_nojam_mer; 'loss to the oracle, SINR (dB)', ...
                    s.gap_oracle_sinr; 'loss to no jammer, SINR (dB)', s.gap_nojam_sinr; ...
                    'mean per-packet rate (Mb/s)', s.rate_mean; 'rate at the median MER (Mb/s)', s.rate_median_mer};
            data = cell(size(rows, 1) + 1, numel(s.methods) + 1);
            for r = 1:size(rows, 1)
                data{r, 1} = rows{r, 1};
                for c = 1:numel(s.methods)
                    data{r, c + 1} = sprintf('%.2f', rows{r, 2}(c));
                end
            end
            data{end, 1} = 'time to null (us)';
            for c = 1:numel(s.methods)
                if c > numel(s.time_to_null_us)
                    data{end, c + 1} = '-';
                elseif isnan(s.time_to_null_us(c))
                    data{end, c + 1} = sprintf('never (%d of %d)', s.n_never_null(c), s.n_runs);
                else
                    data{end, c + 1} = sprintf('%.0f', s.time_to_null_us(c));
                end
            end
            obj.single_table.ColumnName = [{sprintf('median over %d runs', s.n_runs)}, ...
                                           cellfun(@(m) gui_plots('label', m), s.methods, 'UniformOutput', false)];
            obj.single_table.ColumnWidth = [{215}, repmat({'auto'}, 1, size(data, 2) - 1)];
            obj.single_table.Data = data;
        end

        function on_export_single(obj, kind)
            if isempty(obj.single_result)
                uialert(obj.fig, 'Run first.', 'Export');
                return
            end
            [file, folder] = uiputfile(['*.', kind], 'Export the single run', ['single_run.', kind]);
            figure(obj.fig);
            if isequal(file, 0)
                return
            end
            try
                if strcmp(kind, 'csv')
                    export_csv(obj.single_result, fullfile(folder, file));
                else
                    export_html(obj.single_result, fullfile(folder, file), obj.single_model, obj.single_raw);
                end
            catch err
                uialert(obj.fig, err.message, 'Export');
            end
        end
    end

    % ══════════════════════════════════════════════════════════════
    % SWEEP
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function on_sweep(obj, engine)
            if isempty(obj.cfg)
                return
            end
            if ~obj.begin_run(sprintf('Sweep (%s)', engine), true)
                return
            end
            closer = onCleanup(@() obj.end_run());
            cfg = obj.cfg;                                       % Setup may change while it runs
            warnings = obj.cfg_warnings;
            raw = obj.raw;
            try
                models = obj.get_models();
            catch err
                uialert(obj.fig, err.message, 'Cannot load an array');
                return
            end
            obj.show_start(cfg.sweep.workers);
            progress = @(done, total) obj.progress(done, total);
            try
                result = bench_sweep(cfg, warnings, models, engine, cfg.sweep.workers, progress);
            catch err
                uialert(obj.fig, err.message, 'The sweep stopped');
                return
            end
            if obj.close_pending
                return
            end
            obj.sweep_result = result;
            obj.sweep_raw = raw;
            obj.sweep_array.Items = {obj.sweep_result.arrays.name};
            obj.sweep_array.Value = obj.sweep_array.Items{1};
            obj.draw_sweep();
            obj.update_ran_lines();
            if obj.sweep_result.cancelled
                uialert(obj.fig, 'Cancelled: the cells shown hold the runs that finished.', 'Sweep', 'Icon', 'warning');
            end
        end

        function draw_sweep(obj)
            s = obj.sweep_result;
            if isempty(s)
                return
            end
            a = find(strcmp({s.arrays.name}, obj.sweep_array.Value), 1);
            metric = lower(obj.sweep_metric.Value);
            reference = 'oracle';
            if strcmp(obj.sweep_reference.Value, 'no jammer')
                reference = 'nojam';
            end
            rate = 'mean';
            if strcmp(obj.sweep_rate.Value, 'rate at the median MER')
                rate = 'median_mer';
            end
            methods = s.arrays(a).methods;
            unit = pick(strcmp(metric, 'rate'), 'Mbps', 'dB');
            obj.sweep_unit.Text = pick(strcmp(metric, 'rate'), 'Mb/s', 'dB');
            obj.sweep_auto.Value = isempty(obj.sweep_limits.(unit));
            set([obj.sweep_min, obj.sweep_max], 'Enable', on_off(~obj.sweep_auto.Value));
            for k = 1:numel(obj.sweep_axes)
                if k <= numel(methods) - 2
                    obj.sweep_axes(k).Visible = 'on';
                    drawn = gui_plots('heatmap', obj.sweep_axes(k), s, a, k, metric, reference, rate, ...
                                      obj.sweep_limits.(unit));
                    obj.sweep_min.Value = drawn(1);
                    obj.sweep_max.Value = drawn(2);
                    bar = colorbar(obj.sweep_axes(k));   % the existing one ([MATLAB] UIAxes.Colorbar: R2021b+)
                    bar.Label.String = obj.sweep_unit.Text;   % the menus name the measure
                    image = findobj(obj.sweep_axes(k), 'Type', 'image');
                    image.ButtonDownFcn = @(~, ~) obj.on_sweep_click(obj.sweep_axes(k).CurrentPoint(1, 1:2));
                else
                    cla(obj.sweep_axes(k));
                    obj.sweep_axes(k).Visible = 'off';
                    colorbar(obj.sweep_axes(k), 'off');
                end
            end
            note = '';
            if strcmp(s.engine, 'preview')
                note = 'PREVIEW: steady state, continuous jammer; see the validation page for its accuracy. ';
            end
            if ~s.validated
                note = [note, 'Advanced values outside the validated settings. '];
            end
            obj.sweep_hover.Value = [note, 'Hover over a cell for its numbers; click it to run it as a single run.'];
        end

        function on_scale(obj, which, previous)
        % The colour scale: automatic, or the min and max typed (kept per
        % unit, dB or Mb/s). A min not below the max is refused.
            unit = pick(strcmp(obj.sweep_metric.Value, 'rate'), 'Mbps', 'dB');
            switch which
                case 'auto'
                    if obj.sweep_auto.Value
                        obj.sweep_limits.(unit) = [];
                    else
                        obj.sweep_limits.(unit) = [obj.sweep_min.Value, obj.sweep_max.Value];
                    end
                otherwise
                    if obj.sweep_min.Value >= obj.sweep_max.Value
                        field = pick(strcmp(which, 'min'), 'sweep_min', 'sweep_max');
                        obj.(field).Value = previous;
                        obj.sweep_hover.Value = 'The colour scale''s min must be below its max.';
                        return
                    end
                    obj.sweep_limits.(unit) = [obj.sweep_min.Value, obj.sweep_max.Value];
            end
            obj.draw_sweep();
        end

        function update_sweep_loading(obj)
        % The loading the sweep's max SINR (and gap MVDR's check) will use: in
        % words, and in numbers for every array already loaded.
            if isempty(obj.cfg)
                obj.sweep_loading_note.Value = '';
                return
            end
            c = obj.cfg;
            snrs = c.sweep.snr_port_db;
            if strcmp(c.sweep.loading, 'rule')
                words = sprintf(['The rule at each cell''s own SNR (%g to %g dB %s), with the assumed errors of ' ...
                    'Setup > Methods'], min(snrs), max(snrs), power_reference(c).where);
            elseif strcmp(c.loading.source, 'value')
                obj.sweep_loading_note.Value = sprintf('L = %.4g in every cell, the value set in Setup > Methods.', ...
                                                       c.loading.value);
                return
            else
                snrs = c.loading.snr_top_db;
                words = sprintf(['The rule at the SNR top (%g dB %s) with the assumed errors, as Setup > Methods ' ...
                    'sets it: the same L in every cell'], snrs, power_reference(c).where);
            end
            numbers = {};
            for a = 1:numel(c.arrays)
                key = sprintf('%s|%s|%s|%.12g', c.arrays(a).folder, c.arrays(a).sweep_folder, ...
                              c.arrays(a).component, c.carrier_hz);
                if ~isKey(obj.models, key)
                    continue
                end
                model = obj.models(key);
                values = [];
                try
                    for p = 1:size(c.geometry.pairs, 1)
                        profile = array_profile(model, c.geometry.pairs(p, 1), c.geometry.pairs(p, 2));
                        for snr = snrs(:).'
                            values(end + 1) = bench_loading(setfield(c, 'loading', setfield(c.loading, ...
                                'source', 'rule')), model, profile, snr); %#ok<AGROW,SFLD>
                        end
                    end
                catch err
                    obj.sweep_loading_note.Value = sprintf('%s: %s', words, err.message);
                    return
                end
                if max(values) - min(values) < 0.005 * max(values)
                    numbers{end + 1} = sprintf('%s: L = %.4g', model.name, values(1)); %#ok<AGROW>
                else
                    numbers{end + 1} = sprintf('%s: L = %.4g to %.4g', model.name, min(values), max(values)); %#ok<AGROW>
                end
            end
            if isempty(numbers)
                obj.sweep_loading_note.Value = [words, '. L shows once the array is loaded (Check, or a run).'];
            else
                obj.sweep_loading_note.Value = sprintf('%s. %s.', words, strjoin(numbers, '; '));
            end
        end

        function on_range(obj, which)
        % A list from a range: its min, its max, and a step or a number of
        % points, with the list it makes shown before it is used.
            path = {'sweep', [which, '_port_db']};
            current = sort(double(get_key(obj.raw, path)));
            if isempty(current)
                current = 0;
            end
            spacing = unique(round(diff(current) * 1e6) / 1e6);
            if ~isempty(obj.range_dialog) && isvalid(obj.range_dialog)   % one at a time
                delete(obj.range_dialog);
            end
            d = uifigure('Name', sprintf('%s list from a range', upper(which)), 'Resize', 'off', 'Visible', 'off');
            try
                d.WindowStyle = 'modal';                         % [MATLAB] a modal uifigure: not in R2020a
            catch
            end
            if isprop(d, 'Theme')                                % [MATLAB] themes: R2025a+
                d.Theme = obj.theme;
            end
            d.Position = [obj.fig.Position(1:2) + max(0, (obj.fig.Position(3:4) - [380, 250]) / 2), 380, 250];
            g = uigridlayout(d, [6, 2]);
            g.RowHeight = {24, 24, 24, 24, '1x', 30};
            g.ColumnWidth = {'1x', 160};
            uilabel(g, 'Text', 'min (dB)');
            low = uieditfield(g, 'numeric', 'Value', current(1));
            uilabel(g, 'Text', 'max (dB)');
            high = uieditfield(g, 'numeric', 'Value', current(end));
            uilabel(g, 'Text', 'spaced by');
            mode = uidropdown(g, 'Items', {'a step (dB)', 'a number of points'}, 'ItemsData', {'step', 'points'});
            uilabel(g, 'Text', 'step or points');
            amount = uieditfield(g, 'numeric');
            if isscalar(spacing) && spacing > 0                  % evenly spaced now: keep its step
                amount.Value = spacing;
            else
                mode.Value = 'points';
                amount.Value = max(2, numel(current));
            end
            preview = note_area(g);
            preview.Layout.Column = [1, 2];
            buttons = uigridlayout(g, [1, 3]);
            buttons.Layout.Column = [1, 2];
            buttons.ColumnWidth = {'1x', 90, 90};
            buttons.Padding = [0, 0, 0, 0];
            uilabel(buttons, 'Text', '');
            ok = uibutton(buttons, 'Text', 'Use it', 'FontWeight', 'bold');
            uibutton(buttons, 'Text', 'Cancel', 'ButtonPushedFcn', @(~, ~) delete(d));
            show = @() obj.range_preview(preview, ok, low.Value, high.Value, mode.Value, amount.Value);
            set([low, high, mode, amount], 'ValueChangedFcn', @(~, ~) show());
            ok.ButtonPushedFcn = @(~, ~) obj.apply_range(d, path, low.Value, high.Value, mode.Value, amount.Value);
            show();
            obj.range_dialog = d;
            d.Visible = 'on';
        end

        function range_preview(~, preview, ok, low, high, mode, amount)
            try
                values = range_values(low, high, mode, amount);
                preview.Value = sprintf('%d values: %s', numel(values), to_text(values));
                ok.Enable = 'on';
            catch err
                preview.Value = err.message;
                ok.Enable = 'off';
            end
        end

        function apply_range(obj, dialog, path, low, high, mode, amount)
            obj.raw = set_key(obj.raw, path, range_values(low, high, mode, amount));
            if ~isempty(dialog) && isvalid(dialog)
                delete(dialog);
            end
            obj.changed();
        end

        function on_sweep_click(obj, point)
        % A click on a cell: run its SNR, JNR and direction pair as a single
        % run, once the user agrees (it changes Setup).
            if obj.refuse_busy()
                return
            end
            s = obj.sweep_result;
            j = round(point(1));
            i = round(point(2));
            if isempty(s) || j < 1 || j > numel(s.jnr_port_db) || i < 1 || i > numel(s.snr_port_db)
                return
            end
            pairs = s.pairs;
            message = sprintf(['Run SNR %g dB, JNR %g dB %s on %s as a single run? This sets Setup > Power ' ...
                'and Setup > Directions to the cell''s values.'], s.snr_port_db(i), s.jnr_port_db(j), ...
                power_reference(s.config).where, obj.sweep_array.Value);
            if strcmp(s.engine, 'preview')
                message = [message, ' The cell is a preview (steady state); the single run simulates the packets.'];
            end
            if strcmp(s.config.sweep.loading, 'rule')
                message = [message, ' The sweep set max SINR''s loading by the rule at each cell''s SNR; the ' ...
                    'single run uses Setup > Methods.'];
            end
            if size(pairs, 1) == 1
                options = {'Run', 'Cancel'};
            elseif size(pairs, 1) <= 4
                message = [message, ' The cell pools ', num2str(size(pairs, 1)), ' direction pairs: choose one.'];
                options = [arrayfun(@(p) sprintf('pair %d (%g, %g; %g, %g)', p, pairs(p, :)), 1:size(pairs, 1), ...
                                    'UniformOutput', false), {'Cancel'}];
            else
                message = [message, sprintf(' The cell pools %d direction pairs; the single run takes the first.', ...
                    size(pairs, 1))];
                options = {'Run', 'Cancel'};
            end
            choice = uiconfirm(obj.fig, message, 'Run this cell', 'Options', options, 'DefaultOption', 1, ...
                               'CancelOption', numel(options));
            k = find(strcmp(options, choice), 1);
            if k == numel(options)
                return
            end
            obj.run_cell(i, j, min(k, size(pairs, 1)));
        end

        function run_cell(obj, i, j, pair_index)
        % Setup takes the cell's SNR, JNR, what they refer to, and its pair;
        % the single run runs it.
            s = obj.sweep_result;
            pair = s.pairs(pair_index, :);
            obj.raw.power.reference = power_reference(s.config).name;
            obj.raw.power.snr_port_db = s.snr_port_db(i);
            obj.raw.power.jnr_port_db = s.jnr_port_db(j);
            obj.raw.geometry.signal = struct('theta_deg', pair(1), 'phi_deg', pair(2));
            obj.raw.geometry.jammer = struct('theta_deg', pair(3), 'phi_deg', pair(4));
            obj.changed();
            if ~isempty(obj.cfg_error)
                return
            end
            obj.run_result_array(obj.sweep_array.Value);
        end

        function on_mouse_move(obj)
            if obj.tabs.SelectedTab == obj.single_tab && ~isempty(obj.single_result)
                obj.single_hover();
                return
            end
            if obj.tabs.SelectedTab == obj.map_tab
                obj.map_hover_move();
                return
            end
            s = obj.sweep_result;
            if isempty(s) || obj.tabs.SelectedTab ~= obj.sweep_tab
                return
            end
            a = find(strcmp({s.arrays.name}, obj.sweep_array.Value), 1);
            A = s.arrays(a);
            for k = 1:numel(obj.sweep_axes)
                ax = obj.sweep_axes(k);
                if strcmp(ax.Visible, 'off')
                    continue
                end
                point = ax.CurrentPoint;
                j = round(point(1, 1));
                i = round(point(1, 2));
                if j >= 1 && j <= numel(s.jnr_port_db) && i >= 1 && i <= numel(s.snr_port_db)
                    obj.sweep_hover.Value = sprintf(['%s, SNR %g dB, JNR %g dB %s (%d runs): MER %.2f dB (%.2f to the ' ...
                        'oracle, p90 %.2f; %.2f to no jammer), SINR %.2f dB, rate %.0f Mb/s mean, %.0f at the ' ...
                        'median MER. No jammer: MER %.2f dB.'], gui_plots('label', A.methods{k}), ...
                        s.snr_port_db(i), s.jnr_port_db(j), power_reference(s.config).where, ...
                        A.n_runs(i, j), A.mer_db(i, j, k), ...
                        A.gap_oracle_mer(i, j, k), A.gap_oracle_mer_p90(i, j, k), A.gap_nojam_mer(i, j, k), ...
                        A.sinr_db(i, j, k), A.rate_mean(i, j, k), A.rate_median_mer(i, j, k), A.nojam_mer_db(i, j));
                    if isfield(A, 'loading')                     % max SINR's L in this cell (per pair)
                        L = A.loading(i, :);
                        if max(L) - min(L) < 0.005 * max(L)
                            obj.sweep_hover.Value = sprintf('%s Max SINR''s L here: %.4g.', obj.sweep_hover.Value, L(1));
                        else
                            obj.sweep_hover.Value = sprintf('%s Max SINR''s L here: %.4g to %.4g over the pairs.', ...
                                obj.sweep_hover.Value, min(L), max(L));
                        end
                    end
                    return
                end
            end
        end

        function show_loaded_sweep(obj, sweep)
            obj.sweep_result = sweep;
            obj.sweep_raw = [];                                  % not stored with a saved sweep
            obj.sweep_array.Items = {obj.sweep_result.arrays.name};
            obj.sweep_array.Value = obj.sweep_array.Items{1};
            obj.draw_sweep();
            obj.update_ran_lines();
        end

        function on_sweep_file(obj, action)
            switch action
                case 'save'
                    if isempty(obj.sweep_result)
                        uialert(obj.fig, 'Run a sweep first.', 'Save');
                        return
                    end
                    [file, folder] = uiputfile('*.mat', 'Save the sweep', 'sweep.mat');
                    figure(obj.fig);
                    if ~isequal(file, 0)
                        sweep = obj.sweep_result; %#ok<NASGU>
                        save(fullfile(folder, file), 'sweep', '-v7');
                    end
                case 'load'
                    [file, folder] = uigetfile('*.mat', 'Load a sweep');
                    figure(obj.fig);
                    if isequal(file, 0)
                        return
                    end
                    loaded = load(fullfile(folder, file));
                    if ~isfield(loaded, 'sweep')
                        uialert(obj.fig, 'Not a saved sweep (no variable ''sweep'').', 'Load');
                        return
                    end
                    obj.show_loaded_sweep(loaded.sweep);
                case 'csv'
                    if isempty(obj.sweep_result)
                        uialert(obj.fig, 'Run a sweep first.', 'Export');
                        return
                    end
                    [file, folder] = uiputfile('*.csv', 'Export the sweep', 'sweep.csv');
                    figure(obj.fig);
                    if ~isequal(file, 0)
                        export_csv(obj.sweep_result, fullfile(folder, file));
                    end
                case 'html'
                    if isempty(obj.sweep_result)
                        uialert(obj.fig, 'Run a sweep first.', 'Export');
                        return
                    end
                    [file, folder] = uiputfile('*.html', 'Export the sweep', 'sweep.html');
                    figure(obj.fig);
                    if ~isequal(file, 0)
                        try
                            export_html(obj.sweep_result, fullfile(folder, file), [], obj.sweep_raw, obj.sweep_limits);
                        catch err
                            uialert(obj.fig, err.message, 'Export');
                        end
                    end
            end
        end
    end

    % ══════════════════════════════════════════════════════════════
    % JAMMER MAP
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function on_map(obj)
            if isempty(obj.cfg)
                return
            end
            if ~obj.begin_run('Jammer map', true)
                return
            end
            closer = onCleanup(@() obj.end_run());
            cfg = obj.cfg;                                       % Setup may change while it runs
            warnings = obj.cfg_warnings;
            raw = obj.raw;
            try
                models = obj.get_models();
            catch err
                uialert(obj.fig, err.message, 'Cannot load an array');
                return
            end
            obj.show_start(0);
            progress = @(done, total) obj.progress(done, total);
            try
                result = bench_jammer_map(cfg, warnings, models, progress);
            catch err
                uialert(obj.fig, err.message, 'The map stopped');
                return
            end
            if obj.close_pending
                return
            end
            if isempty(obj.map_result) || ~strcmp(obj.map_result.power_reference, result.power_reference)
                % The view each choice is for; kept as chosen while it stays.
                obj.map_reference.Value = pick(strcmp(result.power_reference, 'isotropic'), 'level', 'nojam');
            end
            obj.map_result = result;
            obj.map_raw = raw;
            obj.map_array.Items = {obj.map_result.arrays.name};
            obj.map_array.Value = obj.map_array.Items{1};
            obj.draw_map();
            obj.update_ran_lines();
            if obj.map_result.cancelled
                uialert(obj.fig, ['Cancelled: the directions not computed are blank, and the summary leaves ' ...
                    'them out.'], 'Jammer map', 'Icon', 'warning');
            end
        end

        function [metric, reference] = map_measure(obj)
            metric = lower(obj.map_metric.Value);
            reference = obj.map_reference.Value;
        end

        function kind = map_scale_kind(obj)
        % Which of map_limits the view shown uses.
            [metric, reference] = obj.map_measure();
            kind = pick(strcmp(metric, 'rate'), 'Mbps', pick(strcmp(reference, 'level'), 'level', 'dB'));
        end

        function draw_map(obj)
            m = obj.map_result;
            if isempty(m)
                return
            end
            a = find(strcmp({m.arrays.name}, obj.map_array.Value), 1);
            [metric, reference] = obj.map_measure();
            unit = obj.map_scale_kind();
            obj.map_unit.Text = pick(strcmp(metric, 'rate'), 'Mb/s', 'dB');
            obj.map_auto.Value = isempty(obj.map_limits.(unit));
            set([obj.map_min, obj.map_max], 'Enable', on_off(~obj.map_auto.Value));
            columns = m.arrays(a).methods;
            for k = 1:numel(obj.map_axes)
                ax = obj.map_axes(k);
                if k <= numel(columns)
                    ax.Visible = 'on';
                    drawn = gui_plots('jammer_map', ax, m, a, k, metric, reference, obj.map_limits.(unit));
                    obj.map_min.Value = drawn(1);
                    obj.map_max.Value = drawn(2);
                    bar = colorbar(ax);                  % the existing one; the menus name the measure
                    bar.Label.String = obj.map_unit.Text;
                    image = findobj(ax, 'Type', 'image');
                    image.ButtonDownFcn = @(~, ~) obj.on_jammer_map_click(ax.CurrentPoint(1, 1:2));
                else
                    cla(ax);
                    ax.Visible = 'off';
                    colorbar(ax, 'off');
                    title(ax, '');
                end
            end
            obj.fill_map_table();
            obj.show_map_readout([], obj.map_idle_note());
        end

        function fill_map_table(obj)
            if isempty(obj.map_result)
                obj.map_table.Data = {};
                obj.map_array_table.Data = {};
                obj.map_table_note.Value = '';
                return
            end
            [metric, reference] = obj.map_measure();
            [rows, columns, note] = bench_map_table(obj.map_result, metric, reference, obj.map_guard_box.Value);
            obj.map_table.ColumnName = columns;
            obj.map_table.Data = rows;
            obj.map_table_note.Value = note;
            [rows, columns] = bench_map_arrays(obj.map_result);
            obj.map_array_table.ColumnName = columns;
            obj.map_array_table.Data = rows;
        end

        function on_map_scale(obj, which, previous)
        % The maps' colour scale: automatic, or the min and max typed (kept
        % for a loss, a level and a rate). A min not below the max is refused.
            unit = obj.map_scale_kind();
            switch which
                case 'auto'
                    if obj.map_auto.Value
                        obj.map_limits.(unit) = [];
                    else
                        obj.map_limits.(unit) = [obj.map_min.Value, obj.map_max.Value];
                    end
                otherwise
                    if obj.map_min.Value >= obj.map_max.Value
                        field = pick(strcmp(which, 'min'), 'map_min', 'map_max');
                        obj.(field).Value = previous;
                        obj.show_map_readout([], 'The colour scale''s min must be below its max.');
                        return
                    end
                    obj.map_limits.(unit) = [obj.map_min.Value, obj.map_max.Value];
            end
            obj.draw_map();
        end

        function r = map_readout(obj, theta, phi)
        % What the panels under the maps show for the direction nearest
        % (theta, phi), for the array and measure chosen; [] outside the map.
            m = obj.map_result;
            r = [];
            [i, j] = map_index(m, theta, phi);
            if isempty(i)
                return
            end
            A = m.arrays(find(strcmp({m.arrays.name}, obj.map_array.Value), 1));
            r = struct('direction', sprintf('%s %g%s,  %s %g%s', char(952), m.theta_deg(i), char(176), char(966), ...
                       m.phi_deg(j), char(176)), ...
                       'separation', sprintf('%.1f%s from the signal', m.angle_to_signal_deg(i, j), char(176)), ...
                       'values', [], 'builds', A.n_runs(i, j), 'nojam', '', 'note', '');
            if isempty(A.methods) || A.n_runs(i, j) == 0
                r.note = 'Not computed: the map was cancelled.';
                return
            end
            [metric, reference] = obj.map_measure();
            for c = 1:numel(A.methods)
                values = gui_plots('map_values', [], m, a_index(m, A.name), c, metric, reference);
                r.values(c) = values(i, j);
            end
            shown = pick(strcmp(metric, 'sinr'), 'nojam_sinr_db', 'nojam_mer_db');
            r.nojam = sprintf('%.2f dB', A.(shown)(i, j));
            r.note = 'Outside the guard sector.';
            if A.in_guard(i, j)
                r.note = 'Inside the guard sector: a null here also cancels the signal.';
            elseif A.near_mirror(i, j) && A.is_mirror_ambiguous
                r.note = sprintf('Near the signal''s theta-mirror (coherence %.2f): hard to tell from it.', ...
                                 A.mirror_coherence);
            end
            if strcmp(m.power_reference, 'isotropic')
                r.note = sprintf('Element gain %.1f dBi: JNR %.1f dB per port. %s', A.jammer_gain_dbi(i, j), ...
                                 A.jnr_port_db(i, j), r.note);
            end
        end

        function show_map_readout(obj, r, note)
        % Fill the panels under the maps. r: from map_readout, or [] for no
        % direction, with a note.
            p = obj.map_panels;
            if isempty(r)
                r = struct('direction', char(8211), 'separation', '', 'values', [], 'builds', 0, 'nojam', '', ...
                           'note', note);
            end
            p.direction.Text = r.direction;
            p.separation.Text = r.separation;
            p.nojam.Text = pick(isempty(r.nojam), char(8211), r.nojam);
            p.note.Value = r.note;
            methods = {};
            measure = 'Reading';
            [metric, reference] = obj.map_measure();
            if ~isempty(obj.map_result)
                a = a_index(obj.map_result, obj.map_array.Value);
                methods = obj.map_result.arrays(a).methods;
                if ~isempty(methods)
                    [~, label] = gui_plots('map_values', [], obj.map_result, a, 1, metric, reference);
                    measure = [upper(label(1)), label(2:end)];
                end
            end
            if r.builds > 0
                measure = sprintf('%s, median of %d builds', measure, r.builds);
            end
            p.measure.Title = measure;
            dark = strcmp(obj.theme, 'dark');
            for c = 1:numel(p.names)
                p.names(c).Text = '';
                p.values(c).Text = '';
                if c > numel(methods)
                    continue
                end
                p.names(c).Text = gui_plots('label', methods{c});
                p.names(c).FontColor = gui_plots('colour', methods{c}, dark);
                p.values(c).Text = char(8211);
                p.values(c).FontColor = obj.colour('muted');
                if c <= numel(r.values)
                    p.values(c).Text = sprintf(pick(strcmp(metric, 'rate'), '%.1f', '%.2f'), r.values(c));
                    if ~strcmp(metric, 'rate') && ~strcmp(reference, 'level')   % a loss: as the single run's tiles
                        level = pick(r.values(c) < 1, 'ok', pick(r.values(c) < 3, 'warning', 'error'));
                        p.values(c).FontColor = obj.colour(level);
                    end
                end
            end
        end

        function text = map_read_text(obj)
        % The panels as one text (tests).
            p = obj.map_panels;
            text = strjoin([{p.direction.Text, p.separation.Text, p.measure.Title}, ...
                arrayfun(@(n, v) sprintf('%s %s', n.Text, v.Text), p.names, p.values, 'UniformOutput', false), ...
                {['no jammer ', p.nojam.Text], strjoin(cellstr(p.note.Value), ' ')}], ' | ');
        end

        function note = map_idle_note(obj)
        % The note while no direction is under the mouse.
            if isempty(obj.map_result)
                note = 'No map yet: press Map (preview), or Ctrl+R.';
                return
            end
            note = 'Hover over a map to read it. Preview: a continuous jammer, settled.';
            if ~obj.map_result.validated
                note = 'Advanced values outside the validated settings.';
            end
            names = cellfun(@(a) to_text(a.name), obj.raw.arrays, 'UniformOutput', false);
            if ~isequal(names(:), reshape({obj.map_result.arrays.name}, [], 1))
                note = 'Setup > Arrays has changed since this map. Run it again.';
            end
        end

        function map_hover_move(obj)
            if isempty(obj.map_result)
                return
            end
            for ax = obj.map_axes
                if strcmp(ax.Visible, 'off')
                    continue
                end
                point = ax.CurrentPoint(1, 1:2);
                if inside(ax, point)
                    r = obj.map_readout(point(2), point(1));
                    if ~isempty(r)
                        obj.show_map_readout(r, '');
                    end
                    return
                end
            end
        end

        function on_jammer_map_click(obj, point)
        % A click on a direction: run it as a single run, once the user
        % agrees (it changes Setup).
            if obj.refuse_busy()
                return
            end
            m = obj.map_result;
            if isempty(m)
                return
            end
            [i, j] = map_index(m, point(2), point(1));
            if isempty(i)
                return
            end
            message = sprintf(['Run the jammer at theta %g, phi %g deg on %s as a single run, SNR %g dB and JNR %g dB ' ...
                '%s? This sets Setup > Directions (the signal at theta %g, phi %g deg, the jammer here) and ' ...
                'Setup > Power. The map is a preview of a continuous jammer; the single run simulates the packets ' ...
                'with Setup > Jammer''s jammer and max SINR''s loading of Setup > Methods.'], m.theta_deg(i), ...
                m.phi_deg(j), obj.map_array.Value, m.snr_db, m.jnr_db, power_reference(m.config).where, m.signal_deg);
            choice = uiconfirm(obj.fig, message, 'Run this direction', 'Options', {'Run', 'Cancel'}, ...
                               'DefaultOption', 1, 'CancelOption', 2);
            if strcmp(choice, 'Run')
                obj.run_map_direction(m.theta_deg(i), m.phi_deg(j));
            end
        end

        function run_map_direction(obj, theta, phi)
        % Setup takes the map's signal, SNR, JNR and what they refer to, and
        % this jammer direction; the single run runs it.
            m = obj.map_result;
            obj.raw.power.reference = m.power_reference;
            obj.raw.power.snr_port_db = m.snr_db;
            obj.raw.power.jnr_port_db = m.jnr_db;
            obj.raw.geometry.signal = struct('theta_deg', m.signal_deg(1), 'phi_deg', m.signal_deg(2));
            obj.raw.geometry.jammer = struct('theta_deg', theta, 'phi_deg', mod(phi, 360));
            obj.changed();
            obj.run_result_array(obj.map_array.Value);
        end

        function run_result_array(obj, name)
        % The single run of a result's array, if Setup still has it.
            if ~isempty(obj.cfg_error)
                return
            end
            if ~ismember(name, obj.single_array.Items)
                uialert(obj.fig, sprintf('Setup > Arrays no longer has %s.', name), 'Not run');
                return
            end
            obj.single_array.Value = name;
            obj.tabs.SelectedTab = obj.single_tab;
            obj.on_single_run();
        end

        function on_map_file(obj, kind)
            if isempty(obj.map_result)
                uialert(obj.fig, 'Make a map first.', 'Export');
                return
            end
            [file, folder] = uiputfile(['*.', kind], 'Export the jammer map', ['jammer_map.', kind]);
            figure(obj.fig);
            if isequal(file, 0)
                return
            end
            try
                if strcmp(kind, 'csv')
                    export_csv(obj.map_result, fullfile(folder, file));
                else
                    export_html(obj.map_result, fullfile(folder, file), [], obj.map_raw, obj.map_limits);
                end
            catch err
                uialert(obj.fig, err.message, 'Export');
            end
        end
    end

    % ══════════════════════════════════════════════════════════════
    % PREFERENCES, THEME, HELP, KEYS
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function p = load_prefs(obj)
        % The remembered window (the defaults on first use, and in tests).
            p = struct('theme', 'dark', 'position', [], 'maximized', true, 'tab', 'Setup', ...
                       'open_sections', {{'arrays', 'directions'}}, 'recent', {{}});
            if obj.test_mode
                return
            end
            for f = fieldnames(p).'
                if ispref(NotMyJamApp.PREFS, f{1})
                    value = getpref(NotMyJamApp.PREFS, f{1});
                    if strcmp(class(value), class(p.(f{1}))) || (isnumeric(value) && isnumeric(p.(f{1}))) || ...
                       (islogical(p.(f{1})) && isscalar(value) && (islogical(value) || isnumeric(value)))
                        p.(f{1}) = value;
                    end
                end
            end
            if ~ismember(p.theme, {'dark', 'light'})
                p.theme = 'dark';
            end
            p.recent = p.recent(cellfun(@ischar, p.recent));
        end

        function save_prefs(obj)
            if obj.test_mode || ~isvalid(obj.fig)
                return
            end
            open = arrayfun(@(x) strcmp(x.panel.Visible, 'on'), obj.sections);
            obj.prefs.open_sections = {obj.sections(open).key};
            obj.prefs.maximized = strcmp(obj.fig.WindowState, 'maximized');
            if strcmp(obj.fig.WindowState, 'normal')          % a maximized window keeps its normal size
                obj.prefs.position = obj.fig.Position;
            end
            obj.prefs.tab = obj.tabs.SelectedTab.Title;
            obj.prefs.theme = obj.theme;
            names = fieldnames(obj.prefs).';
            values = cellfun(@(f) obj.prefs.(f), names, 'UniformOutput', false);
            setpref(NotMyJamApp.PREFS, names, values);
        end

        function restore_window(obj)
        % The remembered size, place and tab; shown afterwards.
            position = obj.prefs.position;
            if numel(position) == 4 && position(3) >= 900 && position(4) >= 600
                screens = get(groot, 'MonitorPositions');
                visible = any(position(1) + 100 > screens(:, 1) & position(1) < screens(:, 1) + screens(:, 3) - 100 & ...
                              position(2) + 100 > screens(:, 2) & position(2) < screens(:, 2) + screens(:, 4) - 100);
                if visible
                    obj.fig.Position = position;
                end
            end
            tab = findobj(obj.tabs.Children, 'flat', 'Title', obj.prefs.tab);
            if ~isempty(tab)
                obj.tabs.SelectedTab = tab(1);
            end
            obj.fig.Visible = 'on';
            if obj.prefs.maximized && ~obj.test_mode
                obj.fig.WindowState = 'maximized';
            end
        end

        function add_recent(obj, path)
            recent = obj.prefs.recent(~strcmpi(obj.prefs.recent, path));
            obj.prefs.recent = [{path}, recent(1:min(end, NotMyJamApp.N_RECENT - 1))];
            if ~obj.test_mode
                setpref(NotMyJamApp.PREFS, 'recent', obj.prefs.recent);
            end
            obj.refresh_file_menus();
        end

        function refresh_file_menus(obj)
            delete(obj.menu_recent.Children);
            delete(obj.menu_examples.Children);
            for k = 1:numel(obj.prefs.recent)
                path = obj.prefs.recent{k};
                uimenu(obj.menu_recent, 'Text', path, 'MenuSelectedFcn', @(~, ~) obj.open_from_menu(path));
            end
            obj.menu_recent.Enable = on_off(~isempty(obj.prefs.recent));
            examples = {};
            if ~isempty(obj.home)
                shipped = fullfile(obj.home, 'source', 'bench_config.yaml');
                if isfile(shipped)
                    examples{end + 1} = shipped;
                end
                listing = dir(fullfile(obj.home, 'examples', '*.yaml'));
                examples = [examples, fullfile({listing.folder}, {listing.name})];
            end
            for k = 1:numel(examples)
                path = examples{k};
                [~, name, ext] = fileparts(path);
                uimenu(obj.menu_examples, 'Text', [name, ext], 'MenuSelectedFcn', @(~, ~) obj.open_from_menu(path));
            end
            obj.menu_examples.Enable = on_off(~isempty(examples));
        end

        function open_from_menu(obj, path)
            if obj.refuse_busy() || ~obj.may_discard()
                return
            end
            if ~isfile(path)
                uialert(obj.fig, sprintf('%s no longer exists.', path), 'Cannot open the configuration');
                obj.prefs.recent = obj.prefs.recent(~strcmpi(obj.prefs.recent, path));
                obj.refresh_file_menus();
                return
            end
            try
                obj.open_config(path);
            catch err
                uialert(obj.fig, err.message, 'Cannot open the configuration');
            end
        end

        function set_theme(obj, name)
            if ~themes_supported()
                return
            end
            obj.theme = name;
            obj.fig.Theme = name;
            obj.menu_dark.Checked = on_off(strcmp(name, 'dark'));
            obj.colour_groups();
            obj.update_array_files();
            obj.update_status();
            obj.redraw_all();
            if ~obj.test_mode
                setpref(NotMyJamApp.PREFS, 'theme', name);
            end
        end

        function c = colour(obj, name)
            if strcmp(obj.theme, 'dark')
                c = NotMyJamApp.COLOURS_DARK.(name);
            else
                c = NotMyJamApp.COLOURS.(name);
            end
        end

        function redraw_all(obj)
        % Every plot again, in the theme's colours.
            if ~isempty(obj.calc)
                gui_plots('window', obj.calc_window_ax, obj.calc);
                gui_plots('loss', obj.calc_loss_ax, obj.calc);
                obj.show_mc();
            end
            obj.draw_single();
            obj.draw_sweep();
            obj.draw_map();
        end

        function target = tab_help(obj)
            switch obj.tabs.SelectedTab.Title
                case 'Setup'
                    target = 'user_guide.html#setup';
                case 'Loading calculator'
                    target = 'max_sinr.html#the-loading-window';
                case 'Single run'
                    target = 'user_guide.html#single-run';
                case 'Jammer map'
                    target = 'user_guide.html#jammer-map';
                otherwise
                    target = 'user_guide.html#sweep';
            end
        end

        function open_help(obj, target)
        % A documentation page (page.html#anchor) in the system browser.
            parts = strsplit(target, '#');
            if isempty(obj.home)
                obj.last_help = '';
                uialert(obj.fig, ['The documentation was not found: it is in the docs folder of the not_my_jam ' ...
                    'package, beside app and source.'], 'Help');
                return
            end
            file = fullfile(obj.home, 'docs', parts{1});
            if ~isfile(file)
                obj.last_help = '';
                uialert(obj.fig, sprintf('The documentation page %s was not found.', file), 'Help');
                return
            end
            url = ['file:///', strrep(strrep(file, '\', '/'), ' ', '%20')];
            if numel(parts) > 1
                url = [url, '#', parts{2}];
            end
            obj.last_help = url;
            if obj.test_mode
                return
            end
            % Windows opens a local file without its #section: a page that redirects keeps it.
            redirect = fullfile(tempdir, 'not_my_jam_help.html');
            file_id = fopen(redirect, 'w', 'n', 'UTF-8');
            fprintf(file_id, ['<!DOCTYPE html><meta charset="utf-8"><meta http-equiv="refresh" content="0; url=%s">' ...
                              '<a href="%s">not_my_jam help</a>\n'], url, url);
            fclose(file_id);
            if ispc
                winopen(redirect);                                % [MATLAB] winopen: Windows only
            else
                web(redirect, '-browser');
            end
        end

        function on_key(obj, event)
            control = any(strcmp(event.Modifier, 'control'));
            switch lower(event.Key)
                case 'o'
                    if control
                        obj.on_load();
                    end
                case 's'
                    if control
                        obj.on_save(false);
                    end
                case 'r'
                    if control
                        obj.run_this_tab();
                    end
                case 'f'
                    if control
                        obj.on_search();
                    end
                case 'f1'
                    obj.open_help(obj.tab_help());
            end
        end

        function on_search(obj)
        % Help > Search: the documentation's sections holding every word
        % typed (the index the docs build writes); Open shows the chosen
        % one in the browser at its section.
            if ~isempty(obj.search_window) && isvalid(obj.search_window)
                figure(obj.search_window);
                return
            end
            file = fullfile(obj.home, 'docs', 'search_index.json');
            if isempty(obj.home) || ~isfile(file)
                uialert(obj.fig, ['The documentation''s search index was not found: it is docs/search_index.json ' ...
                    'in the not_my_jam package, beside app and source.'], 'Search');
                return
            end
            file_id = fopen(file, 'r', 'n', 'UTF-8');
            closer = onCleanup(@() fclose(file_id));
            obj.search_index = jsondecode(fread(file_id, '*char').');
            d = uifigure('Name', 'Search the documentation', 'Visible', 'off');
            if isprop(d, 'Theme')                                % [MATLAB] themes: R2025a+
                d.Theme = obj.theme;
            end
            d.Position = [obj.fig.Position(1:2) + max(0, (obj.fig.Position(3:4) - [760, 480]) / 2), 760, 480];
            g = uigridlayout(d, [4, 2]);
            g.RowHeight = {26, '1x', 72, 28};
            g.ColumnWidth = {'1x', 100};
            query = uieditfield(g, 'text');
            if isprop(query, 'Placeholder')                      % [MATLAB] Placeholder: R2021a+
                query.Placeholder = 'words to find, e.g. check the geometry';
            end
            uibutton(g, 'Text', 'Search', 'ButtonPushedFcn', @(~, ~) obj.run_search(query.Value));
            list = uilistbox(g, 'Items', {}, 'ItemsData', {});
            list.Layout.Column = [1, 2];
            preview = note_area(g);
            preview.Layout.Column = [1, 2];
            hint = uilabel(g, 'Text', 'Every word must appear in the same section. Open shows it in the browser.', ...
                           'FontAngle', 'italic');
            hint.Layout.Column = 1;
            uibutton(g, 'Text', 'Open', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) obj.open_found());
            query.ValueChangedFcn = @(~, ~) obj.run_search(query.Value);
            if isprop(query, 'ValueChangingFcn')                 % [MATLAB] as you type
                query.ValueChangingFcn = @(~, event) obj.run_search(event.Value);
            end
            list.ValueChangedFcn = @(~, ~) obj.show_found();
            if isprop(list, 'DoubleClickedFcn')                  % [MATLAB] uilistbox DoubleClickedFcn: R2021a+
                list.DoubleClickedFcn = @(~, ~) obj.open_found();
            end
            obj.search_window = d;
            obj.search_parts = struct('query', query, 'list', list, 'preview', preview);
            d.Visible = 'on';
            try
                focus(query);                                    % [MATLAB] focus: R2022a+
            catch
            end
        end

        function run_search(obj, query)
            obj.search_found = search_docs(obj.search_index, query, 30);
            p = obj.search_parts;
            p.list.Items = {obj.search_found.title};
            p.list.ItemsData = num2cell(1:numel(obj.search_found));
            if isempty(obj.search_found)
                p.preview.Value = pick(isempty(strtrim(query)), '', ...
                    'Nothing found. Every word must appear in the same section: try fewer words.');
            else
                p.list.Value = 1;
                obj.show_found();
            end
        end

        function show_found(obj)
            k = obj.search_parts.list.Value;
            if ~isempty(k) && ~isempty(obj.search_found)
                obj.search_parts.preview.Value = obj.search_found(k).snippet;
            end
        end

        function open_found(obj)
            if isempty(obj.search_found)
                return
            end
            e = obj.search_found(obj.search_parts.list.Value);
            target = e.page;
            if ~isempty(e.anchor)
                target = [target, '#', e.anchor];
            end
            obj.open_help(target);
        end

        function run_this_tab(obj)
            switch obj.tabs.SelectedTab.Title
                case 'Loading calculator'
                    obj.run_on_tab(obj.calc_tab, @() obj.on_compute());
                case 'Sweep'
                    obj.run_on_tab(obj.sweep_tab, @() obj.on_sweep('preview'));
                case 'Jammer map'
                    obj.run_on_tab(obj.map_tab, @() obj.on_map());
                otherwise
                    obj.run_on_tab(obj.single_tab, @() obj.on_single_run());
            end
        end

        function run_on_tab(obj, tab, action)
            if isempty(obj.cfg)
                uialert(obj.fig, sprintf('Fix the configuration first: %s.', obj.location(error_key(obj.cfg_error))), ...
                        'Not run');
                return
            end
            if obj.refuse_busy()
                return
            end
            obj.tabs.SelectedTab = tab;
            drawnow;
            action();
        end
    end

    % ══════════════════════════════════════════════════════════════
    % THE WINDOW
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function build_window(obj)
            window_size = NotMyJamApp.FIG_SIZE;
            if ~obj.test_mode                                % its normal size fits the screen
                screen = get(groot, 'ScreenSize');
                window_size = min(window_size, screen(3:4) - [80, 100]);
            end
            obj.fig = uifigure('Name', 'not_my_jam', 'Position', [40, 50, window_size], ...
                               'Visible', 'off', 'CloseRequestFcn', @(~, ~) obj.on_close(), ...
                               'DeleteFcn', @(~, ~) obj.close_others());
            if themes_supported()                            % [MATLAB] themes: R2025a+
                obj.fig.Theme = obj.theme;
            end
            if isprop(obj.fig, 'Icon')                       % [MATLAB] uifigure Icon: R2020b+
                icon = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'gui', 'not_my_jam_icon.png');
                if isfile(icon)
                    obj.fig.Icon = icon;
                end
            end
            top = uigridlayout(obj.fig, [3, 1]);
            top.RowHeight = {34, '1x', 52};
            top.Padding = [6, 6, 6, 4];
            top.RowSpacing = 4;

            bar = uigridlayout(top, [1, 6]);
            bar.ColumnWidth = {'1x', 0, 110, 80, 90, 10};    % column 2: the run's bar, RUN_BAR_WIDTH while it runs
            bar.Padding = [0, 0, 0, 0];
            obj.title_label = uilabel(bar, 'Text', 'Configuration:', 'FontWeight', 'bold', 'FontSize', 14);
            obj.build_run_bar(bar);
            uibutton(bar, 'Text', 'Load config...', 'Tooltip', 'Open a configuration (Ctrl+O)', ...
                'ButtonPushedFcn', @(~, ~) obj.on_load());
            uibutton(bar, 'Text', 'Save', 'Tooltip', 'Save the configuration (Ctrl+S)', ...
                'ButtonPushedFcn', @(~, ~) obj.on_save(false));
            uibutton(bar, 'Text', 'Save as...', 'Tooltip', 'Save the configuration under another name', ...
                'ButtonPushedFcn', @(~, ~) obj.on_save(true));

            obj.tabs = uitabgroup(top);
            obj.setup_tab = uitab(obj.tabs, 'Title', 'Setup');
            obj.calc_tab = uitab(obj.tabs, 'Title', 'Loading calculator');
            obj.single_tab = uitab(obj.tabs, 'Title', 'Single run');
            obj.sweep_tab = uitab(obj.tabs, 'Title', 'Sweep');
            obj.map_tab = uitab(obj.tabs, 'Title', 'Jammer map');

            obj.status_label = note_area(top);

            % The dropdowns the setup's live check reads exist before it is built.
            obj.build_single_tab();
            obj.build_calc_tab();
            obj.build_sweep_tab();
            obj.build_map_tab();
            obj.build_setup_tab();
            obj.build_menus();
            obj.fig.WindowButtonMotionFcn = @(~, ~) obj.on_mouse_move();
            obj.fig.WindowKeyPressFcn = @(~, event) obj.on_key(event);
        end

        function build_run_bar(obj, parent)
        % The run in progress: what it is, a bar, Cancel. Hidden between runs.
        % [MATLAB] no progress-bar component: two columns of a grid, one filled.
            box = uigridlayout(parent, [1, 3]);
            box.ColumnWidth = {'1x', 130, 76};
            box.Padding = [0, 0, 0, 0];
            b.box = box;
            b.label = uilabel(box, 'Text', '', 'HorizontalAlignment', 'right', 'Visible', 'off');
            b.track = uipanel(box, 'Visible', 'off');
            b.grid = uigridlayout(b.track, [1, 2]);
            b.grid.Padding = [0, 0, 0, 0];
            b.grid.ColumnSpacing = 0;
            b.fill = uipanel(b.grid, 'BorderType', 'none', 'BackgroundColor', NotMyJamApp.RUN_BAR_COLOUR);
            b.cancel = uibutton(box, 'Text', 'Cancel', 'Visible', 'off', 'Tooltip', ...
                'Stop the run; a sweep or a map keeps what is finished', 'ButtonPushedFcn', @(~, ~) obj.on_cancel_run());
            obj.run_bar = b;
        end

        function build_menus(obj)
            file = uimenu(obj.fig, 'Text', 'File');
            uimenu(file, 'Text', 'Open...    Ctrl+O', 'MenuSelectedFcn', @(~, ~) obj.on_load());
            obj.menu_examples = uimenu(file, 'Text', 'Open example');
            obj.menu_recent = uimenu(file, 'Text', 'Open recent');
            uimenu(file, 'Text', 'Save    Ctrl+S', 'Separator', 'on', 'MenuSelectedFcn', @(~, ~) obj.on_save(false));
            uimenu(file, 'Text', 'Save as...', 'MenuSelectedFcn', @(~, ~) obj.on_save(true));
            uimenu(file, 'Text', 'Close', 'Separator', 'on', 'MenuSelectedFcn', @(~, ~) obj.on_close());

            view = uimenu(obj.fig, 'Text', 'View');
            if themes_supported()
                obj.menu_dark = uimenu(view, 'Text', 'Dark theme', 'Checked', on_off(strcmp(obj.theme, 'dark')), ...
                    'MenuSelectedFcn', @(~, ~) obj.set_theme(pick(strcmp(obj.theme, 'dark'), 'light', 'dark')));
            end
            uimenu(view, 'Text', 'Open all sections', 'Separator', on_off(themes_supported()), ...
                'MenuSelectedFcn', @(~, ~) obj.set_all_sections(true));
            uimenu(view, 'Text', 'Close all sections', 'MenuSelectedFcn', @(~, ~) obj.set_all_sections(false));

            run = uimenu(obj.fig, 'Text', 'Run');
            items = {'Run this tab    Ctrl+R', @() obj.run_this_tab(); ...
                     'Single run', @() obj.run_on_tab(obj.single_tab, @() obj.on_single_run()); ...
                     'Sweep: preview', @() obj.run_on_tab(obj.sweep_tab, @() obj.on_sweep('preview')); ...
                     'Sweep: simulate', @() obj.run_on_tab(obj.sweep_tab, @() obj.on_sweep('simulate')); ...
                     'Jammer map', @() obj.run_on_tab(obj.map_tab, @() obj.on_map()); ...
                     'Loading calculator: compute', @() obj.run_on_tab(obj.calc_tab, @() obj.on_compute()); ...
                     'Check the geometry', @() obj.run_on_tab(obj.setup_tab, @() obj.on_check_geometry(true))};
            for k = 1:size(items, 1)
                action = items{k, 2};
                obj.run_buttons(end + 1) = uimenu(run, 'Text', items{k, 1}, 'Separator', on_off(k == 2), ...
                    'MenuSelectedFcn', @(~, ~) action());
            end

            help = uimenu(obj.fig, 'Text', 'Help');
            pages = {'Overview', 'index.html'; 'Gap MVDR', 'gap_mvdr.html'; 'Max SINR', 'max_sinr.html'; ...
                     'The simulator', 'simulator.html'; 'User guide', 'user_guide.html'; ...
                     'Preparing your arrays', 'inputs.html'; 'Reading the figures', 'figures.html'; ...
                     'Validation', 'validation.html'; 'Glossary', 'glossary.html'};
            uimenu(help, 'Text', 'This tab    F1', 'MenuSelectedFcn', @(~, ~) obj.open_help(obj.tab_help()));
            uimenu(help, 'Text', 'Search the documentation...    Ctrl+F', 'MenuSelectedFcn', @(~, ~) obj.on_search());
            for k = 1:size(pages, 1)
                page = pages{k, 2};
                uimenu(help, 'Text', pages{k, 1}, 'Separator', on_off(k == 1), ...
                    'MenuSelectedFcn', @(~, ~) obj.open_help(page));
            end
            uimenu(help, 'Text', 'Keyboard shortcuts', 'Separator', 'on', 'MenuSelectedFcn', @(~, ~) uialert(obj.fig, ...
                sprintf(['Ctrl+O  open a configuration\nCtrl+S  save it\nCtrl+R  run this tab (Setup and ' ...
                'Single run: the single run; Loading calculator: compute; Sweep: the preview; Jammer map: the map)' ...
                '\nCtrl+F  search ' ...
                'the documentation\nF1  this tab''s help\n\nA field''s new value counts once you press Enter or ' ...
                'leave the field.']), ...
                'Keyboard shortcuts', 'Icon', 'info'));
            uimenu(help, 'Text', 'About not_my_jam', 'MenuSelectedFcn', @(~, ~) uialert(obj.fig, ...
                sprintf(['not_my_jam: the Milestone 8 anti-jam bench (gap MVDR and max SINR).\nMATLAB %s.\n' ...
                'Package folder: %s'], version, pick(isempty(obj.home), '(not found)', obj.home)), ...
                'About not_my_jam', 'Icon', 'info'));
        end

        function build_setup_tab(obj)
        % The sections, grouped: the array and its errors, the scene, the
        % methods, the run; a key of the groups' colours on top.
            outer = uigridlayout(obj.setup_tab, [2, 2]);
            outer.ColumnWidth = {'1x', '1x'};
            outer.RowHeight = {20, '1x'};
            outer.RowSpacing = 6;
            key = uigridlayout(outer, [1, 6]);
            key.Layout.Column = [1, 2];
            key.Padding = [2, 0, 0, 0];
            key.ColumnSpacing = 18;
            key.ColumnWidth = {'fit', 'fit', 'fit', 'fit', 'fit', '1x'};
            groups = fieldnames(NotMyJamApp.GROUPS).';
            for k = 1:numel(groups)
                label = uilabel(key, 'Text', sprintf('%s  %s', char(9632), NotMyJamApp.GROUPS.(groups{k}).label), ...
                    'FontWeight', 'bold');
                obj.key_labels(end + 1) = struct('group', groups{k}, 'label', label);
            end
            label = uilabel(key, 'Text', sprintf('%s  a field with an error', char(9632)), 'FontWeight', 'bold');
            obj.key_labels(end + 1) = struct('group', 'error', 'label', label);
            uilabel(key, 'Text', '');
            left = section_column(outer, 4);
            left.Layout.Row = 2;
            left.Layout.Column = 1;
            right = section_column(outer, 5);
            right.Layout.Row = 2;
            right.Layout.Column = 2;

            % ── arrays ──
            panel = obj.add_section(left, 'arrays', 'Arrays', '(set the sweep folder only if the sweep is not in the folder)', ...
                                    'user_guide.html#your-own-cst-exports', 'array');
            g = uigridlayout(panel, [3, 1]);
            g.RowHeight = {96, 26, 72};
            obj.array_table = uitable(g, 'ColumnName', {'name', 'folder', 'sweep folder', 'component'}, ...
                'ColumnEditable', [true, true, true, true], 'RowName', {}, 'Tag', 'scrolls', ...
                'ColumnFormat', {'char', 'char', 'char', NotMyJamApp.COMPONENTS}, ...
                'ColumnWidth', {120, 175, 175, 95}, 'CellEditCallback', @(~, e) obj.on_array_edit(e));
            if isprop(obj.array_table, 'Tooltip')
                obj.array_table.Tooltip = ['One row per array. Folders: relative to the configuration file, or ' ...
                    'absolute. Component: Copol / Cross for patch arrays, Theta / Phi for dipoles.'];
            end
            buttons = uigridlayout(g, [1, 6]);
            buttons.Padding = [0, 0, 0, 0];
            buttons.ColumnWidth = {'fit', 'fit', 'fit', 'fit', 'fit', '1x'};
            buttons.ColumnSpacing = 5;
            uibutton(buttons, 'Text', 'Add array...', 'Tooltip', ...
                'Add an array: choose the folder of its CST element exports', ...
                'ButtonPushedFcn', @(~, ~) obj.on_add_array());
            uibutton(buttons, 'Text', 'Change folder...', 'Tooltip', ...
                'Point the selected array at another folder of CST element exports', ...
                'ButtonPushedFcn', @(~, ~) obj.on_change_folder());
            uibutton(buttons, 'Text', 'Sweep folder...', 'Tooltip', ...
                ['The selected array''s CST frequency sweep, if it is in a folder of its own (optional). Empty: ' ...
                 'the array folder is the sweep when it holds several frequencies, otherwise the band is linear-phase'], ...
                'ButtonPushedFcn', @(~, ~) obj.on_browse_sweep());
            uibutton(buttons, 'Text', 'Remove', 'Tooltip', 'Remove the selected array', ...
                'ButtonPushedFcn', @(~, ~) obj.on_remove_array());
            uibutton(buttons, 'Text', 'Check files', 'Tooltip', ...
                ['Read every array''s files again and compare the sweep''s carrier pattern with the folder''s: ' ...
                 'a few seconds each'], 'ButtonPushedFcn', @(~, ~) obj.on_check_files());
            row = uigridlayout(buttons, [1, 3]);
            row.Padding = [0, 0, 0, 0];
            row.ColumnWidth = {'1x', 'fit', 95};
            row.ColumnSpacing = 4;
            uilabel(row, 'Text', '');
            uilabel(row, 'Text', 'carrier (Hz)', 'HorizontalAlignment', 'right');
            obj.bind(uieditfield(row, 'numeric', 'ValueDisplayFormat', '%.10g'), {'carrier_hz'}, 'number');
            obj.files_note = note_area(g);

            % ── hardware ──
            panel = obj.add_section(left, 'hardware', 'Simulated hardware', '(calibration errors: the truth)', ...
                                    'simulator.html#the-array-and-the-hardware', 'array');
            g = uigridlayout(panel, [3, 4]);
            g.ColumnWidth = {'1x', 120, '1x', 120};
            g.RowHeight = {24, 24, 24};
            uilabel(g, 'Text', 'phase RMS (deg)');
            obj.bind(uieditfield(g, 'numeric'), {'hardware', 'phase_rms_deg'}, 'number');
            uilabel(g, 'Text', 'gain RMS (dB)');
            obj.bind(uieditfield(g, 'numeric'), {'hardware', 'gain_rms_db'}, 'number');
            uilabel(g, 'Text', 'pattern noise (dB)');
            obj.bind(uieditfield(g, 'text'), {'hardware', 'pattern_noise_db'}, 'number_null');
            uilabel(g, 'Text', 'its correlation length (deg)');
            obj.bind(uieditfield(g, 'numeric'), {'hardware', 'pattern_correlation_deg'}, 'number');
            uilabel(g, 'Text', 'build seeds');
            field = uieditfield(g, 'text');
            field.Layout.Column = [2, 4];
            obj.bind(field, {'hardware', 'build_seeds'}, 'list');

            % ── geometry ──
            panel = obj.add_section(left, 'directions', 'Directions', '(theta from z, phi from x; degrees)', ...
                                    'simulator.html#the-array-and-the-hardware', 'scene');
            g = uigridlayout(panel, [3, 5]);
            g.RowHeight = {24, 24, 78};                                  % the note: 5 lines
            g.ColumnWidth = {70, '1x', '1x', '1x', 90};
            uilabel(g, 'Text', 'signal');
            obj.bind(labelled_field(g, 'theta'), {'geometry', 'signal', 'theta_deg'}, 'number');
            obj.bind(labelled_field(g, 'phi'), {'geometry', 'signal', 'phi_deg'}, 'number');
            uilabel(g, 'Text', '');
            check = uibutton(g, 'Text', 'Check', 'ButtonPushedFcn', @(~, ~) obj.on_check_geometry());
            check.UserData = ['Load the array and check the directions: the angle between them, the guard ' ...
                'sector, the beamwidths, how well the array sees the signal'];
            check.Tooltip = check.UserData;
            obj.run_buttons(end + 1) = check;
            uilabel(g, 'Text', 'jammer');
            obj.bind(labelled_field(g, 'theta'), {'geometry', 'jammer', 'theta_deg'}, 'number');
            obj.bind(labelled_field(g, 'phi'), {'geometry', 'jammer', 'phi_deg'}, 'number');
            uilabel(g, 'Text', '');
            uilabel(g, 'Text', '');
            obj.geometry_label = note_area(g);
            obj.geometry_label.Layout.Column = [1, 5];

            % ── power ──
            panel = obj.add_section(left, 'power', 'Power', '(the single run''s levels; what they refer to holds for every run)', ...
                                    'user_guide.html#which-choice-answers-which-question', 'scene');
            g = uigridlayout(panel, [3, 4]);
            g.ColumnWidth = {'1x', 90, '1x', 90};
            g.RowHeight = {24, 24, 150};
            uilabel(g, 'Text', 'SNR and JNR refer to');
            widget = uidropdown(g, 'Items', NotMyJamApp.REFERENCES(:, 2).', 'ItemsData', NotMyJamApp.REFERENCES(:, 1).');
            widget.Layout.Column = [2, 4];
            obj.bind(widget, {'power', 'reference'}, 'choice');
            obj.referred_label(g, 'SNR %s (dB)');
            obj.bind(uieditfield(g, 'numeric'), {'power', 'snr_port_db'}, 'number');
            obj.referred_label(g, 'JNR %s (dB)');
            obj.bind(uieditfield(g, 'numeric'), {'power', 'jnr_port_db'}, 'number');
            obj.power_note = note_area(g);
            obj.power_note.Layout.Column = [1, 4];

            % ── jammer ──
            panel = obj.add_section(right, 'jammer', 'Jammer', ...            % on top: its spectrogram in view with its fields
                '(frequencies in MHz from the carrier; times in us; empty = none)', ...
                'simulator.html#the-jammer-spectrum-and-gate', 'scene');
            g = uigridlayout(panel, [7, 4]);
            g.ColumnWidth = {'1x', 120, '1x', 120};
            g.RowHeight = [repmat({24}, 1, 6), {150}];                  % the last: the jammer's spectrogram
            uilabel(g, 'Text', 'preset');
            presets = jammer_presets();
            obj.jammer_preset = uidropdown(g, 'Items', [{'(choose to fill the fields below)'}, presets(:, 1).'], ...
                'Tooltip', ['Fills the jammer fields with a setting the studies measured. The power stays as set ' ...
                '(Power section).'], 'ValueChangedFcn', @(source, ~) obj.on_preset(source.Value));
            obj.jammer_preset.Layout.Column = [2, 4];
            uilabel(g, 'Text', 'spectrum');
            obj.bind(uidropdown(g, 'Items', {'cw', 'partial_band', 'barrage', 'chirp'}), {'jammer', 'spectrum'}, 'choice');
            uilabel(g, 'Text', 'CW offset (MHz)');
            obj.bind(uieditfield(g, 'text'), {'jammer', 'cw_offset_mhz'}, 'number_null');
            uilabel(g, 'Text', 'band [low, high] (MHz)');
            obj.bind(uieditfield(g, 'text'), {'jammer', 'band_mhz'}, 'list');
            uilabel(g, 'Text', 'chirp width (MHz)');
            obj.bind(uieditfield(g, 'text'), {'jammer', 'chirp_width_mhz'}, 'number_null');
            uilabel(g, 'Text', 'chirp sweep time (us)');
            obj.bind(uieditfield(g, 'text'), {'jammer', 'chirp_period_us'}, 'number_null');
            uilabel(g, 'Text', 'pulse period (us)');
            obj.bind(uieditfield(g, 'text'), {'jammer', 'period_us'}, 'number_null');
            uilabel(g, 'Text', 'duty (0..1]');
            obj.bind(uieditfield(g, 'text'), {'jammer', 'duty'}, 'number_null');
            uilabel(g, 'Text', 'first pulse (us, or random)');
            obj.bind(uieditfield(g, 'text'), {'jammer', 'phase_us'}, 'phase');
            uilabel(g, 'Text', 'switch on (us)');
            obj.bind(uieditfield(g, 'numeric'), {'jammer', 'on_us'}, 'number');
            uilabel(g, 'Text', 'switch off (us)');
            obj.bind(uieditfield(g, 'text'), {'jammer', 'off_us'}, 'number_null');
            obj.preview_ax = obj.help_axes(g, 'figure_spectrogram.html');
            obj.preview_ax.Parent.Layout.Row = 7;
            obj.preview_ax.Parent.Layout.Column = [1, 4];

            % ── link ──
            panel = obj.add_section(right, 'link', 'Link', '(an OFDM protocol; times in microseconds)', ...
                                    'simulator.html#the-link-idle-gaps-and-packets-on-one-clock', 'scene');
            g = uigridlayout(panel, [10, 4]);
            g.ColumnWidth = {'1x', 120, '1x', 120};
            g.RowHeight = [repmat({24}, 1, 9), {64}];                   % the note: 4 lines
            uilabel(g, 'Text', 'preset');
            presets = link_presets();
            obj.link_preset = uidropdown(g, 'Items', [{'(choose to fill the protocol''s fields)'}, {presets.name}], ...
                'Tooltip', ['Fills the protocol''s numbers and rate table. The QAM order, the packet length and the ' ...
                'gaps stay as set. Only Wi-Fi 20 MHz is validated. A channel wider than an array''s CST sweep needs ' ...
                'a wider sweep, or no sweep folder (the linear-phase band).'], ...
                'ValueChangedFcn', @(source, ~) obj.on_link_preset(source.Value));
            obj.link_preset.Layout.Column = [2, 4];
            uilabel(g, 'Text', 'name');
            field = uieditfield(g, 'text');
            field.Layout.Column = [2, 4];
            obj.bind(field, {'link', 'name'}, 'text');
            uilabel(g, 'Text', 'sample rate (MHz)');
            obj.bind(uieditfield(g, 'numeric'), {'link', 'sample_rate_mhz'}, 'number');
            uilabel(g, 'Text', 'FFT size');
            obj.bind(uieditfield(g, 'numeric'), {'link', 'fft_size'}, 'number');
            uilabel(g, 'Text', 'cyclic prefix (samples)');
            obj.bind(uieditfield(g, 'numeric'), {'link', 'cp_samples'}, 'number');
            uilabel(g, 'Text', 'used subcarriers [first, last]');
            obj.bind(uieditfield(g, 'text'), {'link', 'subcarriers'}, 'list');
            uilabel(g, 'Text', 'pilot subcarriers');
            field = uieditfield(g, 'text');
            field.Layout.Column = [2, 4];
            obj.bind(field, {'link', 'pilots'}, 'list');
            uilabel(g, 'Text', 'QAM order [validated 64]');
            obj.bind(uieditfield(g, 'numeric'), {'link', 'modulation_order'}, 'number');
            uilabel(g, 'Text', 'data symbols [validated 20]');
            obj.bind(uieditfield(g, 'numeric'), {'link', 'data_symbols'}, 'number');
            uilabel(g, 'Text', 'gap before a packet (us)');
            obj.bind(uieditfield(g, 'numeric'), {'link', 'gap_us'}, 'number');
            uilabel(g, 'Text', 'minimum idle (us)');
            obj.bind(uieditfield(g, 'numeric'), {'link', 'min_idle_us'}, 'number');
            uilabel(g, 'Text', 'rate table: MER (dB)');
            field = uieditfield(g, 'text');
            field.Layout.Column = [2, 4];
            obj.bind(field, {'link', 'rate_table', 'mer_db'}, 'list');
            uilabel(g, 'Text', 'rate table: rates (Mb/s)');
            field = uieditfield(g, 'text');
            field.Layout.Column = [2, 4];
            obj.bind(field, {'link', 'rate_table', 'rate_mbps'}, 'list');
            obj.link_note = note_area(g);
            obj.link_note.Layout.Column = [1, 4];

            % ── methods ──
            panel = obj.add_section(right, 'methods', 'Methods', '(max SINR''s loading: see the Loading calculator tab)', ...
                                    'max_sinr.html#the-loading-rule', 'methods');
            g = uigridlayout(panel, [3, 4]);
            g.ColumnWidth = {'1x', 120, '1x', 120};
            g.RowHeight = {24, 24, 24};
            obj.bind(uicheckbox(g, 'Text', 'gap MVDR'), {'methods', 'gap_mvdr'}, 'logical');
            obj.bind(uicheckbox(g, 'Text', 'max SINR'), {'methods', 'max_sinr'}, 'logical');
            uilabel(g, 'Text', '');
            uilabel(g, 'Text', '');
            uilabel(g, 'Text', 'loading from');
            obj.bind(uidropdown(g, 'Items', {'rule', 'value'}), {'methods', 'max_sinr_loading', 'source'}, 'choice');
            uilabel(g, 'Text', 'value (noise floors)');
            obj.bind(uieditfield(g, 'text'), {'methods', 'max_sinr_loading', 'value'}, 'number_null');
            obj.referred_label(g, 'SNR top %s (dB)');
            obj.bind(uieditfield(g, 'numeric'), {'methods', 'max_sinr_loading', 'snr_top_db'}, 'number');

            % ── advanced ──
            panel = obj.add_section(right, 'advanced', 'Advanced settings', ...
                '(any value other than the validated one flags every result)', 'gap_mvdr.html#settings', 'methods');
            g = uigridlayout(panel, [5, 3]);
            g.ColumnWidth = {'1x', 120, 110};
            g.RowHeight = repmat({24}, 1, 5);
            rows = {'forgetting_lambda', sprintf('forgetting factor %s (memory 1/(1 %s %s) packets)', char(955), char(8722), char(955)); ...
                    'block_us', 'gap MVDR''s detector block (us)'; ...
                    'quiet_threshold_db', 'a block is quiet within this of the quietest (dB)'; ...
                    'gap_mvdr_loading', 'gap MVDR''s loading (noise floors)'; ...
                    'f1_threshold_db', 'per-packet check threshold T1 (dB)'};
            for r = 1:size(rows, 1)
                uilabel(g, 'Text', rows{r, 2});
                obj.bind(uieditfield(g, 'numeric'), {'advanced', rows{r, 1}}, 'number');
                uilabel(g, 'Text', sprintf('validated: %g', NotMyJamApp.VALIDATED.(rows{r, 1})), 'FontAngle', 'italic');
            end
            % ── run ──
            panel = obj.add_section(right, 'run', 'Run length and seeds', '', ...
                                    'simulator.html#a-run-a-single-run-and-a-sweep', 'run');
            g = uigridlayout(panel, [4, 4]);
            g.ColumnWidth = {'1x', 120, '1x', 120};
            g.RowHeight = {24, 24, 24, 40};
            uilabel(g, 'Text', 'seeds (one run each)');
            field = uieditfield(g, 'text');
            obj.bind(field, {'run', 'seeds'}, 'list');
            uilabel(g, 'Text', 'settle packets (not scored)');
            obj.bind(uieditfield(g, 'numeric'), {'run', 'settle_packets'}, 'number');
            uilabel(g, 'Text', 'scored packets, at least');
            obj.bind(uieditfield(g, 'numeric'), {'run', 'scored_packets_min'}, 'number');
            uilabel(g, 'Text', 'jammer periods, at least');
            obj.bind(uieditfield(g, 'numeric'), {'run', 'jammer_periods_min'}, 'number');
            uilabel(g, 'Text', 'packets per run, at most');
            obj.bind(uieditfield(g, 'numeric'), {'run', 'packets_max'}, 'number');
            uilabel(g, 'Text', '');
            uilabel(g, 'Text', '');
            obj.run_label = note_area(g);
            obj.run_label.Layout.Column = [1, 4];

            obj.fit_sections();
            for k = 1:numel(obj.sections)
                obj.set_section(obj.sections(k).key, ismember(obj.sections(k).key, obj.prefs.open_sections));
            end
        end

        function fit_sections(obj)
        % Each section's open height: what its contents need. Every row of a
        % section is a fixed height, so nothing in it can be squeezed out.
            for k = 1:numel(obj.sections)
                grid = obj.sections(k).panel.Children(1);
                rows = grid.RowHeight;
                if ~all(cellfun(@isnumeric, rows))
                    error('NotMyJamApp:Layout', 'Section %s: every row must have a fixed height.', ...
                          obj.sections(k).title);
                end
                obj.sections(k).height = sum([rows{:}]) + grid.RowSpacing * (numel(rows) - 1) + ...
                    grid.Padding(2) + grid.Padding(4) + NotMyJamApp.PANEL_BORDER;
            end
        end

        function build_calc_tab(obj)
        % Left: the inputs and the result. Right, above: the loading window
        % and the estimated loss; below: the Monte-Carlo check, its plot
        % beside its verdict and table.
            g = uigridlayout(obj.calc_tab, [2, 2]);
            g.ColumnWidth = {440, '1x'};
            g.RowHeight = {'1x', '1x'};
            controls = uigridlayout(g, [12, 2]);
            controls.Layout.Row = [1, 2];
            controls.ColumnWidth = {'1x', 110};
            controls.RowHeight = {24, 24, 24, 24, 24, 24, 24, 24, 24, 28, 62, '1x'};
            controls.RowSpacing = 5;
            controls.Scrollable = 'on';
            row = uigridlayout(controls, [1, 2]);
            row.Layout.Column = [1, 2];
            row.Padding = [0, 0, 0, 0];
            row.ColumnWidth = {'fit', '1x'};
            uilabel(row, 'Text', 'array');
            obj.calc_array = uidropdown(row, 'Items', {'(no array)'}, 'Tooltip', 'The array the rule is computed for');
            obj.calc_signal = note_area(controls);
            obj.calc_signal.Value = 'Signal direction: from Setup.';
            if isprop(obj.calc_signal, 'Tooltip')
                obj.calc_signal.Tooltip = 'The signal direction is Setup''s; N the elements; s the element spread toward it.';
            end
            obj.calc_signal.Layout.Column = [1, 2];
            uilabel(controls, 'Text', 'ASSUMED errors (not the truth)', 'FontWeight', 'bold');
            uibutton(controls, 'Text', 'Copy from Setup', 'Tooltip', ...
                'Assume the errors the simulated hardware has (Setup > Simulated hardware)', ...
                'ButtonPushedFcn', @(~, ~) obj.on_copy_errors());
            uilabel(controls, 'Text', 'phase RMS (deg)');
            obj.bind(uieditfield(controls, 'numeric'), {'methods', 'max_sinr_loading', 'assumed', 'phase_rms_deg'}, 'number');
            uilabel(controls, 'Text', 'gain RMS (dB)');
            obj.bind(uieditfield(controls, 'numeric'), {'methods', 'max_sinr_loading', 'assumed', 'gain_rms_db'}, 'number');
            uilabel(controls, 'Text', 'pattern noise (dB; empty: none)');
            obj.bind(uieditfield(controls, 'text'), {'methods', 'max_sinr_loading', 'assumed', 'pattern_noise_db'}, ...
                     'number_null');
            uilabel(controls, 'Text', 'its correlation length (deg; Monte Carlo only)');
            obj.bind(uieditfield(controls, 'numeric'), ...
                     {'methods', 'max_sinr_loading', 'assumed', 'pattern_correlation_deg'}, 'number');
            obj.referred_label(controls, 'SNR top %s: the highest expected (dB)');
            obj.bind(uieditfield(controls, 'numeric'), {'methods', 'max_sinr_loading', 'snr_top_db'}, 'number');
            obj.referred_label(controls, 'actual SNR %s, for the window (dB)');
            obj.calc_snr = uieditfield(controls, 'numeric', 'Value', 20, 'Tooltip', ...
                'The SNR at which the window and the loss are drawn, as Setup > Power refers it (not saved in the configuration)');
            buttons = uigridlayout(controls, [1, 3]);
            buttons.Layout.Column = [1, 2];
            buttons.Padding = [0, 0, 0, 0];
            buttons.ColumnWidth = {'1x', '1.4x', '1x'};
            obj.run_buttons(end + 1) = run_button(buttons, 'Compute', ...
                'The loading rule at the signal direction, its window and its estimated loss (Ctrl+R)', ...
                @() obj.on_compute());
            obj.run_buttons(end + 1) = run_button(buttons, 'Monte-Carlo check', ...
                '20 simulated builds with the assumed errors against the formula: about a minute', @() obj.on_mc());
            obj.run_buttons(end + 1) = run_button(buttons, 'Use this L', ...
                ['Set max SINR''s loading to this L, to 4 significant figures (Setup > Methods: loading from ' ...
                 'value)'], @() obj.on_use_loading());
            obj.calc_out = note_area(controls);
            obj.calc_out.FontWeight = 'bold';
            obj.calc_out.Layout.Column = [1, 2];
            above = uigridlayout(g, [1, 2]);
            above.Layout.Row = 1;
            above.Layout.Column = 2;
            above.Padding = [0, 0, 0, 0];
            obj.calc_window_ax = obj.help_axes(above, 'figure_window.html');
            title(obj.calc_window_ax, 'Loading: above cancellation, below the jammer');
            obj.calc_loss_ax = obj.help_axes(above, 'figure_loss.html');
            below = uigridlayout(g, [1, 2]);
            below.Layout.Row = 2;
            below.Layout.Column = 2;
            below.Padding = [0, 0, 0, 0];
            obj.calc_mc_ax = obj.help_axes(below, 'figure_monte_carlo.html');
            check = uigridlayout(below, [2, 1]);
            check.RowHeight = {'1x', 136};
            check.Padding = [0, 0, 0, 0];
            obj.calc_mc_label = note_area(check);
            obj.calc_mc_table = uitable(check, 'ColumnName', {'', sprintf('%s%s (dB)', char(949), char(178)), ...
                'L (noise floors)'}, 'RowName', {}, 'ColumnWidth', {180, 'auto', 'auto'});
            if isprop(obj.calc_mc_table, 'Tooltip')
                obj.calc_mc_table.Tooltip = ['The formula''s mismatch and loading against the average of the ' ...
                    'simulated builds and the spread of single builds. L grows as the square root of the mismatch.'];
            end
        end

        function build_single_tab(obj)
            g = uigridlayout(obj.single_tab, [4, 2]);
            g.RowHeight = {28, 18, 80, '1x'};
            g.ColumnWidth = {'1.2x', '1x'};
            g.Padding = [10, 4, 10, 6];                            % the height goes to the plots and the table
            g.RowSpacing = 6;
            obj.single_tab_grid = g;
            bar = uigridlayout(g, [1, 9]);
            bar.Layout.Column = [1, 2];
            bar.Padding = [0, 0, 0, 0];
            bar.ColumnWidth = {'fit', 166, 70, '1x', 'fit', 80, 215, 100, 100};
            uilabel(bar, 'Text', 'array');
            obj.single_array = uidropdown(bar, 'Items', {'(no array)'}, 'Tooltip', 'The array of the single run', ...
                'ValueChangedFcn', @(~, ~) obj.revalidate());
            obj.run_buttons(end + 1) = run_button(bar, 'Run', ...
                'Run every seed with the Setup tab''s settings (Ctrl+R)', @() obj.on_single_run());
            obj.run_buttons(end).FontWeight = 'bold';
            obj.single_estimate = uilabel(bar, 'Text', '');
            uilabel(bar, 'Text', 'show');
            obj.single_metric = uidropdown(bar, 'Items', {'MER', 'SINR'}, 'Tooltip', ...
                'MER: what a receiver measures on the demodulated packet. SINR: the beamformer''s output', ...
                'ValueChangedFcn', @(~, ~) obj.draw_single());
            obj.single_seed = uidropdown(bar, 'Items', {'(no run)'}, 'Tooltip', ...
                ['The run the plots show: its seed (data, noise, the jammer''s timing) and its hardware build ' ...
                 '(the simulated calibration errors; Setup > Simulated hardware). Run k goes with build k.'], ...
                'ValueChangedFcn', @(~, ~) obj.draw_single());
            uibutton(bar, 'Text', 'Export CSV...', 'Tooltip', ...
                'Every packet of every run, one row each, with the amplitude and phase of every element', ...
                'ButtonPushedFcn', @(~, ~) obj.on_export_single('csv'));
            uibutton(bar, 'Text', 'Export HTML...', 'Tooltip', ...
                'A report: the settings, the summary and every plot, in one file', ...
                'ButtonPushedFcn', @(~, ~) obj.on_export_single('html'));

            obj.ran_lines.single = ran_line(g);
            obj.ran_lines.single.grid.Layout.Column = [1, 2];
            obj.tiles_grid = uigridlayout(g, [1, 1]);
            obj.tiles_grid.Layout.Column = [1, 2];
            obj.tiles_grid.Padding = [0, 0, 0, 0];                 % filled by clear_results and fill_tiles

            % One time axis for both plots: a tiled layout keeps their left and
            % right edges equal whatever their labels need, and linkaxes keeps
            % them equal when one is zoomed. Each "?" is over its plot's corner.
            side = uigridlayout(g, [2, 1]);
            side.Layout.Row = 4;
            side.Layout.Column = 1;
            side.RowHeight = {26, '1x'};
            side.Padding = [0, 0, 0, 0];
            side.RowSpacing = 4;
            choice = uigridlayout(side, [1, 5]);
            choice.Padding = [0, 0, 0, 0];
            choice.ColumnSpacing = 5;
            choice.ColumnWidth = {'fit', 250, 'fit', 135, '1x'};
            uilabel(choice, 'Text', 'plot');
            obj.left_plot = uidropdown(choice, 'Items', NotMyJamApp.LEFT_PLOTS, 'Tooltip', ...
                ['The upper plot: each packet''s MER or SINR, or the power over time and frequency of the jammer ' ...
                 'alone, of all that element 1 receives, or of the array''s output with the player''s method. The ' ...
                 'spectrograms show the run''s own samples'], 'ValueChangedFcn', @(~, ~) obj.draw_left());
            uilabel(choice, 'Text', 'over');
            obj.left_span = uidropdown(choice, 'Items', NotMyJamApp.LEFT_SPANS, 'Value', NotMyJamApp.LEFT_SPANS{2}, ...
                'Enable', 'off', 'Tooltip', ...
                ['A spectrogram''s time: the packet shown (it follows the player; a fast chirp''s sweeps are only ' ...
                 'seen here), or the whole run'], 'ValueChangedFcn', @(~, ~) obj.draw_left());
            left = uigridlayout(side, [4, 2]);
            left.Layout.Row = 2;
            left.RowHeight = {22, '2x', 22, '1x'};
            left.ColumnWidth = {22, '1x'};
            left.Padding = [0, 0, 0, 0];
            left.RowSpacing = 0;
            left.ColumnSpacing = 0;
            holder = uipanel(left, 'BorderType', 'none');
            holder.Layout.Row = [1, 4];
            holder.Layout.Column = [1, 2];
            plots = tiledlayout(holder, 3, 1, 'Padding', 'compact', 'TileSpacing', 'compact');
            obj.single_packets_ax = nexttile(plots, [2, 1]);       % [MATLAB] axes, not uiaxes: nexttile's
            obj.single_strip_ax = nexttile(plots);
            linkaxes([obj.single_packets_ax, obj.single_strip_ax], 'x');
            button = obj.help_button(left, 'figure_packets.html');
            button.ButtonPushedFcn = @(source, ~) obj.open_help(source.UserData);     % the page follows the plot
            obj.left_help = button;
            button.Layout.Row = 1;
            button.Layout.Column = 1;
            button = obj.help_button(left, 'figure_jammer.html');
            button.Layout.Row = 3;
            button.Layout.Column = 1;
            % The player, over the views it moves. The pattern, the weights and
            % the summary table share the right half: on a 720-pixel screen they
            % would not fit together with the plots on the left.
            side = uigridlayout(g, [2, 1]);
            side.Layout.Row = 4;
            side.Layout.Column = 2;
            side.RowHeight = {26, '1x'};
            side.Padding = [0, 0, 0, 0];
            side.RowSpacing = 4;
            player = uigridlayout(side, [1, 7]);
            player.Padding = [0, 0, 0, 0];
            player.ColumnSpacing = 5;
            player.ColumnWidth = {105, 26, 54, 26, '1x', 62, 74};
            obj.single_method = uidropdown(player, 'Items', {'(no run)'}, 'Tooltip', ...
                'Whose beam pattern and weights are shown', 'ValueChangedFcn', @(~, ~) obj.on_shown_weights());
            uibutton(player, 'Text', '<', 'Tooltip', 'One packet back', 'ButtonPushedFcn', @(~, ~) obj.on_step(-1));
            obj.single_play = uibutton(player, 'Text', 'Play', 'Tooltip', ...
                ['Play the run packet by packet from the packet shown, or pause; the open view and the line on the ' ...
                 'plots at the left follow. At the last packet: from the start'], ...
                'ButtonPushedFcn', @(~, ~) obj.on_play());
            uibutton(player, 'Text', '>', 'Tooltip', 'One packet forward', 'ButtonPushedFcn', @(~, ~) obj.on_step(1));
            obj.single_slider = uislider(player, 'Limits', [1, 2], 'Value', 1, 'MajorTicks', [], 'MinorTicks', [], ...
                'Tooltip', 'Drag to any packet of the run', ...
                'ValueChangingFcn', @(~, event) obj.show_packet(event.Value), ...
                'ValueChangedFcn', @(source, ~) obj.show_packet(source.Value));
            obj.single_packet = uispinner(player, 'Value', 1, 'Limits', [1, 2], 'Step', 1, 'Tooltip', ...
                'The packet shown', 'ValueChangedFcn', @(source, ~) obj.show_packet(source.Value));
            obj.single_speed = uidropdown(player, 'Items', NotMyJamApp.PLAYER_SPEEDS(:, 1).', 'Value', 'normal', ...
                'Tooltip', 'At most 3 (slow), 8 (normal) or 15 (fast) packets a second; a real packet takes 0.1 ms');
            views = uitabgroup(side, 'SelectionChangedFcn', @(~, ~) obj.on_single_view());
            obj.single_views = views;
            beam_tab = uitab(views, 'Title', 'Beam pattern');
            weights_tab = uitab(views, 'Title', 'Weights');
            table_tab = uitab(views, 'Title', 'Summary table');
            holder = uigridlayout(table_tab, [2, 2]);
            holder.Padding = [4, 2, 4, 2];
            holder.RowSpacing = 4;
            holder.RowHeight = {22, '1x'};
            holder.ColumnWidth = {'1x', 22};
            uilabel(holder, 'Text', 'Each value is the median over the runs; hover over the table for the definitions.', ...
                'FontAngle', 'italic');
            obj.help_button(holder, 'figure_summary.html');
            obj.single_table = uitable(holder, 'ColumnName', {'median over runs'}, 'RowName', {});
            obj.single_table.Layout.Column = [1, 2];
            if isprop(obj.single_table, 'Tooltip')
                obj.single_table.Tooltip = ['The median over the runs of each figure of merit; the tiles above show ' ...
                    'the main ones. Time to null: from the jammer''s switch-on (or the step of the first packet it ' ...
                    'reaches) to the end of the first of 5 packets in a row within 1 dB of the oracle''s MER; ' ...
                    'never (k of n): it did not, in k of the n runs.'];
            end
            page = uigridlayout(weights_tab, [2, 1]);
            page.RowHeight = {24, '1x'};
            page.Padding = [4, 4, 4, 4];
            page.RowSpacing = 2;
            choice = uigridlayout(page, [1, 3]);
            choice.Padding = [0, 0, 0, 0];
            choice.ColumnWidth = {'fit', 190, '1x'};
            uilabel(choice, 'Text', 'view');
            obj.weight_view = uidropdown(choice, 'Items', NotMyJamApp.WEIGHT_VIEWS, 'Tooltip', ...
                ['Lines: every element''s amplitude and phase over the run. Dials: an arrow per element, its length ' ...
                 'the amplitude and its direction the phase. Tiles: the amplitudes as colours, and the phases as ' ...
                 'colours beside them, fainter for a weaker element'], 'ValueChangedFcn', @(~, ~) obj.draw_weights());
            for k = 1:2                                            % one over the other; draw_weights shows one
                obj.weight_holders = [obj.weight_holders, uipanel(page, 'BorderType', 'none')];
                obj.weight_holders(k).Layout.Row = 2;
                obj.weight_holders(k).Layout.Column = 1;
            end
            obj.weight_holders(2).Visible = 'off';
            holder = uigridlayout(obj.weight_holders(2), [1, 1]);
            holder.Padding = [0, 0, 0, 0];
            obj.element_ax = obj.help_axes(holder, 'figure_weights.html');
            obj.element_ax.Visible = 'off';
            holder = uigridlayout(obj.weight_holders(1), [2, 1]);
            holder.Padding = [0, 0, 0, 0];
            obj.weight_axes = [obj.help_axes(holder, 'figure_weights.html'), ...
                               obj.help_axes(holder, 'figure_weights.html')];
            right = uigridlayout(beam_tab, [2, 1]);
            right.RowHeight = {26, '1x'};
            right.Padding = [4, 4, 4, 4];
            view = uigridlayout(right, [1, 5]);
            view.Padding = [0, 0, 0, 0];
            view.ColumnWidth = {'fit', '1x', 'fit', 150, 60};
            uilabel(view, 'Text', 'view');
            obj.single_view = uidropdown(view, 'Items', NotMyJamApp.BEAM_VIEWS, 'Tooltip', ...
                ['2D map: the whole pattern over theta and phi. A cut: the pattern along one circle, theta ' ...
                 'fixed (phi from 0 to 360) or phi fixed (theta from 0 to 180)'], ...
                'ValueChangedFcn', @(~, ~) obj.draw_beam());
            uilabel(view, 'Text', 'through');
            obj.single_through = uidropdown(view, 'Items', NotMyJamApp.BEAM_THROUGH, 'Tooltip', ...
                'Where the cut passes: through the jammer (where the null should be), the signal, or the angle typed', ...
                'ValueChangedFcn', @(~, ~) obj.draw_beam());
            obj.single_angle = uieditfield(view, 'numeric', 'Value', 0, 'Tooltip', ...
                'The fixed angle of the cut (deg); typing one sets "through" to "a value"', ...
                'ValueChangedFcn', @(~, ~) obj.on_beam_angle());
            obj.single_beam_ax = obj.help_axes(right, 'figure_beam.html');
            obj.single_beam_ax.Parent.Padding = [0, 0, 12, 0];   % the colour bar's label passes the axes' own edge
        end

        function build_sweep_tab(obj)
        % Left: what to sweep and the actions. Right: what the maps show
        % (array, measure, colour scale), the maps, and the hovered cell.
            g = uigridlayout(obj.sweep_tab, [1, 2]);
            g.ColumnWidth = {470, '1x'};
            controls = uigridlayout(g, [13, 2]);
            controls.ColumnWidth = {'1x', 230};
            controls.RowHeight = {24, 24, 24, 52, 24, 54, 56, 26, 54, 30, 28, 28, '1x'};
            controls.RowSpacing = 4;
            controls.Padding = [10, 6, 10, 6];
            controls.Scrollable = 'on';
            for list = {'snr', 'SNR'; 'jnr', 'JNR'}.'
                obj.referred_label(controls, [list{2}, ' list %s (dB)']);
                holder = uigridlayout(controls, [1, 2]);
                holder.ColumnWidth = {'1x', 64};
                holder.Padding = [0, 0, 0, 0];
                holder.ColumnSpacing = 4;
                obj.bind(uieditfield(holder, 'text'), {'sweep', [list{1}, '_port_db']}, 'list');
                uibutton(holder, 'Text', 'range...', 'Tooltip', sprintf(['Fill the %s list from a range: its min, ' ...
                    'its max, and a step or a number of points'], list{2}), ...
                    'ButtonPushedFcn', @(~, ~) obj.on_range(list{1}));
            end
            uilabel(controls, 'Text', 'max SINR loading per cell');
            obj.bind(uidropdown(controls, 'Items', {'as in Setup', 'rule at each SNR'}, 'ItemsData', ...
                {'fixed', 'rule'}), {'sweep', 'loading'}, 'choice');
            obj.sweep_loading_note = note_area(controls);
            obj.sweep_loading_note.Layout.Column = [1, 2];
            uilabel(controls, 'Text', 'workers (0: no pool)');
            obj.bind(uieditfield(controls, 'numeric'), {'sweep', 'workers'}, 'number');
            holder = uigridlayout(controls, [1, 2]);
            holder.Layout.Column = [1, 2];
            holder.ColumnWidth = {'1x', 22};
            holder.Padding = [0, 0, 0, 0];
            holder.ColumnSpacing = 4;
            obj.sweep_pairs_note = note_area(holder);
            obj.sweep_pairs_note.Value = ['Direction pairs: each row is a signal and a jammer direction (degrees, ' ...
                'CST angles). Every cell runs every row and pools them into one median. No rows: the Setup ' ...
                'directions.'];
            help = uibutton(holder, 'Text', '?', 'FontWeight', 'bold', 'Tag', 'help_link', ...
                'UserData', 'user_guide.html#direction-pairs', 'Tooltip', ...
                'What the direction pairs are, in the user guide', ...
                'ButtonPushedFcn', @(~, ~) obj.open_help('user_guide.html#direction-pairs'));
            help.Layout.Row = 1;
            obj.pairs_table = uitable(controls, 'ColumnName', {sprintf('signal %s', char(952)), ...
                sprintf('signal %s', char(966)), sprintf('jammer %s', char(952)), sprintf('jammer %s', char(966))}, ...
                'ColumnEditable', true(1, 4), 'RowName', {}, 'Tag', 'scrolls', ...
                'CellEditCallback', @(~, ~) obj.on_pairs_edit());
            obj.pairs_table.Layout.Column = [1, 2];
            uibutton(controls, 'Text', 'Add pair', 'Tooltip', 'Add a row: a copy of the last (or of the Setup pair)', ...
                'ButtonPushedFcn', @(~, ~) obj.on_add_pair());
            uibutton(controls, 'Text', 'Remove pair', 'Tooltip', 'Remove the selected row (or the last)', ...
                'ButtonPushedFcn', @(~, ~) obj.on_remove_pair());
            obj.sweep_estimate = note_area(controls);
            obj.sweep_estimate.Layout.Column = [1, 2];
            obj.run_buttons(end + 1) = run_button(controls, 'Preview (seconds)', ...
                'Steady state of a continuous jammer, from the covariances: seconds (Ctrl+R)', ...
                @() obj.on_sweep('preview'));
            obj.run_buttons(end + 1) = run_button(controls, 'Simulate', ...
                'Every cell simulated packet by packet, as the single run: see the estimate above', ...
                @() obj.on_sweep('simulate'));
            obj.run_buttons(end).FontWeight = 'bold';
            uibutton(controls, 'Text', 'Save results...', 'Tooltip', 'Save this sweep to a .mat file', ...
                'ButtonPushedFcn', @(~, ~) obj.on_sweep_file('save'));
            uibutton(controls, 'Text', 'Load results...', 'Tooltip', 'Show a sweep saved before', ...
                'ButtonPushedFcn', @(~, ~) obj.on_sweep_file('load'));
            uibutton(controls, 'Text', 'Export CSV...', 'Tooltip', 'Every cell of every array and method, one row each', ...
                'ButtonPushedFcn', @(~, ~) obj.on_sweep_file('csv'));
            uibutton(controls, 'Text', 'Export HTML...', 'Tooltip', ...
                'A report: the settings, the warnings and the maps of every array, in one file', ...
                'ButtonPushedFcn', @(~, ~) obj.on_sweep_file('html'));

            right = uigridlayout(g, [5, 1]);
            right.RowHeight = {18, 26, 26, '1x', 40};
            right.Padding = [0, 0, 0, 0];
            obj.ran_lines.sweep = ran_line(right);
            toggles = uigridlayout(right, [1, 8]);
            toggles.Padding = [0, 0, 0, 0];
            toggles.ColumnWidth = {'fit', 170, 'fit', 110, 'fit', 90, 'fit', 190};
            uilabel(toggles, 'Text', 'array');
            obj.sweep_array = uidropdown(toggles, 'Items', {'(no array)'}, 'Tooltip', 'The array the maps show', ...
                'ValueChangedFcn', @(~, ~) obj.draw_sweep());
            uilabel(toggles, 'Text', 'loss to');
            obj.sweep_reference = uidropdown(toggles, 'Items', {'oracle', 'no jammer'}, 'Tooltip', ...
                'Oracle: the best fixed weights knowing the jammer. No jammer: the best beam with no jammer present', ...
                'ValueChangedFcn', @(~, ~) obj.draw_sweep());
            uilabel(toggles, 'Text', 'metric');
            obj.sweep_metric = uidropdown(toggles, 'Items', {'MER', 'SINR', 'rate'}, 'Tooltip', ...
                'MER or output SINR: the loss in dB. Rate: the data rate in Mb/s (no loss)', ...
                'ValueChangedFcn', @(~, ~) obj.draw_sweep());
            uilabel(toggles, 'Text', 'rate');
            obj.sweep_rate = uidropdown(toggles, 'Items', {'mean per-packet rate', 'rate at the median MER'}, ...
                'Tooltip', 'Mean per-packet rate: the throughput under a pulsed jammer. Rate at the median MER: a typical packet', ...
                'ValueChangedFcn', @(~, ~) obj.draw_sweep());
            scale = uigridlayout(right, [1, 8]);
            scale.Padding = [0, 0, 0, 0];
            scale.ColumnWidth = {'fit', 'fit', 'fit', 70, 'fit', 70, 'fit', '1x'};
            uilabel(scale, 'Text', 'colour scale');
            obj.sweep_auto = uicheckbox(scale, 'Text', 'automatic', 'Value', true, 'Tooltip', ...
                ['Automatic: losses from 0 to the largest (at least 6 dB), rates from 0 to the link''s top rate. ' ...
                 'Off: the min and max beside it, kept apart for the dB and the Mb/s views'], ...
                'ValueChangedFcn', @(~, ~) obj.on_scale('auto'));
            uilabel(scale, 'Text', 'min');
            obj.sweep_min = uieditfield(scale, 'numeric', 'Tooltip', 'The colour scale''s lower end', ...
                'ValueChangedFcn', @(source, event) obj.on_scale('min', event.PreviousValue));
            uilabel(scale, 'Text', 'max');
            obj.sweep_max = uieditfield(scale, 'numeric', 'Tooltip', 'The colour scale''s upper end', ...
                'ValueChangedFcn', @(source, event) obj.on_scale('max', event.PreviousValue));
            obj.sweep_unit = uilabel(scale, 'Text', 'dB');
            uilabel(scale, 'Text', 'click a cell to run it as a single run', 'HorizontalAlignment', 'right', ...
                'FontAngle', 'italic');
            set([obj.sweep_min, obj.sweep_max], 'Enable', 'off');
            maps = uigridlayout(right, [1, 2]);
            maps.Padding = [0, 0, 0, 0];
            obj.sweep_axes = [obj.help_axes(maps, 'figure_sweep.html'), obj.help_axes(maps, 'figure_sweep.html')];
            obj.sweep_hover = note_area(right);
            obj.sweep_hover.Value = 'Run a preview or a simulation.';
        end

        function build_map_tab(obj)
        % Left: the directions, the SNR and JNR, the actions and the summary.
        % Right: what the maps show (array, measure, colour scale), the maps
        % (one per column), and the hovered direction.
            g = uigridlayout(obj.map_tab, [1, 2]);
            g.ColumnWidth = {492, '1x'};
            controls = uigridlayout(g, [14, 2]);
            controls.ColumnWidth = {'1x', 215};
            controls.RowHeight = {44, 22, 22, 22, 22, 76, 22, 22, 40, 28, 26, 84, 76, '1x'};
            controls.RowSpacing = 3;
            controls.Padding = [10, 6, 10, 6];
            controls.Scrollable = 'on';
            obj.map_signal_note = note_area(controls);
            obj.map_signal_note.Layout.Column = [1, 2];
            fields = {'theta_deg', sprintf('jammer %s range (deg)', char(952)), 'list'; ...
                      'phi_deg', sprintf('jammer %s range (deg)', char(966)), 'list'; ...
                      'step_deg', 'step (deg)', 'number'; ...
                      'reference', 'SNR and JNR refer to', 'choice'; ...
                      'snr_db', 'SNR %s (dB)', 'number'; ...
                      'jnr_db', 'JNR %s (dB)', 'number'};
            for f = 1:size(fields, 1)
                path = {'jammer_map', fields{f, 1}};
                if contains(fields{f, 2}, '%s')
                    obj.referred_label(controls, fields{f, 2});
                else
                    uilabel(controls, 'Text', fields{f, 2});
                end
                if strcmp(fields{f, 3}, 'choice')                 % Setup > Power's own key, at hand here
                    path = {'power', 'reference'};
                    widget = uidropdown(controls, 'Items', NotMyJamApp.REFERENCES(:, 2).', ...
                                        'ItemsData', NotMyJamApp.REFERENCES(:, 1).');
                elseif strcmp(fields{f, 3}, 'list')
                    widget = uieditfield(controls, 'text');
                else
                    widget = uieditfield(controls, 'numeric');
                end
                obj.bind(widget, path, fields{f, 3});
                if strcmp(fields{f, 3}, 'choice')
                    obj.map_mode_note = note_area(controls);
                    obj.map_mode_note.Layout.Column = [1, 2];
                end
            end
            obj.map_estimate = note_area(controls);
            obj.map_estimate.Layout.Column = [1, 2];
            obj.run_buttons(end + 1) = run_button(controls, 'Map (preview)', ...
                'Every jammer direction, previewed: see the estimate above (Ctrl+R)', @() obj.on_map());
            obj.run_buttons(end).FontWeight = 'bold';
            uibutton(controls, 'Text', 'Export CSV...', 'Tooltip', ...
                'Every direction of every array and method, one row each', ...
                'ButtonPushedFcn', @(~, ~) obj.on_map_file('csv'));
            obj.map_guard_box = uicheckbox(controls, 'Text', 'leave out the guard sector', 'Value', false, ...
                'Tooltip', ['The summary without the directions inside each array''s guard sector, where no ' ...
                'method can null a jammer without losing the signal. The maps still show them'], ...
                'ValueChangedFcn', @(~, ~) obj.fill_map_table());
            uibutton(controls, 'Text', 'Export HTML...', 'Tooltip', ...
                'A report: the settings, the warnings, the summaries and the maps of every array, in one file', ...
                'ButtonPushedFcn', @(~, ~) obj.on_map_file('html'));
            obj.map_array_table = uitable(controls, 'ColumnName', {'array', 'array gain', 'element gain', ...
                'no-jam MER', 'guard'}, 'RowName', {}, 'Tag', 'scrolls', 'ColumnWidth', {136, 74, 90, 89, 56});
            obj.map_array_table.Layout.Column = [1, 2];
            obj.map_table_note = note_area(controls);
            obj.map_table_note.Layout.Column = [1, 2];
            obj.map_table = uitable(controls, 'ColumnName', {'array', 'method', [char(8804), ' 1 dB'], ...
                [char(8804), ' 3 dB'], 'median', 'worst 10 %'}, 'RowName', {}, 'Tag', 'scrolls', ...
                'ColumnWidth', {102, 74, 78, 62, 60, 82});
            obj.map_table.Layout.Column = [1, 2];

            right = uigridlayout(g, [5, 1]);
            right.RowHeight = {18, 26, 26, '1x', 84};
            right.Padding = [0, 0, 0, 0];
            right.RowSpacing = 6;
            obj.ran_lines.map = ran_line(right);
            toggles = uigridlayout(right, [1, 7]);
            toggles.Padding = [0, 0, 0, 0];
            toggles.ColumnWidth = {'fit', 170, 'fit', 150, 'fit', 90, '1x'};
            uilabel(toggles, 'Text', 'array');
            obj.map_array = uidropdown(toggles, 'Items', {'(no array)'}, 'Tooltip', 'The array the maps show', ...
                'ValueChangedFcn', @(~, ~) obj.draw_map());
            uilabel(toggles, 'Text', 'show');
            obj.map_reference = uidropdown(toggles, 'Items', {'level', 'loss to no jammer', 'loss to the oracle'}, ...
                'ItemsData', {'level', 'nojam', 'oracle'}, 'Tooltip', ...
                ['Level: the MER or SINR itself, on one scale for every array; to compare arrays. Loss to no jammer: what the jammer costs, against the best beam without it (the oracle''s map is then ' ...
                 'the array''s own limit); each array against itself, so it hides gain. Loss to the oracle: to the best fixed weights ' ...
                 'knowing the jammer; to compare algorithms'], ...
                'ValueChangedFcn', @(~, ~) obj.draw_map());
            uilabel(toggles, 'Text', 'metric');
            obj.map_metric = uidropdown(toggles, 'Items', {'MER', 'SINR', 'rate'}, 'Tooltip', ...
                'MER or output SINR: the level or the loss in dB. Rate: the data rate in Mb/s', ...
                'ValueChangedFcn', @(~, ~) obj.draw_map());
            uilabel(toggles, 'Text', '');
            scale = uigridlayout(right, [1, 8]);
            scale.Padding = [0, 0, 0, 0];
            scale.ColumnWidth = {'fit', 'fit', 'fit', 70, 'fit', 70, 'fit', '1x'};
            uilabel(scale, 'Text', 'colour scale');
            obj.map_auto = uicheckbox(scale, 'Text', 'automatic', 'Value', true, 'Tooltip', ...
                ['Automatic: losses from 0 to the methods'' largest outside the guard sector (at least 6 dB); levels ' ...
                 'one scale for every array, up to the best with no jammer; rates from 0 to the link''s top rate. ' ...
                 'Off: the min and max beside it, kept apart for losses, levels and rates'], ...
                'ValueChangedFcn', @(~, ~) obj.on_map_scale('auto'));
            uilabel(scale, 'Text', 'min');
            obj.map_min = uieditfield(scale, 'numeric', 'Tooltip', 'The colour scale''s lower end', ...
                'ValueChangedFcn', @(source, event) obj.on_map_scale('min', event.PreviousValue));
            uilabel(scale, 'Text', 'max');
            obj.map_max = uieditfield(scale, 'numeric', 'Tooltip', 'The colour scale''s upper end', ...
                'ValueChangedFcn', @(source, event) obj.on_map_scale('max', event.PreviousValue));
            obj.map_unit = uilabel(scale, 'Text', 'dB');
            uilabel(scale, 'Text', 'click a direction to run it as a single run', 'HorizontalAlignment', 'right', ...
                'FontAngle', 'italic');
            set([obj.map_min, obj.map_max], 'Enable', 'off');
            maps = uigridlayout(right, [2, 2]);
            maps.Padding = [0, 0, 0, 0];
            maps.RowSpacing = 4;
            maps.ColumnSpacing = 6;
            obj.map_axes = [obj.help_axes(maps, 'figure_jammer_map.html'), obj.help_axes(maps, 'figure_jammer_map.html'), ...
                            obj.help_axes(maps, 'figure_jammer_map.html'), obj.help_axes(maps, 'figure_jammer_map.html')];
            obj.build_map_panels(right);
        end

        function build_map_panels(obj, parent)
        % The hovered direction, in panels: where, each method's value, the
        % level with no jammer, and what to know about the direction.
            row = uigridlayout(parent, [1, 4]);
            row.Padding = [0, 0, 0, 0];
            row.ColumnSpacing = 6;
            row.ColumnWidth = {142, '1x', 84, 184};
            titles = {'Jammer direction', 'Reading', 'No jammer', 'Note'};
            grids = cell(1, 4);
            for k = 1:4
                panel = uipanel(row, 'Title', titles{k});
                grids{k} = uigridlayout(panel, [2, 1]);
                grids{k}.RowHeight = {'1x', 18};
                grids{k}.RowSpacing = 0;
                grids{k}.Padding = [6, 2, 6, 2];
                if k == 2
                    p.measure = panel;
                end
            end
            p.direction = uilabel(grids{1}, 'Text', '', 'FontSize', 15, 'FontWeight', 'bold');
            p.separation = uilabel(grids{1}, 'Text', '', 'FontSize', 11);
            grids{2}.ColumnWidth = repmat({'1x'}, 1, 4);
            grids{2}.RowHeight = {18, '1x'};
            grids{2}.ColumnSpacing = 4;
            for c = 1:4
                p.names(c) = uilabel(grids{2}, 'Text', '', 'FontSize', 11);
                p.names(c).Layout.Row = 1;
                p.names(c).Layout.Column = c;
                p.values(c) = uilabel(grids{2}, 'Text', '', 'FontSize', 16, 'FontWeight', 'bold');
                p.values(c).Layout.Row = 2;
                p.values(c).Layout.Column = c;
            end
            p.nojam = uilabel(grids{3}, 'Text', '', 'FontSize', 15, 'FontWeight', 'bold');
            uilabel(grids{3}, 'Text', 'MER', 'FontSize', 11);
            grids{4}.RowHeight = {'1x'};
            grids{4}.Padding = [0, 0, 0, 0];
            p.note = note_area(grids{4});
            obj.map_panels = p;
        end
    end
end

% ════════════════════════════════════════════════════════════════════
% HELPER FUNCTIONS
% ════════════════════════════════════════════════════════════════════

function area = note_area(parent)
% Read-only wrapped text (a uilabel cannot wrap in R2020a).
area = uitextarea(parent, 'Editable', 'off', 'Value', '');   % [MATLAB] uilabel WordWrap is R2020b+
end

function line = ran_line(parent)
% One line over a tab's results: the jammer they ran with, more settings,
% and a warning when Setup has changed since.
line.grid = uigridlayout(parent, [1, 3]);
line.grid.Padding = [2, 0, 2, 0];
line.grid.ColumnWidth = {'fit', '1x', 'fit'};
line.grid.ColumnSpacing = 14;
line.text = uilabel(line.grid, 'Text', '', 'FontWeight', 'bold');
line.detail = uilabel(line.grid, 'Text', '');
line.changed = uilabel(line.grid, 'Text', '', 'FontWeight', 'bold');
end

function names = setup_changes(ran, now, kind)
% The Setup sections whose settings differ between a result's configuration
% and the present one, of those that kind of run ('single', 'sweep', 'map') uses.
parts = {'link', 'Link'; 'jammer', 'Jammer'; 'hardware', 'Simulated hardware'; 'methods', 'Methods'; ...
         'loading', 'Methods'; 'run', 'Run length and seeds'; 'advanced', 'Advanced settings'};
names = {};
ran.run = rmfield(ran.run, {'n_scored', 'n_steps'});        % they follow from the jammer's periods
if strcmp(kind, 'single')
    parts = [{'power', 'Power'}; parts];
    same_place = isequal(ran.geometry.signal, now.geometry.signal) && isequal(ran.geometry.jammer, now.geometry.jammer);
elseif strcmp(kind, 'sweep')
    names = reference_change(ran, now);
    same_place = isequal(ran.geometry.pairs, now.geometry.pairs);
    if ~same_settings(rmfield(ran.sweep, 'workers'), now.sweep)
        names{end + 1} = 'the sweep''s settings';
    end
else
    names = reference_change(ran, now);
    same_place = isequal(ran.geometry.signal, now.geometry.signal);
    if ~same_settings(ran.jammer_map, now.jammer_map)
        names{end + 1} = 'the map''s settings';
    end
end
for k = 1:size(parts, 1)
    if ~same_settings(ran.(parts{k, 1}), now.(parts{k, 1}))
        names{end + 1} = parts{k, 2}; %#ok<AGROW>
    end
end
if ~same_place
    names{end + 1} = 'Directions';
end
if ~isequal(ran.arrays, now.arrays) || ran.carrier_hz ~= now.carrier_hz
    names{end + 1} = 'Arrays';
end
names = unique(names, 'stable');
end

function names = reference_change(ran, now)
% Named when the SNR and JNR of a sweep or a map now refer to something else.
names = {};
if ~strcmp(power_reference(ran).name, power_reference(now).name)
    names = {'what SNR and JNR refer to'};
end
end

function same = same_settings(ran, now)
% The settings both have: a sweep saved by an older version may lack a new one.
same = true;
for f = intersect(fieldnames(ran), fieldnames(now)).'
    same = same && isequaln(ran.(f{1}), now.(f{1}));
end
end

function j = jammer_entry(cfg)
% The jammer of a validated configuration as the configuration file states it.
s = cfg.jammer;
per_us = cfg.link.samples_per_us;
j = struct('spectrum', s.spectrum, 'cw_offset_mhz', s.spec_hz / 1e6, 'band_mhz', s.spec_hz / 1e6, ...
    'chirp_width_mhz', diff(s.spec_hz) / 1e6, 'chirp_period_us', [], 'period_us', [], 'duty', s.duty, ...
    'phase_us', s.phase_samples / per_us, 'on_us', s.window_samples(1) / per_us, 'off_us', []);
if strcmp(s.spectrum, 'chirp')
    j.chirp_period_us = s.chirp_period_samples / per_us;
end
if isfinite(s.period_samples)
    j.period_us = s.period_samples / per_us;
end
if s.phase_random
    j.phase_us = 'random';
end
if isfinite(s.window_samples(2))
    j.off_us = s.window_samples(2) / per_us;
end
end

function field = labelled_field(parent, label)
% A numeric field with its label, in one grid cell.
g = uigridlayout(parent, [1, 2]);
g.ColumnWidth = {'fit', '1x'};
g.Padding = [0, 0, 0, 0];
uilabel(g, 'Text', label);
field = uieditfield(g, 'numeric');
end

function value = get_key(s, path)
value = s;
for k = 1:numel(path)
    value = value.(path{k});
end
end

function s = set_key(s, path, value)
if numel(path) == 1
    s.(path{1}) = value;
else
    s.(path{1}) = set_key(s.(path{1}), path(2:end), value);
end
end

function text = to_text(value)
% A configuration value as the text in a field ('' for null).
if isempty(value)
    text = '';
elseif ischar(value)
    text = value;
elseif iscell(value)
    text = strjoin(cellfun(@to_text, value, 'UniformOutput', false), ', ');
elseif isnumeric(value) || islogical(value)
    text = strjoin(arrayfun(@(x) sprintf('%.10g', x), double(value(:).'), 'UniformOutput', false), ', ');
else
    text = '';
end
end

function value = from_widget(entry, kind)
% A field's entry as the configuration value it stands for.
switch kind
    case {'number', 'logical', 'choice'}
        value = entry;
    case 'text'
        value = strtrim(entry);
    case 'number_null'
        entry = strtrim(entry);
        if isempty(entry)
            value = [];
        else
            value = str2double(entry);
            if isnan(value)
                error('NotMyJamApp:Entry', '"%s" is not a number. Leave it empty for none.', entry);
            end
        end
    case 'list'
        entry = strtrim(strrep(strrep(entry, '[', ''), ']', ''));
        if isempty(entry)
            value = [];
        else
            parts = strtrim(strsplit(entry, {',', ' '}));
            parts = parts(~cellfun(@isempty, parts));
            value = str2double(parts);
            if any(isnan(value))
                error('NotMyJamApp:Entry', '"%s" is not a list of numbers.', entry);
            end
        end
    case 'phase'
        entry = strtrim(entry);
        if isempty(entry)
            value = [];
        elseif strcmpi(entry, 'random')
            value = 'random';
        else
            value = str2double(entry);
            if isnan(value)
                error('NotMyJamApp:Entry', '"%s": give a time in us, or random.', entry);
            end
        end
    otherwise
        error('NotMyJamApp:Kind', 'Unknown field kind %s.', kind);
end
end

function text = on_off(yes)
if yes
    text = 'on';
else
    text = 'off';
end
end

function yes = pool_running()
% A pool already started (never starts one; false without the toolbox).
yes = false;
try
    yes = ~isempty(gcp('nocreate'));                % [MATLAB] Parallel Computing Toolbox
catch
end
end

function text = duration_text(seconds)
if seconds < 90
    text = sprintf('%.0f s', seconds);
elseif seconds < 5400
    text = sprintf('%.0f min', seconds / 60);
else
    text = sprintf('%.1f h', seconds / 3600);
end
end

function column = section_column(parent, n_sections)
% A scrollable column of n sections (a header row and a panel row each).
column = uigridlayout(parent, [2 * n_sections, 1]);
column.Padding = [0, 0, 0, 0];
column.RowSpacing = 4;
column.Scrollable = 'on';                          % [MATLAB] uigridlayout Scrollable: R2020a+
end

function button = run_button(parent, text, tip, action)
% A button that needs a valid configuration; UserData keeps its own tooltip.
button = uibutton(parent, 'Text', text, 'Tooltip', tip, 'UserData', tip, 'ButtonPushedFcn', @(~, ~) action());
end

function yes = pool_is_open()
% A pool of workers is running ([MATLAB] gcp: Parallel Computing Toolbox; true without it, nothing starts).
yes = true;
try
    yes = ~isempty(gcp('nocreate'));
catch
end
end

function a = a_index(result, name)
% The array of that name in a sweep or a map.
a = find(strcmp({result.arrays.name}, name), 1);
end

function [i, j] = map_index(map, theta, phi)
% The jammer map's direction nearest (theta, phi) in degrees; empty outside it.
half = map.config.jammer_map.step_deg / 2;
[d_theta, i] = min(abs(map.theta_deg - theta));
[d_phi, j] = min(abs(map.phi_deg - phi));
if d_theta > half + 1e-9 || d_phi > half + 1e-9
    i = [];
    j = [];
end
end

function yes = inside(ax, point)
% The point (x, y) lies within the axes' limits.
yes = point(1) >= ax.XLim(1) && point(1) <= ax.XLim(2) && point(2) >= ax.YLim(1) && point(2) <= ax.YLim(2);
end

function text = readout_text(ax)
% The readout shown in the plot's title ('' when none).
text = '';
if isempty(ax.UserData)
    return                                           % nothing drawn yet
end
shown = cellstr(ax.Title.String);
if ~isequal(shown, cellstr(ax.UserData))
    text = shown{end};
end
end

function labels = beam_legend(ax)
% The beam plot's legend entries ({} without a legend).
labels = {};
if ~isempty(ax.Legend) && isvalid(ax.Legend)
    labels = ax.Legend.String;
end
end

function value = pick(condition, if_true, if_false)
if condition
    value = if_true;
else
    value = if_false;
end
end

function yes = themes_supported()
% MATLAB themes (a dark uifigure): R2025a (version 25.1) and newer.
parts = sscanf(version, '%d.%d');
yes = parts(1) >= 25;
end

function home = find_home(config_path)
% The package folder: the one holding docs/index.html. Looked for in
% NOT_MY_JAM_HOME (set by Run_not_my_jam.bat), beside the source, and
% above the configuration.
candidates = {getenv('NOT_MY_JAM_HOME')};
if ~isdeployed
    candidates{end + 1} = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end
if ~isempty(config_path)
    folder = fileparts(full_path(config_path));
    for k = 1:3
        candidates{end + 1} = folder; %#ok<AGROW>
        folder = fileparts(folder);
    end
end
home = '';
for k = 1:numel(candidates)
    if ~isempty(candidates{k}) && isfile(fullfile(candidates{k}, 'docs', 'index.html'))
        home = full_path(candidates{k});
        return
    end
end
end

function key = error_key(message)
% The configuration key an error names ('' if none).
tokens = regexp(message, 'Config key ''([^'']+)''', 'tokens', 'once');
key = '';
if ~isempty(tokens)
    key = tokens{1};
end
end

function section = section_of(key)
% The Setup section that holds a key ('' if it is on another tab).
section = '';
if isempty(key)
    return
end
first = regexp(key, '^[a-z_]+', 'match', 'once');
switch first
    case {'arrays', 'carrier_hz'}
        section = 'arrays';
    case 'geometry'
        if ~startsWith(key, 'geometry.pairs')
            section = 'directions';
        end
    case {'link', 'power', 'jammer', 'hardware', 'run', 'advanced'}
        section = first;
    case 'methods'
        if ~startsWith(key, 'methods.max_sinr_loading.assumed')
            section = 'methods';
        end
end
end

function [name, tip] = field_text(key)
% A field's short name (for error locations) and its tooltip: meaning,
% unit, validated value.
FIELDS = {
 'carrier_hz', 'carrier', 'The channel''s centre frequency (Hz). The arrays'' patterns are read at it.'
 'geometry.signal.theta_deg', 'signal theta', 'Signal direction: theta from the z axis (deg, 0 to 180).'
 'geometry.signal.phi_deg', 'signal phi', 'Signal direction: phi from the x axis (deg).'
 'geometry.jammer.theta_deg', 'jammer theta', 'Jammer direction: theta from the z axis (deg, 0 to 180).'
 'geometry.jammer.phi_deg', 'jammer phi', 'Jammer direction: phi from the x axis (deg).'
 'geometry.pairs', 'pairs', 'Sweep only: rows [theta_s, phi_s, theta_j, phi_j] (deg); none: the Setup pair. Each pair multiplies the run time.'
 'link.name', 'link name', 'A label for the link, shown in the results. The numbers below define the link.'
 'link.sample_rate_mhz', 'sample rate', ['The receiver''s sample rate (MHz) = the channel''s width. Every time must be a ' ...
    'whole number of samples at it. Validated: 20.']
 'link.fft_size', 'FFT size', 'The OFDM FFT size: the subcarrier spacing is the sample rate / the FFT size. Validated: 64 (312.5 kHz).'
 'link.cp_samples', 'cyclic prefix', 'The cyclic prefix (samples): a symbol is the FFT size + the prefix. Validated: 16 (a 4 us symbol).'
 'link.subcarriers', 'used subcarriers', ['The used subcarriers [first, last] on each side of DC: -last..-first and ' ...
    'first..last. Validated: [1, 26].']
 'link.pilots', 'pilots', 'The pilot subcarriers, not scored; empty: none. Validated: -21, -7, 7, 21.'
 'link.rate_table.mer_db', 'MER thresholds', ['The rate table''s MER thresholds (dB), increasing: a packet carries the ' ...
    'highest rate whose MER it meets. Validated: 5, 8, 10, 13, 16, 19, 22, 25 (802.11a/g).']
 'link.rate_table.rate_mbps', 'rates', 'The rate at each MER threshold (Mb/s), increasing. Validated: 6, 9, 12, 18, 24, 36, 48, 54.'
 'link.gap_us', 'gap', ['The simulated idle time before each packet (us; a multiple of gap MVDR''s block, Advanced). ' ...
    '0: a continuous link.']
 'link.min_idle_us', 'minimum idle', ['What the receiver is told: the guaranteed quiet time before each packet (us; a ' ...
    'multiple of the block). 0: a continuous link, max SINR only. Longer than the gap: a warning (gap MVDR then learns signal).']
 'link.modulation_order', 'QAM order', ['QAM order of the simulated packets'' data subcarriers: 4, 16, 64, 256 or 1024. ' ...
    'It shapes the simulated samples, not the scoring formula. Validated: 64.']
 'link.data_symbols', 'data symbols', 'Data symbols per packet, after 2 training symbols; 20 gives an 88 us Wi-Fi packet. Validated: 20.'
 'power.reference', 'SNR and JNR refer to', ['For the single run, the sweep, the jammer map and the SNR top. Per port, to compare algorithms: ' ...
    'what one element port receives, the same for every array, so element gain is divided out. Isotropic, to compare arrays: the same ' ...
    'incoming signal for every array, as a 0 dBi antenna would receive it, so each array''s gain counts.']
 'power.snr_port_db', 'SNR', 'Signal power over the noise (dB): per element port, or at an isotropic antenna, as chosen in Setup > Power. The single run''s; the sweep has its own list.'
 'power.jnr_port_db', 'JNR', 'Jammer power over the noise (dB): per element port, or at an isotropic antenna, as chosen in Setup > Power. The single run''s; the sweep has its own list.'
 'methods', 'methods', 'At least one method must run.'
 'methods.gap_mvdr', 'gap MVDR', 'Gap MVDR: learns the jammer in the quiet gap before each packet. Needs a minimum idle above 0.'
 'methods.max_sinr', 'max SINR', 'Max SINR: learns from the whole buffer, signal included, so it needs its loading.'
 'methods.max_sinr_loading.source', 'loading from', 'rule: L from the SNR top and the assumed errors (Loading calculator tab). value: the number beside it.'
 'methods.max_sinr_loading.value', 'loading value', 'Max SINR''s diagonal loading L, in noise-floor units (positive). Empty when the loading is from the rule.'
 'methods.max_sinr_loading.snr_top_db', 'SNR top', ['The top of the link''s expected SNR range (dB), as Setup > Power refers it: the rule sets L for it. At an isotropic ' ...
    'antenna, the rule adds the array''s mean element gain toward the signal.']
 'methods.max_sinr_loading.assumed.phase_rms_deg', 'assumed phase RMS', 'The phase error the rule assumes (deg RMS): your calibration''s accuracy, not the simulated truth.'
 'methods.max_sinr_loading.assumed.gain_rms_db', 'assumed gain RMS', 'The gain error the rule assumes (dB RMS).'
 'methods.max_sinr_loading.assumed.pattern_noise_db', 'assumed pattern noise', 'The pattern error the rule assumes (dB below the pattern); empty: none.'
 'methods.max_sinr_loading.assumed.pattern_correlation_deg', 'assumed correlation length', 'Its correlation length (deg); used by the Monte-Carlo check only.'
 'jammer.spectrum', 'spectrum', 'cw: one tone. partial_band: a band [low, high]. barrage: the whole channel (the link''s sample rate). chirp: a tone that sweeps a band, over and over.'
 'jammer.cw_offset_mhz', 'CW offset', ['cw: the tone''s offset from the carrier (MHz), inside the channel: |offset| < half ' ...
    'the sample rate (10 for Wi-Fi 20 MHz). Empty for the other spectra.']
 'jammer.band_mhz', 'band', ['partial_band: [low, high] in MHz from the carrier, inside the channel (+-10 for Wi-Fi 20 MHz). ' ...
    'Empty for the other spectra.']
 'jammer.chirp_width_mhz', 'chirp width', ['chirp: the width the tone sweeps from its low end to its high end (MHz), ' ...
    'centred on the carrier. Typical: the channel''s width. Wider: the tone is outside the channel part of the time. ' ...
    'Empty for the other spectra.']
 'jammer.chirp_period_us', 'chirp sweep time', ['chirp: the time of one sweep (us), after which it starts again. ' ...
    'Typical: 9. Empty for the other spectra.']
 'jammer.period_us', 'pulse period', 'Empty: a continuous jammer. Else the pulse period (us).'
 'jammer.duty', 'duty', 'Pulsed: the on-time share, in (0, 1]. Empty for a continuous jammer.'
 'jammer.phase_us', 'first pulse', 'Pulsed: the start of the first pulse (us), or random (drawn per seed). Empty for a continuous jammer.'
 'jammer.on_us', 'switch on', 'The jammer''s switch-on time (us from the start of the run). After the settle packets, to watch the methods react.'
 'jammer.off_us', 'switch off', 'The jammer''s switch-off time (us); empty: never.'
 'hardware.phase_rms_deg', 'phase RMS', 'The simulated hardware''s phase error per element (deg RMS): the truth the methods receive through. The studies: 1.'
 'hardware.gain_rms_db', 'gain RMS', 'The simulated hardware''s gain error per element (dB RMS). The studies: 0.5.'
 'hardware.pattern_noise_db', 'pattern noise', 'A random error on each element''s pattern (dB below it); empty: none. The studies: -30.'
 'hardware.pattern_correlation_deg', 'correlation length', 'The pattern noise''s correlation length (deg). The studies: 20.'
 'hardware.build_seeds', 'build seeds', 'One simulated hardware build per run seed (run k uses build k); empty when every error is 0.'
 'run.seeds', 'seeds', 'One run per seed (and per direction pair in a sweep): distinct non-negative integers.'
 'run.settle_packets', 'settle packets', 'Packets before the scoring starts (not scored); at least 3 / (1 - lambda) = 30, else a warning.'
 'run.scored_packets_min', 'scored packets', 'At least this many packets are scored.'
 'run.jammer_periods_min', 'jammer periods', 'The scored packets cover at least this many pulse periods (pulsed jammers) or sweeps (chirps).'
 'run.packets_max', 'packets per run', 'A run that would need more packets (settle + scored) is refused before it starts. 1000 covers periods up to about 30 ms.'
 'sweep.snr_port_db', 'SNR list', 'The sweep''s SNR values (dB), separated by commas: per port or at an isotropic antenna, as chosen in Setup > Power.'
 'sweep.jnr_port_db', 'JNR list', 'The sweep''s JNR values (dB), separated by commas: per port or at an isotropic antenna, as chosen in Setup > Power.'
 'sweep.loading', 'loading per cell', 'as in Setup (fixed): max SINR''s loading as Setup > Methods sets it (a value, or the rule at the SNR top), the same in every cell, as a deployment would. rule at each SNR (rule): the rule at each cell''s own SNR, as if the SNR were known. The line below gives L.'
 'jammer_map.theta_deg', 'jammer theta range', 'The jammer''s theta range on the map: min, max (deg, 0 to 180).'
 'jammer_map.phi_deg', 'jammer phi range', 'The jammer''s phi range on the map: min, max (deg; at most 360 apart, and min + 360 is min again).'
 'jammer_map.step_deg', 'step', 'One jammer direction every step, in theta and in phi (deg). Halving it makes about four times the directions.'
 'jammer_map.snr_db', 'SNR', 'The map''s signal-to-noise ratio (dB): per port or at an isotropic antenna, as chosen above.'
 'jammer_map.jnr_db', 'JNR', 'The map''s jammer-to-noise ratio (dB): per port or at an isotropic antenna, as chosen above.'
 'sweep.workers', 'workers', '0: a plain loop. More: a pool of workers (Parallel Computing Toolbox), 20 s or more to start. The same numbers either way.'
 'advanced.forgetting_lambda', 'lambda', 'Both methods'' memory: about 1/(1 - lambda) packets. Validated: 0.9.'
 'advanced.block_us', 'block', ['Gap MVDR''s detector block (us): a whole number of samples at the link''s sample ' ...
    'rate; 4 us = 80 samples at 20 MS/s, one Wi-Fi symbol. Validated: 4.']
 'advanced.quiet_threshold_db', 'quiet threshold', 'A block is quiet within this of the quietest (dB). Validated: 3.'
 'advanced.gap_mvdr_loading', 'gap MVDR loading', 'Gap MVDR''s diagonal loading, in noise-floor units. Validated: 1.'
 'advanced.f1_threshold_db', 'T1', 'The per-packet check''s threshold (dB, per block): above it the packet uses max SINR''s weights. Validated: 2.'
 };
k = find(strcmp(FIELDS(:, 1), key), 1);
if ~isempty(k)
    name = FIELDS{k, 2};
    tip = FIELDS{k, 3};
    return
end
tokens = regexp(key, '^(arrays|geometry\.pairs)\[(\d+)\]\.?(\w*)', 'tokens', 'once');
if ~isempty(tokens)
    if strcmp(tokens{1}, 'arrays')
        name = strtrim(sprintf('array %s %s', tokens{2}, strrep(tokens{3}, '_', ' ')));
    else
        name = sprintf('pair %s', tokens{2});
    end
else
    parts = strsplit(key, '.');
    name = strrep(parts{end}, '_', ' ');
end
tip = '';
end

function presets = jammer_presets()
% The jammer settings the studies measured: {item text, jammer keys}.
continuous = struct('period_us', [], 'duty', [], 'phase_us', [], 'on_us', 0, 'off_us', []);
blank = struct('spectrum', '', 'cw_offset_mhz', [], 'band_mhz', [], 'chirp_width_mhz', [], 'chirp_period_us', []);
cw = merge(blank, struct('spectrum', 'cw', 'cw_offset_mhz', 3.28125));
partial = merge(blank, struct('spectrum', 'partial_band', 'band_mhz', [-2.5, 2.5]));
barrage = merge(blank, struct('spectrum', 'barrage'));
chirp = merge(blank, struct('spectrum', 'chirp', 'chirp_width_mhz', 20, 'chirp_period_us', 9));
pulsed = @(period, duty) struct('period_us', period, 'duty', duty, 'phase_us', 'random', 'on_us', 0, 'off_us', []);
presets = {
    'CW tone at +3.28 MHz, continuous', merge(cw, continuous)
    'Partial band -2.5 to 2.5 MHz, continuous', merge(partial, continuous)
    'Barrage (the whole channel), continuous', merge(barrage, continuous)
    'Chirp: 20 MHz in 9 us, over and over (typical)', merge(chirp, continuous)
    'CW pulses: 8 us period, duty 0.5', merge(cw, pulsed(8, 0.5))
    'CW pulses locked to the packets: 104 us, duty 0.5 (a known limit)', merge(cw, pulsed(104, 0.5))
    'CW pulses: 10 ms period, duty 0.1', merge(cw, pulsed(10000, 0.1))
    };
end

function s = merge(a, b)
s = a;
for f = fieldnames(b).'
    s.(f{1}) = b.(f{1});
end
end

function text = jammer_summary(j)
% The jammer in one line.
switch j.spectrum
    case 'cw'
        text = sprintf('CW at %+g MHz', j.cw_offset_mhz);
    case 'partial_band'
        text = sprintf('partial band %g to %g MHz', j.band_mhz(1), j.band_mhz(2));
    case 'chirp'
        text = sprintf('chirp, %g MHz in %g us', j.chirp_width_mhz, j.chirp_period_us);
    otherwise
        text = 'barrage (the whole channel)';
end
if isempty(j.period_us)
    text = [text, ', continuous'];
else
    text = sprintf('%s, pulsed: period %g us, duty %g, first pulse %s', text, j.period_us, j.duty, to_text(j.phase_us));
end
if ~isempty(j.on_us) && j.on_us > 0
    text = sprintf('%s; on at %g us', text, j.on_us);
end
if ~isempty(j.off_us)
    text = sprintf('%s; off at %g us', text, j.off_us);
end
end
