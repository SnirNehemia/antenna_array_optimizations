function [loading, detail] = bench_loading(cfg, model, profile, snr_top_db)
% ══════════════════════════════════════════════════════════════════
% BENCH_LOADING
% The diagonal loading max SINR uses (and gap MVDR's per-packet check),
% from the configuration: a stated value, or the loading rule.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   [loading, detail] = BENCH_LOADING(cfg, model, profile, snr_top_db)
%
%   source 'value' : cfg.loading.value.
%   source 'rule'  : loading_rule with the ASSUMED errors (the calculator's,
%                    not necessarily the simulated hardware's), the element
%                    spread toward the signal, and snr_top_db: the configured
%                    SNR top, or a sweep cell's own SNR when the sweep's
%                    loading is 'rule'.
%
%   THE RULE NEEDS THE SNR AT THE PORT, since the loading is set against what
%   the receiver measures. With the levels at an isotropic antenna
%   (power.reference), the port SNR is higher by the mean element gain toward
%   the signal, and the rule is given that. So an array with more gain gets
%   more loading, as it needs: its signal is stronger at the ports.
%
%   Inputs:
%       cfg        : struct from validate_config.
%       model      : struct from array_load.
%       profile    : array_profile at the signal direction.
%       snr_top_db : the SNR the rule is evaluated at, as power.reference
%                    refers it. Units: dB.
%
%   Outputs:
%       loading : L. Units: noise floor.
%       detail  : struct with fields source, eps2 (NaN for a value),
%                 snr_top_db (as given), snr_top_port_db (at the port, what the
%                 rule used), element_spread.

snr_top_port_db = snr_top_db;
if power_reference(cfg).is_isotropic
    snr_top_port_db = snr_top_db + profile.element_gain_dbi;
end
if strcmp(cfg.loading.source, 'value')
    loading = cfg.loading.value;
    eps2 = NaN;
else
    [loading, eps2] = loading_rule(model.n_elements, profile.element_spread, cfg.loading.assumed, ...
                                   snr_top_port_db);
    if ~(loading > 0)
        error('bench_loading:Zero', ['The loading rule gives L = 0: no calibration error is assumed ' ...
              '(methods.max_sinr_loading.assumed), so the rule has nothing to scale. Max SINR needs ' ...
              'a positive loading: assume the units'' errors, or set the loading as a value.']);
    end
end
detail = struct('source', cfg.loading.source, 'eps2', eps2, 'snr_top_db', snr_top_db, ...
                'snr_top_port_db', snr_top_port_db, ...
                'element_spread', profile.element_spread);
end
