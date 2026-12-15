function scenario = make_hop_scenario(base_scenario, spec, ofdm, forgetting_lambda)
% ══════════════════════════════════════════════════════════════════
% MAKE_HOP_SCENARIO
% A jammer that switches on at one angle, off, and back on at a NEW angle. [C4]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   scenario = MAKE_HOP_SCENARIO(base_scenario, spec, ofdm, forgetting_lambda)
%
%   Takes a STEADY CW scenario (make_scenario 'steady' + make_ofdm_scenario)
%   whose jammer sits at the FIRST hop's angle. Signal, noise, tone and guards
%   are kept. The jammer's time and angle behaviour is replaced by
%
%       off pre_steps | on at theta_1 for on_steps | off off_steps |
%       on at theta_2 for on_steps | off off_steps | ... | on at theta_n
%
%   off_steps = 0 is an instant relocation. One step is one Wi-Fi packet.
%
%   ANGLES. theta_1 is the base scenario's jammer angle. Each later angle is
%   drawn uniformly from spec.candidate_deg (the in-scope jammer angles for
%   this signal, computed by the caller) among those at least
%   spec.min_hop_deg from the previous angle, so the old null does not cover
%   the new jammer. The draw uses its own stream (spec.hop_seed); the packet
%   stream is untouched.
%
%   POWER. The jammer-to-noise ratio is held at the element PORT on every hop
%   (point 1's convention): the isotropic power is rescaled by
%   10^((gain(theta_1) - gain(theta_k)) / 10), with gain the mean port gain in
%   dBi (spec.candidate_gain_db). make_ofdm_scenario's single jammer_power
%   cannot change with time, so the per-step power is returned as
%   jammer_power_step; scenario_at_step builds the struct a step-level
%   function (simulator, scorer, oracle) must be given.
%
%   RUN LENGTH IS DERIVED (trap 2): n_hops >= 8, pre_steps >= three
%   covariance horizons (the classifier window).
%
%   Inputs:
%       base_scenario     : steady CW scenario, jammer at theta_1. TRUTH.
%       spec              : struct, every field required:
%           pre_steps         : jammer-off packets before hop 1.
%           on_steps          : packets per hop.
%           off_steps         : packets off between hops (0 = relocation).
%           n_hops            : hops per run (>= 8).
%           min_hop_deg       : minimum change of angle between hops. Units: deg.
%           candidate_deg     : (1 x n_c) in-scope jammer elevations. Units: deg.
%           candidate_gain_db : (1 x n_c) mean port gain toward each. Units: dBi.
%           hop_seed          : seed of the angle draw.
%       ofdm              : struct from wifi_numerology.
%       forgetting_lambda : covariance memory factor the run will use.
%
%   Outputs:
%       scenario : base_scenario with n_steps, jammer_theta_deg, jammer_phi_deg,
%                  jammer_on replaced, plus
%           jammer_power_step : (n_steps x 1) isotropic jammer power per step.
%           hop_index         : (n_steps x 1) hop a step belongs to, 0 if off.
%           hop_start         : (n_hops x 1) first step of each hop.
%           hop_theta_deg     : (n_hops x 1) jammer elevation of each hop.
%           hop_spec          : spec.
%           step_seconds      : one packet. Units: s.

MIN_HOPS = 8;

required = {'pre_steps', 'on_steps', 'off_steps', 'n_hops', 'min_hop_deg', ...
            'candidate_deg', 'candidate_gain_db', 'hop_seed'};
for k = 1:numel(required)
    if ~isfield(spec, required{k}) || isempty(spec.(required{k}))
        error('make_hop_scenario:MissingField', 'spec.%s is required.', required{k});
    end
end
if ~strcmp(base_scenario.behaviour, 'steady') || ~strcmp(base_scenario.jammer_type, 'cw')
    error('make_hop_scenario:Base', 'The base scenario must be a steady CW scenario.');
end
horizon = round(1 / (1 - forgetting_lambda));
if spec.pre_steps < 3 * horizon
    error('make_hop_scenario:ShortSettle', ...
        'pre_steps = %d is shorter than three covariance horizons (%d).', spec.pre_steps, 3 * horizon);
end
if spec.n_hops < MIN_HOPS
    error('make_hop_scenario:FewHops', ...
        'n_hops = %d; per-hop statistics need at least %d (trap 2).', spec.n_hops, MIN_HOPS);
end
if numel(spec.candidate_deg) ~= numel(spec.candidate_gain_db)
    error('make_hop_scenario:Candidates', 'candidate_deg and candidate_gain_db differ in length.');
end

% ────────────────────────── THE ANGLES ────────────────────────────

stream = RandStream('mt19937ar', 'Seed', spec.hop_seed);
first_deg = base_scenario.jammer_theta_deg(1);
[~, first_index] = min(abs(spec.candidate_deg - first_deg));
if abs(spec.candidate_deg(first_index) - first_deg) > 1e-9
    error('make_hop_scenario:FirstAngle', ...
        'The base jammer angle %g deg is not among the in-scope candidates.', first_deg);
end
hop_theta_deg = zeros(spec.n_hops, 1);
hop_gain_db   = zeros(spec.n_hops, 1);
hop_theta_deg(1) = first_deg;
hop_gain_db(1)   = spec.candidate_gain_db(first_index);
for h = 2:spec.n_hops
    allowed = find(abs(spec.candidate_deg - hop_theta_deg(h - 1)) >= spec.min_hop_deg);
    if isempty(allowed)
        error('make_hop_scenario:NoHop', 'No in-scope angle is %g deg from %g deg.', ...
              spec.min_hop_deg, hop_theta_deg(h - 1));
    end
    pick = allowed(randi(stream, numel(allowed)));
    hop_theta_deg(h) = spec.candidate_deg(pick);
    hop_gain_db(h)   = spec.candidate_gain_db(pick);
end

% ────────────────────────── THE TIMELINE ──────────────────────────

period  = spec.on_steps + spec.off_steps;
n_steps = spec.pre_steps + (spec.n_hops - 1) * period + spec.on_steps;
hop_start = spec.pre_steps + 1 + (0:spec.n_hops - 1).' * period;

hop_index = zeros(n_steps, 1);
for h = 1:spec.n_hops
    hop_index(hop_start(h):hop_start(h) + spec.on_steps - 1) = h;
end
jammer_on = hop_index > 0;

% Angle and power per step; off steps keep the last hop's values (unused).
current = max(1, cummax_hop(hop_index));
theta_step = hop_theta_deg(current);
power_step = base_scenario.jammer_power * 10 .^ ((hop_gain_db(1) - hop_gain_db(current)) / 10);

scenario = base_scenario;
scenario.n_steps           = n_steps;
scenario.jammer_theta_deg  = theta_step(:);
scenario.jammer_phi_deg    = repmat(base_scenario.jammer_phi_deg(1), n_steps, 1);
scenario.jammer_on         = jammer_on;
scenario.jammer_gate       = [];
scenario.jammer_power_step = power_step(:);
scenario.hop_index         = hop_index;
scenario.hop_start         = hop_start;
scenario.hop_theta_deg     = hop_theta_deg;
scenario.hop_spec          = spec;
scenario.step_seconds      = ofdm.packet_length / ofdm.sample_rate_hz;
scenario.behaviour         = 'hop';
end


% ────────────────────────── HELPERS ───────────────────────────────

function current = cummax_hop(hop_index)
% The most recent hop started at or before each step.
current = zeros(size(hop_index));
last = 0;
for t = 1:numel(hop_index)
    last = max(last, hop_index(t));
    current(t) = last;
end
end
