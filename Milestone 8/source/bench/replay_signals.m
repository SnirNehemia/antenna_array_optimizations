function signals = replay_signals(cfg, model, truth, pair, seed, weights, n_steps)
% ══════════════════════════════════════════════════════════════════
% REPLAY_SIGNALS
% The samples of one run again: the jammer alone and everything received
% at element 1, and the array's output after each method.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   signals = REPLAY_SIGNALS(cfg, model, truth, pair, seed, weights, n_steps)
%
%   A run keeps its weights and scores, not its samples. The link's random
%   streams depend on the seed only, so building the link again with the
%   run's configuration, hardware and seed gives the run's samples to the
%   bit: what the spectrogram shows is what the methods received, not a
%   drawing of the settings.
%
%   Inputs:
%       cfg     : struct from validate_config, the run's (its result.config).
%       model   : the clean model (array_load) the run used.
%       truth   : the run's hardware (hardware_build), or the model if clean.
%       pair    : (1 x 4) [theta_s, phi_s, theta_j, phi_j]. Units: degrees.
%       seed    : the run's seed.
%       weights : (n_el x n_steps x n_outputs) complex, each packet's weights w
%                 (the output is w' x), or [] for no outputs.
%       n_steps : how many packets to replay, from the first.
%
%   Outputs:
%       signals : struct with fields
%           jammer   : (1 x N) the jammer alone at element 1.
%           received : (1 x N) signal + jammer + noise at element 1.
%           outputs  : (n_outputs x N) w' x / ||w||: the noise's power is 1 in
%                      each, as at the element.
%           step_samples, gap_samples, sample_rate_hz : the link's clock.
%         N = n_steps x step_samples; single precision; noise power 1.

n_outputs = size(weights, 3) * ~isempty(weights);
L = cfg.link.step_samples;
link = link_timeline(cfg, model, truth, pair, seed);
jammer = complex(zeros(1, n_steps * L, 'single'));
received = jammer;
outputs = complex(zeros(n_outputs, n_steps * L, 'single'));
for k = 1:n_steps
    step = link.next();
    at = (k - 1) * L + (1:L);
    jammer(at) = step.jammer(1, :);
    received(at) = step.buffer(1, :);
    for c = 1:n_outputs
        w = weights(:, k, c);
        outputs(c, at) = w' * step.buffer / norm(w);
    end
end
signals = struct('jammer', jammer, 'received', received, 'outputs', outputs, 'step_samples', L, ...
                 'gap_samples', cfg.link.gap_samples, 'sample_rate_hz', cfg.link.sample_rate_hz);
end
