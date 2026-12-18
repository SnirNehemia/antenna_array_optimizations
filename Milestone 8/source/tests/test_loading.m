function checks = test_loading(example_configs)
% ══════════════════════════════════════════════════════════════════
% TEST_LOADING
% The loading rule against the studies' calibration-accuracy table, and
% the loading the studies used.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (tests)
% ══════════════════════════════════════════════════════════════════
%
%   checks = TEST_LOADING(example_configs)
%
%   L1  The formula eps^2 = (1 - s/N) v, at 1x the combined errors, averaged
%       over the study's signal directions: its mean and median within
%       0.05 dB of the study's.
%   L2  A loading given as a value is used as given (the reproduction tests
%       pass the studies' Monte-Carlo loading this way, interface #19).
%   L3  The formula's median over the directions against the Monte-Carlo
%       median the studies used (eps^2 at 1x: -23.5 / -29.6 dB): within 1 dB
%       of eps^2. The study found 0.44 dB (irregular_array_4) and 0.89 dB (patchs)
%       below it, so the rule's L is x 0.95 and x 0.90 of the studies' at the
%       median direction. One direction can differ more: the element spread s
%       varies with the direction (reported for the shipped pair).
%
%   Inputs:
%       example_configs : cell of config paths, one per example array.
%
%   Outputs:
%       checks : struct array (name, ok, detail).

TOLERANCE_DB = 0.05;
STUDY_EPS2_DB = struct('irregular_array_4', -23.5, 'patchs_with_monopoles', -29.6);   % D5

reference = load(fullfile(fileparts(mfilename('fullpath')), 'reference', 'prework_reference.mat'));
assumed = struct('phase_rms_deg', reference.knobs.phase_rms_deg, 'gain_rms_db', reference.knobs.gain_rms_db, ...
                 'pattern_noise_db', reference.knobs.sigma_db);
checks = struct('name', {}, 'ok', {}, 'detail', {});
for k = 1:numel(example_configs)
    cfg = validate_config(read_config(example_configs{k}), fileparts(example_configs{k}));
    model = array_load(cfg.arrays(1), cfg.carrier_hz);
    w6 = reference.w6(strcmp({reference.w6.array}, model.name));

    % ── L1 ──
    eps2 = zeros(size(w6.signal_deg));
    for d = 1:numel(w6.signal_deg)
        profile = array_profile(model, w6.signal_deg(d), 0);
        [~, eps2(d)] = loading_rule(model.n_elements, profile.element_spread, assumed, 20);
    end
    mean_db = 10 * log10(mean(eps2));
    median_db = 10 * log10(median(eps2));
    checks(end + 1) = check(sprintf('L1 %s: the formula reproduces the accuracy study', model.name), ...
        abs(mean_db - w6.formula_mean_db) <= TOLERANCE_DB && abs(median_db - w6.formula_median_db) <= TOLERANCE_DB, ...
        sprintf('%d directions: mean %.2f (study %.2f), median %.2f (study %.2f) dB', numel(eps2), mean_db, ...
        w6.formula_mean_db, median_db, w6.formula_median_db)); %#ok<AGROW>

    % ── L2 ──
    study = sqrt(10 ^ (STUDY_EPS2_DB.(model.name) / 10)) * model.n_elements * 10 ^ (20 / 10);
    valued = cfg;
    valued.loading.source = 'value';
    valued.loading.value = study;
    profile = array_profile(model, 30, 0);
    used = bench_loading(valued, model, profile, 20);
    checks(end + 1) = check(sprintf('L2 %s: a loading value is used as given', model.name), used == study, ...
        sprintf('L = %.4f', used)); %#ok<AGROW>

    % ── L3 ──
    ruled = cfg;
    ruled.loading.source = 'rule';
    ruled.loading.assumed = assumed;
    rule = bench_loading(ruled, model, profile, 20);
    offset_db = median_db - STUDY_EPS2_DB.(model.name);
    checks(end + 1) = check(sprintf('L3 %s: the formula''s median against the studies'' Monte-Carlo eps^2', ...
        model.name), abs(offset_db) <= 1, sprintf(['median %.2f vs %.1f dB (%+.2f dB, L x %.2f); at the ' ...
        'shipped pair (signal 30 deg) the rule gives L = %.1f against the studies'' %.1f at SNR 20'], ...
        median_db, STUDY_EPS2_DB.(model.name), offset_db, 10 ^ (offset_db / 20), rule, study)); %#ok<AGROW>
end
end

function c = check(name, ok, detail)
c = struct('name', name, 'ok', logical(ok), 'detail', detail);
end
