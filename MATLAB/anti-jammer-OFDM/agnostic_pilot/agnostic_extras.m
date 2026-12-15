function extras = agnostic_extras(forgetting_lambda, scenario, truth_array, ofdm, gap_seed)
% ══════════════════════════════════════════════════════════════════
% AGNOSTIC_EXTRAS
% The protocol-agnostic pilot's contestants, as run_ofdm_closed_loop extras.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   names  = AGNOSTIC_EXTRAS()                    % the contestant names only
%   extras = AGNOSTIC_EXTRAS(forgetting_lambda, scenario, truth_array, ofdm, gap_seed)
%
%   Fresh handles (new state, new gap stream) per call: call it once per run.
%   Contestants (plan agreed 2026-12-09): 'gap_l1' (power detector on the
%   previous weights' output), 'gap_ideal_l1' (diagnostic: perfect gap timing),
%   'spectral_l1'. The gap is GAP_SAMPLES = 320 (16 us, Wi-Fi's SIFS) long.
%   The two gap modes get separate gap sources with the same seed: the same gap
%   samples, each consumed once.
%
%   Inputs:
%       forgetting_lambda : the loop's lambda.
%       scenario, truth_array, ofdm : as passed to run_ofdm_closed_loop (TRUTH;
%                           used only by gap_source, the simulator side).
%       gap_seed          : seed of the gap samples.
%
%   Outputs:
%       extras : struct array with fields name, weights_fn (or, with no
%                inputs, a cell array of the names).

SETTINGS    = {'gap', 1; 'gap_ideal', 1; 'spectral', 1};
GAP_SAMPLES = 320;

names = cellfun(@(m, l) sprintf('%s_l%d', m, l), SETTINGS(:, 1), SETTINGS(:, 2), 'UniformOutput', false).';
if nargin == 0
    extras = names;
    return
end
extras = struct('name', {}, 'weights_fn', {});
for k = 1:size(SETTINGS, 1)
    extras(k).name = names{k};
    if strcmp(SETTINGS{k, 1}, 'spectral')
        extras(k).weights_fn = agnostic_beamformer(SETTINGS{k, 1}, SETTINGS{k, 2}, forgetting_lambda);
    else
        gaps = gap_source(scenario, truth_array, ofdm, GAP_SAMPLES, gap_seed);
        extras(k).weights_fn = agnostic_beamformer(SETTINGS{k, 1}, SETTINGS{k, 2}, forgetting_lambda, gaps);
    end
end
end
