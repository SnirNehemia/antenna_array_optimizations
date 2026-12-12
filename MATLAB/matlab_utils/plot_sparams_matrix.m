function freq_used_hz = plot_sparams_matrix(ax, sparams, element_idx, element_ports, freq_hz, c_limits_db)
% PLOT_SPARAMS_MATRIX  |S| of the whole array at one frequency as a dB image,
% with the row of one element outlined.
%
%   freq_used_hz = PLOT_SPARAMS_MATRIX(ax, sparams, element_idx, element_ports, ...
%                                      freq_hz, c_limits_db)
%
%   Inputs:
%       ax            : axes (uiaxes or axes); cleared first.
%       sparams       : struct from load_array_sparams.
%       element_idx   : 1-based element whose row is outlined.
%       element_ports : (N x 1) CST port numbers, for the tick labels.
%       freq_hz       : frequency; f0 gives S0, any other value the nearest file
%                       sample (see sparams_matrix_at).
%       c_limits_db   : [low high] colour limits in dB (fixed, so images at
%                       different frequencies compare).
%
%   Outputs:
%       freq_used_hz : the frequency actually shown.
%
%   Part of: Antenna Array Pattern Optimization Tool (tuner S-parameter work).

LOG_FLOOR = 1e-12;
n_ports = size(sparams.S0, 1);
[S, freq_used_hz] = sparams_matrix_at(sparams, freq_hz);

cla(ax);
legend(ax, 'off');
imagesc(ax, 20 * log10(max(abs(S), LOG_FLOOR)));
ax.YDir = 'reverse';
axis(ax, 'tight');
caxis(ax, c_limits_db);   % [MATLAB] caxis (clim is R2022a+)
labels = arrayfun(@num2str, element_ports(:).', 'UniformOutput', false);
ax.XTick = 1:n_ports;  ax.XTickLabel = labels;
ax.YTick = 1:n_ports;  ax.YTickLabel = labels;
ax.XLabel.String = 'port m';
ax.YLabel.String = 'port n';
at_f0 = '';
if freq_used_hz == sparams.f0_hz, at_f0 = ' = f0'; end
ax.Title.String = sprintf('|S_{nm}| at %.6g MHz%s (dB)', freq_used_hz / 1e6, at_f0);
cb = colorbar(ax);
cb.Title.String = 'dB';   % a uiaxes leaves no room for a rotated Label (clipped)
hold(ax, 'on');
rectangle(ax, 'Position', [0.5, element_idx - 0.5, n_ports, 1], ...
    'EdgeColor', [1 1 1], 'LineWidth', 1.5);
hold(ax, 'off');
grid(ax, 'off');
end
