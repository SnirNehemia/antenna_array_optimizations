function results = run_scheduled_loop(array, scenario, ofdm, settings, truth_array)
% ══════════════════════════════════════════════════════════════════
% RUN_SCHEDULED_LOOP
% The delivered loop with a scheduler that decides WHEN the jammer angle is
% re-tested, and whether a trigger clears the memory. [C4]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   results = RUN_SCHEDULED_LOOP(array, scenario, ofdm, settings)
%   results = RUN_SCHEDULED_LOOP(..., truth_array)
%
%   THE ALGORITHMS ARE UNTOUCHED: sample_covariance, detect_jammer,
%   detect_and_null, frequency_aware_null and max_sinr_weights, called as in
%   run_ofdm_closed_loop. What changes is the loop around them. Every arm
%   sees the SAME packets (they do not depend on the weights), so the arms are
%   paired by construction and one packet set serves all of them.
%
%   A "UNIT" is one receiver's memory: a covariance, a detector history, the
%   last jammer state, and a schedule. Its outputs are the methods that read
%   it. A scan is one detect_jammer call (MUSIC on the full grid, the cost the
%   scheduler exists to ration); detect & null and fix 1 form new weights only
%   on a scan and hold them otherwise. Max SINR needs no scan and re-solves
%   every packet.
%
%     every      : scan every packet -- the delivered loop. Outputs d&n, fix 1,
%                  max SINR at every loading. Reproduces run_ofdm_closed_loop.
%     periodic T : scan on packets 1, 1+T, 1+2T, ... Outputs d&n, fix 1.
%     trigger    : scan only during a burst of burst_steps packets that a
%                  trigger opens. One output each, because the trigger reads
%                  that output's own weights:
%
%                    jump_db = 10 log10( w' R_t w / w' R_{t-1} w )
%
%                  with w the weights in use (formed up to packet t-1) and
%                  R_t this packet's block covariance ('power', the arm the
%                  user chose). It is BLIND when the wanted signal dominates
%                  the output: 0.4-1.9 dB at J20 hop edges (measured
%                  2026-12-02). So a second statistic runs as its own arms:
%
%                    jump_db = 10 log10 lambda_max( R_mem^-1/2 R_t R_mem^-1/2 )
%
%                  ('innovation'), R_mem the unit's memory before this packet:
%                  what it has seen whitens to ~1, a new source does not.
%                  jump_db > threshold fires; drops never do (that
%                  would be null release, closed). No re-trigger inside a
%                  burst (refractory = burst_steps).
%
%                  on_trigger, cumulative:
%                    burst   : open the scan burst only.
%                    reset   : + clear the detector history, so the
%                              classifier's 3-horizon median forgets the old
%                              angle.
%                    flush   : + reset, and R <- this packet's block.
%                    lambda  : + reset, and lambda = temp_lambda for
%                              temp_steps packets.
%                  For max SINR (no scan, no history) only flush and lambda
%                  differ from 'every'; burst and reset are not built for it.
%
%   THE CLASSIFIER'S WINDOW counts calls, not packets: detect_jammer is passed
%   the same horizon as always, so its median runs over the last
%   3 x horizon SCANS. On a periodic unit that is 3 x horizon x T packets --
%   part of what a slower schedule costs, and reported as such.
%
%   SCORING, per packet and output, at both latencies of point 3:
%     same : weights formed from packet t, applied to t (buffered receiver);
%     next : weights formed up to packet t-1, applied to t (causal hardware).
%   Ideal-channel MER of the ungated tone (cw_mer_batch_db), and the
%   one-weight wideband oracle per hop, both on the truth.
%
%   Inputs:
%       array    : make_array + add_wideband_geometry (+ add_sweep_patterns);
%                  profile set for this signal. The MODEL the algorithms
%                  use; also the truth unless truth_array is given.
%       scenario : from make_hop_scenario. TRUTH: simulator and scorers only.
%       ofdm     : from wifi_numerology.
%       settings : struct, every field required:
%           forgetting_lambda : 0.9 delivered.
%           horizon_steps     : 1/(1 - lambda).
%           loadings          : (1 x n_L) max SINR loading factors.
%           periods           : (1 x n_T) periodic scan periods. Units: packets.
%           statistics        : cell, trigger statistics to run, of
%                               {'power', 'innovation'} (see TRIGGER).
%           thresholds_db     : (1 x n_X) trigger thresholds. Units: dB.
%           burst_steps       : scans opened by a trigger. Units: packets.
%           temp_lambda       : forgetting factor while 'lambda' is active.
%           temp_steps        : how long it is active. Units: packets.
%           actions           : cell, trigger actions to build, of
%                               {'burst', 'reset', 'flush', 'lambda'}.
%       truth_array : OPTIONAL, the hardware the packets come from
%                  (perturb_array_patterns of array, profile set), as
%                  run_ofdm_closed_loop's truth_array. Packets, the scorer,
%                  the jammer response and the oracles use it; the
%                  algorithms keep array. Default: array (clean hardware).
%
%   Outputs:
%       results : struct with fields
%           outputs   : struct array, one per scored output: name, method
%                       ('detect_and_null' | 'frequency_aware_null' |
%                       'max_sinr'), schedule, period, threshold_db,
%                       on_trigger, loading, unit (index into units).
%           units     : struct array: name, schedule, n_scans,
%                       scan_steps (n_steps x 1 logical),
%                       trigger_steps (n_steps x 1 logical).
%           mer_same  : (n_steps x n_out) single. Units: dB.
%           mer_next  : (n_steps x n_out) single. Units: dB.
%           mer_quiescent : (n_steps x 1) single, the plain beam.
%           mer_oracle    : (n_steps x 1) single, one-weight wideband oracle.
%           jump_db   : (n_steps x n_units) single, the trigger statistic each
%                       trigger unit saw (NaN elsewhere).
%           music_theta_deg : (n_steps x 1) the 'every' unit's raw estimate.
%           seconds   : wall time per part: [simulate, scan, weights, score].

