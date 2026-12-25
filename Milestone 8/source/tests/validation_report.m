function report = validation_report(examples_folder, workers, csv_file)
% ══════════════════════════════════════════════════════════════════
% VALIDATION_REPORT
% The bench against the studies' headline numbers, cell by cell, and the
% preview against the simulation on the same cases.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (tests)
% ══════════════════════════════════════════════════════════════════
%
%   report = VALIDATION_REPORT(examples_folder, workers, csv_file)
%
%   From source/tests:   validation_report('../../examples', 4, 'validation.csv')
%
%   THE CASES are the studies' steady replay (reference/prework_reference.mat,
%   steady_grid): both example arrays, port SNR 5 and 20, a CW jammer at
%   +3.28 MHz, JNR -5 / 0 / 5 / 10 / 20 / 40, 12 direction pairs, and per
%   pair 3 noise seeds on clean hardware and 3 hardware builds with the
%   calibration errors (1 deg, 0.5 dB, -30 dB): 1728 runs of 60 packets,
%   packets 30-60 scored. Max SINR uses the loading the studies used.
%
%   PER CELL (array x SNR x JNR x hardware, 36 runs) the median loss to the
%   oracle of gap MVDR, max SINR and the plain beam, three ways:
%     studies  : the stored numbers;
%     bench    : the same runs simulated by this bench;
%     preview  : the bench's analytic preview of the same runs.
%   The bench must equal the studies (same seeds: within 0.05 dB); the
%   preview's difference to the bench is its accuracy.
%
%   Takes about 5 minutes on 4 workers (about 17 on one).
%
%   Inputs:
%       examples_folder : folder of the example configs (one per array).
%       workers         : pool size; 0 for a plain loop.
%       csv_file        : where the per-cell table is written ('' for none).
%
%   Outputs:
%       report : struct with fields cells (table), and the summary numbers
%                printed: largest bench - studies difference, cells within
%                0.30 dB, the preview's median and largest error.

here = fileparts(mfilename('fullpath'));
addpath(genpath(fileparts(here)));
reference = load(fullfile(here, 'reference', 'prework_reference.mat'));
grid = reference.steady_grid;
errors = struct('phase_rms_deg', reference.knobs.phase_rms_deg, 'gain_rms_db', reference.knobs.gain_rms_db, ...
                'pattern_noise_db', reference.knobs.sigma_db, 'correlation_deg', reference.knobs.correlation_deg);

% ── the arrays, their hardware builds, one config per case ──
names = unique({grid.array}, 'stable');
arrays = struct();
for a = 1:numel(names)
    path = fullfile(examples_folder, [names{a}, '.yaml']);
    cfg = validate_config(read_config(path), examples_folder);
    model = array_load(cfg.arrays(1), cfg.carrier_hz);
    truths = cell(1, numel(reference.hardware_seeds) + 1);
    truths{1} = model;
    for b = 1:numel(reference.hardware_seeds)
        truths{b + 1} = hardware_build(model, errors, reference.hardware_seeds(b));
    end
    arrays.(names{a}) = struct('path', path, 'model', model, 'truths', {truths});
end
configs = cell(1, numel(grid));
for k = 1:numel(grid)
    g = grid(k);
    configs{k} = case_config(arrays.(g.array).path, {'jammer.spectrum', 'cw', ...
        'jammer.cw_offset_mhz', 3.28125, 'jammer.band_mhz', [], 'jammer.period_us', [], 'jammer.duty', [], ...
        'jammer.phase_us', [], 'jammer.on_us', 0, 'jammer.off_us', [], 'power.snr_port_db', g.snr_port_db, ...
        'power.jnr_port_db', g.jnr_port_db, 'methods.gap_mvdr', true, 'methods.max_sinr', true, ...
        'methods.max_sinr_loading.source', 'value', 'methods.max_sinr_loading.value', g.loading, ...
        'run.settle_packets', 30, 'run.scored_packets_min', 30});
end

% ── every case, simulated and previewed ──
shared = struct('grid', grid, 'arrays', arrays, 'configs', {configs});
clock_start = tic;
progress = @(done, total) report_progress(done, total, clock_start);
[results, cancelled] = bench_dispatch(numel(grid), @case_job, shared, workers, progress);
if cancelled || any(cellfun(@isempty, results))
    error('validation_report:Incomplete', 'Not every case finished.');
