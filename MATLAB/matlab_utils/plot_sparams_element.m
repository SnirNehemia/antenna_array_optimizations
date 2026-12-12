function [readout, info] = plot_sparams_element(ax_mag, ax_lower, sparams, element_idx, element_ports, lower_mode, span_mode, opts)
% PLOT_SPARAMS_ELEMENT  S-parameters seen from one element: |S_nm| and phase vs
% frequency, or the whole |S| coupling matrix at a chosen frequency.
%
%   [readout, info] = PLOT_SPARAMS_ELEMENT(ax_mag, ax_lower, sparams, element_idx, ...
%                                          element_ports, lower_mode, span_mode, opts)
%
%   Top axes: |S_n m| in dB versus frequency for every m (row n of S); S_nn is
%   drawn thick, the couplings thin; a dashed vertical line marks the pattern
%   frequency f0. Lower axes, by lower_mode:
%       'phase'  : phase of the same traces (deg)
%       'matrix' : |S| for the whole array as a dB image at opts.matrix_freq_hz,
%                  row n outlined; a dotted line in the top axes marks that
%                  frequency when it is not f0 (tag 'matrix_freq_marker').
%
%   Inputs:
%       ax_mag, ax_lower : axes (uiaxes or axes) to draw into; cleared first.
%       sparams          : struct from load_array_sparams (S in element order).
%       element_idx      : 1-based element number n.
%       element_ports    : (N x 1) CST port numbers, for labels.
%       lower_mode       : 'phase' | 'matrix'.
%       span_mode        : 'full' (whole file band) | 'near' (f0 +/- NEAR_SPAN_FRAC).
%       opts             : struct with fields
%           matrix_freq_hz : frequency of the matrix image; a value outside the
%                            span falls back to f0.
%           y_limits_db    : [] for automatic |S| limits, or [low high] dB, which
%                            then also set the matrix colour scale.
%
%   Outputs:
%       readout : one-line text with the f0 values for element n.
%       info    : struct with x_limits_mhz (span), y_limits_db (applied to the
%                 top axes), auto_y_limits_db (what automatic limits would be),
%                 matrix_freq_hz (shown, or f0 in phase mode) and c_limits_db
%                 (matrix colour scale).
%
%   Part of: Antenna Array Pattern Optimization Tool (tuner S-parameter work, WP6).

LOG_FLOOR = 1e-12;
NEAR_SPAN_FRAC = 0.10;    % 'near' span: f0 +/- 10 %
LEGEND_ROWS_MAX = 8;      % legend wraps into columns beyond this many entries
n_ports = size(sparams.S_band, 1);
f_mhz = sparams.f_hz / 1e6;
f0_mhz = sparams.f0_hz / 1e6;
port_n = element_ports(element_idx);
row = reshape(sparams.S_band(element_idx, :, :), n_ports, []).';   % (F x N)
colors = lines(n_ports);
switch span_mode
    case 'full'
        x_limits = f_mhz([1 end]).';
    case 'near'
        x_limits = [max(f_mhz(1), f0_mhz * (1 - NEAR_SPAN_FRAC)), min(f_mhz(end), f0_mhz * (1 + NEAR_SPAN_FRAC))];
    otherwise
        error('plot_sparams_element:Span', 'Unknown span_mode ''%s''.', span_mode);
end
in_span = f_mhz >= x_limits(1) & f_mhz <= x_limits(2);

% ── |S_nm| vs frequency ──
cla(ax_mag);
hold(ax_mag, 'on');
handles = gobjects(n_ports, 1);
names = cell(n_ports, 1);
for m = 1:n_ports
    width = 0.75;
    if m == element_idx, width = 2.2; end
    handles(m) = plot(ax_mag, f_mhz, 20 * log10(max(abs(row(:, m)), LOG_FLOOR)), ...
        'Color', colors(m, :), 'LineWidth', width);
    names{m} = sprintf('S%d,%d', port_n, element_ports(m));
end
xline(ax_mag, f0_mhz, '--', 'Color', [0.3 0.3 0.3]);
marker = xline(ax_mag, f0_mhz, ':', 'Color', [0.85 0.1 0.1], 'LineWidth', 1.5, ...
    'Tag', 'matrix_freq_marker', 'Visible', 'off');
hold(ax_mag, 'off');
ax_mag.XLim = x_limits;
visible_db = 20 * log10(max(abs(row(in_span, :)), LOG_FLOOR));
auto_y_limits = local_auto_limits(visible_db);
if isempty(opts.y_limits_db)
    y_limits = auto_y_limits;
else
    y_limits = opts.y_limits_db;
