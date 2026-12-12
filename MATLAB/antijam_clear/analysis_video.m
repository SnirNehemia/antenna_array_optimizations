% ══════════════════════════════════════════════════════════════════
% ANALYSIS_VIDEO
% Watch the pattern adapt and the SINR follow, against the oracle.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam (clear rewrite)
% ══════════════════════════════════════════════════════════════════
%
% Reporting only. Renders one MP4 per example, each frame showing:
%
%   LEFT   the elevation cut of the radiation pattern at this step -- the beam
%          held on the signal, the null placed on the jammer, and the guard
%          sector shaded. The jammer marker turns hollow while it is silent.
%
%   RIGHT  output SINR so far for both approaches, the no-adaptation baseline
%          and the oracle ceiling, with the jammer's on periods shaded.
%
% Reading the two together is the point: the null appearing in the pattern and
% the SINR climbing to the oracle are the same event seen two ways.
%
% Run it: analysis_video
%
% ══════════════════════════════════════════════════════════════════

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
addpath(this_folder);
results_dir = fullfile(this_folder, 'results');
if ~exist(results_dir, 'dir'), mkdir(results_dir); end

% ────────────────────────── SETTINGS ──────────────────────────────

FORGETTING_LAMBDA        = 0.90;
COVARIANCE_HORIZON_STEPS = round(1 / (1 - FORGETTING_LAMBDA));
LOADING_FACTOR           = 30;

FRAMES_PER_SECOND = 8;
PATTERN_FLOOR_DBI = -40;

% Colours, set explicitly: the MATLAB session theme overrides figure colour on
% export regardless of the property, so nothing is left to the default.
COLOUR_QUIESCENT = [0.55 0.55 0.55];
COLOUR_APPROACH1 = [0.85 0.33 0.10];
COLOUR_APPROACH2 = [0.00 0.45 0.74];
COLOUR_ORACLE    = [0.00 0.00 0.00];
COLOUR_SIGNAL    = [0.00 0.50 0.00];
COLOUR_JAMMER    = [0.80 0.00 0.00];
GUARD_SHADE      = [0.93 0.93 0.85];
JAMMER_ON_SHADE  = [0.97 0.90 0.90];

% ────────────────────────── THE EXAMPLES ──────────────────────────
%
% Four, chosen to show a different thing each: the easy case working, the
% strong-signal case that used to fail, a sparse jammer, and a small array.

% Component 'Cross': the patches' own polarization -- CST's 'Copol' in these
% .txt exports is the weak one (8-34% of the radiated power).
examples = struct( ...
    'label',     {'A_easy_16el',              'B_strong_signal',          ...
                  'C_sparse_jammer',          'D_small_array'}, ...
    'folder',    {'spacing0.6',               'spacing0.6',               ...
                  'spacing0.6',               'patchs_with_monopoles'}, ...
    'component', {'Cross',                    'Cross',                    ...
                  'Cross',                    'Cross'}, ...
    'theta_deg', {30,                         30,                         ...
                  30,                         60}, ...
    'phi_deg',   {0,                          0,                          ...
                  0,                          45}, ...
    'sep_deg',   {25,                         45,                         ...
                  25,                         55}, ...   % patchs: 1.3 x its 40.8 deg guard
    'snr_db',    {0,                          20,                         ...
                  0,                          0}, ...
    'jnr_db',    {20,                         10,                         ...
                  20,                         20}, ...
    'duty',      {0.5,                        0.5,                        ...
                  0.25,                       0.5}, ...
    'caption',   {'the straightforward case', ...
                  'strong signal, weak jammer -- the case a power scan gets wrong', ...
                  'jammer transmitting only a quarter of the time', ...
                  'a 6-element array, 5 degrees of freedom'});

