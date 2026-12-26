function [signal_power, jammer_power] = link_powers(model, pair, snr_db, jnr_db, reference)
% ══════════════════════════════════════════════════════════════════
% LINK_POWERS
% The signal and jammer powers the simulator uses, from the SNR and JNR the
% configuration states and what they refer to (power.reference).
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [signal_power, jammer_power] = LINK_POWERS(model, pair, snr_db, jnr_db, reference)
%
%   The simulator works in isotropic units (|e| = 1 for an isotropic element)
%   with noise power 1 at every port, so a power P arrives at element n as
%   P |e_n|^2.
%
%   'isotropic' : SNR and JNR are what a lossless isotropic antenna would
%       receive at the array's place, which is P itself:
%           P_s = 10^( SNR / 10 ),   P_j = 10^( JNR / 10 ).
%       Every array stands in the same incoming signal, and its gain counts.
%   'port' : SNR and JNR are what one element of THIS array receives, averaged
%       over its elements: the figure a link budget or a spectrum analyser on
%       one port gives. Each level is converted with the array's mean element
%       gain toward its source, from the clean model:
%           P_s = 10^( (SNR - 10 log10 mean_n |e_n(signal)|^2) / 10 )
%       and likewise P_j toward the jammer. The element gain cancels.
%   So isotropic levels give exactly what per-port levels higher by the mean
%   element gains give. Powers are per sample at the link's sample rate: the
%   total in the receiver's band (20 MHz for Wi-Fi 20).
%
%   Inputs:
%       model     : struct from array_load (the clean model).
%       pair      : (1 x 4) [theta_s, phi_s, theta_j, phi_j]. Units: degrees.
%       snr_db    : Units: dB.
%       jnr_db    : Units: dB.
%       reference : 'port' | 'isotropic'.
%
%   Outputs:
%       signal_power, jammer_power : Units: noise power = 1.

signal_level_db = snr_db;
jammer_level_db = jnr_db;
if ~power_reference(reference).is_isotropic
    signal_level_db = snr_db - element_gain_dbi(model, pair(1:2));
    jammer_level_db = jnr_db - element_gain_dbi(model, pair(3:4));
end
signal_power = 10 ^ (signal_level_db / 10);
jammer_power = 10 ^ (jammer_level_db / 10);
if ~(isfinite(signal_power) && isfinite(jammer_power))
    error('link_powers:Dead', 'An element-averaged gain toward the signal or the jammer is zero.');
end
end
