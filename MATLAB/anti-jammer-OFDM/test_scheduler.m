% ══════════════════════════════════════════════════════════════════
% TEST_SCHEDULER
% Checks of the [C4] scheduler machinery before any study is run.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test
% ══════════════════════════════════════════════════════════════════
%
%   1. cw_mer_batch_db equals predict_gated_cw_mer_db (ungated) to 1e-9 dB,
%      jammer on and off.
%   2. make_hop_scenario: angles in scope, hops >= min_hop_deg, port JNR the
%      same on every hop, timeline as specified.
%   3. run_scheduled_loop's 'every' unit IS the delivered loop: its d&n,
%      fix 1 and max SINR weights score exactly as run_ofdm_closed_loop's on
%      the same packets.
%   4. Trigger arms fire on the hop edges and nowhere else in a clean run;
%      periodic arms scan at the requested rate.
%   5. With a perturbed truth (the [C2] combined point), the 'every' unit
%      still equals run_ofdm_closed_loop given the same truth_array.

this_folder = fileparts(mfilename('fullpath'));
addpath(this_folder);
addpath(fullfile(this_folder, '..', 'antijam_clear'));
addpath(fullfile(this_folder, '..', 'matlab_utils'));
warning('off', 'load_array:AssumedInputPower');

ofdm = wifi_numerology(64, 20);
tone_hz = 10.5 * ofdm.subcarrier_spacing_hz;
[~, design] = scheduler_design();
[measured, base, guard_deg] = load_measured_band_array(design.arrays(2, :), ofdm, 2.4e9, 0);
signal_deg = 30; jammer_deg = 75; lambda = 0.9;
profile = array_profile(base.element_patterns, base.theta_deg, base.phi_deg, signal_deg, 0);
measured.profile = profile;
port_gain = @(j) 10 * log10(mean(abs(steering_vector(base.element_patterns, base.theta_deg, ...
                                                     base.phi_deg, j, 0)) .^ 2));
steady = make_ofdm_scenario(make_scenario(profile, 'steady', signal_deg, 0, jammer_deg - signal_deg, ...
         20 - port_gain(signal_deg), 20 - port_gain(jammer_deg), lambda), 'cw', tone_hz, ofdm);
candidate_deg = 0:90;
candidate_deg = candidate_deg(abs(candidate_deg - signal_deg) >= 10 & ...
                              abs(candidate_deg - signal_deg) > guard_deg(signal_deg + 1));
candidate_gain_db = arrayfun(port_gain, candidate_deg);
n_pass = 0; n_test = 0;

% ── 1 ──
n_test = n_test + 1;
scorer = cw_mer_batch_db('prepare', measured, steady, ofdm);
rng(1);
W = complex(randn(measured.n_elements, 5), randn(measured.n_elements, 5));
probe = steady; probe.jammer_gate = [];
on_ref = arrayfun(@(k) predict_gated_cw_mer_db(W(:, k), probe, 1, measured, ofdm), 1:5);
on_new = cw_mer_batch_db(W, scorer, steady.jammer_power, ...
                         wideband_steering(measured, jammer_deg, 0, tone_hz));
probe.jammer_on(:) = false;
off_ref = arrayfun(@(k) predict_gated_cw_mer_db(W(:, k), probe, 1, measured, ofdm), 1:5);
off_new = cw_mer_batch_db(W, scorer, 0, []);
err = max(abs([on_ref - on_new, off_ref - off_new]));
fprintf('1. fast MER vs predict_gated_cw_mer_db: max |diff| %.2e dB  ', err);
if err < 1e-9, n_pass = n_pass + 1; fprintf('PASS\n'); else, fprintf('FAIL\n'); end

% ── 2 ──
n_test = n_test + 1;
spec = struct('pre_steps', 60, 'on_steps', 60, 'off_steps', 20, 'n_hops', 8, 'min_hop_deg', 15, ...
              'candidate_deg', candidate_deg, 'candidate_gain_db', candidate_gain_db, 'hop_seed', 5);
hop = make_hop_scenario(steady, spec, ofdm, lambda);
in_scope = all(ismember(hop.hop_theta_deg, candidate_deg));
min_step = min(abs(diff(hop.hop_theta_deg)));
port_jnr = arrayfun(@(t) 10 * log10(hop.jammer_power_step(t)) + port_gain(hop.jammer_theta_deg(t)), ...
                    find(hop.jammer_on));
ok = in_scope && min_step >= 15 && max(port_jnr) - min(port_jnr) < 1e-9 ...
     && abs(port_jnr(1) - 20) < 1e-9 && hop.n_steps == 60 + 7 * 80 + 60 && sum(hop.jammer_on) == 480;
