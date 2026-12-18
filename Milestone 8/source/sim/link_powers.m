function [signal_power, jammer_power] = link_powers(model, pair, snr_port_db, jnr_port_db)
% ══════════════════════════════════════════════════════════════════
% LINK_POWERS
% The signal and jammer powers the simulator uses, from the per-port SNR
% and JNR the configuration states.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [signal_power, jammer_power] = LINK_POWERS(model, pair, snr_port_db, jnr_port_db)
%
%   PORT SNR AND JNR are what one element of THIS array receives, averaged
%   over its elements: the figure a link budget or a spectrum analyser on one
%   port gives. The simulator works in isotropic units (|e| = 1 for an
%   isotropic element) with noise power 1, so each level is converted with
%   the array's mean element gain toward its source, from the clean model:
%       P_s = 10^( (SNR_port - 10 log10 mean_n |e_n(signal)|^2) / 10 )
%   and likewise P_j toward the jammer. Powers are per sample at the link's
%   sample rate: the total in the receiver's band (20 MHz for Wi-Fi 20).
%
%   Inputs:
%       model       : struct from array_load (the clean model).
%       pair        : (1 x 4) [theta_s, phi_s, theta_j, phi_j]. Units: degrees.
%       snr_port_db : Units: dB.
%       jnr_port_db : Units: dB.
%
%   Outputs:
%       signal_power, jammer_power : Units: noise power = 1.

signal_gain_db = 10 * log10(mean(abs(steering(model, pair(1), pair(2))) .^ 2));
jammer_gain_db = 10 * log10(mean(abs(steering(model, pair(3), pair(4))) .^ 2));
signal_power = 10 ^ ((snr_port_db - signal_gain_db) / 10);
jammer_power = 10 ^ ((jnr_port_db - jammer_gain_db) / 10);
if ~(isfinite(signal_power) && isfinite(jammer_power))
    error('link_powers:Dead', 'An element-averaged gain toward the signal or the jammer is zero.');
end
end
