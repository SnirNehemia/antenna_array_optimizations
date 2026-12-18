function noise_power = noise_floor(covariance)
% ══════════════════════════════════════════════════════════════════
% NOISE_FLOOR
% The receiver noise power per element, read off a covariance matrix.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   noise_power = NOISE_FLOOR(covariance)
%
%   The median of the lower half of the eigenvalues. A jammer and the signal
%   take one eigenvalue each (a few for a wideband jammer across the band);
%   the rest are noise. The median of the lower half ignores them without
%   knowing how many there are. Diagonal loading is set in units of this
%   floor, so a loading of L means the same whatever the receiver gain.
%
%   Inputs:
%       covariance : (n x n) Hermitian, positive semidefinite.
%
%   Outputs:
%       noise_power : positive scalar. Units: as the covariance.

n_elements = size(covariance, 1);
eigenvalues = sort(real(eig(covariance)), 'descend');
lower_half = eigenvalues(ceil(n_elements / 2) + 1:end);
if isempty(lower_half)
    lower_half = eigenvalues(end);
end
noise_power = median(lower_half);
if ~isfinite(noise_power) || noise_power <= 0
    error('noise_floor:NoFloor', ['The noise floor came out %g, not a usable power: the ' ...
          'covariance is singular or not finite.'], noise_power);
end
end
