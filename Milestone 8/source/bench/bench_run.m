function run = bench_run(cfg, model, truth, pair, seed, loading)
% ══════════════════════════════════════════════════════════════════
% BENCH_RUN
% One run: one pair of directions, one seed with its hardware build, one
% SNR and JNR. Every packet, every method, scored.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   run = BENCH_RUN(cfg, model, truth, pair, seed, loading)
%
%   THE LOOP. Per packet: the link's next step; each enabled method gets
%   the buffer, the model, its params and its own state, and nothing else
%   (bench_params: the information rule); then the weights are scored on
%   the truth (score_packet), with
%     - the oracle: the jammer-on optimum on a packet the jammer touches,
%       the jammer-off optimum on one it misses (a chirp: the packet's own);
%     - the plain beam toward the signal (no nulling);
%     - the no-jammer reference: the jammer-off oracle scored without the
%       jammer, once per run.
%
%   Inputs:
%       cfg     : struct from validate_config; cfg.power holds this run's
%                 SNR and JNR.
%       model   : the clean model (array_load), what the methods know.
%       truth   : the hardware (hardware_build), what the samples come from.
%       pair    : (1 x 4) [theta_s, phi_s, theta_j, phi_j]. Units: degrees.
%       seed    : the run's seed.
%       loading : max SINR's loading (bench_loading). Units: noise floor.
%
%   Outputs:
%       run : struct with fields
%           methods        : 1 x (m + 2) cell, the enabled methods, 'oracle', 'plain'.
%           mer_db, sinr_db, rate_mbps : (n_steps x (m + 2)), every packet.
%           nojam_mer_db, nojam_sinr_db, nojam_rate_mbps : the no-jammer reference.
%           jammed_share   : (n_steps x 1) share of the packet with the jammer on.
%           gap_jammed_share : (n_steps x 1) the same for the gap before it.
%           info           : gap MVDR's per packet (empty if not run): quiet
%                            (n_steps x n_blocks), suspicious, f1_ratio_db,
%                            f1_switched (n_steps x 1).
%           weights        : (n_el x n_steps x m).
%           oracle_weights : (n_el x n_steps) the oracle scored on each packet.
%           seed, pair, loading, phase_samples, snr_port_db, jnr_port_db.

% ────────────────────────── SETUP ─────────────────────────────────

link = link_timeline(cfg, model, truth, pair, seed);
params = bench_params(cfg, pair, loading);
names = {};
if cfg.methods.gap_mvdr
    names{end + 1} = 'gap_mvdr';
    gap_state = gap_mvdr_init(model, params.gap_mvdr);
end
if cfg.methods.max_sinr
    names{end + 1} = 'max_sinr';
    sinr_state = max_sinr_init(model, params.max_sinr);
end
m = numel(names);
n = link.n_steps;
n_el = model.n_elements;
weights = complex(nan(n_el, n, m));
jammed = zeros(n, 1);
gap_jammed = zeros(n, 1);
masks = false(n, link.packet_samples);
n_blocks = floor((link.gap_samples + link.packet_samples) / cfg.advanced.block_samples);
info = struct('quiet', false(n, n_blocks), 'suspicious', false(n, 1), 'f1_ratio_db', nan(n, 1), ...
              'f1_switched', false(n, 1));

% ────────────────────────── THE LOOP ──────────────────────────────

for k = 1:n
    step = link.next();
    buffer = step.buffer;                     % the only thing a method sees of the link
    column = 0;
    if cfg.methods.gap_mvdr
        column = column + 1;
        [weights(:, k, column), gap_state, gap_info] = gap_mvdr_step(gap_state, buffer, model, params.gap_mvdr);
        info.quiet(k, :) = gap_info.quiet;
        info.suspicious(k) = gap_info.suspicious;
        info.f1_ratio_db(k) = gap_info.f1_ratio_db;
        info.f1_switched(k) = gap_info.f1_switched;
    end
    if cfg.methods.max_sinr
        column = column + 1;
        [weights(:, k, column), sinr_state] = max_sinr_step(sinr_state, buffer, model, params.max_sinr);
    end
    masks(k, :) = step.packet_mask;
    jammed(k) = mean(step.packet_mask);
    if link.gap_samples > 0
        gap_jammed(k) = mean(step.gap_mask);
    end
end
if ~all(isfinite(weights(:)))
    error('bench_run:NonFinite', 'A method gave non-finite weights.');
end
if ~cfg.methods.gap_mvdr
    info = [];
end

% ────────────────────────── SCORING ───────────────────────────────

scorer = score_prepare(truth, link);
oracle_on = oracle_weights(link.scenario, truth, true);
oracle_off = oracle_weights(link.scenario, truth, false);
plain = plain_beam(steering(model, pair(1), pair(2)));
nojam = score_packet(oracle_off, scorer, false(1, link.packet_samples));
mer = zeros(n, m + 2);
sinr = zeros(n, m + 2);
rate = zeros(n, m + 2);
oracles = complex(zeros(n_el, n));
for k = 1:n
    jammer = [];
    if ~isempty(link.packet_jammer)
        jammer = link.packet_jammer(k);                      % a chirp: this packet's own samples
    end
    if ~any(masks(k, :))
        oracles(:, k) = oracle_off;
    elseif isempty(jammer)
        oracles(:, k) = oracle_on;
    else
        oracles(:, k) = oracle_weights(link.scenario, truth, true, jammer);
    end
    scores = score_packet([reshape(weights(:, k, :), n_el, m), oracles(:, k), plain], scorer, masks(k, :), jammer);
    mer(k, :) = scores.mer_db;
    sinr(k, :) = scores.sinr_db;
    rate(k, :) = scores.rate_mbps;
end

run = struct('methods', {[names, {'oracle', 'plain'}]}, 'mer_db', mer, 'sinr_db', sinr, ...
    'rate_mbps', rate, 'nojam_mer_db', nojam.mer_db, 'nojam_sinr_db', nojam.sinr_db, ...
    'nojam_rate_mbps', nojam.rate_mbps, 'jammed_share', jammed, 'gap_jammed_share', gap_jammed, ...
    'info', info, 'weights', weights, 'oracle_weights', oracles, 'seed', seed, ...
    'pair', pair, 'loading', loading, ...
    'phase_samples', link.phase_samples, 'snr_port_db', cfg.power.snr_port_db, ...
    'jnr_port_db', cfg.power.jnr_port_db);
end
