function inspect_arrays(arrays)
% ══════════════════════════════════════════════════════════════════
% INSPECT_ARRAYS
% Parser-first check of the two device arrays chosen for Room-optimization.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization (R0 check)
% ══════════════════════════════════════════════════════════════════
%
%   INSPECT_ARRAYS() loads spacing0.6 and irregular_array_3 through the
%   unmodified antijam_clear loaders. INSPECT_ARRAYS(arrays) takes an
%   (n x 2) cell of {folder name under data/, {component names}} instead.
%   Prints, per array:
%     - every available polarization component's mean realized gain over the
%       sphere, summed over elements -- the largest names the "dominant
%       polarization" the AP is assumed to radiate in;
%     - for the dominant component: the direction of peak mean element gain
%       and the upper/lower hemisphere split (which way the array faces);
%     - element positions fitted from the pattern phase, the aperture, and
%       the far-field distance 2 D^2 / lambda.
%
%   A check, not part of the implementation. Run from any folder.

here = fileparts(mfilename('fullpath'));
repo = fullfile(here, '..', '..');
addpath(fullfile(repo, 'MATLAB', 'antijam_clear'), ...
        fullfile(repo, 'MATLAB', 'matlab_utils'), ...
        fullfile(repo, 'MATLAB', 'anti-jammer-OFDM'));

WAVELENGTH_M = 299792458 / 2.4e9;
% AP at the 3 m ceiling, device at 1 m: the shortest LOS, straight below.
CLOSEST_AP_M = 2.0;

if nargin < 1
    arrays = {'spacing0.6',        {'Copol', 'Cross'};
              'irregular_array_3', {'Theta', 'Phi', 'Copol', 'Cross'}};
end

for a = 1:size(arrays, 1)
    folder = fullfile(repo, 'data', arrays{a, 1});
    components = arrays{a, 2};
    fprintf('\n=== %s ===\n', arrays{a, 1});

    sphere_gain = zeros(1, numel(components));
    cubes = cell(1, numel(components));
    element_gain = cell(1, numel(components));
    for c = 1:numel(components)
        [cube, theta_deg, phi_deg] = load_array(folder, components{c});
        cubes{c} = cube;
        % sin(theta) quadrature weights, normalised to average over the sphere
        weight = sind(theta_deg(:)) * ones(1, numel(phi_deg));
        weight = weight / sum(weight(:));
        per_element = squeeze(sum(sum(abs(cube) .^ 2 .* ...
                      reshape(weight, [1 size(weight)]), 2), 3));
        element_gain{c} = per_element(:);
        sphere_gain(c) = sum(per_element);
        fprintf('  %-6s mean gain over sphere: %.3f summed over %d elements (per element %.3f .. %.3f)\n', ...
                components{c}, sphere_gain(c), size(cube, 1), min(per_element), max(per_element));
    end
    fprintf('  grid: %d theta x %d phi, %g .. %g deg / %g .. %g deg\n', numel(theta_deg), ...
            numel(phi_deg), theta_deg(1), theta_deg(end), phi_deg(1), phi_deg(end));

    [~, dominant] = max(sphere_gain);
    cube = cubes{dominant};
    mean_gain = squeeze(mean(abs(cube) .^ 2, 1));            % (n_theta x n_phi)
    [peak, index] = max(mean_gain(:));
    [theta_index, phi_index] = ind2sub(size(mean_gain), index);
    upper = theta_deg <= 90;
    weight = sind(theta_deg(:)) * ones(1, numel(phi_deg));
    upper_share = sum(sum(mean_gain(upper, :) .* weight(upper, :))) / sum(sum(mean_gain .* weight));
    fprintf('  dominant component: %s (%.0f%% of the total in its basis)\n', components{dominant}, ...
            100 * sphere_gain(dominant) / sum(sphere_gain(pair_of(dominant, numel(components)))));
    fprintf('  peak mean element gain %.1f dBi at theta %g, phi %g; %.0f%% of radiated power in theta <= 90\n', ...
            10 * log10(peak), theta_deg(theta_index), phi_deg(phi_index), 100 * upper_share);

    [offsets, coherence] = estimate_phase_centres(cube, theta_deg, phi_deg);
    distances = sqrt(sum((permute(offsets, [1 3 2]) - permute(offsets, [3 1 2])) .^ 2, 3));
    aperture_wavelengths = max(distances(:));
    fprintf('  fitted positions (wavelengths, relative to element 1), coherence >= %.2f:\n', min(coherence));
    fprintf('    x %6.2f .. %6.2f   y %6.2f .. %6.2f   z %6.2f .. %6.2f\n', ...
            min(offsets(:, 1)), max(offsets(:, 1)), min(offsets(:, 2)), max(offsets(:, 2)), ...
            min(offsets(:, 3)), max(offsets(:, 3)));
    fprintf('  aperture %.2f wavelengths = %.1f cm; far field 2D^2/lambda = %.2f m\n', ...
            aperture_wavelengths, 100 * aperture_wavelengths * WAVELENGTH_M, ...
            2 * aperture_wavelengths ^ 2 * WAVELENGTH_M);

    % The largest element subset whose far field starts at the closest AP
    % distance: 2 D^2 / lambda <= R  ->  D <= sqrt(R * lambda / 2).
    max_aperture = sqrt(CLOSEST_AP_M * WAVELENGTH_M / 2) / WAVELENGTH_M;
    subset = largest_compact_subset(distances, max_aperture);
    ids = element_ids(folder);
    basis = pair_of(dominant, numel(components));
    dominant_share = element_gain{dominant} ./ (element_gain{basis(1)} + element_gain{basis(2)});
    subset_aperture = max(max(distances(subset, subset)));
    fprintf('  largest subset with aperture <= %.2f wavelengths (far field from %.1f m), greedy:\n', ...
            max_aperture, CLOSEST_AP_M);
    fprintf('    %d elements, files [%s], aperture %.2f wavelengths = %.1f cm\n', numel(subset), ...
            strjoin(arrayfun(@num2str, ids(subset).', 'UniformOutput', false), ' '), ...
            subset_aperture, 100 * subset_aperture * WAVELENGTH_M);
    fprintf('    per-element share in %s: %.0f%% .. %.0f%%\n', components{dominant}, ...
            100 * min(dominant_share(subset)), 100 * max(dominant_share(subset)));
end
end

function best = largest_compact_subset(distances, max_aperture)
% Greedy: from every seed element, add the nearest elements while every
% pairwise distance stays within max_aperture; keep the largest result.
best = 1;
for seed = 1:size(distances, 1)
    [~, order] = sort(distances(seed, :));
    members = seed;
    for k = order(2:end)
        if all(distances(k, members) <= max_aperture)
            members(end + 1) = k; %#ok<AGROW>
        end
    end
    if numel(members) > numel(best)
        best = sort(members);
    end
end
end

function ids = element_ids(folder)
% File indices in load order: both loaders sort by the bracketed index.
listing = [dir(fullfile(folder, '*.ffs')); dir(fullfile(folder, '*.txt'))];
ids = zeros(numel(listing), 1);
for n = 1:numel(listing)
    token = regexp(listing(n).name, '\[(\d+)\]', 'tokens', 'once');
    ids(n) = str2double(token{1});
end
ids = sort(ids);
end

function members = pair_of(index, n_components)
% The two components forming one orthogonal basis: {1,2} or {3,4}.
if n_components == 2 || index <= 2
    members = [1 2];
else
    members = [3 4];
end
end
