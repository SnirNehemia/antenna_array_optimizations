% ══════════════════════════════════════════════════════════════════
% TEST_PREAMBLE_BEAMFORMER
% Synthetic checks of preamble_beamformer on an 8-element narrowband array.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          preamble-trained pilot (preamble_pilot/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   T1  pattern-free: the weights do not change when the model patterns are
%       replaced by noise (only the diagnostic does).
%   T2  with no jammer and no noise the measured signature is the true one.
%   T3  the mechanism: on hardware 2 deg / 0.5 dB off the model, at SNR 20 /
%       JNR 40 per element, max SINR with the MODEL steering and L = 1 cancels
%       the signal; 'mmse' and 'mvdr' stay within 1 dB of the oracle; 'hybrid'
%       (measured steering, signal in the long covariance) still cancels it.
%   T4  no jammer, SNR 30, L = 1: 'mvdr' (no signal in its covariance) and
%       'mmse' (signal and steering from the same samples) lose under 0.5 dB.
%
%   Run: cd preamble_pilot; test_preamble_beamformer

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..'));
addpath(fullfile(this_folder, '..', '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', '..', 'matlab_utils'));

N_EL      = 8;
LAMBDA    = 0.90;
N_PACKETS = 15;
ofdm = wifi_numerology(64, 20);
stream = RandStream('mt19937ar', 'Seed', 20261202);

% Model steering vectors: a half-wavelength line, signal 20 deg, jammer 55 deg.
positions = (0:N_EL - 1).' * 0.5;
model_signal = exp(1i * 2 * pi * positions * sind(20));
model_jammer = exp(1i * 2 * pi * positions * sind(55));
% The hardware: the model times a frozen per-element gain / phase error.
error_vector = 10 .^ (0.5 * randn(stream, N_EL, 1) / 20) .* exp(1i * deg2rad(2 * randn(stream, N_EL, 1)));
true_signal = model_signal .* error_vector;
true_jammer = model_jammer .* error_vector;

array = struct('element_patterns', reshape(model_signal, N_EL, 1, 1), 'theta_deg', 20, ...
               'phi_deg', 0, 'profile', struct('signal_theta_deg', 20, 'signal_phi_deg', 0));

failures = 0;

% ── T1: pattern-free ──
[samples, ~] = make_packet(stream, ofdm, true_signal, true_jammer, 100, 1e4);
covariance = sample_covariance([], samples, LAMBDA);
for mode = {'mmse', 'mvdr', 'hybrid'}
    clean_fn = preamble_beamformer(ofdm, mode{1}, 1, LAMBDA);
    noisy_fn = preamble_beamformer(ofdm, mode{1}, 1, LAMBDA);
    garbage = array;
    garbage.element_patterns = complex(randn(stream, N_EL, 1, 1), randn(stream, N_EL, 1, 1));
    [w_clean, d_clean] = clean_fn(array, [], covariance, samples);
    [w_noisy, d_noisy] = noisy_fn(garbage, [], covariance, samples);
    ok = isequal(w_clean, w_noisy) && d_clean(1) ~= d_noisy(1);
    failures = failures + report(sprintf('T1 %s: weights ignore the patterns', mode{1}), ok, '');
end

% ── T2: exact signature without jammer or noise ──
power = 100;
signal = sqrt(power) * training_then_data(stream, ofdm);
samples = true_signal * signal;
fn = preamble_beamformer(ofdm, 'hybrid', 1, LAMBDA);              % solves with the covariance given
covariance = sample_covariance([], samples, LAMBDA) + eye(N_EL);   % keep the solve regular
hardware_model = array;                                            % a model that IS the hardware
hardware_model.element_patterns = reshape(true_signal, N_EL, 1, 1);
[~, diagnostic] = fn(hardware_model, [], covariance, samples);
failures = failures + report('T2 signature is exact (mismatch at the eps floor)', diagnostic(1) < -150, ...
                             sprintf('measured mismatch %.0f dB', diagnostic(1)));

% ── T3: the mechanism, SNR 20 / JNR 40 per element, 2 deg / 0.5 dB hardware error ──
[loss_model, loss_mmse, loss_mvdr, loss_hybrid] = run_losses(stream, ofdm, array, model_signal, ...
    true_signal, true_jammer, 100, 1e4, LAMBDA, N_PACKETS);
failures = failures + report('T3 model steering, L = 1, cancels the signal', loss_model > 10, ...
                             sprintf('loss %.1f dB', loss_model));
failures = failures + report('T3 mmse within 1 dB of the oracle', loss_mmse < 1, ...
                             sprintf('loss %.2f dB', loss_mmse));
failures = failures + report('T3 mvdr within 1 dB of the oracle', loss_mvdr < 1, ...
                             sprintf('loss %.2f dB', loss_mvdr));
failures = failures + report('T3 hybrid, L = 1, still cancels the signal', loss_hybrid > 5, ...
                             sprintf('loss %.1f dB', loss_hybrid));

% ── T4: mvdr's covariance holds no signal ──
[~, loss_mmse, loss_mvdr] = run_losses(stream, ofdm, array, model_signal, true_signal, true_jammer, ...
                                       1000, 0, LAMBDA, N_PACKETS);
failures = failures + report('T4 mmse, no jammer, SNR 30: under 0.5 dB', loss_mmse < 0.5, ...
                             sprintf('loss %.2f dB', loss_mmse));
failures = failures + report('T4 mvdr, no jammer, SNR 30: under 0.5 dB', loss_mvdr < 0.5, ...
                             sprintf('loss %.2f dB', loss_mvdr));

if failures > 0
    error('test_preamble_beamformer:Failed', '%d check(s) failed.', failures);
end
fprintf('test_preamble_beamformer: all checks PASS\n');

% ────────────────────────── HELPERS ───────────────────────────────
function [loss_model, loss_mmse, loss_mvdr, loss_hybrid] = run_losses(stream, ofdm, array, model_signal, ...
        true_signal, true_jammer, signal_power, jammer_power, lambda, n_packets)
% Run n_packets through the three beamformers; SINR loss on the last packet.
n_el = numel(model_signal);
mmse_fn = preamble_beamformer(ofdm, 'mmse', 1, lambda);
mvdr_fn = preamble_beamformer(ofdm, 'mvdr', 1, lambda);
hybrid_fn = preamble_beamformer(ofdm, 'hybrid', 1, lambda);
covariance = [];
for k = 1:n_packets
    samples = make_packet(stream, ofdm, true_signal, true_jammer, signal_power, jammer_power);
    covariance = sample_covariance(covariance, samples, lambda);
    w_mmse = mmse_fn(array, [], covariance, samples);
    w_mvdr = mvdr_fn(array, [], covariance, samples);
    w_hybrid = hybrid_fn(array, [], covariance, samples);
end
loaded = covariance + noise_floor_power(covariance) * eye(n_el);        % L = 1
w_model = loaded \ model_signal;
interference = jammer_power * (true_jammer * true_jammer') + eye(n_el);
sinr = @(w) signal_power * abs(w' * true_signal) ^ 2 / real(w' * interference * w);
oracle = signal_power * real(true_signal' * (interference \ true_signal));
loss_model = 10 * log10(oracle / sinr(w_model));
loss_mmse  = 10 * log10(oracle / sinr(w_mmse));
loss_mvdr  = 10 * log10(oracle / sinr(w_mvdr));
loss_hybrid = 10 * log10(oracle / sinr(w_hybrid));
end

function [samples, signal] = make_packet(stream, ofdm, true_signal, true_jammer, signal_power, jammer_power)
% One narrowband packet: LTF + data from the signal, a CW tone, unit noise.
signal = sqrt(signal_power) * training_then_data(stream, ofdm);
n = numel(signal);
tone = sqrt(jammer_power) * exp(1i * (2 * pi * 0.164 * (0:n - 1) + 2 * pi * rand(stream)));
noise = sqrt(0.5) * complex(randn(stream, numel(true_signal), n), randn(stream, numel(true_signal), n));
samples = true_signal * signal + true_jammer * tone + noise;
end

function waveform = training_then_data(stream, ofdm)
% The packet's baseband: the L-LTF, then unit-power random data symbols.
n_used = numel(ofdm.used_bins);
data = sqrt(0.5) * complex(randn(stream, n_used, ofdm.n_data_symbols), ...
                           randn(stream, n_used, ofdm.n_data_symbols));
waveform = ofdm_modulate([repmat(ofdm.ltf_values, 1, ofdm.n_ltf_symbols), data], ofdm);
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
