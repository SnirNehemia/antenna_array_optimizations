function test_room_channel()
% ══════════════════════════════════════════════════════════════════
% TEST_ROOM_CHANNEL
% The R1 acceptance gates. Nothing downstream is trusted until these pass.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   TEST_ROOM_CHANNEL() runs every gate, prints PASS/FAIL with the measured
%   numbers, and errors at the end if any gate failed.
%
%   G1  The port: cdl_profile reproduces the customer's tdl_profile output
%       (checks/fixtures/tdl_profiles.csv, written by their own code) for
%       every case used -- CDL-D at K 3/7/11 dB and DS 5/10/15 ns, CDL-A.
%   G2  The customer's statistics, through an ISOTROPIC antenna: K = 7.00 dB
%       in the ray set, mean channel energy 1, a moment estimate of K near
%       7 dB, a 22 MHz diffuse coherence bandwidth and |R(df)| >= 0.87 to
%       200 MHz -- every figure in their note.
%   G3  pattern_response returns the CST value on grid directions, and agrees
%       with antijam_clear/steering_vector there.
%   G4  Geometry: the LOS ray arrives from the AP, the rotation keeps every
%       angle between rays, and the NLOS spin keeps every zenith angle.
%   G5  channel_vector of a single ray is that direction's steering vector,
%       in both orientations.
%   G6  Receivers: the oracle gives |h|^2 / sigma^2 exactly, and the eigen-beam
%       reaches it at high SNR with many samples.

repository_root = setup_room_paths();
room_folder = fullfile(repository_root, 'Room-optimization');
data_folder = fullfile(repository_root, 'data');
failures = {};

% ────────────────────────── G1: PORT PARITY ───────────────────────

% Tolerances: the port is the same arithmetic in double precision.
DELAY_TOLERANCE_NS = 1e-9;
POWER_RELATIVE_TOLERANCE = 1e-12;

fixture = readtable(fullfile(room_folder, 'checks', 'fixtures', 'tdl_profiles.csv'), ...
                    'TextType', 'string');
% One key per case. NLOS rows have no K (NaN), and unique() never groups
% NaNs, so the key spells it out.
k_text = string(fixture.k_db);
k_text(isnan(fixture.k_db)) = "none";
case_key = fixture.model + "|" + string(fixture.ds_ns) + "|" + k_text;
[~, first_row] = unique(case_key, 'stable');
worst_delay = 0;
worst_power = 0;
for c = 1:numel(first_row)
    rows = case_key == case_key(first_row(c));
    expected = sortrows(fixture(rows, :), 'tap');
    k_db = fixture.k_db(first_row(c));
    if isnan(k_db)
        k_db = [];
    end
    profile = cdl_profile(char(fixture.model(first_row(c))), fixture.ds_ns(first_row(c)), k_db);
    if numel(profile.delay_ns) ~= height(expected) || any(profile.is_los ~= logical(expected.is_los))
        worst_delay = inf;
        continue
    end
    worst_delay = max(worst_delay, max(abs(profile.delay_ns - expected.delay_ns)));
    worst_power = max(worst_power, max(abs(profile.power_linear - expected.power_lin) ./ expected.power_lin));
end
failures = report('G1', worst_delay < DELAY_TOLERANCE_NS && worst_power < POWER_RELATIVE_TOLERANCE, ...
    sprintf('%d profiles; worst delay error %.1e ns, worst relative power error %.1e', ...
            numel(first_row), worst_delay, worst_power), failures);

% ────────────────────────── G2: CUSTOMER STATISTICS ───────────────

% Realizations for the Monte-Carlo checks: mean energy has a standard error
% of about 0.004 at this count.
N_STATISTICS = 20000;
K_TOLERANCE_DB = 0.3;
ENERGY_TOLERANCE = 0.02;

room = customer_room();
profile = cdl_profile('D', 10, 7);
isotropic = isotropic_array();
stream = RandStream('mt19937ar', 'Seed', 1);

rays = generate_room_rays(profile, room, stream);
ray_k_db = 10 * log10(sum(abs(rays.amplitude(rays.is_los)) .^ 2) / ...
                      sum(abs(rays.amplitude(~rays.is_los)) .^ 2));
ray_energy = sum(abs(rays.amplitude) .^ 2);

channel_power = zeros(N_STATISTICS, 1);
for r = 1:N_STATISTICS
    rays = generate_room_rays(profile, room, stream);
    channel_power(r) = abs(channel_vector(isotropic, rays, device_orientation('face_up'))) ^ 2;
end
mean_energy = mean(channel_power);
% Ricean moment estimate: gamma = E|h|^4 / (E|h|^2)^2 = (K^2 + 4K + 2) / (K + 1)^2.
gamma = mean(channel_power .^ 2) / mean_energy ^ 2;
moment_k_db = 10 * log10((2 - gamma + sqrt(2 - gamma)) / (gamma - 1));

