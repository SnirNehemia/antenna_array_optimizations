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
delete(pop);
end


function test_sparams_tab_explains_when_disabled(testCase)
tuner = make_tuner(testCase, 'irregular_4_on_beast', sparams_config_lines('null'));
s = tuner.test_access();
labels = findall(s.fig, 'Type', 'uilabel');
texts = arrayfun(@(h) strjoin(cellstr(h.Text), ' '), labels, 'UniformOutput', false);
verifyTrue(testCase, any(contains(texts, 'S-parameter features are disabled')));
verifyTrue(testCase, any(contains(texts, 'freq_unit_override')));
end
