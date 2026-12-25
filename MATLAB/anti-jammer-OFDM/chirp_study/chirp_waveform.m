function [waveform, in_channel, frequency_hz] = chirp_waveform(sample_index, chirp, sample_rate_hz)
% ══════════════════════════════════════════════════════════════════
% CHIRP_WAVEFORM
% [CHIRP] A swept tone of unit power at any absolute sample of the link's
% clock, as a receiver filtered to its channel sees it.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          chirp study (chirp_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   [waveform, in_channel, frequency_hz] = CHIRP_WAVEFORM(sample_index, chirp, sample_rate_hz)
%
%   PHASE IS THE INTEGRAL OF THE FREQUENCY, in closed form, so the tone is
%   continuous through every restart of the sweep and the same sample gives
%   the same value whichever packet asks for it. With tau the time since the
%   sweep started, T its period, f_lo its low end and B its width:
%       sawtooth : cycles(tau) = f_lo tau + B tau^2 / (2 T)
%       triangle : up in the first half period, down in the second.
%   One whole period adds (f_lo + B/2) T cycles in both shapes.
%
%   THE CHANNEL FILTER is ideal: the tone is received while |f| < half the
%   sample rate and not at all outside. A real filter's edge takes about
%   0.1 us, short against every sweep here except the 1 us one, which never
%   leaves the channel.
%
%   Inputs:
%       sample_index   : absolute samples (any shape, may be negative).
%       chirp          : struct with fields band_hz [low, high] (from the
%                        carrier), period_samples, shape ('sawtooth' |
%                        'triangle'), start_sample (where a sweep starts),
%                        start_phase_rad, on_sample (switch-on).
%       sample_rate_hz : Units: Hz.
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
switch chirp.shape
    case 'sawtooth'
        frequency_hz = low_hz + width_hz * tau / period_s;
        cycles = low_hz * tau + width_hz * tau .^ 2 / (2 * period_s);
    case 'triangle'
        half = period_s / 2;
        rising = tau < half;
        late = tau - half;
        frequency_hz = low_hz + width_hz * tau / half;
        frequency_hz(~rising) = low_hz + width_hz * (1 - late(~rising) / half);
        cycles = low_hz * tau + width_hz * tau .^ 2 / (2 * half);
        cycles(~rising) = low_hz * tau(~rising) + width_hz * half / 2 ...
                          + width_hz * (late(~rising) - late(~rising) .^ 2 / (2 * half));
    otherwise
        error('chirp_waveform:Shape', 'Unknown sweep shape ''%s''.', chirp.shape);
end
cycles = cycles + sweep_number * (low_hz + width_hz / 2) * period_s;
in_channel = abs(frequency_hz) < sample_rate_hz / 2 & sample_index >= chirp.on_sample;
% The sweep's low end sits exactly on the channel edge for a 20 MHz sweep.
in_channel = in_channel | (frequency_hz == -sample_rate_hz / 2 & sample_index >= chirp.on_sample);
waveform = exp(1i * (2 * pi * mod(cycles, 1) + chirp.start_phase_rad)) .* in_channel;
end
