function checks = test_synthetic()
% ══════════════════════════════════════════════════════════════════
% TEST_SYNTHETIC
% Gap MVDR's head rule and per-packet check on a small synthetic array,
% where the right answer is known.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (tests)
% ══════════════════════════════════════════════════════════════════
%
%   checks = TEST_SYNTHETIC()
%
%   An 8-element half-wavelength line, narrowband, the hardware 2 deg /
%   0.5 dB off the model; signal at 20 deg, a CW jammer at 55 deg:
%
%   S1  Steady jammer: the per-packet check never switches, and its weights
%       are those of a check that can never switch (T1 = Inf).
%   S2  A pulse covering only the gap's last half and the packet's start:
%       the head rule learns it; gap MVDR nulls it (loss < 1 dB).
%   S3  A jammer in the packets only, never in a gap: without the check
%       (T1 = Inf) gap MVDR cannot see it (loss > 10 dB); with it the
%       packets switch to max SINR and recover (loss < 3 dB).
%   S4  The check never touches R_in: with T1 = -Inf (switch on every
%       packet) R_in is that of T1 = Inf exactly, and the weights are
%       max SINR's.
%   S5  No silent defaults: every missing param, a continuous link
%       (min_idle 0), a NaN threshold are named errors.
%
%   Outputs:
%       checks : struct array (name, ok, detail).

N_EL = 8;
LAMBDA = 0.90;
GAP = 320;
ofdm = wifi_numerology(64, 20);
P = ofdm.packet_length;
stream = RandStream('mt19937ar', 'Seed', 20261216);
positions = (0:N_EL - 1).' * 0.5;
model_signal = exp(1i * 2 * pi * positions * sind(20));
model_jammer = exp(1i * 2 * pi * positions * sind(55));
error_vector = 10 .^ (0.5 * randn(stream, N_EL, 1) / 20) .* exp(1i * deg2rad(2 * randn(stream, N_EL, 1)));
world = struct('stream', stream, 'ofdm', ofdm, 'signal', model_signal .* error_vector, ...
               'jammer', model_jammer .* error_vector);
model = struct('element_patterns', reshape(model_signal, N_EL, 1, 1), 'theta_deg', 20, 'phi_deg', 0, ...
               'n_elements', N_EL);
checks = struct('name', {}, 'ok', {}, 'detail', {});

% ── S1: steady jammer ──
S = 100; J = 1e4; L = 0.07 * N_EL * S;
states = {gap_mvdr_init(model, params(L, 2)), gap_mvdr_init(model, params(L, Inf))};
worst = 0;
switched = 0;
for k = 1:20
    buffer = [jam(world, J, GAP, 1:GAP), signal_packet(world, S) + jam(world, J, P, 1:P)];
    [w1, states{1}, info] = gap_mvdr_step(states{1}, buffer, model, params(L, 2));
    [w2, states{2}] = gap_mvdr_step(states{2}, buffer, model, params(L, Inf));
    worst = max(worst, norm(w1 - w2));
    switched = switched + info.f1_switched;
end
checks(end + 1) = check('S1 steady jammer: the check never switches', switched == 0 && worst == 0, ...
    sprintf('%d switches, weight difference to T1 = Inf %.1e', switched, worst));

% ── S2: a pulse in the gap's last half ──
S = 100; J = 1e3;
state = gap_mvdr_init(model, params(L, 2));
loss = zeros(20, 1);
for k = 1:20
    buffer = [jam(world, J, GAP, 161:GAP), signal_packet(world, S) + jam(world, J, P, 1:880)];
    [w, state] = gap_mvdr_step(state, buffer, model, params(L, 2));
    loss(k) = sinr_loss(world, w, S, J);
end
checks(end + 1) = check('S2 pulse in the gap''s last half: the head rule learns it', mean(loss(11:end)) < 1, ...
    sprintf('packets 11-20: loss %.2f dB', mean(loss(11:end))));

% ── S3: a jammer in the packets only ──
S = 10 ^ 0.5; J = 1e4; L = 0.07 * N_EL * S;
states = {gap_mvdr_init(model, params(L, Inf)), gap_mvdr_init(model, params(L, 2))};
loss = zeros(20, 2);
switched = false(20, 1);
for k = 1:20
    buffer = [jam(world, 0, GAP, []), signal_packet(world, S) + jam(world, J, P, 1:P)];
    [w1, states{1}] = gap_mvdr_step(states{1}, buffer, model, params(L, Inf));
    [w2, states{2}, info] = gap_mvdr_step(states{2}, buffer, model, params(L, 2));
    loss(k, :) = [sinr_loss(world, w1, S, J), sinr_loss(world, w2, S, J)];
    switched(k) = info.f1_switched;
