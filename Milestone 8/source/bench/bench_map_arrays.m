function [rows, columns] = bench_map_arrays(map)
% ══════════════════════════════════════════════════════════════════
% BENCH_MAP_ARRAYS
% The jammer map's arrays before any jammer: one row per array with its gain
% toward the signal, the MER that gain gives, and its guard sector.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [rows, columns] = BENCH_MAP_ARRAYS(map)
%
%   These belong to the array, not to a method, so they stand apart from the
%   per-method summary (bench_map_table). The array gain is the realized gain
%   of the best beam toward the signal, sum_n |e_n|^2: the mean element gain
%   plus 10 log10 N. The no-jammer MER shows it only when the levels are at an
%   isotropic antenna; per port it is divided out.
%
%   Inputs:
%       map : struct from bench_jammer_map.
%
%   Outputs:
%       rows    : (n_arrays x 5) cell of text.
%       columns : (1 x 5) cell, the column names ('guard': the guard sector).

columns = {'array', 'array gain', 'element gain', 'no-jam MER', 'guard'};
rows = cell(0, numel(columns));
for A = map.arrays
    nojam_mer_db = A.nojam_mer_db(~isnan(A.nojam_mer_db));       % the same at every direction; NaN: not computed
    mer_text = '';
    if ~isempty(nojam_mer_db)
        mer_text = sprintf('%.1f dB', median(nojam_mer_db));
    end
    rows(end + 1, :) = {A.name, sprintf('%.1f dBi', A.array_gain_dbi), sprintf('%.1f dBi', A.signal_gain_dbi), ...
                        mer_text, sprintf('%.1f%s', A.guard_deg, char(176))}; %#ok<AGROW>
end
end
