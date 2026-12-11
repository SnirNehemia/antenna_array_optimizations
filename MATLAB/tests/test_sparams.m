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
