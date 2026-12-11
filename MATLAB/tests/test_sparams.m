function tests = test_sparams
% TEST_SPARAMS  Non-GUI tests of the S-parameter work (tuner_sparams_plan.md):
% the Touchstone reader, the array S-parameter loader and checks, and (later
% stages) the scan-parameter math. Fast: no uifigure.
tests = functiontests(localfunctions);
end


function setupOnce(testCase)
here = fileparts(mfilename('fullpath'));
addpath(fullfile(fileparts(here), 'matlab_utils'));
testCase.TestData.root = fileparts(fileparts(here));
work = fullfile(tempdir, ['matlab_sparams_test_' char(java.util.UUID.randomUUID)]);
mkdir(work);
testCase.TestData.work = work;
testCase.TestData.beast = fullfile(testCase.TestData.root, 'data', 'irregular_4_on_beast');
end


function teardownOnce(testCase)
if isfolder(testCase.TestData.work)
    rmdir(testCase.TestData.work, 's');
end
end


% ── helpers ───────────────────────────────────────────────────────

function cfg = default_cfg()
cfg = struct('freq_unit_override', 'MHz', 'pattern_frequency_hz', [], ...
    'vswr_flag_threshold', 3, 'flag_min_port_power_frac', 0.01, ...
    'consistency_minor_db', 0.01, 'consistency_warn_db', 0.5, ...
    'sweep_theta_max_deg', 60, 'sweep_theta_step_deg', 2, 'sweep_phi_step_deg', 5);
end


function S = random_s(n_ports, n_freq, seed)
rng(seed);
S = 0.3 * (randn(n_ports, n_ports, n_freq) + 1i * randn(n_ports, n_ports, n_freq));
end


function write_touchstone(path, f_values, S, data_format, unit, ports_comment)
% Write S (N x N x F) in Touchstone 1.x layout: row-major, 4 pairs per line,
% each matrix row on a new line; N = 2 uses the S11 S21 S12 S22 order.
n_ports = size(S, 1);
fid = fopen(path, 'w');
fprintf(fid, '! synthetic test file\n');
if ~isempty(ports_comment)
    fprintf(fid, '! Exported from test | Ports: %s\n', strjoin(arrayfun(@num2str, ports_comment, 'UniformOutput', false), ', '));
end
fprintf(fid, '# %s S %s R 50\n', unit, data_format);
for k = 1:numel(f_values)
    M = S(:, :, k);
    if n_ports == 2
        rows = {[M(1, 1) M(2, 1) M(1, 2) M(2, 2)]};
    else
        rows = num2cell(M, 2);            % one cell per matrix row
    end
    first_line = true;
    for r = 1:numel(rows)
        values = rows{r};
        for start = 1:4:numel(values)
            chunk = values(start:min(start + 3, numel(values)));
            switch data_format
                case 'RI', pairs = [real(chunk); imag(chunk)];
                case 'MA', pairs = [abs(chunk); rad2deg(angle(chunk))];
                case 'DB', pairs = [20 * log10(abs(chunk)); rad2deg(angle(chunk))];
            end
            text = sprintf(' %.12e', pairs(:));
            if first_line
                fprintf(fid, '%.9g%s ! trailing comment\n', f_values(k), text);
                first_line = false;
            else
                fprintf(fid, '   %s\n', text);
            end
        end
    end
end
fclose(fid);
end


% ── read_touchstone ───────────────────────────────────────────────

