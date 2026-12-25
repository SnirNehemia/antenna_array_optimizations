function samples = chirp_samples(scenario, truth, ofdm, first_sample, n_samples)
% ══════════════════════════════════════════════════════════════════
% CHIRP_SAMPLES
% A chirp jammer at the elements, for one stretch of the link's clock.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   samples = CHIRP_SAMPLES(scenario, truth, ofdm, first_sample, n_samples)
%
%   The swept tone (chirp_waveform) times the jammer's gate, through the
%   array's response at every frequency of the channel, applied over a
%   longer window so that the stretch has no edge effects. Draws nothing:
%   the same stretch always gives the same samples, so the scorer and the
%   oracle can ask for the very jammer the elements received.
%
%   SEES THE TRUTH: for the simulator, the scorer and the oracle only.
%
%   Inputs:
%       scenario     : the link's truth (link_timeline), of jammer_type
%                      'chirp' (fields chirp and gate).
%       truth        : the hardware (hardware_build).
%       ofdm         : struct from ofdm_numerology.
%       first_sample : absolute sample of the stretch's first sample.
%       n_samples    : its length. Units: samples.
%
%   Outputs:
%       samples : (n_el x n_samples) complex. Units: sqrt(noise power).

GUARD_SAMPLES = 512;                          % as link_segment

n_long = n_samples + 2 * GUARD_SAMPLES;
bin_hz = ((0:n_long - 1) - n_long * ((0:n_long - 1) >= n_long / 2)) * ofdm.sample_rate_hz / n_long;
index = first_sample - GUARD_SAMPLES + (0:n_long - 1);
waveform = sqrt(scenario.jammer_power) * chirp_waveform(index, scenario.chirp, ofdm.sample_rate_hz) ...
           .* jammer_gate(index, scenario.gate);
response = band_steering(truth, scenario.jammer_theta_deg, scenario.jammer_phi_deg, bin_hz);
received = ifft(response .* fft(waveform), [], 2);
samples = received(:, GUARD_SAMPLES + (1:n_samples));
end
