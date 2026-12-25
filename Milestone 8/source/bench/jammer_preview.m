function [picture, span] = jammer_preview(cfg)
% ══════════════════════════════════════════════════════════════════
% JAMMER_PREVIEW
% The configured jammer's spectrogram before any run: Setup's picture of
% what a run will transmit.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [picture, span] = JAMMER_PREVIEW(cfg)
%
%   The simulator's own link (link_timeline) received by one ideal isotropic
%   element, so no array is read: the jammer's part of the first seed's run,
%   from the packet it switches on in. One packet with its gap, or longer to
%   hold two pulse periods or three sweeps (at most MAX_STEPS packets, and
%   never past the end of the run).
%
%   Inputs:
%       cfg : struct from validate_config.
%
%   Outputs:
%       picture : struct from spectrogram_db.
%       span    : struct with fields first_step, n_steps, step_us, gap_us,
%                 length_us, is_silent (no jammer in it).

MAX_STEPS = 100;

L = cfg.link.step_samples;
wanted = 1;
if isfinite(cfg.jammer.period_samples)
    wanted = max(wanted, ceil(2 * cfg.jammer.period_samples / L));
end
if isfinite(cfg.jammer.chirp_period_samples)
    wanted = max(wanted, ceil(3 * cfg.jammer.chirp_period_samples / L));
end
first = min(floor(cfg.jammer.window_samples(1) / L), cfg.run.n_steps - 1);      % packets before it
n_steps = min([wanted, MAX_STEPS, cfg.run.n_steps - first]);

% Skip the packets before the switch-on: the same clock, moved by whole packets.
cfg.jammer.window_samples = cfg.jammer.window_samples - first * L;
cfg.jammer.phase_samples = cfg.jammer.phase_samples - first * L;
cfg.run.n_steps = n_steps;

element = struct('n_elements', 1, 'theta_deg', [0; 90; 180], 'phi_deg', [0; 180; 360], ...
    'element_patterns', ones(1, 3, 3), 'band', 'linear', 'phase_centres_wavelengths', [0, 0, 0], ...
    'carrier_hz', cfg.carrier_hz);
signals = replay_signals(cfg, element, element, [0, 0, 90, 0], cfg.run.seeds(1), [], n_steps);
if n_steps * L <= 4 * 2080                              % up to four Wi-Fi packets: every sweep and pulse apart
    picture = spectrogram_db(signals.jammer, signals.sample_rate_hz, 'fine');
else
    picture = spectrogram_db(signals.jammer, signals.sample_rate_hz, 'coarse');
end
span = struct('first_step', first + 1, 'n_steps', n_steps, 'step_us', L / cfg.link.samples_per_us, ...
    'gap_us', cfg.link.gap_samples / cfg.link.samples_per_us, ...
    'length_us', n_steps * L / cfg.link.samples_per_us, 'is_silent', ~any(signals.jammer));
end