for example_index = 1:numel(examples)

    example = examples(example_index);
    fprintf('\n[%d/%d] %s -- %s\n', example_index, numel(examples), ...
        example.label, example.caption);

    array = make_array(fullfile(this_folder, '..', '..', 'data', example.folder), ...
                       example.component, example.theta_deg, example.phi_deg);

    scenario = make_scenario(array.profile, 'onoff', example.theta_deg, ...
                             example.phi_deg, example.sep_deg, example.snr_db, ...
                             example.jnr_db, FORGETTING_LAMBDA);

    % Override the duty cycle where the example calls for it.
    step_index_all = (0:scenario.n_steps - 1).';
    scenario.jammer_on = mod(step_index_all, scenario.onoff_period_steps) ...
                         < (example.duty * scenario.onoff_period_steps);

    results = run_closed_loop(array, scenario, FORGETTING_LAMBDA, ...
                              COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);

    % ── Pre-compute every pattern cut, so the frame loop only draws ──
    %
    % Computed on the full grid and then sliced to one cut for display: a
    % 181 x 360 surface per frame would exhaust getframe, and is not needed.
    phi_index   = nearest_index(array.phi_deg, example.phi_deg);
    n_theta     = numel(array.theta_deg);
    pattern_dbi = nan(n_theta, 3, scenario.n_steps);

    for step = 1:scenario.n_steps
        for approach = 1:3
            % conj() converts this folder's w (for y = w'x) into the convention
            % compute_array_factor expects -- see steering_vector.
            array_factor = compute_array_factor(conj(results.weights{approach}(:, step)), ...
                                                array.element_patterns);
            directivity  = compute_directivity_dbi_grid(array_factor, array.theta_deg, ...
                                                        array.phi_deg, []);
            pattern_dbi(:, approach, step) = directivity(:, phi_index);
        end
    end
    pattern_dbi = max(pattern_dbi, PATTERN_FLOOR_DBI);

    % ────────────────────────── RENDER ────────────────────────────

    video_path = fullfile(results_dir, sprintf('video_%s.mp4', example.label));
    writer = VideoWriter(video_path, 'MPEG-4');
    writer.FrameRate = FRAMES_PER_SECOND;
    writer.Quality   = 95;
    open(writer);

    figure_handle = figure('Color', 'w', 'Position', [80 80 1180 500]);

    sinr_low  = min([results.sinr_db(:); results.oracle_sinr_db]) - 2;
    sinr_high = max([results.sinr_db(:); results.oracle_sinr_db]) + 2;
    pattern_high = max(pattern_dbi(:)) + 3;

    for step = 1:scenario.n_steps

        clf(figure_handle);

        % ── LEFT: the pattern right now ──
        axes_pattern = subplot(1, 2, 1, 'Parent', figure_handle);
        set(axes_pattern, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
        hold(axes_pattern, 'on');

        guard_left  = max(example.theta_deg - array.profile.guard_deg, array.theta_deg(1));
        guard_right = min(example.theta_deg + array.profile.guard_deg, array.theta_deg(end));
        patch('Parent', axes_pattern, ...
              'XData', [guard_left guard_right guard_right guard_left], ...
              'YData', [PATTERN_FLOOR_DBI PATTERN_FLOOR_DBI pattern_high pattern_high], ...
              'FaceColor', GUARD_SHADE, 'EdgeColor', 'none');

        plot(axes_pattern, array.theta_deg, pattern_dbi(:, 1, step), ...
             'Color', COLOUR_QUIESCENT, 'LineWidth', 1.2);
        plot(axes_pattern, array.theta_deg, pattern_dbi(:, 3, step), ...
             'Color', COLOUR_APPROACH2, 'LineWidth', 1.5);
        plot(axes_pattern, array.theta_deg, pattern_dbi(:, 2, step), ...
             'Color', COLOUR_APPROACH1, 'LineWidth', 1.7);

        plot(axes_pattern, [example.theta_deg example.theta_deg], ...
             [PATTERN_FLOOR_DBI pattern_high], '--', 'Color', COLOUR_SIGNAL, 'LineWidth', 1.2);

        jammer_theta = scenario.jammer_theta_deg(step);
        if scenario.jammer_on(step)
            plot(axes_pattern, [jammer_theta jammer_theta], ...
                 [PATTERN_FLOOR_DBI pattern_high], '--', 'Color', COLOUR_JAMMER, 'LineWidth', 1.4);
            jammer_word = 'TRANSMITTING';
        else
            plot(axes_pattern, [jammer_theta jammer_theta], ...
                 [PATTERN_FLOOR_DBI pattern_high], ':', 'Color', COLOUR_JAMMER, 'LineWidth', 1.0);
            jammer_word = 'silent';
        end

        xlim(axes_pattern, [array.theta_deg(1) array.theta_deg(end)]);
        ylim(axes_pattern, [PATTERN_FLOOR_DBI pattern_high]);
        grid(axes_pattern, 'on');
        set(axes_pattern, 'GridColor', [0.85 0.85 0.85], 'Layer', 'top');
        xlabel(axes_pattern, 'elevation \theta [deg]', 'Color', 'k');
        ylabel(axes_pattern, 'directivity [dBi]', 'Color', 'k');
        title(axes_pattern, sprintf('%s  --  step %d, jammer %s', array.name, step, jammer_word), ...
              'Color', 'k', 'FontWeight', 'normal', 'Interpreter', 'none');

        % ── RIGHT: SINR so far ──
        axes_sinr = subplot(1, 2, 2, 'Parent', figure_handle);
        set(axes_sinr, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
        hold(axes_sinr, 'on');

        % Shade the intervals where the jammer is actually transmitting.
% Only up to the current step: a frame must not reveal the jammer's future
        % schedule, which the algorithm does not have either.
        jammer_so_far = double(scenario.jammer_on(1:step));
        on_edges = diff([0; jammer_so_far(:); 0]);
        starts   = find(on_edges == 1);
        stops    = min(find(on_edges == -1) - 1, step);
        for b = 1:numel(starts)
            patch('Parent', axes_sinr, ...
                  'XData', [starts(b) stops(b) stops(b) starts(b)], ...
                  'YData', [sinr_low sinr_low sinr_high sinr_high], ...
                  'FaceColor', JAMMER_ON_SHADE, 'EdgeColor', 'none');
        end

shown = 1:step;
        line_handles = gobjects(1, 4);
        line_handles(1) = plot(axes_sinr, shown, results.oracle_sinr_db(shown), ...
             'Color', COLOUR_ORACLE, 'LineWidth', 1.8);
        line_handles(2) = plot(axes_sinr, shown, results.sinr_db(shown, 1), ...
             'Color', COLOUR_QUIESCENT, 'LineWidth', 1.2);
        line_handles(3) = plot(axes_sinr, shown, results.sinr_db(shown, 3), ...
             'Color', COLOUR_APPROACH2, 'LineWidth', 1.5);
        line_handles(4) = plot(axes_sinr, shown, results.sinr_db(shown, 2), ...
             'Color', COLOUR_APPROACH1, 'LineWidth', 1.7);

        xlim(axes_sinr, [1 scenario.n_steps]);
        ylim(axes_sinr, [sinr_low sinr_high]);
        grid(axes_sinr, 'on');
        set(axes_sinr, 'GridColor', [0.85 0.85 0.85], 'Layer', 'top');
        xlabel(axes_sinr, 'step', 'Color', 'k');
        ylabel(axes_sinr, 'output SINR [dB]', 'Color', 'k');
title(axes_sinr, 'output SINR (shaded = jammer transmitting)', ...
              'Color', 'k', 'FontWeight', 'normal', 'Interpreter', 'none');

% Handles passed explicitly: the shading patches were added to these axes
        % first, and legend would otherwise label them instead of the lines.
        legend_handle = legend(axes_sinr, line_handles, ...
            {'oracle (achievable)', 'no adaptation', 'Approach 2: max SINR', ...
             'Approach 1: detect and null'}, 'Location', 'southeast');
        set(legend_handle, 'TextColor', 'k', 'Color', 'w', 'EdgeColor', [0.7 0.7 0.7]);

        drawnow;
        writeVideo(writer, getframe(figure_handle));
    end

    close(writer);
    close(figure_handle);
    fprintf('  saved %s  (%d frames)\n', video_path, scenario.n_steps);

    % Windows does not reclaim the previous render's pages immediately, and
    % consecutive renders otherwise grow until they fail. A short pause between
    % examples is enough.
    pause(2);
end

fprintf('\nDone. Videos are in %s\n', results_dir);
