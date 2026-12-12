classdef ManualWeightsTuner < handle
% ══════════════════════════════════════════════════════════════════
% MANUALWEIGHTSTUNER
% Interactive MATLAB uifigure UI for manual antenna array weight tuning
% with live 2-D radiation pattern heatmap and metric feedback.
%
% MATLAB port of scripts/manual_weights.py (Python / tkinter).
% Reuses all compute functions from MATLAB/ unchanged.
%
% Usage:
%   tuner = ManualWeightsTuner('config.yaml');
%   tuner.run();   % blocks until the window is closed
%
% Part of: Antenna Array Pattern Optimization Tool.
% ══════════════════════════════════════════════════════════════════

    % ── CONSTANTS ─────────────────────────────────────────────────
    properties (Constant, Access = private)
        DYNAMIC_RANGE_DB     = 40
        LOG10_EPSILON        = 1e-30
        AMP_SLIDER_MIN       = 0.0
        AMP_SLIDER_MAX       = 2.0
        AMP_DB_FLOOR         = -60.0  % dB entries at/below this set the amplitude to 0 (off)
        AMP_DB_SLIDER_MIN    = -40.0  % dB slider lower end (|w| = 0.01)
        AMP_UNIT_LINEAR      = 'linear'
        AMP_UNIT_DB          = 'dB'
        GAIN_DIRECTIVITY     = 'directivity'   % absolute readouts show directivity D
        GAIN_EFFECTIVE       = 'effective'     % ... or D * eta_scan * eta_rad (WP9)
        PHASE_SLIDER_MIN_DEG = -180.0
        PHASE_SLIDER_MAX_DEG =  180.0
        INITIAL_AMPLITUDE    = 1.0
        INITIAL_PHASE_DEG    = 0.0
        DEFAULT_DBI_MIN      = -30.0
        DEFAULT_DBI_MAX      =  10.0
        POLARIZATION_TOTAL   = 'total'
        DISPLAY_RELATIVE     = 'relative'
        DISPLAY_ABSOLUTE     = 'absolute'
        DIRECTIVE_ROW_HEIGHT = 30    % pixels per directive table row
        WEIGHTS_PANEL_HEIGHT = 260   % visible height of scrollable weights area (px)
        RIGHT_PANEL_WIDTH    = 530   % right-column width (px)
        MAIN_TEXT_WRAP_PX    = 680   % wrap width of long labels in the left-column tabs (px)
        % S-Parameters controls row: Element: | element | span | lower | |S| axis: |
        % mode | min | to | max | Pop out (px). Wider than the tab -> it scrolls.
        SP_CONTROL_WIDTHS    = {50, 66, 106, 118, 50, 80, 46, 14, 46, 60}
        SCROLLBAR_ROOM_PX    = 20    % extra row height while a row scrolls sideways
        FIG_WIDTH            = 1440  % initial figure width  (px)
        FIG_HEIGHT           = 900   % initial figure height (px)
    end

    % ── PUBLIC PROPERTIES ─────────────────────────────────────────
    properties (Access = public)
        % Set by on_load_config; consumed by the entry-point loop.
        next_config_path = []
    end

    % ── PRIVATE PROPERTIES ────────────────────────────────────────
    properties (Access = private)
        config_path_str
        config
        theta_deg
        phi_deg
        n_elements
        element_pattern_stacks
        polarization_options
        weights_complex
        model_name
        patterns_dir         % resolved element-pattern folder
        element_ports        % (N x 1) [N] index from each file name = CST port number
        pattern_format       % 'txt' | 'ffs'
        pattern_frequency_hz % scalar (NaN for .txt: not stated in the export)
        element_power_w      % (N x 3) [radiated accepted stimulated] W (.ffs only; NaN for .txt)
        sparams              % [] or load_array_sparams struct (S in element order, S0 at f0)
        sparams_message      % one-line state of the S-parameter features, for the UI
        sparams_error_text   % full reason when the S-parameter features are disabled ('' otherwise)
        scan_result          % [] or scan_metrics struct for the current weights
        scan_vswr_threshold  % mismatch-flag threshold (from config, editable in the tab)
        scan_min_port_frac   % drive-power floor for the flag, 0..1 (idem)
        gain_mode            % GAIN_DIRECTIVITY | GAIN_EFFECTIVE (display only; optimizer untouched)
        gain_toggle_btn
        beam_theta_phi_deg   % [theta phi] of the current global peak (sweep marker)
        last_sweep           % [] or scan_sweep struct of the last sweep run

        active_polarization
        display_mode
        dbi_grid
        last_display_grid
        directive_data
        directive_widget_rows
        syncing_weight_display

        fig
        source_label
        pol_dropdown
        disp_dropdown
        dbi_min_field
        dbi_max_field

        ax
        heatmap_surf
        cbar
        hover_text_h

        status_label

        amp_fields
        amp_sliders
        phase_fields
        phase_sliders
        amp_unit            % AMP_UNIT_LINEAR | AMP_UNIT_DB (display/entry only)
        amp_unit_btn
        amp_header_label

        directives_inner_grid

        label_cost
        label_peak
        label_peak_angle
        label_hpbw

        % S-Parameters tab widgets (empty when no S-parameters are loaded)
        sp_elem_dropdown
        sp_lower_dropdown
        sp_span_dropdown
        sp_ax_mag
        sp_ax_lower
        sp_readout_label
        sp_ymode_dropdown    % 'auto' | 'fixed' |S| axis limits (item 6)
        sp_ymin_field
        sp_ymax_field
        sp_freq_slider       % frequency of the |S| matrix image (MHz)
        sp_freq_label
        sp_f0_btn
        sp_hover_label       % value of the matrix cell under the mouse
        sp_matrix_freq_hz    % frequency the matrix image shows (f0 or a file sample)
        sp_span_mhz          % [low high] frequency span of the plots (MHz)

        % Left-column tabs
        main_tabgroup
        colorbar_meaning = ''  % what the pattern colours mean (shown in the axes title)
        sp_grid              % S-Parameters tab grid
        sp_controls_grid     % scrollable controls row of the S-Parameters tab
        pattern_tab
        sparams_tab

        % Scan Parameters tab widgets (empty when no S-parameters are loaded)
        sc_table
        sc_eta_label
        sc_rad_label
        sc_offset_label
        sc_flag_label
        sc_worst_label
        sc_corporate_label
        sc_vswr_field
        sc_floor_field

        % Optimization tab widgets
        opt_max_iter_field
        opt_cost_tol_field
        opt_grad_tol_field
        opt_n_restarts_field
        opt_amp_min_field
        opt_amp_max_field
        opt_amp_unbounded_check
        opt_phase_only_check
        opt_amplitude_only_check
        opt_use_uniform_check
        opt_use_single_check
        opt_run_btn
        opt_status_label
    end

    % ══════════════════════════════════════════════════════════════
    % PUBLIC METHODS
    % ══════════════════════════════════════════════════════════════
    methods (Access = public)

        function obj = ManualWeightsTuner(config_path)
        % Constructor: load config + element patterns, build UI, initial render.
            utils_dir = fileparts(mfilename('fullpath'));
            if ~contains(path, utils_dir, 'IgnoreCase', true)
                addpath(utils_dir);
            end

            obj.config_path_str = char(config_path);
            obj.config          = read_config_yaml(obj.config_path_str);
            obj.validate_config();

            patterns_dir = obj.config.element_patterns_dir;
            if ~isfolder(patterns_dir)
                repo_root    = fileparts(fileparts(utils_dir));
                patterns_dir = fullfile(repo_root, patterns_dir);
            end
            patterns = load_element_patterns(patterns_dir);

            obj.theta_deg  = patterns(1).theta_deg(:);
            obj.phi_deg    = patterns(1).phi_deg(:);
            obj.n_elements = numel(patterns);
            obj.model_name = ManualWeightsTuner.dir_basename(patterns_dir);
            obj.patterns_dir         = patterns_dir;
            obj.element_ports        = [patterns.element_index].';
            obj.pattern_format       = patterns(1).file_format;
            obj.pattern_frequency_hz = patterns(1).frequency_hz;
            obj.element_power_w      = [[patterns.power_radiated_w].', ...
                                        [patterns.power_accepted_w].', ...
                                        [patterns.power_stimulated_w].'];
            sparams_error = obj.load_sparams();

            component_names = sort(fieldnames(patterns(1).components));
            obj.element_pattern_stacks = struct();
            for k = 1:numel(component_names)
                obj.element_pattern_stacks.(component_names{k}) = stack_component(patterns, component_names{k});
            end
            obj.polarization_options = [component_names(:); {ManualWeightsTuner.POLARIZATION_TOTAL}];

            obj.weights_complex        = ones(obj.n_elements, 1, 'like', 1 + 0i);
            obj.active_polarization    = ManualWeightsTuner.POLARIZATION_TOTAL;
            obj.display_mode           = ManualWeightsTuner.DISPLAY_ABSOLUTE;
            obj.directive_data         = {};
            obj.directive_widget_rows  = {};
            obj.syncing_weight_display = false;
            obj.amp_fields             = cell(1, obj.n_elements);
            obj.amp_sliders            = cell(1, obj.n_elements);
            obj.phase_fields           = cell(1, obj.n_elements);
            obj.phase_sliders          = cell(1, obj.n_elements);
            obj.amp_unit               = ManualWeightsTuner.AMP_UNIT_LINEAR;
            obj.last_display_grid      = [];
            obj.dbi_grid               = [];
            obj.scan_result            = [];
            obj.gain_mode              = ManualWeightsTuner.GAIN_DIRECTIVITY;
            if ~isempty(obj.sparams)
                obj.scan_vswr_threshold = obj.sparams.cfg.vswr_flag_threshold;
                obj.scan_min_port_frac  = obj.sparams.cfg.flag_min_port_power_frac;
            end

            obj.build_ui();

            directives_cfg = {};
            if isfield(obj.config, 'directives')
                directives_cfg = obj.config.directives;
            end
            for k = 1:numel(directives_cfg)
                obj.add_directive_row(directives_cfg{k});
            end

            % Calls on_display_mode_change (not recompute_and_redraw directly) so the
            % colorbar label/ticks are correctly initialized for the default
            % absolute-display mode before the first render.
            obj.on_display_mode_change();
            obj.set_status(sprintf('%d elements loaded  %s  %d directives active  %s  %s', ...
                obj.n_elements, char(183), numel(obj.directive_data), char(183), obj.sparams_message));
            if ~isempty(sparams_error)
                uialert(obj.fig, sparams_error, 'S-parameters disabled', 'Icon', 'warning');
            end
        end

        function run(obj)
        % Block until the figure window is closed.
            if isvalid(obj.fig)
                uiwait(obj.fig);
            end
        end

    end

    % ══════════════════════════════════════════════════════════════
    % HIDDEN: TEST ACCESS (used by MATLAB/tests/test_manual_tuner.m only)
    % ══════════════════════════════════════════════════════════════
    methods (Hidden)

        function s = test_access(obj)
        % Snapshot of internal state + widget handles so headless tests can
        % drive the real callbacks and check the result. Not part of the UI API.
            s = struct();
            s.fig             = obj.fig;
            s.weights_complex = obj.weights_complex;
            s.dbi_grid        = obj.dbi_grid;
            s.amp_unit        = obj.amp_unit;
            s.amp_fields      = obj.amp_fields;
            s.amp_sliders     = obj.amp_sliders;
            s.phase_fields    = obj.phase_fields;
            s.amp_unit_btn    = obj.amp_unit_btn;
            s.amp_header      = obj.amp_header_label;
            s.status_text     = obj.status_label.Text;
            s.element_ports        = obj.element_ports;
            s.pattern_format       = obj.pattern_format;
            s.pattern_frequency_hz = obj.pattern_frequency_hz;
            s.element_power_w      = obj.element_power_w;
            s.polarization_options = obj.polarization_options;
            s.sparams              = obj.sparams;
            s.sparams_message      = obj.sparams_message;
            s.sparams_error_text   = obj.sparams_error_text;
            s.sp_elem_dropdown     = obj.sp_elem_dropdown;
            s.sp_lower_dropdown    = obj.sp_lower_dropdown;
            s.sp_span_dropdown     = obj.sp_span_dropdown;
            s.sp_ax_mag            = obj.sp_ax_mag;
            s.sp_ax_lower          = obj.sp_ax_lower;
            s.sp_readout_label     = obj.sp_readout_label;
            s.sp_ymode_dropdown    = obj.sp_ymode_dropdown;
            s.sp_ymin_field        = obj.sp_ymin_field;
            s.sp_ymax_field        = obj.sp_ymax_field;
            s.sp_freq_slider       = obj.sp_freq_slider;
            s.sp_freq_label        = obj.sp_freq_label;
            s.sp_f0_btn            = obj.sp_f0_btn;
            s.sp_hover_label       = obj.sp_hover_label;
            s.sp_matrix_freq_hz    = obj.sp_matrix_freq_hz;
            s.main_tabgroup        = obj.main_tabgroup;
            s.pattern_tab          = obj.pattern_tab;
            s.sparams_tab          = obj.sparams_tab;
            s.scan_result          = obj.scan_result;
            s.gain_mode            = obj.gain_mode;
            s.gain_toggle_btn      = obj.gain_toggle_btn;
            s.last_display_grid    = obj.last_display_grid;
            s.cbar_label           = obj.colorbar_meaning;
            s.cbar_unit            = obj.cbar.Title.String;
            s.pattern_title        = obj.ax.Title.String;
            s.sp_grid              = obj.sp_grid;
            s.sp_controls_grid     = obj.sp_controls_grid;
            s.label_peak           = obj.label_peak.Text;
            s.directive_metric_texts = cellfun(@(r) r.metric_lbl.Text, obj.directive_widget_rows, 'UniformOutput', false);
            s.sc_table             = obj.sc_table;
            s.sc_eta_label         = obj.sc_eta_label;
            s.sc_rad_label         = obj.sc_rad_label;
            s.sc_offset_label      = obj.sc_offset_label;
            s.sc_flag_label        = obj.sc_flag_label;
            s.sc_worst_label       = obj.sc_worst_label;
            s.sc_corporate_label   = obj.sc_corporate_label;
            s.sc_vswr_field        = obj.sc_vswr_field;
            s.sc_floor_field       = obj.sc_floor_field;
            s.last_sweep           = obj.last_sweep;
            s.beam_theta_phi_deg   = obj.beam_theta_phi_deg;
        end

        function export_scan_report(obj, filepath)
        % Write the scan report for the current weights at f0 as CSV: '#' header
        % lines with the summary, then one row per element. Raw values (no
        % display offsets).
            m = obj.scan_result;
            if isempty(m)
                error('ManualWeightsTuner:NoScan', 'No scan result to export (no S-parameters, or all weights zero).');
            end
            fid = fopen(filepath, 'w');
            if fid < 0
                error('ManualWeightsTuner:Export', 'Cannot write %s.', filepath);
            end
            cleaner = onCleanup(@() fclose(fid));
            s = obj.sparams;
            fprintf(fid, '# Scan report - Manual Pattern Tuner\n');
            fprintf(fid, '# model,%s\n# sparams_file,%s\n', obj.model_name, s.file);
            fprintf(fid, '# f0_hz,%.10g\n# z0_ohm,%.10g\n', s.f0_hz, s.z0_ohm);
            fprintf(fid, '# vswr_flag_threshold,%.6g\n# flag_min_port_power_frac,%.6g\n', ...
                obj.scan_vswr_threshold, obj.scan_min_port_frac);
            fprintf(fid, '# eta_scan,%.10g\n# eta_rad,%.10g\n# effective_offset_db,%.10g\n', ...
                m.eta_scan, m.eta_rad, m.effective_offset_db);
            fprintf(fid, '# flag_level,%s\n', m.flag_level);
            fprintf(fid, '# gamma_total_re,%.10g\n# gamma_total_im,%.10g\n', real(m.gamma_total), imag(m.gamma_total));
            fprintf(fid, '# common_port_match,%.10g\n# divider_absorbed_frac,%.10g\n', ...
                m.common_port_match, m.divider_absorbed);
            fprintf(fid, ['element_index,cst_port,w_abs,w_phase_deg,drive_frac,gamma_re,gamma_im,' ...
                'gamma_abs,gamma_db,gamma_phase_deg,z_re_ohm,z_im_ohm,vswr,off,low_drive,reverse_power,flagged\n']);
            w = obj.weights_complex;
            for k = 1:numel(w)
                g = m.gamma(k);
                fprintf(fid, '%d,%d,%.10g,%.10g,%.10g,%.10g,%.10g,%.10g,%.10g,%.10g,%.10g,%.10g,%.10g,%d,%d,%d,%d\n', ...
                    k - 1, obj.element_ports(k), abs(w(k)), rad2deg(angle(w(k))), m.drive_frac(k), ...
                    real(g), imag(g), abs(g), 20 * log10(abs(g)), rad2deg(angle(g)), ...
                    real(m.z_active(k)), imag(m.z_active(k)), m.vswr(k), ...
                    m.is_off(k), m.low_drive(k), m.reverse_power(k), m.flagged(k));
            end
        end

        function hover_at(obj, theta_deg, phi_deg)
        % Test hook: hover readout at a given angle (no mouse in headless tests).
            obj.show_hover(phi_deg, theta_deg);
        end

        function text = hover_text(obj)
            text = obj.hover_text_h.String;
        end

        function matrix_hover_at(obj, n, m)
        % Test hook: matrix-cell readout for row n, column m (1-based elements).
            obj.show_matrix_hover(n, m);
        end

        function set_matrix_frequency_for_test(obj, freq_hz, is_final)
        % Test hook: what the frequency slider does (no mouse in headless tests).
            obj.set_matrix_frequency(freq_hz, is_final);
        end

    end

    % ══════════════════════════════════════════════════════════════
    % PRIVATE: UI BUILDERS
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function build_ui(obj)
        % Assemble top-level figure: toolbar row + content (heatmap | controls).
        %
        % KEY LAYOUT RULE: panels that must fill their grid cell must be direct
        % children of a uigridlayout — never children of a plain uipanel — so the
        % grid layout manager can size them. All top-level panels therefore go
        % directly into the appropriate uigridlayout here.
            [~, cfg_name, cfg_ext] = fileparts(obj.config_path_str);
            obj.fig = uifigure( ...
                'Name',            sprintf('Manual Pattern Tuner %s %s', char(8212), [cfg_name cfg_ext]), ...
                'Position',        [80 60 ManualWeightsTuner.FIG_WIDTH ManualWeightsTuner.FIG_HEIGHT], ...
                'Resize',          'on', ...
                'CloseRequestFcn', @(~,~) obj.on_close());
            apply_app_icon(obj.fig);

            % Top-level 2-row grid: [toolbar (fixed); content (fills)].
            top_grid = uigridlayout(obj.fig, [2, 1]);
            top_grid.RowHeight   = {96, '1x'};
            top_grid.ColumnWidth = {'1x'};
            top_grid.Padding     = [0 0 0 0];
            top_grid.RowSpacing  = 0;

            % ── Toolbar ───────────────────────────────────────────
            toolbar_panel = uipanel(top_grid, 'BorderType', 'line');
            toolbar_panel.Layout.Row    = 1;
            toolbar_panel.Layout.Column = 1;
            obj.build_toolbar(toolbar_panel);

            % ── Content: 2-column grid (heatmap | right controls) ──
            % The heatmap panel (build_pattern_panel) and the right-column grid are
            % BOTH direct children of content_grid so the grid manager fills them.
            content_grid = uigridlayout(top_grid, [1, 2]);
            content_grid.Layout.Row    = 2;
            content_grid.Layout.Column = 1;
            content_grid.ColumnWidth   = {'1x', ManualWeightsTuner.RIGHT_PANEL_WIDTH};
            content_grid.Padding       = [4 4 4 4];
            content_grid.ColumnSpacing = 6;

            % Left column: tab group (pattern | S-parameters | scan parameters) above
            % the status bar, which stays visible on every tab.
            left_grid = uigridlayout(content_grid, [2, 1]);
            left_grid.Layout.Row    = 1;
            left_grid.Layout.Column = 1;
            left_grid.RowHeight     = {'1x', 24};
            left_grid.ColumnWidth   = {'1x'};
            left_grid.Padding       = [0 0 0 0];
            left_grid.RowSpacing    = 2;

            obj.main_tabgroup = uitabgroup(left_grid);
            obj.main_tabgroup.Layout.Row    = 1;
            obj.main_tabgroup.Layout.Column = 1;
            obj.pattern_tab = uitab(obj.main_tabgroup, 'Title', '2-D Radiation Pattern');
            obj.build_pattern_panel(obj.pattern_tab);
            obj.sparams_tab = uitab(obj.main_tabgroup, 'Title', 'S-Parameters');
            obj.build_sparams_panel(obj.sparams_tab);
            tab_scan = uitab(obj.main_tabgroup, 'Title', 'Scan Parameters');
            obj.build_scan_panel(tab_scan);

            obj.status_label = uilabel(left_grid, ...
                'Text',                '', ...
                'FontSize',            10, ...
                'HorizontalAlignment', 'left');
            obj.status_label.Layout.Row    = 2;
            obj.status_label.Layout.Column = 1;

            % Right column: 2-row grid directly in content_grid.
            right_grid = uigridlayout(content_grid, [2, 1]);
            right_grid.Layout.Row    = 1;
            right_grid.Layout.Column = 2;
            right_grid.RowHeight     = {ManualWeightsTuner.WEIGHTS_PANEL_HEIGHT + 74, '1x'};
            right_grid.ColumnWidth   = {'1x'};
            right_grid.Padding       = [0 0 0 0];
            right_grid.RowSpacing    = 4;

            obj.build_weights_panel(right_grid);

            % Tab group: "Directives" | "Optimization" (run optimizer) | "Metrics"
            tabgroup = uitabgroup(right_grid);
            tabgroup.Layout.Row    = 2;
            tabgroup.Layout.Column = 1;

            tab_directives = uitab(tabgroup, 'Title', 'Directives');
            obj.build_directives_panel(tab_directives);

            tab_optimization = uitab(tabgroup, 'Title', 'Optimization');
            obj.build_optimization_panel(tab_optimization);

            tab_metrics = uitab(tabgroup, 'Title', 'Metrics');
            obj.build_metrics_panel(tab_metrics);
        end

        % ── BUILD S-PARAMETERS PANEL ──────────────────────────────

        function build_sparams_panel(obj, parent)
        % Element picker + |S| / phase-or-matrix plots + f0 readout (WP6).
        % Without valid S-parameters the tab only explains why.
            if isempty(obj.sparams)
                if isempty(obj.sparams_error_text)
                    message = ['No S-parameter file (*.sNp) in the data folder. ' ...
                        'Put the Touchstone export of the same CST model next to the ' ...
                        'element patterns to enable the S-parameter and scan-parameter views.'];
                else
                    message = ['S-parameter features are disabled: ' obj.sparams_error_text];
                end
                g = uigridlayout(parent, [1, 1]);
                g.Padding = [10 10 10 10];
                uilabel(g, 'Text', local_word_wrap(message, ManualWeightsTuner.MAIN_TEXT_WRAP_PX, 11), ...
                    'FontSize', 11, 'VerticalAlignment', 'top');
                return;
            end

            g = uigridlayout(parent, [5, 1]);
            g.RowHeight   = {24, '1x', '1x', 30, 34};
            g.ColumnWidth = {'1x'};
            g.Padding     = [4 4 4 4];
            g.RowSpacing  = 2;
            obj.sp_grid = g;

            % ── element | span | lower plot | y-axis limits | pop out ──
            % Fixed widths; the row scrolls sideways when the tab is narrower
            % (on_sparams_tab_resize makes room for the scroll bar).
            controls = uigridlayout(g, [1, 10]);
            controls.Layout.Row = 1;
            controls.ColumnWidth = ManualWeightsTuner.SP_CONTROL_WIDTHS;
            controls.RowHeight = {24};   % fixed: a stretched row would also scroll vertically
            controls.Padding = [0 0 0 0];
            controls.ColumnSpacing = 4;
            controls.Scrollable = 'on';   % [MATLAB] uigridlayout Scrollable: R2020a+
            obj.sp_controls_grid = controls;
            uilabel(controls, 'Text', 'Element:', 'FontSize', 10, 'HorizontalAlignment', 'right');
            items = cell(1, obj.n_elements);
            for n = 1:obj.n_elements
                items{n} = sprintf('%d [%d]', n - 1, obj.element_ports(n));
            end
            obj.sp_elem_dropdown = uidropdown(controls, 'Items', items, ...
                'ItemsData', 1:obj.n_elements, 'Value', 1, 'FontSize', 10, ...
                'ValueChangedFcn', @(~,~) obj.refresh_sparams_plots());
            obj.sp_span_dropdown = uidropdown(controls, ...
                'Items', {sprintf('Span: f0 %s 10%%', char(177)), 'Span: full band'}, ...
                'ItemsData', {'near', 'full'}, 'Value', 'near', 'FontSize', 10, ...
                'ValueChangedFcn', @(~,~) obj.refresh_sparams_plots());
            obj.sp_span_dropdown.Layout.Column = 3;
            obj.sp_lower_dropdown = uidropdown(controls, ...
                'Items', {'Lower: phase', 'Lower: |S| matrix'}, ...
                'ItemsData', {'phase', 'matrix'}, 'Value', 'phase', 'FontSize', 10, ...
                'ValueChangedFcn', @(~,~) obj.refresh_sparams_plots());
            obj.sp_lower_dropdown.Layout.Column = 4;
            lbl_y = uilabel(controls, 'Text', '|S| axis:', 'FontSize', 10, 'HorizontalAlignment', 'right');
            lbl_y.Layout.Column = 5;
            obj.sp_ymode_dropdown = uidropdown(controls, ...
                'Items', {'auto', 'fixed (dB)'}, 'ItemsData', {'auto', 'fixed'}, 'Value', 'auto', ...
                'FontSize', 10, 'Tooltip', local_word_wrap(['auto: rescale for each element. ' ...
                'fixed: keep the dB limits typed here for every element, so ports compare at a ' ...
                'glance; the limits also set the matrix colour scale.'], 380, 10), ...
                'ValueChangedFcn', @(~,~) obj.on_sparams_ymode_change());
            obj.sp_ymode_dropdown.Layout.Column = 6;
            obj.sp_ymin_field = uieditfield(controls, 'numeric', 'Value', -40, 'FontSize', 10, ...
                'ValueDisplayFormat', '%.0f', 'Enable', 'off', 'Tooltip', 'Lower |S| limit (dB)', ...
                'ValueChangedFcn', @(src, event) obj.on_sparams_ylimit_change(src, event));
            obj.sp_ymin_field.Layout.Column = 7;
            lbl_to = uilabel(controls, 'Text', 'to', 'FontSize', 10, 'HorizontalAlignment', 'center');
            lbl_to.Layout.Column = 8;
            obj.sp_ymax_field = uieditfield(controls, 'numeric', 'Value', 0, 'FontSize', 10, ...
                'ValueDisplayFormat', '%.0f', 'Enable', 'off', 'Tooltip', 'Upper |S| limit (dB)', ...
                'ValueChangedFcn', @(src, event) obj.on_sparams_ylimit_change(src, event));
            obj.sp_ymax_field.Layout.Column = 9;
            btn_pop = uibutton(controls, 'Text', 'Pop out', 'FontSize', 10, ...
                'Tooltip', 'Open these plots in a separate window (a snapshot of the current view)', ...
                'ButtonPushedFcn', @(~,~) obj.on_sparams_pop_out());
            btn_pop.Layout.Column = 10;

            obj.sp_ax_mag = uiaxes(g);
            obj.sp_ax_mag.Layout.Row = 2;
            obj.sp_ax_mag.FontSize = 9;
            obj.sp_ax_lower = uiaxes(g);
            obj.sp_ax_lower.Layout.Row = 3;
            obj.sp_ax_lower.FontSize = 9;

            % ── matrix frequency | set to f0 | hover readout ──
            freq_row = uigridlayout(g, [1, 5]);
            freq_row.Layout.Row = 4;
            freq_row.ColumnWidth = {64, '1x', 92, 68, '1.6x'};   % slider and readout share the rest
            freq_row.Padding = [0 0 0 0];
            freq_row.ColumnSpacing = 6;
            uilabel(freq_row, 'Text', 'Matrix at:', 'FontSize', 10, 'HorizontalAlignment', 'right');
            f0_mhz = obj.sparams.f0_hz / 1e6;
            obj.sp_matrix_freq_hz = obj.sparams.f0_hz;
            obj.sp_freq_slider = uislider(freq_row, 'Limits', f0_mhz * [0.9 1.1], 'Value', f0_mhz, ...
                'MajorTicks', [], 'MinorTicks', [], 'FontSize', 9, ...
                'Tooltip', 'Frequency of the |S| matrix (snaps to the file samples and to f0)', ...
                'ValueChangingFcn', @(~, event) obj.set_matrix_frequency(event.Value * 1e6, false), ...
                'ValueChangedFcn', @(src, ~) obj.set_matrix_frequency(src.Value * 1e6, true));
            obj.sp_freq_label = uilabel(freq_row, 'Text', '', 'FontSize', 10);
            obj.sp_f0_btn = uibutton(freq_row, 'Text', 'Set to f0', 'FontSize', 10, ...
                'Tooltip', sprintf('Back to the pattern frequency f0 = %.6g MHz', f0_mhz), ...
                'ButtonPushedFcn', @(~,~) obj.set_matrix_frequency(obj.sparams.f0_hz, true));
            obj.sp_hover_label = uilabel(freq_row, 'Text', '', 'FontSize', 10, 'FontWeight', 'bold');

            obj.sp_readout_label = uilabel(g, 'Text', '', 'FontSize', 9, ...
                'VerticalAlignment', 'top');
            obj.sp_readout_label.Layout.Row = 5;

            % [MATLAB] uitab SizeChangedFcn needs AutoResizeChildren off; the grid
            % still fills the tab.
            parent.AutoResizeChildren = 'off';
            parent.SizeChangedFcn = @(~,~) obj.on_sparams_tab_resize();

            obj.refresh_sparams_plots();
            obj.on_sparams_tab_resize();
        end

        % ── BUILD SCAN PARAMETERS PANEL ───────────────────────────

        function build_scan_panel(obj, parent)
        % Live scan reflection / impedance / efficiency / mismatch flag for the
        % current weights at f0 (WP7). Equations and corrections:
        % docs/Optimizer/scan_parameters_equations.md.
            if isempty(obj.sparams)
                g = uigridlayout(parent, [1, 1]);
                g.Padding = [10 10 10 10];
                uilabel(g, 'Text', local_word_wrap(['Scan parameters need the S-parameter file ' ...
                    'of the same model; see the S-Parameters tab.'], ...
                    ManualWeightsTuner.MAIN_TEXT_WRAP_PX, 11), ...
                    'FontSize', 11, 'VerticalAlignment', 'top');
                return;
            end
            eta = char(951);  gam = char(915);

            g = uigridlayout(parent, [4, 1]);
            g.RowHeight   = {66, 24, '1x', 30};
            g.ColumnWidth = {'1x'};
            g.Padding     = [4 4 4 4];
            g.RowSpacing  = 3;

            % ── summary ──
            summary = uigridlayout(g, [4, 4]);
            summary.Layout.Row  = 1;
            summary.ColumnWidth = {78, 150, 64, '1x'};
            summary.RowHeight   = repmat({15}, 1, 4);
            summary.Padding     = [0 0 0 0];
            summary.RowSpacing  = 1;
            summary.ColumnSpacing = 4;
            % (row, column, title) of each value label; the last three span columns 2-4.
            layout = {1, 2, [eta '_scan:']; 1, 4, [eta '_rad:']; 2, 2, 'Gain offset:'; ...
                      3, 2, 'Flag:'; 4, 2, 'Worst port:'};
            values = cell(1, 5);
            for r = 1:5
                tl = uilabel(summary, 'Text', layout{r, 3}, 'FontSize', 10, 'HorizontalAlignment', 'right');
                tl.Layout.Row = layout{r, 1};  tl.Layout.Column = layout{r, 2} - 1;
                values{r} = uilabel(summary, 'Text', char(8212), 'FontSize', 10);
                values{r}.Layout.Row = layout{r, 1};
                if r <= 2
                    values{r}.Layout.Column = layout{r, 2};
                else
                    values{r}.Layout.Column = [2 4];
                end
            end
            [obj.sc_eta_label, obj.sc_rad_label, obj.sc_offset_label, obj.sc_flag_label, obj.sc_worst_label] = values{:};
            obj.sc_flag_label.FontWeight = 'bold';
            obj.sc_eta_label.Tooltip = local_word_wrap([eta '_scan = 1 ' char(8722) ' ||S w||' char(178) ...
                ' / ||w||' char(178) ': share of the incident power that is not reflected or ' ...
                'coupled back out of the ports (lost in the source/circulator loads).'], 380, 10);
            obj.sc_flag_label.Tooltip = local_word_wrap(['A driven port is flagged when |' gam '| reaches ' ...
                'the VSWR threshold (|' gam '| > 1 = reverse power flow). Ports below the drive-power ' ...
                'floor are shown but do not raise the flag: amber means only such ports reach it.'], 380, 10);

            % ── thresholds + export ──
            controls = uigridlayout(g, [1, 7]);
            controls.Layout.Row = 2;
            controls.ColumnWidth = {82, 50, 82, 50, '1x', 96, 112};
            controls.Padding = [0 0 0 0];
            controls.ColumnSpacing = 4;
            uilabel(controls, 'Text', ['Flag at VSWR ' char(8805)], 'FontSize', 10, ...
                'HorizontalAlignment', 'right');
            obj.sc_vswr_field = uieditfield(controls, 'numeric', 'Value', obj.scan_vswr_threshold, ...
                'Limits', [1 Inf], 'LowerLimitInclusive', 'off', 'FontSize', 10, ...
                'ValueDisplayFormat', '%.2f', ...
                'ValueChangedFcn', @(~,~) obj.on_scan_threshold_change());
            uilabel(controls, 'Text', 'min drive (%)', 'FontSize', 10, 'HorizontalAlignment', 'right');
            obj.sc_floor_field = uieditfield(controls, 'numeric', 'Value', 100 * obj.scan_min_port_frac, ...
                'Limits', [0 100], 'FontSize', 10, 'ValueDisplayFormat', '%.2f', ...
                'Tooltip', 'Ports carrying less than this share of the drive power do not raise the flag.', ...
                'ValueChangedFcn', @(~,~) obj.on_scan_threshold_change());
            btn_sweep = uibutton(controls, 'Text', ['Scan sweep' char(8230)], 'FontSize', 10, ...
                'Tooltip', local_word_wrap(['Steer the beam over the (' char(952) '0, ' char(966) ...
                '0) grid of the config sparams.sweep_* keys with the current amplitude taper and ' ...
                'phase-only steering, and map the worst VSWR and ' char(951) '_scan: scan-blindness assessment.'], 380, 10), ...
                'ButtonPushedFcn', @(~,~) obj.on_scan_sweep());
            btn_sweep.Layout.Column = 6;
            btn_export = uibutton(controls, 'Text', 'Export report (CSV)', 'FontSize', 10, ...
                'ButtonPushedFcn', @(~,~) obj.on_scan_export());
            btn_export.Layout.Column = 7;

            % ── per-element table ──
            obj.sc_table = uitable(g, 'FontSize', 10, 'RowName', {});
            obj.sc_table.Layout.Row = 3;
            % [MATLAB] '|' in uitable ColumnName is a line break: no |x| in headers.
            obj.sc_table.ColumnName = {'Elem', 'Amp', [char(8736) 'w' char(176)], 'Drive%', ...
                [gam ' dB'], [gam ' mag'], [char(8736) gam char(176)], ['Z (' char(937) ')'], 'VSWR'};
            obj.sc_table.ColumnWidth = {54, 50, 50, 56, 56, 54, 50, 112, 64};   % fits a ~600 px tab
            table_tip = local_word_wrap([gam ' = (S w)_n / w_n and Z = Z0 (1+' gam ')/(1' char(8722) gam ...
                ') with every port driven by the current weights at f0. Red: reaches the flag threshold. ' ...
                'Grey: below the drive floor. "reverse": |' gam '| > 1, the port delivers power back ' ...
                'to its source (VSWR undefined). Off ports show the power their load receives.'], 420, 10);
            if isprop(obj.sc_table, 'Tooltip')   % [MATLAB] uitable Tooltip is not in every release
                obj.sc_table.Tooltip = table_tip;
            end

            % ── corporate-feed view (guide section E, corrected) ──
            obj.sc_corporate_label = uilabel(g, 'Text', '', 'FontSize', 9, 'VerticalAlignment', 'top');
            obj.sc_corporate_label.Layout.Row = 4;
            obj.sc_corporate_label.Tooltip = local_word_wrap(['Only meaningful if one passive divider feeds ' ...
                'all ports with these weights. ' gam '_total = w' char(7488) 'S w / w' char(7468) 'w ' ...
                '(the guide''s denominator w' char(7488) 'w can be zero, erratum E1). 1' char(8722) '|' ...
                gam '_total|' char(178) ' is only the match at the common port, not an efficiency: ' ...
                'the divider absorbs the rest of the reflected power (E2). ' eta '_scan above is the ' ...
                'array figure.'], 420, 10);
        end

        % ── BUILD TOOLBAR ─────────────────────────────────────────

        function build_toolbar(obj, parent)
        % Build a 2-row toolbar:
        %   Row 1: info block | Load Config | Load Data Folder | [sep] |
        %          Display combo | dBi min/max | [sep] | Polarization combo
        %   Row 2: Uniform Weights | Load Weights CSV
        %
        % Labels intentionally have NO explicit BackgroundColor so MATLAB's
        % theme (including dark mode) renders them correctly.
            outer = uigridlayout(parent, [2, 1]);
            outer.RowHeight   = {'1x', '1x'};
            outer.ColumnWidth = {'1x'};
            outer.Padding     = [6 4 6 4];
            outer.RowSpacing  = 2;

            % ══ Row 1 ═══════════════════════════════════════════════
            tg = uigridlayout(outer, [1, 13]);
            tg.Layout.Row    = 1;
            tg.Layout.Column = 1;
            tg.ColumnWidth   = {'1x', 100, 110, 10, 60, 90, 58, 64, 58, 64, 10, 80, 110};
            tg.Padding       = [0 0 0 0];
            tg.ColumnSpacing = 2;

            % ── Info block ────────────────────────────────────────
            info_panel = uipanel(tg, 'BorderType', 'none');
            info_panel.Layout.Column = 1;
            info_grid = uigridlayout(info_panel, [2, 1]);
            info_grid.RowHeight  = {'1x', '1x'};
            info_grid.Padding    = [0 0 0 0];
            info_grid.RowSpacing = 0;

            [~, cfg_name, cfg_ext] = fileparts(obj.config_path_str);
            lbl_hdr = uilabel(info_grid, ...
                'Text',       sprintf('Config: %s  %s  Model: %s', [cfg_name cfg_ext], char(183), obj.model_name), ...
                'FontWeight', 'bold', ...
                'FontSize',   11);
            lbl_hdr.Layout.Row = 1;

            obj.source_label = uilabel(info_grid, ...
                'Text',      sprintf('  %s', fileparts(obj.config_path_str)), ...
                'FontSize',  9, ...
                'FontColor', [0.55 0.55 0.55]);
            obj.source_label.Layout.Row = 2;

            % ── Load Config button ────────────────────────────────
            btn_cfg = uibutton(tg, 'Text', 'Load Config...', ...
                'FontSize', 11, ...
                'ButtonPushedFcn', @(~,~) obj.on_load_config());
            btn_cfg.Layout.Column = 2;

            % ── Load Data Folder button ────────────────────────────
            btn_data = uibutton(tg, 'Text', 'Load Data Folder...', ...
                'FontSize', 11, ...
                'ButtonPushedFcn', @(~,~) obj.on_load_data_folder());
            btn_data.Layout.Column = 3;

            % separator (thin panel)
            mk_sep(tg, 4);

            % ── Display mode ──────────────────────────────────────
            lbl_disp = uilabel(tg, 'Text', 'Display:', 'FontSize', 11, ...
                'HorizontalAlignment', 'right');
            lbl_disp.Layout.Column = 5;

            obj.disp_dropdown = uidropdown(tg, ...
                'Items',           {ManualWeightsTuner.DISPLAY_RELATIVE, ManualWeightsTuner.DISPLAY_ABSOLUTE}, ...
                'Value',           ManualWeightsTuner.DISPLAY_ABSOLUTE, ...
                'FontSize',        11, ...
                'ValueChangedFcn', @(~,~) obj.on_display_mode_change());
            obj.disp_dropdown.Layout.Column = 6;

            lbl_min = uilabel(tg, 'Text', 'min (dBi):', 'FontSize', 11, ...
                'HorizontalAlignment', 'right');
            lbl_min.Layout.Column = 7;

            obj.dbi_min_field = uieditfield(tg, 'numeric', ...
                'Value',           ManualWeightsTuner.DEFAULT_DBI_MIN, ...
                'FontSize',        11, ...
                'ValueChangedFcn', @(~,~) obj.on_display_mode_change());
            obj.dbi_min_field.Layout.Column = 8;

            lbl_max = uilabel(tg, 'Text', 'max (dBi):', 'FontSize', 11, ...
                'HorizontalAlignment', 'right');
            lbl_max.Layout.Column = 9;

            obj.dbi_max_field = uieditfield(tg, 'numeric', ...
                'Value',           ManualWeightsTuner.DEFAULT_DBI_MAX, ...
                'FontSize',        11, ...
                'ValueChangedFcn', @(~,~) obj.on_display_mode_change());
            obj.dbi_max_field.Layout.Column = 10;

            mk_sep(tg, 11);

            % ── Polarization ──────────────────────────────────────
            lbl_pol = uilabel(tg, 'Text', 'Polarization:', 'FontSize', 11, ...
                'HorizontalAlignment', 'right');
            lbl_pol.Layout.Column = 12;

            obj.pol_dropdown = uidropdown(tg, ...
                'Items',           obj.polarization_options, ...
                'Value',           obj.active_polarization, ...
                'FontSize',        11, ...
                'ValueChangedFcn', @(~,~) obj.on_polarization_change());
            obj.pol_dropdown.Layout.Column = 13;

            % ══ Row 2 ═══════════════════════════════════════════════
            bg = uigridlayout(outer, [1, 4]);
            bg.Layout.Row    = 2;
            bg.Layout.Column = 1;
            bg.ColumnWidth   = {'1x', 250, 140, 140};
            bg.Padding       = [0 0 0 0];
            bg.ColumnSpacing = 6;

            btn_uni = uibutton(bg, 'Text', 'Uniform Weights', ...
                'FontSize', 11, ...
                'ButtonPushedFcn', @(~,~) obj.on_uniform());
            btn_uni.Layout.Column = 3;

            btn_csv = uibutton(bg, 'Text', 'Load Weights CSV', ...
                'FontSize', 11, ...
                'ButtonPushedFcn', @(~,~) obj.on_load_csv());
            btn_csv.Layout.Column = 4;

            % ── Directivity / effective gain (WP9) ─────────────────
            obj.gain_toggle_btn = uibutton(bg, 'state', ...
                'Text',     'Show: Directivity', ...
                'Value',    false, ...
                'FontSize', 11, ...
                'ValueChangedFcn', @(src, ~) obj.on_gain_toggle(src.Value));
            obj.gain_toggle_btn.Layout.Row    = 1;   % explicit: auto-placement would add a row
            obj.gain_toggle_btn.Layout.Column = 2;
            if isempty(obj.sparams)
                obj.gain_toggle_btn.Enable  = 'off';
                obj.gain_toggle_btn.Tooltip = 'Needs a valid S-parameter file (see the S-Parameters tab).';
            else
                obj.gain_toggle_btn.Tooltip = local_word_wrap(['Absolute readouts (heatmap in absolute mode, ' ...
                    'colorbar, hover, metrics, directive labels) switch between directivity D and the ' ...
                    'effective gain D' char(183) char(951) '_scan' char(183) char(951) '_rad of the current weights. ' ...
                    'The normalized-to-peak view is unchanged: mismatch is a scalar factor (embedded ' ...
                    'patterns already contain the coupling). The optimizer always uses directivity.'], 420, 10);
            end
        end

        % ── BUILD PATTERN PANEL ───────────────────────────────────

        function build_pattern_panel(obj, parent)
        % Embed the pcolor heatmap in the pattern tab (a 1x1 grid fills the tab).
            lf_grid = uigridlayout(parent, [1, 1]);
            lf_grid.RowHeight   = {'1x'};
            lf_grid.ColumnWidth = {'1x'};
            lf_grid.Padding     = [2 2 2 2];

            obj.ax = uiaxes(lf_grid);
            obj.ax.Layout.Row    = 1;
            obj.ax.Layout.Column = 1;
            obj.ax.Color         = [0 0 0];
            obj.ax.XLabel.String = 'Azimuth \phi ({\circ})';
            obj.ax.YLabel.String = 'Elevation \theta ({\circ})';
            obj.ax.Title.String  = sprintf('Array Factor %s %s', char(8212), obj.model_name);
            obj.ax.Title.Interpreter = 'none';   % folder names contain '_' (not TeX subscripts)
            obj.ax.Title.FontSize = 11;
            obj.ax.XLim = [0 360];
            obj.ax.YLim = [0 180];
            obj.ax.YDir = 'reverse';
            grid(obj.ax, 'on');
            obj.ax.GridAlpha     = 0.20;
            obj.ax.GridColor     = [1 1 1];
            obj.ax.LineWidth     = 0.5;  % [MATLAB] pre-R2022b: axes LineWidth governs grid thickness (GridLineWidth is R2022b+)
            obj.ax.FontSize      = 10;

            n_theta  = numel(obj.theta_deg);
            n_phi    = numel(obj.phi_deg);
            init_grid = zeros(n_theta, n_phi) - ManualWeightsTuner.DYNAMIC_RANGE_DB;
            hold(obj.ax, 'on');
            obj.heatmap_surf = pcolor(obj.ax, obj.phi_deg, obj.theta_deg, init_grid);
            obj.heatmap_surf.EdgeColor = 'none';
            colormap(obj.ax, 'jet');
            obj.cbar = colorbar(obj.ax);
            % The unit sits on top of the colorbar and the full description in the
            % axes title: a uiaxes reserves no room for a rotated colorbar Label,
            % which was clipped at the tab edge (update_colorbar_label).
            obj.cbar.FontSize = 10;
            obj.cbar.Title.FontSize = 10;
            obj.cbar.Ticks = -ManualWeightsTuner.DYNAMIC_RANGE_DB:10:0;
            caxis(obj.ax, [-ManualWeightsTuner.DYNAMIC_RANGE_DB, 0]);  % [MATLAB] caxis (clim is R2022a+)

            obj.hover_text_h = text(obj.ax, 0.01, 0.98, '', ...
                'Units',               'normalized', ...
                'VerticalAlignment',   'top', ...
                'HorizontalAlignment', 'left', ...
                'FontSize',            10, ...
                'Color',               [1 1 1], ...
                'BackgroundColor',     [0 0 0], ...
                'Visible',             'off');

            obj.fig.WindowButtonMotionFcn = @(~,~) obj.on_mouse_move();
        end

        % ── BUILD WEIGHTS PANEL ───────────────────────────────────

        function build_weights_panel(obj, parent)
        % Control bar (rescale buttons | amplitude unit toggle) above a scrollable
        % area with one row per element (index | amp field+slider | phase field+slider | Solo).
            frame = uipanel(parent, 'Title', 'Element Weights');
            frame.Layout.Row    = 1;
            frame.Layout.Column = 1;

            frame_grid = uigridlayout(frame, [2, 1]);
            frame_grid.RowHeight   = {26, '1x'};
            frame_grid.ColumnWidth = {'1x'};
            frame_grid.Padding     = [2 2 2 2];
            frame_grid.RowSpacing  = 2;

            % ── Control bar ───────────────────────────────────────
            bar = uigridlayout(frame_grid, [1, 5]);
            bar.Layout.Row    = 1;
            bar.Layout.Column = 1;
            bar.ColumnWidth   = {'1x', 104, 104, 6, 112};
            bar.Padding       = [0 0 0 0];
            bar.ColumnSpacing = 4;

            lbl_rescale = uilabel(bar, 'Text', 'Rescale amplitudes:', 'FontSize', 10, ...
                'HorizontalAlignment', 'right');
            lbl_rescale.Layout.Column = 1;

            btn_power = uibutton(bar, ...
                'Text',            sprintf('%s|w|%s = 1', char(931), char(178)), ...
                'FontSize',        10, ...
                'Tooltip',         ['Scale all amplitudes so the total power sum |w|^2 is 1. ' ...
                                    'Phases and the pattern are unchanged.'], ...
                'ButtonPushedFcn', @(~,~) obj.on_normalize('power'));
            btn_power.Layout.Column = 2;

            btn_max = uibutton(bar, ...
                'Text',            'max|w| = 1', ...
                'FontSize',        10, ...
                'Tooltip',         ['Scale all amplitudes so the largest is 1. ' ...
                                    'Phases and the pattern are unchanged.'], ...
                'ButtonPushedFcn', @(~,~) obj.on_normalize('max'));
            btn_max.Layout.Column = 3;

            mk_sep(bar, 4);

            obj.amp_unit_btn = uibutton(bar, 'state', ...
                'Text',            'Amplitude: linear', ...
                'Value',           false, ...
                'FontSize',        10, ...
                'Tooltip',         sprintf(['Show and enter amplitudes in linear units or in dB ' ...
                                    '(20 log10 |w|). In dB, entries at or below %g dB switch the element off.'], ...
                                    ManualWeightsTuner.AMP_DB_FLOOR), ...
                'ValueChangedFcn', @(src,~) obj.on_amp_unit_toggle(src.Value));
            obj.amp_unit_btn.Layout.Column = 5;

            outer = uipanel(frame_grid, 'BorderType', 'none', 'Scrollable', 'on');
            outer.Layout.Row    = 2;
            outer.Layout.Column = 1;

            % uigridlayout children are always resized to fill their parent
            % (no natural/overflow size), so a uigridlayout cannot trigger
            % scrolling inside a Scrollable uipanel. Instead, lay out the
            % rows with absolute pixel positions on a fixed-height content
            % panel that is taller than the visible scroll area.
            n_rows = obj.n_elements + 1;   % +1 for header
            ROW_H   = 26;
            ROW_GAP = 2;
            PAD     = 4;
            W = ManualWeightsTuner.RIGHT_PANEL_WIDTH - 24;
            H = PAD * 2 + n_rows * ROW_H + (n_rows - 1) * ROW_GAP;

            content = uipanel(outer, 'BorderType', 'none', ...
                'Position', [1 1 W H], 'AutoResizeChildren', 'off');

            % Column layout (fixed pixel widths, 3px spacing).
            w_idx = 52; w_amp_ef = 62; w_phase_ef = 66; w_solo = 46;
            w_slider = (W - 2 * PAD - w_idx - w_amp_ef - w_phase_ef - w_solo - 5 * 3) / 2;
            x_idx      = PAD;
            x_amp_ef   = x_idx + w_idx + 3;
            x_amp_sl   = x_amp_ef + w_amp_ef + 3;
            x_phase_ef = x_amp_sl + w_slider + 3;
            x_phase_sl = x_phase_ef + w_phase_ef + 3;
            x_solo     = x_phase_sl + w_slider + 3;

            row_y = @(r) H - PAD - r * ROW_H - (r - 1) * ROW_GAP;

            % Header row.
            headers = {'Elem', 'Amplitude', '', 'Phase (°)', '', ''};
            xs = [x_idx, x_amp_ef, x_amp_sl, x_phase_ef, x_phase_sl, x_solo];
            ws = [w_idx, w_amp_ef, w_slider, w_phase_ef, w_slider, w_solo];
            y = row_y(1);
            for c = 1:6
                h = uilabel(content, 'Text', headers{c}, ...
                    'FontWeight', 'bold', 'FontSize', 10, ...
                    'HorizontalAlignment', 'center', ...
                    'Position', [xs(c) y ws(c) ROW_H]);
                if c == 2
                    obj.amp_header_label = h;
                end
            end

            for n = 1:obj.n_elements
                y = row_y(n + 1);

                % UI index (0-based, as in the weights CSV) and, in brackets, the
                % file's [N] = CST port number (may be non-contiguous).
                uilabel(content, 'Text', sprintf('%d [%d]', n - 1, obj.element_ports(n)), ...
                    'FontSize', 10, 'HorizontalAlignment', 'right', ...
                    'Tooltip', sprintf('Element %d (0-based) = file [%d] = CST port %d', ...
                        n - 1, obj.element_ports(n), obj.element_ports(n)), ...
                    'Position', [x_idx y w_idx ROW_H]);

                % No 'Limits': the field holds linear values (>= 0) or dB values
                % (any sign, -Inf = off) depending on amp_unit; on_amp_entry_changed
                % validates and re-renders the entry.
                amp_ef = uieditfield(content, 'numeric', ...
                    'Value',           ManualWeightsTuner.INITIAL_AMPLITUDE, ...
                    'FontSize',        10, ...
                    'Position',        [x_amp_ef y w_amp_ef ROW_H], ...
                    'ValueChangedFcn', @(src,~) obj.on_amp_entry_changed(n, src.Value));

                amp_sl = uislider(content, ...
                    'Limits',           [ManualWeightsTuner.AMP_SLIDER_MIN, ManualWeightsTuner.AMP_SLIDER_MAX], ...
                    'Value',            ManualWeightsTuner.INITIAL_AMPLITUDE, ...
                    'MajorTicks',       [], 'MinorTicks', [], ...
                    'Position',         [x_amp_sl y+ROW_H/2 w_slider 3], ...
                    'ValueChangedFcn',  @(src,~) obj.on_amp_slider_changed(n, src.Value), ...
                    'ValueChangingFcn', @(src,evt) obj.on_amp_slider_changing(n, evt.Value));

                phase_ef = uieditfield(content, 'numeric', ...
                    'Value',           ManualWeightsTuner.INITIAL_PHASE_DEG, ...
                    'FontSize',        10, ...
                    'Position',        [x_phase_ef y w_phase_ef ROW_H], ...
                    'ValueChangedFcn', @(src,~) obj.on_phase_entry_changed(n, src.Value));

                phase_sl = uislider(content, ...
                    'Limits',           [ManualWeightsTuner.PHASE_SLIDER_MIN_DEG, ManualWeightsTuner.PHASE_SLIDER_MAX_DEG], ...
                    'Value',            ManualWeightsTuner.INITIAL_PHASE_DEG, ...
                    'MajorTicks',       [], 'MinorTicks', [], ...
                    'Position',         [x_phase_sl y+ROW_H/2 w_slider 3], ...
                    'ValueChangedFcn',  @(src,~) obj.on_phase_slider_changed(n, src.Value), ...
                    'ValueChangingFcn', @(src,evt) obj.on_phase_slider_changing(n, evt.Value));

                uibutton(content, 'Text', 'Solo', ...
                    'FontSize',        10, ...
                    'Position',        [x_solo y w_solo ROW_H], ...
                    'ButtonPushedFcn', @(~,~) obj.on_solo_element(n));

                obj.amp_fields{n}    = amp_ef;
                obj.amp_sliders{n}   = amp_sl;
                obj.phase_fields{n}  = phase_ef;
                obj.phase_sliders{n} = phase_sl;
            end
        end

        % ── BUILD DIRECTIVES PANEL ────────────────────────────────

        function build_directives_panel(obj, parent)
        % Tab content with dynamic add/remove directive rows.
            outer_grid = uigridlayout(parent, [3, 1]);
            outer_grid.RowHeight   = {24, '1x', 32};
            outer_grid.ColumnWidth = {'1x'};
            outer_grid.Padding     = [2 2 2 2];
            outer_grid.RowSpacing  = 2;

            % Column header row.
            th = char(952); ph = char(966);
            hdr_g = uigridlayout(outer_grid, [1, 9]);
            hdr_g.Layout.Row    = 1;
            hdr_g.Layout.Column = 1;
            hdr_g.ColumnWidth   = {52, 42, 42, 42, 42, 34, 64, 24, '1x'};
            hdr_g.Padding       = [0 0 0 0];
            hdr_g.ColumnSpacing = 2;
            hdr_names = {'Type', [th,'(°)'], [ph,'(°)'], [th,'W'], [ph,'W'], 'Wt', 'Agg', '', 'Result'};
            for c = 1:9
                hl = uilabel(hdr_g, 'Text', hdr_names{c}, ...
                    'FontWeight', 'bold', 'FontSize', 10, ...
                    'HorizontalAlignment', 'center');
                hl.Layout.Column = c;
            end

            % Scrollable container for dynamic rows.
            dir_scroll = uipanel(outer_grid, 'BorderType', 'none', 'Scrollable', 'on');
            dir_scroll.Layout.Row    = 2;
            dir_scroll.Layout.Column = 1;

            obj.directives_inner_grid = uigridlayout(dir_scroll, [1, 1]);
            obj.directives_inner_grid.ColumnWidth = {'1x'};
            obj.directives_inner_grid.RowHeight   = {ManualWeightsTuner.DIRECTIVE_ROW_HEIGHT};
            obj.directives_inner_grid.Padding     = [0 0 0 0];
            obj.directives_inner_grid.RowSpacing  = 2;

            add_btn = uibutton(outer_grid, 'Text', '＋  Add Directive', ...
                'FontSize',        11, ...
                'ButtonPushedFcn', @(~,~) obj.add_directive_row([]));
            add_btn.Layout.Row    = 3;
            add_btn.Layout.Column = 1;
        end

        % ── BUILD OPTIMIZATION PANEL ──────────────────────────────

        function build_optimization_panel(obj, parent)
        % Tab content: scrollable, editable optimizer settings (from
        % config.optimizer), each with a short description, plus a
        % "Run Optimization" button pinned at the bottom that runs
        % run_optimization() with the current directives/settings and loads
        % the resulting weights.
            opt_cfg = struct();
            if isfield(obj.config, 'optimizer')
                opt_cfg = obj.config.optimizer;
            end

            % Outer: scrollable settings area (fills) + pinned run bar (fixed).
            outer = uigridlayout(parent, [2, 1]);
            outer.RowHeight   = {'1x', 44};
            outer.ColumnWidth = {'1x'};
            outer.Padding     = [0 0 0 0];
            outer.RowSpacing  = 4;

            scroll_panel = uipanel(outer, 'BorderType', 'none', 'Scrollable', 'on');
            scroll_panel.Layout.Row    = 1;
            scroll_panel.Layout.Column = 1;

            % uigridlayout children are always resized to fill their parent
            % (no natural/overflow size), so a uigridlayout cannot trigger
            % scrolling inside a Scrollable uipanel. Instead, lay out the
            % settings with absolute pixel positions on a fixed-height
            % content panel that is taller than the visible scroll area.
            W        = ManualWeightsTuner.RIGHT_PANEL_WIDTH - 24;
            ROW_H    = 22;
            DESC_H   = 34;
            ROW_GAP  = 4;
            SEC_GAP  = 8;
            TOP_PAD  = 8;
            n_settings = 10;
            H = TOP_PAD + n_settings * (ROW_H + ROW_GAP + DESC_H + SEC_GAP);

            content = uipanel(scroll_panel, 'BorderType', 'none', ...
                'Position', [1 1 W H], 'AutoResizeChildren', 'off');

            x_label  = 8;   w_label = 130;
            x_field1 = x_label + w_label + 8;  w_field = 80;
            x_field2 = x_field1 + w_field + 8;
            x_full   = 8;   w_full  = W - 16;

            y = H - TOP_PAD;

            % Max iterations
            y = y - ROW_H;
            mk_label_pos(content, x_label, y, w_label, ROW_H, 'Max iterations:');
            obj.opt_max_iter_field = uieditfield(content, 'numeric', ...
                'Position', [x_field1 y w_field ROW_H], ...
                'Value', cfg_get(opt_cfg, 'max_iterations', 250), ...
                'Limits', [1 Inf], 'RoundFractionalValues', 'on', 'FontSize', 10);
            y = y - ROW_GAP - DESC_H;
            mk_desc_pos(content, x_full, y, w_full, DESC_H, ...
                'Maximum L-BFGS-B iterations per restart. Stops earlier if cost_tolerance is met.');
            y = y - SEC_GAP;

            % Cost tolerance
            y = y - ROW_H;
            mk_label_pos(content, x_label, y, w_label, ROW_H, 'Cost tolerance:');
            obj.opt_cost_tol_field = uieditfield(content, 'numeric', ...
                'Position', [x_field1 y w_field ROW_H], ...
                'Value', cfg_get(opt_cfg, 'cost_tolerance', 1e-6), ...
                'Limits', [0 Inf], 'FontSize', 10);
            y = y - ROW_GAP - DESC_H;
            mk_desc_pos(content, x_full, y, w_full, DESC_H, ...
                'Relative cost-improvement stopping threshold. Smaller = finer convergence, slower.');
            y = y - SEC_GAP;

            % Gradient tolerance
            y = y - ROW_H;
            mk_label_pos(content, x_label, y, w_label, ROW_H, 'Gradient tolerance:');
            obj.opt_grad_tol_field = uieditfield(content, 'numeric', ...
                'Position', [x_field1 y w_field ROW_H], ...
                'Value', cfg_get(opt_cfg, 'gradient_tolerance', 1e-5), ...
                'Limits', [0 Inf], 'FontSize', 10);
            y = y - ROW_GAP - DESC_H;
            mk_desc_pos(content, x_full, y, w_full, DESC_H, ...
                'Gradient-norm stopping threshold. Whichever of this or cost_tolerance fires first wins.');
            y = y - SEC_GAP;

            % N restarts
            y = y - ROW_H;
            mk_label_pos(content, x_label, y, w_label, ROW_H, 'N restarts:');
            obj.opt_n_restarts_field = uieditfield(content, 'numeric', ...
                'Position', [x_field1 y w_field ROW_H], ...
                'Value', cfg_get(opt_cfg, 'n_restarts', 2), ...
                'Limits', [0 Inf], 'RoundFractionalValues', 'on', 'FontSize', 10);
            y = y - ROW_GAP - DESC_H;
            mk_desc_pos(content, x_full, y, w_full, DESC_H, ...
                'Number of independent multi-start runs (plus one per element if single-element init is enabled).');
            y = y - SEC_GAP;

            % Amplitude bounds [min, max]
            y = y - ROW_H;
            mk_label_pos(content, x_label, y, w_label, ROW_H, 'Amplitude bounds:');
            amp_bounds = cfg_get(opt_cfg, 'amplitude_bounds', [0.0 1.0]);
            is_unbounded = isempty(amp_bounds);
            if is_unbounded, amp_bounds = [0.0 1.0]; end
            obj.opt_amp_min_field = uieditfield(content, 'numeric', ...
                'Position', [x_field1 y w_field ROW_H], ...
                'Value', amp_bounds(1), 'Limits', [0 Inf], 'FontSize', 10, ...
                'Enable', ~is_unbounded);
            obj.opt_amp_max_field = uieditfield(content, 'numeric', ...
                'Position', [x_field2 y w_field ROW_H], ...
                'Value', amp_bounds(2), 'Limits', [0 Inf], 'FontSize', 10, ...
                'Enable', ~is_unbounded);
            y = y - ROW_GAP - DESC_H;
            mk_desc_pos(content, x_full, y, w_full, DESC_H, ...
                'Per-element amplitude [min, max] range. Ignored when phase_only is enabled.');
            y = y - SEC_GAP;

            % Unbounded checkbox
            y = y - ROW_H;
            obj.opt_amp_unbounded_check = uicheckbox(content, 'Text', 'Unbounded amplitude', ...
                'Position', [x_label y w_full ROW_H], ...
                'Value', is_unbounded, 'FontSize', 10, ...
                'ValueChangedFcn', @(src,~) obj.on_amp_unbounded_changed(src.Value));
            y = y - ROW_GAP - DESC_H;
            mk_desc_pos(content, x_full, y, w_full, DESC_H, ...
                'When checked, amplitudes are left unbounded (amplitude_bounds: null).');
            y = y - SEC_GAP;

            % Phase only
            y = y - ROW_H;
            obj.opt_phase_only_check = uicheckbox(content, 'Text', 'Phase only', ...
                'Position', [x_label y w_full ROW_H], ...
                'Value', cfg_get(opt_cfg, 'phase_only', false), 'FontSize', 10);
            y = y - ROW_GAP - DESC_H;
            mk_desc_pos(content, x_full, y, w_full, DESC_H, ...
                'Fix all amplitudes to 1.0 and optimize phase only. Overrides amplitude_bounds.');
            y = y - SEC_GAP;

            % Amplitude only
            y = y - ROW_H;
            obj.opt_amplitude_only_check = uicheckbox(content, 'Text', 'Amplitude only', ...
                'Position', [x_label y w_full ROW_H], ...
                'Value', cfg_get(opt_cfg, 'amplitude_only', false), 'FontSize', 10);
            y = y - ROW_GAP - DESC_H;
            mk_desc_pos(content, x_full, y, w_full, DESC_H, ...
                'Fix all phases to 0 and optimize amplitudes only. Mutually exclusive with phase_only.');
            y = y - SEC_GAP;

            % Use uniform init
            y = y - ROW_H;
            obj.opt_use_uniform_check = uicheckbox(content, 'Text', 'Use uniform init', ...
                'Position', [x_label y w_full ROW_H], ...
                'Value', cfg_get(opt_cfg, 'use_uniform_init', true), 'FontSize', 10);
            y = y - ROW_GAP - DESC_H;
            mk_desc_pos(content, x_full, y, w_full, DESC_H, ...
                'Include a deterministic uniform-weights run (amplitude=1, phase=0) as the first restart.');
            y = y - SEC_GAP;

            % Use single-element init
            y = y - ROW_H;
            obj.opt_use_single_check = uicheckbox(content, 'Text', 'Use single-element init', ...
                'Position', [x_label y w_full ROW_H], ...
                'Value', cfg_get(opt_cfg, 'use_single_element_init', true), 'FontSize', 10);
            y = y - ROW_GAP - DESC_H;
            mk_desc_pos(content, x_full, y, w_full, DESC_H, ...
                'Add one extra restart per element, starting with only that element active (adds N_elements restarts).');

            % ── Pinned run bar ─────────────────────────────────────
            run_grid = uigridlayout(outer, [1, 2]);
            run_grid.Layout.Row    = 2;
            run_grid.Layout.Column = 1;
            run_grid.ColumnWidth   = {150, '1x'};
            run_grid.Padding       = [8 4 8 4];
            run_grid.ColumnSpacing = 8;

            obj.opt_run_btn = uibutton(run_grid, 'Text', 'Run Optimization', ...
                'FontSize', 11, 'FontWeight', 'bold', ...
                'ButtonPushedFcn', @(~,~) obj.on_run_optimization());
            obj.opt_run_btn.Layout.Row    = 1;
            obj.opt_run_btn.Layout.Column = 1;

            obj.opt_status_label = uilabel(run_grid, 'Text', '', ...
                'FontSize', 10, 'FontColor', [0.45 0.45 0.45]);
            obj.opt_status_label.Layout.Row    = 1;
            obj.opt_status_label.Layout.Column = 2;
        end

        % ── BUILD METRICS PANEL ───────────────────────────────────

        function build_metrics_panel(obj, parent)
        % Four fixed metric rows.
            met_grid = uigridlayout(parent, [4, 2]);
            met_grid.ColumnWidth = {100, '1x'};
            met_grid.RowHeight   = repmat({22}, 1, 4);
            met_grid.Padding     = [6 6 6 6];
            met_grid.RowSpacing  = 3;

            metric_titles = {'Total J:', 'Global peak:', 'Peak angle:', '3 dB HPBW:'};
            val_handles   = cell(1, 4);
            for r = 1:4
                tl = uilabel(met_grid, 'Text', metric_titles{r}, ...
                    'FontSize', 11, 'HorizontalAlignment', 'right');
                tl.Layout.Row    = r;
                tl.Layout.Column = 1;
                val_handles{r} = uilabel(met_grid, 'Text', char(8212), ...
                    'FontSize', 11, 'FontName', 'Courier New');
                val_handles{r}.Layout.Row    = r;
                val_handles{r}.Layout.Column = 2;
            end
            obj.label_cost       = val_handles{1};
            obj.label_peak       = val_handles{2};
            obj.label_peak_angle = val_handles{3};
            obj.label_hpbw       = val_handles{4};
        end

    end % UI builder methods

    % ══════════════════════════════════════════════════════════════
    % PRIVATE: DIRECTIVE TABLE MANAGEMENT
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function add_directive_row(obj, directive_dict)
        % Append a directive row, using directive_dict fields or defaults.
            D = struct('type', 'peak', 'theta', 0.0, 'phi', 0.0, ...
                       'theta_width', 5.0, 'phi_width', 5.0, 'weight', 1.0, ...
                       'aggregation', 'mean');
            if ~isempty(directive_dict) && isstruct(directive_dict)
                d = directive_dict;
                sym_w = [];
                if isfield(d, 'width'),       sym_w         = d.width;       end
                if isfield(d, 'type'),        D.type        = d.type;        end
                if isfield(d, 'theta'),       D.theta       = d.theta;       end
                if isfield(d, 'phi'),         D.phi         = d.phi;         end
                if isfield(d, 'theta_width'), D.theta_width = d.theta_width;
                elseif ~isempty(sym_w),       D.theta_width = sym_w;         end
                if isfield(d, 'phi_width'),   D.phi_width   = d.phi_width;
                elseif ~isempty(sym_w),       D.phi_width   = sym_w;         end
                if isfield(d, 'weight'),      D.weight      = d.weight;      end
                if isfield(d, 'aggregation') && ~isempty(d.aggregation)
                    D.aggregation = d.aggregation;
                end
            end

            k = numel(obj.directive_data) + 1;
            if k == 1
                obj.directives_inner_grid.RowHeight = ...
                    {ManualWeightsTuner.DIRECTIVE_ROW_HEIGHT};
            else
                obj.directives_inner_grid.RowHeight{end + 1} = ...
                    ManualWeightsTuner.DIRECTIVE_ROW_HEIGHT;
            end

            rw = obj.make_directive_row_widgets(k, D);
            obj.directive_data{k}        = D;
            obj.directive_widget_rows{k} = rw;

            obj.on_directive_change();
            obj.update_status_count();
        end

        function rw = make_directive_row_widgets(obj, row_k, D)
        % Create all widgets for directive row row_k from data struct D.
            row_grid = uigridlayout(obj.directives_inner_grid, [1, 9]);
            row_grid.Layout.Row    = row_k;
            row_grid.Layout.Column = 1;
            row_grid.ColumnWidth   = {52, 42, 42, 42, 42, 34, 64, 24, '1x'};
            row_grid.Padding       = [0 1 0 1];
            row_grid.ColumnSpacing = 2;

            type_dd = uidropdown(row_grid, ...
                'Items',           {'peak', 'null'}, ...
                'Value',           D.type, ...
                'FontSize',        10, ...
                'ValueChangedFcn', @(src,~) obj.on_directive_field_changed(row_k, 'type', src.Value));
            type_dd.Layout.Column = 1;

            field_names = {'theta', 'phi', 'theta_width', 'phi_width', 'weight'};
            field_vals  = [D.theta, D.phi, D.theta_width, D.phi_width, D.weight];
            efs = cell(1, 5);
            for f = 1:5
                ef = uieditfield(row_grid, 'numeric', ...
                    'Value',           field_vals(f), ...
                    'FontSize',        10, ...
                    'ValueChangedFcn', @(src,~) obj.on_directive_field_changed( ...
                                                    row_k, field_names{f}, src.Value));
                ef.Layout.Column = f + 1;
                efs{f} = ef;
            end

            agg_dd = uidropdown(row_grid, ...
                'Items',           {'mean', 'max', 'min'}, ...
                'Value',           D.aggregation, ...
                'FontSize',        10, ...
                'ValueChangedFcn', @(src,~) obj.on_directive_field_changed(row_k, 'aggregation', src.Value));
            agg_dd.Layout.Column = 7;

            rm_btn = uibutton(row_grid, 'Text', char(215), ...
                'FontSize',        12, ...
                'ButtonPushedFcn', @(~,~) obj.remove_directive_row(row_k));
            rm_btn.Layout.Column = 8;

            metric_lbl = uilabel(row_grid, 'Text', char(8212), ...
                'FontSize', 10, 'FontName', 'Courier New');
            metric_lbl.Layout.Column = 9;

            rw.row_grid   = row_grid;
            rw.type_dd    = type_dd;
            rw.theta_ef   = efs{1};
            rw.phi_ef     = efs{2};
            rw.tw_ef      = efs{3};
            rw.pw_ef      = efs{4};
            rw.weight_ef  = efs{5};
            rw.agg_dd     = agg_dd;
            rw.metric_lbl = metric_lbl;
        end

        function on_directive_field_changed(obj, row_k, field_name, value)
            if row_k <= numel(obj.directive_data)
                obj.directive_data{row_k}.(field_name) = value;
            end
            obj.on_directive_change();
        end

        function remove_directive_row(obj, row_k)
        % Delete all row widgets, remove data entry, rebuild remaining rows.
            if row_k > numel(obj.directive_data), return; end

            for k = 1:numel(obj.directive_widget_rows)
                if isvalid(obj.directive_widget_rows{k}.row_grid)
                    delete(obj.directive_widget_rows{k}.row_grid);
                end
            end
            obj.directive_widget_rows = {};

            obj.directive_data(row_k) = [];
            n_remain = numel(obj.directive_data);

            if n_remain == 0
                obj.directives_inner_grid.RowHeight = ...
                    {ManualWeightsTuner.DIRECTIVE_ROW_HEIGHT};
            else
                obj.directives_inner_grid.RowHeight = ...
                    repmat({ManualWeightsTuner.DIRECTIVE_ROW_HEIGHT}, 1, n_remain);
                for k = 1:n_remain
                    obj.directive_widget_rows{k} = ...
                        obj.make_directive_row_widgets(k, obj.directive_data{k});
                end
            end

            obj.on_directive_change();
            obj.update_status_count();
        end

    end % directive management methods

    % ══════════════════════════════════════════════════════════════
    % PRIVATE: EVENT HANDLERS
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function on_amp_entry_changed(obj, elem_idx, value)
        % Entry is in the current amplitude unit (linear or dB).
            if obj.syncing_weight_display, return; end
            amplitude_linear = obj.display_to_amplitude(value);
            obj.set_element_amplitude(elem_idx, amplitude_linear);
            obj.sync_amp_row(elem_idx);   % re-render: clamps, -Inf for off, slider
            obj.recompute_and_redraw();
        end

        function on_amp_slider_changed(obj, elem_idx, value)
            if obj.syncing_weight_display, return; end
            obj.apply_amp_change(elem_idx, value);
        end

        function on_amp_slider_changing(obj, elem_idx, value)
            if obj.syncing_weight_display, return; end
            obj.apply_amp_change(elem_idx, value);
        end

        function apply_amp_change(obj, elem_idx, value)
        % Slider value is in the current amplitude unit (linear or dB).
            amplitude_linear = obj.display_to_amplitude(value);
            obj.set_element_amplitude(elem_idx, amplitude_linear);
            obj.syncing_weight_display = true;
            obj.amp_fields{elem_idx}.Value = obj.amplitude_to_display(amplitude_linear);
            obj.syncing_weight_display = false;
            obj.recompute_and_redraw();
        end

        function set_element_amplitude(obj, elem_idx, amplitude_linear)
        % Set |w_n|, keeping the phase shown in the phase field. The field, not
        % angle(w_n), is the phase source: angle(0) = 0 would otherwise lose the
        % phase of an element switched off and back on.
            phase_rad = deg2rad(obj.phase_fields{elem_idx}.Value);
            obj.weights_complex(elem_idx) = amplitude_linear * exp(1i * phase_rad);
        end

        function on_normalize(obj, mode)
        % One-shot rescale of all amplitudes (phases and pattern unchanged).
            if ~any(obj.weights_complex ~= 0)
                obj.set_status('Nothing to rescale: every amplitude is zero.');
                return;
            end
            switch mode
                case 'power'
                    obj.weights_complex = power_normalize_weights(obj.weights_complex);
                    check_text = sprintf('%s|w|%s = %.4f', char(931), char(178), ...
                        sum(abs(obj.weights_complex) .^ 2));
                case 'max'
                    obj.weights_complex = max_normalize_weights(obj.weights_complex);
                    check_text = sprintf('max|w| = %.4f', max(abs(obj.weights_complex)));
                otherwise
                    error('ManualWeightsTuner:BadMode', 'Unknown normalization mode ''%s''.', mode);
            end
            obj.sync_entries_to_weights();
            obj.recompute_and_redraw();
            obj.set_status(sprintf('Amplitudes rescaled: %s (phases and pattern unchanged)', check_text));
        end

        function on_amp_unit_toggle(obj, is_db)
        % Switch amplitude display/entry between linear and dB. Weights unchanged.
            if is_db
                obj.amp_unit = ManualWeightsTuner.AMP_UNIT_DB;
                obj.amp_unit_btn.Text = 'Amplitude: dB';
                obj.amp_header_label.Text = 'Amp (dB)';
            else
                obj.amp_unit = ManualWeightsTuner.AMP_UNIT_LINEAR;
                obj.amp_unit_btn.Text = 'Amplitude: linear';
                obj.amp_header_label.Text = 'Amplitude';
            end
            obj.sync_entries_to_weights();
        end

        function on_phase_entry_changed(obj, elem_idx, value)
            if obj.syncing_weight_display, return; end
            phase_deg = value;
            amplitude_linear = abs(obj.weights_complex(elem_idx));
            obj.weights_complex(elem_idx) = amplitude_linear * exp(1i * deg2rad(phase_deg));
            obj.syncing_weight_display = true;
            clamped = max(ManualWeightsTuner.PHASE_SLIDER_MIN_DEG, ...
                      min(ManualWeightsTuner.PHASE_SLIDER_MAX_DEG, phase_deg));
            obj.phase_sliders{elem_idx}.Value = clamped;
            obj.syncing_weight_display = false;
            obj.recompute_and_redraw();
        end

        function on_phase_slider_changed(obj, elem_idx, value)
            if obj.syncing_weight_display, return; end
            obj.apply_phase_change(elem_idx, value);
        end

        function on_phase_slider_changing(obj, elem_idx, value)
            if obj.syncing_weight_display, return; end
            obj.apply_phase_change(elem_idx, value);
        end

        function apply_phase_change(obj, elem_idx, value)
            phase_deg = value;
            amplitude_linear = abs(obj.weights_complex(elem_idx));
            obj.weights_complex(elem_idx) = amplitude_linear * exp(1i * deg2rad(phase_deg));
            obj.syncing_weight_display = true;
            obj.phase_fields{elem_idx}.Value = phase_deg;
            obj.syncing_weight_display = false;
            obj.recompute_and_redraw();
        end

        function on_solo_element(obj, elem_idx)
            obj.weights_complex = zeros(obj.n_elements, 1, 'like', 1 + 0i);
            obj.weights_complex(elem_idx) = 1.0;
            obj.sync_entries_to_weights();
            obj.recompute_and_redraw();
        end

        function on_uniform(obj)
            obj.weights_complex = ones(obj.n_elements, 1, 'like', 1 + 0i);
            obj.sync_entries_to_weights();
            obj.recompute_and_redraw();
        end

        function on_load_csv(obj)
            [fname, fpath] = uigetfile( ...
                {'*.csv', 'CSV files (*.csv)'; '*.*', 'All files (*.*)'}, ...
                'Load Weights CSV');
            if isequal(fname, 0), return; end
            filepath = fullfile(fpath, fname);
            try
                loaded_weights = obj.parse_weights_csv(filepath);
            catch exc
                uialert(obj.fig, exc.message, 'Load Error');
                return;
            end
            obj.weights_complex = loaded_weights;
            obj.sync_entries_to_weights();
            obj.recompute_and_redraw();
            obj.set_status(sprintf('Weights loaded from: %s', filepath));
            config_dir  = fileparts(obj.config_path_str);
            weights_dir = fileparts(filepath);
            if strcmp(config_dir, weights_dir)
                obj.source_label.Text = sprintf('  %s', config_dir);
            else
                obj.source_label.Text = ...
                    sprintf('  Config: %s   Weights: %s', config_dir, weights_dir);
            end
        end

        function on_load_config(obj)
            config_dir = fileparts(obj.config_path_str);
            [fname, fpath] = uigetfile( ...
                {'*.yaml;*.yml', 'YAML files (*.yaml, *.yml)'; '*.*', 'All files (*.*)'}, ...
                'Load Config YAML', config_dir);
            if isequal(fname, 0), return; end
            obj.next_config_path = fullfile(fpath, fname);
            delete(obj.fig);
        end

        function on_load_data_folder(obj)
        % Pick a new element_patterns_dir, write a temp config with that
        % folder substituted, and reload via the next_config_path mechanism.
            patterns_dir = obj.config.element_patterns_dir;
            if ~isfolder(patterns_dir)
                repo_root    = fileparts(fileparts(fileparts(mfilename('fullpath'))));
                patterns_dir = fullfile(repo_root, patterns_dir);
            end
            % Start in the parent of the current data folder, so sibling folders
            % (e.g. the ones bundled in the exe) are listed; a trailing '/' would
            % make fileparts return the data folder itself.
            start_dir = fileparts(regexprep(patterns_dir, '[\\/]+$', ''));
            folder = uigetdir(start_dir, 'Select Element Patterns Data Folder');
            if isequal(folder, 0), return; end

            raw = fileread(obj.config_path_str);
            new_line = sprintf('element_patterns_dir: "%s"', strrep(folder, '\', '/'));
            rawlines = regexp(raw, '\r\n|\r|\n', 'split');
            for i = 1:numel(rawlines)
                if ~isempty(regexp(rawlines{i}, '^element_patterns_dir:', 'once'))
                    rawlines{i} = new_line;
                    break;
                end
            end
            raw = strjoin(rawlines, newline);

            tmp_path = fullfile(tempdir, sprintf('manual_tuner_config_%s.yaml', ...
                char(datetime('now', 'Format', 'yyyyMMdd_HHmmssSSS'))));
            fid = fopen(tmp_path, 'w');
            fwrite(fid, raw);
            fclose(fid);

            obj.next_config_path = tmp_path;
            delete(obj.fig);
        end

        function on_amp_unbounded_changed(obj, is_unbounded)
            obj.opt_amp_min_field.Enable = ~is_unbounded;
            obj.opt_amp_max_field.Enable = ~is_unbounded;
        end

        function on_run_optimization(obj)
        % Build a temp config from the current directives + optimizer settings
        % and run the full run_optimization() pipeline, then load the
        % resulting weights into the tuner.
            directives = obj.get_directives_from_data();
            if isempty(directives)
                uialert(obj.fig, 'Add at least one directive before running the optimizer.', ...
                    'No Directives');
                return;
            end

            optimizer_cfg = struct();
            optimizer_cfg.max_iterations      = obj.opt_max_iter_field.Value;
            optimizer_cfg.cost_tolerance      = obj.opt_cost_tol_field.Value;
            optimizer_cfg.gradient_tolerance  = obj.opt_grad_tol_field.Value;
            optimizer_cfg.n_restarts          = obj.opt_n_restarts_field.Value;
            if obj.opt_amp_unbounded_check.Value
                optimizer_cfg.amplitude_bounds = [];
            else
                optimizer_cfg.amplitude_bounds = ...
                    [obj.opt_amp_min_field.Value, obj.opt_amp_max_field.Value];
            end
            optimizer_cfg.phase_only              = obj.opt_phase_only_check.Value;
            optimizer_cfg.amplitude_only          = obj.opt_amplitude_only_check.Value;
            optimizer_cfg.use_uniform_init        = obj.opt_use_uniform_check.Value;
            optimizer_cfg.use_single_element_init = obj.opt_use_single_check.Value;

            raw = fileread(obj.config_path_str);
            raw = ManualWeightsTuner.replace_yaml_section(raw, 'directives', ...
                ManualWeightsTuner.format_directives_yaml(directives));
            raw = ManualWeightsTuner.replace_yaml_section(raw, 'optimizer', ...
                ManualWeightsTuner.format_optimizer_yaml(optimizer_cfg));

            % Run with the polarization currently shown in the toolbar,
            % regardless of what config.yaml originally specified.
            pol_line = sprintf('polarization: "%s"', obj.active_polarization);
            rawlines = regexp(raw, '\r\n|\r|\n', 'split');
            found = false;
            for i = 1:numel(rawlines)
                if ~isempty(regexp(rawlines{i}, '^polarization:', 'once'))
                    rawlines{i} = pol_line;
                    found = true;
                    break;
                end
            end
            if ~found
                rawlines{end+1} = pol_line;
            end
            raw = strjoin(rawlines, newline);

            tmp_path = fullfile(tempdir, sprintf('manual_tuner_run_config_%s.yaml', ...
                char(datetime('now', 'Format', 'yyyyMMdd_HHmmssSSS'))));
            fid = fopen(tmp_path, 'w');
            fwrite(fid, raw);
            fclose(fid);

            obj.opt_run_btn.Enable = 'off';
            obj.opt_status_label.Text = 'Running optimization... (see MATLAB console for progress)';
            d = uiprogressdlg(obj.fig, 'Title', 'Optimizing', ...
                'Message', 'Running multi-start optimization... see MATLAB console for progress.', ...
                'Indeterminate', 'on');
            drawnow;

            try
                output_dir = run_optimization(tmp_path);
                weights_csv = fullfile(output_dir, 'weights.csv');
                obj.weights_complex = obj.parse_weights_csv(weights_csv);
                obj.sync_entries_to_weights();
                obj.recompute_and_redraw();
                obj.opt_status_label.Text = sprintf('Done. Results: %s', output_dir);
                obj.set_status(sprintf('Optimization complete %s results saved to: %s', char(183), output_dir));
            catch exc
                obj.opt_status_label.Text = 'Optimization failed.';
                close(d);
                uialert(obj.fig, exc.message, 'Optimization Error');
                obj.opt_run_btn.Enable = 'on';
                return;
            end

            close(d);
            obj.opt_run_btn.Enable = 'on';
        end

        function on_gain_toggle(obj, is_effective)
            if is_effective
                obj.gain_mode = ManualWeightsTuner.GAIN_EFFECTIVE;
                obj.gain_toggle_btn.Text = 'Show: Effective gain';
            else
                obj.gain_mode = ManualWeightsTuner.GAIN_DIRECTIVITY;
                obj.gain_toggle_btn.Text = 'Show: Directivity';
            end
            obj.recompute_and_redraw();
        end

        function on_scan_threshold_change(obj)
            obj.scan_vswr_threshold = obj.sc_vswr_field.Value;
            obj.scan_min_port_frac  = obj.sc_floor_field.Value / 100;
            obj.update_scan_results();
        end

        function on_scan_sweep(obj)
        % Run scan_sweep with the current taper and show it in its own window (WP8).
            cfg = obj.sparams.cfg;
            taper = abs(obj.weights_complex);
            if ~any(taper > 0)
                uialert(obj.fig, 'All weights are zero: there is no amplitude taper to steer.', 'Scan sweep');
                return;
            end
            theta0 = (0:cfg.sweep_theta_step_deg:cfg.sweep_theta_max_deg).';
            phi0   = 0:cfg.sweep_phi_step_deg:(360 - cfg.sweep_phi_step_deg / 2);
            if strcmp(obj.active_polarization, ManualWeightsTuner.POLARIZATION_TOTAL)
                stacks = struct2cell(obj.element_pattern_stacks).';
            else
                stacks = {obj.element_pattern_stacks.(obj.active_polarization)};
            end
            obj.set_status('Running scan sweep...');
            drawnow;
            obj.last_sweep = scan_sweep(obj.sparams.S0, stacks, obj.theta_deg, obj.phi_deg, taper, ...
                theta0, phi0, obj.sparams.z0_ohm, obj.scan_vswr_threshold, obj.scan_min_port_frac, ...
                obj.element_power_w);

            pop = uifigure('Name', sprintf('Scan sweep %s %s', char(8212), obj.model_name), ...
                'Position', [100 80 1200 760]);
            apply_app_icon(pop);
            g = uigridlayout(pop, [4, 2]);
            g.RowHeight   = {40, '1x', '1x', 50};
            g.ColumnWidth = {'1.3x', '1x'};
            summary_label = uilabel(g, 'Text', '', 'FontSize', 11, 'VerticalAlignment', 'top');
            summary_label.Layout.Row = 1;  summary_label.Layout.Column = [1 2];
            ax_map = uiaxes(g);
            ax_map.Layout.Row = [2 3];  ax_map.Layout.Column = 1;
            ax_eta = uiaxes(g);
            ax_eta.Layout.Row = 2;  ax_eta.Layout.Column = 2;
            ax_gamma = uiaxes(g);
            ax_gamma.Layout.Row = 3;  ax_gamma.Layout.Column = 2;
            bottom = uigridlayout(g, [1, 3]);
            bottom.Layout.Row = 4;  bottom.Layout.Column = [1 2];
            bottom.ColumnWidth = {150, 90, '1x'};
            bottom.Padding = [0 0 0 0];
            uilabel(bottom, 'Text', 'Reflection plot element:', 'HorizontalAlignment', 'right');
            element_idx = 1;
            if ~isempty(obj.sp_elem_dropdown), element_idx = obj.sp_elem_dropdown.Value; end
            labels = obj.element_labels();
            dd = uidropdown(bottom, 'Items', labels.', 'ItemsData', 1:obj.n_elements, 'Value', element_idx);
            uilabel(bottom, 'FontSize', 10, 'Text', local_word_wrap(['Finite-array, single-frequency ' ...
                'assessment at f0 from the measured/simulated S-matrix. Scan blindness appears as |' ...
                char(915) '| ' char(8594) ' 1 and an ' char(951) '_scan dip at specific beam directions; ' ...
                'it is not a surface-wave mode solution. Ports below the drive floor are excluded from ' ...
                'the worst VSWR. Weights in the main window are not changed.'], 820, 10));
            redraw = @() set(summary_label, 'Text', plot_scan_sweep(ax_map, ax_eta, ax_gamma, ...
                obj.last_sweep, dd.Value, obj.element_ports, obj.beam_theta_phi_deg));
            dd.ValueChangedFcn = @(~,~) redraw();
            redraw();
            s = obj.last_sweep;
            obj.set_status(sprintf('Scan sweep: worst VSWR %.2f at %s0 = %g%s, %s0 = %g%s; %.1f %% of the cone above %.2f', ...
                s.worst.vswr, char(952), s.worst.theta0_deg, char(176), char(966), s.worst.phi0_deg, char(176), ...
                100 * s.frac_above, s.vswr_threshold));
        end

        function on_scan_export(obj)
            [file, folder] = uiputfile('*.csv', 'Save scan report', 'scan_report.csv');
            figure(obj.fig);
            if isequal(file, 0), return; end
            try
                obj.export_scan_report(fullfile(folder, file));
                obj.set_status(sprintf('Scan report saved: %s', fullfile(folder, file)));
            catch err
                uialert(obj.fig, err.message, 'Export failed');
            end
        end

        function refresh_sparams_plots(obj)
        % Redraw the S-Parameters tab for the chosen element, span, lower-plot mode,
        % |S| axis limits and matrix frequency.
            if isempty(obj.sparams) || isempty(obj.sp_ax_mag), return; end
            [readout, info] = plot_sparams_element(obj.sp_ax_mag, obj.sp_ax_lower, obj.sparams, ...
                obj.sp_elem_dropdown.Value, obj.element_ports, obj.sp_lower_dropdown.Value, ...
                obj.sp_span_dropdown.Value, obj.sparams_plot_options());
            obj.sp_readout_label.Text = local_word_wrap(readout, ManualWeightsTuner.MAIN_TEXT_WRAP_PX, 9);
            obj.sp_span_mhz = info.x_limits_mhz;
            if strcmp(obj.sp_ymode_dropdown.Value, 'auto')
                % Show what auto chose, so switching to fixed starts from it.
                obj.sp_ymin_field.Value = info.auto_y_limits_db(1);
                obj.sp_ymax_field.Value = info.auto_y_limits_db(2);
            end
            is_matrix = strcmp(obj.sp_lower_dropdown.Value, 'matrix');
            obj.sp_freq_slider.Limits = info.x_limits_mhz;
            if is_matrix
                obj.sp_matrix_freq_hz = info.matrix_freq_hz;   % falls back to f0 outside the span
                obj.sp_freq_slider.Value = info.matrix_freq_hz / 1e6;
                obj.sp_hover_label.Text = 'Hover over the matrix to read a cell';
            else
                obj.sp_hover_label.Text = '';
            end
            [obj.sp_freq_slider.Enable, obj.sp_f0_btn.Enable] = deal(ManualWeightsTuner.on_off(is_matrix));
            obj.update_matrix_freq_label();
        end

        function on_sparams_tab_resize(obj)
        % Give the controls row room for its horizontal scroll bar only while it
        % is wider than the tab.
            if isempty(obj.sp_grid) || ~isvalid(obj.sp_grid), return; end
            widths = ManualWeightsTuner.SP_CONTROL_WIDTHS;
            needed = sum([widths{:}]) + obj.sp_controls_grid.ColumnSpacing * (numel(widths) - 1) ...
                + sum(obj.sp_grid.Padding([1 3]));
            available = obj.sparams_tab.Position(3);
            row_height = 24;
            if available < needed
                row_height = 24 + ManualWeightsTuner.SCROLLBAR_ROOM_PX;
            end
            obj.sp_grid.RowHeight{1} = row_height;
        end

        function opts = sparams_plot_options(obj)
            y_limits = [];
            if strcmp(obj.sp_ymode_dropdown.Value, 'fixed')
                y_limits = [obj.sp_ymin_field.Value, obj.sp_ymax_field.Value];
            end
            opts = struct('matrix_freq_hz', obj.sp_matrix_freq_hz, 'y_limits_db', y_limits);
        end

        function on_sparams_ymode_change(obj)
            is_fixed = strcmp(obj.sp_ymode_dropdown.Value, 'fixed');
            [obj.sp_ymin_field.Enable, obj.sp_ymax_field.Enable] = deal(ManualWeightsTuner.on_off(is_fixed));
            obj.refresh_sparams_plots();
        end

        function on_sparams_ylimit_change(obj, src, event)
        % Fixed |S| limits: the lower must stay below the upper.
            if obj.sp_ymin_field.Value >= obj.sp_ymax_field.Value
                src.Value = event.PreviousValue;
                uialert(obj.fig, 'The lower |S| limit must be below the upper one.', '|S| axis limits');
                return;
            end
            obj.refresh_sparams_plots();
        end

        function set_matrix_frequency(obj, freq_hz, is_final)
        % Show the |S| matrix at the file sample (or f0) nearest to freq_hz.
        % Called while the slider moves (is_final false) and when it is released
        % or 'Set to f0' is pressed (is_final true, the slider snaps).
            if ~strcmp(obj.sp_lower_dropdown.Value, 'matrix'), return; end
            s = obj.sparams;
            span_hz = obj.sp_span_mhz * 1e6;
            candidates = [s.f_hz(s.f_hz >= span_hz(1) & s.f_hz <= span_hz(2)); s.f0_hz];
            [~, k] = min(abs(candidates - freq_hz));
            snapped_hz = candidates(k);
            if snapped_hz ~= obj.sp_matrix_freq_hz
                obj.sp_matrix_freq_hz = snapped_hz;
                c_limits = caxis(obj.sp_ax_lower);   % keep the colour scale while sliding
                plot_sparams_matrix(obj.sp_ax_lower, s, obj.sp_elem_dropdown.Value, ...
                    obj.element_ports, snapped_hz, c_limits);
                marker = findobj(obj.sp_ax_mag, 'Tag', 'matrix_freq_marker');
                marker.Value = snapped_hz / 1e6;
                marker.Visible = ManualWeightsTuner.on_off(snapped_hz ~= s.f0_hz);
                obj.update_matrix_freq_label();
            end
            if is_final
                obj.sp_freq_slider.Value = snapped_hz / 1e6;
            end
        end

        function update_matrix_freq_label(obj)
            text = sprintf('%.6g MHz', obj.sp_matrix_freq_hz / 1e6);
            if obj.sp_matrix_freq_hz == obj.sparams.f0_hz
                text = [text ' (f0)'];
            end
            obj.sp_freq_label.Text = text;
        end

        function on_sparams_pop_out(obj)
        % The current view (element, span, lower plot, limits, matrix frequency)
        % in its own resizable window; a snapshot, not linked to the tab.
            [~, name, ext] = fileparts(obj.sparams.file);
            pop = uifigure('Name', sprintf('S-parameters %s %s%s', char(8212), name, ext), ...
                'Position', [120 120 1000 720]);
            apply_app_icon(pop);
            g = uigridlayout(pop, [3, 1]);
            g.RowHeight = {'1x', '1x', 30};
            ax_mag = uiaxes(g);
            ax_lower = uiaxes(g);
            readout_label = uilabel(g, 'Text', '', 'FontSize', 11);
            readout = plot_sparams_element(ax_mag, ax_lower, obj.sparams, obj.sp_elem_dropdown.Value, ...
                obj.element_ports, obj.sp_lower_dropdown.Value, obj.sp_span_dropdown.Value, ...
                obj.sparams_plot_options());
            readout_label.Text = readout;
        end

        function on_directive_change(obj)
            obj.recompute_and_redraw();
        end

        function on_polarization_change(obj)
            obj.active_polarization = obj.pol_dropdown.Value;
            obj.recompute_and_redraw();
        end

        function on_display_mode_change(obj)
            obj.display_mode = obj.disp_dropdown.Value;
            if ~strcmp(obj.display_mode, ManualWeightsTuner.DISPLAY_ABSOLUTE)
                obj.cbar.Ticks = -ManualWeightsTuner.DYNAMIC_RANGE_DB:10:0;
            end
            obj.recompute_and_redraw();
        end

        function on_mouse_move(obj)
        % Hover readouts: pattern value on the pattern tab, |S| cell on the
        % S-Parameters tab (matrix view).
            if ~isvalid(obj.ax), return; end
            if obj.main_tabgroup.SelectedTab == obj.sparams_tab
                obj.on_matrix_mouse_move();
                return;
            end
            if isempty(obj.last_display_grid), return; end
            cp           = obj.ax.CurrentPoint;
            phi_cursor   = cp(1, 1);
            theta_cursor = cp(1, 2);
            xl = obj.ax.XLim;  yl = obj.ax.YLim;
            if phi_cursor   < xl(1) || phi_cursor   > xl(2) || ...
               theta_cursor < yl(1) || theta_cursor > yl(2)
                obj.hover_text_h.Visible = 'off';
                return;
            end
            obj.show_hover(phi_cursor, theta_cursor);
        end

        function on_matrix_mouse_move(obj)
            if isempty(obj.sparams) || ~strcmp(obj.sp_lower_dropdown.Value, 'matrix'), return; end
            cp = obj.sp_ax_lower.CurrentPoint;
            m = round(cp(1, 1));
            n = round(cp(1, 2));
            if m >= 1 && m <= obj.n_elements && n >= 1 && n <= obj.n_elements
                obj.show_matrix_hover(n, m);
            end
        end

        function show_matrix_hover(obj, n, m)
        % Readout of matrix cell (row n, column m) at the frequency shown.
            [S, freq_hz] = sparams_matrix_at(obj.sparams, obj.sp_matrix_freq_hz);
            value = S(n, m);
            obj.sp_hover_label.Text = sprintf('|S%d,%d| = %.2f dB   %s %+.1f%s   at %.6g MHz', ...
                obj.element_ports(n), obj.element_ports(m), 20 * log10(max(abs(value), 1e-12)), ...
                char(8736), rad2deg(angle(value)), char(176), freq_hz / 1e6);
        end

        function show_hover(obj, phi_cursor, theta_cursor)
        % Hover readout at the grid point nearest to (phi, theta) in degrees.
            [~, phi_idx]   = min(abs(obj.phi_deg   - phi_cursor));
            [~, theta_idx] = min(abs(obj.theta_deg - theta_cursor));
            val = obj.last_display_grid(theta_idx, phi_idx);
            symbol = 'D';
            if strcmp(obj.display_mode, ManualWeightsTuner.DISPLAY_ABSOLUTE)
                unit_str = 'dBi';
                if obj.is_effective_mode(), symbol = 'G_{eff}'; end
            else
                unit_str = 'dB';
            end
            obj.hover_text_h.String = sprintf( ...
                '\\theta = %.1f%s   \\phi = %.1f%s   %s = %+.2f %s', ...
                obj.theta_deg(theta_idx), char(176), obj.phi_deg(phi_idx), char(176), symbol, val, unit_str);
            obj.hover_text_h.Visible = 'on';
        end

        function on_close(obj)
            if isvalid(obj.fig)
                uiresume(obj.fig);
                delete(obj.fig);
            end
        end

    end % event handler methods

    % ══════════════════════════════════════════════════════════════
    % PRIVATE: RECOMPUTE AND REDRAW
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function recompute_and_redraw(obj)
        % Compute array factor + metrics, refresh all displays.
            w_power = sum(abs(obj.weights_complex) .^ 2);
            w_norm  = obj.weights_complex / sqrt(max(w_power, ManualWeightsTuner.LOG10_EPSILON));

            component_names = fieldnames(obj.element_pattern_stacks);
            af_components = struct();
            for k = 1:numel(component_names)
                af_components.(component_names{k}) = ...
                    compute_array_factor(w_norm, obj.element_pattern_stacks.(component_names{k}));
            end

            % Spherical total radiated power (CST partial-directivity normaliser).
            theta_rad = deg2rad(obj.theta_deg(:));
            if numel(theta_rad) > 1, dtheta_rad = mean(diff(theta_rad)); else, dtheta_rad = pi; end
            if numel(obj.phi_deg) > 1
                dphi_rad = deg2rad(mean(diff(obj.phi_deg(:))));
            else
                dphi_rad = 2 * pi;
            end
            sin_theta = sin(theta_rad);
            p_total = 0;
            for k = 1:numel(component_names)
                p_total = p_total + ManualWeightsTuner.sph_power( ...
                    af_components.(component_names{k}), sin_theta, dtheta_rad, dphi_rad);
            end

            if strcmp(obj.active_polarization, ManualWeightsTuner.POLARIZATION_TOTAL)
                power_linear_grid = zeros(size(obj.theta_deg, 1), numel(obj.phi_deg));
                for k = 1:numel(component_names)
                    power_linear_grid = power_linear_grid + abs(af_components.(component_names{k})) .^ 2;
                end
                metrics_array_factor = sqrt(power_linear_grid);
            else
                af = af_components.(obj.active_polarization);
                power_linear_grid    = abs(af) .^ 2;
                metrics_array_factor = af;
            end

            obj.dbi_grid = compute_directivity_dbi_grid( ...
                metrics_array_factor, obj.theta_deg, obj.phi_deg, p_total);

            obj.update_scan_results();
            gain_offset_db = obj.gain_offset_db();
            obj.update_colorbar_label();

            if strcmp(obj.display_mode, ManualWeightsTuner.DISPLAY_ABSOLUTE)
                grid_display = obj.dbi_grid + gain_offset_db;
                clim_min = obj.dbi_min_field.Value;
                clim_max = obj.dbi_max_field.Value;
                if clim_max <= clim_min
                    clim_min = ManualWeightsTuner.DEFAULT_DBI_MIN;
                    clim_max = ManualWeightsTuner.DEFAULT_DBI_MAX;
                end
                obj.cbar.Ticks = linspace(clim_min, clim_max, 5);
            else
                power_db_grid = 10 * log10(max(power_linear_grid, ManualWeightsTuner.LOG10_EPSILON));
                grid_display  = max(power_db_grid - max(power_db_grid(:)), ...
                    -ManualWeightsTuner.DYNAMIC_RANGE_DB);
                clim_min = -ManualWeightsTuner.DYNAMIC_RANGE_DB;
                clim_max =  0.0;
            end

            obj.update_heatmap(grid_display, clim_min, clim_max);

            directives = obj.get_directives_from_data();
            obj.update_directive_overlays(directives);

            ep_reference = obj.element_pattern_stacks.(component_names{1});
            metrics = evaluate_metrics( ...
                ep_reference, obj.theta_deg, obj.phi_deg, ...
                obj.weights_complex, directives, [], metrics_array_factor, p_total);
            obj.beam_theta_phi_deg = [metrics.global_peak_theta_deg, metrics.global_peak_phi_deg];
            obj.update_metrics_labels(metrics, gain_offset_db);
        end

        function update_heatmap(obj, grid, clim_min, clim_max)
            obj.last_display_grid  = grid;
            obj.heatmap_surf.CData = grid;
            caxis(obj.ax, [clim_min, clim_max]);  % [MATLAB] caxis (clim is R2022a+)
            drawnow limitrate;
        end

        function update_directive_overlays(obj, directives)
        % Remove old overlay artists; redraw contours + centre markers.
            ax_children = obj.ax.Children;
            to_delete   = ax_children(ax_children ~= obj.heatmap_surf & ...
                                      ax_children ~= obj.hover_text_h);
            delete(to_delete);

            if isempty(directives), return; end

            phys_masks = build_directive_physical_masks( ...
                obj.theta_deg, obj.phi_deg, directives);

            hold(obj.ax, 'on');
            for k = 1:numel(directives)
                d = directives{k};
                if strcmp(d.type, 'peak'), color = [0 0.55 0]; else, color = [0.85 0 0]; end

                mask = phys_masks{k};
                if any(mask(:))
                    contour(obj.ax, obj.phi_deg, obj.theta_deg, double(mask), ...
                        [0.5 0.5], 'Color', color, 'LineWidth', 2);
                end

                phi_d = 0.0;
                if isfield(d, 'phi'), phi_d = d.phi; end
                s = scatter(obj.ax, phi_d, d.theta, 120, color, 'Marker', '+');
                s.LineWidth = 2;
            end
            hold(obj.ax, 'off');
        end

        function update_metrics_labels(obj, metrics, gain_offset_db)
        % Refresh fixed metric labels and inline directive result labels.
        % gain_offset_db shifts absolute values (0 in directivity mode, WP9);
        % null depths are relative to the peak and do not move.
        %
        % Uses char() for Greek letters because uilabel renders plain text
        % (not TeX/LaTeX), unlike uiaxes labels.
            th = char(952);   % θ
            ph = char(966);   % φ
            deg_s = char(176); % °

            obj.label_cost.Text = sprintf('%.4e', metrics.total_cost);
            unit = 'dBi';
            if obj.is_effective_mode(), unit = 'dBi eff'; end
            obj.label_peak.Text = sprintf('%+.2f %s', metrics.global_peak_dbi + gain_offset_db, unit);
            obj.label_peak_angle.Text = sprintf('%s=%.1f%s  %s=%.1f%s', ...
                th, metrics.global_peak_theta_deg, deg_s, ...
                ph, metrics.global_peak_phi_deg,   deg_s);
            obj.label_hpbw.Text = sprintf('%s:%.1f%s  %s:%.1f%s', ...
                th, metrics.hpbw_theta_deg, deg_s, ...
                ph, metrics.hpbw_phi_deg,   deg_s);

            dm = metrics.directive_metrics;
            for k = 1:numel(obj.directive_widget_rows)
                lbl = obj.directive_widget_rows{k}.metric_lbl;
                if k > numel(dm)
                    lbl.Text      = char(8212);
                    lbl.FontColor = [0.4 0.4 0.4];
                    continue;
                end
                d_met = dm(k);
                if strcmp(d_met.type, 'peak')
                    lbl.Text      = sprintf('%+.2f %s', d_met.gain_dbi + gain_offset_db, unit);
                    lbl.FontColor = [0 0.55 0];
                else
                    lbl.Text      = sprintf('%+.2f %s (%+.1f dBr)', ...
                        d_met.gain_dbi + gain_offset_db, unit, d_met.null_depth_db);
                    lbl.FontColor = [0.85 0 0];
                end
            end
        end

        function tf = is_effective_mode(obj)
            tf = strcmp(obj.gain_mode, ManualWeightsTuner.GAIN_EFFECTIVE) && ~isempty(obj.scan_result);
        end

        function offset_db = gain_offset_db(obj)
        % 10 log10(eta_scan * eta_rad) in effective mode, else 0.
            offset_db = 0;
            if obj.is_effective_mode()
                offset_db = obj.scan_result.effective_offset_db;
            end
        end

        function update_colorbar_label(obj)
        % Colorbar unit (on top of the bar) and what it means (in the axes title).
            eta = char(951);  dot = char(183);
            if ~strcmp(obj.display_mode, ManualWeightsTuner.DISPLAY_ABSOLUTE)
                unit = 'dB';   meaning = 'dB normalized to peak';
            elseif ~obj.is_effective_mode()
                unit = 'dBi';  meaning = 'dBi, absolute directivity';
            elseif isnan(obj.scan_result.eta_rad)
                unit = 'dBi';  meaning = 'dBi, effective gain (scan mismatch only)';
            else
                unit = 'dBi';  meaning = sprintf('dBi, effective gain (D %s %s_scan %s %s_rad)', ...
                    dot, eta, dot, eta);
            end
            obj.colorbar_meaning = meaning;
            obj.cbar.Title.String = unit;
            obj.ax.Title.String = sprintf('Array Factor %s %s   %s   %s', char(8212), ...
                obj.model_name, dot, meaning);
        end

        function update_scan_results(obj)
        % Recompute scan_metrics for the current weights and refresh the tab.
            obj.scan_result = [];
            if isempty(obj.sparams), return; end
            if any(obj.weights_complex ~= 0)
                obj.scan_result = scan_metrics(obj.sparams.S0, obj.weights_complex, ...
                    obj.sparams.z0_ohm, obj.scan_vswr_threshold, obj.scan_min_port_frac, ...
                    obj.element_power_w);
            end
            obj.refresh_scan_panel();
        end

        function refresh_scan_panel(obj)
            if isempty(obj.sc_table) || ~isvalid(obj.sc_table), return; end
            removeStyle(obj.sc_table);   % [MATLAB] uitable styles: R2019b+
            m = obj.scan_result;
            dash = char(8212);
            if isempty(m)
                obj.sc_table.Data = {};
                set([obj.sc_eta_label, obj.sc_rad_label, obj.sc_offset_label, obj.sc_worst_label], 'Text', dash);
                obj.sc_flag_label.Text = 'All weights are zero: nothing is driven.';
                obj.sc_flag_label.FontColor = [0.5 0.5 0.5];
                obj.sc_corporate_label.Text = '';
                return;
            end
            eta = char(951);  gam = char(915);
            vswr_th = obj.scan_vswr_threshold;

            % ── summary ──
            obj.sc_eta_label.Text = sprintf('%.3f %%  (%+.3f dB)', 100 * m.eta_scan, 10 * log10(max(m.eta_scan, realmin)));
            if isnan(m.eta_rad)
                obj.sc_rad_label.Text = 'n/a (.txt), taken as 1';
                obj.sc_rad_label.Tooltip = '.txt pattern exports carry no power data; the offset uses scan mismatch only.';
            else
                obj.sc_rad_label.Text = sprintf('%.3f %%  (%+.3f dB)', 100 * m.eta_rad, 10 * log10(m.eta_rad));
                obj.sc_rad_label.Tooltip = 'P_rad / P_acc from the .ffs headers, weighted by the power each port accepts now.';
            end
            obj.sc_offset_label.Text = sprintf('%+.3f dB   (effective gain G_eff = D %s %s_scan %s %s_rad)', ...
                m.effective_offset_db, char(183), eta, char(183), eta);
            labels = obj.element_labels();
            switch m.flag_level
                case 'red'
                    obj.sc_flag_label.Text = sprintf('RED %s %s reach%s VSWR %s %.2f', char(8212), ...
                        strjoin(labels(m.flagged), ', '), ManualWeightsTuner.plural_s(sum(m.flagged) == 1), char(8805), vswr_th);
                    obj.sc_flag_label.FontColor = [0.85 0.1 0.1];
                case 'amber'
                    obj.sc_flag_label.Text = sprintf('AMBER %s only low-drive %s reach VSWR %.2f', char(8212), ...
                        strjoin(labels(~m.is_off & m.gamma_mag >= m.gamma_threshold), ', '), vswr_th);
                    obj.sc_flag_label.FontColor = [0.9 0.55 0];
                otherwise
                    obj.sc_flag_label.Text = sprintf('GREEN %s no driven port reaches VSWR %.2f', char(8212), vswr_th);
                    obj.sc_flag_label.FontColor = [0.1 0.6 0.1];
            end
            if isnan(m.worst_port)
                obj.sc_worst_label.Text = 'no port above the drive floor';
            else
                k = m.worst_port;
                obj.sc_worst_label.Text = sprintf('%s:  |%s| = %.2f dB,  VSWR %s', labels{k}, gam, ...
                    20 * log10(m.gamma_mag(k)), ManualWeightsTuner.vswr_text(m.vswr(k), m.reverse_power(k)));
            end

            % ── table ──
            n = numel(m.gamma);
            w = obj.weights_complex;
            rows = cell(n, 9);
            for k = 1:n
                rows{k, 1} = labels{k};
                rows{k, 2} = sprintf('%.3f', abs(w(k)));
                rows{k, 3} = sprintf('%.1f', rad2deg(angle(w(k))));
                rows{k, 4} = sprintf('%.2f', 100 * m.drive_frac(k));
                if m.is_off(k)
                    coupled_db = 10 * log10(max(abs(m.reflected(k)) ^ 2 / sum(abs(w) .^ 2), realmin));
                    rows(k, 5:9) = {'off', dash, dash, sprintf('load: %.1f dB', coupled_db), dash};
                    continue;
                end
                z = m.z_active(k);
                rows{k, 5} = sprintf('%.2f', 20 * log10(max(m.gamma_mag(k), realmin)));
                rows{k, 6} = sprintf('%.3f', m.gamma_mag(k));
                rows{k, 7} = sprintf('%.1f', rad2deg(angle(m.gamma(k))));
                if isinf(z)
                    rows{k, 8} = 'open';
                else
                    rows{k, 8} = sprintf('%.1f %s j%.1f', real(z), ManualWeightsTuner.sign_char(imag(z)), abs(imag(z)));
                end
                rows{k, 9} = ManualWeightsTuner.vswr_text(m.vswr(k), m.reverse_power(k));
            end
            obj.sc_table.Data = rows;
            if any(m.flagged)
                addStyle(obj.sc_table, uistyle('BackgroundColor', [0.75 0.15 0.15], 'FontColor', [1 1 1]), ...
                    'row', find(m.flagged).');
            end
            dim = (m.low_drive | m.is_off) & ~m.flagged;
            if any(dim)
                addStyle(obj.sc_table, uistyle('FontColor', [0.55 0.55 0.55]), 'row', find(dim).');
            end

            % ── corporate feed ──
            obj.sc_corporate_label.Text = local_word_wrap(sprintf(['Corporate-feed view (one divider feeding all ports): ' ...
                '%s_total = %.4f %s %.1f%s, Z_total = %.1f %s j%.1f %s, common-port match %.3f %%, ' ...
                'absorbed in the divider %.3f %%'], gam, abs(m.gamma_total), char(8736), ...
                rad2deg(angle(m.gamma_total)), char(176), real(m.z_total), ...
                ManualWeightsTuner.sign_char(imag(m.z_total)), abs(imag(m.z_total)), char(937), ...
                100 * m.common_port_match, 100 * m.divider_absorbed), ...
                ManualWeightsTuner.MAIN_TEXT_WRAP_PX, 9);
        end

        function labels = element_labels(obj)
            labels = arrayfun(@(k) sprintf('%d [%d]', k - 1, obj.element_ports(k)), ...
                (1:obj.n_elements).', 'UniformOutput', false);
        end

    end % recompute methods

    % ══════════════════════════════════════════════════════════════
    % PRIVATE: HELPERS
    % ══════════════════════════════════════════════════════════════
    methods (Access = private)

        function directives = get_directives_from_data(obj)
            directives = {};
            for k = 1:numel(obj.directive_data)
                d = obj.directive_data{k};
                if ~ismember(d.type, {'peak', 'null'}), continue; end
                ds.type        = d.type;
                ds.theta       = d.theta;
                ds.phi         = d.phi;
                ds.theta_width = d.theta_width;
                ds.phi_width   = d.phi_width;
                ds.weight      = d.weight;
                ds.aggregation = d.aggregation;
                directives{end + 1} = ds; %#ok<AGROW>
            end
        end

        function sync_entries_to_weights(obj)
        % Sync all editfields and sliders to match weights_complex.
            obj.syncing_weight_display = true;
            for n = 1:obj.n_elements
                if obj.weights_complex(n) ~= 0
                    % A zero weight has no phase: keep the phase field as it is.
                    phase_deg = angle(obj.weights_complex(n)) * 180 / pi;
                    obj.phase_fields{n}.Value  = phase_deg;
                    obj.phase_sliders{n}.Value = max(ManualWeightsTuner.PHASE_SLIDER_MIN_DEG, ...
                        min(ManualWeightsTuner.PHASE_SLIDER_MAX_DEG, phase_deg));
                end
            end
            obj.syncing_weight_display = false;
            for n = 1:obj.n_elements
                obj.sync_amp_row(n);
            end
        end

        function sync_amp_row(obj, elem_idx)
        % Render element elem_idx's amplitude into its field and slider in the
        % current unit. Slider limits follow the unit.
            amplitude_linear = abs(obj.weights_complex(elem_idx));
            display_value    = obj.amplitude_to_display(amplitude_linear);
            slider_limits    = obj.amp_slider_limits();
            obj.syncing_weight_display = true;
            obj.amp_fields{elem_idx}.Value = display_value;
            ManualWeightsTuner.set_slider_value(obj.amp_sliders{elem_idx}, slider_limits, display_value);
            obj.syncing_weight_display = false;
        end

        function value = amplitude_to_display(obj, amplitude_linear)
        % Linear |w| -> value shown in the current unit (dB: 20 log10 |w|, -Inf when off).
            if strcmp(obj.amp_unit, ManualWeightsTuner.AMP_UNIT_DB)
                if amplitude_linear > 0
                    value = 20 * log10(amplitude_linear);
                else
                    value = -Inf;
                end
            else
                value = amplitude_linear;
            end
        end

        function amplitude_linear = display_to_amplitude(obj, value)
        % Value in the current unit -> linear |w| >= 0. dB at/below AMP_DB_FLOOR -> 0 (off).
            if strcmp(obj.amp_unit, ManualWeightsTuner.AMP_UNIT_DB)
                if value <= ManualWeightsTuner.AMP_DB_FLOOR
                    amplitude_linear = 0.0;
                else
                    amplitude_linear = 10 ^ (value / 20);
                end
            else
                amplitude_linear = max(0.0, value);
            end
        end

        function limits = amp_slider_limits(obj)
            if strcmp(obj.amp_unit, ManualWeightsTuner.AMP_UNIT_DB)
                limits = [ManualWeightsTuner.AMP_DB_SLIDER_MIN, ...
                          20 * log10(ManualWeightsTuner.AMP_SLIDER_MAX)];
            else
                limits = [ManualWeightsTuner.AMP_SLIDER_MIN, ManualWeightsTuner.AMP_SLIDER_MAX];
            end
        end

        function weights = parse_weights_csv(obj, filepath)
        % Parse a weights CSV and return a complex weight vector (N_elements x 1).
            T = readtable(filepath, 'Delimiter', ',');
            if ~ismember('amplitude', T.Properties.VariableNames)
                error('ManualWeightsTuner:BadCSV', 'CSV missing ''amplitude'' column.');
            end
            if ~ismember('phase_deg', T.Properties.VariableNames)
                error('ManualWeightsTuner:BadCSV', 'CSV missing ''phase_deg'' column.');
            end
            if height(T) ~= obj.n_elements
                error('ManualWeightsTuner:CountMismatch', ...
                    ['CSV has %d row(s) but %d element(s) loaded. ' ...
                     'Ensure the CSV matches element_patterns_dir in config.'], ...
                    height(T), obj.n_elements);
            end
            weights = T.amplitude(:) .* exp(1i * deg2rad(T.phase_deg(:)));
        end

        function set_status(obj, message)
            obj.status_label.Text = sprintf('  %s', message);
        end

        function update_status_count(obj)
            obj.set_status(sprintf('%d elements loaded  %s  %d directives active', ...
                obj.n_elements, char(183), numel(obj.directive_data)));
        end

        function error_text = load_sparams(obj)
        % Look for an .sNp next to the patterns and load it (load_array_sparams).
        % Never throws: a failed check disables the S-parameter features, sets
        % sparams_message, and returns the reason (for one alert) in error_text.
            error_text = '';
            sparams_cfg = [];
            if isfield(obj.config, 'sparams')
                sparams_cfg = obj.config.sparams;
            end
            try
                obj.sparams = load_array_sparams(obj.patterns_dir, obj.element_ports, ...
                    obj.pattern_frequency_hz, obj.element_power_w, sparams_cfg);
            catch exc
                obj.sparams = [];
                error_text = exc.message;
                obj.sparams_error_text = exc.message;
                obj.sparams_message = 'S-parameters: disabled (see S-Parameters tab)';
                return;
            end
            obj.sparams_error_text = '';
            if isempty(obj.sparams)
                obj.sparams_message = 'no S-parameter file';
            else
                [~, name, ext] = fileparts(obj.sparams.file);
                obj.sparams_message = sprintf('S-parameters: %s%s at %.6g MHz', ...
                    name, ext, obj.sparams.f0_hz / 1e6);
            end
        end

        function validate_config(obj)
            for key = {'element_patterns_dir', 'directives'}
                if ~isfield(obj.config, key{1})
                    error('ManualWeightsTuner:MissingKey', ...
                        'Required config key ''%s'' missing from config.yaml.', key{1});
                end
            end
        end

    end % helper methods

    % ══════════════════════════════════════════════════════════════
    % PRIVATE STATIC HELPERS
    % ══════════════════════════════════════════════════════════════
    methods (Access = private, Static)

        function s = vswr_text(vswr, is_reverse)
            if is_reverse
                s = 'reverse';
            elseif isinf(vswr)
                s = 'Inf';
            else
                s = sprintf('%.2f', vswr);
            end
        end

        function c = sign_char(x)
            if x < 0, c = char(8722); else, c = '+'; end
        end

        function s = on_off(is_on)
            if is_on, s = 'on'; else, s = 'off'; end
        end

        function s = plural_s(is_single)
            if is_single, s = 'es'; else, s = ''; end
        end

        function p = sph_power(af, sin_theta, dtheta, dphi)
        % Spherical integral of |AF|^2 sin(θ) for total radiated power.
            p = sum(abs(af) .^ 2 .* sin_theta, 'all') * dtheta * dphi;
        end

        function set_slider_value(slider, limits, value)
        % Set a uislider's Limits and Value together without ever leaving Value
        % outside Limits (which errors). Value is clamped into limits; -Inf
        % (an off element in dB) lands on the lower end.
            value = min(max(value, limits(1)), limits(2));
            slider.Limits = [min(limits(1), slider.Value), max(limits(2), slider.Value)];
            slider.Value  = value;
            slider.Limits = limits;
        end

        function b = dir_basename(p)
        % Return the last path component of a directory path string.
            p_clean = strtrim(p);
            while ~isempty(p_clean) && (p_clean(end) == '/' || p_clean(end) == '\')
                p_clean = p_clean(1:end - 1);
            end
            parts = strsplit(p_clean, {filesep, '/', '\'});
            b = parts{end};
            if isempty(b) && numel(parts) > 1, b = parts{end - 1}; end
        end

        function text = format_directives_yaml(directives)
        % Serialize a cell array of directive structs (as returned by
        % get_directives_from_data) into a YAML "directives:" block
        % compatible with read_config_yaml.
            lines = {'directives:'};
            for k = 1:numel(directives)
                d = directives{k};
                lines{end + 1} = sprintf('  - type: "%s"', d.type); %#ok<AGROW>
                lines{end + 1} = sprintf('    theta: %g', d.theta); %#ok<AGROW>
                lines{end + 1} = sprintf('    phi: %g', d.phi); %#ok<AGROW>
                lines{end + 1} = sprintf('    theta_width: %g', d.theta_width); %#ok<AGROW>
                lines{end + 1} = sprintf('    phi_width: %g', d.phi_width); %#ok<AGROW>
                lines{end + 1} = sprintf('    weight: %g', d.weight); %#ok<AGROW>
                lines{end + 1} = sprintf('    aggregation: "%s"', d.aggregation); %#ok<AGROW>
            end
            text = strjoin(lines, newline);
        end

        function text = format_optimizer_yaml(opt_cfg)
        % Serialize the optimizer settings struct into a YAML "optimizer:"
        % block compatible with read_config_yaml.
            lines = {'optimizer:'};
            lines{end + 1} = sprintf('  max_iterations: %d', round(opt_cfg.max_iterations));
            lines{end + 1} = sprintf('  cost_tolerance: %g', opt_cfg.cost_tolerance);
            lines{end + 1} = sprintf('  gradient_tolerance: %g', opt_cfg.gradient_tolerance);
            lines{end + 1} = sprintf('  n_restarts: %d', round(opt_cfg.n_restarts));
            if isempty(opt_cfg.amplitude_bounds)
                lines{end + 1} = '  amplitude_bounds: null';
            else
                lines{end + 1} = sprintf('  amplitude_bounds: [%g, %g]', ...
                    opt_cfg.amplitude_bounds(1), opt_cfg.amplitude_bounds(2));
            end
            lines{end + 1} = sprintf('  phase_only: %s', ManualWeightsTuner.bool_str(opt_cfg.phase_only));
            lines{end + 1} = sprintf('  amplitude_only: %s', ManualWeightsTuner.bool_str(opt_cfg.amplitude_only));
            lines{end + 1} = sprintf('  use_uniform_init: %s', ManualWeightsTuner.bool_str(opt_cfg.use_uniform_init));
            lines{end + 1} = sprintf('  use_single_element_init: %s', ManualWeightsTuner.bool_str(opt_cfg.use_single_element_init));
            text = strjoin(lines, newline);
        end

        function s = bool_str(tf)
            if tf, s = 'true'; else, s = 'false'; end
        end

        function raw = replace_yaml_section(raw, key, replacement_text)
        % Replace the top-level "key:" block (the key line through the line
        % before the next top-level "name:" key) in raw YAML text with
        % replacement_text. Used to splice updated directives/optimizer
        % blocks into a temp copy of config.yaml before running the optimizer.
            rawlines = regexp(raw, '\r\n|\r|\n', 'split');
            start_idx = find(~cellfun(@isempty, regexp(rawlines, ['^' key ':'], 'once')), 1);
            if isempty(start_idx)
                % Key not present: append the new block at the end.
                raw = [raw, newline, replacement_text, newline];
                return;
            end
            end_idx = numel(rawlines) + 1;
            for i = (start_idx + 1):numel(rawlines)
                if ~isempty(regexp(rawlines{i}, '^[A-Za-z_][A-Za-z0-9_]*:', 'once'))
                    end_idx = i;
                    break;
                end
            end
            new_lines = [rawlines(1:start_idx - 1), strsplit(replacement_text, newline), rawlines(end_idx:end)];
            raw = strjoin(new_lines, newline);
        end

    end % static methods

end % classdef


% ── File-level helper: thin separator panel in a toolbar grid ─────
function mk_sep(parent_grid, col_index)
    p = uipanel(parent_grid, 'BorderType', 'none', 'BackgroundColor', [0.6 0.6 0.6]);
    p.Layout.Column = col_index;
end

% ── File-level helper: right-aligned label at an absolute position ──
function lbl = mk_label_pos(parent, x, y, w, h, text)
    lbl = uilabel(parent, 'Text', text, 'FontSize', 10, ...
        'HorizontalAlignment', 'right', 'Position', [x y w h]);
end

% ── File-level helper: wrapped description label at an absolute position ──
function lbl = mk_desc_pos(parent, x, y, w, h, text)
    % [MATLAB] uilabel 'WordWrap' is R2020b+. For R2020a we pre-wrap the
    % text into a cellstr (rendered as multiple lines) using an estimated
    % character-per-line count derived from the label width and font size.
    font_size = 9;
    wrapped   = local_word_wrap(text, w, font_size);
    lbl = uilabel(parent, 'Text', wrapped, 'FontSize', font_size, ...
        'FontColor', [0.5 0.5 0.5], ...
        'VerticalAlignment', 'top', 'Position', [x y w h]);
end

% ── File-level helper: greedy word-wrap to fit a pixel width ──────────
function lines = local_word_wrap(text, width_px, font_size)
    % Estimate average glyph width (~0.55 * font size for a proportional
    % font) and wrap on whitespace. Returns a cellstr, one entry per line.
    chars_per_line = max(1, floor(width_px / (0.55 * font_size)));
    words = strsplit(char(text));
    lines = {};
    current = '';
    for wi = 1:numel(words)
        word = words{wi};
        if isempty(current)
            candidate = word;
        else
            candidate = [current ' ' word];
        end
        if numel(candidate) > chars_per_line && ~isempty(current)
            lines{end+1} = current; %#ok<AGROW>
            current = word;
        else
            current = candidate;
        end
    end
    if ~isempty(current)
        lines{end+1} = current; %#ok<AGROW>
    end
    if isempty(lines)
        lines = {''};
    end
end

% ── File-level helper: read optional config field with default ────
function val = cfg_get(s, name, default)
    if isfield(s, name) && ~isempty(s.(name))
        val = s.(name);
    else
        val = default;
    end
end
