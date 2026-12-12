function range_where()
% Rule c = eps + m with a quoted top: worst regret per quoted SNR (E1 1x),
% split into complete triples (quoted <= 30: actual top-0/5/10 all on the
% grid) and the grid edge (quoted 35/40, only actual 30/25 present).
lw = 'D:\python\anetnna_array_optimizations\MATLAB\anti-jammer-OFDM\loading_window\results';
e1 = load(fullfile(lw, 'loading_window.mat')); e1 = e1.summary;
e2 = load(fullfile(lw, 'loading_ofdm.mat'));   e2 = e2.summary;
names = {'irregular_array_4', 'patchs_with_monopoles', 'irregular_array_3', 'spacing0.6', ...
         'spacing0.6_disturbed3', 'Monopoles', 'ManyDipoles'};
eps2_1x = [-23.5, -29.6, -25.0, -25.1, -25.0, -24.6, -24.6];
for study = {'E1', 'E2'}
  e = e1; if strcmp(study{1}, 'E2'), e = e2; end
  snr = e.design.snr_port_db; lf = log10(e.design.loading_factors);
  fprintf('\n%s 1x, worst regret over arrays per quoted SNR %s (complete triples only):\n', study{1}, mat2str(snr));
  for m = -7:1:0
    W = []; M = [];
    for a = 1:numel(e.arrays)
      if strcmp(study{1}, 'E1'), lv = e.arrays{a}.levels; q = find([lv.scale] == 1); loading = lv(q).median_max_sinr;
      else, lv = e.arrays{a}.hardware; q = find([lv.scale] == 1); loading = lv(q).median_loading; end
      best = min(loading, [], 3); n = e.arrays{a}.n_el;
      c = eps2_1x(strcmp(names, e.arrays{a}.name)) / 2 + m;
      wq = nan(size(snr)); allr = [];
      for vi = 1:numel(snr)
        v = snr(vi); rows = find(ismember(snr, v - [0 5 10]));
        L = c + 10 * log10(n) + v;   % dB
        x = min(max(L / 10, lf(1)), lf(end));
        reg = [];
        for si = rows
          loss = interp1(lf, squeeze(loading(si, :, :)).', x).';
          reg = [reg; loss(:) - best(si, :).']; %#ok<AGROW>
        end
        reg = reg(~isnan(reg)); wq(vi) = max(reg); allr = [allr; reg]; %#ok<AGROW>
      end
      W(end + 1, :) = wq; M(end + 1) = median(allr); %#ok<AGROW>
    end
    fprintf('m %+d: median %.1f worst %.1f | per quoted %s\n', m, max(M), max(W(:)), mat2str(round(max(W, [], 1), 1)));
  end
end
end
