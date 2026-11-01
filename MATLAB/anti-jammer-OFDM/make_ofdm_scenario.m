function scenario = make_ofdm_scenario(base_scenario, jammer_type, jammer_spec_hz, ofdm)
% ══════════════════════════════════════════════════════════════════
% MAKE_OFDM_SCENARIO
% The antijam_clear truth, plus what the jammer looks like in frequency.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   scenario = MAKE_OFDM_SCENARIO(base_scenario, jammer_type, ...
%                                 jammer_spec_hz, ofdm)
%
%   Everything about WHERE and WHEN (angles, on/off, run length, powers, seed)
%   comes from antijam_clear's make_scenario unchanged, with its guards. This
%   adds only the jammer's SPECTRUM, as a list of spectral lines
%
%       jammer_line_hz    : offsets from the carrier,
%       jammer_line_power : power of each, summing to jammer_power,
%
%   which is the one representation every scorer needs: a jammer is a sum of
%   rank-one sources, one per line, each with its own steering vector
%   e_j(f_line). A wideband jammer is many lines, so it is NOT rank one across
%   the band -- that is the whole bandwidth problem, in one sentence.
%
%   POWER CONVENTION. jammer_power (and signal_power) are per-SAMPLE powers at
%   20 MS/s, i.e. total power in the receiver's 20 MHz, relative to the noise in
%   that same 20 MHz. A partial-band or CW jammer of the same JNR therefore has
%   a HIGHER spectral density where it sits. The OFDM signal fills 52 of 64
%   bins, so its per-subcarrier SNR is 64/52 (+0.9 dB) above signal_power.
%
%   JAMMER TYPES
%       'barrage' : white over the whole 20 MHz.  jammer_spec_hz = [].
%       'partial' : white over [low high].        jammer_spec_hz = [low, high].
%       'cw'      : one tone.                     jammer_spec_hz = tone offset.
%
%   Inputs:
%       base_scenario  : struct from antijam_clear make_scenario. TRUTH.
%       jammer_type    : 'barrage' | 'partial' | 'cw'.
%       jammer_spec_hz : as above. Units: Hz, offsets from the carrier.
%       ofdm           : struct from wifi_numerology.
%
%   Outputs:
%       scenario : base_scenario plus fields
%           jammer_type       : the type string.
%           jammer_spec_hz    : as given.
%           jammer_line_hz    : (1 x n_lines) line offsets. Units: Hz.
%           jammer_line_power : (1 x n_lines) line powers.  Units: noise = 1.

% Lines per subcarrier spacing for the continuous types. 8 resolves the
% steering vector's rotation across one subcarrier many times over.
LINES_PER_SUBCARRIER = 8;

half_band_hz = ofdm.sample_rate_hz / 2;
line_step_hz = ofdm.subcarrier_spacing_hz / LINES_PER_SUBCARRIER;

switch lower(jammer_type)
    case 'barrage'
        if ~isempty(jammer_spec_hz)
            error('make_ofdm_scenario:BadSpec', 'A barrage jammer takes jammer_spec_hz = [].');
        end
        band_hz = [-half_band_hz, half_band_hz];
        description = 'barrage over 20 MHz';
    case 'partial'
        if numel(jammer_spec_hz) ~= 2 || jammer_spec_hz(1) >= jammer_spec_hz(2) ...
                || jammer_spec_hz(1) < -half_band_hz || jammer_spec_hz(2) > half_band_hz
            error('make_ofdm_scenario:BadSpec', ...
                ['A partial-band jammer takes jammer_spec_hz = [low high] with ' ...
                 '-%g <= low < high <= %g Hz.'], half_band_hz, half_band_hz);
        end
        band_hz = jammer_spec_hz;
        description = sprintf('partial band %+.1f..%+.1f MHz', band_hz / 1e6);
    case 'cw'
        if ~isscalar(jammer_spec_hz) || abs(jammer_spec_hz) >= half_band_hz
            error('make_ofdm_scenario:BadSpec', ...
                'A CW jammer takes one tone offset inside +-%g Hz.', half_band_hz);
        end
        description = sprintf('CW tone at %+.2f MHz', jammer_spec_hz / 1e6);
    otherwise
        error('make_ofdm_scenario:UnknownType', ...
            'Unknown jammer_type ''%s''. Expected ''barrage'', ''partial'' or ''cw''.', jammer_type);
end

if strcmpi(jammer_type, 'cw')
    line_hz = jammer_spec_hz;
else
    % Line centres tiling the band, each standing for line_step_hz of it.
    n_lines = max(1, round(diff(band_hz) / line_step_hz));
    line_hz = band_hz(1) + ((1:n_lines) - 0.5) * diff(band_hz) / n_lines;
end

scenario = base_scenario;
scenario.jammer_type       = lower(jammer_type);
scenario.jammer_spec_hz    = jammer_spec_hz;
scenario.jammer_line_hz    = line_hz;
scenario.jammer_line_power = base_scenario.jammer_power * ones(size(line_hz)) / numel(line_hz);
scenario.description       = sprintf('%s; %s', base_scenario.description, description);
end
