function sweep = scan_sweep(S, steering_stacks, theta_deg, phi_deg, amplitude_taper, ...
                            theta0_deg, phi0_deg, z0_ohm, vswr_threshold, min_port_power_frac, element_power_w)
% SCAN_SWEEP  Scan parameters over a grid of beam directions (scan-blindness assessment).
%
%   sweep = SCAN_SWEEP(S, steering_stacks, theta_deg, phi_deg, amplitude_taper, ...
%                      theta0_deg, phi0_deg, z0_ohm, vswr_threshold, ...
%                      min_port_power_frac, element_power_w)
%
%   For every beam direction (theta0, phi0) the weights are
%       w_n = a_n * exp(j psi_n(theta0, phi0))
%   with the fixed amplitude taper a and the phase-only steering of
%   data_driven_steering_vector (conjugate of the embedded element field at
%   that direction, so it is right for irregular, CST-referenced arrays).
%   scan_metrics is then evaluated at those weights. Blindness shows up as
%   |Gamma_n| -> 1 (VSWR -> Inf) and a dip of eta_scan at specific angles.
%
%   steering_stacks holds the field component(s) to steer on, as a cell of
%   (N x N_theta x N_phi) complex arrays. With one component it is used as is.
%   With several (total-field display), each direction uses the component
%   with the largest sum_n |E_n|^2 there (the dominant polarization).
%
%   Inputs:
%       S                   : (N x N) complex S at f0, element order.
%       steering_stacks     : 1 x K cell of (N x N_theta x N_phi) complex.
%       theta_deg, phi_deg  : pattern grids [deg].
%       amplitude_taper     : (N x 1) >= 0, the a_n (not all zero).
%       theta0_deg, phi0_deg: sweep grids [deg] (vectors).
%       z0_ohm, vswr_threshold, min_port_power_frac, element_power_w : as scan_metrics.
%
%   Outputs:
%       sweep : struct
%           .theta0_deg, .phi0_deg  : the grids (column / row vectors).
%           .vswr_max     (T x P)   : worst VSWR over ports above the drive floor
%                                     (Inf for |Gamma| >= 1, NaN if no such port).
%           .gamma_max    (T x P)   : worst |Gamma| over the same ports.
%           .eta_scan     (T x P)
%           .gamma_mag    (N x T x P): |Gamma_n| (NaN for off ports).
%           .above        (T x P) logical: worst |Gamma| >= Gamma_th.
%           .frac_above   : solid-angle fraction of the swept cone above threshold.
%           .worst        : struct theta0_deg, phi0_deg, vswr, gamma (worst point).
%           .min_eta      : struct theta0_deg, phi0_deg, eta_scan.
%           .gamma_threshold, .vswr_threshold, .min_port_power_frac.
%
%   Part of: Antenna Array Pattern Optimization Tool (tuner S-parameter work, WP8).

amplitude_taper = abs(amplitude_taper(:));
if ~any(amplitude_taper > 0)
    error('scan_sweep:NoDrive', 'The amplitude taper is all zero: nothing to sweep.');
end
theta0_deg = theta0_deg(:);
phi0_deg   = phi0_deg(:).';
n_ports = numel(amplitude_taper);
n_t = numel(theta0_deg);
n_p = numel(phi0_deg);

vswr_max  = NaN(n_t, n_p);
gamma_max = NaN(n_t, n_p);
eta_scan  = NaN(n_t, n_p);
gamma_mag = NaN(n_ports, n_t, n_p);
gamma_threshold = (vswr_threshold - 1) / (vswr_threshold + 1);

for it = 1:n_t
    for ip = 1:n_p
        stack = dominant_stack(steering_stacks, theta_deg, phi_deg, theta0_deg(it), phi0_deg(ip));
        steering = data_driven_steering_vector(stack, theta_deg, phi_deg, theta0_deg(it), phi0_deg(ip));
        m = scan_metrics(S, amplitude_taper .* steering, z0_ohm, vswr_threshold, ...
            min_port_power_frac, element_power_w);
        eta_scan(it, ip) = m.eta_scan;
        gamma_mag(:, it, ip) = m.gamma_mag;
        eligible = ~m.is_off & ~m.low_drive;
        if any(eligible)
            worst = max(m.gamma_mag(eligible));
            gamma_max(it, ip) = worst;
            if worst < 1
                vswr_max(it, ip) = (1 + worst) / (1 - worst);
            else
                vswr_max(it, ip) = Inf;
            end
        end
    end
end

above = gamma_max >= gamma_threshold;
% Solid-angle weight of each (theta0, phi0) cell, up to a common factor
% dtheta*dphi: sin(theta0). A theta0 = 0 row stands for the polar cap of
% radius dtheta/2, area 2 pi (1 - cos(dtheta/2)), shared by the n_p columns:
% weight (1 - cos(dtheta/2)) / dtheta per cell (assumes the phi0 grid spans 360 deg).
row_weight = sin(deg2rad(theta0_deg));
if theta0_deg(1) == 0 && n_t > 1
    dtheta = deg2rad(theta0_deg(2) - theta0_deg(1));
    row_weight(1) = (1 - cos(dtheta / 2)) / dtheta;
end
cell_weight = repmat(row_weight, 1, n_p);
frac_above = sum(cell_weight(above)) / sum(cell_weight(:));

[~, k] = max(gamma_max(:));
[it, ip] = ind2sub([n_t n_p], k);
worst_point = struct('theta0_deg', theta0_deg(it), 'phi0_deg', phi0_deg(ip), ...
    'vswr', vswr_max(it, ip), 'gamma', gamma_max(it, ip));
[~, k] = min(eta_scan(:));
[it, ip] = ind2sub([n_t n_p], k);
min_eta = struct('theta0_deg', theta0_deg(it), 'phi0_deg', phi0_deg(ip), 'eta_scan', eta_scan(it, ip));

sweep = struct();
sweep.theta0_deg = theta0_deg;
sweep.phi0_deg   = phi0_deg;
sweep.vswr_max   = vswr_max;
sweep.gamma_max  = gamma_max;
sweep.eta_scan   = eta_scan;
sweep.gamma_mag  = gamma_mag;
sweep.above      = above;
sweep.frac_above = frac_above;
sweep.worst      = worst_point;
sweep.min_eta    = min_eta;
sweep.gamma_threshold     = gamma_threshold;
sweep.vswr_threshold      = vswr_threshold;
sweep.min_port_power_frac = min_port_power_frac;
end


function stack = dominant_stack(stacks, theta_deg, phi_deg, theta0, phi0)
% The component with the largest summed element power at (theta0, phi0).
if numel(stacks) == 1
    stack = stacks{1};
    return;
end
[~, it] = min(abs(theta_deg(:) - theta0));
[~, ip] = min(abs(phi_deg(:) - phi0));
power = cellfun(@(c) sum(abs(c(:, it, ip)) .^ 2), stacks);
[~, best] = max(power);
stack = stacks{best};
end