% Frequency correlation exactly as the customer's script computes it.
frequency_offset_hz = linspace(0, 200e6, 2001);
full_correlation = abs(exp(-2i * pi * frequency_offset_hz(:) * profile.delay_ns.' * 1e-9) ...
                       * profile.power_linear);
diffuse_power = profile.power_linear(~profile.is_los) / sum(profile.power_linear(~profile.is_los));
diffuse_correlation = abs(exp(-2i * pi * frequency_offset_hz(:) * profile.delay_ns(~profile.is_los).' * 1e-9) ...
                          * diffuse_power);
coherence_mhz = frequency_offset_hz(find(diffuse_correlation < 0.5, 1)) / 1e6;
minimum_correlation = min(full_correlation);

g2_pass = abs(ray_k_db - 7) < 1e-9 && abs(ray_energy - 1) < 1e-12 && ...
          abs(mean_energy - 1) < ENERGY_TOLERANCE && abs(moment_k_db - 7) < K_TOLERANCE_DB && ...
          round(coherence_mhz) == 22 && round(minimum_correlation, 2) >= 0.87;
failures = report('G2', g2_pass, sprintf( ...
    ['ray-set K %.4f dB, energy %.4f; Monte Carlo (%d) mean |h|^2 %.4f, moment K %.2f dB; ' ...
     'coherence %.0f MHz; min |R| %.3f'], ...
    ray_k_db, ray_energy, N_STATISTICS, mean_energy, moment_k_db, coherence_mhz, minimum_correlation), ...
    failures);

% ────────────────────────── G3: PATTERN LOOKUP ────────────────────

arrays = {load_device_array(fullfile(data_folder, 'spacing0.6'), 'Cross'), ...
          load_device_array(fullfile(data_folder, 'irregular_array_4'), 'Copol')};
% Grid points to probe, including the phi wrap. The poles are probed at
% phi = 0 only: a polar direction has no azimuth (atan2 returns 0 there), and
% at the BACK pole the Ludwig-3 components these arrays use are singular --
% co = -E_x cos(2 phi) - E_y sin(2 phi) -- so the CST file legitimately holds
% different values along phi for one physical direction. Measured separately
% below and documented in README (scalar-model limitation).
PROBE_THETA_DEG = [1 37 90 133 179];
PROBE_PHI_DEG = [0 1 91 180 271 358 359];
probes = [repmat(PROBE_THETA_DEG(:), numel(PROBE_PHI_DEG), 1), ...
          kron(PROBE_PHI_DEG(:), ones(numel(PROBE_THETA_DEG), 1))];
probes = [probes; 0 0; 180 0];
worst_lookup = 0;
worst_steering = 0;
for a = 1:numel(arrays)
    array = arrays{a};
    for p = 1:size(probes, 1)
        theta = probes(p, 1);
        phi = probes(p, 2);
        direction = [sind(theta) * cosd(phi), sind(theta) * sind(phi), cosd(theta)];
        expected = array.element_patterns(:, array.theta_deg == theta, array.phi_deg == phi);
        interpolated = pattern_response(array, direction);
        from_antijam = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, theta, phi);
        scale = max(abs(expected));
        worst_lookup = max(worst_lookup, max(abs(interpolated - expected)) / scale);
        worst_steering = max(worst_steering, max(abs(from_antijam - expected)) / scale);
    end
end
failures = report('G3', worst_lookup < 1e-9 && worst_steering == 0, sprintf( ...
    '%d grid directions x 2 arrays; worst relative error %.1e (interpolation), %.1e (steering_vector)', ...
    size(probes, 1), worst_lookup, worst_steering), failures);

% Information, not a gate: how far each array's pattern varies along phi at
% the two poles (zero for a component that is well defined there).
for a = 1:numel(arrays)
    patterns = arrays{a}.element_patterns;
    front = squeeze(patterns(:, 1, :));
    back = squeeze(patterns(:, end, :));
    fprintf('INFO  G3  %s: pattern spread along phi at the pole, relative: front %.1e, back %.2f\n', ...
            arrays{a}.name, max(max(abs(front - front(:, 1)))) / max(abs(front(:))), ...
            max(max(abs(back - back(:, 1)))) / max(abs(back(:))));
end

% ────────────────────────── G4: GEOMETRY ──────────────────────────

N_GEOMETRY = 200;
worst_los = 0;
worst_angle_los = 0;
worst_angle_nlos = 0;
worst_zenith = 0;
nlos_profile = cdl_profile('A', 10, []);
for r = 1:N_GEOMETRY
    rays = generate_room_rays(profile, room, stream);
    worst_los = max(worst_los, 1 - rays.direction(rays.is_los, :) * rays.los_direction.');
    worst_angle_los = max(worst_angle_los, max(max(abs(rays.direction * rays.direction.' ...
                                                - rays.model_direction * rays.model_direction.'))));
    rays = generate_room_rays(nlos_profile, room, stream);
    worst_angle_nlos = max(worst_angle_nlos, max(max(abs(rays.direction * rays.direction.' ...
                                                  - rays.model_direction * rays.model_direction.'))));
    worst_zenith = max(worst_zenith, max(abs(rays.direction(:, 3) - rays.model_direction(:, 3))));
end
failures = report('G4', worst_los < 1e-12 && worst_angle_los < 1e-12 && ...
                  worst_angle_nlos < 1e-12 && worst_zenith < 1e-12, sprintf( ...
    ['%d draws each; LOS off the AP direction by 1-cos = %.1e; ' ...
     'angle change %.1e (LOS) %.1e (NLOS); NLOS zenith change %.1e'], ...
    N_GEOMETRY, worst_los, worst_angle_los, worst_angle_nlos, worst_zenith), failures);

% ────────────────────────── G5: ONE RAY = STEERING VECTOR ─────────

array = arrays{2};
single_ray = struct('amplitude', 1, 'direction', [], 'is_los', true);
% Face-up: a ray from room (theta 37, phi 91) is the local (37, 91).
single_ray.direction = [sind(37) * cosd(91), sind(37) * sind(91), cosd(37)];
face_up_error = max(abs(channel_vector(array, single_ray, device_orientation('face_up')) ...
                        - steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, 37, 91)));
% Upright facing +x: a ray from room +x hits the array face, local theta = 0;
% a ray from straight above (room +z) arrives along local +y: theta 90, phi 90.
single_ray.direction = [1 0 0];
upright_face_error = max(abs(channel_vector(array, single_ray, device_orientation('upright_x')) ...
                             - array.element_patterns(:, 1, 1)));
single_ray.direction = [0 0 1];
upright_top_error = max(abs(channel_vector(array, single_ray, device_orientation('upright_x')) ...
                            - steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, 90, 90)));
worst_single = max([face_up_error, upright_face_error, upright_top_error]) / max(abs(array.element_patterns(:)));
failures = report('G5', worst_single < 1e-9, sprintf( ...
    'face-up (37,91), upright from the face and from above; worst relative error %.1e', worst_single), failures);

% ────────────────────────── G6: RECEIVERS ─────────────────────────

HIGH_SNR_DB = 40;
MANY_SNAPSHOTS = 2000;
EIGEN_TOLERANCE_DB = 0.01;
rays = generate_room_rays(profile, room, stream);
channel = channel_vector(array, rays, device_orientation('face_up'));
noise_power = 10 ^ (-HIGH_SNR_DB / 10);
oracle_db = output_snr_db(channel, channel, noise_power);
exact_db = 10 * log10(sum(abs(channel) .^ 2) / noise_power);
snapshots = simulate_room_snapshots(channel, noise_power, MANY_SNAPSHOTS, stream);
eigen_db = output_snr_db(eigen_beam_weights(snapshots), channel, noise_power);
failures = report('G6', abs(oracle_db - exact_db) < 1e-9 && oracle_db - eigen_db < EIGEN_TOLERANCE_DB, ...
    sprintf('oracle %.4f dB (|h|^2/sigma^2 %.4f dB); eigen-beam %.4f dB at %d dB, %d samples', ...
            oracle_db, exact_db, eigen_db, HIGH_SNR_DB, MANY_SNAPSHOTS), failures);

% ────────────────────────── VERDICT ───────────────────────────────

if isempty(failures)
    fprintf('\nAll gates passed.\n');
else
    error('test_room_channel:Failed', 'Failed gates: %s', strjoin(failures, ', '));
end
end

function failures = report(gate, passed, detail, failures)
% Print one gate's verdict and collect the failures.
if passed
    fprintf('PASS  %s  %s\n', gate, detail);
else
    fprintf('FAIL  %s  %s\n', gate, detail);
    failures{end + 1} = gate;
end
end

function array = isotropic_array()
% One isotropic, lossless element (|e| = 1 everywhere): what the customer's
% TDL model assumes. Same 1-degree grid as the CST exports.
theta_deg = (0:180).';
phi_deg = (0:359).';
array = struct('name', 'isotropic', 'component_name', 'n/a', ...
               'element_patterns', ones(1, numel(theta_deg), numel(phi_deg)), ...
               'theta_deg', theta_deg, 'phi_deg', phi_deg, 'n_elements', 1);
end
