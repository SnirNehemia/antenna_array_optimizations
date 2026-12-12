function snapshots = simulate_room_snapshots(channel, noise_power, n_snapshots, random_stream)
% ══════════════════════════════════════════════════════════════════
% SIMULATE_ROOM_SNAPSHOTS
% Turn the truth into the only data a receiver is allowed to see.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   snapshots = SIMULATE_ROOM_SNAPSHOTS(channel, noise_power, n_snapshots, random_stream)
%
%   K simultaneous complex samples from every element of a digital receiver,
%
%       x_k = h * s_k + n_k,     k = 1 .. K,
%
%   with h the room channel (direct path and every reflection, already summed
%   by the room), s_k the AP's transmission and n_k receiver noise, independent
%   on every element. s_k is unit-power complex Gaussian: an OFDM waveform's
%   time samples are close to Gaussian. There is no jammer.
%
%   This function is the boundary, as in antijam_clear/simulate_snapshots:
%   the channel goes in, samples come out. A receiver never sees h, the
%   device's position, its orientation or the AP's direction.
%
%   Inputs:
%       channel       : (n_elements x 1) complex, from channel_vector.
%       noise_power   : per-element noise power sigma^2. With the channel
%                       normalised to an isotropic antenna, sigma^2 = 1 / SNR_ref.
%                       Units: linear, relative to unit signal power.
%       n_snapshots   : K, the number of samples. Units: count.
%       random_stream : RandStream, advanced in place.
%
%   Outputs:
%       snapshots : (n_elements x n_snapshots) complex. Units: sqrt(power).

n_elements = numel(channel);
signal = (randn(random_stream, 1, n_snapshots) + 1i * randn(random_stream, 1, n_snapshots)) / sqrt(2);
noise = sqrt(noise_power / 2) * (randn(random_stream, n_elements, n_snapshots) ...
                                 + 1i * randn(random_stream, n_elements, n_snapshots));
snapshots = channel(:) * signal + noise;
end
