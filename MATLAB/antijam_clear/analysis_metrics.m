function metrics = analysis_metrics(results, scenario, array, settle_steps)
% ══════════════════════════════════════════════════════════════════
% ANALYSIS_METRICS
% Score one run several different ways. Reporting only -- not part of the method.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam (clear rewrite)
% ══════════════════════════════════════════════════════════════════
%
%   metrics = ANALYSIS_METRICS(results, scenario, array, settle_steps)
%
%   compare_approaches prints the one number the method is judged by. This
%   computes the wider set needed to characterise behaviour across a sweep, from
%   the weights that were actually applied -- so nothing here re-runs the loop
%   and nothing can drift out of step with it.
%
%   THE METRICS, and what each is good for.
%
%   mean_sinr_db      What you get. The headline, but meaningless without the
%                     next one beside it.
%
%   achievable_db     What the perfect-knowledge oracle gets in the same
%                     conditions. ALWAYS quote these two together: a high score
%                     on an array whose ceiling is 6 dB is not better than a low
%                     score on one whose ceiling is 18 dB.
%
%   oracle_gap_db     achievable - mean. How much is being left on the table.
%                     This is the number to minimise.
%
%   track_score_pct   Percent of settled steps within 3 dB of the oracle. The
%                     method's primary score: normalised per cell, so every
%                     array is measured against its own potential.
%
%   availability_pct  Percent of settled steps with SINR above a fixed absolute
%                     threshold. REQUESTED, AND READ IT WITH CARE: it saturates.
%                     On an easy cell it reads 100 whatever the algorithm does,
%                     and on a cell whose ceiling is below the threshold it
%                     reads 0 however well the algorithm performs. Previous work
%                     measured it moving 0.05 percentage points for a change
%                     worth 35 points of track score. Use it to answer "does the
%                     link close", never to rank algorithms.
%
%   sjr_out_db        Output signal-to-jammer ratio, noise excluded, averaged
%                     over the steps where the jammer is actually transmitting.
%                     This is the spatial rejection on its own, separated from
%                     the noise floor -- so it says how well the NULL is working
%                     rather than how good the overall link is.
%
%   jammer_rejection_db  sjr_out_db minus the same quantity for the quiescent
%                     beam: how much jammer suppression the adaptation bought
%                     over doing nothing. Immune to the array's raw directivity,
%                     which makes it the fairest cross-array comparison here.
%
%   null_depth_db     Array response at the jammer relative to the response at
%                     the signal, in dB, averaged over jamming steps. The
%                     pattern-level view of the same thing, and the one that
%                     matches what the figures show.
%
%   jammer_residual_db   Jammer power at the OUTPUT relative to the noise at the
%                     output. This is the one that decides anything: once the
%                     jammer is below the noise floor it has stopped mattering,
%                     and further null depth buys nothing at all. Negative is
%                     the goal; how negative is irrelevant.
%
%   WHY NULL DEPTH IS FLOORED. detect_and_null solves for an EXACT algebraic
%   zero at the jammer, so in simulation |w'e_j|^2 falls to the numerical floor
%   and an unfloored ratio reports nulls of 280 dB and more. That is an artifact
%   of infinite-precision arithmetic, not a result: a real array's null depth is
%   limited by calibration, and per-element phase errors of about 1 degree RMS
%   put the practical floor near -30 dB. The depth reported here is therefore
%   clamped at a stated floor, so the numbers stay physical and two approaches
%   with very different null depths remain comparable. Use jammer_residual_db,
%   not null depth, to judge whether the jammer has been dealt with.
%
%   Inputs:
%       results      : struct from run_closed_loop (needs the weights field).
%       scenario     : struct from make_scenario. TRUTH -- reporting only.
%       array        : struct from make_array.
%       settle_steps : first step to score from. Units: count.
%
%   Outputs:
%       metrics : struct array (1 x n_approaches) with the fields above, plus
%                 name, and the scalar achievable_db repeated on each entry so a
%                 row can never be printed without its ceiling.

% ────────────────────────── CONSTANTS ─────────────────────────────

% Within this much of the oracle counts as keeping up. A factor of two in power.
TRACKING_TOLERANCE_DB = 3.0;

% The link is considered closed above this output SINR. 0 dB -- wanted signal
% equal to everything else combined -- is a conventional, stated choice, not a
% derivation, and it is the only place availability's threshold lives.
AVAILABILITY_THRESHOLD_DB = 0.0;

% Guards a logarithm where a perfect null makes the denominator vanish.
TINY = 1e-30;

% Deepest null that will be reported. An exact algebraic null reaches the
% numerical floor and reports 280 dB and more, which is arithmetic rather than
% antenna engineering -- a real array is held to roughly -30 dB by per-element
% calibration error of about 1 degree RMS. -60 dB is generous against that and
% still finite, so the reported numbers stay physical and comparable.
NULL_DEPTH_FLOOR_DB = -60.0;

