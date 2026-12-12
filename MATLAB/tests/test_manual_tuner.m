function tests = test_manual_tuner
% TEST_MANUAL_TUNER  Headless tests of ManualWeightsTuner features added for the
% customer feedback (docs/Optimizer/tuner_sparams_plan.md). Builds the real UI
% (no run(), so nothing blocks) and drives the real widget callbacks.
tests = functiontests(localfunctions);
end


function setupOnce(testCase)
here = fileparts(mfilename('fullpath'));
addpath(fullfile(fileparts(here), 'matlab_utils'));
root = fileparts(fileparts(here));
testCase.TestData.root = root;
work = fullfile(tempdir, ['matlab_tuner_test_' char(java.util.UUID.randomUUID)]);
mkdir(work);
testCase.TestData.work = work;
end


function teardownOnce(testCase)
if isfolder(testCase.TestData.work)
    rmdir(testCase.TestData.work, 's');
end
end


function teardown(testCase)
% Close the tuner built by the test (if any).
if isfield(testCase.TestData, 'tuner') && ~isempty(testCase.TestData.tuner)
    s = testCase.TestData.tuner.test_access();
    if isvalid(s.fig), delete(s.fig); end
    testCase.TestData.tuner = [];
end
end


% ── helpers ───────────────────────────────────────────────────────

function cfg_path = write_config(testCase, data_dir, extra_lines)
if nargin < 3, extra_lines = {}; end
cfg_path = fullfile(testCase.TestData.work, ...
    sprintf('cfg_%s.yaml', char(java.util.UUID.randomUUID)));
