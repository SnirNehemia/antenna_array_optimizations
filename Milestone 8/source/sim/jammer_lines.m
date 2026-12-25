function [line_hz, line_power] = jammer_lines(spectrum, spec_hz, jammer_power, ofdm)
% ══════════════════════════════════════════════════════════════════
% JAMMER_LINES
% The jammer's spectrum as a list of spectral lines, the one form every
% scorer needs.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [line_hz, line_power] = JAMMER_LINES(spectrum, spec_hz, jammer_power, ofdm)
%
%   A jammer is a sum of rank-one sources, one per line, each with its own
%   steering vector e_j(f_line). A wideband jammer is many lines, so it is not
%   rank one across the band: the bandwidth problem in one sentence.
%     'cw'           : one line at spec_hz.
%     'partial_band' : lines tiling [low, high], 8 per subcarrier spacing.
%     'barrage'      : lines tiling the whole channel (the sample rate wide).
%     'chirp'        : lines tiling the part of [low, high] inside the channel:
%                      the sweep's average over time, for the preview only.
%                      The simulation scores the chirp's own samples.
%   The power is split equally between the lines.
%
%   POWER CONVENTION. jammer_power is a per-sample power at the link's sample
%   rate: the total power in the receiver's band (20 MHz for Wi-Fi 20) over
%   the noise in that band. A CW or partial-band jammer of the same JNR is
%   denser where it sits. A chirp's is its tone's power while the tone is
%   inside the channel.
%
%   Inputs:
%       spectrum     : 'cw' | 'partial_band' | 'barrage' | 'chirp'.
%       spec_hz      : cw: the offset; partial_band, chirp: [low, high];
%                      barrage: []. Only a chirp may reach outside the channel.
%                      Units: Hz from the carrier.
%       jammer_power : total power, noise = 1.
%       ofdm         : struct from ofdm_numerology.
%
%   Outputs:
%       line_hz    : (1 x n_lines). Units: Hz from the carrier.
%       line_power : (1 x n_lines), summing to jammer_power.

LINES_PER_SUBCARRIER = 8;     % resolves the steering's rotation across a subcarrier

half_band_hz = ofdm.sample_rate_hz / 2;
line_step_hz = ofdm.subcarrier_spacing_hz / LINES_PER_SUBCARRIER;
switch spectrum
    case 'cw'
        if ~isscalar(spec_hz) || abs(spec_hz) >= half_band_hz
            error('jammer_lines:Spec', 'A CW jammer takes one offset inside +-%g Hz.', half_band_hz);
        end
        line_hz = spec_hz;
    case {'partial_band', 'barrage', 'chirp'}
        if strcmp(spectrum, 'barrage')
            band_hz = [-half_band_hz, half_band_hz];
        elseif strcmp(spectrum, 'chirp')
            band_hz = [max(spec_hz(1), -half_band_hz), min(spec_hz(2), half_band_hz)];
        else
            band_hz = spec_hz;
            if numel(band_hz) ~= 2 || band_hz(1) >= band_hz(2) || band_hz(1) < -half_band_hz ...
                    || band_hz(2) > half_band_hz
                error('jammer_lines:Spec', 'A partial-band jammer takes [low, high] inside +-%g Hz.', ...
                      half_band_hz);
            end
        end
        n_lines = max(1, round(diff(band_hz) / line_step_hz));
        line_hz = band_hz(1) + ((1:n_lines) - 0.5) * diff(band_hz) / n_lines;
    otherwise
        error('jammer_lines:Type', 'Unknown jammer spectrum ''%s''.', spectrum);
end
line_power = jammer_power * ones(size(line_hz)) / numel(line_hz);
end
