function extras = preamble_extras(ofdm, forgetting_lambda)
% ══════════════════════════════════════════════════════════════════
% PREAMBLE_EXTRAS
% The pilot's contestants, as run_ofdm_closed_loop extra approaches.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          preamble-trained pilot (preamble_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   extras = PREAMBLE_EXTRAS(ofdm, forgetting_lambda)
%
%   One definition used by both shards, so the steady and onset columns are
%   the same contestants. Each call builds FRESH handles (new state): call it
%   once per run.
%
%   Contestants (plan decided 2026-12-02): 'mmse' and 'mvdr' at L = 1 and 10,
%   plus 'hybrid' at L = 10 as a diagnostic (see preamble_beamformer).
%
%   Inputs:
%       ofdm              : struct from wifi_numerology.
%       forgetting_lambda : the loop's lambda, for 'mvdr' memory.
%
%   Outputs:
%       extras : struct array with fields name, weights_fn.

SETTINGS = {'mmse', 1; 'mmse', 10; 'mvdr', 1; 'mvdr', 10; 'hybrid', 10};

extras = struct('name', {}, 'weights_fn', {});
for k = 1:size(SETTINGS, 1)
    extras(k).name = sprintf('%s_l%d', SETTINGS{k, 1}, SETTINGS{k, 2});
    extras(k).weights_fn = preamble_beamformer(ofdm, SETTINGS{k, 1}, SETTINGS{k, 2}, forgetting_lambda);
end
end
