function jammer_estimate = estimate_jammer_angle(covariance, array)
% ══════════════════════════════════════════════════════════════════
% ESTIMATE_JAMMER_ANGLE
% Is a jammer transmitting, and where is it?
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam (clear rewrite)
% ══════════════════════════════════════════════════════════════════
%
%   jammer_estimate = ESTIMATE_JAMMER_ANGLE(covariance, array)
%
%   Two different questions, answered by two different properties of the
%   covariance, and it is worth keeping them straight:
%
%       THE EIGENVALUES SAY WHETHER.  A covariance built from a few strong
%       sources plus noise has a handful of large eigenvalues -- one per source
%       -- sitting above a flat floor of small ones that are noise and nothing
%       else. Counting how many rise above that floor counts the sources: two
%       means signal plus jammer, one means the signal alone. Nothing is
%       hardcoded, so the answer can change during the run, which is what
%       presence detection requires.
%
%       A SPATIAL SPECTRUM SAYS WHERE.  Sweep a unit-length steering vector
%       across the sky and score every direction; the largest score outside the
%       guard sector is the jammer. Two such spectra are computed, and which one
%       is trusted is the subject of the next block.
%
%   TWO SPECTRA ARE COMPUTED. MUSIC PLACES THE NULL; THE POWER SCAN IS REPORTED.
%
%           P_music(theta, phi) = 1 / || V_noise' * e_unit(theta, phi) ||^2
%
%   MUSIC uses the SUBSPACE structure rather than raw power: the signal and the
%   jammer occupy distinct eigenvectors, so it separates them even when one is
%   far weaker than the other. That is exactly what a power scan cannot do, and
%   it is why MUSIC aims the null here.
%
%   WHY NOT THE POWER SCAN. It reports the total power arriving from each
%   direction and cannot tell a weak jammer from the SIDELOBE response to a
%   strong signal. Measured on spacing0.6 with the signal 10 dB above the
%   jammer, its largest peak outside the guard sector sat at azimuth 302 deg --
%   6.87 dB ABOVE the true jammer direction at azimuth 0, and a sidelobe of the
%   wanted signal. The null went there instead. Mean SINR (track score):
%
%       array                   cell             power scan       MUSIC  achiev.
%       spacing0.6              Sstrong/Jweak    20.1 (  5)   32.1 (100)  32.2 dB
%       spacing0.6              Sstrong/Jstrong  21.0 ( 53)   32.1 (100)  32.2 dB
%       spacing0.6_disturbed3   Sstrong/Jweak    26.8 (  0)   37.3 (100)  37.9 dB
%       patchs_with_monopoles   Sstrong/Jweak    14.8 (  0)   36.0 (100)  37.4 dB
%
%   MUSIC was better or equal in all 12 cells tested and reached a track score
%   of 100 in every one.
%
%   [CONDITIONAL ON DRIFT STAYING SHELVED.] Each estimator owns a regime, for a
%   physical reason:
%
%       MUSIC wins when the SIGNAL DOMINATES -- a power scan cannot separate a
%       weak source from a strong source's sidelobes; a subspace method can.
%
%       the POWER SCAN wins when the JAMMER MOVES -- a jammer smeared across the
%       covariance memory is no longer a point source (the source count reads 3
%       on 91 of 120 steps of a drifting run), so MUSIC makes its noise subspace
%       orthogonal to the whole TRACK, its spectrum goes near-singular along a
%       broad arc, and the peak inside that arc is numerically arbitrary. It
%       sticks, then jumps: max error 13.5 deg against the power scan's 6.0.
%
%   Drift is shelved (docs/antijam_clear/shelved_drift.md), which removes the
%   power scan's only advantage. IF DRIFT COMES BACK, REVISIT THIS. Both spectra
%   are computed either way, so switching back is one line.
%
%   THREE THINGS BOTH SPECTRA MUST GET RIGHT.
%
%   1. UNIT-NORM STEERING VECTORS. Both spectra are only source estimates when
%      e has unit norm. With raw CST vectors the scan multiplies in the array's
%      own gain variation and reports the direction the array hears best rather
%      than the direction the jammer is in. Measured here that error was 77
%      degrees: the jammer was at 55, the scan said 132.
%
%      That is not a tolerable error, it is a fatal one -- nulling at 132 when
%      the jammer is at 55 gives -8.3 dB, WORSE than not adapting at all
%      (-3.6 dB) and 20.4 dB below the correct null. The reason it is called out
%      is that it is SILENT: the spectrum is well formed, the peak is sharp, the
%      answer is confident, and nothing errors. Without ground truth to check
%      against you would ship it. Normalise, and check estimators against truth.
%
%   2. EXCLUDE THE GUARD SECTOR. The wanted signal is one of the strong sources
%      -- it is inside the snapshots -- so both scans find it too, and it is
%      often the stronger peak. Masking the guard sector around the target is
%      exactly what makes "the largest remaining peak" mean "the jammer".
%      Without the mask, Approach 1 confidently and precisely nulls your own
%      signal.
%
%   3. MASK THE SIGNAL'S MIRROR TOO, on a mirror-ambiguous array
%      (profile.is_mirror_ambiguous: e(theta) = e(180 - theta), e.g.
%      ManyDipoles). There the signal is ALSO a peak at its mirror, outside the
%      guard sector, exactly as tall as at the signal itself. Measured on
%      ManyDipoles with OFDM packets (signal 30 deg, CW jammer 75 deg, 20 dB
%      stronger at the ports): MUSIC 49.4 dB at 30 and 150, 45.0 at the jammer,
%      so the peak was 150 -- and classify_jammer_motion's fold mapped it to 30,
%      onto the signal: detect & null at -3 dB MER against an oracle of 16. The
%      jammer's peak loses there because a tone off the centre frequency sits
%      slightly off the f0 manifold MUSIC scans, while the band-centred signal
%      does not.
%
%      The mask is the set of directions whose unit steering vector matches the
%      signal's above 0.99 -- in practice the mirror point alone -- NOT a guard
%      sector around the mirror. A guard-wide mirror mask was tried first and
%      measured harmful: MUSIC resolves a jammer 5-10 deg from the mirror (signal
%      40, jammer 130 or 145: detect & null at the oracle), and hiding those cost
%      up to 26 dB in antijam_clear's own narrowband loop. Fix of 2026-11-26
%      [C2]; arrays that are not mirror-ambiguous are untouched.
%
%   WHERE THE EIGENVALUE THRESHOLD COMES FROM. With finitely many snapshots the
%   noise eigenvalues do not all sit at the noise power; they spread. For an
%   n-element array and K snapshots the largest reaches about
%
%       (1 + sqrt(n_elements / K))^2   times the true noise power
%
%   (the Marchenko-Pastur upper edge). The threshold is placed there, so it is
%   DERIVED from the array size and the snapshot count rather than tuned, and
%   it is conservative because the covariance also averages over time: it can
%   miss a marginal source, never invent one.
%
%   PRESENCE IS LATE, AND BY MORE THAN IT LOOKS. The threshold sits just above
%   the noise floor, but a strong jammer's eigenvalue starts far above it -- 27.5
%   dB on spacing0.6 at JNR 20 dB -- and the covariance decays it by only
%   -10*log10(lambda) = 0.46 dB per step. It therefore needs about 60 steps to
%   fall below the threshold, so a jammer toggling every 10 steps never appears
%   to switch off at all. The lateness is set by JAMMER STRENGTH, not by the
%   toggle period. This is the accepted cost of leaving out the fast presence
%   covariance -- see README.md, "Deliberate omissions".
%
%   Inputs:
%       covariance : (n_elements x n_elements) Hermitian, from
%                    sample_covariance. Units: power.
%       array      : struct from make_array. Supplies the element patterns, the
%                    angle grids, K = snapshots_per_step (which sets the
%                    eigenvalue threshold) and the profile, which supplies the
%                    target direction and guard_deg.
%
%   Outputs:
%       jammer_estimate : struct with fields
%           is_feasible      : logical, false when the array is too small to
%                              tell how many sources it is hearing.
%           is_present       : logical, a second source was found.
%           theta_deg          : jammer elevation from MUSIC -- the
%                                estimate that places the null. NaN if absent.
%           phi_deg            : jammer azimuth from MUSIC. Units: degrees.
%           beamscan_theta_deg : the same from the power scan, comparison only.
%           beamscan_phi_deg   : ditto. Units: degrees.
%           n_sources        : eigenvalues above the noise floor.
%           peak_ratio_db      : MUSIC peak over the median of the searched
%                              region -- a sharpness figure. Units: dB.
%           reason           : explanation when infeasible or absent.

