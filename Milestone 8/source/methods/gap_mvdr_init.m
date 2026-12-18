function state = gap_mvdr_init(model, params)
% ══════════════════════════════════════════════════════════════════
% GAP_MVDR_INIT
% A gap MVDR beamformer with no memory yet: it starts on the plain beam.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   state = GAP_MVDR_INIT(model, params)
%
%   See gap_mvdr_step for the method.
%
%   Inputs:
%       model  : struct from array_load (what the receiver knows).
%       params : struct with fields (no defaults)
%           signal             : [theta, phi]. Units: degrees.
%           lambda             : forgetting factor in [0, 1).
%           min_idle_samples   : the link's configured minimum idle time, a
%                                positive multiple of block_samples. Units: samples.
%           block_samples      : the detector's block. Units: samples.
%           quiet_threshold_db : a block is quiet within this of the quietest. Units: dB.
%           gap_loading        : L_gap > 0. Units: noise floor.
%           f1_threshold_db    : T1, the per-packet check's threshold. Units: dB.
%           f1_loading         : max SINR's loading inside the check. Units: noise floor.
%
%   Outputs:
%       state : struct with fields steering, interference ([]: R_in),
%               previous (the last gap weights; the plain beam to start),
%               check (a max_sinr state, for F1).

required = {'signal', 'lambda', 'min_idle_samples', 'block_samples', 'quiet_threshold_db', ...
            'gap_loading', 'f1_threshold_db', 'f1_loading'};
missing = required(~isfield(params, required));
if ~isempty(missing)
    error('gap_mvdr_init:Params', 'params.%s is required.', missing{1});
end
if ~(params.block_samples >= 1 && params.block_samples == round(params.block_samples))
    error('gap_mvdr_init:Block', 'params.block_samples must be a positive integer.');
end
if ~(params.min_idle_samples > 0 && mod(params.min_idle_samples, params.block_samples) == 0)
    error('gap_mvdr_init:MinIdle', ['params.min_idle_samples must be a positive multiple of the ' ...
          'block (%d samples); got %g. A continuous link (no idle time) cannot run gap MVDR.'], ...
          params.block_samples, params.min_idle_samples);
end
if ~(isfinite(params.quiet_threshold_db) && params.quiet_threshold_db > 0)
    error('gap_mvdr_init:Quiet', 'params.quiet_threshold_db must be positive.');
end
if ~(isfinite(params.gap_loading) && params.gap_loading > 0)
    error('gap_mvdr_init:Loading', 'params.gap_loading must be positive.');
end
if ~(isscalar(params.f1_threshold_db) && isreal(params.f1_threshold_db) && ~isnan(params.f1_threshold_db))
    error('gap_mvdr_init:F1', 'params.f1_threshold_db must be a real number (Inf: never switch).');
end

check = max_sinr_init(model, struct('signal', params.signal, 'lambda', params.lambda, ...
                                    'loading', params.f1_loading));
signal_steering = check.steering;
state = struct('steering', signal_steering, 'interference', [], ...
               'previous', plain_beam(signal_steering), 'check', check);
end
