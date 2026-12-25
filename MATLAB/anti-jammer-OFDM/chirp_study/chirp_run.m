function run = chirp_run(cfg, model, truth, pair, seed, loading, setting, options)
% ══════════════════════════════════════════════════════════════════
% CHIRP_RUN
% [CHIRP] One run of the Milestone 8 bench against a chirp jammer: the
% shipped link, methods and references, with the chirp added to the samples.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          chirp study (chirp_study/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   run = CHIRP_RUN(cfg, model, truth, pair, seed, loading, setting, options)
%
%   Nothing shipped is changed. The shipped link_timeline runs with its own
%   jammer never switched on (it gives signal, noise and idle gaps); the chirp
%   goes through the hardware's response at every frequency, as the shipped
%   barrage does, and is added to the buffer. gap_mvdr_step and max_sinr_step
%   see the buffer and nothing else about the jammer.
%
%   THE ORACLE here is per packet: the best single weight vector knowing the
%   jammer's exact samples in that packet, R = sigma^2 I + J J' / P. For a
%   sweep faster than a packet this is the shipped oracle's definition; for a
%   slower one it follows the sweep, so it is the harder yardstick.
%
%   Inputs:
%       cfg     : struct from validate_config, its jammer switched on "never".
%       model, truth, pair, seed, loading : as the shipped bench_run.
%       setting : struct with fields band_hz, period_samples, shape.
%       options : struct with fields clock_seed_offset, on_packet (the packet
%                 at whose start the jammer switches on; 1: from the start),
%                 keep_samples (true: also demodulate every packet), start_sample
%                 (when a sweep starts; [] for random per seed).
%
%   Outputs:
%       run : struct with fields methods, mer_db, sinr_db, rate_mbps
%             (n_steps x columns), nojam_mer_db, jammed_share,
%             gap_jammed_share, f1_switched, suspicious (n_steps x 1),
%             weights (n_el x n_steps x 2), quiescent (n_el x 1),
%             demodulated_mer_db (n_steps x 2, NaN unless keep_samples).

GUARD_SAMPLES = 512;                          % as link_segment

% ────────────────────────── SETUP ─────────────────────────────────

link = link_timeline(cfg, model, truth, pair, seed);
scenario = link.scenario;
ofdm = link.ofdm;
G = link.gap_samples;
P = link.packet_samples;
n = link.n_steps;
n_el = model.n_elements;
params = bench_params(cfg, pair, loading);
gap_state = gap_mvdr_init(model, params.gap_mvdr);
sinr_state = max_sinr_init(model, params.max_sinr);

stream = RandStream('mt19937ar', 'Seed', seed + options.clock_seed_offset);
chirp = struct('band_hz', setting.band_hz, 'period_samples', setting.period_samples, ...
               'shape', setting.shape, 'start_sample', rand(stream) * setting.period_samples, ...
               'start_phase_rad', 2 * pi * rand(stream), 'on_sample', (options.on_packet - 1) * (G + P));

if ~isempty(options.start_sample)
    chirp.start_sample = options.start_sample;
end

n_long = G + P + 2 * GUARD_SAMPLES;
keep = GUARD_SAMPLES + (1:G + P);
bin_hz = ((0:n_long - 1) - n_long * ((0:n_long - 1) >= n_long / 2)) * ofdm.sample_rate_hz / n_long;
response = sqrt(scenario.jammer_power) ...
           * band_steering(truth, scenario.jammer_theta_deg, scenario.jammer_phi_deg, bin_hz);

scorer = score_prepare(truth, link);
scorer.bin_rows = mod(ofdm.data_bins(:), ofdm.fft_size) + 1;
oracle_off = oracle_weights(scenario, truth, false);
plain = plain_beam(steering(model, pair(1), pair(2)));
signal_centre = band_steering(truth, scenario.signal_theta_deg, scenario.signal_phi_deg, 0);
true_channel = sqrt(scenario.signal_power) ...
    * band_steering(truth, pair(1), pair(2), ofdm.used_bins(:).' * ofdm.subcarrier_spacing_hz);

mer = zeros(n, 4);
sinr = zeros(n, 4);
rate = zeros(n, 4);
weights = complex(zeros(n_el, n, 2));
jammed = zeros(n, 1);
gap_jammed = zeros(n, 1);
switched = false(n, 1);
suspicious = false(n, 1);
demodulated = nan(n, 2);

% ────────────────────────── THE LOOP ──────────────────────────────

for k = 1:n
    step = link.next();
    first = (k - 1) * (G + P);
    [waveform, on] = chirp_waveform(first - GUARD_SAMPLES + (0:n_long - 1), chirp, ofdm.sample_rate_hz);
    received = ifft(response .* fft(waveform), [], 2);
    jammer = received(:, keep);
    on = on(keep);
    buffer = step.buffer + jammer;

    [weights(:, k, 1), gap_state, info] = gap_mvdr_step(gap_state, buffer, model, params.gap_mvdr);
    [weights(:, k, 2), sinr_state] = max_sinr_step(sinr_state, buffer, model, params.max_sinr);
    switched(k) = info.f1_switched;
    suspicious(k) = info.suspicious;

    packet_jammer = jammer(:, G + 1:end);
    jammed(k) = mean(on(G + 1:end));
    if G > 0
        gap_jammed(k) = mean(on(1:G));
    end
    if jammed(k) > 0
        covariance = scenario.noise_power * eye(n_el) + packet_jammer * packet_jammer' / P;
        oracle = covariance \ signal_centre;
        oracle = oracle / conj(signal_centre' * oracle);
    else
        oracle = oracle_off;
    end
    score = chirp_score([weights(:, k, 1), weights(:, k, 2), oracle, plain], scorer, packet_jammer);
    mer(k, :) = score.mer_db;
    sinr(k, :) = score.sinr_db;
    rate(k, :) = score.rate_mbps;

    if options.keep_samples
        for m = 1:2
            w = weights(:, k, m);
            data = ofdm_demodulate(w' * buffer(:, G + 1:end), ofdm, (w' * true_channel).');
            demodulated(k, m) = -10 * log10(mean(abs(data(:) - step.data_symbols(:)) .^ 2));
        end
    end
end

nojam = chirp_score(oracle_off, scorer, zeros(n_el, P));
run = struct('methods', {{'gap_mvdr', 'max_sinr', 'oracle', 'plain'}}, 'mer_db', mer, 'sinr_db', sinr, ...
    'rate_mbps', rate, 'nojam_mer_db', nojam.mer_db, 'jammed_share', jammed, ...
    'gap_jammed_share', gap_jammed, 'f1_switched', switched, 'suspicious', suspicious, ...
    'weights', weights, 'quiescent', plain, 'demodulated_mer_db', demodulated);
end
