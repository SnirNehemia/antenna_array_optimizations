% ══════════════════════════════════════════════════════════════════
% ANALYSIS_RELEASE_16EL
% Does "holding the null costs 0.15-0.54 dB on 16 elements" survive other
% strengths and other angles? (It did not: 0.00-2.80 dB, set by geometry.)
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam (clear rewrite)
% ══════════════════════════════════════════════════════════════════
%
% Reporting only. The claim came from four on/off cells, all with the signal at
% theta 30 and the jammer 25 or 45 degrees away. This tests it wider, on both
% 16-element arrays -- or, with ARRAY_SET = 'irregular' (below), on the two
% 23-element irregular arrays, into their own files:
%
%   1. GRID. Signal at theta 15, 30 and 45; signal weak/strong x jammer
%      weak/strong (the Matrix A levels); jammer at 1.5, 2.5 and 4 guard
%      sectors from the signal (the Matrix B separations). 50% duty, three
%      seeds. For each cell: Approach 1's gap to the oracle, and the release
%      bound -- how much of that gap would go if the null were released on
%      exactly the silent steps (truth-timed, so a ceiling).
%
%      THE LAW IT TESTS. On every silent step the held two-point null costs
%      exactly
%
%          -10 log10(1 - rho^2) dB,     rho = |e_s' e_j| / (|e_s| |e_j|)
%
%      because its weights have ||w||^2 = 1 / (||e_s||^2 (1 - rho^2)) against
%      the plain beam's 1 / ||e_s||^2, and with no jammer only ||w||^2 is left
%      in the SINR. rho is how alike the two directions look to this array --
%      geometry alone, no powers. Each row carries the prediction beside the
%      measurement, and the largest disagreement is printed.
%
%   2. VIDEOS. Eight cells from the grid, rendered by plot_release_video with a
%      zoomed gap-to-oracle panel and the running release worth on every frame.
%
% Run it: analysis_release_16el     (about an hour, most of it Part 1)
%
% ══════════════════════════════════════════════════════════════════

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
addpath(this_folder);
results_dir = fullfile(this_folder, 'results');
if ~exist(results_dir, 'dir'), mkdir(results_dir); end

% ────────────────────────── SETTINGS ──────────────────────────────

% The delivered configuration.
FORGETTING_LAMBDA        = 0.90;
COVARIANCE_HORIZON_STEPS = round(1 / (1 - FORGETTING_LAMBDA));
LOADING_FACTOR           = 30;

SEEDS             = [20260912, 7, 101];
FIRST_SCORED_STEP = 21;      % same start-up rule as analysis_onoff
DUTY_CYCLE        = 0.5;

% Which arrays. 'original' reproduces the committed results/release_16el.csv
% and videos R1-R9; 'irregular' runs the two 23-element arrays into
% release_irregular.csv and videos RI1-RI4.
ARRAY_SET = 'irregular';

SIGNAL_THETAS_DEG  = [15, 30, 45];   % all three leave room for a jammer at 4 guards
SIGNAL_PHI_DEG     = 0;
SIGNAL_LEVELS_DB   = [0, 20];        % weak, strong -- as Matrix A
JAMMER_LEVELS_DB   = [10, 30];       % weak, strong -- as Matrix A
SEPARATION_FACTORS = [1.5, 2.5, 4.0];   % x guard_deg -- as Matrix B

% Cells to watch: both arrays, all three signal angles, all four strength
% corners, and the closest and farthest separations.
switch ARRAY_SET
    case 'original'
        ARRAY_FOLDERS = {'spacing0.6', 'spacing0.6_disturbed3'};
        % The patches' own polarization. CST's 'Copol' in these .txt exports
        % is the weak one (8-34% of the radiated power); see load_array.
        COMPONENT     = 'Cross';
        CSV_NAME      = 'release_16el.csv';
        VIDEO_PREFIX  = 'R';
        video_specs = struct( ...
            'folder',    {'spacing0.6', 'spacing0.6', 'spacing0.6', 'spacing0.6', 'spacing0.6', ...
                          'spacing0.6_disturbed3', 'spacing0.6_disturbed3', ...
                          'spacing0.6_disturbed3', 'spacing0.6'}, ...
            'theta_deg', {30,   30,   30,   15,   45,   30,   45,   15,   45}, ...
            'signal_db', {0,    0,    20,   20,   0,    0,    20,   20,   0}, ...
            'jammer_db', {30,   30,   10,   30,   10,   30,   10,   30,   30}, ...
            'factor',    {1.5,  4.0,  1.5,  2.5,  2.5,  1.5,  4.0,  1.5,  1.5});   % R9: rho 0.82
    case 'irregular'
        ARRAY_FOLDERS = {'irregular_array_1', 'irregular_array_2'};
        % x-referenced Ludwig-3, the elements' own polarization (93% / 78%).
        COMPONENT     = 'Copol';
        CSV_NAME      = 'release_irregular.csv';
        VIDEO_PREFIX  = 'RI';
        video_specs = struct( ...
            'folder',    {'irregular_array_1', 'irregular_array_1', ...
                          'irregular_array_2', 'irregular_array_2'}, ...
            'theta_deg', {30,   15,   30,   45}, ...
            'signal_db', {0,    20,   0,    20}, ...
            'jammer_db', {30,   30,   30,   10}, ...
            'factor',    {1.5,  4.0,  1.5,  2.5});
    otherwise
        error('analysis_release_16el:ArraySet', ...
              'ARRAY_SET must be ''original'' or ''irregular''.');