lines = [{ ...
    ['element_patterns_dir: "' strrep(data_dir, '\', '/') '"'], ...
    'polarization: "copol"', ...
    'directives:', ...
    '  - type: "peak"', ...
    '    theta: 0.0', ...
    '    phi: 0.0', ...
    '    theta_width: 20.0', ...
    '    phi_width: 20.0', ...
    '    weight: 1.0'}, extra_lines];
fid = fopen(cfg_path, 'w');
fprintf(fid, '%s\n', lines{:});
fclose(fid);
end


function tuner = make_tuner(testCase, data_folder_name, extra_lines)
if nargin < 3, extra_lines = {}; end
data_dir = fullfile(testCase.TestData.root, 'data', data_folder_name);
tuner = ManualWeightsTuner(write_config(testCase, data_dir, extra_lines));
testCase.TestData.tuner = tuner;
end


function row = expected_controls_row(s)
% S-Parameters controls row height for the tab's current width: 24 px, plus
% room for a scroll bar when the fixed-width controls do not fit.
widths = s.sp_controls_grid.ColumnWidth;
needed = sum([widths{:}]) + s.sp_controls_grid.ColumnSpacing * (numel(widths) - 1) ...
    + sum(s.sp_grid.Padding([1 3]));
if s.sparams_tab.Position(3) < needed
    row = 24 + 20;   % ManualWeightsTuner.SCROLLBAR_ROOM_PX
else
    row = 24;
end
end


function wait_for(condition)
% Give an asynchronous UI layout up to 3 s to reach the condition. Returns
% either way; the caller's verification reports a condition never reached.
TIMEOUT_S = 3;
t0 = tic;
drawnow;
while ~condition() && toc(t0) < TIMEOUT_S
    pause(0.05);
    drawnow;
end
end


function verify_app_icon(testCase, fig)
if ~isprop(fig, 'Icon')
    return;   % R2020a: no Icon property, apply_app_icon leaves the window alone
end
[~, name, ext] = fileparts(char(fig.Icon));
verifyEqual(testCase, [name ext], 'optimizer_app_icon.png');
end


function set_field(field, value)
field.Value = value;
field.ValueChangedFcn(field, []);
end


function push(fig, text)
btn = findall(fig, 'Type', 'uibutton', 'Text', text);
assert(numel(btn) == 1, 'Expected one button ''%s'', found %d.', text, numel(btn));
btn.ButtonPushedFcn(btn, []);
end


function toggle_db(s, is_db)
s.amp_unit_btn.Value = is_db;
s.amp_unit_btn.ValueChangedFcn(s.amp_unit_btn, []);
end


% ── WP1: normalization buttons ────────────────────────────────────

function test_power_normalization(testCase)
tuner = make_tuner(testCase, 'spacing0.6');
s = tuner.test_access();
amps   = linspace(0.2, 1.8, numel(s.amp_fields));
phases = linspace(-150, 150, numel(s.amp_fields));
for n = 1:numel(s.amp_fields)
    set_field(s.phase_fields{n}, phases(n));
    set_field(s.amp_fields{n}, amps(n));
end
before = tuner.test_access();

push(before.fig, sprintf('%s|w|%s = 1', char(931), char(178)));
after = tuner.test_access();

verifyEqual(testCase, sum(abs(after.weights_complex) .^ 2), 1, 'AbsTol', 1e-12);
verifyEqual(testCase, angle(after.weights_complex), angle(before.weights_complex), 'AbsTol', 1e-12);
verifyEqual(testCase, abs(after.weights_complex) ./ abs(before.weights_complex), ...
    ones(numel(amps), 1) / norm(before.weights_complex), 'RelTol', 1e-12);
% The pattern (directivity) does not depend on the overall scale.
verifyEqual(testCase, after.dbi_grid, before.dbi_grid, 'AbsTol', 1e-9);
% Fields show the rescaled values.
verifyEqual(testCase, after.amp_fields{3}.Value, abs(after.weights_complex(3)), 'AbsTol', 1e-12);
verifySubstring(testCase, after.status_text, 'rescaled');
end


function test_max_normalization(testCase)
tuner = make_tuner(testCase, 'spacing0.6');
s = tuner.test_access();
set_field(s.amp_fields{2}, 0.25);
set_field(s.amp_fields{5}, 0.5);
before = tuner.test_access();

push(s.fig, 'max|w| = 1');
after = tuner.test_access();

verifyEqual(testCase, max(abs(after.weights_complex)), 1, 'AbsTol', 1e-12);
verifyEqual(testCase, abs(after.weights_complex(2)), 0.25, 'AbsTol', 1e-12);
verifyEqual(testCase, after.dbi_grid, before.dbi_grid, 'AbsTol', 1e-9);

% A second rescale is a no-op.
push(s.fig, 'max|w| = 1');
verifyEqual(testCase, tuner.test_access().weights_complex, after.weights_complex, 'AbsTol', 1e-15);
end


function test_normalization_all_zero(testCase)
tuner = make_tuner(testCase, 'spacing0.6');
s = tuner.test_access();
for n = 1:numel(s.amp_fields)
    set_field(s.amp_fields{n}, 0);
end
push(s.fig, 'max|w| = 1');   % must not error
push(s.fig, sprintf('%s|w|%s = 1', char(931), char(178)));
after = tuner.test_access();
verifyTrue(testCase, all(after.weights_complex == 0));
verifySubstring(testCase, after.status_text, 'every amplitude is zero');
end


function test_max_normalize_weights_unit(testCase)
w = [0.5; -2i; 1 + 1i];
w_norm = max_normalize_weights(w);
verifyEqual(testCase, max(abs(w_norm)), 1, 'AbsTol', 1e-15);
verifyEqual(testCase, angle(w_norm), angle(w), 'AbsTol', 1e-15);
verifyError(testCase, @() max_normalize_weights(zeros(3, 1)), 'max_normalize_weights:AllZero');
end


% ── WP2: dB / linear toggle ───────────────────────────────────────

function test_db_toggle_display(testCase)
tuner = make_tuner(testCase, 'spacing0.6');
s = tuner.test_access();
set_field(s.amp_fields{1}, 0.5);
set_field(s.amp_fields{2}, 0);
before = tuner.test_access();

toggle_db(s, true);
s = tuner.test_access();
verifyEqual(testCase, s.amp_unit, 'dB');
verifyEqual(testCase, s.amp_header.Text, 'Amp (dB)');
verifyEqual(testCase, s.amp_fields{1}.Value, 20 * log10(0.5), 'AbsTol', 1e-12);
verifyEqual(testCase, s.amp_fields{2}.Value, -Inf);
verifyEqual(testCase, s.amp_fields{3}.Value, 0, 'AbsTol', 1e-12);
% Slider in dB: off element sits on the lower end, others at their dB value.
verifyEqual(testCase, s.amp_sliders{2}.Value, s.amp_sliders{2}.Limits(1));
verifyEqual(testCase, s.amp_sliders{1}.Value, 20 * log10(0.5), 'AbsTol', 1e-12);
% The toggle never changes the weights.
verifyEqual(testCase, s.weights_complex, before.weights_complex);

toggle_db(s, false);
s = tuner.test_access();
verifyEqual(testCase, s.amp_fields{1}.Value, 0.5, 'AbsTol', 1e-12);
verifyEqual(testCase, s.amp_fields{2}.Value, 0);
verifyEqual(testCase, s.amp_sliders{1}.Limits, [0 2]);
end


function test_db_entry(testCase)
tuner = make_tuner(testCase, 'spacing0.6');
s = tuner.test_access();
toggle_db(s, true);

set_field(s.amp_fields{1}, -6);
verifyEqual(testCase, abs(tuner.test_access().weights_complex(1)), 10 ^ (-6 / 20), 'RelTol', 1e-12);

% At/below the floor -> off, shown as -Inf.
set_field(s.amp_fields{1}, -60);
s = tuner.test_access();
verifyEqual(testCase, abs(s.weights_complex(1)), 0);
verifyEqual(testCase, s.amp_fields{1}.Value, -Inf);

% Typing -Inf is accepted too.
set_field(s.amp_fields{4}, -Inf);
verifyEqual(testCase, abs(tuner.test_access().weights_complex(4)), 0);

% Positive dB above the slider range: weight follows the entry, slider clamps.
set_field(s.amp_fields{3}, 12);
s = tuner.test_access();
verifyEqual(testCase, abs(s.weights_complex(3)), 10 ^ (12 / 20), 'RelTol', 1e-12);
verifyEqual(testCase, s.amp_sliders{3}.Value, s.amp_sliders{3}.Limits(2));
end


function test_negative_linear_entry_clamps(testCase)
tuner = make_tuner(testCase, 'spacing0.6');
s = tuner.test_access();
set_field(s.amp_fields{1}, -0.3);
s = tuner.test_access();
verifyEqual(testCase, abs(s.weights_complex(1)), 0);
verifyEqual(testCase, s.amp_fields{1}.Value, 0);
end


function test_phase_survives_off_and_on(testCase)
% Regression: switching an element off (|w| = 0) used to lose its phase,
% because the phase was read back from angle(w) = 0.
tuner = make_tuner(testCase, 'spacing0.6');
s = tuner.test_access();
set_field(s.phase_fields{2}, 45);
set_field(s.amp_fields{2}, 0);
set_field(s.amp_fields{2}, 1);
verifyEqual(testCase, rad2deg(angle(tuner.test_access().weights_complex(2))), 45, 'AbsTol', 1e-12);
end


function test_slider_in_db(testCase)
tuner = make_tuner(testCase, 'spacing0.6');
s = tuner.test_access();
toggle_db(s, true);
s = tuner.test_access();
slider = s.amp_sliders{1};
verifyEqual(testCase, slider.Limits, [-40, 20 * log10(2)], 'AbsTol', 1e-12);
slider.Value = -20;
slider.ValueChangedFcn(slider, []);
s = tuner.test_access();
verifyEqual(testCase, abs(s.weights_complex(1)), 0.1, 'RelTol', 1e-12);
verifyEqual(testCase, s.amp_fields{1}.Value, -20, 'AbsTol', 1e-12);
end


% ── WP3: .ffs element patterns ────────────────────────────────────

function test_parse_ffs_file_values(testCase)
% Raw-file check: first data rows of element [1] of irregular_4_on_beast.
file = fullfile(testCase.TestData.root, 'data', 'irregular_4_on_beast', ...
    'farfield_source_(f=2400)_[1].ffs');
p = parse_ffs_file(file);
verifySize(testCase, p.E_abs, [181 360]);
verifyEqual(testCase, p.theta_deg([1 end]).', [0 180]);
verifyEqual(testCase, p.phi_deg([1 end]).', [0 359]);
verifyEqual(testCase, sort(fieldnames(p.components)).', {'Phi', 'Theta'});
% "0.000 0.000 -1.25887623e+01 -1.00215731e+01 -2.40044091e-02 -1.94677889e-01"
verifyEqual(testCase, p.components.Theta.complex(1, 1), -12.5887623 - 10.0215731i, 'AbsTol', 1e-7);
verifyEqual(testCase, p.components.Phi.complex(1, 1), -0.0240044091 - 0.194677889i, 'AbsTol', 1e-10);
% "0.000 8.000 9.33256626e+00 -1.30073547e+01 ..."  (theta is the fast axis)
verifyEqual(testCase, p.components.Theta.complex(9, 1), 9.33256626 - 13.0073547i, 'AbsTol', 1e-7);
verifyEqual(testCase, [p.power_radiated_w p.power_accepted_w p.power_stimulated_w], ...
    [0.4911918 0.4946783 0.5], 'AbsTol', 1e-7);
verifyEqual(testCase, p.frequency_hz, 2.4e9);
verifyEqual(testCase, p.E_abs, sqrt(abs(p.components.Theta.complex) .^ 2 + ...
    abs(p.components.Phi.complex) .^ 2), 'RelTol', 1e-12);
verifyGreaterThanOrEqual(testCase, min(p.axial_ratio(:)), 1);
end


function test_load_ffs_folder(testCase)
P = load_element_patterns(fullfile(testCase.TestData.root, 'data', 'irregular_4_on_beast'));
verifyEqual(testCase, [P.element_index], [1 2 3 4 24 25 26 27 28 29 30]);
verifyEqual(testCase, unique({P.file_format}), {'ffs'});
verifyEqual(testCase, [P.frequency_hz], repmat(2.4e9, 1, 11));
% Same field as the anti-jam loader (bit-for-bit).
addpath(fullfile(testCase.TestData.root, 'MATLAB', 'antijam_clear'));
reference = load_ffs_array(fullfile(testCase.TestData.root, 'data', 'irregular_4_on_beast'), 'Theta');
verifyEqual(testCase, stack_component(P, 'Theta'), reference);
end


function test_load_txt_folder_metadata(testCase)
P = load_element_patterns(fullfile(testCase.TestData.root, 'data', 'spacing0.6'));
verifyEqual(testCase, [P.element_index], 1:16);
verifyEqual(testCase, unique({P.file_format}), {'txt'});
verifyTrue(testCase, all(isnan([P.frequency_hz])));
verifyTrue(testCase, all(isnan([P.power_stimulated_w])));
end


function test_load_refuses_sweep_and_mixed(testCase)
verifyError(testCase, @() load_element_patterns( ...
    fullfile(testCase.TestData.root, 'data', 'Sparse_sweep')), 'load_element_patterns:DuplicateIndex');
mixed = fullfile(testCase.TestData.work, 'mixed');
mkdir(mixed);
copyfile(fullfile(testCase.TestData.root, 'data', 'Dipole', '*.txt'), mixed);
copyfile(fullfile(testCase.TestData.root, 'data', 'irregular_4_on_beast', ...
    'farfield_source_(f=2400)_[1].ffs'), mixed);
verifyError(testCase, @() load_element_patterns(mixed), 'load_element_patterns:MixedFormats');
end


function test_tuner_on_ffs_folder(testCase)
tuner = make_tuner(testCase, 'irregular_4_on_beast');
s = tuner.test_access();
verifyEqual(testCase, numel(s.amp_fields), 11);
verifyEqual(testCase, s.element_ports(:).', [1 2 3 4 24 25 26 27 28 29 30]);
verifyEqual(testCase, s.pattern_format, 'ffs');
verifyEqual(testCase, s.pattern_frequency_hz, 2.4e9);
verifyEqual(testCase, s.element_power_w(1, :), [0.4911918 0.4946783 0.5], 'AbsTol', 1e-7);
verifyEqual(testCase, sort(s.polarization_options(:)).', {'Phi', 'Theta', 'total'});
% Uniform weights on 11 elements: peak directivity is finite and physical (< 10log10(11)+element gain).
peak = max(s.dbi_grid(:));
verifyTrue(testCase, isfinite(peak) && peak > 0 && peak < 25);
% Port numbers appear in the element labels.
labels = findall(s.fig, 'Type', 'uilabel', 'Text', '4 [24]');
verifyNumElements(testCase, labels, 1);
end


% ── WP4: S-parameter detection in the tuner ───────────────────────

function lines = sparams_config_lines(freq_unit_override)
lines = { ...
    'sparams:', ...
    sprintf('  freq_unit_override: %s', freq_unit_override), ...
    '  pattern_frequency_hz: null', ...
    '  vswr_flag_threshold: 3.0', ...
    '  flag_min_port_power_frac: 0.01', ...
    '  consistency_minor_db: 0.01', ...
    '  consistency_warn_db: 0.5', ...
    '  sweep_theta_max_deg: 60.0', ...
    '  sweep_theta_step_deg: 2.0', ...
    '  sweep_phi_step_deg: 5.0'};
end


function test_tuner_loads_sparams(testCase)
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('"MHz"'));
s = tuner.test_access();
verifyNotEmpty(testCase, s.sparams);
verifyEqual(testCase, size(s.sparams.S0), [11 11]);
verifySubstring(testCase, s.sparams_message, 'wifi_irregular_array_4_spacing_test.s11p');
verifyEmpty(testCase, s.sparams_error_text);
end


function test_tuner_sparams_disabled_not_fatal(testCase)
% Header unit trusted -> frequency check fails; the tuner still works.
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('null'));
s = tuner.test_access();
verifyEmpty(testCase, s.sparams);
verifySubstring(testCase, s.sparams_error_text, 'freq_unit_override');
verifySubstring(testCase, s.sparams_message, 'disabled');
verifyTrue(testCase, isfinite(max(s.dbi_grid(:))));
end


% ── WP6: S-Parameters tab ─────────────────────────────────────────

function set_dropdown(dd, value)
dd.Value = value;
dd.ValueChangedFcn(dd, []);
end


function test_sparams_tab(testCase)
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('"MHz"'));
s = tuner.test_access();
verifyNumElements(testCase, findall(s.fig, 'Type', 'uitab', 'Title', 'S-Parameters'), 1);
% Element 0 [1]: one trace per port (11), the reflection thick.
lines_mag = findobj(s.sp_ax_mag, 'Type', 'line');
verifyNumElements(testCase, lines_mag, 11);
verifyEqual(testCase, max([lines_mag.LineWidth]), 2.2);
verifySubstring(testCase, s.sp_readout_label.Text{1}, 'Port 1 at 2400 MHz');
% Pick element 4 [24]: readout and title follow.
set_dropdown(s.sp_elem_dropdown, 5);
s = tuner.test_access();
verifySubstring(testCase, strjoin(s.sp_readout_label.Text, ' '), '|S24,24| = -21.57 dB');
verifySubstring(testCase, s.sp_ax_mag.Title.String, 'Port 24');
thick = findobj(s.sp_ax_mag, 'Type', 'line', 'LineWidth', 2.2);
% The thick trace is S24,24: its value at 2.4 GHz matches the readout.
% |S| moves ~0.33 dB/MHz here, so compare at 2400 MHz itself, not the nearest sample.
verifyEqual(testCase, interp1(thick.XData, thick.YData, 2400), -21.57, 'AbsTol', 0.05);
% Span: f0 +/- 10 % by default, full band on request.
verifyEqual(testCase, s.sp_ax_mag.XLim, [2160 2640], 'AbsTol', 1e-9);
set_dropdown(s.sp_span_dropdown, 'full');
verifyEqual(testCase, s.sp_ax_mag.XLim, [300 3000], 'AbsTol', 1e-3);
verifyEqual(testCase, s.sp_ax_lower.XLim, [300 3000], 'AbsTol', 1e-3);
% Lower plot: coupling matrix image.
set_dropdown(s.sp_lower_dropdown, 'matrix');
verifyNumElements(testCase, findobj(s.sp_ax_lower, 'Type', 'image'), 1);
set_dropdown(s.sp_lower_dropdown, 'phase');
verifyEmpty(testCase, findobj(s.sp_ax_lower, 'Type', 'image'));
% Pop-out window opens with the same plots.
before = findall(groot, 'Type', 'figure');
push(s.fig, 'Pop out');
after = findall(groot, 'Type', 'figure');
pop = setdiff(after, before);
verifyNumElements(testCase, pop, 1);
verifyNumElements(testCase, findobj(pop, 'Type', 'line'), 22);   % 11 |S| + 11 phase traces
verify_app_icon(testCase, pop);
delete(pop);
end


function test_app_icon(testCase)
% The main window carries the app icon (uifigure Icon exists from R2020b).
tuner = make_tuner(testCase, 'Dipole');
s = tuner.test_access();
verify_app_icon(testCase, s.fig);
end


function test_sparams_tabs_beside_pattern(testCase)
% S-Parameters and Scan Parameters are tabs of the left column, next to the
% pattern; the right column keeps Directives / Optimization / Metrics.
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('"MHz"'));
s = tuner.test_access();
verifyEqual(testCase, {s.main_tabgroup.Children.Title}, ...
    {'2-D Radiation Pattern', 'S-Parameters', 'Scan Parameters'});
right = findall(s.fig, 'Type', 'uitab', 'Title', 'Directives');
verifyEqual(testCase, {right.Parent.Children.Title}, {'Directives', 'Optimization', 'Metrics'});
end


function test_sparams_matrix_frequency_and_hover(testCase)
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('"MHz"'));
s = tuner.test_access();
% Phase view: the slider and f0 button do nothing and are disabled.
verifyEqual(testCase, char(s.sp_freq_slider.Enable), 'off');
set_dropdown(s.sp_lower_dropdown, 'matrix');
s = tuner.test_access();
verifyEqual(testCase, char(s.sp_freq_slider.Enable), 'on');
verifyEqual(testCase, s.sp_freq_slider.Limits, [2160 2640], 'AbsTol', 1e-9);
verifyEqual(testCase, s.sp_freq_label.Text, '2400 MHz (f0)');
c_limits_f0 = caxis(s.sp_ax_lower);
% Slide: the matrix snaps to the nearest file sample and shows its data.
tuner.set_matrix_frequency_for_test(2301e6, true);
s = tuner.test_access();
[~, k] = min(abs(s.sparams.f_hz - 2301e6));
verifyEqual(testCase, s.sp_matrix_freq_hz, s.sparams.f_hz(k));
verifyEqual(testCase, s.sp_freq_slider.Value, s.sparams.f_hz(k) / 1e6, 'AbsTol', 1e-9);
img = findobj(s.sp_ax_lower, 'Type', 'image');
verifyEqual(testCase, img.CData, 20 * log10(abs(s.sparams.S_band(:, :, k))), 'AbsTol', 1e-9);
verifyEqual(testCase, caxis(s.sp_ax_lower), c_limits_f0);   % colour scale kept while sliding
marker = findobj(s.sp_ax_mag, 'Tag', 'matrix_freq_marker');
verifyEqual(testCase, char(marker.Visible), 'on');
verifyEqual(testCase, marker.Value, s.sparams.f_hz(k) / 1e6, 'AbsTol', 1e-9);
% Hover readout of a cell at that frequency: element 4 [24] row, element 2 [3] column.
tuner.matrix_hover_at(5, 3);
s = tuner.test_access();
expected = sprintf('|S24,3| = %.2f dB', 20 * log10(abs(s.sparams.S_band(5, 3, k))));
verifySubstring(testCase, s.sp_hover_label.Text, expected);
verifySubstring(testCase, s.sp_hover_label.Text, sprintf('at %.6g MHz', s.sparams.f_hz(k) / 1e6));
% Set to f0: back to the interpolated S0.
push(s.fig, 'Set to f0');
s = tuner.test_access();
verifyEqual(testCase, s.sp_matrix_freq_hz, s.sparams.f0_hz);
img = findobj(s.sp_ax_lower, 'Type', 'image');
verifyEqual(testCase, img.CData, 20 * log10(abs(s.sparams.S0)), 'AbsTol', 1e-9);
verifyEqual(testCase, char(findobj(s.sp_ax_mag, 'Tag', 'matrix_freq_marker').Visible), 'off');
tuner.matrix_hover_at(5, 5);
s = tuner.test_access();
verifySubstring(testCase, s.sp_hover_label.Text, '|S24,24| = -21.57 dB');
end


function test_sparams_fixed_axis_limits(testCase)
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('"MHz"'));
s = tuner.test_access();
auto_limits = s.sp_ax_mag.YLim;
% Auto: the fields show what auto chose and are disabled.
verifyEqual(testCase, [s.sp_ymin_field.Value, s.sp_ymax_field.Value], auto_limits);
verifyEqual(testCase, char(s.sp_ymin_field.Enable), 'off');
set_dropdown(s.sp_ymode_dropdown, 'fixed');
verifyEqual(testCase, char(s.sp_ymin_field.Enable), 'on');
set_field(s.sp_ymin_field, -70);
set_field(s.sp_ymax_field, 5);
verifyEqual(testCase, s.sp_ax_mag.YLim, [-70 5]);
% The limits stay when the element changes, and also set the matrix colours.
set_dropdown(s.sp_elem_dropdown, 5);
verifyEqual(testCase, s.sp_ax_mag.YLim, [-70 5]);
set_dropdown(s.sp_lower_dropdown, 'matrix');
verifyEqual(testCase, caxis(s.sp_ax_lower), [-70 5]);
% Lower >= upper is refused and the field goes back.
s.sp_ymin_field.Value = 10;
s.sp_ymin_field.ValueChangedFcn(s.sp_ymin_field, struct('PreviousValue', -70));
verifyEqual(testCase, s.sp_ymin_field.Value, -70);
verifyEqual(testCase, s.sp_ax_mag.YLim, [-70 5]);
% Back to auto.
set_dropdown(s.sp_ymode_dropdown, 'auto');
verifyNotEqual(testCase, s.sp_ax_mag.YLim, [-70 5]);
end


function test_sparams_layout_compact(testCase)
% Round 3: fixed-width scrollable controls row, phase plot as wide as the |S|
% plot (hidden copy of its legend), matrix full width, compact scan table.
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('"MHz"'));
s = tuner.test_access();
widths = s.sp_controls_grid.ColumnWidth;
verifyTrue(testCase, all(cellfun(@isnumeric, widths)));   % no '1x': the row scrolls instead
verifyEqual(testCase, char(s.sp_controls_grid.Scrollable), 'on');
% Phase view: a hidden legend with the same entries as the |S| legend.
ghost = s.sp_ax_lower.Legend;
verifyNotEmpty(testCase, ghost);
verifyEqual(testCase, ghost.Tag, 'width_spacer');
verifyEqual(testCase, char(ghost.Visible), 'off');
verifyEqual(testCase, ghost.String, s.sp_ax_mag.Legend.String);
verifyEqual(testCase, ghost.NumColumns, s.sp_ax_mag.Legend.NumColumns);
% Matrix view: no spacer legend.
set_dropdown(s.sp_lower_dropdown, 'matrix');
verifyEmpty(testCase, s.sp_ax_lower.Legend);
% [MATLAB] a uiaxes colorbar cannot be found from outside in R2020a: checked where it can.
cb = findall(s.sp_ax_lower.Parent, 'Type', 'colorbar');
if ~isempty(cb)
    verifyEqual(testCase, cb(1).Title.String, 'dB');