required = {'forgetting_lambda', 'horizon_steps', 'loadings', 'periods', 'statistics', 'thresholds_db', ...
            'burst_steps', 'temp_lambda', 'temp_steps', 'actions'};
for k = 1:numel(required)
    if ~isfield(settings, required{k}) || isempty(settings.(required{k}))
        error('run_scheduled_loop:MissingSetting', 'settings.%s is required.', required{k});
    end
end

if nargin < 5 || isempty(truth_array)
    truth_array = array;
end

n_steps = scenario.n_steps;
signal_centre = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                                array.profile.signal_theta_deg, array.profile.signal_phi_deg);
quiescent = quiescent_weights(signal_centre);

[units, outputs] = build_units(settings, quiescent);
n_units = numel(units);
n_out   = numel(outputs);
for u = 1:n_units
    units(u).scan_steps    = false(n_steps, 1);
    units(u).trigger_steps = false(n_steps, 1);
end

scorer = cw_mer_batch_db('prepare', truth_array, scenario, ofdm);
mer_same = zeros(n_steps, n_out, 'single');
mer_next = zeros(n_steps, n_out, 'single');
mer_quiescent = zeros(n_steps, 1, 'single');
mer_oracle    = zeros(n_steps, 1, 'single');
jump_db       = nan(n_steps, n_units, 'single');
music_theta   = nan(n_steps, 1);
timing        = zeros(1, 4);

oracle_cache = struct('hop', -1, 'weights', []);
silent_oracle = [];
previous_block = [];
previous_weights = repmat(quiescent, 1, n_out);       % what 'next' applies on packet 1

