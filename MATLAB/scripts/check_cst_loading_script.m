% CHECK_CST_LOADING_SCRIPT  Does MATLAB load the CST far-field patterns faithfully?
%
%   Written for the client's 1 dB CST-vs-MATLAB discrepancy report (2026-11-02
%   meeting). CST itself is not needed: every check compares MATLAB against a
%   number CST wrote into the same export file, or against the 1-degree export
%   thinned to a coarser grid. Run from anywhere; prints four tables.
%
%   CHECK 1  .ffs files: radiated power integrated by MATLAB on the export grid
%            vs the "Radiated Power" CST states in the file header. Their ratio
%            is exactly the error of every directivity MATLAB displays.
%   CHECK 2  .txt files: CST's own total column (Abs(E) or Abs(Grlz)) rebuilt
%            from the two component columns MATLAB loads, under three readings:
%            RMS field sum, polarization-ellipse major axis, and power sum.
%            The reading that matches to ~0.01 dB is what the file holds.
%   CHECK 3  Export resolution: a 1-degree .ffs grid thinned to 2/3/5/10 deg,
%            for one element and for a steered array. Reports the directivity
%            normalization error and the worst-case peak missed by the grid.
%   CHECK 4  What-you-compare effects on V/m .txt data: CST's Abs(E) (ellipse
%            major axis) vs the RMS total MATLAB uses for directivity, inside
%            each element's -3 dB beam.
%
%   Findings (2026-12-12) are in docs/notes.md, entry "[BUG-CST] ...". CHECK 2
%   found the gain-export defect, fixed the same day in parse_cst_file.
%
%   Part of: Antenna Array Pattern Optimization Tool.

% ────────────────────────── SETTINGS ──────────────────────────────

repo_root = fullfile(fileparts(mfilename('fullpath')), '..', '..');
addpath(fullfile(repo_root, 'MATLAB', 'matlab_utils'));
data_root = fullfile(repo_root, 'data');

FFS_FOLDERS = {'irregular_4_on_beast', 'WiFi_array_2_on_beast', 'Sparse_sweep', ...
               'irregular_array_1', 'irregular_array_4'};
TXT_FOLDERS = {'Dipole', 'ManyDipoles', 'Monopoles', 'patch_back2back', ...
               'patchs_with_monopoles', 'spacing0.6'};
RESOLUTION_FOLDER = 'irregular_4_on_beast';
STEER_THETA_DEG   = 20;      % steered-array case for CHECK 3
STEER_PHI_DEG     = 60;
GRID_STEPS_DEG    = [2 3 5 10];
FREE_SPACE_IMPEDANCE_OHM = 376.730313;

% ────────────────────────── CHECK 1 ───────────────────────────────

fprintf('\nCHECK 1  .ffs: MATLAB-integrated radiated power vs CST header\n');
for i = 1:numel(FFS_FOLDERS)
    files = dir(fullfile(data_root, FFS_FOLDERS{i}, '*.ffs'));
    err_db = zeros(numel(files), 1);
    for k = 1:numel(files)
        p = parse_ffs_file(fullfile(files(k).folder, files(k).name));
        [d_theta, d_phi, sin_theta] = grid_steps(p.theta_deg, p.phi_deg);
        u = abs(p.components.Theta.complex) .^ 2 + abs(p.components.Phi.complex) .^ 2;
        p_int = sum(u .* sin_theta, 'all') * d_theta * d_phi / (2 * FREE_SPACE_IMPEDANCE_OHM);
        err_db(k) = 10 * log10(p_int / p.power_radiated_w);
    end
    fprintf('  %-22s %2d files, %g-deg grid: %+.3f .. %+.3f dB\n', FFS_FOLDERS{i}, ...
        numel(files), mean(diff(p.theta_deg)), min(err_db), max(err_db));
end

% ────────────────────────── CHECK 2 ───────────────────────────────

