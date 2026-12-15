function data = extract_review_data()
% ══════════════════════════════════════════════════════════════════
% EXTRACT_REVIEW_DATA
% Collects the measured numbers behind the approaches review pages from the
% result files of points 2-4, the loading study, the preamble pilot and the
% protocol-agnostic pilot.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          approaches review (approaches_review/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   data = EXTRACT_REVIEW_DATA()
%
%   Reads only; computes nothing new except medians over stored runs.
%
%   Output (struct, jsonencoded by build_reviews):
%       steady    : the pilots' 48 steady cells (E2 replay): array, snr,
%                   hardware, jnr, oracle, and per method key the median and
%                   90th-percentile gap to the oracle (dB).
%       onset     : per array x cell x hardware, the median gap to the oracle
%                   per packet around a jammer switch-on, same and next
%                   latency, packets -PRE..POST (0 = first jammed packet).
%       tolerance : point 2, phase family: median loss vs RMS phase error per
%                   array x cell x method, plus the combined point's gap.
%       scheduler : point 4, track score (%) and never-re-acquired share (%), the
%                   delivered loop vs the innovation-trigger flush (10 dB).
%       sources   : the files each block was read from.

this_folder  = fileparts(mfilename('fullpath'));
ofdm_folder  = fileparts(this_folder);
pilot_folder = fullfile(ofdm_folder, 'preamble_pilot');
agn_folder   = fullfile(ofdm_folder, 'agnostic_pilot');
lw_folder    = fullfile(ofdm_folder, 'loading_window');

ARRAYS = {'irregular_array_4', 'patchs_with_monopoles'};
PRE    = 5;                         % packets shown before the switch-on
POST   = 45;                        % packets shown after it (on segment is 60)

% Method keys shared by every block of the page.
STEADY_KEYS = struct('no_nulling', 'none', 'detect_and_null', 'dn', 'max_sinr_l30', 'ms30', ...
    'max_sinr_rule', 'msrule', 'max_sinr_best_l', 'msbest', 'selective_t300', 'sel300', ...
    'mmse_l1', 'mmse', 'mmse_l10', 'mmse10', 'mvdr_l1', 'mvdr', 'mvdr_l10', 'mvdr10', ...
    'hybrid_l10', 'hybrid', 'gap_l1', 'gap', 'gap_ideal_l1', 'gapideal', 'spectral_l1', 'spectral');
AGNOSTIC = {'gap_l1', 'gap_ideal_l1', 'spectral_l1'};

% ── steady (pilot summary) ──
pilot_json = fullfile(pilot_folder, 'results', 'preamble_pilot.json');
pilot = jsondecode(fileread(pilot_json));
agn_json = fullfile(agn_folder, 'results', 'agnostic_pilot.json');
agnostic = jsondecode(fileread(agn_json));
steady = struct('array', {}, 'snr', {}, 'hardware', {}, 'jnr', {}, 'oracle', {}, ...
                'median', {}, 'p90', {});
for k = 1:numel(pilot.steady)
    cell_k = pilot.steady(k);
    med = struct();
    p90 = struct();
    for m = 1:numel(cell_k.methods)
        key = STEADY_KEYS.(cell_k.methods{m});
        med.(key) = round(cell_k.median_gap(m), 2);
        p90.(key) = round(cell_k.p90_gap(m), 2);
    end
    % the protocol-agnostic pilot's columns, same cell (same packets: both pilots replay E2)
    a = agnostic.steady(strcmp({agnostic.steady.array}, cell_k.array) & [agnostic.steady.snr] == cell_k.snr & ...
                        strcmp({agnostic.steady.hardware}, cell_k.hardware) & [agnostic.steady.jnr] == cell_k.jnr);
    if numel(a) ~= 1 || a.n ~= cell_k.n
        error('extract_review_data:Agnostic', 'No unique agnostic-pilot cell for %s SNR %d %s JNR %d.', ...
              cell_k.array, cell_k.snr, cell_k.hardware, cell_k.jnr);
    end
    for m = 1:numel(AGNOSTIC)
        col = strcmp(a.methods, AGNOSTIC{m});
        key = STEADY_KEYS.(AGNOSTIC{m});
        med.(key) = round(a.median_gap(col), 2);
        p90.(key) = round(a.p90_gap(col), 2);
    end
    steady(end + 1) = struct('array', cell_k.array, 'snr', cell_k.snr, 'hardware', cell_k.hardware, ...
        'jnr', cell_k.jnr, 'oracle', round(cell_k.oracle_mer, 1), 'median', med, 'p90', p90); %#ok<AGROW>
end

% ── onset series (pilot onset runs + E3's L_rule column) ──
ONSET_COLUMNS = {'quiescent', 'none'; 'detect_and_null', 'dn'; 'max_sinr_l30', 'ms30'; ...
                 'L_rule', 'msrule'; 'mmse_l1', 'mmse'; 'mvdr_l1', 'mvdr'; 'hybrid_l10', 'hybrid'; ...
                 'gap_l1', 'gap'; 'gap_ideal_l1', 'gapideal'; 'spectral_l1', 'spectral'};
CELLS = {'s20_j20', 's20_j40'};
onset = struct('array', {}, 'cell', {}, 'hardware', {}, 'packets', {}, 'same', {}, 'next', {}, 'n', {});
for a = 1:numel(ARRAYS)
    for c = 1:numel(CELLS)
        P  = load(fullfile(pilot_folder, 'results', 'onset', sprintf('%s_%s.mat', ARRAYS{a}, CELLS{c})));
        E3 = load(fullfile(lw_folder, 'results', 'onset', sprintf('%s_%s.mat', ARRAYS{a}, CELLS{c})));
        AG = load(fullfile(agn_folder, 'results', 'onset', sprintf('%s_%s.mat', ARRAYS{a}, CELLS{c})));
        builds = [P.runs.build];
        for hardware_error = [false, true]
            pick = find((builds > 0) == hardware_error);
            n_pk = PRE + POST + 1;
            gap_same = zeros(numel(pick), n_pk, size(ONSET_COLUMNS, 1));
            gap_next = gap_same;
            for r = 1:numel(pick)
                R  = P.runs(pick(r));
                R3 = E3.runs(R.e3_run);
                RA = AG.runs(pick(r));
                if RA.e3_run ~= R.e3_run
                    error('extract_review_data:Agnostic', 'Agnostic onset run %d is not paired.', pick(r));
                end
                oracle = double(R.mer_same(:, end));
                first_on = find(R.jammer_on, 1, 'first');
                rows = first_on - PRE:first_on + POST;
                for m = 1:size(ONSET_COLUMNS, 1)
                    [same, next] = column_of(ONSET_COLUMNS{m, 1}, P.METHODS, R, E3.METHODS, R3, AG.METHODS, RA);
                    gap_same(r, :, m) = oracle(rows) - same(rows);
                    gap_next(r, :, m) = oracle(rows) - next(rows);
                end
            end
            same_s = struct();
            next_s = struct();
            for m = 1:size(ONSET_COLUMNS, 1)
                same_s.(ONSET_COLUMNS{m, 2}) = round(median(gap_same(:, :, m), 1), 1);
                next_s.(ONSET_COLUMNS{m, 2}) = round(median(gap_next(:, :, m), 1), 1);
            end
            all_values = [struct2cell(same_s); struct2cell(next_s)];
            if ~all(isfinite([all_values{:}]))
                error('extract_review_data:NonFinite', 'Non-finite onset series: %s %s.', ARRAYS{a}, CELLS{c});
            end
            onset(end + 1) = struct('array', ARRAYS{a}, 'cell', CELLS{c}, ...
                'hardware', hardware_name(hardware_error), 'packets', -PRE:POST, ...
                'same', same_s, 'next', next_s, 'n', numel(pick)); %#ok<AGROW>
        end
    end
end

% ── calibration tolerance (point 2, phase family + combined point) ──
noise_json = fullfile(ofdm_folder, 'results', 'pattern_noise.json');
noise = jsondecode(fileread(noise_json));
knobs = noise.meta.knob_points;                       % [family, phase, gain, sigma]
phase_rows = [1, find(knobs(:, 1) == 1).'];           % baseline + phase points
combined_row = find(knobs(:, 1) == 4, 1);
TOL_KEYS = {'no_nulling', 'none'; 'detect_and_null', 'dn'; 'frequency_aware_null', 'fix1'; ...
            'max_sinr', 'ms30'; 'max_sinr_l300', 'ms300'};
tolerance = struct('array', {}, 'cell', {}, 'phase_deg', {}, 'loss', {}, 'combined_gap', {}, ...
                   'combined_mer', {}, 'tol_deg', {});
for e = noise.entries.'
    hit = find(strcmp(TOL_KEYS(:, 1), e.method));
    if isempty(hit)
        continue
    end
    idx = find(strcmp({tolerance.array}, e.array) & strcmp({tolerance.cell}, e.cell));
    if isempty(idx)
        tolerance(end + 1) = struct('array', e.array, 'cell', e.cell, ...
            'phase_deg', knobs(phase_rows, 2).', 'loss', struct(), 'combined_gap', struct(), ...
            'combined_mer', struct(), 'tol_deg', struct()); %#ok<AGROW>
        idx = numel(tolerance);
    end
    key = TOL_KEYS{hit, 2};
    if numel(e.points) < combined_row                  % heavy loadings ran on fewer points
        tolerance(idx).loss.(key) = [];
        continue
    end
    tolerance(idx).loss.(key) = round(arrayfun(@(p) p.loss.p50, e.points(phase_rows)).', 2);
    tolerance(idx).combined_gap.(key) = round(e.points(combined_row).gap.p50, 2);
    tolerance(idx).combined_mer.(key) = round(e.points(combined_row).mer_p50, 1);
    tolerance(idx).tol_deg.(key) = e.tolerance.phase.median;      % 1e9 = not reached
end

% ── scheduler (point 4) ──
sched_json = fullfile(ofdm_folder, 'results', 'scheduler', 'scheduler.json');
sched = jsondecode(fileread(sched_json));
SCHED_METHODS = {'detect_and_null', 'dn'; 'frequency_aware_null', 'fix1'; ...
                 'max_sinr_l30', 'ms30'; 'max_sinr_rule', 'msrule'};
ARMS = {'every||', 'every'; 'flush|innovation|10', 'flush'};
scheduler = struct('array', {}, 'cell', {}, 'off', {}, 'track_same', {}, 'track_next', {}, ...
                   'never', {}, 'rec_med', {});
for e = sched.entries.'
    keys = {e.outputs.key};
    out = struct('array', e.array, 'cell', e.cell, 'off', e.off, 'track_same', struct(), ...
                 'track_next', struct(), 'never', struct(), 'rec_med', struct());
    for m = 1:size(SCHED_METHODS, 1)
        for r = 1:size(ARMS, 1)
            row = find(strcmp(keys, [SCHED_METHODS{m, 1}, '|', ARMS{r, 1}]), 1);
            if isempty(row)
                error('extract_review_data:Scheduler', 'Missing scheduler output %s|%s.', ...
                      SCHED_METHODS{m, 1}, ARMS{r, 1});
            end
            field = [SCHED_METHODS{m, 2}, '_', ARMS{r, 2}];
            out.track_same.(field) = round(100 * e.same.track(row), 1);    % percent
            out.track_next.(field) = round(100 * e.next.track(row), 1);
            out.never.(field)      = round(e.same.never_pct(row), 1);
            out.rec_med.(field)    = e.same.rec_med(row);
        end
    end
    scheduler(end + 1) = out; %#ok<AGROW>
end

data = struct('steady', steady, 'onset', onset, 'tolerance', tolerance, 'scheduler', scheduler, ...
    'sources', struct('steady', 'preamble_pilot/results/preamble_pilot.json + agnostic_pilot/results/agnostic_pilot.json', ...
                      'onset', 'preamble_pilot, agnostic_pilot and loading_window results/onset/*.mat', ...
                      'tolerance', 'results/pattern_noise.json', ...
                      'scheduler', 'results/scheduler/scheduler.json'), ...
    'created', datestr(now, 31)); %#ok<DATST,TNOW1>
end

% ────────────────────────── HELPERS ───────────────────────────────

function [same, next] = column_of(name, pilot_methods, run, e3_methods, e3_run, agn_methods, agn_run)
% One method's MER series from the preamble pilot's run, the agnostic pilot's
% run, or E3's run, whichever holds the column.
col = find(strcmp(pilot_methods, name), 1);
if ~isempty(col)
    same = double(run.mer_same(:, col));
    next = double(run.mer_next(:, col));
    return
end
col = find(strcmp(agn_methods(1:end - 1), name), 1);      % last column is the oracle
if ~isempty(col)
    same = double(agn_run.mer_same(:, col));
    next = double(agn_run.mer_next(:, col));
    return
end
col = find(strcmp(e3_methods, name), 1);
if isempty(col)
    error('extract_review_data:Column', 'Method %s is in neither pilot nor E3.', name);
end
same = double(e3_run.mer_same(:, col));
next = double(e3_run.mer_next(:, col));
end

function name = hardware_name(has_error)
if has_error
    name = 'combined';
else
    name = 'clean';
end
end
