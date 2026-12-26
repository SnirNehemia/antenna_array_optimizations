function export_csv(result, file_path)
% ══════════════════════════════════════════════════════════════════
% EXPORT_CSV
% A single run (one row per packet) or a sweep (one row per cell) as CSV,
% units in the column names.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   EXPORT_CSV(result, file_path)
%
%   SINGLE RUN (bench_single): per run and packet: run, seed, build_seed,
%   packet, end_us, scored (0 = settle), jammed_share, gap_jammed_share; per
%   column (each method, oracle, plain) <name>_mer_db, <name>_sinr_db,
%   <name>_rate_mbps; nojam_mer_db, nojam_sinr_db; for gap MVDR its
%   per-packet check (gap_mvdr_f1_ratio_db, gap_mvdr_on_max_sinr) and
%   gap_mvdr_suspicious.
%   SWEEP (bench_sweep): per array x SNR x JNR: n_runs, the no-jammer
%   reference, the loading per pair, gap MVDR's share of packets on max
%   SINR, and per column the medians over runs (MER, SINR, the gaps to the
%   oracle and to no jammer, the p90 gap to the oracle, both rates). The SNR
%   and JNR columns are named for what the levels refer to (power.reference):
%   snr_port_db, jnr_port_db, or snr_isotropic_db, jnr_isotropic_db.
%
%   JAMMER MAP (bench_jammer_map): per array x jammer direction: theta,
%   phi, the map's SNR and JNR and what they refer to (power_reference: port
%   or isotropic), the array's gain and mean element gains, the levels per
%   port they give, the direction's solid angle, the angle to the signal, the
%   guard and mirror flags, n_runs, the no-jammer MER, max SINR's loading, and per column the
%   medians over the builds (MER, SINR, the gaps to the oracle and to no
%   jammer, the rate).
%
%   Inputs:
%       result    : struct from bench_single, bench_sweep or bench_jammer_map.
%       file_path : the .csv to write.

file = fopen(file_path, 'w');
if file < 0
    error('export_csv:Open', 'Cannot write %s.', file_path);
end
closer = onCleanup(@() fclose(file));
if isfield(result, 'weights_sr')
    write_map(file, result);
elseif isfield(result, 'engine')
    write_sweep(file, result);
else
    write_single(file, result);
end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function write_single(file, r)
names = r.methods;
header = {'run', 'seed', 'build_seed', 'packet', 'end_us', 'scored', 'jammed_share', 'gap_jammed_share'};
for c = 1:numel(names)
    header = [header, strcat(names{c}, {'_mer_db', '_sinr_db', '_rate_mbps'})]; %#ok<AGROW>
end
header = [header, {'nojam_mer_db', 'nojam_sinr_db'}];
has_gap = ~isempty(r.info);
if has_gap
    header = [header, {'gap_mvdr_f1_ratio_db', 'gap_mvdr_on_max_sinr', 'gap_mvdr_suspicious'}];
end
% The weights as each element is set (element_weights): dB from the strongest, deg from element 1.
[amplitude, phase] = element_weights(cat(3, r.weights, permute(r.oracle_weights, [1, 2, 4, 3])));
n_el = size(amplitude, 1);
for c = 1:size(amplitude, 3)
    for e = 1:n_el
        header = [header, strcat(names{c}, sprintf('_element%d', e), {'_amplitude_db', '_phase_deg'})]; %#ok<AGROW>
    end
