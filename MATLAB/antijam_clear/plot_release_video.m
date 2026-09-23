function video_path = plot_release_video(array, scenario, results, video_path, ...
                                         first_scored_step, description)
% ══════════════════════════════════════════════════════════════════
% PLOT_RELEASE_VIDEO
% What holding the null through a silence costs, drawn step by step.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam (clear rewrite)
% ══════════════════════════════════════════════════════════════════
%
%   video_path = PLOT_RELEASE_VIDEO(array, scenario, results, video_path, ...
%                                   first_scored_step, description)
%
%   Reporting only. Renders one MP4, and its last frame as a PNG beside it.
%   Each frame has three panels:
%
%   LEFT          the elevation cut of the pattern at this step: the plain beam,
%                 Approach 1 holding its null, Approach 1 with the null released
%                 on exactly the silent steps, and Approach 2.
%   TOP RIGHT     output SINR so far for all of them against the oracle, jammer
%                 bursts shaded.
%   BOTTOM RIGHT  the same, as GAP TO THE ORACLE on a zoomed axis. A held null
%                 on a large array costs tenths of a dB, which is invisible on
%                 the SINR axis and plain on this one.
%
%   The readout under the SINR panel is the running release worth: mean gap of
%   the held null minus mean gap of the released one, over the scored steps so
%   far -- the same quantity analysis_onoff reports as release_bound_db.
%
%   The released line READS THE TRUTH -- it releases on exactly the steps the
%   jammer is silent. It is a ceiling on any release rule, drawn; no algorithm
%   produced it.
%
%   Inputs:
%       array             : struct from make_array.
%       scenario          : struct from make_scenario. TRUTH. Reporting only.
%       results           : struct from run_closed_loop (uses weights, sinr_db,
%                           oracle_sinr_db).
%       video_path        : output .mp4 path. The PNG goes beside it, named
%                           frame_* for video_*.
%       first_scored_step : steps before this are drawn but not counted in the
%                           readout -- the same start-up rule as the analysis.
%       description       : one line of text for the top of every frame.
%
%   Outputs:
%       video_path : the path written, for printing.

% ────────────────────────── CONSTANTS ─────────────────────────────

FRAMES_PER_SECOND = 8;
PATTERN_FLOOR_DBI = -40;

% The gap axis is sized to Approach 1's largest gap, with headroom: never
% smaller than the first -- so a 0.1 dB cost is still a visible band -- and never
% larger than the second, so one bad step cannot flatten everything else.
MIN_GAP_AXIS_DB = 0.5;
MAX_GAP_AXIS_DB = 10.0;

COLOURS = struct('quiescent', [0.55 0.55 0.55], 'approach1', [0.85 0.33 0.10], ...
                 'released', [0.47 0.11 0.60], 'approach2', [0.00 0.45 0.74], ...
                 'oracle', [0 0 0], ...
                 'signal', [0 0.5 0], 'jammer', [0.8 0 0], ...
                 'guard', [0.93 0.93 0.85], 'jammer_on', [0.97 0.90 0.90]);

signal_theta_deg = array.profile.signal_theta_deg;
signal_phi_deg   = array.profile.signal_phi_deg;

% ────────────────────────── THE RELEASED BOUND ────────────────────

is_silent        = ~scenario.jammer_on(:);
released_weights = results.weights{2};
released_weights(:, is_silent) = results.weights{1}(:, is_silent);
released_sinr_db = results.sinr_db(:, 2);
released_sinr_db(is_silent) = results.sinr_db(is_silent, 1);

held_gap_db     = results.oracle_sinr_db - results.sinr_db(:, 2);
released_gap_db = results.oracle_sinr_db - released_sinr_db;

% ────────────────────────── PATTERN CUTS ──────────────────────────

phi_index   = nearest_index(array.phi_deg, signal_phi_deg);
weight_sets = {results.weights{1}, results.weights{2}, released_weights, results.weights{3}};
pattern_dbi = nan(numel(array.theta_deg), 4, scenario.n_steps);
for step = 1:scenario.n_steps
    for k = 1:4
        % conj(): this folder's w is for y = w'x -- see steering_vector.
        array_factor = compute_array_factor(conj(weight_sets{k}(:, step)), ...
                                            array.element_patterns);
        directivity  = compute_directivity_dbi_grid(array_factor, array.theta_deg, ...
                                                    array.phi_deg, []);
        pattern_dbi(:, k, step) = directivity(:, phi_index);
    end
end
pattern_dbi  = max(pattern_dbi, PATTERN_FLOOR_DBI);

