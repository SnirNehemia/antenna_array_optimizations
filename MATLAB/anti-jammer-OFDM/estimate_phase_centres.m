function [offsets_wavelengths, coherence] = estimate_phase_centres(element_patterns, theta_deg, phi_deg)
% ══════════════════════════════════════════════════════════════════
% ESTIMATE_PHASE_CENTRES
% Where each element sits, read off the phase slopes of its own pattern.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [offsets_wavelengths, coherence] = ...
%       ESTIMATE_PHASE_CENTRES(element_patterns, theta_deg, phi_deg)
%
%   WHY THIS EXISTS. The CST exports give each element's far field at ONE
%   frequency. To move a steering vector across a 20 MHz band with the
%   linear-phase approximation we need the part of each element's phase that is
%   pure geometry -- k * d_n . u -- because that is the part that scales with
%   frequency. The exports do not state element positions, so they are
%   recovered here from the patterns themselves.
%
%   THE MODEL. Relative to a reference element (element 1),
%
%       E_n(u) * conj(E_1(u))  ~  A_n(u) * exp(j * k0 * d_n . u)
%
%   where u is the unit direction and d_n the element's offset. d_n is the
%   offset that best FLATTENS the residual phase, found by maximising
%
%       C_n(d) = | sum_u  a(u) z_n(u) exp(-j k0 d . u) |  /  sum_u a(u)
%
%   with z_n the unit phasor of E_n conj(E_1) and a(u) a solid-angle weight
%   restricted to directions where both elements actually radiate. This is a
%   beam scan in POSITION space; the peak is the phase centre and its height,
%   0..1, says how well a pure delay explains the phase (1 = perfectly).
%
%   SIGN DOES NOT MATTER. Whatever time convention CST uses, d_n is fitted in
%   that same convention, so exp(j k d_n . u) extrapolated to another k is
%   right either way. d_n may be the mirror of the true position; that is
%   harmless here.
%
%   COMMON OFFSET DOES NOT MATTER. Everything is relative to element 1, and a
%   phase shared by all elements cancels in every quantity downstream.
%
%   ELEMENTS THAT FACE AWAY FROM ELEMENT 1 are fitted against another element
%   they do overlap and chained back (see FIT, CHAINING WHERE NEEDED).
%
%   SEARCH. A coarse grid in (dx, dy) with dz = 0, computed as one matrix
%   product because the phase separates in x and y, then a 3-D fminsearch
%   polish (base MATLAB -- no toolbox).
%
%   Inputs:
%       element_patterns : (n_elements x n_theta x n_phi) complex far field.
%       theta_deg        : (n_theta x 1) elevation grid. Units: degrees.
%       phi_deg          : (n_phi x 1)   azimuth grid.   Units: degrees.
%
%   Outputs:
%       offsets_wavelengths : (n_elements x 3) d_n - d_1 as [x y z].
%                             Units: wavelengths at the export frequency.
%       coherence           : (n_elements x 1) peak C_n, 0..1. Units: none.

% ────────────────────────── CONSTANTS ─────────────────────────────

% Only directions where BOTH elements are within this of their own peak are
% used: phase in a pattern null is noise, and would drag the fit.
AMPLITUDE_FLOOR_DB = -15;

% Grid subsampling for the fit. 2 deg is far finer than the phase changes for
% apertures of ~10 wavelengths (adjacent-point phase step < 2*pi*10*sin(2deg)/.. ).
FIT_STEP_DEG = 2;

% Coarse search box and step. Box covers the largest arrays in data/ (10.8
% wavelengths). Step well under the peak width (~0.5 wavelength for a
% hemisphere of directions).
SEARCH_HALF_WIDTH_WAVELENGTHS = 15;
SEARCH_STEP_WAVELENGTHS       = 0.1;

% Fewest shared strong directions (on the FIT_STEP_DEG grid) for a pair fit.
MIN_SHARED_DIRECTIONS = 100;

% ────────────────────────── DIRECTIONS USED ───────────────────────

theta_step = max(1, round(FIT_STEP_DEG / median(diff(theta_deg))));
phi_step   = max(1, round(FIT_STEP_DEG / median(diff(phi_deg))));
theta_pick = 1:theta_step:numel(theta_deg);
phi_pick   = 1:phi_step:numel(phi_deg);

