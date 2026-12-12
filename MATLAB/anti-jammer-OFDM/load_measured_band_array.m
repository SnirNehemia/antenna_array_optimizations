function [measured, base, guard_deg] = load_measured_band_array(array_row, ofdm, carrier_hz, phi_deg)
% ══════════════════════════════════════════════════════════════════
% LOAD_MEASURED_BAND_ARRAY
% One swept array on its measured band, as every [C1]-[C3] shard builds it.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [measured, base, guard_deg] = LOAD_MEASURED_BAND_ARRAY(array_row, ofdm, ...
%                                                          carrier_hz, phi_deg)
%
%   The same four calls as weak_signal_shard / pattern_noise_shard: make_array,
%   the guard half-sector per signal angle, the cached phase centres
%   (add_wideband_geometry) and the CST sweep (add_sweep_patterns).
%
%   Inputs:
%       array_row  : (1 x 3) cell {array folder, sweep folder, component},
%                    a row of sweep_statistics_design's arrays.
%       ofdm       : struct from wifi_numerology.
%       carrier_hz : carrier frequency. Units: Hz.
%       phi_deg    : the azimuth cut. Units: degrees.
%
%   Outputs:
%       measured  : the array on its measured band (algorithms and truth).
%       base      : make_array's struct (for port gains and profiles).
%       guard_deg : (1 x 61) guard half-sector for signal theta 0..60 deg,
%                   Inf where the signal direction is not illuminated.

this_folder = fileparts(mfilename('fullpath'));
data_dir = fullfile(this_folder, '..', '..', 'data');

base = make_array(fullfile(data_dir, array_row{1}), array_row{3}, 0, phi_deg);
guard_deg = zeros(1, 61);
for signal_deg = 0:60
    profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, phi_deg);
    guard_deg(signal_deg + 1) = profile.guard_deg;
    if ~profile.is_target_illuminated
        guard_deg(signal_deg + 1) = Inf;
    end
end
cache = load(fullfile(this_folder, 'results', sprintf('phase_centres_%s.mat', base.name)), ...
             'offsets_wavelengths');
linear = add_wideband_geometry(base, cache.offsets_wavelengths, carrier_hz, ofdm);
[cube, frequencies_hz, theta_deg, phi_grid_deg] = ...
    load_ffs_sweep(fullfile(data_dir, array_row{2}), array_row{3});
measured = add_sweep_patterns(linear, cube, frequencies_hz, theta_deg, phi_grid_deg);
end
