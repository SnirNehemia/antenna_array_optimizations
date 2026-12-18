function [extras, fix_logs] = fx_extras(design, gap_factory, loading_rule, methods)
% ══════════════════════════════════════════════════════════════════
% FX_EXTRAS
% [M8-PRE fixes] The F1-F3 contestants as run_ofdm_closed_loop extras,
% fresh state per run.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md, section "F1-F3")
% ══════════════════════════════════════════════════════════════════
%
%   [extras, fix_logs] = FX_EXTRAS(design, gap_factory, loading_rule, methods)
%
%   Every contestant gets its OWN gap source from gap_factory() (same seed,
%   so the same gap samples). What a contestant is told is configured only:
%   L = 1 for gap MVDR, the minimum idle time, the rule's L for F1's max
%   SINR, and the thresholds.
%
%     gap_guard        no fix (the pairing column)
%     guard_f3m        F3; F1 and F2 measuring only (T1 = T2 = Inf)
%     guard_f3         F3
%     guard_f3_f1      F3 + F1 at design.t1_db, design.f1_statistic
%     guard_f3_f1_f2   F3 + F1 + F2 at design.t2_db
%     max_sinr_rule    max_sinr_buffer at the rule's L (what F1 switches to)
%
%   Inputs:
%       design       : struct from fx_design.
%       gap_factory  : handle, gap_factory() -> a new gap_fn (simulator side).
%       loading_rule : max SINR's loading, L = eps N SNR. Units: noise floor.
%       methods      : cell of names from the list above.
%
%   Outputs:
%       extras   : struct array (name, weights_fn), in methods order.
%       fix_logs : cell, agnostic_beamformer's fix_log_fn per contestant
%                  ([] for max_sinr_rule).

LOADING_GAP = 1;
lambda = design.forgetting_lambda;
extras = struct('name', {}, 'weights_fn', {});
fix_logs = cell(1, numel(methods));
for m = 1:numel(methods)
    name = methods{m};
    extras(m).name = name;
    if strcmp(name, 'max_sinr_rule')
        extras(m).weights_fn = max_sinr_buffer(loading_rule, lambda, gap_factory());
        continue
    end
    options = struct('min_idle_samples', design.min_idle_samples, 'fallback', false, ...
                     'f1', false, 'f2', false, 'f3', false);
    switch name
        case 'gap_guard'
        case 'guard_f3m'
            options.f3 = true;
            options = with_f1(options, loading_rule, Inf, 'tail_mean');
            options = with_f2(options, Inf);
        case 'guard_f3'
            options.f3 = true;
        case 'guard_f3_f1'
            options.f3 = true;
            options = with_f1(options, loading_rule, live_threshold(design.t1_db, 't1_db'), ...
                              live_statistic(design.f1_statistic));
        case 'guard_f3_f1_f2'
            options.f3 = true;
            options = with_f1(options, loading_rule, live_threshold(design.t1_db, 't1_db'), ...
                              live_statistic(design.f1_statistic));
            options = with_f2(options, live_threshold(design.t2_db, 't2_db'));
        otherwise
            error('fx_extras:Method', 'Unknown contestant ''%s''.', name);
    end
    [extras(m).weights_fn, ~, fix_logs{m}] = agnostic_beamformer('gap_guard', LOADING_GAP, lambda, ...
                                                                 gap_factory(), options);
end
end

% ────────────────────────── HELPERS ───────────────────────────────

function options = with_f1(options, loading_rule, threshold_db, statistic)
options.f1 = true;
options.f1_loading = loading_rule;
options.f1_threshold_db = threshold_db;
options.f1_statistic = statistic;
end

function options = with_f2(options, threshold_db)
options.f2 = true;
options.f2_threshold_db = threshold_db;
end

function value = live_threshold(value, name)
if ~(isscalar(value) && isreal(value) && ~isnan(value))
    error('fx_extras:NoThreshold', 'fx_design.%s is not set yet: run the measuring pass first.', name);
end
end

function value = live_statistic(value)
if ~ismember(value, {'tail_mean', 'block_max'})
    error('fx_extras:NoThreshold', 'fx_design.f1_statistic is not set yet: run the measuring pass first.');
end
end