end
checks(end + 1) = check('S3 jammer in the packets only: the check switches and recovers', ...
    all(switched(2:end)) && mean(loss(2:end, 1)) > 10 && mean(loss(2:end, 2)) < 3, ...
    sprintf('switched %d / 19; loss without the check %.1f dB, with it %.2f dB', sum(switched(2:end)), ...
    mean(loss(2:end, 1)), mean(loss(2:end, 2))));

% ── S4: the check never touches R_in ──
S = 100; J = 1e4; L = 0.07 * N_EL * S;
always = gap_mvdr_init(model, params(L, -Inf));
never = gap_mvdr_init(model, params(L, Inf));
sinr_state = max_sinr_init(model, struct('signal', [20, 0], 'lambda', LAMBDA, 'loading', L));
worst_r = 0;
worst_w = 0;
all_switched = true;
for k = 1:20
    on = k > 5 && mod(k, 3) ~= 0;                       % a jammer that comes and goes
    buffer = [jam(world, J * on, GAP, 1:GAP), signal_packet(world, S) + jam(world, J * on, P, 1:P)];
    [w1, always, info] = gap_mvdr_step(always, buffer, model, params(L, -Inf));
    [~, never] = gap_mvdr_step(never, buffer, model, params(L, Inf));
    [w3, sinr_state] = max_sinr_step(sinr_state, buffer, model, struct('signal', [20, 0], 'lambda', LAMBDA, ...
                                                                       'loading', L));
    worst_r = max(worst_r, norm(always.interference - never.interference));
    worst_w = max(worst_w, norm(w1 - w3) / norm(w3));
    all_switched = all_switched && info.f1_switched;
end
checks(end + 1) = check('S4 the check never touches R_in; switching gives max SINR''s weights', ...
    worst_r == 0 && worst_w < 1e-12 && all_switched, ...
    sprintf('R_in difference %.1e, weight difference %.1e', worst_r, worst_w));

% ── S5: no silent defaults ──
good = params(1, 2);
fields = fieldnames(good);
ok = true;
for f = 1:numel(fields)
    ok = ok && strcmp(identifier(@() gap_mvdr_init(model, rmfield(good, fields{f}))), 'gap_mvdr_init:Params');
end
bad = good; bad.min_idle_samples = 0;
ok = ok && strcmp(identifier(@() gap_mvdr_init(model, bad)), 'gap_mvdr_init:MinIdle');
bad = good; bad.f1_threshold_db = NaN;
ok = ok && strcmp(identifier(@() gap_mvdr_init(model, bad)), 'gap_mvdr_init:F1');
bad = struct('signal', [20, 0], 'lambda', LAMBDA, 'loading', 0);
ok = ok && strcmp(identifier(@() max_sinr_init(model, bad)), 'max_sinr_init:Loading');
checks(end + 1) = check('S5 no silent defaults', ok, sprintf('%d cases', numel(fields) + 3));

    function p = params(loading, t1_db)
        p = struct('signal', [20, 0], 'lambda', LAMBDA, 'min_idle_samples', GAP, 'block_samples', 80, ...
                   'quiet_threshold_db', 3, 'gap_loading', 1, 'f1_threshold_db', t1_db, 'f1_loading', loading);
    end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function loss_db = sinr_loss(world, w, S, J)
% SINR loss of w to the oracle, on the TRUE vectors.
n_el = numel(world.signal);
interference = J * (world.jammer * world.jammer') + eye(n_el);
sinr = S * abs(w' * world.signal) ^ 2 / real(w' * interference * w);
oracle = S * real(world.signal' * (interference \ world.signal));
loss_db = 10 * log10(oracle / sinr);
end

function samples = signal_packet(world, signal_power)
% One narrowband packet: L-LTF + data, unit noise, no jammer.
ofdm = world.ofdm;
n_used = numel(ofdm.used_bins);
data = sqrt(0.5) * complex(randn(world.stream, n_used, ofdm.n_data_symbols), ...
                           randn(world.stream, n_used, ofdm.n_data_symbols));
signal = sqrt(signal_power) * ofdm_modulate([repmat(ofdm.ltf_values, 1, ofdm.n_ltf_symbols), data], ofdm);
samples = world.signal * signal + noise(world, numel(signal));
end

function samples = jam(world, jammer_power, n, on)
% n samples of a CW jammer on the samples `on` (none if empty); a gap (320
% samples) carries its own noise, a packet's comes with signal_packet.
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

function id = identifier(f)
id = '';
try
    f();
catch err
    id = err.identifier;
end
end

function c = check(name, ok, detail)
c = struct('name', name, 'ok', logical(ok), 'detail', detail);
end
