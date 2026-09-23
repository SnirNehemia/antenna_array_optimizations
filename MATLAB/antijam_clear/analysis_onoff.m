% ══════════════════════════════════════════════════════════════════
% ANALYSIS_ONOFF
% Two questions about the on/off jammer: is holding the null free, and what
% is the covariance memory actually for?
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam (clear rewrite)
% ══════════════════════════════════════════════════════════════════
%
% Reporting only. Nothing here is part of the method -- it runs the same
% run_closed_loop the demo runs and scores the weights it applied.
%
% THREE PARTS:
%
%   1. ONSET ANATOMY. When the jammer switches on, which line falls, how far,
%      and for how long? Run on the four examples analysis_video renders, so
%      the numbers can be read against the videos.
%
%      Then what sets Approach 2's dip: the same runs repeated across the
%      diagonal loading factor.
%
%   2. MEMORY SWEEP. The algorithm's lambda from 0 (no memory) to 0.95, with
%      the scenario's timing held FIXED -- it is built at the delivered lambda,
%      so every run faces the same 20-step on/off pattern and only the method's
%      memory changes. Eight configurations across three arrays, three seeds.
%
%      Each row also carries RELEASE_BOUND_DB: how much the mean gap to the
%      oracle would shrink if the weights were swapped for the plain beam on
%      exactly the steps where the jammer is silent. That swap uses the truth,
%      so it is a ceiling on any release rule, not a rule.
%
%      Then the reason no memory fails: a run with no jammer at all, counting
%      how often the detector invents one at each lambda.
%
%   3. VIDEO E. The release bound drawn against the held null, on the array
%      where it matters most.
%
% Run it: analysis_onoff        (about 40 minutes, almost all of it Part 2)
%
% ══════════════════════════════════════════════════════════════════

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
addpath(this_folder);
results_dir = fullfile(this_folder, 'results');
if ~exist(results_dir, 'dir'), mkdir(results_dir); end

% ────────────────────────── SETTINGS ──────────────────────────────

% The delivered configuration. The scenario is always built with this lambda,
% so its on/off timing never changes while the method's lambda is swept.
DELIVERED_LAMBDA = 0.90;
LOADING_FACTOR   = 30;

SWEPT_LAMBDAS = [0, 0.5, 0.7, 0.8, 0.9, 0.95];
SEEDS         = [20260912, 7, 101];

% Steps before this are not scored: the first on/off period, the same for every
% lambda, so no lambda is credited or charged for its start-up.
FIRST_SCORED_STEP = 21;

% Same definition as analysis_metrics: within 3 dB of the oracle counts as on
% track.
TRACKING_TOLERANCE_DB = 3.0;

% Burst start = the first three steps after the jammer switches on.
ONSET_WINDOW_STEPS = 3;

% ────────────────────────── THE CONFIGURATIONS ────────────────────

video_examples = struct( ...
    'label',  {'A_easy_16el', 'B_strong_signal', 'C_sparse_jammer', 'D_small_array'}, ...
    'folder', {'spacing0.6',  'spacing0.6',      'spacing0.6',      'patchs_with_monopoles'}, ...
    'theta_deg', {30, 30, 30, 60},  'phi_deg', {0, 0, 0, 45},  'sep_deg', {25, 45, 25, 40}, ...
    'snr_db', {0, 20, 0, 0},  'jnr_db', {20, 10, 20, 20},  'duty', {0.5, 0.5, 0.25, 0.5});

sweep_cells = struct( ...
    'folder', {'spacing0.6', 'spacing0.6', 'spacing0.6', 'spacing0.6_disturbed3', ...
               'patchs_with_monopoles', 'patchs_with_monopoles', ...
               'patchs_with_monopoles', 'patchs_with_monopoles'}, ...
    'theta_deg', {30, 30, 30, 30, 60, 60, 60, 60}, ...
    'phi_deg',   {0, 0, 0, 0, 45, 45, 45, 45}, ...
    'sep_deg',   {25, 45, 25, 25, 40, 40, 40, 40}, ...
    'snr_db',    {0, 20, 0, 0, 0, 0, 0, 20}, ...
    'jnr_db',    {20, 10, 3, 20, 20, 20, 3, 10}, ...
    'duty',      {0.5, 0.5, 0.5, 0.5, 0.5, 0.25, 0.5, 0.5});

