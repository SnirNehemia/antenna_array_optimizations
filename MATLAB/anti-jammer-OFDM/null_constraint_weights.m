function [weights, is_constrained] = null_constraint_weights(signal_steering, jammer_columns)
% ══════════════════════════════════════════════════════════════════
% NULL_CONSTRAINT_WEIGHTS
% detect_and_null's solve, for any number of null columns.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   [weights, is_constrained] = NULL_CONSTRAINT_WEIGHTS(signal_steering, jammer_columns)
%
%   The same minimum-norm solve as antijam_clear/detect_and_null, with the
%   single jammer column replaced by a matrix of them:
%
%       C = [e_s , J]            J = (n_el x m) directions to zero
%       g = [1 ; zeros(m,1)]
%       w = C * inv(C' * C) * g
%
%   and the same refusal: if the signal lies (almost) inside the span of the
%   null columns, the solve would cancel it, so the quiescent beam is returned.
%   With one column the coherence test is exactly detect_and_null's.
%
%   Inputs:
%       signal_steering : (n_el x 1) complex, e_s at the carrier.
%       jammer_columns  : (n_el x m) complex, m >= 1, m <= n_el - 1.
%
%   Outputs:
%       weights        : (n_el x 1) complex, unit gain on the signal.
%       is_constrained : false when the solve was refused (quiescent beam).

% ────────────────────────── CONSTANTS ─────────────────────────────

% detect_and_null's CONSTRAINT_COHERENCE_LIMIT, applied to the fraction of the
% signal vector that lies inside the null span: sqrt of that energy fraction.
CONSTRAINT_COHERENCE_LIMIT = 0.99;

n_elements = numel(signal_steering);
if size(jammer_columns, 2) > n_elements - 1
    error('null_constraint_weights:TooManyConstraints', ...
        '%d null columns on a %d-element array leave no freedom for the signal.', ...
        size(jammer_columns, 2), n_elements);
end

quiescent = signal_steering / (signal_steering' * signal_steering);

% How much of the signal vector the nulls would take with them.
[basis, ~] = qr(jammer_columns, 0);                         % [MATLAB] economy QR
inside = norm(basis' * signal_steering) / norm(signal_steering);
if ~isfinite(inside) || inside > CONSTRAINT_COHERENCE_LIMIT
    weights = quiescent;
    is_constrained = false;
    return
end

constraint_matrix   = [signal_steering, jammer_columns];
constraint_response = [1; zeros(size(jammer_columns, 2), 1)];
gram_matrix = constraint_matrix' * constraint_matrix;
weights     = constraint_matrix * (gram_matrix \ constraint_response);
is_constrained = true;

if ~all(isfinite(weights))
    error('null_constraint_weights:NonFiniteWeights', ...
        'The constraint solve produced non-finite weights (signal inside fraction %.6f).', inside);
end
end