end
ax_mag.YLim = y_limits;
ax_mag.XLabel.String = 'Frequency (MHz)';
grid(ax_mag, 'on');
ax_mag.YLabel.String = '|S| (dB)';
ax_mag.Title.String = sprintf('Port %d: reflection (thick) and coupling', port_n);
legend_args = {'Location', 'eastoutside', 'FontSize', 7, 'Box', 'off', ...
    'NumColumns', ceil(n_ports / LEGEND_ROWS_MAX)};
legend(ax_mag, handles, names, legend_args{:});

% ── lower axes ──
cla(ax_lower);
legend(ax_lower, 'off');
colorbar(ax_lower, 'off');
matrix_freq_hz = sparams.f0_hz;
c_limits = [];
switch lower_mode
    case 'phase'
        hold(ax_lower, 'on');
        spacer_handles = gobjects(n_ports, 1);
        for m = 1:n_ports
            width = 0.75;
            if m == element_idx, width = 2.2; end
            plot(ax_lower, f_mhz, rad2deg(angle(row(:, m))), '.', ...
                'Color', colors(m, :), 'MarkerSize', 2 + 2 * width);
            % Empty line styled like the |S| trace: legend tokens of marker-only
            % plots are narrower in newer releases, so the spacer legend uses these.
            spacer_handles(m) = plot(ax_lower, NaN, NaN, 'Color', colors(m, :), 'LineWidth', width, ...
                'Tag', 'width_spacer', 'HandleVisibility', 'off');
        end
        xline(ax_lower, f0_mhz, '--', 'Color', [0.3 0.3 0.3]);
        hold(ax_lower, 'off');
        % A hidden copy of the |S| legend reserves the same room on the right, so
        % both plot boxes have the same width (a hidden legend keeps its space).
        ghost = legend(ax_lower, spacer_handles, names, legend_args{:}, 'AutoUpdate', 'off');
        ghost.Visible = 'off';
        ghost.Tag = 'width_spacer';
        ax_lower.XLim = x_limits;
        ax_lower.YLim = [-180 180];
        ax_lower.YTick = -180:90:180;
        ax_lower.YTickLabelMode = 'auto';   % the matrix view leaves port-number labels
        ax_lower.XTickMode = 'auto';
        ax_lower.XTickLabelMode = 'auto';
        ax_lower.XLabel.String = 'Frequency (MHz)';
        ax_lower.YLabel.String = 'Phase (deg)';
        ax_lower.Title.String = '';
        ax_lower.YDir = 'normal';
        grid(ax_lower, 'on');
    case 'matrix'
        matrix_freq_hz = opts.matrix_freq_hz;
        if matrix_freq_hz / 1e6 < x_limits(1) || matrix_freq_hz / 1e6 > x_limits(2)
            matrix_freq_hz = sparams.f0_hz;
        end
        if isempty(opts.y_limits_db)
            band_db = 20 * log10(max(abs(sparams.S_band(:, :, in_span)), LOG_FLOOR));
            c_limits = local_auto_limits(band_db);
        else
            c_limits = opts.y_limits_db;
        end
        matrix_freq_hz = plot_sparams_matrix(ax_lower, sparams, element_idx, element_ports, ...
            matrix_freq_hz, c_limits);
        if matrix_freq_hz ~= sparams.f0_hz
            marker.Value = matrix_freq_hz / 1e6;
            marker.Visible = 'on';
        end
    otherwise
        error('plot_sparams_element:Mode', 'Unknown lower_mode ''%s''.', lower_mode);
end

% ── readout at f0 ──
s_nn = sparams.S0(element_idx, element_idx);
coupling = abs(sparams.S0(element_idx, :));
coupling(element_idx) = -Inf;
[strongest, strongest_idx] = max(coupling);
passive_vswr = (1 + abs(s_nn)) / (1 - abs(s_nn));
readout = sprintf('Port %d at %.6g MHz: |S%d,%d| = %.2f dB (VSWR %.2f, element alone); strongest coupling %.1f dB to port %d', ...
    port_n, f0_mhz, port_n, port_n, 20 * log10(max(abs(s_nn), LOG_FLOOR)), passive_vswr, ...
    20 * log10(max(strongest, LOG_FLOOR)), element_ports(strongest_idx));
if ~isnan(sparams.consistency_db(element_idx))
    readout = sprintf('%s; .ffs vs S: %+.3f dB', readout, sparams.consistency_db(element_idx));
end
info = struct('x_limits_mhz', x_limits, 'y_limits_db', y_limits, ...
    'auto_y_limits_db', auto_y_limits, 'matrix_freq_hz', matrix_freq_hz, 'c_limits_db', c_limits);
end


function limits = local_auto_limits(values_db)
% Round outward to 10 dB; the top never below 0 dB.
limits = [floor(min(values_db(:)) / 10) * 10, max(ceil(max(values_db(:)) / 10) * 10, 0)] + 0;   % + 0: no '-0'
if limits(1) >= limits(2), limits(1) = limits(2) - 10; end
end
