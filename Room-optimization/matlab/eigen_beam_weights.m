function weights = eigen_beam_weights(snapshots)
% ══════════════════════════════════════════════════════════════════
% EIGEN_BEAM_WEIGHTS
% The proposed receiver: the dominant eigenvector of the sample covariance.
%
% Part of: Antenna Array Pattern Optimization Tool -- Room-optimization
% ══════════════════════════════════════════════════════════════════
%
%   weights = EIGEN_BEAM_WEIGHTS(snapshots)
%
%   With one transmitter and no interference the covariance is
%
%       R = E[x x'] = P h h' + sigma^2 I,
%
%   whose dominant eigenvector is h / |h|. Weights along h give
%   SNR = P |h|^2 / sigma^2, the most any weight vector can reach on that
%   channel (Cauchy-Schwarz): maximum-ratio combining of the direct path and
%   every reflection at once. Estimated from the samples alone -- no channel
%   model, position, orientation or direction.
%
%   The eigenvector's overall phase is arbitrary; it does not change the SNR,
%   and the receiver's channel estimate after the beamformer absorbs it.
%
%   Inputs:
%       snapshots : (n_elements x n_snapshots) complex, from simulate_room_snapshots.
%
%   Outputs:
%       weights : (n_elements x 1) complex, unit norm. Output is y = weights' * x.

n_snapshots = size(snapshots, 2);
sample_covariance = (snapshots * snapshots') / n_snapshots;
% Symmetrise against round-off so eig returns real eigenvalues in order.
sample_covariance = (sample_covariance + sample_covariance') / 2;
[eigenvectors, eigenvalues] = eig(sample_covariance);
[~, strongest] = max(real(diag(eigenvalues)));
weights = eigenvectors(:, strongest);
end
