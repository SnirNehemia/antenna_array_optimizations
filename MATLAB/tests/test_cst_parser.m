function tests = test_cst_parser
% TEST_CST_PARSER  Validate parse_cst_file / load_element_patterns against
% Python references on real CST data (data/spacing0.9).
tests = functiontests(localfunctions);
end


function setupOnce(testCase)
here = fileparts(mfilename('fullpath'));
addpath(fullfile(fileparts(here), 'matlab_utils'));
root = fileparts(fileparts(here));                 % repo root
testCase.TestData.dataDir  = fullfile(root, 'data', 'spacing0.6');
% Filenames vary by dataset; select element [1] by the literal '[1]' token
% ('[10]'..'[16]' do not contain '[1]'), matching the Python fixture generator.
d1files = dir(fullfile(testCase.TestData.dataDir, '*.txt'));
d1names = sort({d1files.name});
d1idx   = find(contains(d1names, '[1]'), 1);
testCase.TestData.oneFile  = fullfile(testCase.TestData.dataDir, d1names{d1idx});
testCase.TestData.ref = jsondecode(fileread(fullfile(here, 'fixtures', 'cst_parser.json')));
end


function test_grid_shape_and_axes(testCase)
ref = testCase.TestData.ref;
p   = parse_cst_file(testCase.TestData.oneFile);

