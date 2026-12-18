function [weights_fn, log_fn, fix_log_fn] = agnostic_beamformer(mode, loading_factor, forgetting_lambda, gap_fn, options)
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
%   [weights_fn, log_fn] = AGNOSTIC_BEAMFORMER(mode, loading_factor, forgetting_lambda, gap_fn, options)
%   [weights_fn, log_fn, fix_log_fn] = AGNOSTIC_BEAMFORMER(...)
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
%         'gap_guard' [2026-12-15, M8-PRE W1] 'gap_edge' plus a GUARD. The
%                     buffer's HEAD is its first options.min_idle_samples
%                     samples (the link's configured minimum idle time); the
%                     TAIL is the rest. A buffer whose tail blocks come out
%                     mostly silent (share > SUSPECT_SHARE) is suspicious: R_in
%                     is updated from its head ONLY, never from its tail, and
%                     the old R_in is never discarded. Uses no gap length but
%                     the configured minimum (the head equals the gap when
%                     the actual gap is the minimum).
%         'gap_ideal' DIAGNOSTIC: the gap's blocks exactly (perfect timing), to
%                     separate detector errors from the method.
%       R_in = lambda R_in + (1 - lambda) (silent blocks' covariance).
%
%   FALLBACK TO MAX SINR [2026-12-15, M8-PRE W2; 'gap_edge' and 'gap_guard'
%       only, options.fallback = true]. Per buffer, at the output of the
%       weights used on the previous packet: contrast C = 10 log10(P_tail /
%       P_head), head and tail as for 'gap_guard'. C < options.fallback_contrast_db
%       means "no gap" (a continuous link, or a jammer swamping the
%       un-nulled output): this packet's weights are max_sinr_weights at
%       options.fallback_loading, and R_in is NOT updated from the buffer.
%       Max SINR keeps its own covariance, updated from the whole buffer on
%       EVERY packet with the same lambda, so it is warm when it is needed.
%
%   FIXES F1-F3 [2026-12-16, M8-PRE fixes; 'gap_guard' only, each its own
%       switch]. R_in is updated exactly as without F1 / F2: the detector
%       reads the output of the previous packet's GAP weights (below, w_gap),
%       not of the weights F1 / F2 put on the packet. F1 and F2 change only
%       this packet's weights.
%     F3  options.f3: the head always goes into R_in. The head is the
%         configured minimum idle time, so it holds no signal; the power
%         detector chooses among the other blocks only. Closes the blind spot
%         of a pulse covering only the gap's last blocks.
%     F2  options.f2: drop a remembered null when its jammer is gone. With u
%         R_in's top eigenvector and sigma^2 its floor: if R_in holds more than
%         T2 = options.f2_threshold_db above the floor along u, but the head
%         holds less than T2 above it along u, the jammer R_in remembers is
%         absent: this packet gets the plain beam (the no-jammer weights,
%         e_s / ||e_s||^2).
%     F1  options.f1: check that the weights null what is in the packet.
%         Max SINR (covariance from the whole buffer, every packet, lambda;
%         loading options.f1_loading) gives w_ms. On the TAIL (the buffer
%         after the head; the packet start is not known), the output power
%         under this packet's weights (after F2) over that under w_ms: both
%         are distortionless toward e_s, so a ratio above T1 =
%         options.f1_threshold_db means something the weights do not null:
%         this packet gets w_ms. options.f1_statistic: 'tail_mean' (power over
%         the whole tail) or 'block_max' (the largest ratio of one BLOCK).
%     A threshold of Inf never acts: the statistics are still logged.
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
%       mode              : 'gap', 'gap_abs', 'gap_edge', 'gap_flush', 'gap_guard',
%                           'gap_ideal' or 'spectral'.
%       loading_factor    : diagonal loading, a multiple of the noise floor. Positive.
%       forgetting_lambda : R_in memory, as sample_covariance. In [0, 1).
%       gap_fn            : handle, gap_fn() -> (n_el x n_gap) samples, n_gap a
%                           multiple of BLOCK (0 = no gap: a continuous link).
%                           Required for the gap modes.
%       options           : struct; REQUIRED for 'gap_guard' and for the fallback,
%                           otherwise optional. Fields (no defaults):
%           min_idle_samples     : the link's configured minimum idle time,
%                                  a positive multiple of BLOCK. Units: samples.
%           fallback             : logical, the fallback to max SINR on or off.
%           fallback_loading     : max SINR's loading (the rule's L). Required
%                                  if fallback. Units: noise floor.
%           fallback_contrast_db : the "no gap" threshold on C. Required if
%                                  fallback. Units: dB.
%           f1, f2, f3           : logical, the fixes on or off. REQUIRED for
%                                  'gap_guard'; any other mode may omit them
%                                  but not set them true. Not with the fallback.
%           f1_loading           : max SINR's loading (the rule's L). Required
%                                  if f1. Units: noise floor.
%           f1_threshold_db      : T1, real (Inf: never switch). Required if f1.
%           f1_statistic         : 'tail_mean' or 'block_max'. Required if f1.
%           f2_threshold_db      : T2, real (Inf: never drop). Required if f2.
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
%       log_fn     : handle; log_fn() returns (n_calls x 5) per packet
%                    [contrast C (dB; NaN unless the fallback is on), fell back
%                    (0/1), suspicious (0/1, gap_guard / gap_flush), head share
%                    taken as silent, tail share taken as silent]. Decisions
%                    only; it reads no truth.
%       fix_log_fn : handle; fix_log_fn() returns (n_calls x 10) per packet
%                    [F3 added head blocks the detector had not taken (0/1),
%                    R_in top eigenvalue over its floor (dB), the head along
%                    that eigenvector over the floor (dB), F2 dropped (0/1),
%                    tail ratio gap weights / max SINR: mean (dB), block max
%                    (dB), the same for the plain beam: mean (dB), block max
%                    (dB), F1 switched (0/1), weights used (1 gap, 2 plain,
%                    3 max SINR)]. NaN where the fix is off. Gap modes only.

