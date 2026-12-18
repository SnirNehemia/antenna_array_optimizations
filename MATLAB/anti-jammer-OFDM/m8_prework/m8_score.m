function out = m8_score(varargin)
% ══════════════════════════════════════════════════════════════════
% M8_SCORE
% MER, output SINR over the band and the 802.11a/g rate, for any jammer
% spectrum (a list of lines) and any gate within the packet. [M8-PRE W4]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   scorer = M8_SCORE('prepare', truth_array, scenario, ofdm)
%   out    = M8_SCORE('score', weights, scorer, packet_mask)
%   rate   = M8_SCORE('rate', mer_db)
%
%   THE FORMULA. The jammer is a sum of lines (make_ofdm_scenario):
%   line l at nu_l subcarriers from the carrier with power p_l (CW: one
%   line; partial band and barrage: 8 lines per subcarrier spacing, tiling
%   the band). A gated line's leakage into data symbol m, subcarrier k is the
%   FFT of the gated tone over that symbol's window (cyclic prefix removed):
%       L_ml(k) = | sum_n g_m(n) exp(j 2 pi (nu_l - k) n / 64) |^2
%   (g = the gate; ungated it is |D(nu_l - k)|^2, the Dirichlet kernel).
%   With ideal equalisation the error on cell (m, k) over the signal is
%       e_mk = ( N ||w||^2 + sum_l p_l |w' e_j(f_l)|^2 L_ml(k) / 64 ) / S_k
%       S_k  = (64 / 52) P_s |w' e_s(f_k)|^2
%   which for one CW line is predict_gated_cw_mer_db's expression term for
%   term. Lines add in power: a noise jammer's lines have independent
%   phases, so their cross terms average out.
%
%   THE METRICS, per packet, over the 48 data subcarriers x the data symbols:
%     MER          = -10 log10( mean e_mk )            (error powers averaged,
%                                                       as 802.11 RMS EVM)
%     output SINR  = 2^mean(log2(1 + 1/e_mk)) - 1, in dB (capacity-equivalent:
%                    the flat SINR with the same Shannon rate)
%     rate         = the 802.11a/g table at the packet's MER: MER >= 5 / 8 /
%                    10 / 13 / 16 / 19 / 22 / 25 dB -> 6 / 9 / 12 / 18 / 24 /
%                    36 / 48 / 54 Mb/s, 0 below 5 dB (plan decision 6).
%   Ideal-channel numbers (the beamformer's effect alone), as
%   predict_cw_mer_db: the L-LTF estimate's own error is not included.
%
%   SEES THE TRUTH: scoring only.
%
%   Inputs ('prepare'):
%       truth_array : the hardware (make_array + add_wideband_geometry).
%       scenario    : make_ofdm_scenario struct: signal angle and power, noise
%                     power, line list, jammer angle (step 1). TRUTH.
%       ofdm        : struct from wifi_numerology.
%   Inputs ('score'):
%       weights     : (n_el x M) complex, M weight sets scored at once.
%       scorer      : struct from 'prepare'.
%       packet_mask : (1 x P) logical, the jammer's gate over the packet:
%                     all false = no jammer, all true = ungated.
%   Outputs:
%       scorer ('prepare') : struct (internal).
%       out ('score')      : struct with (1 x M) fields mer_db, sinr_db, rate_mbps.
%       rate ('rate')      : same size as mer_db. Units: Mb/s.

MER_DB = [5, 8, 10, 13, 16, 19, 22, 25];
RATE   = [6, 9, 12, 18, 24, 36, 48, 54];

mode = varargin{1};
switch mode
    case 'prepare'
        out = prepare(varargin{2:4});
    case 'score'
        out = score(varargin{2:4});
    case 'rate'
        out = rate_from_mer(varargin{2});
    otherwise
        error('m8_score:Mode', 'Unknown mode ''%s''.', mode);
end

    function rate = rate_from_mer(mer_db)
        rate = zeros(size(mer_db));
        for r = 1:numel(MER_DB)
            rate(mer_db >= MER_DB(r)) = RATE(r);
        end
    end

    function scorer = prepare(truth_array, scenario, ofdm)
        n_fft  = ofdm.fft_size;
        bins   = ofdm.data_bins(:).';
        bin_hz = bins * ofdm.subcarrier_spacing_hz;
        nu = scenario.jammer_line_hz(:) / ofdm.subcarrier_spacing_hz;           % (n_lines x 1)
        n = (0:n_fft - 1).';
        % phasor(n, k, l) = exp(j 2 pi (nu_l - k) n / 64), as (64 x 48 n_lines)
        offset = reshape(nu.' - bins.', 1, []);                                  % (1 x 48 n_lines), k fastest
        phasor = exp(1i * 2 * pi * n * offset / n_fft);
        ungated = abs(sum(phasor, 1)) .^ 2;                                      % |D|^2, (1 x 48 n_lines)
        window_start = (ofdm.n_ltf_symbols + (0:ofdm.n_data_symbols - 1)) * ofdm.symbol_length ...
                       + ofdm.cp_length;                                         % 0-based
        scorer = struct( ...
            'signal_response', wideband_steering(truth_array, scenario.signal_theta_deg, ...
                                                 scenario.signal_phi_deg, bin_hz), ...
            'signal_scale',    (n_fft / numel(ofdm.used_bins)) * scenario.signal_power, ...
            'noise_power',     scenario.noise_power, ...
            'jammer_response', wideband_steering(truth_array, scenario.jammer_theta_deg(1), ...
                                                 scenario.jammer_phi_deg(1), scenario.jammer_line_hz), ...
            'line_power',      scenario.jammer_line_power(:), ...
            'n_lines',         numel(nu), ...
            'n_bins',          numel(bins), ...
            'n_fft',           n_fft, ...
            'phasor',          phasor, ...
            'ungated',         ungated, ...
            'window_index',    window_start + n + 1, ...                         % (64 x n_data), 1-based
            'packet_length',   ofdm.packet_length);
    end

    function result = score(weights, scorer, packet_mask)
        if ~islogical(packet_mask) || numel(packet_mask) ~= scorer.packet_length
            error('m8_score:Mask', 'packet_mask must be a logical of %d samples.', scorer.packet_length);
        end
        n_w = size(weights, 2);
        n_k = scorer.n_bins;
        signal = scorer.signal_scale * abs(weights' * scorer.signal_response) .^ 2;    % (M x 48)
        noise  = scorer.noise_power * sum(abs(weights) .^ 2, 1).';                     % (M x 1)
        if ~any(packet_mask)
            % No jammer: one row of cells per weight set (identical symbols).
            ratio = noise ./ signal;                                                    % (M x 48)
            ratio = reshape(ratio.', n_k, 1, n_w);
        else
            gain = scorer.line_power .* abs(scorer.jammer_response' * weights) .^ 2;    % (n_lines x M)
            if all(packet_mask)
                leakage = scorer.ungated;                                               % (1 x 48 n_lines)
            else
                gate = double(packet_mask(scorer.window_index));                        % (64 x n_data)
                leakage = abs(gate.' * scorer.phasor) .^ 2;                             % (n_data x 48 n_lines)
            end
            n_rows = size(leakage, 1);
            % jammer(m, k, w) = sum_l leakage(m, k, l) gain(l, w) / 64
            jam = reshape(leakage, n_rows * n_k, scorer.n_lines) * gain / scorer.n_fft;  % (n_rows 48 x M)
            jam = reshape(jam, n_rows, n_k, n_w);
            ratio = (reshape(noise, 1, 1, n_w) + jam) ./ reshape(signal.', 1, n_k, n_w);
            ratio = permute(ratio, [2, 1, 3]);                                          % (48 x n_rows x M)
        end
        cells = reshape(ratio, [], n_w);
        mer = -10 * log10(mean(cells, 1));
        sinr = 10 * log10(2 .^ mean(log2(1 + 1 ./ cells), 1) - 1);
        if ~all(isfinite(mer)) || ~all(isfinite(sinr))
            error('m8_score:NonFinite', 'Non-finite MER or SINR.');
        end
        result = struct('mer_db', mer, 'sinr_db', sinr, 'rate_mbps', rate_from_mer(mer));
    end
end
