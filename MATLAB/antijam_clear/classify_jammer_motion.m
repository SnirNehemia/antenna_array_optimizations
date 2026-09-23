function motion = classify_jammer_motion(theta_history_deg, phi_history_deg, ...
                                         presence_history, profile, covariance_horizon_steps)
% ══════════════════════════════════════════════════════════════════
% CLASSIFY_JAMMER_MOTION
% Is the jammer there continuously or intermittently, and where do we aim?
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam (clear rewrite)
% ══════════════════════════════════════════════════════════════════
%
%   motion = CLASSIFY_JAMMER_MOTION(theta_history_deg, phi_history_deg, ...
%                                   presence_history, profile, ...
%                                   covariance_horizon_steps)
%
%   estimate_jammer_angle answers "where is it, right now". This answers "what
%   has it been doing", which is a different question with different evidence --
%   a history rather than a single covariance. Keeping the two apart is
%   deliberate: fusing them is how the previous implementation grew a single
%   485-line function that could not be tested or explained in pieces.
%
%   THE DECISION, IN THE ORDER IT RUNS.
%
%   0. FOLD FIRST, if the array is mirror-ambiguous. On such an array e(theta)
%      and e(180 - theta) are the same vector, so the scan returns one or the
%      other arbitrarily and an unfolded history looks like a jammer teleporting
%      a hundred degrees between steps. Nulling is unaffected either way -- a
%      null at the mirror IS the null at the truth, because the steering vectors
%      are identical.
%
%   1. NOT SEEN AT ALL   -> 'absent'. No null to place.
%   2. SEEN INTERMITTENTLY -> 'onoff'.
%   3. SEEN CONSISTENTLY   -> 'steady'.
%
%   THE LABEL DISTINGUISHES THOSE TWO; THE ACTION DOES NOT. Both aim at the
%   MEDIAN of the angles actually seen inside the window. The median is right in
%   both cases for the same reason -- the jammer is not moving, so averaging
%   removes the grid quantisation jitter, and taking the median rather than the
%   mean stops a single bad estimate dragging the null off target. The label is
%   kept because "the jammer is intermittent" is worth reporting even when it
%   does not change what we do about it.
%
%   WHY A NULL IS HELD WHILE THE JAMMER IS OFF. It is already in place when the
%   jammer returns, so no burst ever starts unprotected. The price is paid on
%   every silent step: a null spends a degree of freedom, and the beam then lets
%   through more receiver noise than the plain beam would. How much depends on
%   how many degrees of freedom the array has to spare, measured as the gain
%   from releasing the null exactly when the jammer goes silent:
%
%       spacing0.6,             15 DoF :  0.1 to 0.4 dB
%       spacing0.6_disturbed3,  15 DoF :  0.6 dB
%       patchs_with_monopoles,   5 DoF :  1.4 to 2.0 dB
%
%   On the 6-element array that is the WHOLE remaining gap to the perfect-
%   knowledge solution. Releasing needs a presence verdict that notices a
%   silence, which this version does not have -- see README.md, "Deliberate
%   omissions" -- so the null is held, and on large arrays that is nearly free.
%
%   [SHELVED] THERE IS NO LONGER A DRIFT BRANCH. Earlier versions fitted a
%   straight line to the angle history and, when the slope was significant,
%   extrapolated the null ahead by the covariance's own lag. That branch was
%   REMOVED, and removing it made the intermittent case substantially better:
%
%       during a long silence the beamscan peak wanders -- measured ranging over
%       41 to 145 degrees while the jammer sat at 55 -- because there is no
%       jammer in the covariance to lock onto. The line fit read that wandering
%       as motion, called it drift, and then AMPLIFIED it by the lead. When the
%       jammer switched back on the null was aimed at 67.6 degrees instead of
%       55: 18.5 dB below the oracle during precisely the steps that mattered.
%
%   Deleting it took the worst on/off cell from 6.5 dB below the oracle to 0.7,
%   and was never materially worse on any array or duty cycle tested. The drift
%   capability and its measurements are parked in docs/antijam_clear/
%   shelved_drift.md; nothing here needs to change to bring it back.
%
%   Inputs:
%       theta_history_deg       : (n_steps x 1) estimated elevations, NaN on
%                                 steps where the jammer was not detected.
%                                 Units: degrees.
%       phi_history_deg         : (n_steps x 1) estimated azimuths, NaN as above.
%                                 Units: degrees.
%       presence_history        : (n_steps x 1) logical, jammer detected.
%       profile                 : struct from array_profile. Supplies
%                                 is_mirror_ambiguous.
%       covariance_horizon_steps: 1/(1 - forgetting_lambda). Units: steps.
%
%   Outputs:
%       motion : struct with fields
%           behaviour      : 'steady' | 'onoff' | 'absent'.
%           aim_theta_deg  : where to place the null. NaN if absent. Units: deg.
%           aim_phi_deg    : ditto. Units: degrees.
%           duty_cycle     : fraction of the window the jammer was seen.
%           n_observations : detections inside the window.
%           reason         : one-line explanation of the classification.