scored_steps = settle_steps : scenario.n_steps;
jamming_step = scored_steps(logical(scenario.jammer_on(scored_steps)));

oracle_scored = results.oracle_sinr_db(scored_steps);
achievable_db = mean(oracle_scored);

% ────────────────────────── STEERING VECTORS ──────────────────────

signal_steering = steering_vector(array.element_patterns, array.theta_deg, ...
                                  array.phi_deg, scenario.signal_theta_deg, ...
                                  scenario.signal_phi_deg);

n_approaches = numel(results.names);
metrics = struct('name', results.names, 'mean_sinr_db', 0, 'achievable_db', 0, ...
                 'oracle_gap_db', 0, 'track_score_pct', 0, 'availability_pct', 0, ...
                 'sjr_out_db', 0, 'jammer_rejection_db', 0, 'null_depth_db', 0, ...
                 'jammer_residual_db', 0);

% The quiescent beam is approach 1 by construction; its SJR is the reference
% that jammer_rejection_db is measured against.
quiescent_sjr_db = NaN;

for approach_index = 1:n_approaches

    sinr_scored = results.sinr_db(scored_steps, approach_index);

    metrics(approach_index).mean_sinr_db    = mean(sinr_scored);
    metrics(approach_index).achievable_db   = achievable_db;
    metrics(approach_index).oracle_gap_db   = achievable_db - mean(sinr_scored);
    metrics(approach_index).track_score_pct = 100 * mean( ...
        (oracle_scored - sinr_scored) <= TRACKING_TOLERANCE_DB);
    metrics(approach_index).availability_pct = 100 * mean( ...
        sinr_scored >= AVAILABILITY_THRESHOLD_DB);

    % ── Pattern-level quantities, over the steps the jammer is on ──
    if isempty(jamming_step)
        metrics(approach_index).sjr_out_db         = NaN;
        metrics(approach_index).null_depth_db      = NaN;
        metrics(approach_index).jammer_residual_db = NaN;
    else
        depth_db    = nan(numel(jamming_step), 1);
        residual_db = nan(numel(jamming_step), 1);

        for k = 1:numel(jamming_step)
            step_index = jamming_step(k);
            weights    = results.weights{approach_index}(:, step_index);

            jammer_steering = steering_vector(array.element_patterns, array.theta_deg, ...
                                              array.phi_deg, ...
                                              scenario.jammer_theta_deg(step_index), ...
                                              scenario.jammer_phi_deg(step_index));

            signal_gain = abs(weights' * signal_steering) ^ 2;
            jammer_gain = abs(weights' * jammer_steering) ^ 2;

            % Pattern depth at the jammer relative to the signal direction,
            % floored so an exact algebraic null does not report 280 dB.
            depth_db(k) = max(10 * log10(max(jammer_gain, TINY) / max(signal_gain, TINY)), ...
                              NULL_DEPTH_FLOOR_DB);

            % Jammer power at the output against the noise at the output. Below
            % zero the jammer has stopped mattering; this needs no floor because
            % the noise term cannot vanish.
            output_jammer_power = scenario.jammer_power * jammer_gain;
            output_noise_power  = scenario.noise_power * real(weights' * weights);
            residual_db(k) = 10 * log10(max(output_jammer_power, TINY) / output_noise_power);
        end

        % Floor the residual too: it is only meaningful down to where the jammer
        % is irrelevant, and the same numerical-null argument applies below that.
        residual_db = max(residual_db, NULL_DEPTH_FLOOR_DB);

        metrics(approach_index).null_depth_db      = mean(depth_db);
        metrics(approach_index).jammer_residual_db = mean(residual_db);

        % Output signal-to-jammer ratio follows from the floored depth, so it
        % inherits the same physical bound.
        power_ratio_db = 10 * log10(scenario.signal_power / scenario.jammer_power);
        metrics(approach_index).sjr_out_db = power_ratio_db - mean(depth_db);
    end

    if approach_index == 1
        quiescent_sjr_db = metrics(approach_index).sjr_out_db;
    end
    metrics(approach_index).jammer_rejection_db = ...
        metrics(approach_index).sjr_out_db - quiescent_sjr_db;
end

% A cell that completes with non-finite metrics looks like a good cell and is
% not one -- assert the values, not merely that the sweep finished.
finite_check = [metrics.mean_sinr_db, metrics.achievable_db, metrics.track_score_pct];
if ~all(isfinite(finite_check))
    error('analysis_metrics:NonFinite', ...
        ['Non-finite metric for scenario ''%s'' on array ''%s''. A sweep cell ' ...
         'that quietly produces NaN reads as a result and is not one.'], ...
        scenario.description, array.name);
end
end
