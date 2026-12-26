function [rows, columns, note] = bench_map_table(map, metric, reference, leave_out_guard)
% ══════════════════════════════════════════════════════════════════
% BENCH_MAP_TABLE
% A jammer map's summary as a table: one row per array and column, for
% comparing designs. The app's table and the HTML export show it.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [rows, columns, note] = BENCH_MAP_TABLE(map, metric, reference, leave_out_guard)
%
%   For a loss (metric 'mer' | 'sinr', to reference 'nojam' | 'oracle'):
%   the share of the sky at most 1 dB and 3 dB down, the median loss and
%   the loss 90 % of the sky stays under. For the level itself (reference
%   'level'): the level with no jammer, which carries the array's gain toward
%   the signal; the share at the link's top rate; the median and the level
%   90 % of the sky reaches. For the rate: the mean, the share
%   at the link's top rate, the median and the rate 90 % of the sky
%   reaches. All weighted by solid angle (bench_map_summary). With
%   leave_out_guard, each array's guard sector is left out.
%
%   Inputs:
%       map             : struct from bench_jammer_map.
%       metric          : 'mer' | 'sinr' | 'rate'.
%       reference       : 'nojam' | 'oracle' (a loss's reference) | 'level' (no loss).
%       leave_out_guard : true to leave out each array's guard sector.
%
%   Outputs:
%       rows    : (n x 6) cell of text: array, column, then the four values.
%       columns : 1 x 6 cell, the column names.
%       note    : what the numbers cover, in words.

% ────────────────────────── CONSTANTS ─────────────────────────────

SPHERE_SR = 4 * pi;

% ────────────────────────── THE ROWS ──────────────────────────────

is_rate = strcmp(metric, 'rate');
if is_rate
    columns = {'array', 'method', 'mean', 'at the top rate', 'median', 'worst 10 %'};
    top_rate = max(map.config.link.rate_table.rate_mbps);
    kind = 'rate';
elseif strcmp(reference, 'level')
    columns = {'array', 'method', 'no jammer', 'top rate', 'median', 'worst 10 %'};
    top_rate = max(map.config.link.rate_table.rate_mbps);
    kind = 'level';
else
    columns = {'array', 'method', [char(8804), ' 1 dB'], [char(8804), ' 3 dB'], 'median', 'worst 10 %'};
    top_rate = [];
    kind = 'loss';
end
rows = cell(0, 6);
guard_shares = {};
for a = 1:numel(map.arrays)
    A = map.arrays(a);
    if isempty(A.methods)                                % cancelled before any direction
        continue
    end
    include = true(size(map.weights_sr));
    if leave_out_guard
        include = ~A.in_guard;
    end
    guard_shares{end + 1} = sprintf('%.1f %% (%s)', ...
        100 * sum(map.weights_sr(A.in_guard)) / sum(map.weights_sr(:)), A.name); %#ok<AGROW>
    for c = 1:numel(A.methods)
        values = gui_plots('map_values', [], map, a, c, metric, reference);
        s = bench_map_summary(values, map.weights_sr, include, kind, top_rate);
        if is_rate
            numbers = {sprintf('%.1f', s.mean), percent(s.share_top), sprintf('%.1f', s.median), ...
                       sprintf('%.1f', s.p10)};
        elseif strcmp(kind, 'level')
            nojam = A.(sprintf('nojam_%s_db', metric));
            rate = bench_map_summary(A.rate_mean(:, :, c), map.weights_sr, include, 'rate', top_rate);
            numbers = {sprintf('%.1f', median(nojam(~isnan(nojam)))), percent(rate.share_top), ...
                       sprintf('%.1f', s.median), sprintf('%.1f', s.p10)};
        else
            numbers = {percent(s.share_1db), percent(s.share_3db), sprintf('%.2f', s.median), ...
                       sprintf('%.2f', s.p90)};
        end
        rows(end + 1, :) = [{A.name, gui_plots('label', A.methods{c})}, numbers]; %#ok<AGROW>
    end
end

% ────────────────────────── WHAT IT COVERS ────────────────────────

area = sum(map.weights_sr(:));
if abs(area - SPHERE_SR) < 1e-6 * SPHERE_SR
    where = 'the whole sphere';
else
    where = sprintf('%.0f %% of the sphere (the range mapped)', 100 * area / SPHERE_SR);
end
[~, label] = gui_plots('map_values', [], map, 1, 1, metric, reference);
words = power_reference(map.power_reference);
note = sprintf('%s%s over %s, weighted by solid angle. SNR and JNR %s. Guard sector: %s, %s.', ...
    upper(label(1)), label(2:end), where, words.where, ...
    strjoin(guard_shares, ', '), pick_text(leave_out_guard, 'left out', 'counted'));
if numel(map.arrays) > 1 && ~words.is_isotropic
    note = [note, ' Per port, each array is given its own signal strength: the rows compare jammer rejection, ' ...
            'not link strength.'];
elseif numel(map.arrays) > 1 && strcmp(kind, 'loss') && strcmp(reference, 'nojam')
    note = [note, ' Each array''s loss is to its own no-jammer level, so it hides gain: compare arrays by the ' ...
            'level or the rate.'];
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function text = percent(share)
if isnan(share)
    text = '';
else
    text = sprintf('%.0f %%', 100 * share);
end
end

function out = pick_text(condition, a, b)
if condition
    out = a;
else
    out = b;
end
end