% ────────────────────────── CONSTANTS ─────────────────────────────

% Guards a division and a logarithm; far below any physical value here.
TINY = 1e-30;

% A source must exceed the noise floor by at least the Marchenko-Pastur edge
% (computed below) times this margin. 1.0 means exactly at the predicted edge --
% no fudge factor. It is named so it is visible that there is not one.
EIGENVALUE_MARGIN = 1.0;

% Signal plus jammer. Fewer than this means the jammer is not transmitting.
SOURCES_WHEN_JAMMED = 2;

% A direction whose unit steering vector matches the signal's above this is the
% signal to the array (note 3). The same value array_profile uses to call an
% array mirror-ambiguous.
MIRROR_COHERENCE_THRESHOLD = 0.99;

element_patterns = array.element_patterns;
theta_deg        = array.theta_deg(:);
phi_deg          = array.phi_deg(:);
profile          = array.profile;
n_snapshots      = array.snapshots_per_step;
n_elements       = size(covariance, 1);

jammer_estimate = struct( ...
    'is_feasible',     false, ...
    'is_present',      false, ...
    'theta_deg',          NaN, ...
    'phi_deg',            NaN, ...
    'beamscan_theta_deg', NaN, ...
    'beamscan_phi_deg',   NaN, ...
    'n_sources',          NaN, ...
    'peak_ratio_db',      NaN, ...
    'reason',             '');

