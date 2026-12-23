function [theta_deg, phi_deg] = bench_map_directions(map_cfg)
% ══════════════════════════════════════════════════════════════════
% BENCH_MAP_DIRECTIONS
% The jammer directions of a map: the grid its configuration names.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [theta_deg, phi_deg] = BENCH_MAP_DIRECTIONS(map_cfg)
%
%   theta from theta_deg(1) up to theta_deg(2), phi likewise, every
%   step_deg; a phi of min + 360 is min again, counted once. The map is
%   every (theta, phi) pair of the two.
%
%   Inputs:
%       map_cfg : cfg.jammer_map from validate_config.
%
%   Outputs:
%       theta_deg : (1 x T). Units: degrees.
%       phi_deg   : (1 x F). Units: degrees.

% ────────────────────────── CONSTANTS ─────────────────────────────

ANGLE_TOLERANCE_DEG = 1e-9;

% ────────────────────────── THE GRID ──────────────────────────────

step = map_cfg.step_deg;
theta_deg = map_cfg.theta_deg(1):step:map_cfg.theta_deg(2) + ANGLE_TOLERANCE_DEG;
phi_deg = map_cfg.phi_deg(1):step:map_cfg.phi_deg(2) + ANGLE_TOLERANCE_DEG;
phi_deg = phi_deg(phi_deg < map_cfg.phi_deg(1) + 360 - ANGLE_TOLERANCE_DEG);
end