end
set_dropdown(s.sp_lower_dropdown, 'phase');
verifyEqual(testCase, s.sp_ax_lower.Legend.Tag, 'width_spacer');
% The controls row gets room for its scroll bar exactly when the controls do
% not fit the tab. Checked against the tab's real width: the OS caps a window
% at the screen size, so a requested width is not always the one obtained.
% Layout is asynchronous (R2020a runs SizeChangedFcn one resize late), hence
% wait_for. A 900 px window is always too narrow.
s.fig.Position(3) = 900;
wait_for(@() s.sp_grid.RowHeight{1} == expected_controls_row(s));
verifyGreaterThan(testCase, s.sp_grid.RowHeight{1}, 24);
s.fig.Position(3) = 1440;
wait_for(@() s.sp_grid.RowHeight{1} == expected_controls_row(s));
verifyEqual(testCase, s.sp_grid.RowHeight{1}, expected_controls_row(s));
% Scan table fits a ~600 px tab.
verifyLessThan(testCase, sum([s.sc_table.ColumnWidth{:}]), 600);
end


function test_sparams_tab_explains_when_disabled(testCase)
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('null'));
s = tuner.test_access();
labels = findall(s.fig, 'Type', 'uilabel');
texts = arrayfun(@(h) strjoin(cellstr(h.Text), ' '), labels, 'UniformOutput', false);
verifyTrue(testCase, any(contains(texts, 'S-parameter features are disabled')));
verifyTrue(testCase, any(contains(texts, 'freq_unit_override')));
end


