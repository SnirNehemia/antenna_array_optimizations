function result = m8_loop(timeline, model_array, method_factory)
% ══════════════════════════════════════════════════════════════════
% M8_LOOP
% Run beamforming methods over a link_timeline: per step, each method gets
% the buffer and returns its weights. [M8-PRE W3]
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   result = M8_LOOP(timeline, model_array, method_factory)
%
%   The buffer of step k runs from the end of packet k-1 to the end of
%   packet k: [gap k, packet k]. Methods use run_ofdm_closed_loop's extra
%   signature, weights_fn(model_array, [], [], packet), and read gap k from
%   the gap_fn they were built with (the gap is handed over before the
%   call). Only samples reach a method; the timeline's masks and data stay
%   here for the scorer. No scoring and no demodulation happen here (W4).
%
%   Inputs:
%       timeline       : struct from link_timeline.
%       model_array    : the clean calibration the methods see, with .profile.
%       method_factory : handle, [extras, log_fns] = method_factory(gap_fn):
%                        a struct array (name, weights_fn), fresh state, and a
%                        cell of decision-log handles ([] where none).
%
%   Outputs:
%       result : struct with fields
%           names        : {1 x n_methods}.
%           weights      : (n_el x n_steps x n_methods) complex.
%           diagnostic   : (n_steps x n_methods x 2).
%           logs         : {1 x n_methods}, each (n_steps x 5) or [].
%           packet_mask  : (n_steps x P) logical, the jammer's gate per packet (truth).
%           gap_mask     : (n_steps x G) logical (truth).

current_gap = [];
[extras, log_fns] = method_factory(@read_gap);
n_methods = numel(extras);
n_steps = timeline.n_steps;
n_el = model_array.n_elements;
result = struct('names', {{extras.name}}, ...
                'weights', complex(nan(n_el, n_steps, n_methods)), ...
                'diagnostic', nan(n_steps, n_methods, 2), ...
                'logs', {cell(1, n_methods)}, ...
                'packet_mask', false(n_steps, timeline.packet_samples), ...
                'gap_mask', false(n_steps, timeline.gap_samples));
for k = 1:n_steps
    step = timeline.next();
    for m = 1:n_methods
        current_gap = step.gap;               % each method reads this step's gap once
        [w, diagnostic] = extras(m).weights_fn(model_array, [], [], step.packet);
        if ~all(isfinite(w))
            error('m8_loop:NonFiniteWeights', '%s gave non-finite weights at step %d.', extras(m).name, k);
        end
        result.weights(:, k, m) = w;
        result.diagnostic(k, m, :) = diagnostic;
    end
    result.packet_mask(k, :) = step.packet_mask;
    result.gap_mask(k, :) = step.gap_mask;
end
for m = 1:n_methods
    if ~isempty(log_fns{m})
        result.logs{m} = log_fns{m}();
    end
end

    function gap = read_gap()
        if isempty(current_gap) && timeline.gap_samples > 0
            error('m8_loop:GapReadTwice', 'A method read the gap twice in one step.');
        end
        gap = current_gap;
        current_gap = [];                     % [MATLAB] nested: shared with the loop above
        if timeline.gap_samples == 0
            gap = zeros(n_el, 0);
        end
    end
end