[phi_grid, theta_grid] = meshgrid(phi_deg(phi_pick), theta_deg(theta_pick));
ux = sind(theta_grid(:)) .* cosd(phi_grid(:));
uy = sind(theta_grid(:)) .* sind(phi_grid(:));
uz = cosd(theta_grid(:));
solid_angle = sind(theta_grid(:));       % sin(theta) d(theta) d(phi), constant steps

n_elements = size(element_patterns, 1);
patterns   = reshape(element_patterns(:, theta_pick, phi_pick), n_elements, []);

strong = abs(patterns) >= max(abs(patterns), [], 2) * 10 ^ (AMPLITUDE_FLOOR_DB / 20);

two_pi = 2 * pi;
search = -SEARCH_HALF_WIDTH_WAVELENGTHS : SEARCH_STEP_WAVELENGTHS : SEARCH_HALF_WIDTH_WAVELENGTHS;
search = search(:);
u = [ux, uy, uz];

offsets_wavelengths = zeros(n_elements, 3);
coherence           = ones(n_elements, 1);
reference_element   = ones(n_elements, 1);

% ────────────────────────── FIT, CHAINING WHERE NEEDED ────────────
%
% Element 1 is the reference whenever it shares enough strong directions with
% the element being fitted. When it does not -- a patch facing DOWN on an
% array whose element 1 faces UP (patchs_with_monopoles) -- the element is
% fitted against the already-fitted element it overlaps most (typically an
% omnidirectional monopole that sees both hemispheres), and that element's
% own offset is added: d_n - d_1 = (d_n - d_m) + (d_m - d_1).

is_fitted = false(n_elements, 1);
is_fitted(1) = true;
while ~all(is_fitted)
    progress = false;
    for n = find(~is_fitted).'
        shared = sum(strong(is_fitted, :) & strong(n, :), 2);
        fitted_list = find(is_fitted);
        if shared(1) >= MIN_SHARED_DIRECTIONS
            m = 1;
        else
            [most, best] = max(shared);
            if most < MIN_SHARED_DIRECTIONS
                continue
            end
            m = fitted_list(best);
        end
        is_used = strong(m, :) & strong(n, :);
        [d_relative, coherence(n)] = fit_offset(patterns(n, is_used), patterns(m, is_used), ...
                                                solid_angle(is_used), u(is_used, :), search, two_pi);
        offsets_wavelengths(n, :) = offsets_wavelengths(m, :) + d_relative;
        reference_element(n) = m;
        is_fitted(n) = true;
        progress = true;
    end
    if ~progress
        error('estimate_phase_centres:TooFewDirections', ...
            ['Elements %s share fewer than %d strong directions with every fitted ' ...
             'element, so no phase centre can be fitted for them.'], ...
            mat2str(find(~is_fitted).'), MIN_SHARED_DIRECTIONS);
    end
end
end


% ────────────────────────── HELPERS ───────────────────────────────

function [d_best, peak] = fit_offset(element, reference, solid_angle, u, search, two_pi)
% Offset d (wavelengths) maximising | sum a z exp(-j 2 pi d . u) | / sum a, with
% z the unit phasor of element * conj(reference) over the shared directions.
product = element .* conj(reference);
weighted_phasor = solid_angle(:).' .* product ./ abs(product);
total_weight    = sum(solid_angle);

% exp(-j k (dx ux + dy uy)) = exp(-j k dx ux) .* exp(-j k dy uy), so the
% whole (dx, dy) grid is one matrix product.
x_phase = exp(-1i * two_pi * search * u(:, 1).');      % (n_search x n_used)
y_phase = exp(-1i * two_pi * search * u(:, 2).');
scan    = abs((x_phase .* weighted_phasor) * y_phase.') / total_weight;

[~, best] = max(scan(:));
[ix, iy]  = ind2sub(size(scan), best);

% ── polish in 3-D ──
cost    = @(d) -abs(sum(weighted_phasor .* exp(-1i * two_pi * (u * d(:)).'))) / total_weight;
options = optimset('TolX', 1e-4, 'TolFun', 1e-6, 'Display', 'off');   % base MATLAB
[d_best, negative_peak] = fminsearch(cost, [search(ix), search(iy), 0], options);
d_best = d_best(:).';
peak   = -negative_peak;
end
