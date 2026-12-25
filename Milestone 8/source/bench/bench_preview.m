function run = bench_preview(cfg, model, truth, pair, loading)
% ══════════════════════════════════════════════════════════════════
% BENCH_PREVIEW
% The analytic preview of one run: each method at the steady state of its
% covariance, scored by the simulation's formulas. Milliseconds, no packets.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   run = BENCH_PREVIEW(cfg, model, truth, pair, loading)
%
%   A PREVIEW, NOT A SIMULATION (interface #10). It takes the jammer as
%   continuous (no pulse, no onset) and each covariance as its expected
%   value, with the truth's steering at every subcarrier and jammer line:
%       R_gap    = J + sigma^2 I                      (an idle gap)
%       R_packet = S + J + sigma^2 I                  (a packet)
%       S = (P_s / 52) sum_k t_s(f_k) t_s(f_k)'       (the signal over its 52 subcarriers)
%       J = sum_lines P_line t_j(f_line) t_j(f_line)'
%   Max SINR: R = (G R_gap + P R_packet) / (G + P), the whole buffer.
%   Gap MVDR: R_in = the learned samples' covariance with a perfect
%   detector: the gap, plus the head's packet samples when the configured
%   minimum idle time is longer than the gap. Its per-packet check compares
%   the two methods' expected output power per block type (gap, packet) of
%   the tail, and switches above T1 as the simulation does.
%   What it leaves out: the sample covariance's own estimation error, the
%   detector's mistakes, a pulse's timing, the time to settle; a chirp is its
%   average over a sweep, always inside the channel. Its accuracy
%   against the simulation is in the validation page.
%
%   Inputs:
%       cfg     : struct from validate_config (cfg.power: the cell's SNR, JNR).
%       model   : the clean model (what the methods know).
%       truth   : the hardware (hardware_build).
%       pair    : (1 x 4) [theta_s, phi_s, theta_j, phi_j]. Units: degrees.
%       loading : max SINR's loading. Units: noise floor.
%
%   Outputs:
%       run : bench_run's fields for one packet: methods, mer_db, sinr_db,
%             rate_mbps (1 x (m + 2)), nojam_*, jammed_share (1), info
%             (f1_switched), pair, loading, snr_port_db, jnr_port_db.

link = link_timeline(cfg, model, truth, pair, 0);          % the scenario; no packets drawn
scenario = link.scenario;
ofdm = link.ofdm;
G = link.gap_samples;
P = link.packet_samples;
n_el = model.n_elements;

% ────────────────────────── EXPECTED COVARIANCES ──────────────────

signal_bins = band_steering(truth, pair(1), pair(2), ofdm.used_bins(:).' * ofdm.subcarrier_spacing_hz);
S = (scenario.signal_power / numel(ofdm.used_bins)) * (signal_bins * signal_bins');
lines = band_steering(truth, pair(3), pair(4), scenario.jammer_line_hz);
J = (lines .* scenario.jammer_line_power) * lines';
noise = scenario.noise_power * eye(n_el);
R_gap = J + noise;
R_packet = S + J + noise;
e_s = steering(model, pair(1), pair(2));

% ────────────────────────── THE METHODS ───────────────────────────

names = {};
weights = zeros(n_el, 0);
switched = false;
w_ms = loaded_mvdr((G * R_gap + P * R_packet) / (G + P), e_s, loading);
if cfg.methods.gap_mvdr
    head = cfg.link.min_idle_samples;
    learned_gap = G;
    learned_packet = max(0, head - G);
    R_in = (learned_gap * R_gap + learned_packet * R_packet) / (learned_gap + learned_packet);
    w_gap = loaded_mvdr(R_in, e_s, cfg.advanced.gap_mvdr_loading);
    ratio_packet = real(w_gap' * R_packet * w_gap) / real(w_ms' * R_packet * w_ms);
    ratios = ratio_packet;
    if G > head
        ratios(end + 1) = real(w_gap' * R_gap * w_gap) / real(w_ms' * R_gap * w_ms);
    end
    switched = 10 * log10(max(ratios)) > cfg.advanced.f1_threshold_db;
    names{end + 1} = 'gap_mvdr';
    if switched
        weights(:, end + 1) = w_ms;
    else
        weights(:, end + 1) = w_gap;
    end
end
if cfg.methods.max_sinr
    names{end + 1} = 'max_sinr';
    weights(:, end + 1) = w_ms;
end

% ────────────────────────── SCORING ───────────────────────────────

scorer = score_prepare(truth, link);
oracle_on = oracle_weights(scenario, truth, true);
oracle_off = oracle_weights(scenario, truth, false);
plain = plain_beam(e_s);
nojam = score_packet(oracle_off, scorer, false(1, P));
scores = score_packet([weights, oracle_on, plain], scorer, true(1, P));
run = struct('methods', {[names, {'oracle', 'plain'}]}, 'mer_db', scores.mer_db, ...
    'sinr_db', scores.sinr_db, 'rate_mbps', scores.rate_mbps, 'nojam_mer_db', nojam.mer_db, ...
    'nojam_sinr_db', nojam.sinr_db, 'nojam_rate_mbps', nojam.rate_mbps, 'jammed_share', 1, ...
    'info', struct('f1_switched', switched), 'pair', pair, 'loading', loading, ...
    'snr_port_db', cfg.power.snr_port_db, 'jnr_port_db', cfg.power.jnr_port_db);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function weights = loaded_mvdr(covariance, e_s, loading)
% (R + L sigma^2 I)^-1 e_s, normalised to w' e_s = 1, as the methods.
loaded = covariance + loading * noise_floor(covariance) * eye(size(covariance, 1));
weights = loaded \ e_s;
weights = weights / conj(e_s' * weights);
if ~all(isfinite(weights))
    error('bench_preview:NonFinite', 'The preview''s weights are not finite.');
end
end