fprintf('2. hops %s, min step %g deg, port JNR %.3f..%.3f dB, %d packets  ', ...
        mat2str(hop.hop_theta_deg.'), min_step, min(port_jnr), max(port_jnr), hop.n_steps);
if ok, n_pass = n_pass + 1; fprintf('PASS\n'); else, fprintf('FAIL\n'); end

% ── 3 ── equal port gains so the delivered loop's scalar power is exact.
n_test = n_test + 1;
spec3 = spec;
spec3.on_steps = 12; spec3.off_steps = 4; spec3.pre_steps = 30;
spec3.candidate_gain_db = zeros(size(candidate_gain_db));
hop3 = make_hop_scenario(steady, spec3, ofdm, lambda);
settings = struct('forgetting_lambda', lambda, 'horizon_steps', 10, 'loadings', [30, 20], ...
                  'periods', [10, 100], 'statistics', {{'power', 'innovation'}}, ...
                  'thresholds_db', [6], 'burst_steps', 10, ...
                  'temp_lambda', 0.5, 'temp_steps', 10, ...
                  'actions', {{'burst', 'reset', 'flush', 'lambda'}});
hop3.random_stream = RandStream('mt19937ar', 'Seed', 7);
sched = run_scheduled_loop(measured, hop3, ofdm, settings);
hop3.random_stream = RandStream('mt19937ar', 'Seed', 7);
extras = struct('name', {'frequency_aware_null'}, ...
    'weights_fn', {@(arr, js, cov, smp) frequency_aware_null(arr, js, cov, smp, ofdm)});
delivered = run_ofdm_closed_loop(measured, hop3, ofdm, lambda, 10, 30, extras);
names = {sched.outputs.name};
pick = [find(strcmp(names, 'every | detect_and_null')), find(strcmp(names, 'every | max_sinr_l30')), ...
        find(strcmp(names, 'every | frequency_aware_null'))];
slots = [2, 3, 4];
diff3 = 0;
for t = 1:hop3.n_steps
    step_scenario = scenario_at_step(hop3, t);
    step_scenario.jammer_gate = [];
    for k = 1:3
        ref = predict_gated_cw_mer_db(delivered.weights(:, t, slots(k)), step_scenario, t, measured, ofdm);
        diff3 = max(diff3, abs(ref - double(sched.mer_same(t, pick(k)))));
    end
end
fprintf('3. every-unit vs run_ofdm_closed_loop, %d packets: max |MER diff| %.2e dB  ', hop3.n_steps, diff3);
if diff3 < 1e-3, n_pass = n_pass + 1; fprintf('PASS\n'); else, fprintf('FAIL\n'); end

% ── 4 ──
n_test = n_test + 1;
unit_names = {sched.units.name};
trig = sched.units(strcmp(unit_names, 'trigger_innovation_reset_x6_detect_and_null'));
edges = hop3.hop_start;
fired = find(trig.trigger_steps);
p10 = sched.units(strcmp(unit_names, 'periodic_10'));
ok = ~isempty(fired) && all(ismember(fired, [edges; edges + 1])) && p10.n_scans == ceil(hop3.n_steps / 10);
fprintf('4. trigger fired at %s (hop starts %s); periodic_10 scans %d  ', mat2str(fired.'), ...
        mat2str(edges.'), p10.n_scans);
if ok, n_pass = n_pass + 1; fprintf('PASS\n'); else, fprintf('FAIL\n'); end

% ── 5 ── hardware errors: the same equality with a perturbed truth.
n_test = n_test + 1;
knobs = struct('phase_rms_deg', 1, 'gain_rms_db', 0.5, 'sigma_db', -30, 'correlation_deg', 20);
truth = perturb_array_patterns(measured, knobs, 20261104);
truth.profile = measured.profile;
hop3.random_stream = RandStream('mt19937ar', 'Seed', 7);
sched_hw = run_scheduled_loop(measured, hop3, ofdm, settings, truth);
hop3.random_stream = RandStream('mt19937ar', 'Seed', 7);
delivered_hw = run_ofdm_closed_loop(measured, hop3, ofdm, lambda, 10, 30, extras, truth);
diff5 = 0; moved = 0;
for t = 1:hop3.n_steps
    step_scenario = scenario_at_step(hop3, t);
    step_scenario.jammer_gate = [];
    for k = 1:3
        ref = predict_gated_cw_mer_db(delivered_hw.weights(:, t, slots(k)), step_scenario, t, truth, ofdm);
        diff5 = max(diff5, abs(ref - double(sched_hw.mer_same(t, pick(k)))));
        moved = max(moved, abs(double(sched_hw.mer_same(t, pick(k))) - double(sched.mer_same(t, pick(k)))));
    end
end
fprintf('5. with hardware errors: max |MER diff| %.2e dB (vs clean run: %.1f dB apart)  ', diff5, moved);
if diff5 < 1e-3 && moved > 0.1, n_pass = n_pass + 1; fprintf('PASS\n'); else, fprintf('FAIL\n'); end

fprintf('test_scheduler: %d/%d PASS\n', n_pass, n_test);
