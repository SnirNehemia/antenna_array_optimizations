function warnings = gain_warnings(cfg, model)
% ══════════════════════════════════════════════════════════════════
% GAIN_WARNINGS
% Warn when the SNR and JNR lean on an element gain that was assumed, not
% exported.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   warnings = GAIN_WARNINGS(cfg, model)
%
%   A V/m export (.txt) does not record the power CST fed each port, so its
%   gain assumes CST's default (load_element_patterns). Per port, a wrong
%   assumption cancels: every level is set at the port. With the levels at an
%   isotropic antenna it does not: it moves this array's SNR and JNR dB for dB.
%
%   Inputs:
%       cfg   : struct from validate_config.
%       model : struct from array_load.
%
%   Outputs:
%       warnings : {cell} of text, empty when nothing is assumed or it cancels.

warnings = {};
if model.power_is_assumed && power_reference(cfg).is_isotropic
    warnings = {sprintf(['%s: its element gain assumes CST''s default input power (0.5 W), which a V/m export does ' ...
        'not record. With the SNR and JNR at an isotropic antenna, a different power moves this array''s levels ' ...
        'dB for dB. Export .ffs files to be sure.'], model.name)};
end
end
