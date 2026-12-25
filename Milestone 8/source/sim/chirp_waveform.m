function [waveform, in_channel, frequency_hz] = chirp_waveform(sample_index, chirp, sample_rate_hz)
% ══════════════════════════════════════════════════════════════════
% CHIRP_WAVEFORM
% A chirp jammer: a tone of unit power that sweeps from low to high and
% starts again, as a receiver filtered to its channel sees it.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [waveform, in_channel, frequency_hz] = CHIRP_WAVEFORM(sample_index, chirp, sample_rate_hz)
%
%   With tau the time since the sweep started, T its period, f_lo its low
%   end and B its width:
%       f(tau)      = f_lo + B tau / T
%       cycles(tau) = f_lo tau + B tau^2 / (2 T)       (the integral of f)
%   and (f_lo + B/2) T cycles for every sweep completed, so the tone is
%   continuous through each restart, and a sample has the same value
%   whichever segment of the link asks for it.
%
%   THE CHANNEL FILTER is ideal: the tone is received while it is inside the
%   channel, -fs/2 <= f < fs/2, and not at all outside. A sweep wider than
%   the channel therefore arrives as one pulse per sweep.
%
%   Inputs:
%       sample_index   : absolute samples of the link's clock (any shape;
%                        may be negative).
%       chirp          : struct with fields band_hz [low, high] (from the
%                        carrier; Hz), period_samples, start_sample (where a
%                        sweep starts), start_phase_rad.
%       sample_rate_hz : fs. Units: Hz.
%
%   Outputs:
%       waveform     : complex, |waveform| = 1 in the channel, 0 outside it.
%       in_channel   : logical, the tone received.
%       frequency_hz : the tone's frequency from the carrier. Units: Hz.

low_hz = chirp.band_hz(1);
width_hz = diff(chirp.band_hz);
period_s = chirp.period_samples / sample_rate_hz;
elapsed = sample_index - chirp.start_sample;
sweep_number = floor(elapsed / chirp.period_samples);
tau = (elapsed - sweep_number * chirp.period_samples) / sample_rate_hz;      % seconds, [0, T)
frequency_hz = low_hz + width_hz * tau / period_s;
cycles = low_hz * tau + width_hz * tau .^ 2 / (2 * period_s) ...
         + sweep_number * (low_hz + width_hz / 2) * period_s;
in_channel = frequency_hz >= -sample_rate_hz / 2 & frequency_hz < sample_rate_hz / 2;
waveform = exp(1i * (2 * pi * mod(cycles, 1) + chirp.start_phase_rad)) .* in_channel;
end