fprintf('\nCHECK 2  .txt: CST total column rebuilt from the components (worst dB, > -20 dB region)\n');
fprintf('  %-22s %-14s %10s %10s %10s\n', 'folder', 'components', 'RMS field', 'ellipse', 'power sum');
for i = 1:numel(TXT_FOLDERS)
    files = dir(fullfile(data_root, TXT_FOLDERS{i}, '*.txt'));
    worst = zeros(1, 3);
    for k = 1:numel(files)
        % Raw file columns (3 total, 4/5 and 6/7 abs/phase), independent of
        % the parser, which roots gain exports since the [BUG-CST] fix.
        f = fullfile(files(k).folder, files(k).name);
        p = parse_cst_file(f);
        names = fieldnames(p.components);
        raw = readmatrix(f, 'NumHeaderLines', 2);
        sz = size(p.E_abs);
        a = reshape(raw(:, 4) .* exp(1i * deg2rad(raw(:, 5))), sz);
        b = reshape(raw(:, 6) .* exp(1i * deg2rad(raw(:, 7))), sz);
        total = reshape(raw(:, 3), sz);
        mask = total > 1e-2 * max(total(:));
        rms_field = sqrt(abs(a) .^ 2 + abs(b) .^ 2);
        ellipse   = sqrt((abs(a) .^ 2 + abs(b) .^ 2 + abs(a .^ 2 + b .^ 2)) / 2);
        power_sum = abs(a) + abs(b);
        worst = max(worst, [max(abs(20 * log10(rms_field(mask) ./ total(mask)))), ...
                            max(abs(20 * log10(ellipse(mask)   ./ total(mask)))), ...
                            max(abs(10 * log10(power_sum(mask) ./ total(mask))))]);
    end
    fprintf('  %-22s %-14s %10.3f %10.3f %10.3f\n', TXT_FOLDERS{i}, strjoin(names', '/'), worst);
end

% ────────────────────────── CHECK 3 ───────────────────────────────

fprintf('\nCHECK 3  export resolution (%s, thinned from 1 deg)\n', RESOLUTION_FOLDER);
files = dir(fullfile(data_root, RESOLUTION_FOLDER, '*.ffs'));
n_el = numel(files);
for k = 1:n_el
    p = parse_ffs_file(fullfile(files(k).folder, files(k).name));
    if k == 1
        theta_deg = p.theta_deg(:);
        phi_deg   = p.phi_deg(:);
        e_theta = zeros(n_el, numel(theta_deg), numel(phi_deg));
        e_phi   = e_theta;
    end
    e_theta(k, :, :) = p.components.Theta.complex;
    e_phi(k, :, :)   = p.components.Phi.complex;
end
[~, i_th] = min(abs(theta_deg - STEER_THETA_DEG));
[~, i_ph] = min(abs(phi_deg - STEER_PHI_DEG));
steer = conj(e_theta(:, i_th, i_ph));
cases = {'element 1', [1; zeros(n_el - 1, 1)]; ...
         sprintf('array steered %d/%d', STEER_THETA_DEG, STEER_PHI_DEG), steer / norm(steer)};
fprintf('  %-22s %5s %14s %16s\n', 'case', 'step', 'norm err dB', 'worst peak miss dB');
for c = 1:size(cases, 1)
    w = cases{c, 2};
    u = abs(squeeze(sum(w .* e_theta, 1))) .^ 2 + abs(squeeze(sum(w .* e_phi, 1))) .^ 2;
    [d_theta, d_phi, sin_theta] = grid_steps(theta_deg, phi_deg);
    p_ref = sum(u .* sin_theta, 'all') * d_theta * d_phi;
    for s = GRID_STEPS_DEG
        t_idx = 1:s:numel(theta_deg);
        [dt, dp, st] = grid_steps(theta_deg(t_idx), phi_deg(1:s:end));
        p_coarse = sum(u(t_idx, 1:s:end) .* st, 'all') * dt * dp;
        worst_miss = 0;
        for o1 = 0:s - 1        % every alignment of the coarse grid to the beam
            for o2 = 0:s - 1
                u_s = u(1 + o1:s:end, 1 + o2:s:end);
                worst_miss = min(worst_miss, 10 * log10(max(u_s(:)) / max(u(:))));
            end
        end
        fprintf('  %-22s %4d° %14.3f %16.2f\n', cases{c, 1}, s, 10 * log10(p_coarse / p_ref), worst_miss);
    end
end

% ────────────────────────── CHECK 4 ───────────────────────────────

fprintf('\nCHECK 4  CST Abs(E) (ellipse major axis) vs RMS total, worst inside -3 dB beam\n');
for i = 4:numel(TXT_FOLDERS)
    files = dir(fullfile(data_root, TXT_FOLDERS{i}, '*.txt'));
    worst = 0;
    for k = 1:numel(files)
        p = parse_cst_file(fullfile(files(k).folder, files(k).name));
        names = fieldnames(p.components);
        t = abs(p.components.(names{1}).complex) .^ 2 + abs(p.components.(names{2}).complex) .^ 2;
        beam = t >= 0.5 * max(t(:));
        worst = min(worst, min(10 * log10(p.E_abs(beam) .^ 2 ./ t(beam))));
    end
    fprintf('  %-22s %.2f dB\n', TXT_FOLDERS{i}, worst);
end

% ────────────────────────── HELPERS ───────────────────────────────

function [d_theta_rad, d_phi_rad, sin_theta] = grid_steps(theta_deg, phi_deg)
% Rectangle-rule steps and the sin(theta) solid-angle weight, as in
% compute_directivity_dbi_grid.
d_theta_rad = deg2rad(mean(diff(theta_deg(:))));
d_phi_rad   = deg2rad(mean(diff(phi_deg(:))));
sin_theta   = sin(deg2rad(theta_deg(:)));
end
