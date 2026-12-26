function profile = array_profile(model, signal_theta_deg, signal_phi_deg)
% ══════════════════════════════════════════════════════════════════
% ARRAY_PROFILE
% The array measured against the direction it listens to: its beamwidths,
% the guard sector around the signal, and whether it can see that
% direction at all.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   profile = ARRAY_PROFILE(model, signal_theta_deg, signal_phi_deg)
%
%   THE BEAM MEASURED is the plain (quiescent) beam toward the signal, w =
%   e_s / (e_s' e_s): what the array forms when it is not adapting.
%
%   GUARD SECTOR = half the wider 3 dB beamwidth. A jammer closer to the
%   signal than that is inside the main lobe: no method can null it without
%   losing the signal (interface #22: the bench warns and runs). The widths:
%     - in theta, on the theta cut at the signal's phi, completed over the
%       pole by the cut at phi + 180;
%     - across, on the phi cut at the signal's theta, converted from degrees
%       of azimuth to the true angle on the sky (2 asin(sin theta sin(w/2)));
%       at the pole itself, on the theta cut at phi + 90 instead.
%   A cut that never falls 3 dB is given its full span.
%
%   ILLUMINATION. The signal direction's matched-filter power ||e_s||^2
%   against the best direction on the grid; more than 40 dB below it, the
%   array cannot receive the signal there and the geometry is not a test.
%
%   ELEMENT SPREAD toward the signal, s = N sum|e_n|^4 / (sum|e_n|^2)^2: 1 when
%   every element sees the direction equally, up to N when one element does
%   all the receiving. The loading rule needs it (loading_rule).
%
%   GAINS toward the signal: element_gain_dbi, the elements' mean realized
%   gain; array_gain_dbi = 10 log10 sum|e_n|^2, the realized gain of the best
%   beam there (the mean plus 10 log10 N). quiescent_dbi is that beam's
%   DIRECTIVITY: it leaves out the elements' losses and mismatch.
%
%   MIRROR. Planar arrays cannot tell theta from 180 - theta. Benign for
%   nulling (the vectors are identical, so a null at the mirror is the null);
%   reported for the display.
%
%   Inputs:
%       model            : struct from array_load.
%       signal_theta_deg : Units: degrees.
%       signal_phi_deg   : Units: degrees.
%
%   Outputs:
%       profile : struct with fields signal_theta_deg, signal_phi_deg,
%                 quiescent_dbi, hpbw_theta_deg, hpbw_phi_deg, guard_deg,
%                 mirror_coherence, is_mirror_ambiguous, visibility_db,
%                 is_illuminated, element_spread, element_gain_dbi,
%                 array_gain_dbi.

% ────────────────────────── CONSTANTS ─────────────────────────────

MIRROR_COHERENCE_THRESHOLD = 0.99;
GUARD_FRACTION_OF_BEAMWIDTH = 0.5;      % a judgement, stated in one place
TARGET_VISIBILITY_FLOOR_DB = -40.0;
POLE_TOLERANCE = 1e-9;

patterns = model.element_patterns;
theta_deg = model.theta_deg(:);
phi_deg = model.phi_deg(:);

% ────────────────────────── THE QUIESCENT BEAM ────────────────────

signal_steering = steering(model, signal_theta_deg, signal_phi_deg);
weights = plain_beam(signal_steering);
% sum_n w_n E_n is w.' e; the bench's convention is y = w' x, hence conj().
array_factor = reshape(sum(reshape(conj(weights), [], 1, 1) .* patterns, 1), numel(theta_deg), numel(phi_deg));
directivity_dbi = directivity_grid(array_factor, theta_deg, phi_deg);
theta_index = nearest_index(theta_deg, signal_theta_deg);
phi_index = nearest_index(phi_deg, signal_phi_deg);
quiescent_dbi = directivity_dbi(theta_index, phi_index);

% ────────────────────────── BEAMWIDTHS ────────────────────────────

theta_step = grid_step(theta_deg);
phi_step = grid_step(phi_deg);
opposite_index = nearest_index(phi_deg, wrap_phi(signal_phi_deg + 180.0, phi_deg));
theta_span = (numel(theta_deg) - 1) * theta_step;
hpbw_theta_deg = full_span_if_no_crossing(hpbw(directivity_dbi(:, phi_index), theta_index - 1, ...
                                               directivity_dbi(:, opposite_index)) * theta_step, theta_span);

% Phi is circular and hpbw scans linearly: rotate the peak to the middle.
phi_cut = directivity_dbi(theta_index, :).';
shift = floor(numel(phi_deg) / 2) - (phi_index - 1);
phi_span = numel(phi_deg) * phi_step;
hpbw_azimuth_deg = full_span_if_no_crossing(hpbw(circshift(phi_cut, shift), floor(numel(phi_deg) / 2), []) ...
                                            * phi_step, phi_span);
if abs(sind(signal_theta_deg)) < POLE_TOLERANCE
    across = nearest_index(phi_deg, wrap_phi(signal_phi_deg + 90.0, phi_deg));
    across_opposite = nearest_index(phi_deg, wrap_phi(signal_phi_deg + 270.0, phi_deg));
    hpbw_phi_deg = full_span_if_no_crossing(hpbw(directivity_dbi(:, across), theta_index - 1, ...
                                                 directivity_dbi(:, across_opposite)) * theta_step, theta_span);
else
    half_width = min(hpbw_azimuth_deg, 180.0) / 2;
    hpbw_phi_deg = 2 * asind(abs(sind(signal_theta_deg)) * sind(half_width));
end
guard_deg = GUARD_FRACTION_OF_BEAMWIDTH * max(hpbw_theta_deg, hpbw_phi_deg);

% ────────────────────────── MIRROR AND VISIBILITY ─────────────────

mirror = steering(model, 180.0 - signal_theta_deg, signal_phi_deg);
norm_product = norm(signal_steering) * norm(mirror);
if norm_product <= 0
    mirror_coherence = 0.0;
else
    mirror_coherence = abs(signal_steering' * mirror) / norm_product;
end
power_over_grid = squeeze(sum(abs(patterns) .^ 2, 1));
best_power = max(power_over_grid(:));
target_power = real(signal_steering' * signal_steering);
if best_power <= 0 || target_power <= 0
    visibility_db = -Inf;
else
    visibility_db = 10 * log10(target_power / best_power);
end

element_power = abs(signal_steering) .^ 2;
element_spread = numel(signal_steering) * sum(element_power .^ 2) / sum(element_power) ^ 2;

profile = struct('signal_theta_deg', signal_theta_deg, 'signal_phi_deg', signal_phi_deg, ...
    'quiescent_dbi', quiescent_dbi, 'hpbw_theta_deg', hpbw_theta_deg, 'hpbw_phi_deg', hpbw_phi_deg, ...
    'guard_deg', guard_deg, 'mirror_coherence', mirror_coherence, ...
    'is_mirror_ambiguous', mirror_coherence > MIRROR_COHERENCE_THRESHOLD, ...
    'visibility_db', visibility_db, 'is_illuminated', visibility_db > TARGET_VISIBILITY_FLOOR_DB, ...
    'element_spread', element_spread, 'element_gain_dbi', 10 * log10(mean(element_power)), ...
    'array_gain_dbi', 10 * log10(sum(element_power)));
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function index = nearest_index(grid_deg, target_deg)
[~, index] = min(abs(grid_deg(:) - target_deg));
end

function step = grid_step(grid_deg)
if numel(grid_deg) < 2
    step = 1.0;
else
    step = mean(diff(grid_deg));
end
end

function wrapped = wrap_phi(value_deg, phi_deg)
span = numel(phi_deg) * grid_step(phi_deg);
wrapped = mod(value_deg - phi_deg(1), span) + phi_deg(1);
end

function width = full_span_if_no_crossing(width, full_span)
% hpbw returns 0 when the cut never falls 3 dB: the beam fills the cut.
if ~isfinite(width) || width <= 0
    width = full_span;
end
end

function directivity_dbi = directivity_grid(array_factor, theta_deg, phi_deg)
% 4 pi |AF|^2 over its integral on the sphere (sin(theta) weighting), in dBi.
power = abs(array_factor) .^ 2;
theta_rad = deg2rad(theta_deg(:));
if numel(theta_rad) > 1
    d_theta = mean(diff(theta_rad));
else
    d_theta = pi;
end
if numel(phi_deg) > 1
    d_phi = deg2rad(mean(diff(phi_deg(:))));
else
    d_phi = 2 * pi;
end
total = sum(power .* sin(theta_rad), 'all') * d_theta * d_phi;
directivity_dbi = 10 * log10((4 * pi * power) / max(total, 1e-30) + 1e-30);
end

function width = hpbw(cut_dbi, peak_index, opposite_cut)
% Half-power width, in grid steps, around a 0-based peak index, with linear
% interpolation at each crossing; past the end of the cut it continues on
% the opposite cut (a great circle over the pole).
cut_dbi = cut_dbi(:);
n = numel(cut_dbi);
threshold = cut_dbi(peak_index + 1) - 3.0;
left = peak_index;
left_found = false;
for i = peak_index - 1:-1:0
    if cut_dbi(i + 1) < threshold
        denominator = cut_dbi(i + 2) - cut_dbi(i + 1);
        if abs(denominator) <= 1e-30, denominator = 1e-30; end
        left = i + clip01((threshold - cut_dbi(i + 1)) / denominator);
        left_found = true;
        break;
    end
end
if ~left_found && ~isempty(opposite_cut)
    other = opposite_cut(:);
    for i = 1:n - 1
        if other(i + 1) < threshold
            denominator = other(i + 1) - other(i);
            if abs(denominator) <= 1e-30, denominator = -1e-30; end
            left = -((i - 1) + clip01((threshold - other(i)) / denominator));
            break;
        end
    end
end
right = peak_index;
right_found = false;
for i = peak_index + 1:n - 1
    if cut_dbi(i + 1) < threshold
        denominator = cut_dbi(i + 1) - cut_dbi(i);
        if abs(denominator) <= 1e-30, denominator = -1e-30; end
        right = (i - 1) + clip01((threshold - cut_dbi(i)) / denominator);
        right_found = true;
        break;
    end
end
if ~right_found && ~isempty(opposite_cut)
    other = opposite_cut(:);
    for i = n - 2:-1:0
        if other(i + 1) < threshold
            denominator = other(i + 2) - other(i + 1);
            if abs(denominator) <= 1e-30, denominator = 1e-30; end
            right = (n - 1) + ((n - 1) - (i + clip01((threshold - other(i + 1)) / denominator)));
            break;
        end
    end
end
width = right - left;
end

function y = clip01(t)
y = min(max(t, 0.0), 1.0);
end
