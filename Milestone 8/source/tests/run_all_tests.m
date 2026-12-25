function run_all_tests(examples_folder)
% ══════════════════════════════════════════════════════════════════
% RUN_ALL_TESTS
% Every test of the bench, with a PASS / FAIL line per check.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (tests)
% ══════════════════════════════════════════════════════════════════
%
%   RUN_ALL_TESTS(examples_folder)
%
%   From source/tests:  run_all_tests('../../examples')
%   From a shell:       matlab -batch "cd source/tests; run_all_tests('../../examples')"
%
%   The examples folder holds one config per example array (*.yaml), each
%   pointing at its element files. The ideal arrays (synthetic_*) go to
%   test_ideal only: the other suites need a CST sweep and the studies' numbers. Runs on base MATLAB R2020a; about 5 minutes.
%   Errors at the end if any check failed, so -batch exits non-zero.
%
%   Suites: test_config (the configuration's contract, the arrays as
%   loaded), test_loading (the rule against the accuracy study), test_synthetic (gap MVDR's
%   head rule and per-packet check), test_ideal (the textbook arrays), test_physics (bounds, the null, no
%   signal learned, the score against a demodulated packet),
%   test_reproduction (the studies' numbers on the same seeds), test_gui
%   (the window built and driven through its own actions; not shown).
%
%   Input:
%       examples_folder : folder of the example configs.

here = fileparts(mfilename('fullpath'));
addpath(genpath(fileparts(here)));
listing = dir(fullfile(examples_folder, '*.yaml'));
if isempty(listing)
    error('run_all_tests:NoExamples', 'No example configs (*.yaml) in %s.', examples_folder);
end
is_ideal = startsWith({listing.name}, 'synthetic_');      % textbook arrays: no sweep, no study numbers
paths = fullfile({listing.folder}, {listing.name});
example_configs = paths(~is_ideal);
ideal_configs = paths(is_ideal);

suites = {'test_config', @() test_config(example_configs); ...
          'test_loading', @() test_loading(example_configs); ...
          'test_synthetic', @() test_synthetic(); ...
          'test_ideal', @() test_ideal(ideal_configs); ...
          'test_physics', @() test_physics(example_configs); ...
          'test_reproduction', @() test_reproduction(example_configs); ...
          'test_gui', @() test_gui(example_configs)};
counts = [0, 0, 0];                                % pass, fail, skip
clock_start = tic;
for s = 1:size(suites, 1)
    fprintf('%s\n', suites{s, 1});
    suite_start = tic;
    checks = suites{s, 2}();
    for c = 1:numel(checks)
        if isfield(checks(c), 'skipped') && checks(c).skipped
            label = 'SKIP';
            counts(3) = counts(3) + 1;
        elseif checks(c).ok
            label = 'PASS';
            counts(1) = counts(1) + 1;
        else
            label = 'FAIL';
            counts(2) = counts(2) + 1;
        end
        fprintf('  %s  %s  (%s)\n', label, checks(c).name, checks(c).detail);
    end
    fprintf('  %.0f s\n', toc(suite_start));
end
fprintf('%d passed, %d failed, %d skipped, %.0f s\n', counts, toc(clock_start));
if counts(2) > 0
    error('run_all_tests:Failed', '%d check(s) failed.', counts(2));
end
end
