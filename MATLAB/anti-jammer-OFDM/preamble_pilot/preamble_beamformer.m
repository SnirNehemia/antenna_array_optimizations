function weights_fn = preamble_beamformer(ofdm, mode, loading_factor, forgetting_lambda)
% ══════════════════════════════════════════════════════════════════
% PREAMBLE_BEAMFORMER
% A beamformer that takes the signal's direction from the received Wi-Fi
% training symbols instead of from the element patterns.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          preamble-trained pilot (preamble_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   weights_fn = PREAMBLE_BEAMFORMER(ofdm, mode, loading_factor, forgetting_lambda)
%
%   Returns a handle with run_ofdm_closed_loop's extra-approach signature,
%       [weights, diagnostic] = weights_fn(array, jammer_state, covariance, samples)
%   that keeps its own state between packets. Build a NEW handle for every
%   run: the state is the run's memory.
%
%   THE TRAINING BLOCK. Every packet starts with the L-LTF: two OFDM symbols,
%   K = 160 samples, whose content d(t) the receiver knows (802.11a Eq.
%   17-8). Over that block the elements receive  X = h d + jammer + noise.
%   The least-squares fit
%
%       h_hat = X d' / (d d')                          (n_el x 1)
%
%   is the signal's spatial signature as THIS hardware delivers it: element
%   patterns, calibration error and cabling included. Over the 20 MHz band it
%   is the band-average of h(f) (the LTF is flat in frequency).
%
%   THREE MODES. Each ends normalised to w' h_hat = 1.
%
%   'mmse'   The textbook reference-trained (least-squares / Wiener) combiner,
%            the MMSE-IRC of cellular receivers, per packet, no memory:
%                R_x  = X X' / K,  r_xd = X d' / K,
%                w = (R_x + L sigma^2 I)^-1 r_xd.
%            R_x and r_xd come from the SAME samples, so their estimation
%            errors cancel: the signal inside R_x does no harm.
%   'mvdr'   Subtract the known training signal, keep what is left:
%                E = X - h_hat d   (jammer + noise, no signal),
%                R_in = lambda R_in + (1 - lambda) E E' / K   (across packets),
%                w = (R_in + L sigma^2 I)^-1 h_hat.
%            No signal in R, so nothing to self-cancel; the loading only
%            regularises. The memory gives it more samples of the jammer.
%   'hybrid' DIAGNOSTIC: max SINR with only its steering vector replaced,
%                w = (R + L sigma^2 I)^-1 h_hat,  R = the loop's covariance.
%            The signal is in R, and h_hat comes from other samples, so its
%            estimation error eps (about 1/sqrt(K * SNR_element)) is treated
%            as interference: the same lower edge L ~ eps N SNR as with a model
%            error. Kept to show that measuring h is not enough on its own.
%
%   sigma^2 is noise_floor_power of the covariance being loaded. 'mvdr' and
%   'mmse' use only the training block, so on hardware their weights exist
%   8 us into the packet and apply to that packet's data.
%
%   TRUTH BOUNDARY. The weights use only the received samples and the
%   standard's training sequence. They never read the element patterns; the
%   model array is read for the diagnostic alone.
%
%   Assumed, as in the whole OFDM study: perfect packet timing (the packet
%   starts with the first LTF sample) and no frequency offset.
%
%   Inputs:
%       ofdm              : struct from wifi_numerology.
%       mode              : 'mmse', 'mvdr' or 'hybrid'.
%       loading_factor    : diagonal loading, a multiple of the noise floor.
%                           Positive.
%       forgetting_lambda : 'mvdr' memory, as sample_covariance. In [0, 1).
%                           Unused by the other modes but still checked.
%
%   Outputs:
%       weights_fn : handle; per call returns
%           weights    : (n_el x 1) complex.
%           diagnostic : (1 x 2)
%               (1) 10 log10(1 - rho^2), rho = |h_hat' e_s| / (|h_hat| |e_s|),
%                   e_s the model's centre-frequency steering vector: the
%                   measured eps^2 between hardware and model. Units: dB.
%               (2) |h_hat|^2 / (n_el * residual power per element): the
%                   training fit's signal to everything else. Units: dB.

if ~ismember(mode, {'mmse', 'mvdr', 'hybrid'})
    error('preamble_beamformer:BadMode', ...
        'mode must be ''mmse'', ''mvdr'' or ''hybrid''; got ''%s''.', mode);
end
if ~(loading_factor > 0)
    error('preamble_beamformer:BadLoading', ...
        'loading_factor must be positive; got %g.', loading_factor);
end
if ~(forgetting_lambda >= 0 && forgetting_lambda < 1)
    error('preamble_beamformer:BadLambda', 'forgetting_lambda must be in [0, 1); got %g.', ...
        forgetting_lambda);
end

% The known training waveform, at the transmitter's unit power.
training = ofdm_modulate(repmat(ofdm.ltf_values, 1, ofdm.n_ltf_symbols), ofdm);   % (1 x 160)
n_training = numel(training);
training_energy = real(training * training');

residual_covariance = [];      % 'mvdr' state, carried between packets

weights_fn = @step;            % [MATLAB] nested-function handle keeps the state above

    function [weights, diagnostic] = step(array, ~, covariance, samples)
        if size(samples, 2) < n_training
            error('preamble_beamformer:ShortPacket', ...
                'The packet has %d samples; the L-LTF alone needs %d.', size(samples, 2), n_training);
        end
        received = samples(:, 1:n_training);
        signature = (received * training') / training_energy;
        residual  = received - signature * training;
        n_el = size(received, 1);

        switch mode
            case 'mmse'
                solve_covariance = (received * received') / n_training;
                target = (received * training') / n_training;
            case 'mvdr'
                residual_covariance = sample_covariance(residual_covariance, residual, ...
                                                        forgetting_lambda);
                solve_covariance = residual_covariance;
                target = signature;
            case 'hybrid'
                solve_covariance = covariance;
                target = signature;
        end
        loaded = solve_covariance + loading_factor * noise_floor_power(solve_covariance) * eye(n_el);
        weights = loaded \ target;
        normalisation = weights' * signature;
        if ~(abs(normalisation) > 0)
            error('preamble_beamformer:DegenerateSolve', ...
                'w'' h_hat is zero: no signal was measured in the training symbols.');
        end
        weights = weights / conj(normalisation);
        if ~all(isfinite(weights))
            error('preamble_beamformer:NonFiniteWeights', 'The loaded solve gave non-finite weights.');
        end

        % Diagnostic only: how far the measured signature is from the model's.
        model = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                                array.profile.signal_theta_deg, array.profile.signal_phi_deg);
        rho = abs(signature' * model) / (norm(signature) * norm(model));
        residual_power = sum(abs(residual(:)) .^ 2) / numel(residual);
        diagnostic = [10 * log10(max(1 - rho ^ 2, eps)), ...
                      10 * log10(norm(signature) ^ 2 / (n_el * residual_power))];
    end
end
