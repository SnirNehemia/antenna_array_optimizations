function test_fx()
% ══════════════════════════════════════════════════════════════════
% TEST_FX
% [M8-PRE fixes] Synthetic checks of F1-F3, the gap_guard options of
% agnostic_beamformer, on test_w12's 8-element narrowband array (hardware
% 2 deg / 0.5 dB off the model).
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md, section "F1-F3")
% ══════════════════════════════════════════════════════════════════
%
%   T1  F3, steady jammer: guard+F3 = gap_guard on every packet (the edge
%       rule already takes the head), and measuring F1 / F2 (T = Inf) does
%       not change the weights.
%   T2  F3, a pulse covering only the gap's last two blocks and the start
%       of the packet: gap_guard never learns it; guard+F3 nulls it.
%   T3  F1, a jammer in the packets only (never in a gap): guard+F3 cannot
%       see it; +F1 switches to max SINR and recovers.
%   T4  F1 never touches R_in: with T1 = -Inf (switch on every packet) the
%       logged gap-weight ratios equal the measuring run's, and the weights
%       equal max_sinr_buffer's.
%   T5  F2, held null: after the jammer stops, F2 drops the null on every
%       packet and loses less than guard+F3; while it is on, F2 never drops.
%   T6  F2 then F1: the jammer leaves the gaps but stays in the packets. F2
%       drops the null (the head is clean) and F1 catches it.
%   T7  No silent defaults: missing switches, a fix on another mode, a fix
%       with the fallback, a threshold of NaN are errors.
%   Run: cd m8_prework; test_fx

this_folder = fileparts(mfilename('fullpath'));
ofdm_folder = fileparts(this_folder);
addpath(this_folder);
addpath(fullfile(ofdm_folder, 'agnostic_pilot'));
addpath(ofdm_folder);
addpath(fullfile(ofdm_folder, '..', 'antijam_clear'));
addpath(fullfile(ofdm_folder, '..', 'matlab_utils'));

N_EL   = 8;
LAMBDA = 0.90;
GAP    = 320;
ofdm = wifi_numerology(64, 20);
P = ofdm.packet_length;
stream = RandStream('mt19937ar', 'Seed', 20261216);
positions = (0:N_EL - 1).' * 0.5;
model_signal = exp(1i * 2 * pi * positions * sind(20));
model_jammer = exp(1i * 2 * pi * positions * sind(55));
error_vector = 10 .^ (0.5 * randn(stream, N_EL, 1) / 20) .* exp(1i * deg2rad(2 * randn(stream, N_EL, 1)));
world = struct('stream', stream, 'ofdm', ofdm, 'signal', model_signal .* error_vector, ...
               'jammer', model_jammer .* error_vector);
array = struct('element_patterns', reshape(model_signal, N_EL, 1, 1), 'theta_deg', 20, ...
               'phi_deg', 0, 'profile', struct('signal_theta_deg', 20, 'signal_phi_deg', 0));
state = containers.Map();              % [MATLAB] a handle: every contestant reads this step's gap
gap_fn = @() state('gap');
failures = 0;

% ── T1: F3 on a steady jammer ──
S = 100; J = 1e4; L = 0.07 * N_EL * S;
fns = build({'gap_guard', 'guard_f3', 'guard_f3m'}, gap_fn, L, NaN, NaN, '');
worst = 0;
for k = 1:20
    state('gap') = jam(world, J, GAP, 1:GAP);
    x = signal_packet(world, S) + jam(world, J, P, 1:P);
    w = step_all(fns, array, x);
    worst = max([worst, norm(w(:, 2) - w(:, 1)), norm(w(:, 3) - w(:, 2))]);
end
log3 = fns(2).fix_log();
failures = failures + report('T1 F3 steady: guard+F3 = gap_guard, measuring changes nothing', ...
    worst == 0 && ~any(log3(2:end, 1)), sprintf('max difference %.1e, F3 added on %d packets', ...
    worst, sum(log3(2:end, 1))));

% ── T2: F3, a pulse in the gap's last blocks ──
S = 100; J = 1e3;
fns = build({'gap_guard', 'guard_f3'}, gap_fn, L, NaN, NaN, '');
loss = zeros(20, 2);
for k = 1:20
    state('gap') = jam(world, J, GAP, 161:GAP);                  % gap samples 161-320
    x = signal_packet(world, S) + jam(world, J, P, 1:880);       % and the packet's first 880
    w = step_all(fns, array, x);
    loss(k, :) = [sinr_loss(world, w(:, 1), S, J), sinr_loss(world, w(:, 2), S, J)];
