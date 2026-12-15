% ══════════════════════════════════════════════════════════════════
% TEST_AGNOSTIC_BEAMFORMER
% Synthetic checks of agnostic_beamformer on an 8-element narrowband array
% (the same set-up as test_preamble_beamformer).
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          protocol-agnostic pilot (agnostic_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   T1  spectral finds a JNR 40 tone (jammer bins > 0, power within 3 dB) and
%       finds nothing without a jammer.
%   T2  the mechanism: hardware 2 deg / 0.5 dB off the model, SNR 20 / JNR 40
%       per element. Max SINR with the model's e_s at L = 1 cancels the signal
%       (> 10 dB); gap_ideal, gap and spectral at L = 1 stay within 1 dB of the
%       oracle.
%   T3  the detector at SNR 20 / JNR 20 after the null has formed: >= 90 % of
%       the gap's blocks taken as silent, <= 5 % of the packet's.
%   T4  no jammer, SNR 30, L = 1: gap and spectral lose under 0.5 dB.
%
%   Run: cd agnostic_pilot; test_agnostic_beamformer

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..'));
addpath(fullfile(this_folder, '..', '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', '..', 'matlab_utils'));

N_EL      = 8;
LAMBDA    = 0.90;
N_PACKETS = 20;
GAP       = 320;
ofdm = wifi_numerology(64, 20);
stream = RandStream('mt19937ar', 'Seed', 20261209);

positions = (0:N_EL - 1).' * 0.5;
model_signal = exp(1i * 2 * pi * positions * sind(20));
model_jammer = exp(1i * 2 * pi * positions * sind(55));
error_vector = 10 .^ (0.5 * randn(stream, N_EL, 1) / 20) .* exp(1i * deg2rad(2 * randn(stream, N_EL, 1)));
true_signal = model_signal .* error_vector;
true_jammer = model_jammer .* error_vector;
array = struct('element_patterns', reshape(model_signal, N_EL, 1, 1), 'theta_deg', 20, ...
               'phi_deg', 0, 'profile', struct('signal_theta_deg', 20, 'signal_phi_deg', 0));
world = struct('stream', stream, 'ofdm', ofdm, 'signal', true_signal, 'jammer', true_jammer, 'gap', GAP);

failures = 0;

% ── T1: spectral detection ──
fn = agnostic_beamformer('spectral', 1, LAMBDA);
[~, d] = fn(array, [], [], make_packet(world, 100, 1e4));
jammer_db = 10 * log10(1e4 * mean(abs(true_jammer) .^ 2));
failures = failures + report('T1 spectral finds a JNR 40 tone', d(1) > 0 && abs(d(2) - jammer_db) < 3, ...
                             sprintf('%d bins, %.1f dB (true %.1f)', d(1), d(2), jammer_db));
fn = agnostic_beamformer('spectral', 1, LAMBDA);
[~, d] = fn(array, [], [], make_packet(world, 1000, 0));
failures = failures + report('T1 spectral finds nothing without a jammer', d(1) == 0, sprintf('%d bins', d(1)));

% ── T2: the mechanism ──
losses = run_losses(world, array, model_signal, 100, 1e4, LAMBDA, N_PACKETS);
failures = failures + report('T2 max SINR, model e_s, L = 1, cancels the signal', losses.model > 10, ...
                             sprintf('loss %.1f dB', losses.model));
for name = {'gap_ideal', 'gap', 'spectral'}
    failures = failures + report(sprintf('T2 %s within 1 dB of the oracle', name{1}), losses.(name{1}) < 1, ...
                                 sprintf('loss %.2f dB', losses.(name{1})));
end

% ── T3: the detector ──
losses = run_losses(world, array, model_signal, 100, 100, LAMBDA, N_PACKETS);
d = losses.gap_diagnostic;
failures = failures + report('T3 detector, SNR 20 / JNR 20', d(1) >= 0.9 && d(2) <= 0.05, ...
                             sprintf('gap blocks silent %.0f %%, packet blocks silent %.0f %%', 100 * d));

% ── T4: no jammer ──
losses = run_losses(world, array, model_signal, 1000, 0, LAMBDA, N_PACKETS);
for name = {'gap', 'spectral'}
    failures = failures + report(sprintf('T4 %s, no jammer, SNR 30: under 0.5 dB', name{1}), ...
                                 losses.(name{1}) < 0.5, sprintf('loss %.2f dB', losses.(name{1})));
end

if failures > 0
    error('test_agnostic_beamformer:Failed', '%d check(s) failed.', failures);
end
fprintf('test_agnostic_beamformer: all checks PASS\n');

% ────────────────────────── HELPERS ───────────────────────────────
function losses = run_losses(world, array, model_signal, signal_power, jammer_power, lambda, n_packets)
% n_packets through every beamformer; SINR loss to the oracle on the last.
n_el = numel(model_signal);
gap_fn = @() make_gap(world, jammer_power);
fns = struct('gap_ideal', agnostic_beamformer('gap_ideal', 1, lambda, gap_fn), ...
             'gap', agnostic_beamformer('gap', 1, lambda, gap_fn), ...
             'spectral', agnostic_beamformer('spectral', 1, lambda));
names = fieldnames(fns);
covariance = [];
weights = struct();
for k = 1:n_packets
    samples = make_packet(world, signal_power, jammer_power);
    covariance = sample_covariance(covariance, samples, lambda);
    for m = 1:numel(names)
        [weights.(names{m}), diagnostic] = fns.(names{m})(array, [], covariance, samples);
        if strcmp(names{m}, 'gap')
            losses.gap_diagnostic = diagnostic;
        end
    end
end
weights.model = (covariance + noise_floor_power(covariance) * eye(n_el)) \ model_signal;
interference = jammer_power * (world.jammer * world.jammer') + eye(n_el);
sinr = @(w) signal_power * abs(w' * world.signal) ^ 2 / real(w' * interference * w);
oracle = signal_power * real(world.signal' * (interference \ world.signal));
for name = [names.', {'model'}]
    losses.(name{1}) = 10 * log10(oracle / sinr(weights.(name{1})));
end
end

function samples = make_packet(world, signal_power, jammer_power)
% One narrowband packet: LTF + data, a CW tone at 10.5 bins, unit noise.
ofdm = world.ofdm;
n_used = numel(ofdm.used_bins);
data = sqrt(0.5) * complex(randn(world.stream, n_used, ofdm.n_data_symbols), ...
                           randn(world.stream, n_used, ofdm.n_data_symbols));
signal = sqrt(signal_power) * ofdm_modulate([repmat(ofdm.ltf_values, 1, ofdm.n_ltf_symbols), data], ofdm);
samples = world.signal * signal + make_gap(world, jammer_power, numel(signal));
end

function samples = make_gap(world, jammer_power, n)
% Jammer + noise only.
if nargin < 3
    n = world.gap;
end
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
