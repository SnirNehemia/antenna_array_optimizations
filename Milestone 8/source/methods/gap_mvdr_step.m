function [weights, state, info] = gap_mvdr_step(state, buffer, model, params)
% ══════════════════════════════════════════════════════════════════
% GAP_MVDR_STEP
% Gap MVDR: learn the jammer in the link's idle time, null it in the
% packet. One packet's weights.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [weights, state, info] = GAP_MVDR_STEP(state, buffer, model, params)
%
%   WHY. Max SINR has the signal in its covariance, so a calibration error
%   makes it cancel part of the signal, and the loading that stops this also
%   limits the null. A covariance with jammer and noise only, R_in, has no
%   signal to cancel: the MVDR on it runs at L_gap = 1 with the model's e_s.
%   Any half-duplex or bursty link has idle time before each packet, when the
%   wanted transmitter is off and the jammer is not.
%
%   THE BUFFER runs from the end of the previous packet to the end of this
%   one. Its HEAD is the first min_idle_samples: the link guarantees at least
%   that much idle time, so the head holds no signal. The TAIL is the rest.
%   The method is told nothing else: not the actual gap length, not where
%   the packet starts, nothing about the jammer.
%
%   1. QUIET BLOCKS. The buffer is cut into blocks (80 samples, 4 us); each
%      block's power is measured at the output of the PREVIOUS packet's gap
%      weights (once the jammer is nulled, the signal stands out). A block is
%      quiet if below the quietest block + quiet_threshold_db, and every
%      block before the last quiet one is taken as quiet too (the packet is
%      the buffer's final busy stretch, so a jammer pulse inside the gap is
%      still learned).
%   2. THE HEAD ALWAYS GOES INTO R_in (F3): it holds no signal by the link's
%      guarantee, so a pulse covering only part of the gap is learned.
%   3. SUSPICIOUS PACKET. If more than half the tail's blocks come out quiet,
%      the detector could not see the packet (say, a jammer that just
%      switched on swamps the un-nulled output): R_in learns from the head
%      only, never from that tail, so it cannot learn the signal.
%   4. R_in <- lambda R_in + (1 - lambda) (learned samples' covariance)
%      w_gap = (R_in + L_gap sigma^2 I)^-1 e_s, normalised to w' e_s = 1.
%   5. THE PER-PACKET CHECK (F1). Max SINR runs alongside on the whole
%      buffer (its own covariance, the configured loading, the same lambda),
%      giving w_ms. Both are distortionless toward e_s, so in any block of
%      the tail the ratio of output powers P(w_gap) / P(w_ms) above 1 is
%      something w_gap does not null. If the largest ratio exceeds T1, this
%      packet uses w_ms: a jammer that stays out of the idle time is not
%      in R_in, but max SINR sees it.
%   R_in and the detector always use the gap weights, whichever weights the
%   packet got.
%
%   Inputs:
%       state  : from gap_mvdr_init or the previous step.
%       buffer : (n_el x n) since the end of the previous packet; n must
%                exceed min_idle_samples by at least one block.
%       model  : struct from array_load.
%       params : as gap_mvdr_init.
%
%   Outputs:
%       weights : (n_el x 1) complex, w' e_s = 1.
%       state   : updated.
%       info    : struct with fields quiet (1 x n_blocks logical, step 1's
%                 decision), suspicious, f1_ratio_db (the largest block
%                 ratio), f1_switched, used ('gap' | 'max_sinr').

% ────────────────────────── CONSTANTS ─────────────────────────────

SUSPECT_SHARE = 0.5;     % tail blocks taken as quiet above this share = suspicious

% ────────────────────────── THE BLOCKS ────────────────────────────

B = params.block_samples;
n_el = size(buffer, 1);
n_blocks = floor(size(buffer, 2) / B);
stream = buffer(:, 1:n_blocks * B);                % whole blocks only
n_head = params.min_idle_samples / B;
if n_head >= n_blocks
    error('gap_mvdr_step:ShortBuffer', 'The buffer (%d blocks) must be longer than the head (%d blocks).', ...
          n_blocks, n_head);
end

% ── 1. quiet blocks, at the output of the previous gap weights ──
output = state.previous' * stream;
block_power = mean(reshape(abs(output) .^ 2, B, n_blocks), 1);
quiet = block_power < min(block_power) * 10 ^ (params.quiet_threshold_db / 10);
quiet(1:find(quiet, 1, 'last')) = true;
columns = reshape(repmat(quiet, B, 1), 1, []);

% ── 3. a suspicious packet learns from the head only ──
suspicious = mean(quiet(n_head + 1:end)) > SUSPECT_SHARE;
if suspicious
    columns = [true(1, n_head * B), false(1, (n_blocks - n_head) * B)];
end
% ── 2. the head always ──
columns(1:n_head * B) = true;

% ── 4. R_in and the gap weights ──
state.interference = covariance_update(state.interference, stream(:, columns), params.lambda);
e_s = state.steering;
loaded = state.interference + params.gap_loading * noise_floor(state.interference) * eye(n_el);
gap_weights = loaded \ e_s;
normalisation = e_s' * gap_weights;
if ~(abs(normalisation) > 0)
    error('gap_mvdr_step:Degenerate', 'e_s'' R_in^-1 e_s is zero: the array does not see the signal direction.');
end
gap_weights = gap_weights / conj(normalisation);

% ── 5. the per-packet check ──
[check_weights, state.check] = max_sinr_step(state.check, stream, model, ...
    struct('signal', params.signal, 'lambda', params.lambda, 'loading', params.f1_loading));
tail = stream(:, n_head * B + 1:end);
n_tail = n_blocks - n_head;
ratio_db = 10 * log10(max(block_powers(gap_weights, tail, B, n_tail) ./ ...
                          block_powers(check_weights, tail, B, n_tail)));
if ~isfinite(ratio_db)
    error('gap_mvdr_step:Check', 'The per-packet check''s ratio is not finite.');
end
switched = ratio_db > params.f1_threshold_db;
if switched
    weights = check_weights;
    used = 'max_sinr';
else
    weights = gap_weights;
    used = 'gap';
end
if ~all(isfinite(weights)) || abs(weights' * e_s - 1) > 1e-9
    error('gap_mvdr_step:Weights', 'Gap MVDR gave non-finite or unnormalised weights.');
end
state.previous = gap_weights;                      % the detector never sees the check's weights
info = struct('quiet', quiet, 'suspicious', suspicious, 'f1_ratio_db', ratio_db, ...
              'f1_switched', switched, 'used', used);
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function powers = block_powers(w, samples, B, n_blocks)
% Output power of w in each block.
powers = mean(reshape(abs(w' * samples) .^ 2, B, n_blocks), 1);
end
