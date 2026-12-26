function text = missing_key_text(key)
% ══════════════════════════════════════════════════════════════════
% MISSING_KEY_TEXT
% The error for a configuration key that is missing, with what to write for
% the keys that files saved by an earlier version do not have.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   text = MISSING_KEY_TEXT(key)
%
%   Inputs:
%       key : the key's dotted path ('power.reference').
%
%   Outputs:
%       text : the message.

HINTS = {'power.reference', ['A file saved before this setting: add the line "reference: port" under "power:" to ' ...
                             'keep the single-run and sweep results it gave.']; ...
         'jammer_map.snr_db', 'A file saved before 25 December 2026: rename its snr_port_db under "jammer_map:".'; ...
         'jammer_map.jnr_db', 'A file saved before 25 December 2026: rename its jnr_port_db under "jammer_map:".'};
hint = 'See bench_config.yaml for its meaning.';
known = strcmp(HINTS(:, 1), key);
if any(known)
    hint = HINTS{known, 2};
end
text = sprintf('Config key ''%s'' is missing. Every key is required. %s', key, hint);
end
