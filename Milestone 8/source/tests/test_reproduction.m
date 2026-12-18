function checks = test_reproduction(example_configs)
% ══════════════════════════════════════════════════════════════════
% TEST_REPRODUCTION
% The bench against the studies' stored numbers, on the same seeds.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (tests)
% ══════════════════════════════════════════════════════════════════
%
%   checks = TEST_REPRODUCTION(example_configs)
%
%   reference/prework_reference.mat (every number copied from the studies'
%   stored results) holds:
%     - the steady replay: both arrays, port SNR 0 / 5 / 20 (JNR 20 and 40,
%       clean and combined hardware) and SNR 25 / 30 (JNR 40, combined);
%     - jammer-setting cells: a partial-band jammer, an 8 us pulse (p160 d50), a pulse
%       locked to the packet step (locked2080 d50) and the 10 ms pulse
%       (p200000 d10), both arrays, SNR 20, JNR 20, combined hardware.
%   Gap MVDR there is the shipped method (head rule + per-packet check at
%   T1 = 2 dB); max SINR uses the loading the studies used, the Monte-Carlo
%   eps at 1x (irregular_array_4 -23.5 dB, patchs_with_monopoles -29.6 dB),
%   passed as a value (interface #19).
%
%   PASS: every case within 0.05 dB (plan section 8); the per-packet check
%   switches on the same packets; the pulse phase drawn is the same.
%
%   Inputs:
%       example_configs : cell of config paths, one per example array.
%
%   Outputs:
%       checks : struct array (name, ok, detail).

TOLERANCE_DB = 0.05;

reference = load(fullfile(fileparts(mfilename('fullpath')), 'reference', 'prework_reference.mat'));
errors = struct('phase_rms_deg', reference.knobs.phase_rms_deg, 'gain_rms_db', reference.knobs.gain_rms_db, ...
                'pattern_noise_db', reference.knobs.sigma_db, 'correlation_deg', reference.knobs.correlation_deg);
arrays = load_examples(example_configs);
checks = struct('name', {}, 'ok', {}, 'detail', {});

% ────────────────────────── STEADY REPLAY ─────────────────────────

worst = 0;
worst_case = '';
switches_ok = true;
for i = 1:numel(reference.steady)
    r = reference.steady(i);
    a = arrays.(r.array);
    cfg = case_config(a.path, {'jammer.spectrum', 'cw', 'jammer.cw_offset_mhz', r.tone_hz / 1e6, ...
        'jammer.band_mhz', [], 'jammer.period_us', [], 'jammer.duty', [], 'jammer.phase_us', [], ...
        'jammer.on_us', 0, 'jammer.off_us', [], 'power.snr_port_db', r.snr_port_db, ...
        'power.jnr_port_db', r.jnr_port_db, 'methods.gap_mvdr', true, 'methods.max_sinr', true, ...
        'methods.max_sinr_loading.source', 'value', 'methods.max_sinr_loading.value', r.loading, ...
        'run.settle_packets', 30, 'run.scored_packets_min', 30});
    run = bench_run(cfg, a.model, truth_for(a.model, errors, reference.hardware_seeds, r.build), ...
                    r.pair, r.seed, r.loading);
    if ~isequal(run.methods, {'gap_mvdr', 'max_sinr', 'oracle', 'plain'})
        error('test_reproduction:Methods', 'Expected gap MVDR, max SINR, oracle, plain.');
    end
    err = 10 .^ (-run.mer_db(r.scored, [1, 2, 4]) / 10);                  % gap, max SINR, plain
    case_db = -10 * log10(mean(err, 1));
    stored_db = -10 * log10(mean(r.err, 1));
    difference = max(abs(case_db - stored_db));
    if difference > worst
        worst = difference;
        worst_case = sprintf('%s SNR %d JNR %d build %d', r.array, r.snr_port_db, r.jnr_port_db, r.build);
    end
    switches_ok = switches_ok && isequal(run.info.f1_switched(r.scored), r.switched);
end
checks(end + 1) = check(sprintf('steady replay, %d cases: gap MVDR, max SINR, plain within %.2f dB', ...
    numel(reference.steady), TOLERANCE_DB), worst <= TOLERANCE_DB && switches_ok, ...
    sprintf('largest difference %.2g dB (%s); per-packet check switches identical: %d', worst, worst_case, ...
    switches_ok));
high = reference.steady([reference.steady.snr_port_db] >= 25);
checks(end + 1) = check('SNR 25 / 30: the per-packet check never switches', ...
    all(arrayfun(@(r) ~any(r.switched), high)), sprintf('%d cases, %d switches in the reference', ...
    numel(high), sum(arrayfun(@(r) sum(r.switched), high))));

% ────────────────────────── JAMMER-SETTING CELLS ───────────────────

for i = 1:numel(reference.w5)
    r = reference.w5(i);
    a = arrays.(r.array);
    s = r.setting;
    overrides = {'power.snr_port_db', r.snr_port_db, 'power.jnr_port_db', r.jnr_port_db, ...
        'link.gap_us', s.gap_samples / 20, 'jammer.on_us', 0, 'jammer.off_us', [], ...
        'methods.gap_mvdr', true, 'methods.max_sinr', true, ...
        'methods.max_sinr_loading.source', 'value', 'methods.max_sinr_loading.value', r.loading, ...
        'run.settle_packets', 30, 'run.scored_packets_min', 60, 'run.jammer_periods_min', 3};
    switch s.jammer_type
        case 'cw'
            overrides = [overrides, {'jammer.spectrum', 'cw', 'jammer.cw_offset_mhz', s.spec_hz / 1e6, ...
                                     'jammer.band_mhz', []}]; %#ok<AGROW>
        case 'partial'
            overrides = [overrides, {'jammer.spectrum', 'partial_band', 'jammer.cw_offset_mhz', [], ...
                                     'jammer.band_mhz', s.spec_hz / 1e6}]; %#ok<AGROW>
        case 'barrage'
            overrides = [overrides, {'jammer.spectrum', 'barrage', 'jammer.cw_offset_mhz', [], ...
                                     'jammer.band_mhz', []}]; %#ok<AGROW>
    end
    if isinf(s.period_samples)
        overrides = [overrides, {'jammer.period_us', [], 'jammer.duty', [], 'jammer.phase_us', []}]; %#ok<AGROW>
    else
        overrides = [overrides, {'jammer.period_us', s.period_samples / 20, 'jammer.duty', s.duty, ...
                                 'jammer.phase_us', 'random'}]; %#ok<AGROW>
    end
    cfg = case_config(a.path, overrides);
    run = bench_run(cfg, a.model, truth_for(a.model, errors, reference.hardware_seeds, r.build), ...
                    r.pair, r.seed, r.loading);
    mer = max(max(abs(run.mer_db - r.mer)));
    sinr = max(max(abs(run.sinr_db - r.sinr)));
    nojam = max(abs([run.nojam_mer_db - r.nojam_mer, run.nojam_sinr_db - r.nojam_sinr]));
    same_switches = isequal(run.info.f1_switched, r.switched);
    checks(end + 1) = check(sprintf('jammer setting %s %s: every packet within %.2f dB', r.array, s.name, TOLERANCE_DB), ...
        cfg.run.n_steps == r.n_steps && run.phase_samples == r.phase && mer <= TOLERANCE_DB && ...
        sinr <= TOLERANCE_DB && nojam <= TOLERANCE_DB && same_switches, ...
        sprintf('%d packets, phase %d; MER %.2g, SINR %.2g, no-jammer %.2g dB; %d switches, identical: %d', ...
        r.n_steps, run.phase_samples, mer, sinr, nojam, sum(r.switched), same_switches)); %#ok<AGROW>
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function arrays = load_examples(example_configs)
% Each example array's model, loaded once.
arrays = struct();
for k = 1:numel(example_configs)
    cfg = validate_config(read_config(example_configs{k}), fileparts(example_configs{k}));
    arrays.(cfg.arrays(1).name) = struct('path', example_configs{k}, ...
        'model', array_load(cfg.arrays(1), cfg.carrier_hz));
end
end

function truth = truth_for(model, errors, seeds, build)
if build == 0
    truth = model;
else
    truth = hardware_build(model, errors, seeds(build));
end
end

function c = check(name, ok, detail)
c = struct('name', name, 'ok', logical(ok), 'detail', detail);
end
