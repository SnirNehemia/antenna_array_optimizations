function range_bound()
% Floor for any rule that sees only the quoted top of a 10 dB SNR range: per
% surface and per quoted value, the single L that minimises the worst regret
% over the actual SNRs (top - 0/5/10) and all JNRs. Also the old L_rule_top.
lw = 'D:\python\anetnna_array_optimizations\MATLAB\anti-jammer-OFDM\loading_window\results';
e1 = load(fullfile(lw, 'loading_window.mat')); e1 = e1.summary;
e2 = load(fullfile(lw, 'loading_ofdm.mat'));   e2 = e2.summary;
fprintf('snr grid E1: %s | E2: %s\n', mat2str(e1.design.snr_port_db), mat2str(e2.design.snr_port_db));
r = load(fullfile(lw, 'loading_rules.mat')); r = r.rules;
k = find(strcmp({r.candidates.name}, 'L_rule_top'));
fprintf('old L_rule_top: %s\n', r.candidates(k).setting);
st = {r.surfaces.study}; sc = [r.surfaces.scale];
for g = {{'E1', 0.5}, {'E1', 1}, {'E1', 2}, {'E2', 1}}
    sel = strcmp(st, g{1}{1}) & sc == g{1}{2};
    fprintf('  %s %gx: worst %.1f, median(max over arrays) %.1f\n', g{1}{1}, g{1}{2}, ...
        max(r.worst_regret_db(k, sel, end)), max(r.median_regret_db(k, sel, end)));
end
for study = {'E1', 'E2'}
    e = e1; if strcmp(study{1}, 'E2'), e = e2; end
    for a = 1:numel(e.arrays)
        if strcmp(study{1}, 'E1'), lv = e.arrays{a}.levels; cur = {lv.median_max_sinr}; scl = [lv.scale];
        else, lv = e.arrays{a}.hardware; cur = {lv.median_loading}; scl = [lv.scale]; end
        for q = 1:numel(lv)
            if scl(q) ~= 1, continue, end
            loading = cur{q}; best = min(loading, [], 3);
            snr = e.design.snr_port_db; lf = log10(e.design.loading_factors);
            xs = linspace(lf(1), lf(end), 121);
            worst_all = [];
            for v = unique(snr)
                rows = find(ismember(snr, v - [0 5 10]));
                wl = zeros(size(xs));
                for xi = 1:numel(xs)
                    reg = [];
                    for si = rows
                        loss = interp1(lf, squeeze(loading(si, :, :)).', xs(xi)).';
                        reg = [reg; loss(:) - best(si, :).']; %#ok<AGROW>
                    end
                    wl(xi) = max(reg(~isnan(reg)));
                end
                worst_all(end + 1) = min(wl); %#ok<AGROW>
            end
            fprintf('%s 1x %-24s floor worst regret %.1f dB (per quoted SNR %s)\n', study{1}, ...
                e.arrays{a}.name, max(worst_all), mat2str(round(worst_all, 1)));
        end
    end
end
end
