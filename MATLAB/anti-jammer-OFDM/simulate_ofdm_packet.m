function packet = simulate_ofdm_packet(scenario, step_index, array, ofdm)
% ══════════════════════════════════════════════════════════════════
% SIMULATE_OFDM_PACKET
% One Wi-Fi packet as the array's elements receive it, across 20 MHz.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   packet = SIMULATE_OFDM_PACKET(scenario, step_index, array, ofdm)
%
%   The wideband twin of antijam_clear's simulate_snapshots, with the same
%   boundary: truth goes in, only samples (and, for scoring, what was sent)
%   come out. The jammer's direction is used to build the data and is not
%   returned.
%
%       x_n(t) = h_n * s(t)  +  g_n * j(t)  +  n_n(t)
%
%   where h_n and g_n are no longer complex numbers but FILTERS: element n's
%   response e_n(f) across the band (wideband_steering). They are applied in
%   the frequency domain, which with the linear-phase model is an exact
%   fractional delay of at most ~0.1 sample here.
%
%   EDGES. A frequency-domain filter is circular, so a delayed block would wrap
%   its end onto its start. Each source is therefore generated GUARD_SAMPLES
%   longer at both ends -- the signal as continuing OFDM traffic, the jammer as
%   continuing noise -- filtered, and the guards discarded. The wrap transient
%   decays as 1/(pi * n), about -80 dB below a 0.1-sample delay at n = 512.
%
%   A CW jammer is a single frequency, so it is multiplied by e_j(f_tone)
%   directly -- exact, no FFT.
%
%   PULSED CW [C3]. If the scenario carries a jammer_gate (make_pulsed_scenario),
%   the tone transmits only on the samples jammer_gate_mask marks: pulses
%   shorter than a packet, on a sample clock continuous across packets.
%
%   Inputs:
%       scenario   : struct from make_ofdm_scenario. TRUTH.
%       step_index : 1-based step (one packet per step).
%       array      : struct from make_array + add_wideband_geometry.
%       ofdm       : struct from wifi_numerology.
%
%   Outputs:
%       packet : struct with fields
%           samples      : (n_elements x packet_length) complex received samples.
%                          Units: sqrt(noise power) per sample.
%           data_bits    : (n_bits x 1) the transmitted data bits.
%           data_symbols : (48 x n_data_symbols) the transmitted data QAM values.

GUARD_SAMPLES = 512;

if step_index < 1 || step_index > scenario.n_steps
    error('simulate_ofdm_packet:StepOutOfRange', ...
        'Step %d requested; scenario has %d steps.', step_index, scenario.n_steps);
end

stream     = scenario.random_stream;
n_elements = array.n_elements;
n_samples  = ofdm.packet_length;
n_long     = n_samples + 2 * GUARD_SAMPLES;
keep       = GUARD_SAMPLES + (1:n_samples);

% Frequency of each bin of an n_long FFT, as offsets from the carrier.
bin_hz = ((0:n_long - 1) - n_long * ((0:n_long - 1) >= n_long / 2)) ...
         * ofdm.sample_rate_hz / n_long;

% ────────────────────────── THE WANTED SIGNAL ─────────────────────

n_data_bits  = ofdm.bits_per_symbol * numel(ofdm.data_bins) * ofdm.n_data_symbols;
data_bits    = double(rand(stream, n_data_bits, 1) < 0.5);
data_symbols = reshape(qam_map(data_bits, ofdm.modulation_order), ...
                       numel(ofdm.data_bins), ofdm.n_data_symbols);

packet_bins = build_packet_bins(data_symbols, ofdm);

% Guard traffic: further random data symbols before and after the packet.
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

% ────────────────────────── THE JAMMER ────────────────────────────

if scenario.jammer_on(step_index)
    jammer_theta = scenario.jammer_theta_deg(step_index);
    jammer_phi   = scenario.jammer_phi_deg(step_index);

    switch scenario.jammer_type
        case 'cw'
            tone_hz  = scenario.jammer_spec_hz;
            start    = 2 * pi * rand(stream);
            waveform = sqrt(scenario.jammer_power) ...
                       * exp(1i * (2 * pi * tone_hz * (0:n_samples - 1) / ofdm.sample_rate_hz + start));
            % [C3] A pulsed jammer (scenario.jammer_gate) transmits only on
            % the gated samples. No random draw is added, so a scenario
            % without a gate gives bit-identical packets to before.
            if isfield(scenario, 'jammer_gate') && ~isempty(scenario.jammer_gate)
                waveform = waveform .* jammer_gate_mask(scenario, step_index, ofdm);
            end
            response = wideband_steering(array, jammer_theta, jammer_phi, tone_hz);
            samples  = samples + response * waveform;

        case {'barrage', 'partial'}
            if isfield(scenario, 'jammer_gate') && ~isempty(scenario.jammer_gate)
                error('simulate_ofdm_packet:GateNotCW', ...
                    'jammer_gate is implemented for a CW jammer only; scenario has ''%s''.', ...
                    scenario.jammer_type);
            end
            white = circular_gaussian(stream, 1, n_long, 1);
            spectrum = fft(white);
            if strcmp(scenario.jammer_type, 'partial')
                band = scenario.jammer_spec_hz;
                in_band = bin_hz >= band(1) & bin_hz < band(2);
                spectrum(~in_band) = 0;
                % Restore the requested TOTAL power after removing bins.
                spectrum = spectrum * sqrt(n_long / nnz(in_band));
            end
            spectrum = sqrt(scenario.jammer_power) * spectrum;
            response = wideband_steering(array, jammer_theta, jammer_phi, bin_hz);
            received = ifft(response .* spectrum, [], 2);
            samples  = samples + received(:, keep);

        otherwise
            error('simulate_ofdm_packet:UnknownType', ...
                'Unknown jammer_type ''%s''.', scenario.jammer_type);
    end
end

% ────────────────────────── RECEIVER NOISE ────────────────────────

samples = samples + circular_gaussian(stream, n_elements, n_samples, scenario.noise_power);

packet = struct('samples', samples, 'data_bits', data_bits, 'data_symbols', data_symbols);
end


% ────────────────────────── HELPERS ───────────────────────────────

function bins = build_packet_bins(data_symbols, ofdm)
% Two LTF symbols, then data symbols with pilots, on the 52 used subcarriers.
n_used = numel(ofdm.used_bins);
[~, data_rows]  = ismember(ofdm.data_bins,  ofdm.used_bins);
[~, pilot_rows] = ismember(ofdm.pilot_bins, ofdm.used_bins);

data_part = zeros(n_used, ofdm.n_data_symbols);
data_part(data_rows, :)  = data_symbols;
data_part(pilot_rows, :) = repmat(ofdm.pilot_values, 1, ofdm.n_data_symbols);

bins = [repmat(ofdm.ltf_values, 1, ofdm.n_ltf_symbols), data_part];
end

function bins = filler_bins(stream, n_symbols, ofdm)
% Random traffic for the guard intervals: unit-power QAM on every used bin.
n_bits = ofdm.bits_per_symbol * numel(ofdm.used_bins) * n_symbols;
bits   = double(rand(stream, n_bits, 1) < 0.5);
bins   = reshape(qam_map(bits, ofdm.modulation_order), numel(ofdm.used_bins), n_symbols);
end

function samples = circular_gaussian(stream, n_rows, n_columns, power)
% Circular complex Gaussian samples, E|sample|^2 = power.
samples = sqrt(power / 2) * (randn(stream, n_rows, n_columns) ...
                             + 1i * randn(stream, n_rows, n_columns));
end
