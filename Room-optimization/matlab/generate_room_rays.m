function rays = generate_room_rays(profile, room, random_stream)
% ══════════════════════════════════════════════════════════════════
% GENERATE_ROOM_RAYS
% One static channel realization in the room: every ray's complex gain,
% delay and arrival direction at the device.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   rays = GENERATE_ROOM_RAYS(profile, room, random_stream)
%
%   This is the TRUTH. It builds the channel and is never shown to a receiver
%   (see simulate_room_snapshots, the boundary).
%
%   RAYS (TR 38.901 clause 7.7.1, Steps 1, 2 and 10, arrival side):
%     - every Laplacian cluster n splits into M = 20 rays at
%           AOA_n,m = AOA_n + c_ASA * alpha_m,   ZOA_n,m = ZOA_n + c_ZSA * alpha_pi(m)
%       with alpha_m the offsets of Table 7.5-3 and pi a random permutation:
%       the random AOA-ZOA coupling of Step 2;
%     - each ray carries power P_n / M and a phase uniform on (-pi, pi]
%       (Step 10); held fixed for the realization, since there is no Doppler;
%     - the specular LOS entry is a single ray of power P_LOS, with the
%       geometric phase -2 pi d_3D / lambda (customer's note, section 3).
%
%   PLACING THE MODEL IN THE ROOM. CDL angles describe one generic link; here
%   the device stands at a random spot in the room and the AP is overhead.
%     - LOS model: one rotation carries the model's LOS direction onto the true
%       device-to-AP direction, then a random roll about that direction spins
%       the clusters around it. The LOS lands exactly where the AP is, and
%       every angle between paths, hence every spread, is kept.
%     - NLOS model: no LOS anchors the rotation, so the tabulated zenith angles
%       are kept and the whole set is spun about the vertical by a random
%       azimuth (agreed with the user).
%
%   Inputs:
%       profile       : struct from cdl_profile.
%       room          : struct from customer_room.
%       random_stream : RandStream, advanced in place.
%
%   Outputs:
%       rays : struct with fields
%           amplitude          : (n_rays x 1) complex gain, sqrt(power) * exp(j phase).
%                                sum |amplitude|^2 = 1. Units: none.
%           direction          : (n_rays x 3) unit vectors in the room frame,
%                                pointing FROM the device TOWARD where each ray
%                                arrives from (TR r_rx). Units: none.
%           model_direction    : (n_rays x 3) the same rays in the CDL table's
%                                frame, before rotation (kept for gate G4).
%           delay_ns           : (n_rays x 1) cluster delay of each ray. Units: ns.
%           is_los             : (n_rays x 1) logical.
%           device_position_m  : (1 x 3) device reference point. Units: m.
%           ap_distance_m      : device-to-AP distance d_3D. Units: m.
%           los_direction      : (1 x 3) device-to-AP unit vector, from the
%                                geometry (also returned when the LOS is
%                                blocked and no ray uses it). Units: none.

% ────────────────────────── CONSTANTS ─────────────────────────────

% Table 7.5-3: ray offset angles for a cluster rms spread of 1, M = 20.
RAY_OFFSETS = [0.0447, 0.1413, 0.2492, 0.3715, 0.5129, ...
               0.6797, 0.8844, 1.1481, 1.5195, 2.1551];
RAY_OFFSETS = [RAY_OFFSETS; -RAY_OFFSETS];
RAY_OFFSETS = RAY_OFFSETS(:);
RAYS_PER_CLUSTER = numel(RAY_OFFSETS);

% ────────────────────────── DEVICE POSITION ───────────────────────

low = room.position_margin_m;
span = room.size_m(1:2) - 2 * room.position_margin_m;
device_xy = low + span .* rand(random_stream, 1, 2);
device_position_m = [device_xy, room.device_height_m];

to_ap = room.ap_position_m - device_position_m;
ap_distance_m = norm(to_ap);
los_direction = to_ap / ap_distance_m;

% ────────────────────────── RAYS IN THE MODEL FRAME ───────────────

n_clusters = numel(profile.power_linear);
aoa_deg = [];
zoa_deg = [];
power = [];
delay_ns = [];
is_los = [];
for n = 1:n_clusters
    if profile.is_los(n)
        % The specular path: one ray, no intra-cluster spread.
        aoa_deg = [aoa_deg; profile.aoa_deg(n)]; %#ok<AGROW>
        zoa_deg = [zoa_deg; profile.zoa_deg(n)]; %#ok<AGROW>
        power = [power; profile.power_linear(n)]; %#ok<AGROW>
        delay_ns = [delay_ns; profile.delay_ns(n)]; %#ok<AGROW>
        is_los = [is_los; true]; %#ok<AGROW>
    else
        % Step 2: couple the azimuth and zenith offsets at random.
        coupling = randperm(random_stream, RAYS_PER_CLUSTER);
        cluster_aoa = profile.aoa_deg(n) + profile.cluster_asa_deg * RAY_OFFSETS;
        cluster_zoa = profile.zoa_deg(n) + profile.cluster_zsa_deg * RAY_OFFSETS(coupling);
        aoa_deg = [aoa_deg; cluster_aoa]; %#ok<AGROW>
        zoa_deg = [zoa_deg; cluster_zoa]; %#ok<AGROW>
        power = [power; repmat(profile.power_linear(n) / RAYS_PER_CLUSTER, RAYS_PER_CLUSTER, 1)]; %#ok<AGROW>
        delay_ns = [delay_ns; repmat(profile.delay_ns(n), RAYS_PER_CLUSTER, 1)]; %#ok<AGROW>
        is_los = [is_los; false(RAYS_PER_CLUSTER, 1)]; %#ok<AGROW>
    end
end
is_los = logical(is_los);

% Spherical to Cartesian, TR 38.901 Eq. 7.1-6 convention (zenith from +z).
model_direction = [sind(zoa_deg) .* cosd(aoa_deg), ...
                   sind(zoa_deg) .* sind(aoa_deg), ...
                   cosd(zoa_deg)];

% ────────────────────────── PHASES (STEP 10) ──────────────────────

phase_rad = pi * (2 * rand(random_stream, numel(power), 1) - 1);
% The LOS phase follows the geometry (customer's note, section 3).
phase_rad(is_los) = -2 * pi * ap_distance_m / room.wavelength_m;

% ────────────────────────── INTO THE ROOM ─────────────────────────

roll_rad = 2 * pi * rand(random_stream);
if any(is_los)
    model_los = model_direction(find(is_los, 1), :).';
    onto_ap = rotation_between(model_los, los_direction.');
    rotation = rotation_about_axis(los_direction.', roll_rad) * onto_ap;
else
    rotation = rotation_about_axis([0; 0; 1], roll_rad);
end
room_direction = (rotation * model_direction.').';

rays = struct( ...
    'amplitude',         sqrt(power) .* exp(1i * phase_rad), ...
    'direction',         room_direction, ...
    'model_direction',   model_direction, ...
    'delay_ns',          delay_ns, ...
    'is_los',            is_los, ...
    'device_position_m', device_position_m, ...
    'ap_distance_m',     ap_distance_m, ...
    'los_direction',     los_direction);
end