arrays = containers.Map();

%% ────────────────────────── PART 1: ONSET ANATOMY ───────────────

fprintf('PART 1 -- which line falls when the jammer switches on\n');
line_names = {'no adaptation', 'Approach 1', 'Approach 2', 'oracle'};

for example = video_examples
    array    = get_array(arrays, this_folder, example);
    scenario = build_scenario(array, example, DELIVERED_LAMBDA);
    results  = run_closed_loop(array, scenario, DELIVERED_LAMBDA, ...
                               round(1 / (1 - DELIVERED_LAMBDA)), LOADING_FACTOR);

    sinr_db  = [results.sinr_db, results.oracle_sinr_db];
    is_on    = scenario.jammer_on(:);
    onsets   = find(diff([0; is_on]) == 1);
    returns  = onsets(onsets > 1);      % bursts that follow a silence

    fprintf('\n  %s -- mean SINR [dB] around the %d returns of the jammer\n', ...
            example.label, numel(returns));
    fprintf('  %-14s %10s | %8s %8s %8s %8s\n', '', 'before', 'onset', '+1', '+2', '+5');
    for i = 1:4
        fprintf('  %-14s %10.2f | %8.2f %8.2f %8.2f %8.2f\n', line_names{i}, ...
            mean(sinr_db(returns - 1, i)), mean(sinr_db(returns, i)), ...
            mean(sinr_db(returns + 1, i)), mean(sinr_db(returns + 2, i)), ...
            mean(sinr_db(min(returns + 5, scenario.n_steps), i)));
    end
    fprintf('  step 1, empty memory:  Approach 1 %.2f   Approach 2 %.2f   oracle %.2f\n', ...
            sinr_db(1, 2), sinr_db(1, 3), sinr_db(1, 4));
end

% ── What sets Approach 2's dip: the loading, more than the memory ──
%
% Approach 1 never inverts the covariance, so loading cannot affect it. Approach
% 2's gap is split into bursts (jammed), their first three steps (onset) and
% silences, across the loading factor, at the delivered lambda.
LOADING_CHECK_FACTORS = [1, 3, 10, 30, 100];
fprintf('\n  Approach 2 gap to oracle [dB] against diagonal loading, mean of %d seeds\n', ...
        numel(SEEDS));
fprintf('  %-22s %8s | %8s %8s %8s %13s\n', 'array', 'loading', 'jammed', 'onset', ...
        'silent', 'onset excess');
for example = video_examples([1 4])
    array = get_array(arrays, this_folder, example);
    for loading_factor = LOADING_CHECK_FACTORS
        summed = zeros(3, 11);
        for seed = SEEDS
            scenario = build_scenario(array, example, DELIVERED_LAMBDA);
            scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
            results = run_closed_loop(array, scenario, DELIVERED_LAMBDA, ...
                                      round(1 / (1 - DELIVERED_LAMBDA)), loading_factor);
            summed  = summed + score_onoff(results, scenario, FIRST_SCORED_STEP, ...
                                           TRACKING_TOLERANCE_DB, ONSET_WINDOW_STEPS);
        end
        averaged = summed / numel(SEEDS);
        fprintf('  %-22s %8g | %8.2f %8.2f %8.2f %13.2f\n', array.name, loading_factor, ...
                averaged(3, 7), averaged(3, 6), averaged(3, 8), averaged(3, 6) - averaged(3, 7));
    end
end

%% ────────────────────────── PART 2: MEMORY SWEEP ────────────────

fprintf('\nPART 2 -- what the covariance memory is for\n');

csv_path = fullfile(results_dir, 'onoff_memory_sweep.csv');
file_id  = fopen(csv_path, 'w');
fprintf(file_id, ['array,n_elements,snr_db,jnr_db,duty,lambda,approach,mean_sinr_db,' ...
                  'oracle_db,gap_db,track_pct,worst_gap_db,onset_gap_db,on_gap_db,' ...
                  'off_gap_db,released_pct,unprotected_pct,release_bound_db\n']);