% ────────────────────────── FEASIBILITY ───────────────────────────

% At least one eigenvector must be left over after the sources, or there is no
% noise floor to compare anything against and presence cannot be decided. With
% a signal and a jammer that means three elements. A two-element array can form
% a null but cannot reliably find the jammer, so it correctly declines -- and
% saying so is the right output, not an exception or a fabricated angle.
if n_elements < SOURCES_WHEN_JAMMED + 1
    jammer_estimate.reason = sprintf( ...
        ['This array has %d element(s). Telling a jammer from the noise needs ' ...
         'more elements than sources, i.e. at least %d for a signal and a ' ...
         'jammer. Direction finding is not possible here.'], ...
        n_elements, SOURCES_WHEN_JAMMED + 1);
    return
end
jammer_estimate.is_feasible = true;

% ────────────────────────── HOW MANY SOURCES? ─────────────────────

[eigenvectors, eigenvalues] = eig(covariance, 'vector');
eigenvalues = real(eigenvalues);

[eigenvalues, order] = sort(eigenvalues, 'descend');
eigenvectors         = eigenvectors(:, order);

% The same noise floor the diagonal loading is scaled to -- one definition,
% two callers, no way for them to disagree.
noise_floor      = noise_floor_power(covariance);
sampling_edge    = (1 + sqrt(n_elements / n_snapshots)) ^ 2;
source_threshold = noise_floor * sampling_edge * EIGENVALUE_MARGIN;

n_sources = sum(eigenvalues > source_threshold);

% At least one eigenvector must remain for the noise subspace.
n_sources = max(1, min(n_sources, n_elements - 1));
jammer_estimate.n_sources = n_sources;

if n_sources < SOURCES_WHEN_JAMMED
    jammer_estimate.reason = sprintf( ...
        ['Only %d source above the noise floor: the wanted signal alone. ' ...
         'The jammer is not transmitting (or is too weak to resolve).'], n_sources);
    return
end
jammer_estimate.is_present = true;

% ────────────────────────── THE SEARCH GRID ───────────────────────

n_theta  = numel(theta_deg);
n_phi    = numel(phi_deg);
manifold = reshape(element_patterns, n_elements, n_theta * n_phi);

% Unit norm per direction -- see note 1 in the header. Shared by both scans.
manifold_unit = manifold ./ max(vecnorm(manifold, 2, 1), TINY);

% Only directions far enough from the target to be a jammer at all.
separation_deg = angular_separation_grid(theta_deg, phi_deg, ...
                                         profile.signal_theta_deg, profile.signal_phi_deg);
is_searchable  = separation_deg > profile.guard_deg;

