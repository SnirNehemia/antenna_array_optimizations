function [weights, direction_index] = steering_weights(snapshots, scan_manifold)
% ══════════════════════════════════════════════════════════════════
% STEERING_WEIGHTS
% Classical beam-steering: find the strongest direction, point a beam there.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   [weights, direction_index] = STEERING_WEIGHTS(snapshots, scan_manifold)
%
%   The literal reading of "beam-steering": scan beams over the sphere, keep
%   the one that collects the most power, and steer the matched beam
%   w = e(direction) there. It knows the array's own patterns (as any steering
%   system must) but nothing about the room, so the scan covers every
%   direction in the device's frame.
%
%   The scan is done on the dominant eigenvector u of the sample covariance,
%   score(d) = |e(d)' u|^2 / |e(d)|^2. With one transmitter and white noise this
%   peaks where the classical beamscan e' R e / e' e peaks, at a 16th of the
%   cost per direction.
%
%   It is a single-direction beam. In multipath it collects only what arrives
%   inside that beam; the gap to eigen_beam_weights is the multipath it leaves
%   behind. That gap is what this baseline exists to measure.
%
%   Inputs:
%       snapshots     : (n_elements x n_snapshots) complex.
%       scan_manifold : (n_elements x n_directions) complex steering vectors of
%                       the scan grid, from the array's own patterns.
%
%   Outputs:
%       weights         : (n_elements x 1) complex, the matched beam e(direction).
%       direction_index : column of scan_manifold that was chosen.

dominant = eigen_beam_weights(snapshots);
manifold_norm = sqrt(sum(abs(scan_manifold) .^ 2, 1));
score = abs(dominant' * scan_manifold) .^ 2 ./ manifold_norm .^ 2;
[~, direction_index] = max(score);
weights = scan_manifold(:, direction_index);
end
