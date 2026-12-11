function summary = plot_scan_sweep(ax_map, ax_eta, ax_gamma, sweep, element_idx, element_ports, beam_theta_phi_deg)
% PLOT_SCAN_SWEEP  Scan-blindness assessment plots for a scan_sweep result.
%
%   summary = PLOT_SCAN_SWEEP(ax_map, ax_eta, ax_gamma, sweep, element_idx, ...
%                             element_ports, beam_theta_phi_deg)
%
%   ax_map   : worst VSWR over the driven ports vs (phi0, theta0). The colour
%              scale runs from 1 to the flag threshold (raised to the largest
%              value seen, capped at VSWR_DISPLAY_MAX), so the top colour always
%              means "at or above the threshold"; |Gamma| >= 1 is drawn at the
%              cap. Plus the threshold contour, '+' at the current beam
%              direction and 'x' at the worst point.
%   ax_eta   : eta_scan (%) vs theta0 on PHI_CUTS_DEG cuts and the worst over phi0.
%   ax_gamma : |Gamma_n| (dB) of element element_idx vs theta0 on the same cuts,
%              with the flag threshold.
%
%   Inputs:
%       ax_map, ax_eta, ax_gamma : axes to draw into (cleared first).
%       sweep              : struct from scan_sweep.
%       element_idx        : 1-based element for ax_gamma.
%       element_ports      : (N x 1) CST port numbers, for labels.
%       beam_theta_phi_deg : [theta phi] of the current beam peak, or [] for none.
%
%   Outputs:
%       summary : cell of text lines (worst point, min eta_scan, fraction above).
%
%   Part of: Antenna Array Pattern Optimization Tool (tuner S-parameter work, WP8).

VSWR_DISPLAY_MAX = 6;
PHI_CUTS_DEG = [0 45 90 135];
deg = char(176);
th = char(952);  ph = char(966);  eta = char(951);  gam = char(915);
th0 = [th char(8320)];  ph0 = [ph char(8320)];   % plain-text θ₀ φ₀ for the summary label

theta0 = sweep.theta0_deg;
phi0   = sweep.phi0_deg;

% ── map ──
cla(ax_map);
finite = sweep.vswr_max(isfinite(sweep.vswr_max));
color_top = sweep.vswr_threshold;
if ~isempty(finite), color_top = max(color_top, max(finite)); end
color_top = min(color_top, VSWR_DISPLAY_MAX);
display = sweep.vswr_max;
display(display > color_top) = color_top;
h = imagesc(ax_map, phi0, theta0, display);
h.AlphaData = ~isnan(display);
ax_map.YDir = 'reverse';
caxis(ax_map, [1 color_top]);   % [MATLAB] caxis (clim is R2022a+)
colormap(ax_map, parula(256));
cb = colorbar(ax_map);
cb.Label.String = sprintf('worst VSWR of driven ports (top colour: %s %.2f)', char(8805), color_top);
hold(ax_map, 'on');
if any(sweep.above(:)) && ~all(sweep.above(:))
    contour(ax_map, phi0, theta0, double(sweep.above), [0.5 0.5], 'Color', [1 0.2 0.2], 'LineWidth', 1.8);
end
if ~isempty(beam_theta_phi_deg)
    plot(ax_map, beam_theta_phi_deg(2), beam_theta_phi_deg(1), '+', 'Color', [1 1 1], ...
        'MarkerSize', 14, 'LineWidth', 2);
end
plot(ax_map, sweep.worst.phi0_deg, sweep.worst.theta0_deg, 'x', 'Color', [1 0.2 0.2], ...
    'MarkerSize', 12, 'LineWidth', 2);
