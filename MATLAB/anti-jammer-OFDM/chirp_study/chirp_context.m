function context = chirp_context(design)
% ══════════════════════════════════════════════════════════════════
% CHIRP_CONTEXT
% [CHIRP] The shipped bench on the path, and per array: the model, the
% hardware builds, the direction pairs and max SINR's loading per pair.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          chirp study (chirp_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   context = CHIRP_CONTEXT(design)
%
%   The pairs, run seeds, build seeds and calibration errors are the shipped
%   validation's (tests/reference/prework_reference.mat). The loading is the
%   shipped configuration's rule, set for the top of the SNR range (20 dB).
%
%   Inputs:
%       design : struct from chirp_design.
%
%   Outputs:
%       context : struct with fields seeds, arrays (struct array: name, path,
%                 model, truths, pairs (n x 4), loading (n x 1)).

here = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(fileparts(here)));
milestone = fullfile(root, 'Milestone 8');
addpath(genpath(fullfile(milestone, 'source')));
reference = load(fullfile(milestone, 'source', 'tests', 'reference', 'prework_reference.mat'));
grid = reference.steady_grid;
context = struct('seeds', [20260912, 7, 101], 'arrays', []);
for name = unique({grid.array}, 'stable')
    path = fullfile(milestone, 'examples', [name{1}, '.yaml']);
    cfg = validate_config(read_config(path), fileparts(path));
    model = array_load(cfg.arrays(1), cfg.carrier_hz);
    pairs = unique(vertcat(grid(strcmp({grid.array}, name{1})).pair), 'rows', 'stable');
    pairs = pairs(1:design.n_pairs, :);
    truths = cell(1, numel(reference.hardware_seeds));
    for b = 1:numel(truths)
        truths{b} = hardware_build(model, cfg.hardware, reference.hardware_seeds(b));
    end
    loading = zeros(size(pairs, 1), 1);
    for p = 1:size(pairs, 1)
        profile = check_geometry(model, pairs(p, :), cfg.link.sample_rate_hz);
        loading(p) = bench_loading(cfg, model, profile, cfg.loading.snr_top_db);
    end
    context.arrays = [context.arrays, struct('name', name{1}, 'path', path, 'model', model, ...
        'truths', {truths}, 'pairs', pairs, 'loading', loading)];
end
end
