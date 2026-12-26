function words = power_reference(source)
% ══════════════════════════════════════════════════════════════════
% POWER_REFERENCE
% What the SNR and JNR refer to (power.reference), in the words the app, the
% plots and the exports share.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   words = POWER_REFERENCE(source)
%
%   'port'      : what one element port receives, averaged over the elements.
%                 The same for every array, so the element gain is divided out:
%                 for comparing algorithms.
%   'isotropic' : what a lossless isotropic antenna (0 dBi) would receive at
%                 the array's place. Every array stands in the same incoming
%                 signal and adds its own gain: for comparing arrays.
%   link_powers holds the formulas.
%
%   Inputs:
%       source : 'port' | 'isotropic', or a validated configuration. A
%                configuration kept in a result saved before the setting
%                existed has no power.reference: its levels were per port, the
%                only meaning there was. (A configuration FILE without the key
%                is an error: validate_config.)
%
%   Outputs:
%       words : struct with fields name ('port' | 'isotropic'), is_isotropic,
%               where ('per port' | 'at an isotropic antenna'), short (for a
%               label: 'per port' | 'isotropic'), snr_column, jnr_column (a
%               CSV's column names), purpose (what the choice is for).

if isstruct(source)
    if isfield(source.power, 'reference')
        name = source.power.reference;
    else
        name = 'port';
    end
else
    name = source;
end
switch name
    case 'port'
        words = struct('name', name, 'is_isotropic', false, 'where', 'per port', 'short', 'per port', ...
            'snr_column', 'snr_port_db', 'jnr_column', 'jnr_port_db', 'purpose', ...
            ['To compare ALGORITHMS, not arrays. SNR and JNR are what one element port receives (the mean over ' ...
             'the elements), the same for every array and direction: element gain is divided out, so an array ' ...
             'with weak elements is given a stronger signal.']);
    case 'isotropic'
        words = struct('name', name, 'is_isotropic', true, 'where', 'at an isotropic antenna', ...
            'short', 'isotropic', 'snr_column', 'snr_isotropic_db', 'jnr_column', 'jnr_isotropic_db', 'purpose', ...
            ['To compare ARRAYS. Every array stands in the same incoming signal and jammer: SNR and JNR are what ' ...
             'a 0 dBi antenna would receive there, and each array adds its own element gain. Assumes the same ' ...
             'receiver noise at every port, stronger than the noise from outside.']);
    otherwise
        error('power_reference:Name', 'power.reference must be ''port'' or ''isotropic'', not ''%s''.', name);
end
end
