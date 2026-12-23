function [profile, warnings] = check_geometry(model, pair, sample_rate_hz)
% ══════════════════════════════════════════════════════════════════
% CHECK_GEOMETRY
% The checks that need the array: can it receive the signal direction, is
% the jammer inside the signal's main beam, does the band model cover the
% channel.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [profile, warnings] = CHECK_GEOMETRY(model, pair, sample_rate_hz)
%
%   ERRORS (the run cannot mean anything):
%     - the signal direction is more than 40 dB below the array's best
%       direction (array_profile): it is a pattern null, not a beam;
%     - a measured band whose sweep does not cover the receiver's band,
%       [-fs/2, fs/2): the band model never extrapolates.
%   WARNING (interface #22, the bench runs):
%     - the jammer closer to the signal than the guard sector, half the wider
%       3 dB beamwidth: it is inside the main beam, and no method can null it
%       without losing the signal.
%
%   Inputs:
%       model          : struct from array_load.
%       pair           : (1 x 4) [theta_s, phi_s, theta_j, phi_j]. Units: degrees.
%       sample_rate_hz : the receiver's sample rate (the link's; 20 MS/s for Wi-Fi 20). Units: Hz.
%
%   Outputs:
%       profile  : struct from array_profile at the signal direction, plus
%                  separation_deg (the angle between the directions) and
%                  is_jammer_in_beam.
%       warnings : {cell} of text.

RANGE_TOLERANCE_HZ = 1;

warnings = {};
profile = array_profile(model, pair(1), pair(2));
if ~profile.is_illuminated
    error('check_geometry:NotIlluminated', ['The array is %.1f dB below its best direction at the ' ...
          'signal direction (theta %g, phi %g deg): a pattern null, not a beam. It cannot receive ' ...
          'its own signal there, so no result would mean anything. Choose another direction.'], ...
          -profile.visibility_db, pair(1), pair(2));
end
profile.separation_deg = angle_between(pair(1), pair(2), pair(3), pair(4));
profile.is_jammer_in_beam = profile.separation_deg <= profile.guard_deg;
if profile.is_jammer_in_beam
    warnings{end + 1} = sprintf(['Jammer inside the main beam: %.1f deg from the signal, inside the ' ...
        'guard sector of %.1f deg (half the wider 3 dB beamwidth: %.1f deg in theta, %.1f deg ' ...
        'across). No method can null it without losing the signal.'], profile.separation_deg, ...
        profile.guard_deg, profile.hpbw_theta_deg, profile.hpbw_phi_deg);
end
if strcmp(model.band, 'measured')
    nodes = model.sweep_offsets_hz;
    if nodes(1) > -sample_rate_hz / 2 + RANGE_TOLERANCE_HZ || nodes(end) < sample_rate_hz / 2 - RANGE_TOLERANCE_HZ
        if strcmp(model.band_source, 'array folder')
            remedy = 'or keep only the carrier''s files in the array folder for the linear-phase band model.';
        else
            remedy = 'or set sweep_folder: null for the linear-phase band model.';
        end
        error('check_geometry:SweepBand', ['%s: the CST sweep covers %.4g..%.4g MHz from the carrier, ' ...
              'the receiver %.4g..%.4g MHz. Export a sweep that covers the channel, %s'], model.name, ...
              nodes(1) / 1e6, nodes(end) / 1e6, -sample_rate_hz / 2e6, sample_rate_hz / 2e6, remedy);
    end
end
end