end
fprintf(file, '%s\n', strjoin(header, ','));
[n_runs, n_steps, n_c] = size(r.mer_db);
for k = 1:n_runs
    build = NaN;
    if ~isempty(r.build_seeds)
        build = r.build_seeds(k);
    end
    for t = 1:n_steps
        row = [k, r.seeds(k), build, t, r.packet_end_us(t), r.scored(t), r.jammed_share(k, t), ...
               r.gap_jammed_share(k, t)];
        for c = 1:n_c
            row = [row, r.mer_db(k, t, c), r.sinr_db(k, t, c), r.rate_mbps(k, t, c)]; %#ok<AGROW>
        end
        row = [row, r.nojam_mer_db(k), r.nojam_sinr_db(k)]; %#ok<AGROW>
        if has_gap
            row = [row, r.info(k).f1_ratio_db(t), r.info(k).f1_switched(t), r.info(k).suspicious(t)]; %#ok<AGROW>
        end
        settings = [reshape(amplitude(:, t, :, k), 1, []); reshape(phase(:, t, :, k), 1, [])];
        row = [row, settings(:).']; %#ok<AGROW>
        fprintf(file, '%s\n', strjoin(arrayfun(@number, row, 'UniformOutput', false), ','));
    end
end
end

function write_sweep(file, s)
FIELDS = {'mer_db', 'mer_db'; 'sinr_db', 'sinr_db'; 'gap_oracle_mer', 'gap_oracle_mer_db'; ...
          'gap_oracle_mer_p90', 'gap_oracle_mer_p90_db'; 'gap_nojam_mer', 'gap_nojam_mer_db'; ...
          'gap_oracle_sinr', 'gap_oracle_sinr_db'; 'gap_nojam_sinr', 'gap_nojam_sinr_db'; ...
          'rate_mean', 'rate_mean_mbps'; 'rate_median_mer', 'rate_median_mer_mbps'};
n_pairs = size(s.pairs, 1);
words = power_reference(s.config);
for a = 1:numel(s.arrays)
    A = s.arrays(a);
    header = {'engine', 'array', words.snr_column, words.jnr_column, 'n_runs', 'nojam_mer_db', 'nojam_sinr_db', ...
              'gap_mvdr_on_max_sinr_share'};
    header = [header, arrayfun(@(p) sprintf('loading_pair%d', p), 1:n_pairs, 'UniformOutput', false)]; %#ok<AGROW>
    for c = 1:numel(A.methods)
        header = [header, strcat(A.methods{c}, '_', FIELDS(:, 2).')]; %#ok<AGROW>
    end
    if a == 1
        fprintf(file, '%s\n', strjoin(header, ','));
    end
    for i = 1:numel(s.snr_port_db)
        for j = 1:numel(s.jnr_port_db)
            row = [s.snr_port_db(i), s.jnr_port_db(j), A.n_runs(i, j), A.nojam_mer_db(i, j), ...
                   A.nojam_sinr_db(i, j), A.switched_share(i, j), A.loading(i, :)];
            for c = 1:numel(A.methods)
                for f = 1:size(FIELDS, 1)
                    row = [row, A.(FIELDS{f, 1})(i, j, c)]; %#ok<AGROW>
                end
            end
            fprintf(file, '%s,%s,%s\n', s.engine, A.name, ...
                    strjoin(arrayfun(@number, row, 'UniformOutput', false), ','));
        end
    end
end
end

function write_map(file, m)
FIELDS = {'mer_db', 'mer_db'; 'sinr_db', 'sinr_db'; 'gap_oracle_mer', 'gap_oracle_mer_db'; ...
          'gap_nojam_mer', 'gap_nojam_mer_db'; 'gap_oracle_sinr', 'gap_oracle_sinr_db'; ...
          'gap_nojam_sinr', 'gap_nojam_sinr_db'; 'rate_mean', 'rate_mbps'};
[PHI, THETA] = meshgrid(m.phi_deg, m.theta_deg);
for a = 1:numel(m.arrays)
    A = m.arrays(a);
    if isempty(A.methods)                               % cancelled before any direction
        continue
    end
    header = {'engine', 'array', 'power_reference', 'snr_db', 'jnr_db', 'array_gain_dbi', 'signal_gain_dbi', ...
              'jammer_gain_dbi', ...
              'snr_port_db', 'jnr_port_db', 'signal_theta_deg', 'signal_phi_deg', ...
              'jammer_theta_deg', 'jammer_phi_deg', 'solid_angle_sr', 'angle_to_signal_deg', 'in_guard', ...
              'near_mirror', 'n_runs', 'nojam_mer_db', 'nojam_sinr_db', 'loading'};
    for c = 1:numel(A.methods)
        header = [header, strcat(A.methods{c}, '_', FIELDS(:, 2).')]; %#ok<AGROW>
    end
    if a == 1
        fprintf(file, '%s\n', strjoin(header, ','));
    end
    for d = 1:numel(THETA)
        row = [m.snr_db, m.jnr_db, A.array_gain_dbi, A.signal_gain_dbi, A.jammer_gain_dbi(d), A.snr_port_db, A.jnr_port_db(d), ...
               m.signal_deg, THETA(d), PHI(d), m.weights_sr(d), ...
               m.angle_to_signal_deg(d), A.in_guard(d), A.near_mirror(d), A.n_runs(d), A.nojam_mer_db(d), ...
               A.nojam_sinr_db(d), A.loading];
        [i, j] = ind2sub(size(THETA), d);
        for c = 1:numel(A.methods)
            for f = 1:size(FIELDS, 1)
                row = [row, A.(FIELDS{f, 1})(i, j, c)]; %#ok<AGROW>
            end
        end
        fprintf(file, '%s,%s,%s,%s\n', m.engine, A.name, m.power_reference, ...
                strjoin(arrayfun(@number, row, 'UniformOutput', false), ','));
    end
end
end

function text = number(x)
if isnan(x)
    text = '';
elseif x == round(x) && abs(x) < 1e15
    text = sprintf('%d', x);
else
    text = sprintf('%.6g', x);
end
end
