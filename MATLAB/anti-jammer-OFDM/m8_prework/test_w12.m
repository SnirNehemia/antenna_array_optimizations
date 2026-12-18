function test_w12()
% ══════════════════════════════════════════════════════════════════
% TEST_W12
% [M8-PRE] Synthetic checks of gap_guard and the fallback to max SINR
% (agnostic_beamformer options), on the 8-element narrowband array of
% test_agnostic_beamformer (hardware 2 deg / 0.5 dB off the model).
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          Milestone 8 pre-work (m8_prework/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   T1  continuous link (no gap), SNR 20 / JNR 40: both fallback variants
%       fall back on every packet, and their weights equal max_sinr_buffer's
%       to rounding.
%   T2  gapped link, steady jammer, SNR 0 / 5 / 20 x JNR 20 / 40 (per
%       element): no fallback after packet 3.
%   T3  onset at SNR 20 / JNR 40: gap_guard marks the first jammed packet
%       suspicious and loses < 1 dB on the jammed packets; gap_edge's loss is
%       reported beside it.
%   T4  no suspicious packet (SNR 20 / JNR 20 steady): gap_guard's weights
%       equal gap_edge's on every packet.
%   T5  gap_guard without options is an error (no silent defaults).
%   Run: cd m8_prework; test_w12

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
stream = RandStream('mt19937ar', 'Seed', 20261215);
positions = (0:N_EL - 1).' * 0.5;
model_signal = exp(1i * 2 * pi * positions * sind(20));
model_jammer = exp(1i * 2 * pi * positions * sind(55));
error_vector = 10 .^ (0.5 * randn(stream, N_EL, 1) / 20) .* exp(1i * deg2rad(2 * randn(stream, N_EL, 1)));
world = struct('stream', stream, 'ofdm', ofdm, 'signal', model_signal .* error_vector, ...
               'jammer', model_jammer .* error_vector);
array = struct('element_patterns', reshape(model_signal, N_EL, 1, 1), 'theta_deg', 20, ...
               'phi_deg', 0, 'profile', struct('signal_theta_deg', 20, 'signal_phi_deg', 0));
opts = @(fb, L) struct('min_idle_samples', GAP, 'fallback', fb, 'fallback_loading', L, ...
                       'fallback_contrast_db', 3, 'f1', false, 'f2', false, 'f3', false);
failures = 0;

% ── T1: continuous link ──
L = 50;
no_gap = @() zeros(N_EL, 0);
[edge_fb, edge_log] = agnostic_beamformer('gap_edge', 1, LAMBDA, no_gap, opts(true, L));
[guard_fb, guard_log] = agnostic_beamformer('gap_guard', 1, LAMBDA, no_gap, opts(true, L));
reference = max_sinr_buffer(L, LAMBDA, no_gap);
worst = 0;
for k = 1:20
    x = make_packet(world, 100, 1e4);
    w_ref = reference(array, [], [], x);
    w1 = edge_fb(array, [], [], x);
    w2 = guard_fb(array, [], [], x);
    worst = max([worst, norm(w1 - w_ref) / norm(w_ref), norm(w2 - w_ref) / norm(w_ref)]);
end
e = edge_log();
g = guard_log();
failures = failures + report('T1 continuous link: fallback on every packet', ...
    all(e(:, 2) == 1) && all(g(:, 2) == 1), sprintf('%d / %d and %d / %d packets, contrast max %.2f dB', ...
    sum(e(:, 2)), size(e, 1), sum(g(:, 2)), size(g, 1), max([e(:, 1); g(:, 1)])));
failures = failures + report('T1 fallback weights = max_sinr_buffer', worst < 1e-12, ...
                             sprintf('max relative difference %.1e', worst));

% ── T2: gapped link, no false fallback ──
for snr_db = [0, 5, 20]
    for jnr_db = [20, 40]
        S = 10 ^ (snr_db / 10);
        J = 10 ^ (jnr_db / 10);
        gap_fn = @() make_gap(world, J, GAP);
        [fn, log_fn] = agnostic_beamformer('gap_guard', 1, LAMBDA, gap_fn, opts(true, 0.07 * N_EL * S));
        for k = 1:20
            fn(array, [], [], make_packet(world, S, J));
        end
        entries = log_fn();
        late = entries(4:end, :);
        failures = failures + report(sprintf('T2 gapped SNR %d / JNR %d: no fallback after packet 3', ...
            snr_db, jnr_db), ~any(late(:, 2)), sprintf('%d fell back, contrast min %.1f dB', ...
            sum(late(:, 2)), min(late(:, 1))));
    end
end

% ── T3: onset, the guard ──
S = 100;
J = 1e4;
jammer_on = [false(10, 1); true(20, 1)];
state = containers.Map();              % [MATLAB] a handle: the gap source sees the current step
state('on') = false;
gap_fn = @() make_gap(world, J * state('on'), GAP);
[guard, guard_log] = agnostic_beamformer('gap_guard', 1, LAMBDA, gap_fn, opts(false, 1));
edge = agnostic_beamformer('gap_edge', 1, LAMBDA, gap_fn, opts(false, 1));
loss = zeros(numel(jammer_on), 2);
for k = 1:numel(jammer_on)
    state('on') = jammer_on(k);
    on_now = jammer_on(k);
    x = make_packet(world, S, J * on_now);
    w_guard = guard(array, [], [], x);
    w_edge = edge(array, [], [], x);
    loss(k, :) = [sinr_loss(world, w_guard, S, J * on_now), sinr_loss(world, w_edge, S, J * on_now)];
end
entries = guard_log();
first_on = find(jammer_on, 1);
failures = failures + report('T3 onset: gap_guard marks the first jammed packet suspicious', ...
    entries(first_on, 3) == 1, sprintf('tail share silent %.2f', entries(first_on, 5)));
failures = failures + report('T3 onset: gap_guard < 1 dB over the jammed packets', ...
    mean(loss(jammer_on, 1)) < 1, sprintf('gap_guard %.2f dB, gap_edge %.2f dB (mean)', ...
    mean(loss(jammer_on, 1)), mean(loss(jammer_on, 2))));

% ── T4: equal to gap_edge when nothing is suspicious ──
gap_fn = @() make_gap(world, 100, GAP);
[guard, guard_log] = agnostic_beamformer('gap_guard', 1, LAMBDA, gap_fn, opts(false, 1));
edge = agnostic_beamformer('gap_edge', 1, LAMBDA, gap_fn, opts(false, 1));
worst = 0;
for k = 1:20
    x = make_packet(world, 100, 100);
    saved = world.stream.State;
    w_guard = guard(array, [], [], x);
    world.stream.State = saved;                      % the same gap for both
    w_edge = edge(array, [], [], x);
    worst = max(worst, norm(w_guard - w_edge) / norm(w_edge));
end
entries = guard_log();
failures = failures + report('T4 no suspicious packet: gap_guard = gap_edge', ...
    worst == 0 && ~any(entries(:, 3)), sprintf('max relative difference %.1e, %d suspicious', ...
    worst, sum(entries(:, 3))));

% ── T5: no silent defaults ──
try
    agnostic_beamformer('gap_guard', 1, LAMBDA, no_gap);
    ok = false;
catch err
    ok = strcmp(err.identifier, 'agnostic_beamformer:NoOptions');
end
failures = failures + report('T5 gap_guard without options is an error', ok, '');

if failures > 0
    error('test_w12:Failed', '%d check(s) failed.', failures);
end
fprintf('test_w12: all checks PASS\n');
end

% ────────────────────────── HELPERS ───────────────────────────────

function loss_db = sinr_loss(world, w, S, J)
% SINR loss of w to the oracle, on the TRUE vectors.
n_el = numel(world.signal);
interference = J * (world.jammer * world.jammer') + eye(n_el);
sinr = S * abs(w' * world.signal) ^ 2 / real(w' * interference * w);
oracle = S * real(world.signal' * (interference \ world.signal));
loss_db = 10 * log10(oracle / sinr);
end

function samples = make_packet(world, signal_power, jammer_power)
% One narrowband packet: LTF + data, a CW tone, unit noise (test_agnostic_beamformer).
ofdm = world.ofdm;
n_used = numel(ofdm.used_bins);
data = sqrt(0.5) * complex(randn(world.stream, n_used, ofdm.n_data_symbols), ...
                           randn(world.stream, n_used, ofdm.n_data_symbols));
signal = sqrt(signal_power) * ofdm_modulate([repmat(ofdm.ltf_values, 1, ofdm.n_ltf_symbols), data], ofdm);
samples = world.signal * signal + make_gap(world, jammer_power, numel(signal));
end

function samples = make_gap(world, jammer_power, n)
% Jammer + noise only.
tone = sqrt(jammer_power) * exp(1i * (2 * pi * 0.164 * (0:n - 1) + 2 * pi * rand(world.stream)));
noise = sqrt(0.5) * complex(randn(world.stream, numel(world.jammer), n), randn(world.stream, numel(world.jammer), n));
samples = world.jammer * tone + noise;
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
