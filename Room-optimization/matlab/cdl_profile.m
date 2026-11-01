function profile = cdl_profile(model_name, delay_spread_ns, k_factor_db)
% ══════════════════════════════════════════════════════════════════
% CDL_PROFILE
% A CDL model scaled to a K-factor and an RMS delay spread.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   profile = CDL_PROFILE(model_name, delay_spread_ns, k_factor_db)
%
%   A line-for-line port of tdl_profile() in the customer's
%   tdl_room_channel.py, applied to the CDL table so the angles come along.
%   Gate G1 (test_room_channel) checks it against that code's own output.
%
%     1. K-factor (LOS models only, clause 7.7.6). The model's own K is
%            K_model = P_1 - 10 log10( sum_{n>1} 10^(P_n/10) )      (7.7.6-2)
%        and every non-LOS power is shifted so the result has K_desired:
%            P_n,scaled = P_n - K_desired + K_model                  (7.7.6-1)
%        Changing the powers changes the delay spread, so the delays are then
%        divided by the new RMS delay spread to restore DS = 1.
%     2. Delay scaling (clause 7.7.3, Eq. 7.7-1): tau_n = tau_n,model * DS.
%        The NLOS tables are already normalised to DS = 1 and are scaled directly,
%        exactly as the customer's code does.
%     3. Powers normalised to a total of 1, so an isotropic antenna receives
%        unit mean power.
%
%   The customer's optional late-tap truncation (max_delay_ns) is not ported:
%   their note uses it only for a first-order-reflection variant this study
%   does not run.
%
%   Inputs:
%       model_name      : 'A' (NLOS) or 'D' (LOS). See cdl_table.
%       delay_spread_ns : desired RMS delay spread. Units: ns.
%       k_factor_db     : desired Ricean K-factor for a LOS model. Units: dB.
%                         Must be [] for an NLOS model, which has no K-factor.
%
%   Outputs:
%       profile : the cdl_table struct plus
%           delay_ns        : (n_clusters x 1) scaled delays. Units: ns.
%           power_linear    : (n_clusters x 1) cluster powers, sum 1. Units: none.
%           delay_spread_ns : the requested DS. Units: ns.
%           k_factor_db     : the requested K, or [] for NLOS. Units: dB.

if nargin < 3
    error('cdl_profile:MissingArgument', ...
          'cdl_profile needs model_name, delay_spread_ns and k_factor_db ([] for NLOS).');
end

profile = cdl_table(model_name);
power_db = profile.power_db;
normalized_delay = profile.normalized_delay;
is_los_model = any(profile.is_los);

% ────────────────────────── K-FACTOR (7.7.6) ──────────────────────

if is_los_model
    if isempty(k_factor_db)
        error('cdl_profile:MissingK', ...
              'CDL-%s is a LOS model: k_factor_db is required.', profile.model_name);
    end
    % The specular path is row 1 in every LOS table (cdl_table).
    model_k_db = power_db(1) - 10 * log10(sum(10 .^ (power_db(2:end) / 10)));
    power_db(2:end) = power_db(2:end) - k_factor_db + model_k_db;
    % The K change moved the delay spread: renormalise the delays to DS = 1.
    normalized_delay = normalized_delay / rms_delay_spread(normalized_delay, 10 .^ (power_db / 10));
elseif ~isempty(k_factor_db)
    error('cdl_profile:KForNlos', ...
          'CDL-%s is an NLOS model and has no K-factor: pass k_factor_db = [].', ...
          profile.model_name);
end

% ────────────────────────── DELAY SCALING (7.7.3) ─────────────────

delay_ns = normalized_delay * delay_spread_ns;
power_linear = 10 .^ (power_db / 10);
power_linear = power_linear / sum(power_linear);

profile.delay_ns = delay_ns;
profile.power_linear = power_linear;
profile.delay_spread_ns = delay_spread_ns;
profile.k_factor_db = k_factor_db;
end

function spread = rms_delay_spread(delays, powers)
% Power-weighted RMS spread of the delays, in the delays' own units.
weights = powers / sum(powers);
mean_delay = sum(weights .* delays);
spread = sqrt(sum(weights .* (delays - mean_delay) .^ 2));
end