% On a mirror-ambiguous array the signal's mirror (180 - theta, phi) IS the
% signal -- same steering vector -- so it must be masked too: by steering-vector
% coherence, not by the guard angle. See note 3.
if profile.is_mirror_ambiguous
    signal_unit = steering_vector(element_patterns, theta_deg, phi_deg, ...
                                  profile.signal_theta_deg, profile.signal_phi_deg);
    signal_unit = signal_unit / max(norm(signal_unit), TINY);
    coherence   = reshape(abs(signal_unit' * manifold_unit), n_theta, n_phi);
    is_searchable = is_searchable & coherence <= MIRROR_COHERENCE_THRESHOLD;
end

if ~any(is_searchable(:))
    jammer_estimate.is_present = false;
    jammer_estimate.reason = sprintf( ...
        ['The guard sector of %.1f deg covers the entire sphere for this ' ...
         '(array, target) pair, so there is nowhere a jammer could be nulled. ' ...
         'The beam is too broad for this method to apply here.'], profile.guard_deg);
    return
end

% ────────────────────────── SCAN 1: MUSIC (USED) ──────────────────

% How much of each direction falls inside the noise subspace. Small means the
% direction is nearly orthogonal to the noise, i.e. it is a source. Because this
% uses the SUBSPACE and not raw power, it separates a weak jammer from a strong
% signal's sidelobes -- which is the whole reason it, and not the power scan,
% places the null.
noise_subspace   = eigenvectors(:, n_sources + 1 : end);
noise_projection = noise_subspace' * manifold_unit;
noise_fraction   = sum(abs(noise_projection) .^ 2, 1);

music_spectrum = reshape(1 ./ max(noise_fraction, TINY), n_theta, n_phi);

[jammer_estimate.theta_deg, jammer_estimate.phi_deg, music_peak] = ...
    masked_peak(music_spectrum, is_searchable, theta_deg, phi_deg);

% Sharpness against the typical level of the searched region. A genuine source
% stands well above it; a flat spectrum means nothing in particular was found.
background = median(music_spectrum(is_searchable));
jammer_estimate.peak_ratio_db = 10 * log10(max(music_peak, TINY) / max(background, TINY));

% ────────────────────────── SCAN 2: BEAMSCAN (REPORTED) ───────────

% Power received if the array pointed each way: e_unit' * R * e_unit. Kept so
% that the comparison in the header is an output of every run rather than a
% claim, and so that switching back costs one line if drift is ever unshelved.
beamscan_spectrum = real(sum(conj(manifold_unit) .* (covariance * manifold_unit), 1));
beamscan_spectrum = reshape(beamscan_spectrum, n_theta, n_phi);

[jammer_estimate.beamscan_theta_deg, jammer_estimate.beamscan_phi_deg] = ...
    masked_peak(beamscan_spectrum, is_searchable, theta_deg, phi_deg);

jammer_estimate.reason = sprintf( ...
    'MUSIC peak at (%.1f, %.1f) deg, %.1f dB above background; %d sources.', ...
    jammer_estimate.theta_deg, jammer_estimate.phi_deg, ...
    jammer_estimate.peak_ratio_db, n_sources);
end


% ────────────────────────── HELPERS ───────────────────────────────

function [peak_theta_deg, peak_phi_deg, peak_value] = masked_peak(spectrum, is_searchable, ...
                                                                  theta_deg, phi_deg)
% Largest value of a spectrum within the searchable region, and where it is.
spectrum(~is_searchable) = -Inf;

[peak_value, flat_index] = max(spectrum(:));
[theta_index, phi_index] = ind2sub(size(spectrum), flat_index);

peak_theta_deg = theta_deg(theta_index);
peak_phi_deg   = phi_deg(phi_index);
end


function separation_deg = angular_separation_grid(theta_deg, phi_deg, ...
                                                  reference_theta_deg, reference_phi_deg)
% Great-circle angle from a reference direction to every point of the grid.
%
% Using the true angle on the sphere, rather than a difference in theta alone,
% matters near the poles, where a large change in phi is a small change in
% direction.
%
%   cos(separation) = cos(t) cos(t0) + sin(t) sin(t0) cos(phi - phi0)

theta_rad           = deg2rad(theta_deg(:));         % (n_theta x 1)
phi_rad             = deg2rad(phi_deg(:)).';         % (1 x n_phi)
reference_theta_rad = deg2rad(reference_theta_deg);
reference_phi_rad   = deg2rad(reference_phi_deg);

% [MATLAB] implicit expansion gives the (n_theta x n_phi) grid directly.
cos_separation = cos(theta_rad) * cos(reference_theta_rad) ...
                 + sin(theta_rad) * sin(reference_theta_rad) ...
                   .* cos(phi_rad - reference_phi_rad);

separation_deg = rad2deg(acos(min(max(cos_separation, -1.0), 1.0)));
end
