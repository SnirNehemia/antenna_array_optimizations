function [cfg, warnings, raw] = case_config(config_path, overrides)
% ══════════════════════════════════════════════════════════════════
% CASE_CONFIG
% A test case's configuration: an example config with some keys changed,
% validated as a user's would be.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (tests)
% ══════════════════════════════════════════════════════════════════
%
%   [cfg, warnings, raw] = CASE_CONFIG(config_path, overrides)
%
%   Inputs:
%       config_path : a YAML config (an example's).
%       overrides   : {key, value, key, value, ...}, keys as dotted paths
%                     of the YAML ('jammer.period_us', 'power.snr_port_db').
%
%   Outputs:
%       cfg, warnings : from validate_config.
%       raw           : the edited config as read_config returns it.

raw = read_config(config_path);
for k = 1:2:numel(overrides)
    raw = set_key(raw, strsplit(overrides{k}, '.'), overrides{k + 1});
end
[cfg, warnings] = validate_config(raw, fileparts(config_path));
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function s = set_key(s, path, value)
if ~isfield(s, path{1})
    error('case_config:Key', 'The config has no key ''%s''.', path{1});
end
if numel(path) == 1
    s.(path{1}) = value;
else
    s.(path{1}) = set_key(s.(path{1}), path(2:end), value);
end
end
