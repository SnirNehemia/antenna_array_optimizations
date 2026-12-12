% ══════════════════════════════════════════════════════════════════
% ANALYSIS_POLE
% The hard geometry: the signal on the pole, or the jammer on the pole.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam (clear rewrite)
% ══════════════════════════════════════════════════════════════════
%
% Reporting only. theta = 0 is where azimuth stops meaning anything: every phi
% names the same direction. Anything in the method that quietly assumes a
% well-defined azimuth fails there first -- this study exists to find out
% whether anything does. (Something did, before it ran: the guard sector
% measured the phi beamwidth in degrees of azimuth, which is 360 at the pole,
% so every jammer was refused. See array_profile.)
%
% TWO FAMILIES, on the two arrays of the chosen ARRAY_SET (below) -- the two
% 16-element arrays, or the two 23-element irregular ones:
%
%   A. SIGNAL ON THE POLE. Beam at theta = 0; jammer at theta 15 to 90.
%   B. JAMMER ON THE POLE. Jammer at theta = 0; signal at theta 15 to 60.
%
% Each at the four strength corners (signal 0/20 dB x jammer 10/30 dB, as
% Matrix A), 50% duty, three seeds. A geometry inside the guard sector is
% recorded as out of scope, with the reason, rather than dropped.
%
% For each cell: both approaches against the oracle; where Approach 1 aimed
% its null, as a GREAT-CIRCLE error that includes the azimuth; how often a
% burst found it with no null up; and the held-null cost against its
% prediction -10 log10(1 - rho^2).
%
% Then videos from each family (six for 'original', four for 'irregular').
%
% Then a check on Approach 2, the one that struggles here: its gap split into
% jammed and silent steps, at the delivered loading and at a light one, at the
% pole and at theta 30 -- to separate what the pole does from what the loading
% and the signal strength do.
%
% Run it: analysis_pole     (about an hour, most of it the grid)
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
TRACKING_TOLERANCE_DB = 3.0;

% Which arrays. 'original' reproduces the committed results/pole.csv and videos
% P1-P6; 'irregular' runs the two 23-element arrays into pole_irregular.csv and
% videos PI1-PI4. Everything else below is the same for both.
ARRAY_SET = 'irregular';

SIGNAL_LEVELS_DB = [0, 20];      % weak, strong -- as Matrix A
JAMMER_LEVELS_DB = [10, 30];     % weak, strong -- as Matrix A

% Family A: signal on the pole, jammer out along phi = 0.
POLE_SIGNAL_JAMMER_THETAS_DEG = [15, 20, 30, 45, 60, 90];
% Family B: jammer on the pole, signal out along phi = 0.
POLE_JAMMER_SIGNAL_THETAS_DEG = [15, 20, 30, 45, 60];

% One row per cell: {family, signal theta, signal-to-jammer separation}. A
% negative separation puts the jammer nearer the pole than the signal.
cells = {};
for theta = POLE_SIGNAL_JAMMER_THETAS_DEG
    cells(end + 1, :) = {'signal_on_pole', 0, theta};        %#ok<SAGROW>
end
for theta = POLE_JAMMER_SIGNAL_THETAS_DEG
    cells(end + 1, :) = {'jammer_on_pole', theta, -theta};   %#ok<SAGROW>
end