% ────────────────────────── AXES THAT DO NOT MOVE ─────────────────

pattern_high = max(pattern_dbi(:)) + 3;
sinr_low     = min([results.sinr_db(:); results.oracle_sinr_db]) - 2;
sinr_high    = max([results.sinr_db(:); results.oracle_sinr_db]) + 2;
guard_left   = max(signal_theta_deg - array.profile.guard_deg, array.theta_deg(1));
guard_right  = min(signal_theta_deg + array.profile.guard_deg, array.theta_deg(end));

step_number = (1:scenario.n_steps).';
is_scored   = step_number >= first_scored_step;
gap_high    = min(MAX_GAP_AXIS_DB, max(MIN_GAP_AXIS_DB, 1.2 * max(held_gap_db(is_scored))));

% ────────────────────────── RENDER ────────────────────────────────

writer = VideoWriter(video_path, 'MPEG-4');
writer.FrameRate = FRAMES_PER_SECOND;
writer.Quality   = 95;
open(writer);
figure_handle = figure('Color', 'w', 'Position', [60 60 1240 640]);

for step = 1:scenario.n_steps
    clf(figure_handle);

    % ── LEFT: the pattern right now ──
    axes_pattern = subplot(2, 2, [1 3], 'Parent', figure_handle);
    set(axes_pattern, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
    hold(axes_pattern, 'on');
    patch('Parent', axes_pattern, ...
          'XData', [guard_left guard_right guard_right guard_left], ...
          'YData', [PATTERN_FLOOR_DBI PATTERN_FLOOR_DBI pattern_high pattern_high], ...
          'FaceColor', COLOURS.guard, 'EdgeColor', 'none');
    plot(axes_pattern, array.theta_deg, pattern_dbi(:, 1, step), ...
         'Color', COLOURS.quiescent, 'LineWidth', 1.2);
    plot(axes_pattern, array.theta_deg, pattern_dbi(:, 4, step), ...
         'Color', COLOURS.approach2, 'LineWidth', 1.3);
    plot(axes_pattern, array.theta_deg, pattern_dbi(:, 2, step), ...
         'Color', COLOURS.approach1, 'LineWidth', 1.7);
    plot(axes_pattern, array.theta_deg, pattern_dbi(:, 3, step), ...
         'Color', COLOURS.released, 'LineWidth', 1.6, 'LineStyle', '--');
    plot(axes_pattern, [signal_theta_deg signal_theta_deg], ...
         [PATTERN_FLOOR_DBI pattern_high], '--', 'Color', COLOURS.signal, 'LineWidth', 1.2);

    jammer_theta = scenario.jammer_theta_deg(step);
    if scenario.jammer_on(step)
        plot(axes_pattern, [jammer_theta jammer_theta], [PATTERN_FLOOR_DBI pattern_high], ...
             '--', 'Color', COLOURS.jammer, 'LineWidth', 1.4);
        jammer_word = 'TRANSMITTING';
    else
        plot(axes_pattern, [jammer_theta jammer_theta], [PATTERN_FLOOR_DBI pattern_high], ...
             ':', 'Color', COLOURS.jammer, 'LineWidth', 1.0);
        jammer_word = 'silent';
    end
    xlim(axes_pattern, [array.theta_deg(1) array.theta_deg(end)]);
    ylim(axes_pattern, [PATTERN_FLOOR_DBI pattern_high]);
    grid(axes_pattern, 'on');
    set(axes_pattern, 'GridColor', [0.85 0.85 0.85], 'Layer', 'top');
    xlabel(axes_pattern, 'elevation \theta [deg]', 'Color', 'k');
    ylabel(axes_pattern, 'directivity [dBi]', 'Color', 'k');
    title(axes_pattern, sprintf('step %d, jammer %s', step, jammer_word), ...
          'Color', 'k', 'FontWeight', 'normal', 'Interpreter', 'none');

    % Shade only up to the current step: a frame must not reveal the future.
    on_edges = diff([0; double(scenario.jammer_on(1:step)); 0]);
    starts   = find(on_edges == 1);
    stops    = min(find(on_edges == -1) - 1, step);
    shown    = 1:step;

    % ── TOP RIGHT: SINR so far ──
    axes_sinr = subplot(2, 2, 2, 'Parent', figure_handle);
    set(axes_sinr, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
    hold(axes_sinr, 'on');
    shade_bursts(axes_sinr, starts, stops, [sinr_low sinr_high], COLOURS.jammer_on);
    line_handles = gobjects(1, 5);
    line_handles(1) = plot(axes_sinr, shown, results.oracle_sinr_db(shown), ...
                           'Color', COLOURS.oracle, 'LineWidth', 1.8);
    line_handles(2) = plot(axes_sinr, shown, results.sinr_db(shown, 1), ...
                           'Color', COLOURS.quiescent, 'LineWidth', 1.2);
    line_handles(3) = plot(axes_sinr, shown, results.sinr_db(shown, 2), ...
                           'Color', COLOURS.approach1, 'LineWidth', 1.7);
    line_handles(5) = plot(axes_sinr, shown, results.sinr_db(shown, 3), ...
                           'Color', COLOURS.approach2, 'LineWidth', 1.3);
    line_handles(4) = plot(axes_sinr, shown, released_sinr_db(shown), ...
                           'Color', COLOURS.released, 'LineWidth', 1.6, 'LineStyle', '--');
    xlim(axes_sinr, [1 scenario.n_steps]);
    ylim(axes_sinr, [sinr_low sinr_high]);
    grid(axes_sinr, 'on');
    set(axes_sinr, 'GridColor', [0.85 0.85 0.85], 'Layer', 'top');
    ylabel(axes_sinr, 'output SINR [dB]', 'Color', 'k');
    title(axes_sinr, 'output SINR (shaded = jammer transmitting)', ...
          'Color', 'k', 'FontWeight', 'normal', 'Interpreter', 'none');

    % Handles passed explicitly, or legend labels the shading patches instead.
    legend_handle = legend(axes_sinr, line_handles, ...
        {'oracle (achievable)', 'no adaptation', 'Approach 1: holds the null', ...
         'Approach 1 + perfect release (bound)', 'Approach 2: max SINR'}, ...
        'Location', 'southeast', 'FontSize', 7);
    set(legend_handle, 'TextColor', 'k', 'Color', 'w', 'EdgeColor', [0.7 0.7 0.7]);

    % ── BOTTOM RIGHT: gap to the oracle, zoomed ──
    axes_gap = subplot(2, 2, 4, 'Parent', figure_handle);
    set(axes_gap, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
    hold(axes_gap, 'on');
    shade_bursts(axes_gap, starts, stops, [0 gap_high], COLOURS.jammer_on);
    plot(axes_gap, shown, held_gap_db(shown), 'Color', COLOURS.approach1, 'LineWidth', 1.7);
    plot(axes_gap, shown, released_gap_db(shown), 'Color', COLOURS.released, ...
         'LineWidth', 1.6, 'LineStyle', '--');
    xlim(axes_gap, [1 scenario.n_steps]);
    ylim(axes_gap, [0 gap_high]);
    grid(axes_gap, 'on');
    set(axes_gap, 'GridColor', [0.85 0.85 0.85], 'Layer', 'top');
    xlabel(axes_gap, 'step', 'Color', 'k');
    ylabel(axes_gap, 'below oracle [dB]', 'Color', 'k');

    counted = is_scored & (step_number <= step);
    if any(counted)
        held_mean     = mean(held_gap_db(counted));
        released_mean = mean(released_gap_db(counted));
        readout = sprintf(['steps %d-%d:  held %.2f dB below the oracle,  released %.2f  ' ...
                           '->  release worth %.2f dB'], first_scored_step, step, ...
                          held_mean, released_mean, held_mean - released_mean);
    else
        readout = sprintf('gap to the oracle (the readout starts at step %d)', first_scored_step);
    end
    title(axes_gap, readout, 'Color', 'k', 'FontWeight', 'bold', 'Interpreter', 'none');

    sgtitle(figure_handle, description, 'Color', 'k', 'FontSize', 11, 'Interpreter', 'none');

    drawnow;
    writeVideo(writer, getframe(figure_handle));
end

close(writer);

% The last frame as a still, for the documents. Explicit background: the session
% theme otherwise leaks into the export.
[video_folder, video_name] = fileparts(video_path);
frame_path = fullfile(video_folder, [strrep(video_name, 'video_', 'frame_') '.png']);
exportgraphics(figure_handle, frame_path, 'BackgroundColor', 'white', 'Resolution', 150);
close(figure_handle);
end


function shade_bursts(axes_handle, starts, stops, y_limits, colour)
% Shade the steps on which the jammer transmitted.
for b = 1:numel(starts)
    patch('Parent', axes_handle, 'XData', [starts(b) stops(b) stops(b) starts(b)], ...
          'YData', [y_limits(1) y_limits(1) y_limits(2) y_limits(2)], ...
          'FaceColor', colour, 'EdgeColor', 'none');
end
end
