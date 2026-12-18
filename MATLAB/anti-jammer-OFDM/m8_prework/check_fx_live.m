function report = check_fx_live()
% ══════════════════════════════════════════════════════════════════
% CHECK_FX_LIVE
% [M8-PRE fixes] The live pass against the offline selection: with the
% switches acting in the code, every packet's MER and every switch / drop
% decision must equal what analyze_fx selects from the measuring pass.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md, section "F1-F3")
% ══════════════════════════════════════════════════════════════════
%
%   report = CHECK_FX_LIVE()
%
%   For every results/fx/*_live.mat: its measuring-pass twin and the stored
%   reference columns give, at fx_design's T1 / T2 / statistic, the selected
%   MER per packet of guard+F3, +F1 and +F1+F2. The live MER must match to
%   1e-4 dB (both stored in single) and the live fix logs' decisions must
%   match exactly. Errors out on the first mismatch.

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(fileparts(this_folder), 'agnostic_pilot'));
TOL_DB = 1e-4;
dx = fx_design();
if ~(isfinite(dx.t1_db) && isfinite(dx.t2_db) && ismember(dx.f1_statistic, {'tail_mean', 'block_max'}))
    error('check_fx_live:NoThresholds', 'fx_design''s thresholds are not set.');
end
s_gap = 5 + strcmp(dx.f1_statistic, 'block_max');      % fix-log column of the gap-weight ratio
files = dir(fullfile(this_folder, 'results', 'fx', '*_live.mat'));
report = struct('file', {}, 'packets', {}, 'worst_db', {}, 'switches', {}, 'drops', {});
for f = 1:numel(files)
    live_path = fullfile(files(f).folder, files(f).name);
    L = load(live_path);
    M = load(strrep(live_path, '_live.mat', '_measure.mat'));
    if isfield(L, 'errors')                                      % steady replay
        n = L.row;
        pairs_of = @(k) deal(-10 * log10(double(L.errors{k})), -10 * log10(double(M.errors{k})), ...
                             double(M.fixlogs{k}(:, :, end)), double(L.fixlogs{k}));
        live_cols = L.COLUMNS;
        meas_cols = M.COLUMNS;
        live_logged = L.COLUMNS(L.LOGGED);
        ref = @(k, mer_m) [mer_m(:, strcmp(meas_cols, 'guard_f3m')), mer_m(:, strcmp(meas_cols, 'max_sinr_rule')), ...
                           mer_m(:, strcmp(meas_cols, 'plain'))];
    elseif isfield(L, 'done_pairs')                              % W1 / W2 study
        n = numel(L.runs);
        stored = load(fullfile(this_folder, 'results', 'w12', strrep(files(f).name, '_live.mat', '.mat')), ...
                      'runs', 'METHODS');
        pairs_of = @(k) deal(double(L.runs(k).mer), double(M.runs(k).mer), ...
                             double(M.runs(k).fixlog(:, :, strcmp(M.METHODS, 'guard_f3m'))), double(L.runs(k).fixlog));
        live_cols = L.METHODS;
        live_logged = L.METHODS;
        ref = @(k, mer_m) [mer_m(:, 2), double(stored.runs(k).mer(:, strcmp(stored.METHODS, 'max_sinr_rule'))), ...
                           double(stored.runs(k).mer(:, strcmp(stored.METHODS, 'quiescent')))];
    else                                                         % W5 grid
        n = numel(L.runs);
        if ~isequal(L.jobs, M.jobs)
            error('check_fx_live:Jobs', '%s: the passes ran other jobs.', files(f).name);
        end
        if L.paired
            stored = load(fullfile(this_folder, 'results', 'w5', strrep(files(f).name, '_live.mat', '.mat')), ...
                          'runs', 'jobs', 'METHODS');
            [~, index] = ismember(L.jobs, stored.jobs, 'rows');
            ref = @(k, mer_m) [mer_m(:, 2), double(stored.runs(index(k)).mer(:, strcmp(stored.METHODS, 'max_sinr_rule'))), ...
                               double(stored.runs(index(k)).mer(:, strcmp(stored.METHODS, 'plain')))];
        else
            ref = @(k, mer_m) [mer_m(:, strcmp(M.COLUMNS, 'guard_f3m')), mer_m(:, strcmp(M.COLUMNS, 'max_sinr_rule')), ...
                               mer_m(:, strcmp(M.COLUMNS, 'plain'))];
        end
        pairs_of = @(k) deal(double(L.runs(k).mer), double(M.runs(k).mer), ...
                             double(M.runs(k).fixlog(:, :, strcmp(M.COLUMNS(M.LOGGED), 'guard_f3m'))), ...
                             double(L.runs(k).fixlog));
        live_cols = L.COLUMNS;
        live_logged = L.COLUMNS(L.LOGGED);
    end
    worst = 0; packets = 0; switches = 0; drops = 0;
    for k = 1:n
        [mer_l, mer_m, stat, log_l] = pairs_of(k);
        r = ref(k, mer_m);                                       % [guard+F3, max SINR, plain]
        drop = stat(:, 2) > dx.t2_db & stat(:, 3) < dx.t2_db;
        switch1 = stat(:, s_gap) > dx.t1_db;
        stat2 = stat(:, s_gap);
        stat2(drop) = stat(drop, s_gap + 2);
        switch2 = stat2 > dx.t1_db;
        f1 = r(:, 1);  f1(switch1) = r(switch1, 2);
        f12 = r(:, 1); f12(drop) = r(drop, 3); f12(switch2) = r(switch2, 2);
        expected = [r(:, 1), f1, f12];
        got = [mer_l(:, strcmp(live_cols, 'guard_f3')), mer_l(:, strcmp(live_cols, 'guard_f3_f1')), ...
               mer_l(:, strcmp(live_cols, 'guard_f3_f1_f2'))];
        worst = max(worst, max(abs(got(:) - expected(:))));
        log_f1 = log_l(:, :, strcmp(live_logged, 'guard_f3_f1'));
        log_f12 = log_l(:, :, strcmp(live_logged, 'guard_f3_f1_f2'));
        if ~isequal(log_f1(:, 9) == 1, switch1) || ~isequal(log_f12(:, 4) == 1, drop) || ~isequal(log_f12(:, 9) == 1, switch2)
            error('check_fx_live:Decisions', '%s run %d: the live decisions differ from the offline selection.', ...
                  files(f).name, k);
        end
        if ~(worst <= TOL_DB)
            error('check_fx_live:Mer', '%s run %d: live MER differs from the offline selection by %.3g dB.', ...
                  files(f).name, k, worst);
        end
        packets = packets + size(got, 1);
        switches = switches + sum(switch1) + sum(switch2);
        drops = drops + sum(drop);
    end
    report(end + 1) = struct('file', files(f).name, 'packets', packets, 'worst_db', worst, ...
                             'switches', switches, 'drops', drops); %#ok<AGROW>
    fprintf('  %-55s %7d packets, worst %.1e dB, %d switches, %d drops: MATCH\n', files(f).name, packets, ...
            worst, switches, drops);
end
fprintf('check_fx_live: %d files, all match\n', numel(report));
end