% ────────────────────────── CONSTANTS ─────────────────────────────

% How far back to look, in covariance horizons. Three horizons is the shortest
% window in which the covariance has fully refreshed more than twice, so a
% change of state seen inside it is a real change and not leftover memory.
MOTION_WINDOW_HORIZONS = 3;

% Seen on fewer than this fraction of the window's steps means the jammer is
% switching rather than steady. A genuinely steady strong jammer reads 1.0;
% 0.9 allows one missed detection in ten before the verdict changes. This sets
% the reported LABEL only -- both labels aim the same way.
STEADY_DUTY_THRESHOLD = 0.9;

theta_history_deg = theta_history_deg(:);
phi_history_deg   = phi_history_deg(:);
presence_history  = logical(presence_history(:));

motion = struct( ...
    'behaviour',      'absent', ...
    'aim_theta_deg',  NaN, ...
    'aim_phi_deg',    NaN, ...
    'duty_cycle',     0.0, ...
    'n_observations', 0, ...
    'reason',         '');

% ────────────────────────── FOLD THE MIRROR ───────────────────────

% Only on arrays where the two half-spaces are genuinely indistinguishable.
% Doing it unconditionally would destroy real information on an array that CAN
% tell them apart, such as Monopoles (mirror coherence 0.19).
if profile.is_mirror_ambiguous
    theta_history_deg = fold_to_upper_half(theta_history_deg);
end

% ────────────────────────── THE WINDOW ────────────────────────────

window_length = MOTION_WINDOW_HORIZONS * covariance_horizon_steps;
n_steps       = numel(theta_history_deg);
first_step    = max(1, n_steps - window_length + 1);

window_index    = (first_step : n_steps).';
window_theta    = theta_history_deg(window_index);
window_phi      = phi_history_deg(window_index);
window_presence = presence_history(window_index);

motion.duty_cycle     = mean(window_presence);
motion.n_observations = sum(window_presence);

if motion.n_observations == 0
    motion.reason = sprintf( ...
        'No detection in the last %d steps: no jammer to null.', numel(window_index));
    return
end

% ────────────────────────── WHERE TO AIM ──────────────────────────

% Only the steps where something was actually seen carry angle information.
seen_theta = window_theta(window_presence);
seen_phi   = window_phi(window_presence);

seen_theta = seen_theta(isfinite(seen_theta));
seen_phi   = seen_phi(isfinite(seen_phi));

if isempty(seen_theta)
    motion.reason = 'Detections carried no usable angle: no null placed.';
    return
end

motion.aim_theta_deg = median(seen_theta);
motion.aim_phi_deg   = median(seen_phi);

% ────────────────────────── WHICH LABEL ───────────────────────────

if motion.duty_cycle < STEADY_DUTY_THRESHOLD
    motion.behaviour = 'onoff';
    motion.reason    = sprintf( ...
        ['Detected on %.0f%% of the last %d steps: the jammer is switching. ' ...
         'Holding the null at the median of where it has been seen (%.1f deg).'], ...
        100 * motion.duty_cycle, numel(window_index), motion.aim_theta_deg);
else
    motion.behaviour = 'steady';
    motion.reason    = sprintf( ...
        ['Detected on %.0f%% of the last %d steps: continuous. Nulling the ' ...
         'window median (%.1f deg) over %d observation(s).'], ...
        100 * motion.duty_cycle, numel(window_index), motion.aim_theta_deg, ...
        numel(seen_theta));
end
end


% ────────────────────────── HELPERS ───────────────────────────────

function folded_theta_deg = fold_to_upper_half(theta_deg)
% Map elevation into [0, 90] by reflecting about 90 degrees.
%
% Only valid where e(theta) and e(180 - theta) are the same steering vector, so
% that the two angles are physically indistinguishable to the array and either
% may be used to place the null. The information discarded -- which side the
% jammer is on -- is information the array never had.
folded_theta_deg = theta_deg;
is_lower_half    = theta_deg > 90.0;
folded_theta_deg(is_lower_half) = 180.0 - theta_deg(is_lower_half);
end
