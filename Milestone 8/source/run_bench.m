function out_folder = run_bench(config_path, mode, out_folder)
% ══════════════════════════════════════════════════════════════════
% RUN_BENCH
% The bench without the window: a config file in, results and reports out.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   out_folder = RUN_BENCH(config_path, mode, out_folder)
%
%   run_bench('bench_config.yaml', 'single', 'results')
%   run_bench('bench_config.yaml', 'preview', 'results')
%   run_bench('bench_config.yaml', 'simulate', 'results')
%
%   MODES
%     'single'   : bench_single on each configured array: single_<array>.mat,
%                  .csv and .html.
%     'preview'  : bench_sweep with the analytic preview: sweep_preview.mat,
%                  .csv and .html.
%     'simulate' : bench_sweep with the packet simulation: sweep_simulate.mat,
%                  .csv and .html.
%   Each run writes into a new time-stamped folder under out_folder, with a
%   copy of the configuration used. The warnings are printed and kept in the
%   results.
%
%   Inputs:
%       config_path : the YAML configuration.
%       mode        : 'single' | 'preview' | 'simulate'.
%       out_folder  : where the results folder is made.
%
%   Outputs:
%       out_folder : the results folder written.

here = fileparts(mfilename('fullpath'));
addpath(genpath(here));
if ~ismember(mode, {'single', 'preview', 'simulate'})
    error('run_bench:Mode', 'mode must be ''single'', ''preview'' or ''simulate''.');
end
raw = read_config(config_path);
[cfg, warnings] = validate_config(raw, fileparts(full_path(config_path)));
for k = 1:numel(warnings)
    fprintf('WARNING: %s\n', warnings{k});
end
out_folder = fullfile(out_folder, sprintf('%s_%s', datestr(now, 'yyyy-mm-dd_HHMMSS'), mode));
mkdir(out_folder);
write_config(raw, fullfile(out_folder, 'config_used.yaml'), fileparts(config_path));
progress = @(done, total) report(done, total);

models = cell(1, numel(cfg.arrays));
for a = 1:numel(cfg.arrays)
    fprintf('loading %s ...\n', cfg.arrays(a).name);
    models{a} = array_load(cfg.arrays(a), cfg.carrier_hz);
end
if strcmp(mode, 'single')
    for a = 1:numel(cfg.arrays)
        result = bench_single(cfg, warnings, models{a}, cfg.sweep.workers, progress);
        base = fullfile(out_folder, sprintf('single_%s', result.array));
        save([base, '.mat'], 'result', '-v7');
        export_csv(result, [base, '.csv']);
        export_html(result, [base, '.html'], models{a}, raw);
        print_summary(result);
    end
else
    sweep = bench_sweep(cfg, warnings, models, mode, cfg.sweep.workers, progress);
    base = fullfile(out_folder, sprintf('sweep_%s', mode));
    save([base, '.mat'], 'sweep', '-v7');
    export_csv(sweep, [base, '.csv']);
    export_html(sweep, [base, '.html'], [], raw, struct('dB', [], 'Mbps', []));   % automatic scales
end
fprintf('results in %s\n', out_folder);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function keep_going = report(done, total)
% One line per finished job (bench_dispatch also calls while it waits).
persistent last
if done > 0 && ~isequal(last, [done, total])
    fprintf('  %d / %d\n', done, total);
end
last = [done, total];
keep_going = true;
end

function print_summary(result)
s = result.summary;
fprintf('%s: median over %d runs\n', result.array, s.n_runs);
fprintf('  %-10s %8s %8s %10s %10s\n', '', 'MER', 'SINR', 'to oracle', 'to no-jam');
for c = 1:numel(s.methods)
    fprintf('  %-10s %8.2f %8.2f %10.2f %10.2f\n', s.methods{c}, s.mer_db(c), s.sinr_db(c), ...
            s.gap_oracle_mer(c), s.gap_nojam_mer(c));
end
end