% Validate parser output (Hard Rule #3): shapes + grid vectors.
fprintf('\n[parser] E_abs size = %s ; n_theta=%d n_phi=%d\n', ...
        mat2str(size(p.E_abs)), ref.n_theta, ref.n_phi);

verifySize(testCase, p.E_abs, [ref.n_theta, ref.n_phi]);
verifyEqual(testCase, numel(p.theta_deg), ref.n_theta);
verifyEqual(testCase, numel(p.phi_deg),   ref.n_phi);
verifyEqual(testCase, p.theta_deg, ref.theta_deg(:), 'AbsTol', 1e-9);
verifyEqual(testCase, p.phi_deg,   ref.phi_deg(:),   'AbsTol', 1e-9);
verifyEqual(testCase, sort(fieldnames(p.components)), sort(ref.component_names(:)));
end


function test_sample_points_match_python(testCase)
ref = testCase.TestData.ref;
p   = parse_cst_file(testCase.TestData.oneFile);
copol = get_component(p, 'Copol');
cross = get_component(p, 'Cross');

for i = 1:numel(ref.samples)
    s = ref.samples(i);
    t = s.t + 1;   % 0-based -> 1-based
    q = s.q + 1;
    msg = sprintf('sample (t=%d,q=%d)', s.t, s.q);
    verifyEqual(testCase, p.E_abs(t, q),       s.E_abs,       'RelTol', 1e-9, msg);
    verifyEqual(testCase, copol.abs(t, q),     s.copol_abs,   'RelTol', 1e-9, msg);
    verifyEqual(testCase, copol.phase(t, q),   s.copol_phase, 'RelTol', 1e-9, msg);
    verifyEqual(testCase, cross.abs(t, q),     s.cross_abs,   'RelTol', 1e-9, msg);
    verifyEqual(testCase, cross.phase(t, q),   s.cross_phase, 'RelTol', 1e-9, msg);
    verifyEqual(testCase, real(copol.complex(t, q)), s.Ecx_real, 'AbsTol', 1e-9, msg);
    verifyEqual(testCase, imag(copol.complex(t, q)), s.Ecx_imag, 'AbsTol', 1e-9, msg);
    verifyEqual(testCase, real(cross.complex(t, q)), s.Xcx_real, 'AbsTol', 1e-9, msg);
    verifyEqual(testCase, imag(cross.complex(t, q)), s.Xcx_imag, 'AbsTol', 1e-9, msg);
end
end


function test_full_slices_match_python(testCase)
% End-to-end check of both axis orderings via a full column and a full row.
ref = testCase.TestData.ref;
p   = parse_cst_file(testCase.TestData.oneFile);
copol = get_component(p, 'Copol');

col0 = copol.complex(:, 1);     % all theta at phi index 1
row0 = copol.complex(1, :).';   % all phi at theta index 1 (as column)

verifyEqual(testCase, real(col0), ref.col0_real(:), 'AbsTol', 1e-9);
verifyEqual(testCase, imag(col0), ref.col0_imag(:), 'AbsTol', 1e-9);
verifyEqual(testCase, real(row0), ref.row0_real(:), 'AbsTol', 1e-9);
verifyEqual(testCase, imag(row0), ref.row0_imag(:), 'AbsTol', 1e-9);
end


function test_load_element_patterns(testCase)
ref      = testCase.TestData.ref;
patterns = load_element_patterns(testCase.TestData.dataDir);

verifyEqual(testCase, numel(patterns), ref.n_elements);

% Each element shares the same grid shape.
sz = size(patterns(1).E_abs);
for i = 2:numel(patterns)
    verifyEqual(testCase, size(patterns(i).E_abs), sz);
end

% Element [1] (first by index) matches the standalone parse of that file.
p1 = parse_cst_file(testCase.TestData.oneFile);
copol1 = get_component(patterns(1), 'Copol');
copol_p1 = get_component(p1, 'Copol');
verifyEqual(testCase, sum(copol1.abs(:)), ref.copol_abs_sum, 'RelTol', 1e-9);
verifyEqual(testCase, copol1.complex, copol_p1.complex, 'AbsTol', 1e-12);
end


% ─── [BUG-CST] gain-unit exports (2026-12-12) ───────────────────────

function test_field_export_is_untouched(testCase)
% V/m exports keep their raw magnitudes (the Python-parity tests above pin
% the values); they are tagged as fields.
p = parse_cst_file(testCase.TestData.oneFile);
verifyEqual(testCase, p.field_units, 'V/m');
end


function test_gain_export_is_rooted(testCase)
% A gain export's components are partial gains: after parsing, the
% components' power must add up to CST's own total gain column.
gain_file = dipole_file();
raw = readmatrix(gain_file, 'NumHeaderLines', 2);
p   = parse_cst_file(gain_file);
verifyEqual(testCase, p.field_units, 'sqrt_gain');
theta = get_component(p, 'Theta');
phi   = get_component(p, 'Phi');
power = abs(theta.complex) .^ 2 + abs(phi.complex) .^ 2;
total = reshape(raw(:, 3), size(power));
region = total >= 1e-2 * max(total(:));
verifyLessThan(testCase, max(abs(10 * log10(power(region) ./ total(region)))), 0.01);
verifyEqual(testCase, p.E_abs .^ 2, total, 'RelTol', 1e-12);
end


function test_gain_export_dipole_directivity(testCase)
% Physical anchor: a half-wave dipole has ~2.15 dBi. Read unrooted (the old
% bug), the same file gave 3.24 dBi.
p = parse_cst_file(dipole_file());
d_peak_dbi = max(compute_directivity_dbi_grid( ...
    sqrt(abs(p.components.Theta.complex) .^ 2 + abs(p.components.Phi.complex) .^ 2), ...
    p.theta_deg, p.phi_deg), [], 'all');
verifyGreaterThan(testCase, d_peak_dbi, 1.9);
verifyLessThan(testCase, d_peak_dbi, 2.3);
end


function test_inconsistent_total_is_refused(testCase)
% A gain header whose total column is the field-style RMS of the components
% contradicts itself and must be refused, not guessed.
src = dipole_file();
raw = readmatrix(src, 'NumHeaderLines', 2);
raw(:, 3) = 2 * (raw(:, 4) + raw(:, 6));      % total twice the partial-gain sum
bad = write_variant(src, raw);
verifyError(testCase, @() parse_cst_file(bad), 'parse_cst_file:InconsistentTotal');
end


function test_db_scaled_export_is_refused(testCase)
src = dipole_file();
raw = readmatrix(src, 'NumHeaderLines', 2);
raw(:, [3 4 6]) = 10 * log10(max(raw(:, [3 4 6]), 1e-12));
bad = write_variant(src, raw);
verifyError(testCase, @() parse_cst_file(bad), 'parse_cst_file:NegativeMagnitude');
end


function f = dipole_file()
here = fileparts(mfilename('fullpath'));
listing = dir(fullfile(fileparts(fileparts(here)), 'data', 'Dipole', '*.txt'));
f = fullfile(listing(1).folder, listing(1).name);
end


function out = write_variant(src, raw)
% Same 2-line header as src, new numeric body.
fid = fopen(src, 'r');
h1 = fgetl(fid);
h2 = fgetl(fid);
fclose(fid);
out = [tempname, '.txt'];
fid = fopen(out, 'w');
fprintf(fid, '%s\n%s\n', h1, h2);
fprintf(fid, '%.6f %.6f %.6e %.6e %.6f %.6e %.6f %.6e\n', raw.');
fclose(fid);
end
