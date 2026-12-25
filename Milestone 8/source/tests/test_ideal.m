function checks = test_ideal(ideal_configs)
% ══════════════════════════════════════════════════════════════════
% TEST_IDEAL
% The textbook example arrays (synthetic_*): do the files hold the arrays
% they claim to, and does the bench run on them?
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (tests)
% ══════════════════════════════════════════════════════════════════
%
%   checks = TEST_IDEAL(ideal_configs)
%
%   The positions and gains expected are written out here, not taken from
%   what made the files. For each array:
%     I1 its config validates and its files load without a warning, on the
%        1 degree grid, as a linear-phase band;
%     I2 the phase centres fitted from the patterns are the array's geometry;
%     I3 each element's gain toward three directions is the closed form's;
%     I4 a single run: the jammer is outside the main beam, gap MVDR is
%        within 1 dB of the oracle, and the plain beam is much worse;
%     I5 a jammer map of the whole sphere: every direction gives a number,
%        also those where an ideal element's gain would be zero.
%
%   Inputs:
%       ideal_configs : cell of config paths, one per ideal array.
%
%   Outputs:
%       checks : struct array (name, ok, detail).

% ────────────────────────── CONSTANTS ─────────────────────────────

POSITION_TOLERANCE_WAVELENGTHS = 0.005;
COHERENCE_MIN = 0.9999;
GAIN_TOLERANCE_DB = 0.02;
GAP_LOSS_MAX_DB = 1;
PLAIN_LOSS_MIN_DB = 5;

checks = struct('name', {}, 'ok', {}, 'detail', {});
for k = 1:numel(ideal_configs)
    path = ideal_configs{k};
    [cfg, warnings] = validate_config(read_config(path), fileparts(path));
    model = array_load(cfg.arrays(1), cfg.carrier_hz);
    [positions, directions, gains_dbi] = expected_array(model.name);

    % ── I1 ──
    n_elements = size(positions, 1);
    ok = isempty(warnings) && isempty(model.warnings) && strcmp(model.band, 'linear') && ...
         isequal(size(model.element_patterns), [n_elements, 181, 360]) && ...
         all(isfinite(model.element_patterns(:)));
    checks(end + 1) = check(sprintf('I1 %s loads', model.name), ok, sprintf('%d elements, %s band, %d warnings', ...
        model.n_elements, model.band, numel(warnings) + numel(model.warnings))); %#ok<AGROW>

    % ── I2 ──
    difference = model.phase_centres_wavelengths - (positions - positions(1, :));
    worst = max(sqrt(sum(difference .^ 2, 2)));
    checks(end + 1) = check(sprintf('I2 %s: the fitted phase centres are its geometry', model.name), ...
        worst <= POSITION_TOLERANCE_WAVELENGTHS && min(model.phase_centre_coherence) >= COHERENCE_MIN, ...
        sprintf('largest error %.1g wavelengths, coherence %.5f or more', worst, ...
        min(model.phase_centre_coherence))); %#ok<AGROW>

    % ── I3 ──
    found_dbi = zeros(n_elements, numel(gains_dbi));
    for d = 1:numel(gains_dbi)
        found_dbi(:, d) = 20 * log10(abs(steering(model, directions(d, 1), directions(d, 2))));
    end
    worst = max(max(abs(found_dbi - gains_dbi)));
    checks(end + 1) = check(sprintf('I3 %s: the elements'' gains are the closed form''s', model.name), ...
        worst <= GAIN_TOLERANCE_DB, sprintf('largest difference %.2g dB over %d directions (%s dBi)', worst, ...
        numel(gains_dbi), strjoin(compose('%.2f', gains_dbi), ', '))); %#ok<AGROW>

    % ── I4 ──
    result = bench_single(cfg, warnings, model, 0, []);
    [gap_loss, plain_loss] = median_losses(result);
    checks(end + 1) = check(sprintf('I4 %s: a single run', model.name), ...
        ~result.profile.is_jammer_in_beam && gap_loss < GAP_LOSS_MAX_DB && plain_loss > PLAIN_LOSS_MIN_DB, ...
        sprintf(['below the oracle: gap MVDR %.2f dB, plain beam %.2f dB; beam %.1f dBi, guard sector ' ...
        '%.1f deg, jammer %.1f deg away; %d warnings'], gap_loss, plain_loss, result.profile.quiescent_dbi, ...
        result.profile.guard_deg, result.profile.separation_deg, numel(result.warnings))); %#ok<AGROW>

    % ── I5 ──
    coarse = case_config(path, {'jammer_map.step_deg', 30, 'run.seeds', cfg.run.seeds(1), ...
                                'hardware.build_seeds', cfg.hardware.build_seeds(1), 'sweep.workers', 0});
    map = bench_jammer_map(coarse, {}, {model}, []);
    values = map.arrays(1).gap_nojam_mer;
    checks(end + 1) = check(sprintf('I5 %s: a jammer map of the whole sphere', model.name), ...
        ~map.cancelled && all(isfinite(values(:))), sprintf('%d directions, %d not finite', ...
        numel(map.theta_deg) * numel(map.phi_deg), sum(~isfinite(values(:))))); %#ok<AGROW>
end
end

% ────────────────────────── WHAT IS EXPECTED ──────────────────────

function [positions, directions, gains_dbi] = expected_array(name)
% Element positions (wavelengths), and one element's gain (dBi) toward three
% directions (theta, phi in degrees).
DIPOLE_PEAK_DBI = 2.151;                    % a half-wave dipole, 1.641
PATCH_PEAK_DBI = 7.04;                      % the peak itself is what the files' power integral gives
switch name
    case 'synthetic_dipole_line_8'
        positions = [(-1.75:0.5:1.75).', zeros(8, 2)];
    case 'synthetic_dipole_ring_8'
        radius = 0.25 / sind(22.5);
        angle_deg = (0:45:315).';
        positions = radius * [cosd(angle_deg), sind(angle_deg), zeros(8, 1)];
    case 'synthetic_patch_4x4'
        [x, y] = ndgrid(-0.75:0.5:0.75);
        positions = [x(:), y(:), zeros(16, 1)];
    otherwise
        error('test_ideal:Array', 'No expected geometry for %s.', name);
end
if strcmp(name, 'synthetic_patch_4x4')
    % Broadside; 40 deg in the E plane, cos(k L/2 sin); 40 deg in the H plane, cos(theta) sinc(W sin).
    side = 0.5 / sqrt(2.2);
    directions = [0, 0; 40, 0; 40, 90];
    slot = pi * side * sind(40);
    gains_dbi = PATCH_PEAK_DBI + 20 * log10([1, cos(slot), cosd(40) * sin(slot) / slot]);
else
    % Broadside; two angles off it: cos(90 deg cos(theta)) / sin(theta).
    directions = [90, 0; 60, 100; 30, 215];
    gains_dbi = DIPOLE_PEAK_DBI + 20 * log10([1, cosd(45) / sind(60), cosd(90 * cosd(30)) / sind(30)]);
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function [gap_loss, plain_loss] = median_losses(result)
% Median MER below the oracle's over every scored packet of every run. Units: dB.
mer = result.mer_db(:, result.scored, :);          % (runs x packets x methods)
column = @(name) reshape(mer(:, :, strcmp(result.methods, name)), [], 1);
gap_loss = median(column('oracle') - column('gap_mvdr'));
plain_loss = median(column('oracle') - column('plain'));
end

function c = check(name, ok, detail)
c = struct('name', name, 'ok', logical(ok), 'detail', detail);
end