end

arrays = containers.Map();

%% ────────────────────────── PART 1: GRID ────────────────────────

fprintf('PART 1 -- release bound on %s\n', strjoin(ARRAY_FOLDERS, ' and '));

csv_path = fullfile(results_dir, CSV_NAME);
if ~isempty(SIGNAL_THETAS_DEG)
    file_id = fopen(csv_path, 'w');
    fprintf(file_id, ['array,signal_theta_deg,guard_deg,signal_db,jammer_db,separation_factor,' ...
                      'separation_deg,oracle_db,approach1_gap_db,release_bound_db,' ...
                      'held_cost_silent_db,track_pct,steering_coherence,' ...
                      'predicted_silent_cost_db\n']);
end

largest_miss_db = 0;
for folder = ARRAY_FOLDERS
    for signal_theta_deg = SIGNAL_THETAS_DEG
        array = get_array(arrays, this_folder, COMPONENT, folder{1}, signal_theta_deg, SIGNAL_PHI_DEG);
        fprintf('\n  %s, signal at theta %d, guard %.1f deg\n', array.name, ...
                signal_theta_deg, array.profile.guard_deg);
        fprintf('  %-10s %8s %8s | %8s %8s %8s\n', 'S / J', 'sep', 'oracle', 'A1 gap', ...
                'bound', 'share');

        for signal_db = SIGNAL_LEVELS_DB
            for jammer_db = JAMMER_LEVELS_DB
                for factor = SEPARATION_FACTORS
                    separation_deg = factor * array.profile.guard_deg;
                    summed = zeros(1, 5);
                    for seed = SEEDS
                        scenario = build_scenario(array, separation_deg, signal_db, jammer_db, ...
                                                  DUTY_CYCLE, FORGETTING_LAMBDA);
                        scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
                        results = run_closed_loop(array, scenario, FORGETTING_LAMBDA, ...
                                                  COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);
                        summed = summed + release_numbers(results, scenario, FIRST_SCORED_STEP);
                    end
                    m = summed / numel(SEEDS);

                    coherence    = steering_coherence(array, separation_deg);
                    predicted_db = -10 * log10(1 - coherence ^ 2);
                    largest_miss_db = max(largest_miss_db, abs(m(4) - predicted_db));

                    fprintf(file_id, ['%s,%g,%.2f,%g,%g,%g,%.2f,%.3f,%.3f,%.3f,%.3f,%.1f,' ...
                                      '%.4f,%.3f\n'], ...
                            array.name, signal_theta_deg, array.profile.guard_deg, signal_db, ...
                            jammer_db, factor, separation_deg, m, coherence, predicted_db);
                    fprintf('  S%2d / J%2d %6.1f g %8.2f | %8.2f %8.2f %7.0f%%\n', ...
                            signal_db, jammer_db, factor, m(1), m(2), m(3), 100 * m(3) / m(2));
                end
            end
        end
    end
end
if ~isempty(SIGNAL_THETAS_DEG)
    fclose(file_id);
    fprintf('\n  saved %s\n', csv_path);
    fprintf(['  held cost per silent step against -10 log10(1 - rho^2): largest ' ...
             'disagreement %.3f dB\n'], largest_miss_db);
end

%% ────────────────────────── PART 2: VIDEOS ──────────────────────

fprintf('\nPART 2 -- videos\n');

