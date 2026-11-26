function rule_probe()
% Score c = eps_array + margin (eps from the hardware model, per array) against
% the delivered c = -12.5 dB, on E1 (all levels) and E2, as analyze_loading_rules.
lw = 'D:\python\anetnna_array_optimizations\MATLAB\anti-jammer-OFDM\loading_window\results';
e1 = load(fullfile(lw, 'loading_window.mat')); e1 = e1.summary;
e2 = load(fullfile(lw, 'loading_ofdm.mat'));   e2 = e2.summary;
% eps^2 at 1x, median over E1 pairs and builds (leak_probe). Units: dB.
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
variants = {'c = -12.5 dB (delivered)', @(s) -12.5;
            'c = eps',                   @(s) epsdb(s, names, eps2_1x);
            'c = eps + 1.5 dB',          @(s) epsdb(s, names, eps2_1x) + 1.5;
            'c = eps + 3 dB (1 dB self-cancellation)', @(s) epsdb(s, names, eps2_1x) + 3;
            'c = eps + 4.5 dB',          @(s) epsdb(s, names, eps2_1x) + 4.5};
groups = {'E1', 0.5; 'E1', 1; 'E1', 2; 'E2', 1};
fprintf('%-42s', '');
for g = 1:size(groups, 1), fprintf('%16s', sprintf('%s %gx', groups{g, :})); end
fprintf('\n');
for v = 1:size(variants, 1)
    fprintf('%-42s', variants{v, 1});
    for g = 1:size(groups, 1)
        set = find(strcmp({S.study}, groups{g, 1}) & [S.scale] == groups{g, 2});
        md = zeros(size(set)); wr = md;
        for i = 1:numel(set)
            [md(i), wr(i)] = score(S(set(i)), variants{v, 2}(S(set(i))));
        end
        fprintf('%16s', sprintf('%.1f / %.1f', max(md), max(wr)));
    end
    fprintf('\n');
end
fprintf('\nper array, E1 1x and E2 1x worst regret (median):\n');
for v = 1:size(variants, 1)
    fprintf('%-42s', variants{v, 1});
    for k = 1:numel(names)
        for st = {'E1', 'E2'}
            i = find(strcmp({S.study}, st{1}) & strcmp({S.array}, names{k}) & [S.scale] == 1);
            if isempty(i), continue, end
            [m, w] = score(S(i), variants{v, 2}(S(i)));
            fprintf(' %s-%s %.1f(%.1f)', st{1}, names{k}(1:4), w, m);
        end
    end
    fprintf('\n');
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

function [md, wr] = score(s, c_db)
r = [];
for si = 1:numel(s.snr_db)
    L = 10 ^ ((c_db + 10 * log10(s.n_el) + s.snr_db(si)) / 10);
    curves = squeeze(s.loading(si, :, :));
    x = min(max(log10(L), log10(s.loads(1))), log10(s.loads(end)));
    loss = interp1(log10(s.loads), curves.', x).';
    r = [r; loss(:) - s.best(si, :).']; %#ok<AGROW>
end
r = r(~isnan(r));
md = median(r); wr = max(r);
end
