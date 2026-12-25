function map = bench_jammer_map(cfg, cfg_warnings, models, progress_fn)
% ══════════════════════════════════════════════════════════════════
% BENCH_JAMMER_MAP
% The loss at every jammer direction: the signal where Setup puts it, the
% jammer moved over the sky, each direction previewed.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   map = BENCH_JAMMER_MAP(cfg, cfg_warnings, models, progress_fn)
%
%   THE DIRECTIONS. theta from jammer_map.theta_deg(1) up to (2), phi
%   likewise, every jammer_map.step_deg; a phi of min + 360 is min again,
%   counted once. Each is snapped to the CST grid by steering, as any jammer.
%
%   EACH DIRECTION is a preview (bench_preview: the steady state of a
%   continuous jammer) per hardware build (run.seeds), with the signal at
%   geometry.signal. Its value per column is the median over the builds, as
%   a sweep cell's.
%
%   THE ELEMENT GAIN, jammer_map.element_gain. The simulator takes the SNR
%   and JNR per port; the mode says how the map's levels become those:
%     'real', to compare ARRAYS: the map's SNR and JNR are what a lossless,
%        matched isotropic antenna (0 dBi) would receive at the array. Each
%        array adds its own mean element gain (realized, in the component
%        chosen) toward the signal and toward each jammer direction:
%            SNR_port = SNR + G(signal),   JNR_port = JNR + G(jammer).
%     'normalised', to compare ALGORITHMS: the map's SNR and JNR are per
%        port, the same for every array and direction. The gains are divided
%        out, so an array gets no credit for gain toward the signal or for
%        low gain toward the jammer.
%
%   MAX SINR'S LOADING is one value per array, as Setup sets it. In 'real'
%   the rule's SNR top is read as the map's SNR is, at 0 dBi, and moves with
%   the array's gain toward the signal: with one per-port top for all, an
%   array would pay for its own gain with too light a loading. A loading set
%   as a value is used as it is.
%
%   THE WEIGHTS. Each direction stands for its patch of sky, one step by
%   one step, clipped at the poles: (cos(theta - h) - cos(theta + h)) * step
%   in steradians, h half a step. They sum to the area mapped: 4 pi for the
%   whole sphere. bench_map_summary uses them.
%
%   THE FLAGS, per array (its own beamwidth):
%     in_guard    : the jammer within the guard sector of the signal (half
%                   the wider 3 dB beamwidth): no method can null it there
%                   without losing the signal.
%     near_mirror : within the guard sector of the signal's theta-mirror
%                   (180 - theta_s, phi_s). A planar array cannot tell that
%                   direction from the signal (mirror_coherence near 1).
%
%   Inputs:
%       cfg          : struct from validate_config.
%       cfg_warnings : {cell} from validate_config, carried into the map.
%       models       : 1 x n_arrays cell of array_load models, in cfg order.
%       progress_fn  : handle, keep_going = progress_fn(done, total), or [].
%
%   Outputs:
%       map : struct with fields config, engine ('preview'), validated,
%             warnings, signal_deg (1 x 2), element_gain ('real' |
%             'normalised'), snr_db, jnr_db (at 0 dBi, or per port),
%             theta_deg (1 x T), phi_deg (1 x F), weights_sr (T x F),
%             angle_to_signal_deg (T x F),
%             cancelled, seconds, and arrays (1 x n_arrays) with fields
%             name, methods (1 x C, as a sweep's), loading, guard_deg,
%             mirror_deg (1 x 2), mirror_coherence, is_mirror_ambiguous,
%             in_guard, near_mirror (T x F logical), n_runs (T x F),
%             signal_gain_dbi, snr_port_db, jammer_gain_dbi (T x F),
%             jnr_port_db (T x F), nojam_mer_db, nojam_sinr_db (T x F), and (T x F x C) mer_db, sinr_db,
%             gap_oracle_mer, gap_nojam_mer, gap_oracle_sinr,
%             gap_nojam_sinr, rate_mean, rate_median_mer.

% ────────────────────────── CONSTANTS ─────────────────────────────

FIELDS = {'mer_db', 'sinr_db', 'gap_oracle_mer', 'gap_nojam_mer', 'gap_oracle_sinr', 'gap_nojam_sinr', ...
          'rate_mean', 'rate_median_mer'};
ANGLE_TOLERANCE_DEG = 1e-9;

% ────────────────────────── THE DIRECTIONS ────────────────────────

clock_start = tic;
m = cfg.jammer_map;
step = m.step_deg;
[theta, phi] = bench_map_directions(m);
half = step / 2;
band_sr = cosd(max(theta - half, 0)) - cosd(min(theta + half, 180));
weights = band_sr(:) * repmat(step * pi / 180, 1, numel(phi));
[PHI, THETA] = meshgrid(phi, theta);
directions = [THETA(:), PHI(:)];
n_dir = size(directions, 1);
signal = cfg.geometry.signal;
is_real = strcmp(m.element_gain, 'real');
seeds = cfg.run.seeds;
n_builds = numel(seeds);
if numel(models) ~= numel(cfg.arrays)
    error('bench_jammer_map:Models', 'One model per configured array is needed.');
end

% ────────────────────────── ARRAYS, TRUTHS, LOADINGS ──────────────

warnings = cfg_warnings(:).';
shared = struct('cfg', cfg, 'models', {models}, 'truths', {cell(1, numel(models))}, ...
                'loadings', zeros(1, numel(models)), 'snr_port_db', zeros(1, numel(models)), ...
                'jnr_port_db', zeros(numel(models), n_dir), 'directions', directions, 'jobs', []);
arrays = struct([]);
for a = 1:numel(models)
    model = models{a};
    warnings = [warnings, model.warnings(:).']; %#ok<AGROW>
    grid_step = min(median(diff(model.theta_deg)), median(diff(model.phi_deg)));
    if step < grid_step - ANGLE_TOLERANCE_DEG
        warnings{end + 1} = sprintf(['%s: the map''s step (%g deg) is finer than the CST grid (%g deg): ' ...
            'directions closer than the grid step are the same grid point.'], model.name, step, grid_step); %#ok<AGROW>
    end
    % A jammer opposite the signal: the check's errors (illumination, the
    % sweep's band) without its in-beam warning; the map flags every direction.
    opposite = [180 - signal(1), mod(signal(2) + 180, 360)];
    profile = check_geometry(model, [signal, opposite], 1e6 * cfg.link.samples_per_us);
    signal_gain_dbi = element_gain_dbi(model, signal);
    jammer_gain_dbi = zeros(1, n_dir);
    for d = 1:n_dir
        jammer_gain_dbi(d) = element_gain_dbi(model, directions(d, :));
    end
    shared.snr_port_db(a) = m.snr_db;
    shared.jnr_port_db(a, :) = m.jnr_db;
    snr_top_db = cfg.loading.snr_top_db;
    if is_real
        shared.snr_port_db(a) = m.snr_db + signal_gain_dbi;
        shared.jnr_port_db(a, :) = m.jnr_db + jammer_gain_dbi;
        snr_top_db = snr_top_db + signal_gain_dbi;
    end
    shared.loadings(a) = bench_loading(cfg, model, profile, snr_top_db);
    truths = cell(1, n_builds);
    for b = 1:n_builds
        if cfg.hardware.is_clean
            truths{b} = model;
        else
            truths{b} = hardware_build(model, cfg.hardware, cfg.hardware.build_seeds(b));
        end
    end
    shared.truths{a} = truths;
    mirror = [180 - signal(1), signal(2)];
    entry = struct('name', model.name, 'methods', {{}}, 'loading', shared.loadings(a), ...
                   'guard_deg', profile.guard_deg, 'mirror_deg', mirror, ...
                   'mirror_coherence', profile.mirror_coherence, ...
                   'is_mirror_ambiguous', profile.is_mirror_ambiguous, ...
                   'in_guard', separation(signal, THETA, PHI) <= profile.guard_deg, ...
                   'near_mirror', separation(mirror, THETA, PHI) <= profile.guard_deg & ...
                                  separation(signal, mirror(1), mirror(2)) > profile.guard_deg, ...
                   'signal_gain_dbi', signal_gain_dbi, 'snr_port_db', shared.snr_port_db(a), ...
                   'jammer_gain_dbi', reshape(jammer_gain_dbi, size(THETA)), ...
                   'jnr_port_db', reshape(shared.jnr_port_db(a, :), size(THETA)), ...
                   'n_runs', zeros(size(THETA)), 'nojam_mer_db', nan(size(THETA)), 'nojam_sinr_db', nan(size(THETA)));
    if isempty(arrays)
        arrays = entry;
    else
        arrays(end + 1) = entry; %#ok<AGROW>
    end
end

% ────────────────────────── THE JOBS ──────────────────────────────

[A, D, B] = ndgrid(1:numel(models), 1:n_dir, 1:n_builds);
shared.jobs = [A(:), D(:), B(:)];
[runs, cancelled] = bench_dispatch(size(shared.jobs, 1), @map_job, shared, 0, progress_fn);   % ms a job: no pool

% ────────────────────────── MEDIANS PER DIRECTION ─────────────────

for a = 1:numel(models)
    for d = 1:n_dir
        pick = find(shared.jobs(:, 1) == a & shared.jobs(:, 2) == d & ~cellfun(@isempty, runs(:)));
        if isempty(pick)
            continue
        end
        direction_runs = [runs{pick}];
        stats = arrayfun(@(r) bench_run_stats(r, cfg), direction_runs);
        summary = bench_summary(stats, direction_runs(1).methods);
        if isempty(arrays(a).methods)
            arrays(a).methods = summary.methods;
            for f = FIELDS
                arrays(a).(f{1}) = nan(numel(theta), numel(phi), numel(summary.methods));
            end
        end
        [i, j] = ind2sub([numel(theta), numel(phi)], d);
        for f = FIELDS
            arrays(a).(f{1})(i, j, :) = reshape(summary.(f{1}), 1, 1, []);
        end
        arrays(a).nojam_mer_db(i, j) = median([direction_runs.nojam_mer_db]);
        arrays(a).nojam_sinr_db(i, j) = median([direction_runs.nojam_sinr_db]);
        arrays(a).n_runs(i, j) = numel(direction_runs);
    end
end

map = struct('config', cfg, 'engine', 'preview', 'validated', cfg.validated, ...
             'warnings', {unique(warnings, 'stable')}, 'signal_deg', signal, ...
             'element_gain', m.element_gain, 'snr_db', m.snr_db, 'jnr_db', m.jnr_db, 'theta_deg', theta, ...
             'phi_deg', phi, 'weights_sr', weights, 'angle_to_signal_deg', separation(signal, THETA, PHI), ...
             'arrays', arrays, 'cancelled', cancelled, ...
             'seconds', toc(clock_start));
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function run = map_job(shared, k)
% One preview: its array, jammer direction and build.
job = shared.jobs(k, :);
[a, d, b] = deal(job(1), job(2), job(3));
cfg = shared.cfg;
cfg.power.snr_port_db = shared.snr_port_db(a);
cfg.power.jnr_port_db = shared.jnr_port_db(a, d);
pair = [cfg.geometry.signal, shared.directions(d, :)];
run = bench_preview(cfg, shared.models{a}, shared.truths{a}{b}, pair, shared.loadings(a));
end

function gain_dbi = element_gain_dbi(model, direction)
% The elements' mean realized gain toward a direction, the gain link_powers
% divides out of a per-port level.
gain_dbi = 10 * log10(mean(abs(steering(model, direction(1), direction(2))) .^ 2));
end

function angle_deg = separation(direction, theta_deg, phi_deg)
% The great-circle angle from one direction to each of many (as
% angle_between, vectorized). Units: degrees.
u = [sind(direction(1)) * cosd(direction(2)), sind(direction(1)) * sind(direction(2)), cosd(direction(1))];
x = sind(theta_deg) .* cosd(phi_deg);
y = sind(theta_deg) .* sind(phi_deg);
z = cosd(theta_deg);
along = u(1) * x + u(2) * y + u(3) * z;
across = sqrt((u(2) * z - u(3) * y) .^ 2 + (u(3) * x - u(1) * z) .^ 2 + (u(1) * y - u(2) * x) .^ 2);
angle_deg = atan2d(across, along);
end
