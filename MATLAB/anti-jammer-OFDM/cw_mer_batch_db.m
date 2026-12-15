function mer_db = cw_mer_batch_db(weights, scorer, jammer_power, jammer_response)
% ══════════════════════════════════════════════════════════════════
% CW_MER_BATCH_DB
% predict_gated_cw_mer_db for many weight vectors at once, ungated tone. [C4]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   scorer = CW_MER_BATCH_DB('prepare', truth_array, scenario, ofdm)
%   mer_db = CW_MER_BATCH_DB(weights, scorer, jammer_power, jammer_response)
%
%   The scheduler study scores about 40 weight sets on every packet, at two
%   latencies. predict_gated_cw_mer_db takes ~10 ms each, because it rebuilds
%   the signal response and the tone's FFT leakage every call. For an UNGATED
%   tone both are fixed for the run (signal) or for a hop (jammer), so they
%   are built once here and the formula is applied to all weights at once:
%
%       error_ratio = mean_k [ (sigma_n^2 ||w||^2
%                               + P_j |w' e_j(f_t)|^2 L_k / N_fft) / S_k(w) ]
%       S_k(w) = (N_fft / N_used) P_s |w' e_s(f_k)|^2,   k = the 48 data bins
%
%   with L_k the tone's leakage into data bin k (the same in every data
%   symbol when the tone is ungated). It is the same expression as
%   predict_gated_cw_mer_db with the gate all ones; test_scheduler checks the
%   two agree to 1e-9 dB.
%
%   Inputs ('prepare'):
%       truth_array : the hardware (make_array + add_wideband_geometry).
%       scenario    : OFDM CW scenario (signal angle, powers, tone). TRUTH.
%       ofdm        : struct from wifi_numerology.
%   Inputs (scoring):
%       weights         : (n_el x M) complex.
%       scorer          : struct from 'prepare'.
%       jammer_power    : isotropic jammer power this step; 0 if silent.
%       jammer_response : (n_el x 1) e_j at the tone frequency (truth); [] if silent.
%
%   Outputs:
%       mer_db : (1 x M) ideal-channel MER. Units: dB.
%       (or the scorer struct, for 'prepare')

if ischar(weights)
    if ~strcmp(weights, 'prepare')
        error('cw_mer_batch_db:Mode', 'Unknown mode ''%s''.', weights);
    end
    mer_db = prepare(scorer, jammer_power, jammer_response);
    return
end

signal_gain = abs(weights' * scorer.signal_response) .^ 2;               % (M x 48)
signal_term = scorer.signal_scale * signal_gain;
noise_term  = scorer.noise_power * sum(abs(weights) .^ 2, 1).';           % (M x 1)
ratio = noise_term ./ signal_term;
if jammer_power > 0
    jammer_gain = abs(weights' * jammer_response) .^ 2;                   % (M x 1)
    ratio = ratio + (jammer_power * jammer_gain / scorer.n_fft) .* (scorer.leakage ./ signal_term);
end
mer_db = (-10 * log10(mean(ratio, 2))).';
end


% ────────────────────────── HELPERS ───────────────────────────────

function scorer = prepare(truth_array, scenario, ofdm)
if ~strcmp(scenario.jammer_type, 'cw')
    error('cw_mer_batch_db:NotCW', 'This scorer is for a CW jammer.');
end
n_fft  = ofdm.fft_size;
bins   = ofdm.data_bins(:).';
bin_hz = bins * ofdm.subcarrier_spacing_hz;
nu     = scenario.jammer_spec_hz / ofdm.subcarrier_spacing_hz;
n      = (0:n_fft - 1).';
leakage = abs(sum(exp(1i * 2 * pi * n * (nu - bins) / n_fft), 1)) .^ 2;   % (1 x 48)
scorer = struct( ...
    'signal_response', wideband_steering(truth_array, scenario.signal_theta_deg, ...
                                         scenario.signal_phi_deg, bin_hz), ...
    'signal_scale',    (n_fft / numel(ofdm.used_bins)) * scenario.signal_power, ...
    'noise_power',     scenario.noise_power, ...
    'n_fft',           n_fft, ...
    'leakage',         leakage);
end