for cell_spec = sweep_cells
    array = get_array(arrays, this_folder, cell_spec);

    for lambda = SWEPT_LAMBDAS
        horizon_steps = round(1 / (1 - lambda));
        summed = zeros(3, 11);

        for seed = SEEDS
            scenario = build_scenario(array, cell_spec, DELIVERED_LAMBDA);
            scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);

            results = run_closed_loop(array, scenario, lambda, horizon_steps, LOADING_FACTOR);
            summed  = summed + score_onoff(results, scenario, FIRST_SCORED_STEP, ...
                                           TRACKING_TOLERANCE_DB, ONSET_WINDOW_STEPS);
        end
        averaged = summed / numel(SEEDS);

        for approach = 1:3
            fprintf(file_id, '%s,%d,%g,%g,%g,%g,%s%s\n', array.name, array.n_elements, ...
                cell_spec.snr_db, cell_spec.jnr_db, cell_spec.duty, lambda, ...
                results.names{approach}, sprintf(',%.3f', averaged(approach, :)));
        end

        fprintf(['  %-22s S%3d J%3d duty %.2f  lambda %.2f | A1 gap %5.2f track %5.1f ' ...
                 'off %5.2f released %5.1f%% bound %4.2f | A2 gap %5.2f onset %5.2f\n'], ...
            array.name, cell_spec.snr_db, cell_spec.jnr_db, cell_spec.duty, lambda, ...
            averaged(2, 3), averaged(2, 4), averaged(2, 8), averaged(2, 9), averaged(2, 11), ...
            averaged(3, 3), averaged(3, 6));
    end
end
fclose(file_id);
fprintf('  saved %s\n', csv_path);

% ── Why no memory fails ──
%
% A run in which the jammer NEVER transmits, so every detection is false. The
% source threshold is (noise floor) x (Marchenko-Pastur edge). The edge is right
% for any snapshot count; the noise floor -- the median of the smaller half of
% the eigenvalues -- is only right once the covariance has averaged enough, and
% a floor that reads low puts the threshold inside the noise.
example  = video_examples(1);
array    = get_array(arrays, this_folder, example);
fprintf('\n  No jammer at all, %s: how often does the detector report one?\n', array.name);
fprintf('  %8s | %14s %16s\n', 'lambda', 'noise floor', 'false detections');
for lambda = SWEPT_LAMBDAS
    false_detections = 0;
    floor_estimates  = [];
    for seed = SEEDS
        scenario = build_scenario(array, example, DELIVERED_LAMBDA);
        scenario.jammer_on(:)  = false;
        scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
        covariance = [];
        for step = 1:scenario.n_steps
            covariance = sample_covariance(covariance, ...
                                           simulate_snapshots(scenario, step, array), lambda);
            if step < FIRST_SCORED_STEP
                continue
            end
            estimate         = estimate_jammer_angle(covariance, array);
            false_detections = false_detections + estimate.is_present;
            floor_estimates  = [floor_estimates; noise_floor_power(covariance)]; %#ok<AGROW>
        end
    end
    fprintf('  %8.2f | %8.2f of %.2f %15.1f%%\n', lambda, mean(floor_estimates), ...
            scenario.noise_power, 100 * false_detections / numel(floor_estimates));
end

%% ────────────────────────── PART 3: VIDEO E ─────────────────────

fprintf('\nPART 3 -- the release bound, drawn\n');
example      = video_examples(4);
example.duty = 0.25;
array    = get_array(arrays, this_folder, example);
scenario = build_scenario(array, example, DELIVERED_LAMBDA);
results  = run_closed_loop(array, scenario, DELIVERED_LAMBDA, ...
                           round(1 / (1 - DELIVERED_LAMBDA)), LOADING_FACTOR);
render_release_video(array, scenario, results, example.theta_deg, example.phi_deg, ...
                     fullfile(results_dir, 'video_E_null_release.mp4'));

fprintf('\nDone.\n');


%% ────────────────────────── HELPERS ──────────────────────────────

function array = get_array(arrays, this_folder, spec)
% Load each (array, target) once; loading the CST files dominates short runs.
key = sprintf('%s|%g|%g', spec.folder, spec.theta_deg, spec.phi_deg);
if ~isKey(arrays, key)
    arrays(key) = make_array(fullfile(this_folder, '..', '..', 'data', spec.folder), ...
                             'Copol', spec.theta_deg, spec.phi_deg);
end
array = arrays(key);
end


function scenario = build_scenario(array, spec, delivered_lambda)
% An on/off scenario at the requested duty cycle, timed by the DELIVERED lambda.
scenario = make_scenario(array.profile, 'onoff', spec.theta_deg, spec.phi_deg, ...
                         spec.sep_deg, spec.snr_db, spec.jnr_db, delivered_lambda);
