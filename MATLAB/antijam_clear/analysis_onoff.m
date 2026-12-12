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
% ARRAY_SET = 'irregular' (below) runs all three parts on the two 23-element
% irregular arrays instead, into their own CSV and video.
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

% Which arrays. 'original' reproduces the committed onoff_memory_sweep.csv and
% video E; 'irregular' writes onoff_memory_sweep_irregular.csv and video EI.
% Part 1 runs on the four examples; its loading check on examples 1 and 4, the
% no-jammer count on example 1, and video E on example 4 at 25% duty.
ARRAY_SET = 'irregular';

switch ARRAY_SET
    case 'original'
        video_examples = struct( ...
            'label',  {'A_easy_16el', 'B_strong_signal', 'C_sparse_jammer', 'D_small_array'}, ...
            'folder', {'spacing0.6',  'spacing0.6',      'spacing0.6',      'patchs_with_monopoles'}, ...
            'theta_deg', {30, 30, 30, 60},  'phi_deg', {0, 0, 0, 45},  'sep_deg', {25, 45, 25, 55}, ...
            'snr_db', {0, 20, 0, 0},  'jnr_db', {20, 10, 20, 20},  'duty', {0.5, 0.5, 0.25, 0.5});
        sweep_cells = struct( ...
            'folder', {'spacing0.6', 'spacing0.6', 'spacing0.6', 'spacing0.6_disturbed3', ...
                       'patchs_with_monopoles', 'patchs_with_monopoles', ...
                       'patchs_with_monopoles', 'patchs_with_monopoles'}, ...
            'theta_deg', {30, 30, 30, 30, 60, 60, 60, 60}, ...
            'phi_deg',   {0, 0, 0, 0, 45, 45, 45, 45}, ...
            'sep_deg',   {25, 45, 25, 25, 55, 55, 55, 55}, ...  % patchs: 1.3 x its 40.8 guard
            'snr_db',    {0, 20, 0, 0, 0, 0, 0, 20}, ...
            'jnr_db',    {20, 10, 3, 20, 20, 20, 3, 10}, ...
            'duty',      {0.5, 0.5, 0.5, 0.5, 0.5, 0.25, 0.5, 0.5});
        % The patches' own polarization. CST's 'Copol' in these .txt exports
        % is the weak one (8-34% of the radiated power); see load_array.
        COMPONENT  = 'Cross';
        CSV_NAME   = 'onoff_memory_sweep.csv';
        VIDEO_NAME = 'video_E_null_release.mp4';
    case 'irregular'
        % The same configurations as the 16-element rows, four per array.
        video_examples = struct( ...
            'label',  {'A_easy_irr1', 'B_strong_signal_irr1', 'C_sparse_jammer_irr2', 'D_easy_irr2'}, ...
            'folder', {'irregular_array_1', 'irregular_array_1', 'irregular_array_2', ...
                       'irregular_array_2'}, ...
            'theta_deg', {30, 30, 30, 30},  'phi_deg', {0, 0, 0, 0},  'sep_deg', {25, 45, 25, 25}, ...
            'snr_db', {0, 20, 0, 0},  'jnr_db', {20, 10, 20, 20},  'duty', {0.5, 0.5, 0.25, 0.5});
        sweep_cells = struct( ...
            'folder', {'irregular_array_1', 'irregular_array_1', 'irregular_array_1', ...
                       'irregular_array_1', 'irregular_array_2', 'irregular_array_2', ...
                       'irregular_array_2', 'irregular_array_2'}, ...
            'theta_deg', {30, 30, 30, 30, 30, 30, 30, 30}, ...
            'phi_deg',   {0, 0, 0, 0, 0, 0, 0, 0}, ...
            'sep_deg',   {25, 45, 25, 25, 25, 45, 25, 25}, ...
            'snr_db',    {0, 20, 0, 0, 0, 20, 0, 0}, ...
            'jnr_db',    {20, 10, 3, 20, 20, 10, 3, 20}, ...
            'duty',      {0.5, 0.5, 0.5, 0.25, 0.5, 0.5, 0.5, 0.25});
        % x-referenced Ludwig-3, the elements' own polarization (93% / 78%).
        COMPONENT  = 'Copol';
        CSV_NAME   = 'onoff_memory_sweep_irregular.csv';
        VIDEO_NAME = 'video_EI_null_release.mp4';
    otherwise
        error('analysis_onoff:ArraySet', 'ARRAY_SET must be ''original'' or ''irregular''.');
end

arrays = containers.Map();

%% ────────────────────────── PART 1: ONSET ANATOMY ───────────────

fprintf('PART 1 -- which line falls when the jammer switches on\n');
line_names = {'no adaptation', 'Approach 1', 'Approach 2', 'oracle'};

for example = video_examples
    array    = get_array(arrays, this_folder, COMPONENT, example);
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
    array = get_array(arrays, this_folder, COMPONENT, example);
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

csv_path = fullfile(results_dir, CSV_NAME);
file_id  = fopen(csv_path, 'w');
fprintf(file_id, ['array,n_elements,snr_db,jnr_db,duty,lambda,approach,mean_sinr_db,' ...
                  'oracle_db,gap_db,track_pct,worst_gap_db,onset_gap_db,on_gap_db,' ...
                  'off_gap_db,released_pct,unprotected_pct,release_bound_db\n']);

for cell_spec = sweep_cells
    array = get_array(arrays, this_folder, COMPONENT, cell_spec);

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
array    = get_array(arrays, this_folder, COMPONENT, example);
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
array    = get_array(arrays, this_folder, COMPONENT, example);
scenario = build_scenario(array, example, DELIVERED_LAMBDA);
results  = run_closed_loop(array, scenario, DELIVERED_LAMBDA, ...
                           round(1 / (1 - DELIVERED_LAMBDA)), LOADING_FACTOR);
video_path = plot_release_video(array, scenario, results, ...
                                fullfile(results_dir, VIDEO_NAME), ...
                                FIRST_SCORED_STEP, ...
                                sprintf(['%s, %d elements  |  S %d dB, J %d dB, jammer %d deg ' ...
                                         'from the signal, transmitting %d%% of the time'], ...
                                        array.name, array.n_elements, example.snr_db, ...
                                        example.jnr_db, example.sep_deg, round(100 * example.duty)));
fprintf('  saved %s\n', video_path);

fprintf('\nDone.\n');


%% ────────────────────────── HELPERS ──────────────────────────────

function array = get_array(arrays, this_folder, component, spec)
% Load each (array, target) once; loading the CST files dominates short runs.
key = sprintf('%s|%g|%g', spec.folder, spec.theta_deg, spec.phi_deg);
if ~isKey(arrays, key)
    arrays(key) = make_array(fullfile(this_folder, '..', '..', 'data', spec.folder), ...
                             component, spec.theta_deg, spec.phi_deg);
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