% Per set: the arrays; the videos to watch, {family, array, signal theta,
% separation, signal dB, jammer dB}; and Part 3's cases, {array, signal theta,
% separation, signal dB, jammer dB}, each pole case beside the same strengths
% with the signal at theta 30.
switch ARRAY_SET
    case 'original'
        ARRAY_FOLDERS = {'spacing0.6', 'spacing0.6_disturbed3'};
        % The patches' own polarization. CST's 'Copol' in these .txt exports
        % is the weak one (8-34% of the radiated power); see load_array.
        COMPONENT     = 'Cross';
        OUTPUT_SUFFIX = '';
        VIDEO_PREFIX  = 'P';
        video_specs = { ...
            'signal_on_pole', 'spacing0.6',            0,  15,  0, 30; ...
            'signal_on_pole', 'spacing0.6',            0,  45, 20, 10; ...
            'signal_on_pole', 'spacing0.6_disturbed3', 0,  30,  0, 30; ...
            'jammer_on_pole', 'spacing0.6',           15, -15,  0, 30; ...
            'jammer_on_pole', 'spacing0.6',           45, -45, 20, 30; ...
            'jammer_on_pole', 'spacing0.6_disturbed3', 30, -30, 20, 10};
        loading_cases = { ...
            'spacing0.6',            0, 15,  0, 10; ...
            'spacing0.6',           30, 25,  0, 10; ...
            'spacing0.6_disturbed3', 0, 30, 20, 30; ...
            'spacing0.6_disturbed3', 30, 25, 20, 30};
    case 'irregular'
        ARRAY_FOLDERS = {'irregular_array_1', 'irregular_array_2'};
        % x-referenced Ludwig-3, the elements' own polarization (93% / 78%).
        COMPONENT     = 'Copol';
        OUTPUT_SUFFIX = '_irregular';
        VIDEO_PREFIX  = 'PI';
        video_specs = { ...
            'signal_on_pole', 'irregular_array_1',  0,  15,  0, 30; ...
            'signal_on_pole', 'irregular_array_2',  0,  30, 20, 10; ...
            'jammer_on_pole', 'irregular_array_1', 30, -30, 20, 30; ...
            'jammer_on_pole', 'irregular_array_2', 15, -15,  0, 30};
        loading_cases = { ...
            'irregular_array_1',  0, 15,  0, 10; ...
            'irregular_array_1', 30, 25,  0, 10; ...
            'irregular_array_2',  0, 30, 20, 30; ...
            'irregular_array_2', 30, 25, 20, 30};
    otherwise
        error('analysis_pole:ArraySet', 'ARRAY_SET must be ''original'' or ''irregular''.');
end

arrays = containers.Map();

%% ────────────────────────── PART 1: GRID ────────────────────────

fprintf('PART 1 -- the pole geometries\n');

csv_path = fullfile(results_dir, ['pole', OUTPUT_SUFFIX, '.csv']);
if ~isempty(cells)
    file_id = fopen(csv_path, 'w');
    fprintf(file_id, ['family,array,signal_theta_deg,jammer_theta_deg,guard_deg,' ...
                      'separation_guards,signal_db,jammer_db,status,oracle_db,' ...
                      'approach1_gap_db,approach1_track_pct,approach2_gap_db,' ...
                      'approach2_track_pct,quiescent_gap_db,release_bound_db,' ...
                      'held_cost_silent_db,steering_coherence,predicted_silent_cost_db,' ...
                      'aim_error_median_deg,aim_error_max_deg,unprotected_pct\n']);
end

for folder = ARRAY_FOLDERS
    for c = 1:size(cells, 1)
        [family, signal_theta_deg, separation_deg] = cells{c, :};
        array = get_array(arrays, this_folder, COMPONENT, folder{1}, signal_theta_deg);
        jammer_theta_deg  = signal_theta_deg + separation_deg;
        separation_guards = abs(separation_deg) / array.profile.guard_deg;

        fprintf('\n  %s  %-22s signal %2d, jammer %2d  (%.1f guards of %.1f deg)\n', ...
                family, array.name, signal_theta_deg, jammer_theta_deg, ...
                separation_guards, array.profile.guard_deg);

        for signal_db = SIGNAL_LEVELS_DB
            for jammer_db = JAMMER_LEVELS_DB
                prefix = sprintf('%s,%s,%g,%g,%.2f,%.2f,%g,%g', family, array.name, ...
                                 signal_theta_deg, jammer_theta_deg, array.profile.guard_deg, ...
                                 separation_guards, signal_db, jammer_db);

                if abs(separation_deg) <= array.profile.guard_deg
                    fprintf(file_id, '%s,out_of_scope%s\n', prefix, repmat(',', 1, 13));
                    fprintf('    S%2d/J%2d  out of scope: jammer inside the %.1f deg guard\n', ...
                            signal_db, jammer_db, array.profile.guard_deg);
                    continue
                end

                summed = zeros(1, 11);
                for seed = SEEDS
                    scenario = build_scenario(array, separation_deg, signal_db, jammer_db, ...
                                              DUTY_CYCLE, FORGETTING_LAMBDA);
                    scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
                    results = run_closed_loop(array, scenario, FORGETTING_LAMBDA, ...
                                              COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);
                    summed = summed + score_cell(results, scenario, FIRST_SCORED_STEP, ...
                                                 TRACKING_TOLERANCE_DB);
                end
                m = summed / numel(SEEDS);

                coherence    = steering_coherence(array, jammer_theta_deg);
                predicted_db = -10 * log10(1 - coherence ^ 2);

                fprintf(file_id, '%s,ok,%.3f,%.3f,%.1f,%.3f,%.1f,%.3f,%.3f,%.3f,%.4f,%.3f,%.2f,%.2f,%.1f\n', ...
                        prefix, m(1:8), coherence, predicted_db, m(9:11));
                fprintf(['    S%2d/J%2d  oracle %5.1f | A1 gap %5.2f track %5.1f | ' ...
                         'A2 gap %5.2f track %5.1f | aim err %5.1f deg | release %4.2f\n'], ...
                        signal_db, jammer_db, m(1), m(2), m(3), m(4), m(5), m(9), m(7));
            end
        end
    end