BLOCK      = 80;          % samples; one OFDM symbol, but any block length works
DETECT_DB  = 3;           % silent: block power < quietest block + 3 dB
FFT_SIZE   = 64;          % spectral segments
JAMMER_DB  = 6;           % jammer bin: power > median bin + 6 dB
BACKGROUND = 2;           % background bins: within a factor 2 of the median
SUSPECT_SHARE = 0.5;      % gap_flush: packet blocks taken as silent above this = suspicious

if ~ismember(mode, {'gap', 'gap_abs', 'gap_edge', 'gap_flush', 'gap_guard', 'gap_ideal', 'spectral'})
    error('agnostic_beamformer:BadMode', ...
          ['mode must be ''gap'', ''gap_abs'', ''gap_edge'', ''gap_flush'', ''gap_guard'', ' ...
           '''gap_ideal'' or ''spectral''; got ''%s''.'], mode);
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

% [M8-PRE] options: the configured minimum idle time and the fallback. No defaults.
if nargin < 5 || isempty(options)
    if strcmp(mode, 'gap_guard')
        error('agnostic_beamformer:NoOptions', ...
              'Mode ''gap_guard'' needs options.min_idle_samples and options.fallback.');
    end
    options = struct('min_idle_samples', [], 'fallback', false);
end
for field = {'min_idle_samples', 'fallback'}
    if ~isfield(options, field{1})
        error('agnostic_beamformer:MissingOption', 'options.%s is required.', field{1});
    end
end
use_fallback = isequal(options.fallback, true);
uses_head = strcmp(mode, 'gap_guard') || use_fallback;
if use_fallback && ~ismember(mode, {'gap_edge', 'gap_guard'})
    error('agnostic_beamformer:FallbackMode', 'The fallback is for ''gap_edge'' and ''gap_guard''; got ''%s''.', mode);
end
n_head_blocks = 0;
if uses_head
    min_idle = options.min_idle_samples;
    if ~(isscalar(min_idle) && min_idle > 0 && mod(min_idle, BLOCK) == 0)
        error('agnostic_beamformer:MinIdle', ...
              'options.min_idle_samples must be a positive multiple of %d; got %s.', BLOCK, mat2str(min_idle));
    end
    n_head_blocks = min_idle / BLOCK;
end
if use_fallback
    for field = {'fallback_loading', 'fallback_contrast_db'}
        if ~isfield(options, field{1}) || isempty(options.(field{1}))
            error('agnostic_beamformer:MissingOption', 'options.%s is required with the fallback.', field{1});
        end
    end
    if ~(options.fallback_loading > 0) || ~isfinite(options.fallback_contrast_db)
        error('agnostic_beamformer:BadFallback', ...
              'fallback_loading must be positive and fallback_contrast_db finite.');
    end
end

% [M8-PRE fixes] F1-F3: gap_guard only, each switch required, no defaults.
fix_on = struct('f1', false, 'f2', false, 'f3', false);
for field = {'f1', 'f2', 'f3'}
    if isfield(options, field{1})
        value = options.(field{1});
        if ~(isequal(value, true) || isequal(value, false))
            error('agnostic_beamformer:BadFix', 'options.%s must be true or false.', field{1});
        end
        fix_on.(field{1}) = value;
    elseif strcmp(mode, 'gap_guard')
        error('agnostic_beamformer:MissingOption', 'options.%s is required for ''gap_guard''.', field{1});
    end
end
use_f1 = fix_on.f1;
use_f2 = fix_on.f2;
use_f3 = fix_on.f3;
if (use_f1 || use_f2 || use_f3) && ~strcmp(mode, 'gap_guard')
    error('agnostic_beamformer:FixMode', 'F1-F3 are options of ''gap_guard''; got ''%s''.', mode);
end
if (use_f1 || use_f2 || use_f3) && use_fallback
    error('agnostic_beamformer:FixFallback', 'F1-F3 do not combine with the fallback.');
end
if use_f1
    for field = {'f1_loading', 'f1_threshold_db', 'f1_statistic'}
        if ~isfield(options, field{1}) || isempty(options.(field{1}))
            error('agnostic_beamformer:MissingOption', 'options.%s is required with f1.', field{1});
        end
    end
    if ~(isscalar(options.f1_loading) && options.f1_loading > 0)
        error('agnostic_beamformer:BadF1', 'f1_loading must be a positive scalar.');
    end
    if ~(isscalar(options.f1_threshold_db) && isreal(options.f1_threshold_db) && ~isnan(options.f1_threshold_db))
        error('agnostic_beamformer:BadF1', 'f1_threshold_db must be a real scalar (Inf: never switch).');
    end
    if ~ismember(options.f1_statistic, {'tail_mean', 'block_max'})
        error('agnostic_beamformer:BadF1', 'f1_statistic must be ''tail_mean'' or ''block_max''.');
    end
end
if use_f2
    if ~isfield(options, 'f2_threshold_db') || isempty(options.f2_threshold_db)
        error('agnostic_beamformer:MissingOption', 'options.f2_threshold_db is required with f2.');
    end
    if ~(isscalar(options.f2_threshold_db) && isreal(options.f2_threshold_db) && ~isnan(options.f2_threshold_db))
        error('agnostic_beamformer:BadF2', 'f2_threshold_db must be a real scalar (Inf: never drop).');
    end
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
max_sinr_covariance = []; % [M8-PRE] fallback / F1: max SINR's own covariance, every packet
decision_log = zeros(0, 5);
fix_log      = zeros(0, 10);

weights_fn = @step;       % [MATLAB] nested-function handle keeps the state above
log_fn     = @read_log;   % [MATLAB] nested, so it sees the live log (an anonymous
                          % function would capture the empty log at creation)
fix_log_fn = @read_fix_log;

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
                    if ismember(mode, {'gap_edge', 'gap_flush', 'gap_guard'})
                        silent(1:find(silent, 1, 'last')) = true;
                    end
                end
            end
            columns = reshape(repmat(silent, BLOCK, 1), 1, []);

            % [M8-PRE] head = the configured minimum idle time, tail = the rest.
            % Decisions below use n_head_blocks, never n_gap_blocks (the
            % simulator's gap), which is kept for the diagnostic only.
            head_share = NaN;
            tail_share = NaN;
            contrast_db = NaN;
            fell_back = false;
            guarded = false;
            if uses_head
                if n_head_blocks >= n_blocks
                    error('agnostic_beamformer:ShortBuffer', ...
                          'The buffer (%d blocks) must be longer than the head (%d blocks).', ...
                          n_blocks, n_head_blocks);
                end
                head_share = mean(silent(1:n_head_blocks));
                tail_share = mean(silent(n_head_blocks + 1:end));
            end
            if use_fallback
                max_sinr_covariance = sample_covariance(max_sinr_covariance, stream, forgetting_lambda);
                contrast_db = 10 * log10(mean(block_power(n_head_blocks + 1:end)) / ...
                                         mean(block_power(1:n_head_blocks)));
                if ~isfinite(contrast_db)
                    error('agnostic_beamformer:Contrast', 'The head / tail contrast is not finite.');
                end
                fell_back = contrast_db < options.fallback_contrast_db;
            end
            if strcmp(mode, 'gap_guard') && tail_share > SUSPECT_SHARE
                guarded = true;                    % suspicious: R_in from the head only
                columns = [true(1, n_head_blocks * BLOCK), false(1, (n_blocks - n_head_blocks) * BLOCK)];
            end
            f3_added = NaN;
            if use_f3                              % F3: the head always goes into R_in
                head_columns = 1:n_head_blocks * BLOCK;
                f3_added = double(~all(columns(head_columns)));
                columns(head_columns) = true;
            end

            packet_share = mean(silent(n_gap_blocks + 1:end));
            if strcmp(mode, 'gap_flush') && suspicious && packet_share <= SUSPECT_SHARE
                interference = [];                 % flush: rebuilt from this packet alone
            end
            if strcmp(mode, 'gap_flush')
                suspicious = packet_share > SUSPECT_SHARE;
            end
            if fell_back
                % "no gap": R_in is not updated from this buffer.
            elseif any(columns)
                interference = sample_covariance(interference, stream(:, columns), forgetting_lambda);
            elseif isempty(interference)
                % gap_abs, nothing silent yet: noise only, the plain beam.
                interference = noise_floor_power((stream * stream') / size(stream, 2)) * eye(n_el);
            end
            diagnostic = [mean(silent(1:n_gap_blocks)), mean(silent(n_gap_blocks + 1:end))];
            decision_log(end + 1, :) = [contrast_db, fell_back, guarded || suspicious, head_share, tail_share];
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
            fell_back = false;
        end

        if fell_back
            weights = max_sinr_weights(max_sinr_covariance, array, options.fallback_loading);
        else
            loaded = interference + loading_factor * noise_floor_power(interference) * eye(n_el);
            weights = loaded \ steering;
            normalisation = steering' * weights;
            if ~(abs(normalisation) > 0)
                error('agnostic_beamformer:DegenerateSolve', 'e_s'' R^-1 e_s is zero.');
            end
            weights = weights / conj(normalisation);
        end
        if ~all(isfinite(weights))
            error('agnostic_beamformer:NonFiniteWeights', 'The solve gave non-finite weights.');
        end
        detector_weights = weights;            % the gap weights: R_in's update never sees F1 / F2
        if uses_gap
            [weights, fix_entry] = apply_fixes(weights, stream, n_blocks, steering, array);
            fix_entry(1) = f3_added;
            fix_log(end + 1, :) = fix_entry;
        end
        previous = detector_weights;
    end

    function [weights, entry] = apply_fixes(gap_weights, stream, n_blocks, steering, array)
        % F2 then F1 on this packet's weights. R_in and the detector are not touched.
        entry = [NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, 1];
        weights = gap_weights;
        plain = steering / (steering' * steering);
        head = stream(:, 1:n_head_blocks * BLOCK);
        dropped = false;
        if use_f2
            [vectors, values] = eig((interference + interference') / 2);
            [top_value, top] = max(real(diag(values)));
            direction = vectors(:, top);
            floor_power = noise_floor_power(interference);
            remembered_db = 10 * log10(top_value / floor_power);
            head_db = 10 * log10(real(direction' * (head * head') * direction) / size(head, 2) / floor_power);
            if ~isfinite(remembered_db) || ~isfinite(head_db)
                error('agnostic_beamformer:F2Statistic', 'The F2 statistic is not finite.');
            end
            dropped = remembered_db > options.f2_threshold_db && head_db < options.f2_threshold_db;
            if dropped
                weights = plain;
            end
            entry(2:4) = [remembered_db, head_db, dropped];
        end
        if use_f1
            max_sinr_covariance = sample_covariance(max_sinr_covariance, stream, forgetting_lambda);
            w_ms = max_sinr_weights(max_sinr_covariance, array, options.f1_loading);
            tail = stream(:, n_head_blocks * BLOCK + 1:end);
            n_tail_blocks = n_blocks - n_head_blocks;
            p_ms = block_powers(w_ms, tail, n_tail_blocks);
            p_gap = block_powers(gap_weights, tail, n_tail_blocks);
            p_plain = block_powers(plain, tail, n_tail_blocks);
            ratios = [10 * log10(mean(p_gap) / mean(p_ms)), 10 * log10(max(p_gap ./ p_ms)), ...
                      10 * log10(mean(p_plain) / mean(p_ms)), 10 * log10(max(p_plain ./ p_ms))];
            if ~all(isfinite(ratios))
                error('agnostic_beamformer:F1Statistic', 'The F1 statistic is not finite.');
            end
            offset = 2 * dropped;                    % compare the weights F2 left on the packet
            if strcmp(options.f1_statistic, 'tail_mean')
                statistic = ratios(1 + offset);
            else
                statistic = ratios(2 + offset);
            end
            switched = statistic > options.f1_threshold_db;
            if switched
                weights = w_ms;
            end
            entry(5:9) = [ratios, switched];
            if switched
                entry(10) = 3;
            end
        end
        if dropped && ~(use_f1 && entry(9) == 1)
            entry(10) = 2;
        end
        if fell_back_now()
            entry(10) = 3;
        end
    end

    function powers = block_powers(w, tail, n_tail_blocks)
        % Output power of w per BLOCK of the tail.
        powers = mean(reshape(abs(w' * tail) .^ 2, BLOCK, n_tail_blocks), 1);
    end

    function yes = fell_back_now()
        % The legacy fallback fired on the packet just logged.
        yes = use_fallback && ~isempty(decision_log) && decision_log(end, 2) == 1;
    end

    function entries = read_log()
        entries = decision_log;
    end

    function entries = read_fix_log()
        entries = fix_log;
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
