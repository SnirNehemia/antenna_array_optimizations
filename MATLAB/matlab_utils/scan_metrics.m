function metrics = scan_metrics(S, weights_complex, z0_ohm, vswr_threshold, min_port_power_frac, element_power_w)
% SCAN_METRICS  Scan reflection, impedance, efficiency and mismatch flag for one weight set.
%
%   metrics = SCAN_METRICS(S, weights_complex, z0_ohm, vswr_threshold, ...
%                          min_port_power_frac, element_power_w)
%
%   Implements the customer's guide with the corrections of
%   docs/Optimizer/tuner_sparams_plan.md Appendix B (E1-E4) and decision D9.
%   Equations: docs/Optimizer/scan_parameters_equations.md.
%
%   PER PORT (driven ports; NaN where w_n = 0):
%     Gamma_n = (S w)_n / w_n                       scan reflection coefficient
%     Z_n     = Z0 (1 + Gamma_n) / (1 - Gamma_n)    scan impedance (Inf at Gamma_n = 1)
%     VSWR_n  = (1 + |Gamma_n|) / (1 - |Gamma_n|)  for |Gamma_n| < 1; Inf at 1;
%               NaN for |Gamma_n| > 1, which is flagged as reverse power flow
%               instead (the formula would give a negative number, E4).
%   ARRAY:
%     eta_scan = 1 - ||S w||^2 / ||w||^2     (E3: valid with undriven ports too)
%   MISMATCH FLAG (D9): a port is flagged when |Gamma_n| >= Gamma_th =
%     (VSWR_th - 1)/(VSWR_th + 1) (this includes |Gamma_n| > 1), but only if it
%     carries at least min_port_power_frac of the drive power. Level:
%       'red'   : a flagged port exists
%       'amber' : only low-drive ports reach Gamma_th (informational)
%       'green' : otherwise
%   CORPORATE FEED VIEW (guide section E, corrected, E1/E2):
%     Gamma_total = w.' S w / (w' w), Z_total, common-port match 1 - |Gamma_total|^2,
%     divider-absorbed fraction ||S w||^2/||w||^2 - |Gamma_total|^2 (>= 0).
%   RADIATION EFFICIENCY (D6; .ffs data only, else NaN):
%     eta_rad = sum_n eta_rad,n P_acc,n / sum_n P_acc,n, with the element values
%     eta_rad,n = P_rad,n / P_acc,n from the .ffs headers and the weights
%     P_acc,n = max(|w_n|^2 - |b_n|^2, 0) (power accepted by port n now).
%     effective_offset_db = 10 log10(eta_scan * eta_rad)  (eta_rad = 1 if unknown).
%
%   Inputs:
%       S                   : (N x N) complex S at the pattern frequency, element order.
%       weights_complex     : (N x 1) complex weights (any overall scale).
%       z0_ohm              : reference impedance [ohm].
%       vswr_threshold      : flag threshold (> 1).
%       min_port_power_frac : drive-power share floor for the flag, 0..1.
%       element_power_w     : (N x 3) [radiated accepted stimulated] W, or NaN(N,3).
%
%   Outputs:
%       metrics : struct (see field list at the end of the function).
%
%   Part of: Antenna Array Pattern Optimization Tool (tuner S-parameter work, WP5).

weights_complex = weights_complex(:);
n_ports = numel(weights_complex);
incident_power = real(weights_complex' * weights_complex);
if incident_power <= 0
    error('scan_metrics:NoDrive', 'All weights are zero: scan parameters are undefined.');
end
if vswr_threshold <= 1
    error('scan_metrics:Threshold', 'vswr_threshold must exceed 1 (got %g).', vswr_threshold);
end

[gamma, reflected, is_off] = scan_active_reflection(S, weights_complex);
gamma_mag = abs(gamma);

z_active = z0_ohm * (1 + gamma) ./ (1 - gamma);
z_active(~is_off & gamma == 1) = Inf;

vswr = NaN(n_ports, 1);
below = ~is_off & gamma_mag < 1;
vswr(below) = (1 + gamma_mag(below)) ./ (1 - gamma_mag(below));
vswr(~is_off & gamma_mag == 1) = Inf;
reverse_power = ~is_off & gamma_mag > 1;

drive_frac = abs(weights_complex) .^ 2 / incident_power;
low_drive  = ~is_off & drive_frac < min_port_power_frac;

gamma_threshold = (vswr_threshold - 1) / (vswr_threshold + 1);
reaches   = ~is_off & gamma_mag >= gamma_threshold;
flagged   = reaches & ~low_drive;
if any(flagged)
    flag_level = 'red';
elseif any(reaches)
    flag_level = 'amber';
else
    flag_level = 'green';
end
eligible = ~is_off & ~low_drive;
worst_port = NaN;
if any(eligible)
    masked = gamma_mag;
    masked(~eligible) = -Inf;
    [~, worst_port] = max(masked);
end

reflected_fraction = real(reflected' * reflected) / incident_power;
eta_scan = 1 - reflected_fraction;

gamma_total = (weights_complex.' * S * weights_complex) / incident_power;
z_total = z0_ohm * (1 + gamma_total) / (1 - gamma_total);
common_port_match = 1 - abs(gamma_total) ^ 2;
divider_absorbed  = reflected_fraction - abs(gamma_total) ^ 2;

eta_rad = NaN;
if ~any(isnan(element_power_w(:)))
    eta_rad_element = element_power_w(:, 1) ./ element_power_w(:, 2);
    accepted_now = max(abs(weights_complex) .^ 2 - abs(reflected) .^ 2, 0);
    if sum(accepted_now) > 0
        eta_rad = sum(eta_rad_element .* accepted_now) / sum(accepted_now);
    end
end
if isnan(eta_rad)
    effective_offset_db = 10 * log10(max(eta_scan, realmin));
else
    effective_offset_db = 10 * log10(max(eta_scan * eta_rad, realmin));
end

metrics = struct();
metrics.reflected          = reflected;          % (N x 1) b = S w
metrics.gamma              = gamma;              % (N x 1) complex, NaN off
metrics.gamma_mag          = gamma_mag;          % (N x 1)
metrics.z_active           = z_active;           % (N x 1) complex ohm
metrics.vswr               = vswr;               % (N x 1), NaN off or reverse
metrics.reverse_power      = reverse_power;      % (N x 1) logical
metrics.is_off             = is_off;             % (N x 1) logical
metrics.drive_frac         = drive_frac;         % (N x 1) share of drive power
metrics.low_drive          = low_drive;          % (N x 1) logical
metrics.flagged            = flagged;            % (N x 1) logical
metrics.flag_level         = flag_level;         % 'green' | 'amber' | 'red'
metrics.gamma_threshold    = gamma_threshold;    % scalar
metrics.worst_port         = worst_port;         % index among eligible ports, NaN if none
metrics.eta_scan           = eta_scan;           % scalar
metrics.gamma_total        = gamma_total;        % complex
metrics.z_total            = z_total;            % complex ohm
metrics.common_port_match  = common_port_match;  % scalar
metrics.divider_absorbed   = divider_absorbed;   % scalar >= 0
metrics.eta_rad            = eta_rad;            % scalar or NaN
metrics.effective_offset_db = effective_offset_db;
end