step_index = (0:scenario.n_steps - 1).';
scenario.jammer_on = mod(step_index, scenario.onoff_period_steps) ...
                     < (spec.duty * scenario.onoff_period_steps);
end


function scores = score_onoff(results, scenario, first_scored_step, ...
                              tolerance_db, onset_window_steps)
% One row per approach, eleven columns -- the CSV columns after 'approach'.
%
% RELEASED / UNPROTECTED: the share of silent (transmitting) steps on which
% Approach 1 had dropped its null. The first is the release this version cannot
% do; the second is a burst met with no null at all.
%
% RELEASE BOUND: swap in the plain beam on exactly the silent steps, re-score,
% and report how much the mean gap falls. It reads the truth -- a ceiling.
step_number = (1:scenario.n_steps).';
is_on       = scenario.jammer_on(:);
is_scored   = step_number >= first_scored_step;
is_silent   = is_scored & ~is_on;
is_jammed   = is_scored & is_on;

onsets        = find(diff([0; is_on]) == 1);
onsets        = onsets(onsets >= first_scored_step);
onset_steps   = onsets + (0:onset_window_steps - 1);
onset_steps   = unique(min(onset_steps(:), scenario.n_steps));

is_released   = strcmp(results.behaviour(:), 'absent');
gap_db        = results.oracle_sinr_db - results.sinr_db;

scores = zeros(3, 11);
for approach = 1:3
    gap = gap_db(:, approach);

    released_gap             = gap;
    released_gap(~is_on)     = gap_db(~is_on, 1);    % the plain beam's gap
    release_bound_db         = mean(gap(is_scored)) - mean(released_gap(is_scored));

    scores(approach, :) = [ ...
        mean(results.sinr_db(is_scored, approach)), ...
        mean(results.oracle_sinr_db(is_scored)), ...
        mean(gap(is_scored)), ...
        100 * mean(gap(is_scored) <= tolerance_db), ...
        max(gap(is_scored)), ...
        mean(gap(onset_steps)), ...
        mean(gap(is_jammed)), ...
        mean(gap(is_silent)), ...
        100 * mean(is_released(is_silent)), ...
        100 * mean(is_released(is_jammed)), ...
        release_bound_db];
end
end


function render_release_video(array, scenario, results, signal_theta_deg, ...
                              signal_phi_deg, video_path)
% analysis_video's layout, plus a fourth line: Approach 1 with the null released
% on exactly the silent steps. That line reads the truth; it is drawn as a bound.
FRAMES_PER_SECOND = 8;
PATTERN_FLOOR_DBI = -40;
COLOURS = struct('quiescent', [0.55 0.55 0.55], 'approach1', [0.85 0.33 0.10], ...
                 'released', [0.47 0.11 0.60], 'oracle', [0 0 0], ...
                 'signal', [0 0.5 0], 'jammer', [0.8 0 0], ...
                 'guard', [0.93 0.93 0.85], 'jammer_on', [0.97 0.90 0.90]);

is_silent        = ~scenario.jammer_on(:);
released_weights = results.weights{2};
released_weights(:, is_silent) = results.weights{1}(:, is_silent);
released_sinr_db = results.sinr_db(:, 2);
released_sinr_db(is_silent) = results.sinr_db(is_silent, 1);

% Pattern cuts for the three weight sets, every step.
phi_index   = nearest_index(array.phi_deg, signal_phi_deg);
weight_sets = {results.weights{1}, results.weights{2}, released_weights};
pattern_dbi = nan(numel(array.theta_deg), 3, scenario.n_steps);
for step = 1:scenario.n_steps
    for k = 1:3
        % conj(): this folder's w is for y = w'x -- see steering_vector.
        array_factor = compute_array_factor(conj(weight_sets{k}(:, step)), ...
                                            array.element_patterns);
        directivity  = compute_directivity_dbi_grid(array_factor, array.theta_deg, ...
                                                    array.phi_deg, []);
        pattern_dbi(:, k, step) = directivity(:, phi_index);
    end
