function cfg = chirp_config(path, spectrum, snr_port_db, jnr_port_db, design)
% ══════════════════════════════════════════════════════════════════
% CHIRP_CONFIG
% [CHIRP] The shipped example configuration with this test's powers and run
% length, and either a shipped jammer or none (the chirp is added outside).
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          chirp study (chirp_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   cfg = CHIRP_CONFIG(path, spectrum, snr_port_db, jnr_port_db, design)
%
%   Inputs:
%       path     : an example's YAML configuration.
%       spectrum : 'cw' | 'barrage' (the shipped jammers, continuous) | 'chirp'
%                  (the shipped jammer is never switched on).
%       snr_port_db, jnr_port_db : Units: dB.
%       design   : struct from chirp_design.
%
%   Outputs:
%       cfg : struct from validate_config.

overrides = {'power.snr_port_db', snr_port_db, 'power.jnr_port_db', jnr_port_db, ...
    'jammer.band_mhz', [], 'jammer.period_us', [], 'jammer.duty', [], 'jammer.phase_us', [], ...
    'jammer.off_us', [], 'run.settle_packets', design.settle_packets, ...
    'run.scored_packets_min', design.scored_packets};
switch spectrum
    case 'cw'
        overrides = [overrides, {'jammer.spectrum', 'cw', 'jammer.cw_offset_mhz', 3.28125, 'jammer.on_us', 0}];
    case 'barrage'
        overrides = [overrides, {'jammer.spectrum', 'barrage', 'jammer.cw_offset_mhz', [], 'jammer.on_us', 0}];
    case 'chirp'
        overrides = [overrides, {'jammer.spectrum', 'cw', 'jammer.cw_offset_mhz', 3.28125, ...
                                 'jammer.on_us', design.never_on_us}];
    otherwise
        error('chirp_config:Spectrum', 'Unknown spectrum ''%s''.', spectrum);
end
cfg = case_config(path, overrides);
end
