function [S, freq_used_hz] = sparams_matrix_at(sparams, freq_hz)
% SPARAMS_MATRIX_AT  The N x N S-matrix at f0 or at the file sample nearest to a
% frequency.
%
%   [S, freq_used_hz] = SPARAMS_MATRIX_AT(sparams, freq_hz)
%
%   At f0 (within 1 ppm) this is sparams.S0, the Re/Im interpolation between the
%   bracketing samples that every scan computation uses. Anywhere else it is
%   the file sample nearest to freq_hz, without interpolation, so a viewer shows
%   only data that is in the file.
%
%   Inputs:
%       sparams : struct from load_array_sparams (S_band, f_hz, S0, f0_hz).
%       freq_hz : scalar frequency (Hz).
%
%   Outputs:
%       S            : (N x N) complex S-matrix, element order.
%       freq_used_hz : f0, or the frequency of the sample returned.
%
%   Part of: Antenna Array Pattern Optimization Tool (tuner S-parameter work).

F0_MATCH_REL_TOL = 1e-6;
if abs(freq_hz - sparams.f0_hz) <= F0_MATCH_REL_TOL * sparams.f0_hz
    S = sparams.S0;
    freq_used_hz = sparams.f0_hz;
    return;
end
[~, k] = min(abs(sparams.f_hz - freq_hz));
S = sparams.S_band(:, :, k);
freq_used_hz = sparams.f_hz(k);
end