end
pattern_dbi  = max(pattern_dbi, PATTERN_FLOOR_DBI);
pattern_high = max(pattern_dbi(:)) + 3;
sinr_low     = min([results.sinr_db(:); results.oracle_sinr_db]) - 2;
sinr_high    = max([results.sinr_db(:); results.oracle_sinr_db]) + 2;
guard_left   = max(signal_theta_deg - array.profile.guard_deg, array.theta_deg(1));
guard_right  = min(signal_theta_deg + array.profile.guard_deg, array.theta_deg(end));

writer = VideoWriter(video_path, 'MPEG-4');
writer.FrameRate = FRAMES_PER_SECOND;
writer.Quality   = 95;
open(writer);
figure_handle = figure('Color', 'w', 'Position', [80 80 1180 500]);

for step = 1:scenario.n_steps
    clf(figure_handle);

    % ── LEFT: the pattern right now ──
    axes_pattern = subplot(1, 2, 1, 'Parent', figure_handle);
    set(axes_pattern, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
    hold(axes_pattern, 'on');
    patch('Parent', axes_pattern, ...
          'XData', [guard_left guard_right guard_right guard_left], ...
          'YData', [PATTERN_FLOOR_DBI PATTERN_FLOOR_DBI pattern_high pattern_high], ...
          'FaceColor', COLOURS.guard, 'EdgeColor', 'none');
    plot(axes_pattern, array.theta_deg, pattern_dbi(:, 1, step), ...
         'Color', COLOURS.quiescent, 'LineWidth', 1.2);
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
    title(axes_pattern, sprintf('%s  --  step %d, jammer %s', array.name, step, jammer_word), ...
          'Color', 'k', 'FontWeight', 'normal', 'Interpreter', 'none');

    % ── RIGHT: SINR so far ──
    axes_sinr = subplot(1, 2, 2, 'Parent', figure_handle);
    set(axes_sinr, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
    hold(axes_sinr, 'on');

    % Shade only up to the current step: a frame must not reveal the future.
    on_edges = diff([0; double(scenario.jammer_on(1:step)); 0]);
    starts   = find(on_edges == 1);
    stops    = min(find(on_edges == -1) - 1, step);
    for b = 1:numel(starts)
        patch('Parent', axes_sinr, 'XData', [starts(b) stops(b) stops(b) starts(b)], ...
              'YData', [sinr_low sinr_low sinr_high sinr_high], ...
              'FaceColor', COLOURS.jammer_on, 'EdgeColor', 'none');
    end

    shown = 1:step;
    line_handles = gobjects(1, 4);
    line_handles(1) = plot(axes_sinr, shown, results.oracle_sinr_db(shown), ...
                           'Color', COLOURS.oracle, 'LineWidth', 1.8);
    line_handles(2) = plot(axes_sinr, shown, results.sinr_db(shown, 1), ...
                           'Color', COLOURS.quiescent, 'LineWidth', 1.2);
    line_handles(3) = plot(axes_sinr, shown, results.sinr_db(shown, 2), ...
                           'Color', COLOURS.approach1, 'LineWidth', 1.7);
    line_handles(4) = plot(axes_sinr, shown, released_sinr_db(shown), ...
                           'Color', COLOURS.released, 'LineWidth', 1.6, 'LineStyle', '--');
    xlim(axes_sinr, [1 scenario.n_steps]);
    ylim(axes_sinr, [sinr_low sinr_high]);
    grid(axes_sinr, 'on');
    set(axes_sinr, 'GridColor', [0.85 0.85 0.85], 'Layer', 'top');
    xlabel(axes_sinr, 'step', 'Color', 'k');
    ylabel(axes_sinr, 'output SINR [dB]', 'Color', 'k');
    title(axes_sinr, 'what releasing the null during silence would be worth', ...
          'Color', 'k', 'FontWeight', 'normal', 'Interpreter', 'none');

    % Handles passed explicitly, or legend labels the shading patches instead.
    legend_handle = legend(axes_sinr, line_handles, ...
        {'oracle (achievable)', 'no adaptation', 'Approach 1: holds the null', ...
         'Approach 1 + perfect release (bound)'}, 'Location', 'southeast');
    set(legend_handle, 'TextColor', 'k', 'Color', 'w', 'EdgeColor', [0.7 0.7 0.7]);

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
fprintf('  saved %s (%d frames); mean SINR held %.2f, released %.2f, oracle %.2f dB\n', ...
        video_path, scenario.n_steps, mean(results.sinr_db(:, 2)), ...
        mean(released_sinr_db), mean(results.oracle_sinr_db));
end