% ── WP7: Scan Parameters tab ──────────────────────────────────────

function set_amplitudes(s, amplitudes)
for n = 1:numel(amplitudes)
    set_field(s.amp_fields{n}, amplitudes(n));
end
end


function test_scan_tab_uniform(testCase)
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('"MHz"'));
s = tuner.test_access();
verifyNumElements(testCase, findall(s.fig, 'Type', 'uitab', 'Title', 'Scan Parameters'), 1);
m = s.scan_result;
verifyEqual(testCase, m.eta_scan, 0.99406, 'AbsTol', 5e-6);       % stage 4 two-routes check
verifyEqual(testCase, m.eta_rad, 0.99176, 'AbsTol', 5e-6);
verifyEqual(testCase, m.flag_level, 'green');
verifySize(testCase, s.sc_table.Data, [11 9]);
verifyEqual(testCase, s.sc_table.Data{5, 1}, '4 [24]');
verifySubstring(testCase, s.sc_eta_label.Text, '99.406 %');
verifySubstring(testCase, s.sc_flag_label.Text, 'GREEN');
verifySubstring(testCase, strjoin(cellstr(s.sc_corporate_label.Text), ' '), 'common-port match');
% Table values are the scan_metrics values.
verifyEqual(testCase, str2double(s.sc_table.Data{3, 6}), m.gamma_mag(3), 'AbsTol', 5e-4);
verifyEqual(testCase, str2double(s.sc_table.Data{3, 9}), m.vswr(3), 'AbsTol', 5e-3);
end