function test_reader_round_trip_formats_and_sizes(testCase)
f_values = [2390 2400 2410];
for n_ports = [1 2 3 5 8]
    for data_format = {'RI', 'MA', 'DB'}
        S = random_s(n_ports, numel(f_values), n_ports);
        path = fullfile(testCase.TestData.work, sprintf('t_%d_%s.s%dp', n_ports, data_format{1}, n_ports));
        write_touchstone(path, f_values, S, data_format{1}, 'MHz', []);
        sp = read_touchstone(path);
        verifyEqual(testCase, sp.n_ports, n_ports);
        verifyEqual(testCase, sp.f_hz, f_values(:) * 1e6, 'RelTol', 1e-12);
        verifyEqual(testCase, sp.S, S, 'AbsTol', 1e-9, ...
            sprintf('N = %d, %s', n_ports, data_format{1}));
        verifyEqual(testCase, sp.port_ids, (1:n_ports).');
        verifyEqual(testCase, sp.port_ids_source, 'default');
    end
end
end


function test_reader_literal_snp_and_ports_comment(testCase)
S = random_s(4, 2, 7);
path = fullfile(testCase.TestData.work, 'literal.snp');
write_touchstone(path, [1 2], S, 'RI', 'GHz', [3 9 10 11]);
sp = read_touchstone(path);
verifyEqual(testCase, sp.n_ports, 4);
verifyEqual(testCase, sp.port_ids, [3; 9; 10; 11]);
verifyEqual(testCase, sp.port_ids_source, 'comment');
verifyEqual(testCase, sp.f_hz, [1e9; 2e9]);
sp_override = read_touchstone(path, 'MHz');
verifyEqual(testCase, sp_override.f_hz, [1e6; 2e6]);
verifyEqual(testCase, sp_override.header_unit, 'GHZ');
verifyEqual(testCase, sp_override.unit_used, 'MHZ');
end


function test_reader_errors(testCase)
work = testCase.TestData.work;
S = random_s(3, 2, 1);
path = fullfile(work, 'wrong_ext.s4p');
write_touchstone(path, [1 2], S, 'RI', 'GHz', []);
verifyError(testCase, @() read_touchstone(path), 'read_touchstone:PortCount');

path = fullfile(work, 'v2.s3p');
fid = fopen(path, 'w'); fprintf(fid, '[Version] 2.0\n# GHz S RI R 50\n'); fclose(fid);
verifyError(testCase, @() read_touchstone(path), 'read_touchstone:Version2');

path = fullfile(work, 'y.s1p');
fid = fopen(path, 'w'); fprintf(fid, '# GHz Y RI R 50\n1 0.1 0.2\n'); fclose(fid);
verifyError(testCase, @() read_touchstone(path), 'read_touchstone:Parameter');

path = fullfile(work, 'bad_unit.s1p');
fid = fopen(path, 'w'); fprintf(fid, '# GHz S RI R 50\n1 0.1 0.2\n'); fclose(fid);
verifyError(testCase, @() read_touchstone(path, 'THz'), 'read_touchstone:BadUnit');

path = fullfile(work, 'decreasing.s1p');
fid = fopen(path, 'w'); fprintf(fid, '# GHz S RI R 50\n2 0.1 0.2\n1 0.1 0.2\n'); fclose(fid);
verifyError(testCase, @() read_touchstone(path), 'read_touchstone:Frequency');

path = fullfile(work, 'ports_wrong.s2p');
write_touchstone(path, 1, random_s(2, 1, 2), 'RI', 'GHz', [1 2 3]);
verifyError(testCase, @() read_touchstone(path), 'read_touchstone:PortList');
end


function test_reader_on_customer_file(testCase)
% Raw-file values of the reference export (11 ports, RI, wrapped lines).
sp = read_touchstone(fullfile(testCase.TestData.beast, 'wifi_irregular_array_4_spacing_test.s11p'));
verifyEqual(testCase, sp.n_ports, 11);
verifyEqual(testCase, numel(sp.f_hz), 1001);
verifyEqual(testCase, sp.port_ids.', [1 2 3 4 24 25 26 27 28 29 30]);
verifyEqual(testCase, sp.header_unit, 'GHZ');
verifyEqual(testCase, sp.S(1, 1, 1), 2.402005941e-01 - 9.674375653e-01i, 'AbsTol', 1e-12);
verifyEqual(testCase, sp.S(1, 2, 1), 5.493989680e-03 + 1.610868610e-03i, 'AbsTol', 1e-12);
verifyEqual(testCase, sp.S(2, 1, 1), 5.493986420e-03 + 1.610871521e-03i, 'AbsTol', 1e-12);
verifyEqual(testCase, sp.S(1, 11, 1), 1.526243723e-04 - 6.684845430e-04i, 'AbsTol', 1e-12);
verifyEqual(testCase, sp.S(4, 4, 1), 2.328887135e-01 - 9.725034237e-01i, 'AbsTol', 1e-12);
% The old 2-port export is ports 1-2 of the same model: its 2nd pair is S21.
old = read_touchstone(fullfile(testCase.TestData.root, 'data', 'irregular_array_4', 's_paramters.snp'));
verifyEqual(testCase, old.S(:, :, 1), sp.S(1:2, 1:2, 1), 'AbsTol', 1e-12);
end


% ── load_array_sparams ────────────────────────────────────────────

function [ports, f0, power] = beast_meta(testCase)
P = load_element_patterns(testCase.TestData.beast);
ports = [P.element_index].';
f0 = P(1).frequency_hz;
power = [[P.power_radiated_w].', [P.power_accepted_w].', [P.power_stimulated_w].'];
end


function test_loader_on_customer_folder(testCase)
[ports, f0, power] = beast_meta(testCase);
s = load_array_sparams(testCase.TestData.beast, ports, f0, power, default_cfg());
verifyEqual(testCase, s.f0_hz, 2.4e9);
verifyEqual(testCase, s.f0_bracket_hz, [2397.8999 2400.6001] * 1e6, 'RelTol', 1e-9);
% Values from the independent Python check (docs/Optimizer/tuner_sparams_plan.md, Finding 1).
verifyEqual(testCase, 20 * log10(abs(s.S0(1, 1))), -23.04, 'AbsTol', 0.005);
verifyEqual(testCase, 20 * log10(abs(s.S0(3, 3))), -21.30, 'AbsTol', 0.005);
verifyEqual(testCase, max(svd(s.S0)), 0.1884, 'AbsTol', 1e-4);
verifyEqual(testCase, s.consistency_level, 'minor');
verifyEqual(testCase, s.consistency_db(1:4).', [-0.025 -0.05 -0.05 -0.025], 'AbsTol', 0.003);
verifyLessThan(testCase, max(abs(s.consistency_db(5:11))), 0.002);
end


function test_loader_reorders_ports(testCase)
% Elements listed in a different order than the file: S must follow the elements.
folder = fullfile(testCase.TestData.work, 'reorder');
mkdir(folder);
S = random_s(3, 2, 11);
write_touchstone(fullfile(folder, 'a.s3p'), [2390 2410], S, 'RI', 'MHz', [5 7 9]);
cfg = default_cfg(); cfg.freq_unit_override = [];
s = load_array_sparams(folder, [9; 5; 7], 2.4e9, NaN(3, 3), cfg);
order = [3 1 2];
verifyEqual(testCase, s.S_band, S(order, order, :), 'AbsTol', 1e-9);
verifyEqual(testCase, s.S0, (S(order, order, 1) + S(order, order, 2)) / 2, 'AbsTol', 1e-9);
verifyEqual(testCase, s.consistency_level, 'n/a');
end


function test_loader_checks(testCase)
work = testCase.TestData.work;
cfg = default_cfg();

% No file -> [].
empty_dir = fullfile(work, 'empty'); mkdir(empty_dir);
verifyEmpty(testCase, load_array_sparams(empty_dir, (1:3).', 2.4e9, NaN(3, 3), cfg));

% Port count (D2): the old 2-port file next to 8 patterns.
verifyError(testCase, @() load_array_sparams( ...
    fullfile(testCase.TestData.root, 'data', 'irregular_array_4'), (1:8).', 2.4e9, NaN(8, 3), cfg), ...
    'load_array_sparams:PortCount');

% Missing section / key.
[ports, f0, power] = beast_meta(testCase);
verifyError(testCase, @() load_array_sparams(testCase.TestData.beast, ports, f0, power, []), ...
    'load_array_sparams:MissingKey');
verifyError(testCase, @() load_array_sparams(testCase.TestData.beast, ports, f0, power, ...
    rmfield(cfg, 'vswr_flag_threshold')), 'load_array_sparams:MissingKey');

% Header unit trusted -> out of band, with the override hint.
cfg_header = cfg; cfg_header.freq_unit_override = [];
verifyError(testCase, @() load_array_sparams(testCase.TestData.beast, ports, f0, power, cfg_header), ...
    'load_array_sparams:FrequencyOutOfBand');
try
    load_array_sparams(testCase.TestData.beast, ports, f0, power, cfg_header);
catch err
    verifySubstring(testCase, err.message, 'from the file header');
    verifySubstring(testCase, err.message, 'set ''sparams.freq_unit_override'' (Hz');
end
% The override itself is wrong -> the hint says to clear it.
cfg_khz = cfg; cfg_khz.freq_unit_override = 'kHz';
try
    load_array_sparams(testCase.TestData.beast, ports, f0, power, cfg_khz);
    verifyFail(testCase, 'expected FrequencyOutOfBand');
catch err
    verifyEqual(testCase, err.identifier, 'load_array_sparams:FrequencyOutOfBand');
    verifySubstring(testCase, err.message, 'the header says GHZ');
    verifySubstring(testCase, err.message, 'to null');
end

% Port numbers that do not match.
folder = fullfile(work, 'mismatch'); mkdir(folder);
write_touchstone(fullfile(folder, 'a.s3p'), [2390 2410], random_s(3, 2, 3), 'RI', 'MHz', []);
cfg_plain = cfg; cfg_plain.freq_unit_override = [];
verifyError(testCase, @() load_array_sparams(folder, [1; 2; 24], 2.4e9, NaN(3, 3), cfg_plain), ...
    'load_array_sparams:PortMapping');

% .txt patterns need sparams.pattern_frequency_hz.
verifyError(testCase, @() load_array_sparams(folder, (1:3).', NaN, NaN(3, 3), cfg_plain), ...
    'load_array_sparams:MissingKey');
cfg_txt = cfg_plain; cfg_txt.pattern_frequency_hz = 2.4e9;
s = load_array_sparams(folder, (1:3).', NaN, NaN(3, 3), cfg_txt);
verifyEqual(testCase, s.f0_hz, 2.4e9);

% Two S-parameter files.
copyfile(fullfile(folder, 'a.s3p'), fullfile(folder, 'b.s3p'));
verifyError(testCase, @() load_array_sparams(folder, (1:3).', 2.4e9, NaN(3, 3), cfg_plain), ...
    'load_array_sparams:SeveralFiles');
end


% ── WP5: scan-parameter math ──────────────────────────────────────

function [S, w] = guide_example()
% The guide's 4x1 ULA example weights (section 4) with a hand-built
% reciprocal (symmetric Toeplitz) S-matrix.
s = [0.10 + 0.05i, 0.05 - 0.02i, 0.01i, 0.005];
S = toeplitz(s);
w = exp(1i * deg2rad([0; -45; -90; -135]));
end


function S4 = beast_ports_1_to_4(testCase)
[ports, f0, power] = beast_meta(testCase);
s = load_array_sparams(testCase.TestData.beast, ports, f0, power, default_cfg());
S4 = s.S0(1:4, 1:4);
end


function test_guide_example_expanded_formulas(testCase)
[S, w] = guide_example();
m = scan_metrics(S, w, 50, 3, 0.01, NaN(4, 3));
% Guide section 4, expanded for element 1 (no summation symbols).
gamma_1 = (S(1, 1) * w(1) + S(1, 2) * w(2) + S(1, 3) * w(3) + S(1, 4) * w(4)) / w(1);
verifyEqual(testCase, m.gamma(1), gamma_1, 'AbsTol', 1e-15);
verifyEqual(testCase, m.z_active(1), 50 * (1 + gamma_1) / (1 - gamma_1), 'AbsTol', 1e-12);
% Guide's eta_scan (section 2.C) equals the robust form when every w_n ~= 0.
a2 = abs(w) .^ 2;
eta_guide = sum(a2 .* (1 - abs(m.gamma) .^ 2)) / sum(a2);
verifyEqual(testCase, m.eta_scan, eta_guide, 'AbsTol', 1e-15);
% E1: the guide's denominator W.'W is exactly zero for its own example ...
verifyEqual(testCase, abs(w.' * w), 0, 'AbsTol', 1e-15);
% ... while the corrected Gamma_total is finite and passive.
verifyTrue(testCase, isfinite(m.gamma_total) && abs(m.gamma_total) <= 1);
verifyEqual(testCase, m.gamma_total, (w.' * S * w) / (w' * w), 'AbsTol', 1e-15);
end


function test_identities(testCase)
m = scan_metrics(zeros(3), [1; 1i; -0.5], 50, 3, 0.01, NaN(3, 3));
verifyEqual(testCase, m.eta_scan, 1);
verifyEqual(testCase, abs(m.gamma), zeros(3, 1));
verifyEqual(testCase, m.vswr, ones(3, 1));
verifyEqual(testCase, real(m.z_active), 50 * ones(3, 1));
verifyEqual(testCase, imag(m.z_active), zeros(3, 1));
verifyEqual(testCase, abs(m.gamma_total), 0);
verifyEqual(testCase, m.flag_level, 'green');
verifyEqual(testCase, m.effective_offset_db, 0);
verifyError(testCase, @() scan_metrics(zeros(2), [0; 0], 50, 3, 0.01, NaN(2, 3)), 'scan_metrics:NoDrive');
% Overall scale of the weights does not matter.
[S, w] = guide_example();
m1 = scan_metrics(S, w, 50, 3, 0.01, NaN(4, 3));
m2 = scan_metrics(S, 7.5 * w, 50, 3, 0.01, NaN(4, 3));
verifyEqual(testCase, m2.gamma, m1.gamma, 'AbsTol', 1e-14);
verifyEqual(testCase, m2.eta_scan, m1.eta_scan, 'AbsTol', 1e-14);
verifyEqual(testCase, m2.gamma_total, m1.gamma_total, 'AbsTol', 1e-14);
end


function test_errata_numbers_on_customer_data(testCase)
% Appendix B of tuner_sparams_plan.md, reproduced to 4 digits (ports 1-4).
S4 = beast_ports_1_to_4(testCase);
w = exp(1i * deg2rad([0; -45; -90; -135]));
m = scan_metrics(S4, w, 50, 3, 0.01, NaN(4, 3));
verifyEqual(testCase, abs(m.gamma_total), 0.0277, 'AbsTol', 5e-5);                  % E1
verifyEqual(testCase, m.common_port_match, 0.99924, 'AbsTol', 5e-6);                % E2
verifyEqual(testCase, m.eta_scan, 0.99539, 'AbsTol', 5e-6);                         % E2
verifyEqual(testCase, m.divider_absorbed, m.common_port_match - m.eta_scan, 'AbsTol', 1e-14);
% The guide's own Gamma_total with a 44 deg step exceeds 1 (impossible).
w44 = exp(1i * deg2rad(-44 * (0:3).'));
verifyEqual(testCase, abs((w44.' * S4 * w44) / (w44.' * w44)), 1.143, 'AbsTol', 5e-4);

w_off = [1; 1; 0; 1];                                                               % E3
m = scan_metrics(S4, w_off, 50, 3, 0.01, NaN(4, 3));
verifyEqual(testCase, m.eta_scan, 0.99002, 'AbsTol', 5e-6);
a2 = abs(w_off) .^ 2; on = ~m.is_off;
eta_guide = sum(a2(on) .* (1 - m.gamma_mag(on) .^ 2)) / sum(a2);
verifyEqual(testCase, eta_guide, 0.99698, 'AbsTol', 5e-6);
verifyTrue(testCase, isnan(m.gamma(3)) && m.is_off(3));

m = scan_metrics(S4, [1; 1; 0.1; 1], 50, 3, 0.01, NaN(4, 3));                     % E4
verifyEqual(testCase, m.gamma_mag(3), 1.385, 'AbsTol', 5e-4);
verifyTrue(testCase, m.reverse_power(3));
verifyTrue(testCase, isnan(m.vswr(3)));                 % never the formula's -6.2
% Port 3 carries 0.33 % of the drive (< 1 % floor): low drive -> not flagged,
% but it reaches Gamma_th, so the level is amber (D9).
verifyEqual(testCase, m.drive_frac(3), 0.01 / 3.01, 'RelTol', 1e-12);
verifyTrue(testCase, m.low_drive(3) && ~m.flagged(3));
verifyEqual(testCase, m.flag_level, 'amber');
verifyEqual(testCase, m.eta_scan, 0.99090, 'AbsTol', 5e-6);

m = scan_metrics(S4, [1; 1; 0.03; 1], 50, 3, 0.01, NaN(4, 3));
verifyEqual(testCase, m.gamma_mag(3), 4.755, 'AbsTol', 5e-4);
verifyEqual(testCase, m.eta_scan, 0.99029, 'AbsTol', 5e-6);
% With the floor lowered below 0.33 %, the same port turns the flag red.
m = scan_metrics(S4, [1; 1; 0.1; 1], 50, 3, 0.001, NaN(4, 3));
verifyTrue(testCase, m.flagged(3));
verifyEqual(testCase, m.flag_level, 'red');
end


function test_cauchy_schwarz_and_flags(testCase)
% E2: divider-absorbed power is never negative, so 1-|Gamma_total|^2 >= eta_scan.
S4 = beast_ports_1_to_4(testCase);
rng(3);
for trial = 1:200
    w = randn(4, 1) + 1i * randn(4, 1);
    m = scan_metrics(S4, w, 50, 3, 0.01, NaN(4, 3));
    verifyGreaterThanOrEqual(testCase, m.divider_absorbed, -1e-15);
    verifyGreaterThanOrEqual(testCase, m.common_port_match, m.eta_scan - 1e-15);
end
% VSWR is never negative.
m = scan_metrics(S4, [1; 1; 0.03; 1], 50, 3, 0.01, NaN(4, 3));
verifyTrue(testCase, all(m.vswr(~isnan(m.vswr)) >= 1));
end


function test_two_routes_to_realized_gain(testCase)
% Finding 3 / E8. With embedded patterns referenced to stimulated power,
% the realized gain follows straight from the field superposition:
%     G_r = 4 pi max|sum w_n E_n|^2 / (2 eta0) / (sum |w_n|^2 P_stim)
% The tuner's route is directivity x eta_scan x eta_rad. Both must agree to
% within the quadrature error (~0.25-0.7 %) and the ports 1-4 S/pattern
% inconsistency (<= 0.05 dB).
P = load_element_patterns(testCase.TestData.beast);
[ports, f0, power] = beast_meta(testCase);
s = load_array_sparams(testCase.TestData.beast, ports, f0, power, default_cfg());
verifyEqual(testCase, power(:, 3), 0.5 * ones(11, 1));       % equal stimulated power
eta0 = 376.730313668;
E_theta = stack_component(P, 'Theta');
E_phi   = stack_component(P, 'Phi');
sin_theta = sin(deg2rad(P(1).theta_deg));
d_angle = deg2rad(1) ^ 2;
rng(5);
weight_sets = {ones(11, 1), exp(1i * 2 * pi * rand(11, 1)), rand(11, 1) .* exp(1i * 2 * pi * rand(11, 1))};
for k = 1:numel(weight_sets)
    w = weight_sets{k};
    field_theta = squeeze(sum(w .* E_theta, 1));
    field_phi   = squeeze(sum(w .* E_phi, 1));
    intensity = (abs(field_theta) .^ 2 + abs(field_phi) .^ 2) / (2 * eta0);   % W/sr at r = 1 m
    radiated  = sum(intensity .* sin_theta, 'all') * d_angle;
    directivity_db = 10 * log10(4 * pi * max(intensity(:)) / radiated);
    realized_direct_db = 10 * log10(4 * pi * max(intensity(:)) / (sum(abs(w) .^ 2) * 0.5));
    m = scan_metrics(s.S0, w, s.z0_ohm, 3, 0.01, power);
    realized_tuner_db = directivity_db + m.effective_offset_db;
    verifyEqual(testCase, realized_tuner_db, realized_direct_db, 'AbsTol', 0.05, ...
        sprintf('weight set %d', k));
end
end


% ── WP8: steering sweep ───────────────────────────────────────────

function test_scan_sweep_matches_scan_metrics(testCase)
P = load_element_patterns(testCase.TestData.beast);
[ports, f0, power] = beast_meta(testCase);
s = load_array_sparams(testCase.TestData.beast, ports, f0, power, default_cfg());
theta = P(1).theta_deg;  phi = P(1).phi_deg;
stack_t = stack_component(P, 'Theta');
stack_p = stack_component(P, 'Phi');
rng(11);
taper = 0.2 + rand(11, 1);
theta0 = (0:10:60).';  phi0 = 0:30:330;
sw = scan_sweep(s.S0, {stack_t}, theta, phi, taper, theta0, phi0, 50, 3, 0.01, power);
verifySize(testCase, sw.eta_scan, [7 12]);
verifyTrue(testCase, any(taper .^ 2 / sum(taper .^ 2) < 0.01));   % the floor matters here
for trial = 1:5
    it = randi(7);  ip = randi(12);
    w = taper .* data_driven_steering_vector(stack_t, theta, phi, theta0(it), phi0(ip));
    m = scan_metrics(s.S0, w, 50, 3, 0.01, power);
    verifyEqual(testCase, sw.eta_scan(it, ip), m.eta_scan, 'AbsTol', 1e-14);
    verifyEqual(testCase, sw.gamma_mag(:, it, ip), m.gamma_mag, 'AbsTol', 1e-14);
    % worst |Gamma| counts only ports above the 1 % drive floor (D9)
    verifyEqual(testCase, sw.gamma_max(it, ip), max(m.gamma_mag(~m.low_drive)), 'AbsTol', 1e-14);
end
% Two components: each direction steers on the dominant one.
sw2 = scan_sweep(s.S0, {stack_t, stack_p}, theta, phi, taper, theta0, phi0, 50, 3, 0.01, power);
it = 4;  ip = 3;
[~, jt] = min(abs(theta - theta0(it)));  [~, jp] = min(abs(phi - phi0(ip)));
if sum(abs(stack_t(:, jt, jp)) .^ 2) >= sum(abs(stack_p(:, jt, jp)) .^ 2), dom = stack_t; else, dom = stack_p; end
m = scan_metrics(s.S0, taper .* data_driven_steering_vector(dom, theta, phi, theta0(it), phi0(ip)), 50, 3, 0.01, power);
verifyEqual(testCase, sw2.eta_scan(it, ip), m.eta_scan, 'AbsTol', 1e-14);
end


function test_scan_sweep_bounds_and_coverage(testCase)
P = load_element_patterns(testCase.TestData.beast);
[ports, f0, power] = beast_meta(testCase);
s = load_array_sparams(testCase.TestData.beast, ports, f0, power, default_cfg());
theta = P(1).theta_deg;  phi = P(1).phi_deg;
stacks = {stack_component(P, 'Theta'), stack_component(P, 'Phi')};
theta0 = (0:2:60).';  phi0 = 0:5:355;
% Equal amplitudes: no phase choice can beat the plan's bound, |Gamma| <= -11.9 dB (VSWR 1.68).
sw = scan_sweep(s.S0, stacks, theta, phi, ones(11, 1), theta0, phi0, 50, 3, 0.01, power);
verifyLessThanOrEqual(testCase, max(sw.vswr_max(:)), 1.685);
verifyEqual(testCase, sw.frac_above, 0);
verifyGreaterThan(testCase, min(sw.eta_scan(:)), 0.9645);              % sigma_max bound
% Matched array: VSWR 1 everywhere.
sw0 = scan_sweep(zeros(11), stacks, theta, phi, ones(11, 1), theta0, phi0, 50, 3, 0.01, power);
verifyEqual(testCase, sw0.vswr_max, ones(31, 72), 'AbsTol', 1e-12);
verifyEqual(testCase, sw0.eta_scan, ones(31, 72), 'AbsTol', 1e-12);
% Every port reflects |S_nn| = 0.6 (VSWR 4): the whole cone is above VSWR 3.
sw6 = scan_sweep(0.6 * eye(11), stacks, theta, phi, ones(11, 1), theta0, phi0, 50, 3, 0.01, power);
verifyEqual(testCase, sw6.vswr_max, 4 * ones(31, 72), 'AbsTol', 1e-12);
verifyEqual(testCase, sw6.frac_above, 1, 'AbsTol', 1e-12);
% Above only for theta0 >= 30 deg (synthetic mask): solid-angle fraction
% (cos 29 - cos 60) / (1 - cos 60) up to the grid's midpoint rule.
above = repmat(theta0 >= 30, 1, 72);
w = sin(deg2rad(theta0));  w(1) = (1 - cos(deg2rad(1))) / deg2rad(2);
frac = sum(w(theta0 >= 30)) / sum(w);
verifyEqual(testCase, frac, (cos(deg2rad(29)) - cos(deg2rad(61))) / (1 - cos(deg2rad(61))), 'AbsTol', 2e-3);
verifyTrue(testCase, islogical(sw.above) && isequal(size(sw.above), size(above)));
verifyError(testCase, @() scan_sweep(s.S0, stacks, theta, phi, zeros(11, 1), theta0, phi0, 50, 3, 0.01, power), ...
    'scan_sweep:NoDrive');
end
