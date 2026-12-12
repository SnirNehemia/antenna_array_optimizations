function [pairs, knob_points, hardware_seeds, noise_seed, arrays, cells, correlation_deg] = pattern_noise_design(guard_deg, variant)
% ══════════════════════════════════════════════════════════════════
% PATTERN_NOISE_DESIGN
% The fixed experimental design of the hardware pattern-noise study [C2].
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [pairs, knob_points, hardware_seeds, noise_seed, arrays, cells, correlation_deg] = ...
%       PATTERN_NOISE_DESIGN(guard_deg)
%
%   Client question (meeting 2026-11-02): the receiver is calibrated on clean
%   patterns, the hardware is not; how robust are the leading methods? Decided
%   with the user (plan, point 2): a frozen, band-flat, multiplicative error
%   (perturb_array_patterns), swept ONE KNOB AT A TIME from zero, 5 hardware
%   builds per knob point, one noise seed.
%
%   KNOB POINTS (rows [family, phase_rms_deg, gain_rms_db, sigma_db]):
%     family 0  the zero baseline (run once, not per build);
%            1  phase bias RMS 0.5 / 1 / 2 / 5 deg;
%            2  gain bias RMS 0.25 / 0.5 / 1 dB;
%            3  pattern error sigma -40 / -30 / -20 dB at l = 20 deg;
%            4  one combined point, 1 deg / 0.5 dB / -30 dB.
%   The same build seed draws the same hardware shape at every knob point, so
%   within a family the error grows on one fixed shape (paired comparison).
%
%   CELLS, each tying back to a published study at zero error:
%     1, 2  SNR 20 dB isotropic, JSR +20 / +40 dB at the element port: the
%           sweep_statistics convention;
%     3     SNR 5 / JNR 5 dB, both at the element port: point 1's headline.
%   The noise seed is the first seed of both studies, so the baseline rows
%   repeat theirs.
%
%   ANGLE PAIRS: the published 30/75 and 30/90 and the first N_RANDOM_PAIRS
%   random pairs of weak_signal_design (a subset of the statistics pairs).
%
%   Called with no argument (or guard_deg = []), pairs is empty (for callers
%   without an array).
%
%   VARIANT 'other_arrays' (follow-up, 2026-11-25): a reduced run on the five
%   arrays WITHOUT a CST sweep, which therefore use the linear-phase band
%   model for algorithms and truth alike. Only cell 1 (SNR 20 / JSR +20), only
%   the phase family and the combined point (with the zero baseline). Pairs:
%   the published pairs where this array's guard allows them, then the first
%   N_RANDOM_PAIRS random pairs of sweep_statistics_design. Default 'swept'.
%
%   Input:
%       guard_deg : (1 x 61) as weak_signal_design, or []. Units: degrees.
%       variant   : OPTIONAL, 'swept' (default) or 'other_arrays'.
%
%   Outputs:
%       pairs           : (n_pairs x 3) [set, signal_deg, jammer_deg].
%       knob_points     : (n_knobs x 4) [family, phase_rms_deg, gain_rms_db, sigma_db].
%       hardware_seeds  : (1 x n_builds) perturb_array_patterns seeds.
%       noise_seed      : RandStream seed of the packets.
%       arrays          : (n_arrays x 3) cell {array folder, sweep folder, component};
%                         sweep folder '' = no sweep (linear-phase band).
%       cells           : struct array {name, snr_db, snr_at, jammer_db, jammer_quantity},
%                         snr_at 'iso' | 'port', jammer_quantity 'jsr_port' | 'jnr_port'.
%       correlation_deg : l of the sigma error. Units: degrees.

N_RANDOM_PAIRS  = 10;
correlation_deg = 20;
hardware_seeds  = 20261103 + (1:5);

knob_points = [0, 0,    0,    -Inf;
               1, 0.5,  0,    -Inf;
               1, 1,    0,    -Inf;
               1, 2,    0,    -Inf;
               1, 5,    0,    -Inf;
               2, 0,    0.25, -Inf;
               2, 0,    0.5,  -Inf;
               2, 0,    1,    -Inf;
               3, 0,    0,    -40;
               3, 0,    0,    -30;
               3, 0,    0,    -20;
               4, 1,    0.5,  -30];

cells = struct('name',            {'snr20_jsr20', 'snr20_jsr40', 'snr5_jnr5'}, ...
               'snr_db',          {20, 20, 5}, ...
               'snr_at',          {'iso', 'iso', 'port'}, ...
               'jammer_db',       {20, 40, 5}, ...
               'jammer_quantity', {'jsr_port', 'jsr_port', 'jnr_port'});

[~, statistics_seeds, arrays] = sweep_statistics_design();
noise_seed = statistics_seeds(1);

if nargin < 2
    variant = 'swept';
end
switch variant
    case 'swept'
    case 'other_arrays'
        knob_points = knob_points(ismember(knob_points(:, 1), [0, 1, 4]), :);
        cells = cells(1);
        arrays = {'irregular_array_3',     '', 'Copol';
                  'spacing0.6',            '', 'Cross';
                  'spacing0.6_disturbed3', '', 'Cross';
                  'Monopoles',             '', 'Theta';
                  'ManyDipoles',           '', 'Theta'};
    otherwise
        error('pattern_noise_design:Variant', 'Unknown variant ''%s''.', variant);
end

pairs = [];
if nargin < 1 || isempty(guard_deg)
    return
end
if strcmp(variant, 'swept')
    pairs = weak_signal_design(guard_deg);
    pairs = pairs(1:find(pairs(:, 1) == 1, 1, 'last') + N_RANDOM_PAIRS, :);
else
    published = [30, 75; 30, 90];
    published = published(abs(diff(published, 1, 2)) > guard_deg(published(:, 1) + 1).', :);
    statistics_design = sweep_statistics_design(guard_deg);
    random_pairs = statistics_design(statistics_design(:, 1) == 2, 2:3);
    pairs = [ones(size(published, 1), 1), published;
             2 * ones(N_RANDOM_PAIRS, 1), random_pairs(1:N_RANDOM_PAIRS, :)];
end
end