function test_scan_tab_live_flags_and_off_ports(testCase)
% Plan Appendix B, E4, inside the GUI: ports 1-4 driven [1 1 0.1 1], the rest off.
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('"MHz"'));
s = tuner.test_access();
set_amplitudes(s, [1 1 0.1 1 0 0 0 0 0 0 0]);
s = tuner.test_access();
m = s.scan_result;
verifyEqual(testCase, m.gamma_mag(3), 1.385, 'AbsTol', 5e-4);
verifyEqual(testCase, s.sc_table.Data{3, 9}, 'reverse');
verifyEqual(testCase, m.flag_level, 'amber');                          % 0.33 % < 1 % floor
verifySubstring(testCase, s.sc_flag_label.Text, 'AMBER');
verifySubstring(testCase, s.sc_flag_label.Text, '2 [3]');
verifyEqual(testCase, s.sc_table.Data{6, 5}, 'off');
verifySubstring(testCase, s.sc_table.Data{6, 8}, 'load:');
% Lower the floor to 0.1 %: the same port turns the flag red, row styled.
set_field(s.sc_floor_field, 0.1);
s = tuner.test_access();
verifyEqual(testCase, s.scan_result.flag_level, 'red');
verifySubstring(testCase, s.sc_flag_label.Text, 'RED');
styles = s.sc_table.StyleConfigurations;
verifyTrue(testCase, any(cellfun(@(x) isequal(x, 3), styles.TargetIndex)));
% Raise the VSWR threshold beyond reach: |Gamma| > 1 still counts (>= Gamma_th < 1).
set_field(s.sc_vswr_field, 50);
s = tuner.test_access();
verifyEqual(testCase, s.scan_result.flag_level, 'red');
% All weights zero: no crash, explained.
set_amplitudes(s, zeros(1, 11));
s = tuner.test_access();
verifyEmpty(testCase, s.scan_result);
verifySubstring(testCase, s.sc_flag_label.Text, 'All weights are zero');
end