for k = 1:numel(video_specs)
    spec  = video_specs(k);
    array = get_array(arrays, this_folder, COMPONENT, spec.folder, spec.theta_deg, SIGNAL_PHI_DEG);
    separation_deg = spec.factor * array.profile.guard_deg;

    % Default seed: the same run every time the video is rendered.
    scenario = build_scenario(array, separation_deg, spec.signal_db, spec.jammer_db, ...
                              DUTY_CYCLE, FORGETTING_LAMBDA);
    results  = run_closed_loop(array, scenario, FORGETTING_LAMBDA, ...
                               COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);

    video_name = sprintf('video_%s%d_%s_t%d_S%d_J%d_%sg.mp4', VIDEO_PREFIX, k, ...
                         strrep(array.name, '.', 'p'), spec.theta_deg, spec.signal_db, ...
                         spec.jammer_db, strrep(sprintf('%.1f', spec.factor), '.', 'p'));
    description = sprintf(['%s, %d elements  |  signal at theta %d deg, %d dB  |  jammer %d dB, ' ...
                           '%.0f deg away (%.1f x guard), on %d%% of the time'], ...
                          array.name, array.n_elements, spec.theta_deg, spec.signal_db, ...
                          spec.jammer_db, separation_deg, spec.factor, round(100 * DUTY_CYCLE));

    video_path = plot_release_video(array, scenario, results, ...
                                    fullfile(results_dir, video_name), ...
                                    FIRST_SCORED_STEP, description);
    m = release_numbers(results, scenario, FIRST_SCORED_STEP);
    fprintf('  %s%d  %s\n      A1 gap %.2f dB, release worth %.2f dB\n', VIDEO_PREFIX, k, ...
            video_path, m(2), m(3));
end

fprintf('\nDone.\n');


%% ────────────────────────── HELPERS ──────────────────────────────

function array = get_array(arrays, this_folder, component, folder, theta_deg, phi_deg)
% Load each (array, target) once; loading the CST files dominates short runs.
key = sprintf('%s|%g|%g', folder, theta_deg, phi_deg);
if ~isKey(arrays, key)
    arrays(key) = make_array(fullfile(this_folder, '..', '..', 'data', folder), ...
                             component, theta_deg, phi_deg);
end
array = arrays(key);
end


function scenario = build_scenario(array, separation_deg, signal_db, jammer_db, ...
                                   duty_cycle, forgetting_lambda)
% An on/off scenario at the requested duty cycle.
scenario = make_scenario(array.profile, 'onoff', array.profile.signal_theta_deg, ...
                         array.profile.signal_phi_deg, separation_deg, signal_db, ...
                         jammer_db, forgetting_lambda);
step_index = (0:scenario.n_steps - 1).';
scenario.jammer_on = mod(step_index, scenario.onoff_period_steps) ...
                     < (duty_cycle * scenario.onoff_period_steps);
end


function coherence = steering_coherence(array, separation_deg)
% |e_s' e_j| / (|e_s| |e_j|): how alike the signal and jammer directions look to
% this array. 0 is a free null; 1 is a null that takes the signal with it.
signal_steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                                  array.profile.signal_theta_deg, array.profile.signal_phi_deg);
jammer_steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                                  array.profile.signal_theta_deg + separation_deg, ...
                                  array.profile.signal_phi_deg);
coherence = abs(signal_steering' * jammer_steering) ...
            / (norm(signal_steering) * norm(jammer_steering));
end


function numbers = release_numbers(results, scenario, first_scored_step)
% [oracle, Approach 1 gap, release bound, held cost per silent step, track %].
%
% The release bound swaps in the plain beam on exactly the silent steps and
% reports how much the mean gap falls -- the same definition as analysis_onoff.
TRACKING_TOLERANCE_DB = 3.0;

is_scored = (1:scenario.n_steps).' >= first_scored_step;
is_silent = ~scenario.jammer_on(:);

held_gap          = results.oracle_sinr_db - results.sinr_db(:, 2);
released_gap      = held_gap;
released_gap(is_silent) = results.oracle_sinr_db(is_silent) - results.sinr_db(is_silent, 1);

numbers = [ ...
    mean(results.oracle_sinr_db(is_scored)), ...
    mean(held_gap(is_scored)), ...
    mean(held_gap(is_scored)) - mean(released_gap(is_scored)), ...
    mean(held_gap(is_scored & is_silent)), ...
    100 * mean(held_gap(is_scored) <= TRACKING_TOLERANCE_DB)];
end
