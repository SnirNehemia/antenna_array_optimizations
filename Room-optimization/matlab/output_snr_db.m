function snr_db = output_snr_db(weights, channel, noise_power)
% ══════════════════════════════════════════════════════════════════
% OUTPUT_SNR_DB
% The SNR after the beamformer, scored against the TRUE channel.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   snr_db = OUTPUT_SNR_DB(weights, channel, noise_power)
%
%   With output y = w' x, unit signal power and independent noise of power
%   sigma^2 on every element,
%
%       SNR = |w' h|^2 / (sigma^2 |w|^2).
%
%   Scoring uses the truth, so a receiver's estimation error shows up as
%   lost SNR. The scale of w cancels.
%
%   Inputs:
%       weights     : (n_elements x 1) complex.
%       channel     : (n_elements x 1) complex, the true channel.
%       noise_power : sigma^2 per element. Units: linear.
%
%   Outputs:
%       snr_db : output SNR. Units: dB.

signal_power = abs(weights' * channel) ^ 2;
noise_out = noise_power * real(weights' * weights);
snr_db = 10 * log10(signal_power / noise_out);
end
