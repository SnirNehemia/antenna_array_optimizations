function segment = link_segment(scenario, truth, ofdm, n_samples, mask, signal_on, stream, first_sample)
% ══════════════════════════════════════════════════════════════════
% LINK_SEGMENT
% One stretch of the link (a packet or an idle gap) as the elements receive
% it: the signal, the jammer gated sample by sample, and receiver noise.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   segment = LINK_SEGMENT(scenario, truth, ofdm, n_samples, mask, signal_on, stream, first_sample)
%
%   THE SIGNAL. One packet of the link (two training symbols, the L-LTF for
%   Wi-Fi, then the data symbols) with random filler traffic on either side,
%   so that the band response (applied in frequency over a long window) has
%   no edge effects. Cut to n_samples. An idle gap is a segment with
%   signal_on false: its "signal" is drawn and scaled by zero, so the random
%   stream advances exactly as the research gaps did.
%
%   THE JAMMER is present in the segment if and only if any(mask); a segment
%   with no on-sample draws no jammer numbers.
%     - CW: a tone with a random start phase, times the mask, through the
%       array's response at the tone.
%     - partial band / barrage: white noise, band-limited in frequency,
%       through the array's response at every bin, then times the mask (the
%       response is a delay of ~0.1 sample, so gating before or after it
%       differs only at the gate's edges).
%     - chirp: the swept tone on the link's absolute clock (chirp_samples),
%       already gated; it draws nothing here.
%
%   SAME DRAWS IN THE SAME ORDER (data bits, filler, jammer, noise) as the
%   research timeline_segment, so the same stream gives the same samples.
%
%   SEES THE TRUTH: only segment.samples go to a method.
%
%   Inputs:
%       scenario  : the link's truth (built in link_timeline).
%       truth     : the hardware (hardware_build).
%       ofdm      : struct from ofdm_numerology; must hold n_samples of signal.
%       n_samples : segment length. Units: samples.
%       mask      : (1 x n_samples) logical, the jammer transmitting.
%       signal_on : true for a packet, false for an idle gap.
%       stream    : RandStream to draw from.
%       first_sample : the segment's first sample on the link's clock (a
%                   chirp's place in its sweep).
%
%   Outputs:
%       segment : struct with fields samples (n_el x n_samples) complex in
%                 sqrt(noise power), data_bits, data_symbols (48 x n_data), and
%                 jammer (n_el x n_samples): the jammer's part of samples, for
%                 the spectrogram (replay_signals). Never for a method.

GUARD_SAMPLES = 512;

if ~(n_samples >= 1 && n_samples == round(n_samples))
    error('link_segment:Length', 'n_samples must be a positive integer; got %g.', n_samples);
end
if ~islogical(mask) || ~isequal(size(mask), [1, n_samples])
    error('link_segment:Mask', 'mask must be a 1 x %d logical row.', n_samples);
end
if (ofdm.n_ltf_symbols + ofdm.n_data_symbols) * ofdm.symbol_length < n_samples
    error('link_segment:Numerology', 'The numerology holds %d samples of signal; %d are needed.', ...
          (ofdm.n_ltf_symbols + ofdm.n_data_symbols) * ofdm.symbol_length, n_samples);
end

n_elements = truth.n_elements;
n_long = n_samples + 2 * GUARD_SAMPLES;
keep = GUARD_SAMPLES + (1:n_samples);
bin_hz = ((0:n_long - 1) - n_long * ((0:n_long - 1) >= n_long / 2)) * ofdm.sample_rate_hz / n_long;

% ────────────────────────── THE WANTED SIGNAL ─────────────────────

n_data_bits = ofdm.bits_per_symbol * numel(ofdm.data_bins) * ofdm.n_data_symbols;
data_bits = double(rand(stream, n_data_bits, 1) < 0.5);
data_symbols = reshape(qam_map(data_bits, ofdm.modulation_order), numel(ofdm.data_bins), ofdm.n_data_symbols);
packet_bins = build_packet_bins(data_symbols, ofdm);
n_filler = ceil(GUARD_SAMPLES / ofdm.symbol_length);
before = filler_bins(stream, n_filler, ofdm);
after = filler_bins(stream, n_filler, ofdm);
long_signal = ofdm_modulate([before, packet_bins, after], ofdm);
filler_samples = n_filler * ofdm.symbol_length;
long_signal = long_signal(filler_samples - GUARD_SAMPLES + 1:filler_samples + n_samples + GUARD_SAMPLES);
long_signal = sqrt(scenario.signal_power * signal_on) * long_signal;
signal_response = band_steering(truth, scenario.signal_theta_deg, scenario.signal_phi_deg, bin_hz);
received = ifft(signal_response .* fft(long_signal), [], 2);
samples = received(:, keep);

% ────────────────────────── THE JAMMER, GATED ─────────────────────

jammer = zeros(n_elements, n_samples);
if any(mask)
    switch scenario.jammer_type
        case 'cw'
            tone_hz = scenario.jammer_spec_hz;
            start = 2 * pi * rand(stream);
            waveform = sqrt(scenario.jammer_power) ...
                       * exp(1i * (2 * pi * tone_hz * (0:n_samples - 1) / ofdm.sample_rate_hz + start));
            waveform = waveform .* mask;
            response = band_steering(truth, scenario.jammer_theta_deg, scenario.jammer_phi_deg, tone_hz);
            jammer = response * waveform;
        case {'barrage', 'partial'}
            white = circular_gaussian(stream, 1, n_long, 1);
            spectrum = fft(white);
            if strcmp(scenario.jammer_type, 'partial')
                band = scenario.jammer_spec_hz;
                in_band = bin_hz >= band(1) & bin_hz < band(2);
                spectrum(~in_band) = 0;
                spectrum = spectrum * sqrt(n_long / nnz(in_band));
            end
            spectrum = sqrt(scenario.jammer_power) * spectrum;
            response = band_steering(truth, scenario.jammer_theta_deg, scenario.jammer_phi_deg, bin_hz);
            received = ifft(response .* spectrum, [], 2);
            jammer = received(:, keep) .* mask;
        case 'chirp'
            jammer = chirp_samples(scenario, truth, ofdm, first_sample, n_samples);
        otherwise
            error('link_segment:Type', 'Unknown jammer type ''%s''.', scenario.jammer_type);
    end
    samples = samples + jammer;
end

% ────────────────────────── RECEIVER NOISE ────────────────────────

samples = samples + circular_gaussian(stream, n_elements, n_samples, scenario.noise_power);
segment = struct('samples', samples, 'data_bits', data_bits, 'data_symbols', data_symbols, 'jammer', jammer);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function bins = build_packet_bins(data_symbols, ofdm)
% Subcarrier values of the packet: L-LTF symbols, then data with pilots.
n_used = numel(ofdm.used_bins);
[~, data_rows] = ismember(ofdm.data_bins, ofdm.used_bins);
[~, pilot_rows] = ismember(ofdm.pilot_bins, ofdm.used_bins);
data_part = zeros(n_used, ofdm.n_data_symbols);
data_part(data_rows, :) = data_symbols;
data_part(pilot_rows, :) = repmat(ofdm.pilot_values, 1, ofdm.n_data_symbols);
bins = [repmat(ofdm.ltf_values, 1, ofdm.n_ltf_symbols), data_part];
end

function bins = filler_bins(stream, n_symbols, ofdm)
% Random QAM on every used subcarrier: other traffic around the packet.
n_bits = ofdm.bits_per_symbol * numel(ofdm.used_bins) * n_symbols;
bits = double(rand(stream, n_bits, 1) < 0.5);
bins = reshape(qam_map(bits, ofdm.modulation_order), numel(ofdm.used_bins), n_symbols);
end

function samples = circular_gaussian(stream, n_rows, n_columns, power)
samples = sqrt(power / 2) * (randn(stream, n_rows, n_columns) + 1i * randn(stream, n_rows, n_columns));
end