function test_scan_export_csv(testCase)
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('"MHz"'));
s = tuner.test_access();
set_amplitudes(s, [1 1 0.1 1 0 0 0 0 0 0 0]);
s = tuner.test_access();
out = fullfile(testCase.TestData.work, 'scan_report.csv');
tuner.export_scan_report(out);
text = fileread(out);
verifySubstring(testCase, text, sprintf('# eta_scan,%.10g', s.scan_result.eta_scan));
verifySubstring(testCase, text, '# flag_level,amber');
lines = strsplit(strtrim(text), newline);
data = lines(~startsWith(lines, '#'));
verifyNumElements(testCase, data, 12);                                 % header + 11 rows
row3 = str2double(strsplit(data{4}, ','));
verifyEqual(testCase, row3(1:2), [2 3]);
verifyEqual(testCase, row3(8), s.scan_result.gamma_mag(3), 'RelTol', 1e-9);
verifyEqual(testCase, row3(16), 1);                                    % reverse_power
end


% ── WP9: directivity / effective-gain toggle ──────────────────────

function test_effective_gain_toggle(testCase)
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('"MHz"'));
s = tuner.test_access();
verifyEqual(testCase, s.gain_toggle_btn.Enable, matlab.lang.OnOffSwitchState('on'));
directivity_grid = s.last_display_grid;
peak_text_d = s.label_peak;
verifySubstring(testCase, s.cbar_label, 'directivity');
verifyEqual(testCase, s.cbar_unit, 'dBi');                % unit on top of the colorbar
verifySubstring(testCase, s.pattern_title, s.cbar_label);  % meaning in the axes title
% On: every absolute readout shifts by 10 log10(eta_scan * eta_rad).
s.gain_toggle_btn.Value = true;
s.gain_toggle_btn.ValueChangedFcn(s.gain_toggle_btn, []);
s = tuner.test_access();
offset = s.scan_result.effective_offset_db;
verifyEqual(testCase, offset, 10 * log10(s.scan_result.eta_scan * s.scan_result.eta_rad), 'AbsTol', 1e-12);
verifyLessThan(testCase, offset, 0);
verifyEqual(testCase, s.last_display_grid, directivity_grid + offset, 'AbsTol', 1e-12);
verifyEqual(testCase, s.dbi_grid, directivity_grid, 'AbsTol', 1e-12);  % stored D unchanged
verifySubstring(testCase, s.cbar_label, 'effective gain');
verifySubstring(testCase, s.label_peak, 'dBi eff');
% Both labels are rounded to 0.01 dB.
verifyEqual(testCase, sscanf(s.label_peak, '%f'), sscanf(peak_text_d, '%f') + offset, 'AbsTol', 0.0101);
verifySubstring(testCase, s.directive_metric_texts{1}, 'dBi eff');
tuner.hover_at(10, 30);
verifySubstring(testCase, tuner.hover_text(), 'G_{eff}');
% Relative display: unchanged by construction.
disp_dd = findall(s.fig, 'Type', 'uidropdown', 'Value', 'absolute');
set_dropdown(disp_dd, 'relative');
s = tuner.test_access();
relative_eff = s.last_display_grid;
verifySubstring(testCase, s.cbar_label, 'normalized');
s.gain_toggle_btn.Value = false;
s.gain_toggle_btn.ValueChangedFcn(s.gain_toggle_btn, []);
s = tuner.test_access();
verifyEqual(testCase, s.last_display_grid, relative_eff);
verifyEqual(testCase, s.gain_mode, 'directivity');
end


