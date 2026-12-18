function params = bench_params(cfg, pair, loading)
% ══════════════════════════════════════════════════════════════════
% BENCH_PARAMS
% What each method is told: configured quantities only.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   params = BENCH_PARAMS(cfg, pair, loading)
%
%   THE INFORMATION RULE. A method may use the buffer, the array model, the
%   buffer's framing and the configured minimum idle time. These params are
%   the rest of what it is told, all configured: the direction it listens
%   to, its memory, its loading, the detector's settings. Never the jammer's
%   direction, spectrum or gate, the simulated gap length, or any mask.
%
%   Inputs:
%       cfg     : struct from validate_config.
%       pair    : (1 x 4); only the signal direction pair(1:2) is used.
%       loading : max SINR's loading (bench_loading). Units: noise floor.
%
%   Outputs:
%       params : struct with fields gap_mvdr and max_sinr (gap_mvdr_init's
%                and max_sinr_init's params).

signal = pair(1:2);
params.max_sinr = struct('signal', signal, 'lambda', cfg.advanced.lambda, 'loading', loading);
params.gap_mvdr = struct('signal', signal, 'lambda', cfg.advanced.lambda, ...
    'min_idle_samples', cfg.link.min_idle_samples, 'block_samples', cfg.advanced.block_samples, ...
    'quiet_threshold_db', cfg.advanced.quiet_threshold_db, 'gap_loading', cfg.advanced.gap_mvdr_loading, ...
    'f1_threshold_db', cfg.advanced.f1_threshold_db, 'f1_loading', loading);
end
