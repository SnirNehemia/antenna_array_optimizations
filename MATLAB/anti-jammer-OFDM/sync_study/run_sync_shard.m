function run_sync_shard(study, shard, n_shards, subset)
% ══════════════════════════════════════════════════════════════════
% RUN_SYNC_SHARD
% [SYNC] Every n_shards-th case of one study, saved to results/.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   RUN_SYNC_SHARD(study, shard, n_shards)            % shard = 1 .. n_shards
%   RUN_SYNC_SHARD(study, shard, n_shards, subset)    % only every subset-th case, for timing
%
%   Inputs:
%       study : handle, out = study(design, context, job).

if nargin < 4
    subset = 1;
end
design = sync_design();
context = sync_context(design);
jobs = sync_jobs(design, context);
jobs = jobs(1:subset:end);
jobs = jobs(shard:n_shards:end);
runs = cell(1, numel(jobs));
clock_start = tic;
for k = 1:numel(jobs)
    runs{k} = study(design, context, jobs(k));
end
runs = [runs{:}]; %#ok<NASGU>
folder = fullfile(fileparts(mfilename('fullpath')), 'results');
name = func2str(study);
if subset > 1
    name = [name, '_trial'];
end
save(fullfile(folder, sprintf('%s_%d_of_%d.mat', name, shard, n_shards)), 'runs', 'design', '-v7');
fprintf('%s shard %d: %d cases in %.0f s\n', name, shard, numel(jobs), toc(clock_start));
end
