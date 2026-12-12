function range_probe()
% Top-of-range offset for the rule c = eps_array + m: the deployment quotes the
% TOP of a 10 dB SNR range, the actual SNR is top - 0/5/10 dB (as
% analyze_loading_rules' L_rule_top). Scores margins m; reports max over
% arrays of the median / worst regret, per group.
lw = 'D:\python\anetnna_array_optimizations\MATLAB\anti-jammer-OFDM\loading_window\results';
e1 = load(fullfile(lw, 'loading_window.mat')); e1 = e1.summary;
e2 = load(fullfile(lw, 'loading_ofdm.mat'));   e2 = e2.summary;
names = {'irregular_array_4', 'patchs_with_monopoles', 'irregular_array_3', 'spacing0.6', ...
         'spacing0.6_disturbed3', 'Monopoles', 'ManyDipoles'};
eps2_1x = [-23.5, -29.6, -25.0, -25.1, -25.0, -24.6, -24.6];
S = struct('study', {}, 'array', {}, 'n_el', {}, 'scale', {}, 'snr_db', {}, 'loads', {}, 'loading', {}, 'best', {});
for a = 1:numel(e1.arrays)
    for lv = e1.arrays{a}.levels
        S(end + 1) = surf('E1', e1.arrays{a}, lv.scale, e1.design, lv.median_max_sinr); %#ok<AGROW>
    end
end
for a = 1:numel(e2.arrays)
    for hw = e2.arrays{a}.hardware
        S(end + 1) = surf('E2', e2.arrays{a}, hw.scale, e2.design, hw.median_loading); %#ok<AGROW>
    end
end
groups = {'E1', 0.5; 'E1', 1; 'E1', 2; 'E2', 1};
for spec = {{'exact SNR', 0}, {'top of 10 dB range', [0 5 10]}}
    deltas = spec{1}{2};
    fprintf('\n--- %s ---\n%-14s', spec{1}{1}, 'margin m');
    for g = 1:size(groups, 1), fprintf('%16s', sprintf('%s %gx', groups{g, :})); end
    fprintf('\n');
    for m = -10:1:3
        fprintf('c = eps %+3d   ', m);
        for g = 1:size(groups, 1)
            set = find(strcmp({S.study}, groups{g, 1}) & [S.scale] == groups{g, 2});
            md = zeros(size(set)); wr = md;
            for i = 1:numel(set)
                c = epsdb(S(set(i)), names, eps2_1x) + m;
                [md(i), wr(i)] = score(S(set(i)), c, deltas);
            end
            fprintf('%16s', sprintf('%.1f / %.1f', max(md), max(wr)));
        end
        fprintf('\n');
    end
end
end

function c = epsdb(s, names, eps2_1x)
c = eps2_1x(strcmp(names, s.array)) / 2 + 10 * log10(max(s.scale, eps));
end

function s = surf(study, entry, scale, design, loading)
s = struct('study', study, 'array', entry.name, 'n_el', entry.n_el, 'scale', scale, ...
    'snr_db', design.snr_port_db, 'loads', design.loading_factors, 'loading', loading, ...
    'best', min(loading, [], 3));
end

function [md, wr] = score(s, c_db, deltas)
% nominal (quoted) SNR = actual + delta
r = [];
for d = deltas
    for si = 1:numel(s.snr_db)
        L = 10 ^ ((c_db + 10 * log10(s.n_el) + s.snr_db(si) + d) / 10);
        curves = squeeze(s.loading(si, :, :));
        x = min(max(log10(L), log10(s.loads(1))), log10(s.loads(end)));
        loss = interp1(log10(s.loads), curves.', x).';
        r = [r; loss(:) - s.best(si, :).']; %#ok<AGROW>
    end
end
r = r(~isnan(r));
md = median(r); wr = max(r);
end
