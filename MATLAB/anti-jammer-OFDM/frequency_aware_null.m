function [weights, diagnostic] = frequency_aware_null(array, jammer_state, covariance, samples, ofdm)
% ══════════════════════════════════════════════════════════════════
% FREQUENCY_AWARE_NULL
% Improvement 1: detect & null, with the null placed at the jammer's own
% frequency instead of the carrier.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [weights, diagnostic] = FREQUENCY_AWARE_NULL(array, jammer_state, ...
%                                                covariance, samples, ofdm)
%
%   detect_and_null builds its null from e_j(theta_hat, f0). A CW tone at
%   f_t ~= f0 reaches the array as e_j(theta_j, f_t) -- a slightly different
%   vector (beam squint) -- and a large array's narrow null misses it. Here:
%
%     1. Point a conventional beam at the DETECTED direction (at f0) and take a
%        zero-padded FFT of its output. The jammer dominates that beam, and a
%        tone is one line in the spectrum: its peak is f_hat.
%     2. Re-aim: the detector scanned e(theta, f0), which near endfire lands
%        one grid step off a tone at f_t. Redo the scan locally at f_hat
%        (refine_jammer_direction).
%     3. Null e_j(theta_refined, f_hat) (wideband_steering, linear-phase model).
%
%   Everything comes from the received samples, their covariance, the
%   detector's angle and the receiver's own sample rate; the scenario is never
%   seen. With no jammer detected it returns the quiescent beam, as
%   detect_and_null does.
%
%   The peak is taken as-is: no test of whether the jammer is a tone. Against
%   a wideband jammer the "peak" is a random frequency in its band and the null
%   lands there -- measured, not guarded against (band_null is the answer to
%   that case).
%
%   Inputs:
%       array        : make_array + add_wideband_geometry.
%       jammer_state : from detect_jammer (is_present, theta_deg, phi_deg).
%       covariance   : (n_el x n_el) sample covariance, as fed to detect_jammer.
%       samples      : (n_el x n_samples) one packet as received.
%       ofdm         : from wifi_numerology (sample_rate_hz).
%
%   Outputs:
%       weights    : (n_el x 1) complex, unit gain on the signal at f0.
%       diagnostic : [tone_hz, theta_deg] -- the estimated tone offset from the
%                    carrier (Hz) and the refined null direction (deg); NaN
%                    if no jammer.

% ────────────────────────── CONSTANTS ─────────────────────────────

% FFT length as a multiple of the packet: 1760 samples -> 32768 points,
% 0.6 kHz spacing; the squint at 3 MHz changes by 0.02% per kHz of error.
ZERO_PAD_FACTOR = 16;

signal_steering = wideband_steering(array, array.profile.signal_theta_deg, ...
                                    array.profile.signal_phi_deg, 0);

if ~jammer_state.is_present || ~isfinite(jammer_state.theta_deg)
    weights = quiescent_weights(signal_steering);
    diagnostic = [NaN, NaN];
    return
end

% ── 1. the tone's frequency, from the beam toward the detected jammer ──
look = wideband_steering(array, jammer_state.theta_deg, jammer_state.phi_deg, 0);
beam_output = (look' * samples) / (look' * look);

n_samples = size(samples, 2);
n_fft = 2 ^ nextpow2(ZERO_PAD_FACTOR * n_samples);
spectrum = abs(fft(beam_output, n_fft)) .^ 2;
[~, peak] = max(spectrum);
bin_hz = ofdm.sample_rate_hz / n_fft;

% Parabolic interpolation on the log spectrum around the peak (circular).
left  = spectrum(mod(peak - 2, n_fft) + 1);
right = spectrum(mod(peak,     n_fft) + 1);
curvature = log(left) - 2 * log(spectrum(peak)) + log(right);
if curvature < 0
    offset = 0.5 * (log(left) - log(right)) / curvature;
else
    offset = 0;
end
tone_hz = (peak - 1 + offset) * bin_hz;
if tone_hz >= ofdm.sample_rate_hz / 2                  % FFT bins above Nyquist are negative
    tone_hz = tone_hz - ofdm.sample_rate_hz;
end

% ── 2. re-aim at that frequency ──
[theta_deg, phi_deg] = refine_jammer_direction(array, jammer_state, covariance, tone_hz);

% ── 3. null the jammer as it looks AT that frequency ──
jammer_steering = wideband_steering(array, theta_deg, phi_deg, tone_hz);
weights = null_constraint_weights(signal_steering, jammer_steering);
diagnostic = [tone_hz, theta_deg];
end
