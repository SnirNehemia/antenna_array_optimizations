function design = chirp_design()
% ══════════════════════════════════════════════════════════════════
% CHIRP_DESIGN
% [CHIRP] The chirp-jammer test: which jammers, powers, directions and
% hardware are run, and where the jammer numbers come from.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          chirp study (chirp_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   design = CHIRP_DESIGN()
%
%   A chirp jammer is one tone whose frequency sweeps low -> high and starts
%   again. Three numbers describe it: the swept width, the time one sweep
%   takes (the period), and the shape (sawtooth or triangle).
%
%   MEASURED (family 'measured'): inside the ranges Mitch et al., "Signal
%   Characteristics of Civil GPS Jammers" (2011), Table 1, measured on 18 real
%   jammers. All 18 are swept tones, most of them chirps; period 1-27 us, about
%   9 us on average; width mostly under 20 MHz, a few about 57 MHz or
%   more. GPS-band units: no measured table for 2.4 GHz units was found.
%   ASSUMED (family 'assumed'): a 100 MHz sweep, enough to cover the whole
%   2.4 GHz Wi-Fi band, at the measured average period.
%   STRESS (family 'stress'): slower than anything measured, or locked to our
%   packet rhythm. Chosen to find where the methods break, not as typical.
%
%   The jammer is seen only while its tone is inside the 20 MHz channel, so
%   a sweep wider than the channel arrives as short pulses.
%
%   Outputs:
%       design : struct with fields settings (struct array: name, family,
%                band_hz [low, high] from the carrier, period_samples, shape),
%                snr_port_db, jnr_port_db, n_pairs, settle_packets,
%                scored_packets, clock_seed_offset, never_on_us.

design = struct();
design.snr_port_db = [5, 20];
design.jnr_port_db = [10, 20, 40];          % the tone's power while inside the channel
design.n_pairs = 8;                         % the first 8 stored pairs of each array
design.settle_packets = 30;
design.scored_packets = 60;
design.clock_seed_offset = 224737;          % the sweep's random start time and phase
design.never_on_us = 1e9;                   % keeps the shipped simulator's own jammer off

MHZ = 1e6;
US = 20;                                    % samples per microsecond at 20 MS/s
s = struct('name', {}, 'family', {}, 'band_hz', {}, 'period_samples', {}, 'shape', {});
s(end + 1) = setting('typical: 20 MHz in 9 us', 'measured', [-10, 10] * MHZ, 9 * US, 'sawtooth');
s(end + 1) = setting('narrow: 10 MHz in 9 us', 'measured', [-5, 5] * MHZ, 9 * US, 'sawtooth');
s(end + 1) = setting('fastest: 20 MHz in 1 us, triangle', 'measured', [-10, 10] * MHZ, 1 * US, 'triangle');
s(end + 1) = setting('slowest: 20 MHz in 27 us', 'measured', [-10, 10] * MHZ, 27 * US, 'sawtooth');
s(end + 1) = setting('wide: 60 MHz in 27 us', 'measured', [-30, 30] * MHZ, 27 * US, 'sawtooth');
s(end + 1) = setting('whole band: 100 MHz in 9 us', 'assumed', [-50, 50] * MHZ, 9 * US, 'sawtooth');
s(end + 1) = setting('20 MHz in 104 us (packet-locked)', 'stress', [-10, 10] * MHZ, 104 * US, 'sawtooth');
s(end + 1) = setting('20 MHz in 1 ms', 'stress', [-10, 10] * MHZ, 1000 * US, 'sawtooth');
s(end + 1) = setting('100 MHz in 100 us', 'stress', [-50, 50] * MHZ, 100 * US, 'sawtooth');
s(end + 1) = setting('100 MHz in 104 us (packet-locked)', 'stress', [-50, 50] * MHZ, 104 * US, 'sawtooth');
s(end + 1) = setting('100 MHz in 1 ms', 'stress', [-50, 50] * MHZ, 1000 * US, 'sawtooth');
design.settings = s;
end

function s = setting(name, family, band_hz, period_samples, shape)
s = struct('name', name, 'family', family, 'band_hz', band_hz, 'period_samples', period_samples, ...
           'shape', shape);
end