for t = 1:n_steps
    step_scenario = scenario_at_step(scenario, t);

    clock = tic;
    packet = simulate_ofdm_packet(step_scenario, t, truth_array, ofdm);
    samples = packet.samples;
    block = (samples * samples') / size(samples, 2);
    timing(1) = timing(1) + toc(clock);

    for u = 1:n_units
        unit = units(u);
        triggered = false;

        % ── the trigger reads the weights in use, on this packet vs the last ──
        if strcmp(unit.schedule, 'trigger') && ~isempty(previous_block)
            if strcmp(unit.statistic, 'power')
                w = unit.weights{1};
                jump = 10 * log10(real(w' * block * w) / real(w' * previous_block * w));
            else
                % Whitened innovation: what is new in this packet against
                % this unit's own memory (signal, old jammer and noise all
                % whiten to ~1; a source the memory has not seen does not).
                factor = chol(unit.covariance);
                whitened = (factor' \ block) / factor;
                jump = 10 * log10(max(real(eig((whitened + whitened') / 2))));
            end
            jump_db(t, u) = jump;
            if unit.refractory == 0 && jump > unit.threshold_db
                triggered = true;
                unit.trigger_steps(t) = true;
                unit.refractory = settings.burst_steps;
                unit.burst_left = settings.burst_steps * unit.scans;
                if ~strcmp(unit.on_trigger, 'burst')
                    unit.history = [];
                end
                if strcmp(unit.on_trigger, 'lambda')
                    unit.temp_left = settings.temp_steps;
                end
            end
        end

        % ── the memory ──
        if triggered && strcmp(unit.on_trigger, 'flush')
            unit.covariance = sample_covariance([], samples, settings.forgetting_lambda);
        else
            lambda = settings.forgetting_lambda;
            if unit.temp_left > 0
                lambda = settings.temp_lambda;
                unit.temp_left = unit.temp_left - 1;
            end
            unit.covariance = sample_covariance(unit.covariance, samples, lambda);
        end

        % ── is the angle re-tested on this packet? ──
        switch unit.schedule
            case 'every'
                scan = true;
            case 'periodic'
                scan = mod(t - 1, unit.period) == 0;
            case 'trigger'
                scan = unit.burst_left > 0;
                unit.burst_left = max(0, unit.burst_left - 1);
        end
        unit.refractory = max(0, unit.refractory - 1);

        clock = tic;
        if scan && unit.scans
            [unit.state, unit.history] = detect_jammer(unit.covariance, unit.history, array, ...
                                                       settings.horizon_steps);
            unit.n_scans = unit.n_scans + 1;
            unit.scan_steps(t) = true;
            if u == 1
                music_theta(t) = unit.state.measured_theta_deg;
            end
        end
        timing(2) = timing(2) + toc(clock);

        % ── the weights ──
        clock = tic;
        for k = 1:numel(unit.methods)
            switch unit.methods{k}
                case 'detect_and_null'
                    if scan
                        unit.weights{k} = detect_and_null(array, unit.state);
                    end
                case 'frequency_aware_null'
                    if scan
                        unit.weights{k} = frequency_aware_null(array, unit.state, ...
                                                               unit.covariance, samples, ofdm);
                    end
                case 'max_sinr'
                    unit.weights{k} = max_sinr_weights(unit.covariance, array, unit.loadings(k));
            end
        end
        timing(3) = timing(3) + toc(clock);
        units(u) = unit;
    end

    % ── scoring against the truth ──
    clock = tic;
    current = zeros(array.n_elements, n_out);
    for o = 1:n_out
        current(:, o) = units(outputs(o).unit).weights{outputs(o).slot};
    end
    if scenario.jammer_on(t)
        jammer_power = step_scenario.jammer_power;
        jammer_response = wideband_steering(truth_array, scenario.jammer_theta_deg(t), ...
                                            scenario.jammer_phi_deg(t), scenario.jammer_spec_hz);
        if oracle_cache.hop ~= scenario.hop_index(t)
            oracle_cache.hop = scenario.hop_index(t);
            oracle_cache.weights = wideband_oracles(step_scenario, t, truth_array, ofdm);
        end
        oracle = oracle_cache.weights;
    else
        jammer_power = 0;
        jammer_response = [];
        if isempty(silent_oracle)
            silent_oracle = wideband_oracles(step_scenario, t, truth_array, ofdm);
        end
        oracle = silent_oracle;
    end
    scored = cw_mer_batch_db([current, previous_weights, quiescent, oracle], scorer, ...
                             jammer_power, jammer_response);
    mer_same(t, :) = scored(1:n_out);
    mer_next(t, :) = scored(n_out + (1:n_out));
    mer_quiescent(t) = scored(end - 1);
    mer_oracle(t)    = scored(end);
    timing(4) = timing(4) + toc(clock);

    previous_weights = current;
    previous_block = block;
end

% Trap 1: a run that completes is not a run that worked.
if ~all(isfinite(mer_same(:))) || ~all(isfinite(mer_next(:))) || ~all(isfinite(mer_oracle))
    error('run_scheduled_loop:NonFinite', 'Non-finite MER: the failure mode that looks like success.');
end

unit_summary = struct('name', {units.name}, 'schedule', {units.schedule}, ...
                      'n_scans', {units.n_scans}, 'scan_steps', {units.scan_steps}, ...
                      'trigger_steps', {units.trigger_steps});
results = struct('outputs', outputs, 'units', unit_summary, 'mer_same', mer_same, ...
                 'mer_next', mer_next, 'mer_quiescent', mer_quiescent, 'mer_oracle', mer_oracle, ...
                 'jump_db', jump_db, 'music_theta_deg', music_theta, 'seconds', timing);
results.outputs = outputs;
results.units = unit_summary;
end


% ────────────────────────── HELPERS ───────────────────────────────

function [units, outputs] = build_units(settings, quiescent)
% The arms of the study, as units (memories) and outputs (scored weights).
template = struct('name', '', 'schedule', '', 'statistic', '', 'period', NaN, 'threshold_db', NaN, ...
    'on_trigger', '', 'scans', true, 'methods', {{}}, 'loadings', [], 'weights', {{}}, ...
    'covariance', [], 'history', [], 'state', [], 'n_scans', 0, ...
    'scan_steps', false(0, 1), 'trigger_steps', false(0, 1), ...
    'burst_left', 0, 'refractory', 0, 'temp_left', 0);
units = template([]);
outputs = struct('name', {}, 'method', {}, 'schedule', {}, 'statistic', {}, 'period', {}, 'threshold_db', {}, ...
                 'on_trigger', {}, 'loading', {}, 'unit', {}, 'slot', {});

n_L = numel(settings.loadings);
% every: the delivered loop.
unit = template;
unit.name = 'every';
unit.schedule = 'every';
unit.methods = [{'detect_and_null', 'frequency_aware_null'}, repmat({'max_sinr'}, 1, n_L)];
unit.loadings = [NaN, NaN, settings.loadings];
[units, outputs] = add_unit(units, outputs, unit, quiescent);

for T = settings.periods
    unit = template;
    unit.name = sprintf('periodic_%d', T);
    unit.schedule = 'periodic';
    unit.period = T;
    unit.methods = {'detect_and_null', 'frequency_aware_null'};
    unit.loadings = [NaN, NaN];
    [units, outputs] = add_unit(units, outputs, unit, quiescent);
end

actions = settings.actions;
for statistic = settings.statistics
  for X = settings.thresholds_db
    for a = 1:numel(actions)
        for method = {'detect_and_null', 'frequency_aware_null'}
            unit = template;
            unit.name = sprintf('trigger_%s_%s_x%g_%s', statistic{1}, actions{a}, X, method{1});
            unit.schedule = 'trigger';
            unit.statistic = statistic{1};
            unit.threshold_db = X;
            unit.on_trigger = actions{a};
            unit.methods = method;
            unit.loadings = NaN;
            [units, outputs] = add_unit(units, outputs, unit, quiescent);
        end
        if any(strcmp(actions{a}, {'flush', 'lambda'}))
            for L = settings.loadings
                unit = template;
                unit.name = sprintf('trigger_%s_%s_x%g_max_sinr_l%g', statistic{1}, actions{a}, X, L);
                unit.schedule = 'trigger';
                unit.statistic = statistic{1};
                unit.threshold_db = X;
                unit.on_trigger = actions{a};
                unit.scans = false;
                unit.methods = {'max_sinr'};
                unit.loadings = L;
                [units, outputs] = add_unit(units, outputs, unit, quiescent);
            end
        end
    end
  end
end
end

function [units, outputs] = add_unit(units, outputs, unit, quiescent)
unit.weights = repmat({quiescent}, 1, numel(unit.methods));
units(end + 1) = unit;
u = numel(units);
for k = 1:numel(unit.methods)
    name = unit.methods{k};
    if strcmp(name, 'max_sinr')
        name = sprintf('max_sinr_l%g', unit.loadings(k));
    end
    outputs(end + 1) = struct('name', sprintf('%s | %s', unit.name, name), ...
        'method', unit.methods{k}, 'schedule', unit.schedule, 'statistic', unit.statistic, ...
        'period', unit.period, ...
        'threshold_db', unit.threshold_db, 'on_trigger', unit.on_trigger, ...
        'loading', unit.loadings(k), 'unit', u, 'slot', k); %#ok<AGROW>
end
end
