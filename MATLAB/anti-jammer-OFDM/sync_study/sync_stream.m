function stream = sync_stream(design, context, job, n_packets, options)
% ══════════════════════════════════════════════════════════════════
% SYNC_STREAM
% [SYNC] One run of the shipped link as a single stretch of samples, cut at
% a random time, with the truth beside it for the scorer.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   stream = SYNC_STREAM(design, context, job, n_packets, options)
%
%   The samples are link_timeline's own, buffer after buffer. The jammer is
%   on from the first sample (the pulsed one from its random phase).
%
%   Inputs:
%       job       : one element of sync_jobs.
%       n_packets : packets to make.
%       options   : struct with fields
%           crop  : samples dropped at the start (the receiver switches on there).
%           pause : [first, count, slip]: packets first .. first + count - 1 are
%                   not transmitted (the same jammer and noise: the link run
%                   again with no signal power), and slip samples of that
%                   silence are cut out, so the packets come back at another
%                   time. [] for none.
%
%   Outputs:
%       stream : struct with fields
%           samples       : (n_el x n), all a receiver may see.
%           packet_first, packet_last : (1 x n_packets) the packets' samples
%                           (truth; NaN: not sent, or cut by the start).
%           true_ends     : every packet's last sample, a cut packet's too.
%           masks         : (n_packets x P) jammer on, per packet sample.
%           scorer, oracle_on, oracle_off : for sync_score.
%           params        : bench_params' (gap_mvdr, max_sinr).
%           model, cfg.

a = context.arrays(job.array);
pair = a.pairs(job.pair, :);
kind = design.jammers{job.jammer};
overrides = {'power.snr_port_db', job.snr, 'power.jnr_port_db', job.jnr, 'jammer.band_mhz', [], ...
             'jammer.on_us', 0, 'jammer.off_us', []};
if strcmp(kind, 'barrage')
    overrides = [overrides, {'jammer.spectrum', 'barrage', 'jammer.cw_offset_mhz', []}];
else
    overrides = [overrides, {'jammer.spectrum', 'cw', 'jammer.cw_offset_mhz', 3.28125}];
end
if strcmp(kind, 'pulsed')
    overrides = [overrides, {'jammer.period_us', design.pulse_period_us, 'jammer.duty', design.pulse_duty, ...
                             'jammer.phase_us', 'random'}];
else
    overrides = [overrides, {'jammer.period_us', [], 'jammer.duty', [], 'jammer.phase_us', []}];
end
cfg = case_config(a.path, overrides);
cfg.run.n_steps = n_packets;
seed = context.seeds(job.build);
truth = a.truths{job.build};
link = link_timeline(cfg, a.model, truth, pair, seed);
G = link.gap_samples;
P = link.packet_samples;
step_samples = G + P;
samples = complex(zeros(a.model.n_elements, n_packets * step_samples));
masks = false(n_packets, P);
silent = false(1, n_packets);
if ~isempty(options.pause)
    silent(options.pause(1) + (0:options.pause(2) - 1)) = true;
    quiet_cfg = cfg;
    quiet_cfg.power.snr_port_db = -300;                  % the same draws, no signal
    quiet_link = link_timeline(quiet_cfg, a.model, truth, pair, seed);
end
for k = 1:n_packets
    step = link.next();
    if ~isempty(options.pause)
        quiet_step = quiet_link.next();
        if silent(k)
            step = quiet_step;
        end
    end
    samples(:, (k - 1) * step_samples + (1:step_samples)) = step.buffer;
    masks(k, :) = step.packet_mask;
end
first = (0:n_packets - 1) * step_samples + G + 1;
keep = true(1, size(samples, 2));
keep(1:options.crop) = false;
if ~isempty(options.pause)
    cut_from = first(options.pause(1)) + P;              % inside the silence
    keep(cut_from + (0:options.pause(3) - 1)) = false;
end
position = cumsum(keep);
whole = keep(first) & ~silent;                           % a cut packet is not counted
packet_first = nan(1, n_packets);
packet_first(whole) = position(first(whole));

ended = keep(first + P - 1) & ~silent;                     % a cut packet still has an end

scorer = score_prepare(truth, link);
stream = struct('samples', samples(:, keep), 'packet_first', packet_first, ...
    'packet_last', packet_first + P - 1, 'true_ends', position(first(ended) + P - 1), 'masks', masks, 'scorer', scorer, ...
    'oracle_on', oracle_weights(link.scenario, truth, true), ...
    'oracle_off', oracle_weights(link.scenario, truth, false), ...
    'params', bench_params(cfg, pair, a.loading(job.pair)), 'model', a.model, 'cfg', cfg, ...
    'gap_samples', G, 'packet_samples', P, 'step_samples', step_samples);
end