end
failures = failures + report('T2 F3 tail pulse: gap_guard misses, guard+F3 nulls', ...
    mean(loss(11:end, 1)) > 10 && mean(loss(11:end, 2)) < 1, ...
    sprintf('packets 11-20: gap_guard %.1f dB, guard+F3 %.2f dB', mean(loss(11:end, 1)), mean(loss(11:end, 2))));

% ── T3: F1, a jammer in the packets only ──
S = 10 ^ 0.5; J = 1e4; L = 0.07 * N_EL * S;
fns = build({'guard_f3', 'guard_f3_f1'}, gap_fn, L, 3, NaN, 'tail_mean');
loss = zeros(20, 2);
for k = 1:20
    state('gap') = jam(world, 0, GAP, []);
    x = signal_packet(world, S) + jam(world, J, P, 1:P);
    w = step_all(fns, array, x);
    loss(k, :) = [sinr_loss(world, w(:, 1), S, J), sinr_loss(world, w(:, 2), S, J)];
end
log1 = fns(2).fix_log();
failures = failures + report('T3 F1 reactive jammer: switches and recovers', ...
    all(log1(2:end, 9) == 1) && mean(loss(2:end, 1)) > 10 && mean(loss(2:end, 2)) < 3, ...
    sprintf('switched %d / 19, gap ratio min %.1f dB; loss guard+F3 %.1f dB, +F1 %.2f dB', ...
    sum(log1(2:end, 9)), min(log1(2:end, 5)), mean(loss(2:end, 1)), mean(loss(2:end, 2))));

% ── T4: F1 never touches R_in ──
S = 100; J = 1e4; L = 0.07 * N_EL * S;
fns = build({'guard_f3m', 'guard_f3_f1', 'max_sinr_rule'}, gap_fn, L, -Inf, NaN, 'block_max');   % fix_logs{3} = []
worst_ratio = 0;
worst_weights = 0;
for k = 1:20
    on = k > 5 && mod(k, 3) ~= 0;                                % a jammer that comes and goes
    state('gap') = jam(world, J * on, GAP, 1:GAP);
    x = signal_packet(world, S) + jam(world, J * on, P, 1:P);
    w = step_all(fns, array, x);
    worst_weights = max(worst_weights, norm(w(:, 2) - w(:, 3)) / norm(w(:, 3)));
end
measured = fns(1).fix_log();
switching = fns(2).fix_log();
worst_ratio = max(worst_ratio, max(max(abs(measured(:, [5, 6]) - switching(:, [5, 6])))));
failures = failures + report('T4 F1 on every packet: R_in as without F1, weights = max_sinr_buffer', ...
    worst_ratio == 0 && worst_weights < 1e-12 && all(switching(:, 9) == 1), ...
    sprintf('gap-ratio difference %.1e dB, weight difference %.1e', worst_ratio, worst_weights));

% ── T5: F2, the held null ──
S = 10 ^ 0.5; J = 1e4; L = 0.07 * N_EL * S;
fns = build({'guard_f3', 'guard_f3_f1_f2'}, gap_fn, L, 3, 3, 'tail_mean');
loss = zeros(30, 2);
for k = 1:30
    on = k <= 15;
    state('gap') = jam(world, J * on, GAP, 1:GAP);
    x = signal_packet(world, S) + jam(world, J * on, P, 1:P);
    w = step_all(fns, array, x);
    loss(k, :) = [sinr_loss(world, w(:, 1), S, J * on), sinr_loss(world, w(:, 2), S, J * on)];
end
log2 = fns(2).fix_log();
failures = failures + report('T5 F2 held null: drops after, never during', ...
    all(log2(17:30, 4) == 1) && ~any(log2(2:15, 4)) && mean(loss(17:30, 2)) < mean(loss(17:30, 1)), ...
    sprintf('dropped %d / 14 after, %d / 14 during; loss after: guard+F3 %.2f dB, +F2 %.2f dB', ...
    sum(log2(17:30, 4)), sum(log2(2:15, 4)), mean(loss(17:30, 1)), mean(loss(17:30, 2))));

% ── T6: F2 drops, F1 catches ──
fns = build({'guard_f3', 'guard_f3_f1_f2'}, gap_fn, L, 3, 3, 'tail_mean');
loss = zeros(30, 2);
for k = 1:30
    in_gap = k <= 15;
    state('gap') = jam(world, J * in_gap, GAP, 1:GAP);
    x = signal_packet(world, S) + jam(world, J, P, 1:P);
    w = step_all(fns, array, x);
    loss(k, :) = [sinr_loss(world, w(:, 1), S, J), sinr_loss(world, w(:, 2), S, J)];
