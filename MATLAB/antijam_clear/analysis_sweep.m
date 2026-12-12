% ══════════════════════════════════════════════════════════════════
% ANALYSIS_SWEEP
% How good is this, across strengths and configurations, on three arrays.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam (clear rewrite)
% ══════════════════════════════════════════════════════════════════
%
% Reporting only. Nothing here is part of the method -- it runs the same
% run_closed_loop the demo runs and scores the weights it applied.
%
% TWO SWEEPS:
%   A. STRENGTH   -- signal weak/strong x jammer weak/strong (2 x 2).
%   B. GEOMETRY   -- duty cycle x jammer arrival angle.
%
% Both are run on three arrays chosen to be genuinely different: a narrow-beam
% 16-element array, the same array with element disturbances, and a small
% 6-element mixed array. ARRAY_SET = 'irregular' (below) runs the same two
% sweeps on the two 23-element irregular arrays instead, into their own CSV.
%
% Run it: analysis_sweep
%
% ══════════════════════════════════════════════════════════════════

clear; clc;

this_folder = fileparts(mfilename('fullpath'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
addpath(this_folder);
results_dir = fullfile(this_folder, 'results');
if ~exist(results_dir, 'dir'), mkdir(results_dir); end

% ────────────────────────── SETTINGS ──────────────────────────────

% Same constants the method ships with -- the sweep must measure the delivered
% configuration, not a specially tuned one.
FORGETTING_LAMBDA        = 0.90;
COVARIANCE_HORIZON_STEPS = round(1 / (1 - FORGETTING_LAMBDA));
LOADING_FACTOR           = 30;
SETTLE_STEPS             = 3 * COVARIANCE_HORIZON_STEPS;

% Three seeds. Previous work measured seed-to-seed spread at well under a dB for
% differences of this size, and every cell below is repeated across all three.
SEEDS = [20260912, 7, 101];

% Which arrays. 'original' reproduces the committed results/analysis_sweep.csv;
% 'irregular' writes analysis_sweep_irregular.csv.
ARRAY_SET = 'irregular';

switch ARRAY_SET
    case 'original'
        % The three arrays, each with a target that is a real test for it.
        % patchs_with_monopoles is aimed at phi = 45: in the old (weak) Copol
        % component phi = 0 was a symmetry plane with coherence 1.000 to every
        % off-guard direction. In Cross it is not (0.59-0.78), but phi = 45 is
        % kept so the rows stay comparable.
        ARRAY_FOLDERS    = {'spacing0.6', 'spacing0.6_disturbed3', 'patchs_with_monopoles'};
        % The patches' own polarization: CST's 'Copol' in these .txt exports
        % is the weak one (8-34% of the radiated power); see load_array.
        ARRAY_COMPONENTS = {'Cross',      'Cross',                 'Cross'};
        SIGNAL_THETA_DEG = [30,           30,                      60];
        SIGNAL_PHI_DEG   = [0,            0,                       45];
        % Jammer separations, one per array, each outside that array's own
        % guard sector (11.5, 18.1 and 40.8 degrees respectively). patchs was
        % 40 when its guard was 30.4 (1.3 guards); 55 keeps it at 1.3.
        NOMINAL_SEPARATION_DEG = [25, 25, 55];
        CSV_NAME = 'analysis_sweep.csv';
    case 'irregular'
        % Same target and the same 25 degrees as the 16-element arrays, so the
        % Matrix A rows compare directly. Guards 8.0 and 3.4 degrees.
        ARRAY_FOLDERS    = {'irregular_array_1', 'irregular_array_2'};
        % x-referenced Ludwig-3: the elements' own polarization (93% / 78%).
        ARRAY_COMPONENTS = {'Copol',             'Copol'};
        SIGNAL_THETA_DEG = [30,                  30];
        SIGNAL_PHI_DEG   = [0,                   0];
        NOMINAL_SEPARATION_DEG = [25, 25];
        CSV_NAME = 'analysis_sweep_irregular.csv';
    otherwise
        error('analysis_sweep:ArraySet', 'ARRAY_SET must be ''original'' or ''irregular''.');
end

n_arrays = numel(ARRAY_FOLDERS);

fprintf('Loading arrays...\n');
arrays = cell(1, n_arrays);
for array_index = 1:n_arrays
    arrays{array_index} = make_array( ...
        fullfile(this_folder, '..', '..', 'data', ARRAY_FOLDERS{array_index}), ...
        ARRAY_COMPONENTS{array_index}, ...
        SIGNAL_THETA_DEG(array_index), SIGNAL_PHI_DEG(array_index));
    p = arrays{array_index}.profile;
    fprintf('  %-24s %2d el, target (%d,%d), guard %.1f deg, mirror %.3f, %.1f dBi\n', ...
        arrays{array_index}.name, p.n_elements, p.signal_theta_deg, p.signal_phi_deg, ...
        p.guard_deg, p.mirror_coherence, p.quiescent_dbi);
end

csv_path = fullfile(results_dir, CSV_NAME);
file_id  = fopen(csv_path, 'w');
fprintf(file_id, ['sweep,array,n_elements,cell,signal_to_noise_db,jammer_to_noise_db,' ...
                  'duty_cycle,separation_deg,approach,mean_sinr_db,achievable_db,' ...
                  'oracle_gap_db,track_score_pct,availability_pct,sjr_out_db,' ...
                  'jammer_rejection_db,null_depth_db,jammer_residual_db\n']);


%% ────────────────── SWEEP A: SIGNAL x JAMMER STRENGTH ────────────
%
% The 2 x 2 that matters most. Raising the JAMMER tests the null; raising the
% SIGNAL tests something else entirely -- self-cancellation, because the wanted
% signal sits inside the covariance and a steering error makes the solver
% cancel it. The stronger the signal, the more there is to cancel.

SIGNAL_LEVELS_DB = [0, 20];      % weak, strong
JAMMER_LEVELS_DB = [10, 30];     % weak, strong

fprintf('\n\n================ SWEEP A: SIGNAL x JAMMER STRENGTH ================\n');

for array_index = 1:n_arrays
    array = arrays{array_index};
    fprintf('\n%s (%d elements), on/off jammer at %d deg separation\n', ...
        array.name, array.n_elements, NOMINAL_SEPARATION_DEG(array_index));
    fprintf('%-34s %9s %9s %9s %9s %9s %9s\n', 'cell / approach', 'SINR', ...
        'achiev.', 'gap', 'track%', 'avail%', 'J/N out');

    for signal_db = SIGNAL_LEVELS_DB
        for jammer_db = JAMMER_LEVELS_DB

            cell_name = sprintf('S%s/J%s', strength_word(signal_db, SIGNAL_LEVELS_DB), ...
                                           strength_word(jammer_db, JAMMER_LEVELS_DB));

            metrics = average_over_seeds(array, 'onoff', ...
                NOMINAL_SEPARATION_DEG(array_index), signal_db, jammer_db, NaN, ...
                FORGETTING_LAMBDA, COVARIANCE_HORIZON_STEPS, LOADING_FACTOR, ...
                SETTLE_STEPS, SEEDS);

            for approach_index = 2:numel(metrics)   % skip the quiescent baseline row
                m = metrics(approach_index);
                fprintf('%-18s %-15s %6.1f dB %6.1f dB %6.1f dB %8.0f %8.0f %6.1f dB\n', ...
                    cell_name, m.name, m.mean_sinr_db, m.achievable_db, m.oracle_gap_db, ...
                    m.track_score_pct, m.availability_pct, m.jammer_residual_db);
            end
            write_rows(file_id, 'strength', array, cell_name, signal_db, jammer_db, ...
                       0.5, NOMINAL_SEPARATION_DEG(array_index), metrics);
        end
    end
end


%% ────────────────── SWEEP B: JAMMER CONFIGURATION ────────────────
%
% Same arrays, same strengths, different jammer behaviour: how often it
% transmits, and where it arrives from. Separation is quoted as a multiple of
% each array's own guard sector, because a 25 degree offset is a hard geometry
% on a narrow-beam array and a trivial one on a broad-beam array.

DUTY_CYCLES        = [0.25, 0.50, 1.00];
SEPARATION_FACTORS = [1.5, 2.5, 4.0];    % x guard_deg

fprintf('\n\n================ SWEEP B: DUTY CYCLE x ARRIVAL ANGLE ================\n');

for array_index = 1:n_arrays
    array     = arrays{array_index};
    guard_deg = array.profile.guard_deg;

    fprintf('\n%s (%d elements), signal 0 dB, jammer 20 dB, guard %.1f deg\n', ...
        array.name, array.n_elements, guard_deg);
    fprintf('%-34s %9s %9s %9s %9s %9s %9s\n', 'cell / approach', 'SINR', ...
        'achiev.', 'gap', 'track%', 'avail%', 'J/N out');

    for duty = DUTY_CYCLES
        for separation_factor = SEPARATION_FACTORS

            separation_deg = round(separation_factor * guard_deg);
            if array.profile.signal_theta_deg + separation_deg > 175
                continue    % the jammer would leave the sphere
            end

            cell_name = sprintf('duty%.0f%%/%.1fxG', 100 * duty, separation_factor);

            metrics = average_over_seeds(array, 'onoff', separation_deg, 0, 20, duty, ...
                FORGETTING_LAMBDA, COVARIANCE_HORIZON_STEPS, LOADING_FACTOR, ...
                SETTLE_STEPS, SEEDS);

            for approach_index = 2:numel(metrics)
                m = metrics(approach_index);
                fprintf('%-18s %-15s %6.1f dB %6.1f dB %6.1f dB %8.0f %8.0f %6.1f dB\n', ...
                    cell_name, m.name, m.mean_sinr_db, m.achievable_db, m.oracle_gap_db, ...
                    m.track_score_pct, m.availability_pct, m.jammer_residual_db);
            end
            write_rows(file_id, 'geometry', array, cell_name, 0, 20, duty, ...
                       separation_deg, metrics);
        end
    end
end

fclose(file_id);
fprintf('\n\nsaved %s\n', csv_path);


%% ────────────────────────── HELPERS ──────────────────────────────

function metrics = average_over_seeds(array, behaviour, separation_deg, signal_db, ...
                                      jammer_db, duty_cycle, forgetting_lambda, ...
                                      horizon_steps, loading_factor, settle_steps, seeds)
% Run one cell across seeds and average the metrics.
%
% duty_cycle NaN means "leave the scenario's own 50% square wave alone".
accumulated = [];
for seed_index = 1:numel(seeds)
    scenario = make_scenario(array.profile, behaviour, ...
                             array.profile.signal_theta_deg, array.profile.signal_phi_deg, ...
                             separation_deg, signal_db, jammer_db, forgetting_lambda);
    scenario.random_stream = RandStream('mt19937ar', 'Seed', seeds(seed_index));

    if ~isnan(duty_cycle)
        step_index = (0:scenario.n_steps - 1).';
        scenario.jammer_on = mod(step_index, scenario.onoff_period_steps) ...
                             < (duty_cycle * scenario.onoff_period_steps);
    end

    results = run_closed_loop(array, scenario, forgetting_lambda, horizon_steps, ...
                              loading_factor);
    seed_metrics = analysis_metrics(results, scenario, array, settle_steps);

    if isempty(accumulated)
        accumulated = seed_metrics;
    else
        for i = 1:numel(seed_metrics)
            accumulated(i) = add_metrics(accumulated(i), seed_metrics(i)); %#ok<AGROW>
        end
    end
end

metrics = accumulated;
for i = 1:numel(metrics)
    metrics(i) = scale_metrics(metrics(i), 1 / numel(seeds));
end
end


function a = add_metrics(a, b)
% Sum the numeric fields of two metric structs.
fields = setdiff(fieldnames(a), {'name'});
for k = 1:numel(fields)
    a.(fields{k}) = a.(fields{k}) + b.(fields{k});
end
end


function a = scale_metrics(a, factor)
% Scale the numeric fields of a metric struct.
fields = setdiff(fieldnames(a), {'name'});
for k = 1:numel(fields)
    a.(fields{k}) = a.(fields{k}) * factor;
end
end


function write_rows(file_id, sweep_name, array, cell_name, signal_db, jammer_db, ...
                    duty_cycle, separation_deg, metrics)
% One CSV row per approach.
for i = 1:numel(metrics)
    m = metrics(i);
    fprintf(file_id, '%s,%s,%d,%s,%g,%g,%g,%g,%s,%.2f,%.2f,%.2f,%.1f,%.1f,%.2f,%.2f,%.2f,%.2f\n', ...
        sweep_name, array.name, array.n_elements, cell_name, signal_db, jammer_db, ...
        duty_cycle, separation_deg, m.name, m.mean_sinr_db, m.achievable_db, ...
        m.oracle_gap_db, m.track_score_pct, m.availability_pct, m.sjr_out_db, ...
        m.jammer_rejection_db, m.null_depth_db, m.jammer_residual_db);
end
end


function word = strength_word(level_db, levels_db)
% 'weak' / 'strong' label for the lower / upper level of a two-point sweep.
if level_db <= min(levels_db)
    word = 'weak';
else
    word = 'strong';
end
end