function test_effective_gain_toggle_disabled_without_sparams(testCase)
tuner = make_tuner(testCase, 'Dipole');
s = tuner.test_access();
verifyEqual(testCase, s.gain_toggle_btn.Enable, matlab.lang.OnOffSwitchState('off'));
verifyEmpty(testCase, s.scan_result);
labels = findall(s.fig, 'Type', 'uilabel');
texts = arrayfun(@(h) strjoin(cellstr(h.Text), ' '), labels, 'UniformOutput', false);
verifyTrue(testCase, any(contains(texts, 'Scan parameters need the S-parameter file')));
end


% ── WP8: steering sweep window ────────────────────────────────────

function test_scan_sweep_window(testCase)
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('"MHz"'));
s = tuner.test_access();
before = findall(groot, 'Type', 'figure');
push(s.fig, ['Scan sweep' char(8230)]);
pop = setdiff(findall(groot, 'Type', 'figure'), before);
testCase.addTeardown(@() delete(pop));
verifyNumElements(testCase, pop, 1);
s = tuner.test_access();
verifySize(testCase, s.last_sweep.vswr_max, [31 72]);                 % 0:2:60 x 0:5:355
verifyLessThanOrEqual(testCase, max(s.last_sweep.vswr_max(:)), 1.685);
verifyNumElements(testCase, findall(pop, 'Type', 'axes'), 3);
labels = findall(pop, 'Type', 'uilabel');
texts = arrayfun(@(h) strjoin(cellstr(h.Text), ' '), labels, 'UniformOutput', false);
verifyTrue(testCase, any(contains(texts, 'Worst: VSWR')));
verifySubstring(testCase, s.status_text, 'Scan sweep: worst VSWR');
% Element picker in the window redraws the reflection plot.
dd = findall(pop, 'Type', 'uidropdown');
set_dropdown(dd, 5);
titles = arrayfun(@(a) a.Title.String, findall(pop, 'Type', 'axes'), 'UniformOutput', false);
verifyTrue(testCase, any(contains(titles, '[port 24]')));
end