hold(ax_map, 'off');
ax_map.XLim = [phi0(1) phi0(end)] + [-0.5 0.5] * max(mean(diff(phi0)), 1);
ax_map.YLim = [theta0(1) theta0(end)] + [-0.5 0.5] * max(mean(diff(theta0)), 1);
ax_map.XLabel.String = ['beam ' ph '_0 (' deg ')'];
ax_map.YLabel.String = ['beam ' th '_0 (' deg ')'];
ax_map.Title.String = sprintf('Worst VSWR vs beam direction (red: VSWR %s %.2f; + current beam, x worst)', ...
    char(8805), sweep.vswr_threshold);
ax_map.Title.Interpreter = 'none';

% ── cuts ──
cut_idx = arrayfun(@(p) nearest(phi0, p), PHI_CUTS_DEG);
colors = lines(numel(cut_idx));
cla(ax_eta);  cla(ax_gamma);
hold(ax_eta, 'on');  hold(ax_gamma, 'on');
names = cell(1, numel(cut_idx) + 1);
for c = 1:numel(cut_idx)
    j = cut_idx(c);
    plot(ax_eta, theta0, 100 * sweep.eta_scan(:, j), 'Color', colors(c, :), 'LineWidth', 1.2);
    gamma_db = 20 * log10(squeeze(sweep.gamma_mag(element_idx, :, j)));
    plot(ax_gamma, theta0, gamma_db, 'Color', colors(c, :), 'LineWidth', 1.2);
    names{c} = sprintf('%s_0 = %g%s', ph, phi0(j), deg);
end
plot(ax_eta, theta0, 100 * min(sweep.eta_scan, [], 2), 'k--', 'LineWidth', 1.4, 'Color', [0.6 0.6 0.6]);
names{end} = ['worst over ' ph '_0'];
yline(ax_gamma, 20 * log10(sweep.gamma_threshold), '--', 'Color', [1 0.2 0.2]);
hold(ax_eta, 'off');  hold(ax_gamma, 'off');
legend(ax_eta, names, 'Location', 'southwest', 'FontSize', 8, 'Box', 'off');
grid(ax_eta, 'on');  grid(ax_gamma, 'on');
ax_eta.XLim = theta0([1 end]);  ax_gamma.XLim = theta0([1 end]);
ax_eta.YLabel.String = [eta '_{scan} (%)'];
ax_eta.Title.String = 'Scan efficiency vs beam elevation';
ax_gamma.XLabel.String = ['beam ' th '_0 (' deg ')'];
ax_gamma.YLabel.String = sprintf('|%s| (dB)', gam);
ax_gamma.Title.String = sprintf('Element %d [port %d]: scan reflection (red: flag threshold)', ...
    element_idx - 1, element_ports(element_idx));

% ── summary ──
w = sweep.worst;
if isnan(w.gamma)
    worst_text = 'no port above the drive floor';
else
    if isinf(w.vswr)
        vswr_text = sprintf('|%s| %s 1 (reverse power)', gam, char(8805));
    else
        vswr_text = sprintf('VSWR %.2f (|%s| = %.3f)', w.vswr, gam, w.gamma);
    end
    worst_text = sprintf('%s at %s = %g%s, %s = %g%s', vswr_text, th0, w.theta0_deg, deg, ph0, w.phi0_deg, deg);
end
summary = { ...
    sprintf('%d beam directions: %s %g%s%g%s, %s %g%s%g%s; amplitude taper = current |w|, phase-only steering.', ...
        numel(sweep.vswr_max), th0, theta0(1), char(8211), theta0(end), deg, ph0, phi0(1), char(8211), phi0(end), deg), ...
    sprintf('Worst: %s.   Min %s_scan: %.3f %% at %s = %g%s, %s = %g%s.   Above VSWR %.2f: %.1f %% of the scan cone (solid angle).', ...
        worst_text, eta, 100 * sweep.min_eta.eta_scan, th0, sweep.min_eta.theta0_deg, deg, ph0, sweep.min_eta.phi0_deg, deg, ...
        sweep.vswr_threshold, 100 * sweep.frac_above)};
end


function idx = nearest(values, target)
[~, idx] = min(abs(values - target));
end
