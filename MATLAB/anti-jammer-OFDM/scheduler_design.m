function [pairs, design] = scheduler_design(guard_deg)
% ══════════════════════════════════════════════════════════════════
% SCHEDULER_DESIGN
% The fixed experimental design of the re-scan scheduler study [C4].
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [pairs, design] = SCHEDULER_DESIGN(guard_deg)
%
%   Client question (meeting 2026-11-02, point 4): an option to re-test the
%   jammer angle periodically, for a jammer that goes off and comes back at a
%   new angle. Decided with the user (2026-12-02), all as recommended:
%     - hops: on 60 packets, 8 hops, each new angle in scope and >= 15 deg
%       from the last; off gap 0 / 20 / long (predicted hold + 3 horizons).
%       Port JNR held at every hop angle.
%     - arms: scan every packet (delivered); periodic 10 / 100; trigger ->
%       scan burst; + history reset; + flush; + temporary lambda 0.5.
%     - trigger: output-power jump > 3 / 6 / 10 dB, upward only. It proved
%       blind at J20 (signal dominates the output); the user chose to run
%       the whitened innovation beside it as its own arms (2026-12-02).
%     - port SNR 20, JNR 20 / 40; clean hardware; max SINR at loading 30 and
%       the rule L = eps * N * SNR_port; both latencies; point 3's 8 pairs x
%       2 seeds.
%
%   Called with no argument it returns only the design struct (pairs empty).
%
%   Input:
%       guard_deg : (1 x 61) guard per signal angle 0..60. Units: degrees.
%
%   Outputs:
%       pairs  : (8 x 3) [set, signal_deg, jammer_deg] -- the first hop.
%       design : struct with fields
%           arrays         : (2 x 3) cell, as sweep_statistics_design.
%           cells          : struct array, name / snr_port_db / jnr_port_db.
%           seeds          : (1 x 2) packet seeds; the hop draw uses its own.
%           on_steps, n_hops, min_hop_deg, short_off_steps
%           off_kinds      : {'relocate', 'short', 'long'}.
%           leak_eps2_db   : (1 x 2) measured eps^2 per array at the [C2]
%                            combined point ([C5], notes 2026-11-26).
%           periods, thresholds_db, temp_lambda
%           forgetting_lambda
%           hardware       : struct, the follow-up with hardware errors
%                            (user, 2026-12-02): the [C2] combined point
%                            (knobs), 3 builds (hardware_seeds, as [C5]), packet seed
%                            seeds(1) so the hops pair with the clean runs,
%                            relocation and 20-packet gap only, and the
%                            reduced arms (periods, statistics, thresholds_db,
%                            actions).

design = struct();
[~, seeds_all, design.arrays] = sweep_statistics_design();
design.seeds = seeds_all(1:2);
design.cells = struct('name', {'s20_j20', 's20_j40'}, 'snr_port_db', {20, 20}, ...
                      'jnr_port_db', {20, 40});
design.on_steps        = 60;
design.n_hops          = 8;
design.min_hop_deg     = 15;
design.short_off_steps = 20;
design.off_kinds       = {'relocate', 'short', 'long'};
design.leak_eps2_db    = [-23.5, -29.6];
design.periods         = [10, 100];
design.thresholds_db   = [3, 6, 10];
design.statistics      = {'power', 'innovation'};
design.temp_lambda     = 0.5;
design.forgetting_lambda = 0.90;
design.hardware = struct( ...
    'knobs', struct('phase_rms_deg', 1, 'gain_rms_db', 0.5, 'sigma_db', -30, 'correlation_deg', 20), ...
    'hardware_seeds', 20261103 + (1:3), 'seed', design.seeds(1), ...
    'off_kinds', {{'relocate', 'short'}}, 'periods', 10, 'statistics', {{'innovation'}}, ...
    'thresholds_db', 10, 'actions', {{'reset', 'flush', 'lambda'}});

pairs = [];
if nargin < 1
    return
end
pairs = reaction_time_design(guard_deg);                % point 3's 8 pairs
end
