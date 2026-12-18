function covariance = covariance_update(covariance, samples, lambda)
% ══════════════════════════════════════════════════════════════════
% COVARIANCE_UPDATE
% One step of the exponentially forgetting sample covariance.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   covariance = COVARIANCE_UPDATE(covariance, samples, lambda)
%
%       R <- lambda R + (1 - lambda) X X' / n
%
%   The first call (covariance empty) takes X X' / n alone. The memory is
%   about 1 / (1 - lambda) packets: 10 at the validated lambda = 0.9.
%   Symmetrised on every step so rounding cannot make it non-Hermitian.
%
%   Inputs:
%       covariance : (n_el x n_el) or [] (no memory yet).
%       samples    : (n_el x n) snapshots, n >= 1.
%       lambda     : forgetting factor in [0, 1).
%
%   Outputs:
%       covariance : (n_el x n_el) Hermitian.

n_snapshots = size(samples, 2);
if n_snapshots < 1
    error('covariance_update:Empty', 'No snapshots to update the covariance with.');
end
block = (samples * samples') / n_snapshots;
if isempty(covariance)
    covariance = block;
else
    covariance = lambda * covariance + (1 - lambda) * block;
end
covariance = (covariance + covariance') / 2;
if ~all(isfinite(covariance(:)))
    error('covariance_update:NonFinite', 'The covariance is not finite: check the sample powers.');
end
end
