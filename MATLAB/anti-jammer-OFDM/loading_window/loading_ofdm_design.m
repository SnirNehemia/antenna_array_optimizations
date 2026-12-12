function design = loading_ofdm_design()
% ══════════════════════════════════════════════════════════════════
% LOADING_OFDM_DESIGN
% The fixed design of E2: the loading window on Wi-Fi packets, measured band.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          loading ablation (docs/anti-jammer-OFDM/loading_study_plan.md)
% ══════════════════════════════════════════════════════════════════
%
%   design = LOADING_OFDM_DESIGN()
%
%   E2 confirms E1's analytic map with packets: an estimated covariance
%   (forgetting factor 0.9), a CW tone at +3.28 MHz on the measured band, and
%   the closed-form MER of each approach on the truth array (C2's loop:
%   algorithms on the clean calibration, packets on the hardware).
%
%   Decided with the user (plan section 6):
%     D1  hardware: clean and the C2 combined point (1x).
%     D2  arrays: the 2 swept arrays.
%     D3  L on {1, 3, 10, 30, 100, 300, 1000}.
%     D4  the selective null (E4) is promoted, since E1 showed it winning;
%         tau on the same grid as L.
%
%   VARIANTS per pair (6): clean hardware x 3 noise seeds, and the combined
%   point x 3 builds, build b with noise seed b. E1 used the same 3 build seeds,
%   so its cells are the same hardware.
%
%   PAIRS: pattern_noise_design's 12 (30/75, 30/90 and 10 random statistics
%   pairs).
%
%   Output:
%       design : struct (fields below).

% Arrays with a CST sweep: {array folder, sweep folder, component}.
[~, statistics_seeds, arrays] = sweep_statistics_design();
design.arrays = arrays;

design.snr_port_db     = [0, 5, 10, 20];
design.jnr_port_db     = [-5, 0, 5, 10, 20, 40];
design.loading_factors = [1, 3, 10, 30, 100, 300, 1000];
design.thresholds      = design.loading_factors;

design.combined = struct('phase_rms_deg', 1, 'gain_rms_db', 0.5, ...
                         'sigma_db', -30, 'correlation_deg', 20);
design.hardware_seeds = 20261103 + (1:3);
design.noise_seeds    = statistics_seeds(1:3);

% [mismatch scale, build index (0 = clean), noise seed index]
design.variants = [0, 0, 1;
                   0, 0, 2;
                   0, 0, 3;
                   1, 1, 1;
                   1, 2, 2;
                   1, 3, 3];

design.phi_deg          = 0;
design.tone_subcarriers = 10.5;
design.modulation_order = 64;
design.n_data_symbols   = 20;
design.forgetting_lambda = 0.90;
design.rate_mer_db      = [25, 16, 5];   % 54 / 24 / 6 Mb/s, as the statistics study
end
