function calc = loading_calculator(model, signal_deg, assumed, snr_top_db, snr_db, jnr_db)
% ══════════════════════════════════════════════════════════════════
% LOADING_CALCULATOR
% Max SINR's loading from the calibration error and the SNR top, and the
% loading window it sits in.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   calc = LOADING_CALCULATOR(model, signal_deg, assumed, snr_top_db, snr_db, jnr_db)
%
%   THE LOADING (loading_rule): eps^2 = (1 - s/N) v, eps, L = eps N SNR_top,
%   at the signal direction (s, the element spread there).
%
%   THE WINDOW, against the JNR, in noise-floor units (the approved page's
%   model, weak-signal report section 8.1):
%       signal leak  = eps N SNR      (the signal's part outside e_s, as the
%                                      solve sees it, at the actual SNR)
%       loading      = 1 + L
%       jammer       = N JNR          (the jammer's eigenvalue)
%   The loading must sit above the leak (else max SINR cancels the signal)
%   and below the jammer (else it does not null it).
%
%   THE ESTIMATED LOSS against the oracle, with y = N SNR / (1 + L) and the
%   jammer in an average sidelobe (1/N):
%       loss = 10 log10[ (1 + eps^2 (2y + y^2) + JNR ((1 + L)/(1 + L + N JNR))^2) / (1 - eps^2) ]
%   for max SINR at L, and for gap MVDR at L = 1 with no signal term (its
%   covariance holds none). A schematic, not a per-array prediction: it is
%   pessimistic at the window's lower edge, where the rule places L (about
%   3 dB by construction); in the measured runs the rule's median case was
%   within 1.6 dB of the best loading.
%
%   Inputs:
%       model      : struct from array_load.
%       signal_deg : [theta, phi]. Units: degrees.
%       assumed    : struct with fields phase_rms_deg, gain_rms_db,
%                    pattern_noise_db (-Inf for none).
%       snr_top_db : the SNR the loading is set for. Units: dB.
%       snr_db     : the actual SNR, for the window and the loss. Units: dB.
%       jnr_db     : (1 x n) JNRs to draw against. Units: dB.
%
%   Outputs:
%       calc : struct with fields eps2, eps, loading, element_spread,
%              n_elements, snr_top_db, snr_db, jnr_db, leak_db, loading_db,
%              jammer_db (1 x n), loss_max_sinr_db, loss_gap_mvdr_db (1 x n).

profile = array_profile(model, signal_deg(1), signal_deg(2));
N = model.n_elements;
[loading, eps2] = loading_rule(N, profile.element_spread, assumed, snr_top_db);
lin = @(d) 10 .^ (d / 10);
db = @(x) 10 * log10(x);
snr = lin(snr_db);
jnr = lin(jnr_db(:).');

calc = struct('eps2', eps2, 'eps', sqrt(eps2), 'loading', loading, ...
    'element_spread', profile.element_spread, 'n_elements', N, 'snr_top_db', snr_top_db, ...
    'snr_db', snr_db, 'jnr_db', jnr_db(:).', 'leak_db', db(sqrt(eps2) * N * snr), ...
    'loading_db', db(1 + loading), 'jammer_db', db(N * jnr), ...
    'loss_max_sinr_db', estimated_loss(eps2, N, snr, jnr, loading, true), ...
    'loss_gap_mvdr_db', estimated_loss(eps2, N, snr, jnr, 1, false));
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function loss_db = estimated_loss(eps2, N, snr, jnr, loading, with_signal)
y = N * snr / (1 + loading);
self = with_signal * eps2 * (2 * y + y ^ 2);
jammer = jnr .* ((1 + loading) ./ (1 + loading + N * jnr)) .^ 2;
loss_db = 10 * log10((1 + self + jammer) / (1 - eps2));
end
