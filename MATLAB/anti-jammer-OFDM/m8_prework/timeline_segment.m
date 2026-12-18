function segment = timeline_segment(scenario, step_index, array, ofdm, n_samples, mask)
% ══════════════════════════════════════════════════════════════════
% TIMELINE_SEGMENT
% One stretch of the link (a packet or an idle gap) as the elements receive
% it, with the jammer gated sample by sample. [M8-PRE W3]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   segment = TIMELINE_SEGMENT(scenario, step_index, array, ofdm, n_samples, mask)
%
%   simulate_ofdm_packet with two changes, and nothing else:
%     1. the jammer's gate is an explicit (1 x n_samples) logical MASK (from
%        link_timeline's absolute clock), for every jammer type: CW, partial
%        band and barrage. The jammer is present in this segment if and only
%        if any(mask); a segment with no on-sample draws no jammer numbers,
%        as an "off" packet does in simulate_ofdm_packet. scenario.jammer_on
%        and scenario.jammer_gate are NOT read.
%     2. the length is n_samples, which may differ from ofdm.packet_length
%        (an idle gap of any length). The signal part is generated from
%        ofdm's numerology and cut to n_samples, so ofdm must hold at least
%        n_samples of signal: (n_ltf + n_data) symbols x 80 >= n_samples.
%   Same random draws in the same order (data bits, filler traffic, jammer,
%   noise), so with the same mask it is BIT-IDENTICAL to simulate_ofdm_packet
%   (test_w3_timeline). An idle gap is a segment with signal_power = 0.
%
%   GATING A NOISE JAMMER. The partial-band / barrage jammer is generated,
%   passed through each element's response, and THEN multiplied by the mask.
%   The response is a delay of at most ~0.1 sample, so gating before or
%   after it differs only at the gate's edges, by a fraction of one sample.
%
%   SEES THE TRUTH: simulator side. Only segment.samples go to an algorithm.
%
%   Inputs:
%       scenario   : struct from make_ofdm_scenario. TRUTH. Uses signal and
%                    jammer powers, angles (jammer_*_deg(step_index)),
%                    jammer_type / jammer_spec_hz, noise_power, random_stream.
%       step_index : 1-based step (selects the jammer's angle).
%       array      : struct from make_array + add_wideband_geometry (truth).
%       ofdm       : struct from wifi_numerology, the signal's numerology.
%       n_samples  : segment length. Positive integer. Units: samples.
%       mask       : (1 x n_samples) logical, jammer transmitting.
%
%   Outputs:
%       segment : struct with fields
%           samples      : (n_elements x n_samples) complex. Units: sqrt(noise power).
%           data_bits    : (n_bits x 1) the transmitted data bits.
%           data_symbols : (48 x n_data_symbols) the transmitted data QAM values.
%           jammer_present : logical, any(mask).

GUARD_SAMPLES = 512;      % as simulate_ofdm_packet

if ~(n_samples >= 1 && n_samples == round(n_samples))
    error('timeline_segment:Length', 'n_samples must be a positive integer; got %g.', n_samples);
end
if ~islogical(mask) || ~isequal(size(mask), [1, n_samples])
    error('timeline_segment:Mask', 'mask must be a 1 x %d logical row.', n_samples);
end
if (ofdm.n_ltf_symbols + ofdm.n_data_symbols) * ofdm.symbol_length < n_samples
    error('timeline_segment:ShortNumerology', ...
          'The numerology holds %d samples of signal; %d are needed.', ...
          (ofdm.n_ltf_symbols + ofdm.n_data_symbols) * ofdm.symbol_length, n_samples);
end

stream     = scenario.random_stream;
n_elements = array.n_elements;
n_long     = n_samples + 2 * GUARD_SAMPLES;
keep       = GUARD_SAMPLES + (1:n_samples);
bin_hz = ((0:n_long - 1) - n_long * ((0:n_long - 1) >= n_long / 2)) ...
         * ofdm.sample_rate_hz / n_long;

% ── the wanted signal (as simulate_ofdm_packet) ──
n_data_bits  = ofdm.bits_per_symbol * numel(ofdm.data_bins) * ofdm.n_data_symbols;
data_bits    = double(rand(stream, n_data_bits, 1) < 0.5);
data_symbols = reshape(qam_map(data_bits, ofdm.modulation_order), ...
                       numel(ofdm.data_bins), ofdm.n_data_symbols);
packet_bins = build_packet_bins(data_symbols, ofdm);
n_filler = ceil(GUARD_SAMPLES / ofdm.symbol_length);
before   = filler_bins(stream, n_filler, ofdm);
after    = filler_bins(stream, n_filler, ofdm);
long_signal = ofdm_modulate([before, packet_bins, after], ofdm);
filler_samples = n_filler * ofdm.symbol_length;
long_signal = long_signal(filler_samples - GUARD_SAMPLES + 1 : ...
                          filler_samples + n_samples + GUARD_SAMPLES);
long_signal = sqrt(scenario.signal_power) * long_signal;
signal_response = wideband_steering(array, scenario.signal_theta_deg, ...
                                    scenario.signal_phi_deg, bin_hz);
received = ifft(signal_response .* fft(long_signal), [], 2);
samples  = received(:, keep);

% ── the jammer, gated ──
present = any(mask);
if present
    jammer_theta = scenario.jammer_theta_deg(step_index);
    jammer_phi   = scenario.jammer_phi_deg(step_index);
    switch scenario.jammer_type
        case 'cw'
            tone_hz  = scenario.jammer_spec_hz;
            start    = 2 * pi * rand(stream);
            waveform = sqrt(scenario.jammer_power) ...
                       * exp(1i * (2 * pi * tone_hz * (0:n_samples - 1) / ofdm.sample_rate_hz + start));
            waveform = waveform .* mask;
            response = wideband_steering(array, jammer_theta, jammer_phi, tone_hz);
            samples  = samples + response * waveform;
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
            response = wideband_steering(array, jammer_theta, jammer_phi, bin_hz);
            received = ifft(response .* spectrum, [], 2);
            samples  = samples + received(:, keep) .* mask;
        otherwise
            error('timeline_segment:UnknownType', 'Unknown jammer_type ''%s''.', scenario.jammer_type);
    end
end

% ── receiver noise ──
samples = samples + circular_gaussian(stream, n_elements, n_samples, scenario.noise_power);

segment = struct('samples', samples, 'data_bits', data_bits, 'data_symbols', data_symbols, ...
                 'jammer_present', present);
end

% ────────────────────────── HELPERS (as simulate_ofdm_packet) ─────

function bins = build_packet_bins(data_symbols, ofdm)
n_used = numel(ofdm.used_bins);
[~, data_rows]  = ismember(ofdm.data_bins,  ofdm.used_bins);
[~, pilot_rows] = ismember(ofdm.pilot_bins, ofdm.used_bins);
data_part = zeros(n_used, ofdm.n_data_symbols);
data_part(data_rows, :)  = data_symbols;
data_part(pilot_rows, :) = repmat(ofdm.pilot_values, 1, ofdm.n_data_symbols);
bins = [repmat(ofdm.ltf_values, 1, ofdm.n_ltf_symbols), data_part];
end

function bins = filler_bins(stream, n_symbols, ofdm)
n_bits = ofdm.bits_per_symbol * numel(ofdm.used_bins) * n_symbols;
bits   = double(rand(stream, n_bits, 1) < 0.5);
bins   = reshape(qam_map(bits, ofdm.modulation_order), numel(ofdm.used_bins), n_symbols);
end

function samples = circular_gaussian(stream, n_rows, n_columns, power)
samples = sqrt(power / 2) * (randn(stream, n_rows, n_columns) ...
                             + 1i * randn(stream, n_rows, n_columns));
end
