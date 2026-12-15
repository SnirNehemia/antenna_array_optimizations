function weights_fn = agnostic_beamformer(mode, loading_factor, forgetting_lambda, gap_fn)
% ══════════════════════════════════════════════════════════════════
% AGNOSTIC_BEAMFORMER
% Two ways to learn the jammer WITHOUT the wanted signal in the covariance,
% and without knowing anything about the signal's waveform.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   weights_fn = AGNOSTIC_BEAMFORMER(mode, loading_factor, forgetting_lambda)
%   weights_fn = AGNOSTIC_BEAMFORMER(mode, loading_factor, forgetting_lambda, gap_fn)
%
%   Returns a handle with run_ofdm_closed_loop's extra-approach signature,
%       [weights, diagnostic] = weights_fn(array, jammer_state, covariance, samples)
%   that keeps its own state between packets. Build a NEW handle for every run.
%
%   WHY. Max SINR puts the wanted signal into its covariance, so any error in
%   the model's steering vector e_s makes it cancel part of the signal; the
%   loading that prevents this also hides moderate jammers. An MVDR whose
%   covariance holds only jammer + noise has nothing to cancel, so it can run
%   at L = 1 with the model's e_s. Both modes below get that covariance from the
%   received samples alone; neither reads a training field.
%
%   'gap', 'gap_ideal'   THE SILENCE BETWEEN PACKETS. Any half-duplex or
%       bursty link leaves times when the wanted transmitter is off and the
%       jammer is not. gap_fn() returns the samples of the gap that precedes
%       this packet (jammer + noise; gap_source). The receiver sees
%       [gap, packet] as one stream and cuts it into BLOCK = 80-sample blocks.
%         'gap'       a power detector decides which blocks are silent. It
%                     measures the power at the output of the PREVIOUS packet's
%                     weights (a receiver's carrier sense after the combiner):
%                     once the jammer is nulled, the signal stands out. Blocks
%                     with power below DETECT_DB above the stream's quietest
%                     block are taken as silent. Under a strong jammer the first
%                     packets may be mislabelled until the null forms.
%         'gap_abs'   [2026-12-13] the same output power, against an ABSOLUTE
%                     threshold: silent if below DETECT_DB above the output's
%                     own noise, sigma^2 ||w_prev||^2, sigma^2 the noise floor
%                     of the stream's covariance. A packet with no silent block
%                     leaves R_in unchanged.
%         'gap_edge'  [2026-12-13] the same relative threshold as 'gap', but a
%                     block is silent if it comes BEFORE the last quiet block:
%                     the packet is taken to be the final busy stretch of the
%                     stream, so a jammer pulse inside the gap (louder than
%                     the threshold) is still learned.
%         'gap_flush' [2026-12-14] 'gap_edge' plus a FLUSH. A packet whose
%                     blocks come out mostly silent (share > SUSPECT_SHARE:
%                     the detector could not see the packet, e.g. a jammer
%                     swamping the signal at onset) still updates R_in, so the
%                     null can form, but is marked suspicious: it may have put
%                     the signal into R_in. The next packet that is NOT
%                     suspicious rebuilds R_in from its own silent blocks
%                     alone (no memory), dropping that signal.
%         'gap_ideal' DIAGNOSTIC: the gap's blocks exactly (perfect timing), to
%                     separate detector errors from the method.
%       R_in = lambda R_in + (1 - lambda) (silent blocks' covariance).
%
%   'spectral'   THE JAMMER'S OWN FREQUENCIES. A narrowband jammer piles its
%       power into a few FFT bins; a wideband signal spreads evenly. Per packet:
%       FFT 64-sample segments of every element (50 % overlap, Blackman-Harris
%       window: a rectangular window lets a strong tone leak over the whole
%       band, and the "typical" bins then hold jammer, not signal; found by
%       the unit test, 5.5 dB loss), per-bin covariance R_k.
%       Jammer bins: power more than JAMMER_DB above the median bin. Background
%       R_bg: mean R_k over bins within a factor 2 of the median (signal + noise,
%       no jammer). In a jammer bin R_k = jammer + R_bg, so
%           D = (1/64) sum_{jammer bins} (R_k - R_bg)      (PSD part kept)
%       is the jammer's covariance in time-domain units with the signal
%       subtracted. R_in = lambda R_in + (1 - lambda) (D + sigma^2 I).
%       No jammer bins: D = 0, the beam relaxes to the plain beam toward e_s.
%       Needs the jammer to be narrower than the signal: not for barrage.
%
%   All modes:   w = (R_in + L sigma^2 I)^-1 e_s,  w' e_s = 1,
%   sigma^2 = noise_floor_power(R_in), e_s the MODEL steering at the centre
%   frequency (as max_sinr_weights).
%
%   TRUTH BOUNDARY. The weights use the received samples (packet and gap) and
%   the model's e_s, nothing else. gap_fn is the simulator's, not the
%   algorithm's: it returns samples only.
%
%   Inputs:
%       mode              : 'gap', 'gap_abs', 'gap_edge', 'gap_flush', 'gap_ideal' or 'spectral'.
%       loading_factor    : diagonal loading, a multiple of the noise floor. Positive.
%       forgetting_lambda : R_in memory, as sample_covariance. In [0, 1).
%       gap_fn            : handle, gap_fn() -> (n_el x n_gap) samples, n_gap a
%                           multiple of BLOCK. Required for the gap modes.
%
%   Outputs:
%       weights_fn : handle; per call returns
%           weights    : (n_el x 1) complex.
%           diagnostic : (1 x 2)
%               gap modes: (1) share of the gap's blocks taken as silent,
%                          (2) share of the packet's blocks taken as silent
%                          (false silence: they put the signal into R_in).
%               spectral : (1) number of jammer bins,
%                          (2) the jammer power found, 10 log10(trace(D) /
%                              (n_el sigma^2)), floored at -99. Units: dB.

BLOCK      = 80;          % samples; one OFDM symbol, but any block length works
DETECT_DB  = 3;           % silent: block power < quietest block + 3 dB
FFT_SIZE   = 64;          % spectral segments
JAMMER_DB  = 6;           % jammer bin: power > median bin + 6 dB
BACKGROUND = 2;           % background bins: within a factor 2 of the median
SUSPECT_SHARE = 0.5;      % gap_flush: packet blocks taken as silent above this = suspicious

if ~ismember(mode, {'gap', 'gap_abs', 'gap_edge', 'gap_flush', 'gap_ideal', 'spectral'})
    error('agnostic_beamformer:BadMode', ...
          'mode must be ''gap'', ''gap_abs'', ''gap_edge'', ''gap_flush'', ''gap_ideal'' or ''spectral''; got ''%s''.', mode);
end
if ~(loading_factor > 0)
    error('agnostic_beamformer:BadLoading', 'loading_factor must be positive; got %g.', loading_factor);
end
if ~(forgetting_lambda >= 0 && forgetting_lambda < 1)
    error('agnostic_beamformer:BadLambda', 'forgetting_lambda must be in [0, 1); got %g.', forgetting_lambda);
end
uses_gap = ~strcmp(mode, 'spectral');
if uses_gap && (nargin < 4 || ~isa(gap_fn, 'function_handle'))
    error('agnostic_beamformer:NoGap', 'Mode ''%s'' needs gap_fn, the gap sample source.', mode);
end

% 4-term Blackman-Harris window (sidelobes -92 dB), written out: base MATLAB
% has no blackmanharris. Scaled to mean(window.^2) = 1 so that the mean of
% the per-bin powers is the time-domain power.
n = 0:FFT_SIZE - 1;
window = 0.35875 - 0.48829 * cos(2 * pi * n / FFT_SIZE) + 0.14128 * cos(4 * pi * n / FFT_SIZE) ...
         - 0.01168 * cos(6 * pi * n / FFT_SIZE);
window = window / sqrt(mean(window .^ 2));

interference = [];        % R_in, carried between packets
previous     = [];        % last packet's weights, for the detector
suspicious   = false;     % gap_flush: R_in may hold the signal since the last packet

weights_fn = @step;       % [MATLAB] nested-function handle keeps the state above

    function [weights, diagnostic] = step(array, ~, ~, samples)
        steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                                   array.profile.signal_theta_deg, array.profile.signal_phi_deg);
        n_el = size(samples, 1);
        if isempty(previous)
            previous = steering / (steering' * steering);    % plain beam to start
        end

        if uses_gap
            gap = gap_fn();
            if size(gap, 1) ~= n_el || mod(size(gap, 2), BLOCK) ~= 0
                error('agnostic_beamformer:GapShape', 'The gap must be %d x (multiple of %d).', n_el, BLOCK);
            end
            n_packet_blocks = floor(size(samples, 2) / BLOCK);
            stream = [gap, samples(:, 1:n_packet_blocks * BLOCK)];
            n_gap_blocks = size(gap, 2) / BLOCK;
            n_blocks = n_gap_blocks + n_packet_blocks;
            if strcmp(mode, 'gap_ideal')
                silent = [true(1, n_gap_blocks), false(1, n_packet_blocks)];
            else
                output = previous' * stream;
                block_power = mean(reshape(abs(output) .^ 2, BLOCK, n_blocks), 1);
                if strcmp(mode, 'gap_abs')
                    sigma2 = noise_floor_power((stream * stream') / size(stream, 2));
                    floor_out = sigma2 * real(previous' * previous);
                    silent = block_power < floor_out * 10 ^ (DETECT_DB / 10);
                else
                    silent = block_power < min(block_power) * 10 ^ (DETECT_DB / 10);
                    if ismember(mode, {'gap_edge', 'gap_flush'})
                        silent(1:find(silent, 1, 'last')) = true;
                    end
                end
            end
            columns = reshape(repmat(silent, BLOCK, 1), 1, []);
            packet_share = mean(silent(n_gap_blocks + 1:end));
            if strcmp(mode, 'gap_flush') && suspicious && packet_share <= SUSPECT_SHARE
                interference = [];                 % flush: rebuilt from this packet alone
            end
            if strcmp(mode, 'gap_flush')
                suspicious = packet_share > SUSPECT_SHARE;
            end
            if any(columns)
                interference = sample_covariance(interference, stream(:, columns), forgetting_lambda);
            elseif isempty(interference)
                % gap_abs, nothing silent yet: noise only, the plain beam.
                interference = noise_floor_power((stream * stream') / size(stream, 2)) * eye(n_el);
            end
            diagnostic = [mean(silent(1:n_gap_blocks)), mean(silent(n_gap_blocks + 1:end))];
        else
            [jammer_covariance, n_jammer_bins, floor_power] = spectral_jammer(samples);
            packet_estimate = jammer_covariance + floor_power * eye(n_el);
            if isempty(interference)
                interference = packet_estimate;
            else
                interference = forgetting_lambda * interference + (1 - forgetting_lambda) * packet_estimate;
            end
            jammer_db = 10 * log10(max(real(trace(jammer_covariance)) / (n_el * floor_power), 1e-10));
            diagnostic = [n_jammer_bins, max(jammer_db, -99)];
        end

        loaded = interference + loading_factor * noise_floor_power(interference) * eye(n_el);
        weights = loaded \ steering;
        normalisation = steering' * weights;
        if ~(abs(normalisation) > 0)
            error('agnostic_beamformer:DegenerateSolve', 'e_s'' R^-1 e_s is zero.');
        end
        weights = weights / conj(normalisation);
        if ~all(isfinite(weights))
            error('agnostic_beamformer:NonFiniteWeights', 'The loaded solve gave non-finite weights.');
        end
        previous = weights;
    end

    function [jammer_covariance, n_jammer_bins, floor_power] = spectral_jammer(samples)
        % The jammer's covariance from its own FFT bins, the signal subtracted.
        [n_el, n_samples] = size(samples);
        hop = FFT_SIZE / 2;                                    % 50 % overlap
        n_segments = floor((n_samples - FFT_SIZE) / hop) + 1;
        if n_samples < 2 * FFT_SIZE
            error('agnostic_beamformer:ShortPacket', 'Need at least %d samples; got %d.', ...
                  2 * FFT_SIZE, n_samples);
        end
        starts = (0:n_segments - 1) * hop;
        segments = zeros(n_el, FFT_SIZE, n_segments);
        for s = 1:n_segments
            segments(:, :, s) = samples(:, starts(s) + (1:FFT_SIZE)) .* window;
        end
        spectra = fft(segments, [], 2) / sqrt(FFT_SIZE);       % per-bin power, mean over bins = power
        bin_covariance = zeros(n_el, n_el, FFT_SIZE);
        for k = 1:FFT_SIZE
            snapshots = reshape(spectra(:, k, :), n_el, n_segments);
            bin_covariance(:, :, k) = (snapshots * snapshots') / n_segments;
        end
        bin_power = zeros(1, FFT_SIZE);
        for k = 1:FFT_SIZE
            bin_power(k) = real(trace(bin_covariance(:, :, k))) / n_el;
        end
        median_power = median(bin_power);
        is_jammer = bin_power > median_power * 10 ^ (JAMMER_DB / 10);
        is_background = ~is_jammer & bin_power > median_power / BACKGROUND & ...
                        bin_power < median_power * BACKGROUND;
        if ~any(is_background)
            error('agnostic_beamformer:NoBackground', 'No FFT bin is near the median power.');
        end
        background = mean(bin_covariance(:, :, is_background), 3);
        excess = sum(bin_covariance(:, :, is_jammer), 3) - nnz(is_jammer) * background;
        excess = (excess + excess') / 2 / FFT_SIZE;
        [vectors, values] = eig(excess);
        values = max(real(diag(values)), 0);
        jammer_covariance = vectors * diag(values) * vectors';
        jammer_covariance = (jammer_covariance + jammer_covariance') / 2;
        n_jammer_bins = nnz(is_jammer);
        floor_power = noise_floor_power(mean(bin_covariance, 3));
    end
end
