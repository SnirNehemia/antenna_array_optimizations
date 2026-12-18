function [extras, log_fns] = w12_extras(design, gap_factory, loading_rule)
% ══════════════════════════════════════════════════════════════════
% W12_EXTRAS
% W1 / W2 contestants as run_ofdm_closed_loop extras, fresh state per run.
% [M8-PRE]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   [extras, log_fns] = W12_EXTRAS(design, gap_factory, loading_rule)
%
%   Every contestant gets its OWN gap source from gap_factory() (same seed,
%   so the same gap samples, each consumed once). What a contestant is told
%   is configured only: L = 1 for gap MVDR, the minimum idle time, the
%   fallback's loading (the rule's L) and its contrast threshold.
%
%   Inputs:
%       design       : struct from w12_design.
%       gap_factory  : handle, gap_factory() -> a new gap_fn (simulator side).
%       loading_rule : max SINR's loading, L = eps N SNR. Units: noise floor.
%
%   Outputs:
%       extras  : struct array (name, weights_fn), in design.methods order.
%       log_fns : cell, the agnostic_beamformer decision logs ([] for max_sinr_rule).

LOADING_GAP = 1;
lambda = design.forgetting_lambda;
extras = struct('name', {}, 'weights_fn', {});
log_fns = cell(1, numel(design.methods));
for m = 1:numel(design.methods)
    name = design.methods{m};
    extras(m).name = name;
    if strcmp(name, 'max_sinr_rule')
        extras(m).weights_fn = max_sinr_buffer(loading_rule, lambda, gap_factory());
        continue
    end
    fallback = numel(name) > 3 && strcmp(name(end - 2:end), '_fb');
    mode = name;
    if fallback
        mode = name(1:end - 3);
    end
    options = struct('min_idle_samples', design.min_idle_samples, 'fallback', fallback, ...
                     'fallback_loading', loading_rule, 'fallback_contrast_db', design.contrast_db, ...
                     'f1', false, 'f2', false, 'f3', false);     % [M8-PRE fixes] off
    [extras(m).weights_fn, log_fns{m}] = agnostic_beamformer(mode, LOADING_GAP, lambda, gap_factory(), options);
end
end