end
if ~isempty(cells)
    fclose(file_id);
    fprintf('\n  saved %s\n', csv_path);
end

%% ────────────────────────── PART 2: VIDEOS ──────────────────────

fprintf('\nPART 2 -- videos\n');

for k = 1:size(video_specs, 1)
    [family, folder, signal_theta_deg, separation_deg, signal_db, jammer_db] = video_specs{k, :};
    array = get_array(arrays, this_folder, COMPONENT, folder, signal_theta_deg);
    jammer_theta_deg = signal_theta_deg + separation_deg;

    % Default seed: the same run every time the video is rendered.
    scenario = build_scenario(array, separation_deg, signal_db, jammer_db, ...
                              DUTY_CYCLE, FORGETTING_LAMBDA);
    results  = run_closed_loop(array, scenario, FORGETTING_LAMBDA, ...
                               COVARIANCE_HORIZON_STEPS, LOADING_FACTOR);

    video_name  = sprintf('video_%s%d_%s_%s_s%d_j%d_S%d_J%d.mp4', VIDEO_PREFIX, k, family, ...
                          strrep(array.name, '.', 'p'), signal_theta_deg, jammer_theta_deg, ...
                          signal_db, jammer_db);
    description = sprintf(['%s  |  %s  |  signal at theta %d, %d dB  |  jammer at theta %d, ' ...
                           '%d dB (%.1f guards), on %d%% of the time'], ...
                          strrep(family, '_', ' '), array.name, signal_theta_deg, signal_db, ...
                          jammer_theta_deg, jammer_db, abs(separation_deg) / array.profile.guard_deg, ...
                          round(100 * DUTY_CYCLE));

    video_path = plot_release_video(array, scenario, results, ...
                                    fullfile(results_dir, video_name), ...
                                    FIRST_SCORED_STEP, description);
    m = score_cell(results, scenario, FIRST_SCORED_STEP, TRACKING_TOLERANCE_DB);
    fprintf('  %s%d  %s\n      A1 gap %.2f, A2 gap %.2f, aim error %.1f deg, release %.2f dB\n', ...
            VIDEO_PREFIX, k, video_path, m(2), m(4), m(9), m(7));
end

%% ────────────────────────── PART 3: WHY APPROACH 2 STRUGGLES ─────

fprintf('\nPART 3 -- Approach 2: the pole, the loading, or the signal strength?\n');

% The cases are set per ARRAY_SET, at the top.
LIGHT_LOADING_FACTOR = 3;

fprintf('  %-22s %6s %6s %6s | %7s | %11s %11s | %6s\n', 'array', 'signal', 'jammer', ...
        'S/J', 'loading', 'gap jammed', 'gap silent', 'track');
for c = 1:size(loading_cases, 1)
    [folder, signal_theta_deg, separation_deg, signal_db, jammer_db] = loading_cases{c, :};
    array = get_array(arrays, this_folder, COMPONENT, folder, signal_theta_deg);
    for loading_factor = [LIGHT_LOADING_FACTOR, LOADING_FACTOR]
        gaps = [];
        jammed = [];
        for seed = SEEDS
            scenario = build_scenario(array, separation_deg, signal_db, jammer_db, ...
                                      DUTY_CYCLE, FORGETTING_LAMBDA);
            scenario.random_stream = RandStream('mt19937ar', 'Seed', seed);
            results = run_closed_loop(array, scenario, FORGETTING_LAMBDA, ...
                                      COVARIANCE_HORIZON_STEPS, loading_factor);
            scored  = (FIRST_SCORED_STEP:scenario.n_steps).';
            gaps    = [gaps; results.oracle_sinr_db(scored) - results.sinr_db(scored, 3)]; %#ok<AGROW>
            jammed  = [jammed; scenario.jammer_on(scored)];                              %#ok<AGROW>
        end
        jammed = logical(jammed);
        fprintf('  %-22s %6d %6d %3d/%-2d | %7d | %8.2f dB %8.2f dB | %5.1f%%\n', array.name, ...
                signal_theta_deg, signal_theta_deg + separation_deg, signal_db, jammer_db, ...
                loading_factor, mean(gaps(jammed)), mean(gaps(~jammed)), ...
                100 * mean(gaps <= TRACKING_TOLERANCE_DB));
    end
