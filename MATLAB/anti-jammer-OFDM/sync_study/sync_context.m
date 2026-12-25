function context = sync_context(design)
% ══════════════════════════════════════════════════════════════════
% SYNC_CONTEXT
% [SYNC] The shipped bench on the path, and per array: the model, three
% hardware builds, the direction pairs and max SINR's loading per pair.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          sync study (sync_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   context = SYNC_CONTEXT(design)
%
%   Pairs, seeds and builds are the shipped validation's, the calibration
%   errors and the loading rule the shipped configuration's. The array is cut
%   to the pairs' directions, as bench_single does. Kept in
%   results/context.mat, because reading the arrays takes most of a minute.
%
%   Inputs:
%       design : struct from sync_design.
%
%   Outputs:
%       context : struct with fields seeds, arrays (struct array: name, path,
%                 model, truths, pairs, loading).

here = fileparts(mfilename('fullpath'));
milestone = fullfile(here, '..', '..', '..', 'Milestone 8');
addpath(fullfile(milestone, 'source', 'tests'));
for name = {'array', 'bench', 'io', 'methods', 'score', 'sim'}
    addpath(fullfile(milestone, 'source', name{1}));
end
cache = fullfile(here, 'results', 'context.mat');
if exist(cache, 'file')
    stored = load(cache);
    if isequal(stored.pair_index, design.pair_index)
        context = stored.context;
        return
    end
end
reference = load(fullfile(milestone, 'source', 'tests', 'reference', 'prework_reference.mat'));
grid = reference.steady_grid;
context = struct('seeds', [20260912, 7, 101], 'arrays', []);
for name = unique({grid.array}, 'stable')
    path = fullfile(milestone, 'examples', [name{1}, '.yaml']);
    cfg = validate_config(read_config(path), fileparts(path));
    model = array_load(cfg.arrays(1), cfg.carrier_hz);
    pairs = unique(vertcat(grid(strcmp({grid.array}, name{1})).pair), 'rows', 'stable');
    pairs = pairs(design.pair_index, :);
    loading = zeros(size(pairs, 1), 1);
    for p = 1:size(pairs, 1)
        profile = check_geometry(model, pairs(p, :), cfg.link.sample_rate_hz);
        loading(p) = bench_loading(cfg, model, profile, cfg.loading.snr_top_db);
    end
    small = array_at_directions(model, pairs);
    truths = cell(1, numel(reference.hardware_seeds));
    for b = 1:numel(truths)
        truths{b} = hardware_build(small, cfg.hardware, reference.hardware_seeds(b));
    end
    context.arrays = [context.arrays, struct('name', name{1}, 'path', path, 'model', small, ...
        'truths', {truths}, 'pairs', pairs, 'loading', loading)];
end
if ~exist(fileparts(cache), 'dir')
    mkdir(fileparts(cache));
end
pair_index = design.pair_index;
save(cache, 'context', 'pair_index', '-v7');
end