end
log2 = fns(2).fix_log();
dropped = log2(17:30, 4) == 1;
failures = failures + report('T6 F2 then F1: every dropped packet switched to max SINR', ...
    any(dropped) && all(log2([false(16, 1); dropped], 10) == 3) && max(loss([false(16, 1); dropped], 2)) < 3, ...
    sprintf('%d / 14 dropped, all to max SINR; loss there %.2f dB (guard+F3 %.2f dB)', ...
    sum(dropped), mean(loss([false(16, 1); dropped], 2)), mean(loss([false(16, 1); dropped], 1))));

% ── T7: no silent defaults ──
base = struct('min_idle_samples', GAP, 'fallback', false, 'f1', false, 'f2', false, 'f3', false);
cases = {
    'gap_guard', rmfield(base, 'f2'), 'agnostic_beamformer:MissingOption';
    'gap_edge',  setfield(base, 'f3', true), 'agnostic_beamformer:FixMode'; %#ok<SFLD>
    'gap_guard', setfield(setfield(setfield(base, 'fallback', true), 'fallback_loading', 1), ...
                          'fallback_contrast_db', 3), ''; %#ok<SFLD>
    'gap_guard', setfield(setfield(setfield(setfield(base, 'fallback', true), 'fallback_loading', 1), ...
                          'fallback_contrast_db', 3), 'f3', true), 'agnostic_beamformer:FixFallback'; %#ok<SFLD>
    'gap_guard', setfield(base, 'f1', true), 'agnostic_beamformer:MissingOption'; %#ok<SFLD>
    'gap_guard', f2_nan(base), 'agnostic_beamformer:BadF2'};
ok = true;
for c = 1:size(cases, 1)
    got = '';
    try
        agnostic_beamformer(cases{c, 1}, 1, LAMBDA, gap_fn, cases{c, 2});
    catch err
        got = err.identifier;
    end
    ok = ok && strcmp(got, cases{c, 3});
end
failures = failures + report('T7 no silent defaults', ok, sprintf('%d cases', size(cases, 1)));

if failures > 0
    error('test_fx:Failed', '%d check(s) failed.', failures);
end
fprintf('test_fx: all checks PASS\n');
end

% ────────────────────────── HELPERS ───────────────────────────────

function fns = build(names, gap_fn, loading_rule, t1, t2, statistic)
% The contestants through fx_extras, each with its fix log.
design = fx_design();
design.t1_db = t1;
design.t2_db = t2;
design.f1_statistic = statistic;
[extras, logs] = fx_extras(design, @() gap_fn, loading_rule, names);
fns = struct('weights_fn', {extras.weights_fn}, 'fix_log', logs);
end

function w = step_all(fns, array, x)
w = zeros(size(x, 1), numel(fns));
for m = 1:numel(fns)
    w(:, m) = fns(m).weights_fn(array, [], [], x);
end
end

function options = f2_nan(base)
options = base;
options.f2 = true;
options.f2_threshold_db = NaN;
end

function loss_db = sinr_loss(world, w, S, J)
% SINR loss of w to the oracle, on the TRUE vectors.
n_el = numel(world.signal);
interference = J * (world.jammer * world.jammer') + eye(n_el);
sinr = S * abs(w' * world.signal) ^ 2 / real(w' * interference * w);
oracle = S * real(world.signal' * (interference \ world.signal));
loss_db = 10 * log10(oracle / sinr);
end

function samples = signal_packet(world, signal_power)
% One narrowband packet: LTF + data, unit noise (as test_w12), no jammer.
ofdm = world.ofdm;
n_used = numel(ofdm.used_bins);
data = sqrt(0.5) * complex(randn(world.stream, n_used, ofdm.n_data_symbols), ...
                           randn(world.stream, n_used, ofdm.n_data_symbols));
signal = sqrt(signal_power) * ofdm_modulate([repmat(ofdm.ltf_values, 1, ofdm.n_ltf_symbols), data], ofdm);
samples = world.signal * signal + noise(world, numel(signal));
end

function samples = jam(world, jammer_power, n, on)
% n samples: a CW jammer on the samples `on` (none if empty), plus unit noise
% for a gap (the packet's noise comes with signal_packet, so a packet adds
% only the jammer: see the callers).
tone = zeros(1, n);
tone(on) = sqrt(jammer_power) * exp(1i * (2 * pi * 0.164 * (on - 1) + 2 * pi * rand(world.stream)));
samples = world.jammer * tone;
if n == 320
    samples = samples + noise(world, n);
end
end

function samples = noise(world, n)
samples = sqrt(0.5) * complex(randn(world.stream, numel(world.jammer), n), randn(world.stream, numel(world.jammer), n));
end

function failed = report(name, ok, detail)
if ok
    fprintf('  PASS  %s  %s\n', name, detail);
    failed = 0;
else
    fprintf('  FAIL  %s  %s\n', name, detail);
    failed = 1;
end
end