end
results = [results{:}];

% ── per cell ──
hardware = {'clean', 'calibration errors'};
keys = [arrayfun(@(g) find(strcmp(names, g.array)), grid); [grid.snr_port_db]; [grid.jnr_port_db]; ...
        1 + ([grid.variant] >= 4)].';
[cells, ~, index] = unique(keys, 'rows', 'stable');
n_cells = size(cells, 1);
studies = zeros(n_cells, 3);
bench = zeros(n_cells, 3);
preview = zeros(n_cells, 3);
runs = zeros(n_cells, 1);
for c = 1:n_cells
    in = index == c;
    studies(c, :) = median([grid(in).oracle_mer].' - reshape([grid(in).mer], 3, []).', 1);
    bench(c, :) = median(vertcat(results(in).bench), 1);
    preview(c, :) = median(vertcat(results(in).preview), 1);
    runs(c) = sum(in);
end
cell_table = table(names(cells(:, 1)).', cells(:, 2), cells(:, 3), hardware(cells(:, 4)).', runs, ...
    studies(:, 1), bench(:, 1), preview(:, 1), studies(:, 2), bench(:, 2), preview(:, 2), ...
    studies(:, 3), bench(:, 3), preview(:, 3), 'VariableNames', {'array', 'snr_port_db', 'jnr_port_db', ...
    'hardware', 'runs', 'gap_mvdr_studies', 'gap_mvdr_bench', 'gap_mvdr_preview', 'max_sinr_studies', ...
    'max_sinr_bench', 'max_sinr_preview', 'plain_studies', 'plain_bench', 'plain_preview'});

report = struct();
report.cells = cell_table;
report.bench_difference_db = max(abs(bench - studies), [], 1);
report.gap_mvdr_within_030 = sum(bench(:, 1) <= 0.30);
report.preview_error_median_db = median(abs(preview - bench), 1);
report.preview_error_max_db = max(abs(preview - bench), [], 1);
report.n_cells = n_cells;
report.seconds = toc(clock_start);
fprintf('\n%d cells x %d runs (%.0f s)\n', n_cells, median(runs), report.seconds);
fprintf('bench - studies, largest |difference| (gap MVDR, max SINR, plain): %.2g, %.2g, %.2g dB\n', ...
        report.bench_difference_db);
fprintf('gap MVDR within 0.30 dB of the oracle: %d of %d cells\n', report.gap_mvdr_within_030, n_cells);
fprintf('preview - bench, median |error|: %.2f, %.2f, %.2f dB; largest: %.2f, %.2f, %.2f dB\n', ...
        report.preview_error_median_db, report.preview_error_max_db);
if nargin >= 3 && ~isempty(csv_file)
    writetable(cell_table, csv_file);
    fprintf('per cell: %s\n', csv_file);
end
end

% ════════════════════════════════════════════════════════════════════
% HELPER FUNCTIONS
% ════════════════════════════════════════════════════════════════════

function out = case_job(shared, k)
% One case: losses to the oracle of [gap MVDR, max SINR, plain], simulated
% over packets 30-60 and previewed.
g = shared.grid(k);
a = shared.arrays.(g.array);
cfg = shared.configs{k};
truth = a.truths{g.build + 1};
run = bench_run(cfg, a.model, truth, g.pair, g.seed, g.loading);
error_power = 10 .^ (-run.mer_db(30:60, :) / 10);
mer = -10 * log10(mean(error_power, 1));                       % columns: gap, max SINR, oracle, plain
look = bench_preview(cfg, a.model, truth, g.pair, g.loading);
out = struct('bench', mer(3) - mer([1, 2, 4]), 'preview', look.mer_db(3) - look.mer_db([1, 2, 4]));
end

function keep_going = report_progress(done, total, clock_start)
persistent last                                       % also called while a job runs: one line per count
if done > 0 && (mod(done, 50) == 0 || done == total) && ~isequal(last, done)
    fprintf('  %d / %d cases, %.0f s\n', done, total, toc(clock_start));
end
last = done;
keep_going = true;
end