end

fprintf('\nDone.\n');


%% ────────────────────────── HELPERS ──────────────────────────────

function array = get_array(arrays, this_folder, component, folder, signal_theta_deg)
% Load each (array, target) once; loading the CST files dominates short runs.
key = sprintf('%s|%g', folder, signal_theta_deg);
if ~isKey(arrays, key)
    arrays(key) = make_array(fullfile(this_folder, '..', '..', 'data', folder), ...
                             component, signal_theta_deg, 0);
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


function coherence = steering_coherence(array, jammer_theta_deg)
% |e_s' e_j| / (|e_s| |e_j|): how alike the two directions look to this array.
signal_steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                                  array.profile.signal_theta_deg, array.profile.signal_phi_deg);
jammer_steering = steering_vector(array.element_patterns, array.theta_deg, array.phi_deg, ...
                                  jammer_theta_deg, array.profile.signal_phi_deg);
coherence = abs(signal_steering' * jammer_steering) ...
            / (norm(signal_steering) * norm(jammer_steering));
end


function numbers = score_cell(results, scenario, first_scored_step, tolerance_db)
% [oracle, A1 gap, A1 track, A2 gap, A2 track, quiescent gap, release bound,
%  held cost per silent step, aim error median, aim error max, unprotected %].
%
% AIM ERROR is the great-circle angle between where Approach 1 aimed and where
% the jammer was, over the scored steps it was transmitting -- azimuth
% included, because at the pole an elevation-only check would see nothing.
% UNPROTECTED is the share of those steps on which Approach 1 had no null up.
is_scored = (1:scenario.n_steps).' >= first_scored_step;
is_silent = ~scenario.jammer_on(:);
is_jammed = is_scored & ~is_silent;

gap_db = results.oracle_sinr_db - results.sinr_db;          % n_steps x 3
held_gap = gap_db(:, 2);
released_gap = held_gap;
released_gap(is_silent) = gap_db(is_silent, 1);

aim_error_deg = great_circle_deg(results.jammer_theta_deg, results.jammer_phi_deg, ...
                                 scenario.jammer_theta_deg(:), scenario.jammer_phi_deg(:));
aimed = is_jammed & isfinite(aim_error_deg);
if any(aimed)
    aim_median = median(aim_error_deg(aimed));
    aim_max    = max(aim_error_deg(aimed));
else
    aim_median = NaN;
    aim_max    = NaN;
end

numbers = [ ...
    mean(results.oracle_sinr_db(is_scored)), ...
    mean(held_gap(is_scored)), ...
    100 * mean(held_gap(is_scored) <= tolerance_db), ...
    mean(gap_db(is_scored, 3)), ...
    100 * mean(gap_db(is_scored, 3) <= tolerance_db), ...
    mean(gap_db(is_scored, 1)), ...
    mean(held_gap(is_scored)) - mean(released_gap(is_scored)), ...
    mean(held_gap(is_scored & is_silent)), ...
    aim_median, ...
    aim_max, ...
    100 * mean(strcmp(results.behaviour(is_jammed), 'absent'))];
end


function angle_deg = great_circle_deg(theta1_deg, phi1_deg, theta2_deg, phi2_deg)
% The angle between two directions on the sphere, from their unit vectors --
% well defined at the pole, where a difference of azimuths is not.
u1 = [sind(theta1_deg) .* cosd(phi1_deg), sind(theta1_deg) .* sind(phi1_deg), cosd(theta1_deg)];
u2 = [sind(theta2_deg) .* cosd(phi2_deg), sind(theta2_deg) .* sind(phi2_deg), cosd(theta2_deg)];
angle_deg = acosd(min(1, max(-1, sum(u1 .* u2, 2))));
end
