function sp = read_touchstone(filepath, freq_unit_override)
% READ_TOUCHSTONE  Read an N-port Touchstone v1 S-parameter file (.sNp).
%
%   sp = READ_TOUCHSTONE(filepath)
%   sp = READ_TOUCHSTONE(filepath, freq_unit_override)
%
%   Written by hand because the project allows only the Optimization Toolbox
%   (RF Toolbox's sparameters() is not available).
%
%   FILE LAYOUT (Touchstone 1.x):
%     ! comment lines (anywhere; also after data on a line)
%     # <unit> <parameter> <format> R <Z0>      option line
%         unit      : Hz | kHz | MHz | GHz            (spec default GHz)
%         parameter : S  (Y/Z/H/G are refused)        (spec default S)
%         format    : RI (re/im) | MA (mag/deg) | DB (dB/deg)   (spec default MA)
%         R <Z0>    : reference impedance, ohm        (spec default 50)
%     data records: frequency, then N^2 complex pairs.
%   For N >= 3 each matrix row starts on a new line and wraps at 4 pairs, so
%   lines carry 9, 8, ..., fields. A record starts on a line with an ODD number
%   of numbers (frequency + pairs); continuation lines carry an even count.
%   N is inferred from the record length (1 + 2 N^2), which also works for a
%   literal ".snp" extension, and is cross-checked against ".s<N>p".
%
%   PAIR ORDER: row-major (S11 S12 ... S1N S21 ...) for every N except N = 2,
%   where the standard order is S11 S21 S12 S22 (column-major).
%
%   PORT NUMBERS: CST writes "! ... | Ports: 1, 2, 3, 4, 24, ..." listing its
%   port numbers in file order. If present they are returned in port_ids;
%   otherwise port_ids = 1..N and port_ids_source = 'default'.
%
%   Inputs:
%       filepath           : path to the .sNp file.
%       freq_unit_override : optional 'Hz'|'kHz'|'MHz'|'GHz'. When given, it
%                            REPLACES the option-line unit (for exports whose
%                            header unit is wrong). [] or '' -> use the header.
%
%   Outputs:
%       sp : struct with fields
%           f_hz            (F x 1)      frequencies [Hz]
%           S               (N x N x F)  complex S-matrix per frequency
%           z0_ohm          scalar       reference impedance [ohm]
%           n_ports         scalar       N
%           port_ids        (N x 1)      port numbers in file order
%           port_ids_source 'comment' | 'default'
%           header_unit     unit written in the option line (or spec default)
%           unit_used       unit applied to f_hz
%           data_format     'RI' | 'MA' | 'DB'
%           filepath        char
%
%   Part of: Antenna Array Pattern Optimization Tool (tuner S-parameter work, WP4).

if nargin < 2
    freq_unit_override = [];
end

UNIT_SCALE = struct('HZ', 1, 'KHZ', 1e3, 'MHZ', 1e6, 'GHZ', 1e9);

text  = fileread(filepath);
lines = regexp(text, '\r\n|\r|\n', 'split');

header_unit = 'GHZ';  data_format = 'MA';  z0_ohm = 50;
option_seen = false;
port_ids    = [];
record_values = {};          % one numeric row vector per record
current       = [];
for i = 1:numel(lines)
    line = strtrim(lines{i});
    if isempty(line), continue; end
    if line(1) == '!'
        tok = regexp(line, 'Ports:\s*([\d\s,]+)$', 'tokens', 'once');
        if ~isempty(tok) && isempty(port_ids)
            port_ids = str2double(strsplit(strtrim(tok{1}), ','));
            port_ids = port_ids(:);
        end
        continue;
    end
    if line(1) == '['
        error('read_touchstone:Version2', ...
            ['%s uses Touchstone 2 keywords (%s). Only Touchstone 1.x files are ' ...
             'supported; export as Touchstone 1.1 from CST.'], filepath, strtok(line));
    end
    if line(1) == '#'
        if ~option_seen
            [header_unit, data_format, z0_ohm] = parse_option_line(line, filepath);
            option_seen = true;
        end
        continue;
    end
    bang = find(line == '!', 1);
    if ~isempty(bang)
        line = line(1:bang - 1);
    end
    values = sscanf(line, '%f').';
    if isempty(values), continue; end
    if mod(numel(values), 2) == 1          % odd count: frequency + pairs = new record
        if ~isempty(current)
            record_values{end + 1} = current; %#ok<AGROW>
        end
        current = values;
    else
        if isempty(current)
            error('read_touchstone:Layout', ...
                'Line %d of %s continues a record that never started.', i, filepath);
        end
        current = [current, values]; %#ok<AGROW>
    end
end
if ~isempty(current)
    record_values{end + 1} = current;
end
if isempty(record_values)
    error('read_touchstone:NoData', 'No data records in %s', filepath);
end

% ── Port count from the record length, cross-checked with the extension ──
record_length = numel(record_values{1});
n_ports = round(sqrt((record_length - 1) / 2));
if 1 + 2 * n_ports ^ 2 ~= record_length
    error('read_touchstone:Layout', ...
        'First record of %s has %d numbers; expected 1 + 2 N^2 for some N.', filepath, record_length);
end
lengths = cellfun(@numel, record_values);
bad = find(lengths ~= record_length, 1);
if ~isempty(bad)
    error('read_touchstone:Layout', ...
        'Record %d of %s has %d numbers; the first has %d (N = %d).', ...
        bad, filepath, lengths(bad), record_length, n_ports);
end
[~, ~, ext] = fileparts(filepath);
ext_tok = regexp(lower(ext), '^\.s(\d+)p$', 'tokens', 'once');
if ~isempty(ext_tok) && str2double(ext_tok{1}) ~= n_ports
    error('read_touchstone:PortCount', ...
        'Extension %s says %s ports but the records hold %d.', ext, ext_tok{1}, n_ports);
end
if isempty(port_ids)
    port_ids = (1:n_ports).';
    port_ids_source = 'default';
else
    port_ids_source = 'comment';
    if numel(port_ids) ~= n_ports || any(isnan(port_ids))
        error('read_touchstone:PortList', ...
            'The "Ports:" comment of %s lists %d port numbers, but the file has %d ports.', ...
            filepath, numel(port_ids), n_ports);
    end
end

% ── Frequencies ──
data = vertcat(record_values{:});           % (F x record_length)
if isempty(freq_unit_override)
    unit_used = header_unit;
else
    unit_used = upper(char(freq_unit_override));
    if ~isfield(UNIT_SCALE, unit_used)
        error('read_touchstone:BadUnit', ...
            'freq_unit_override ''%s'' is not one of Hz, kHz, MHz, GHz.', char(freq_unit_override));
    end
end
f_hz = data(:, 1) * UNIT_SCALE.(unit_used);
if any(diff(f_hz) <= 0)
    error('read_touchstone:Frequency', 'Frequencies in %s are not strictly increasing.', filepath);
end

% ── Pairs -> complex ──
first = data(:, 2:2:end);
second = data(:, 3:2:end);
switch data_format
    case 'RI'
        values = first + 1i * second;
    case 'MA'
        values = first .* exp(1i * deg2rad(second));
    case 'DB'
        values = 10 .^ (first / 20) .* exp(1i * deg2rad(second));
end

n_freq = size(data, 1);
S = zeros(n_ports, n_ports, n_freq);
for k = 1:n_freq
    block = reshape(values(k, :), n_ports, n_ports);   % fills column-major
    if n_ports == 2
        S(:, :, k) = block;          % file order S11 S21 S12 S22 is column-major
    else
        S(:, :, k) = block.';        % file order is row-major
    end
end

sp = struct();
sp.f_hz            = f_hz;
sp.S               = S;
sp.z0_ohm          = z0_ohm;
sp.n_ports         = n_ports;
sp.port_ids        = port_ids;
sp.port_ids_source = port_ids_source;
sp.header_unit     = header_unit;
sp.unit_used       = unit_used;
sp.data_format     = data_format;
sp.filepath        = char(filepath);
end


function [unit, data_format, z0_ohm] = parse_option_line(line, filepath)
% Parse "# <unit> <param> <format> R <z0>" (any order, case-insensitive).
unit = 'GHZ';  data_format = 'MA';  z0_ohm = 50;
tokens = strsplit(strtrim(upper(line(2:end))));
k = 1;
while k <= numel(tokens)
    t = tokens{k};
    switch t
        case {'HZ', 'KHZ', 'MHZ', 'GHZ'}
            unit = t;
        case {'RI', 'MA', 'DB'}
            data_format = t;
        case 'S'
            % S-parameters: the only kind supported.
        case {'Y', 'Z', 'H', 'G'}
            error('read_touchstone:Parameter', ...
                '%s holds %s-parameters; only S-parameters are supported.', filepath, t);
        case 'R'
            if k == numel(tokens)
                error('read_touchstone:Option', 'Option line of %s has R without a value.', filepath);
            end
            z0_ohm = str2double(tokens{k + 1});
            if ~(isfinite(z0_ohm) && z0_ohm > 0)
                error('read_touchstone:Option', 'Bad reference impedance ''%s'' in %s.', tokens{k + 1}, filepath);
            end
            k = k + 1;
        case ''
        otherwise
            error('read_touchstone:Option', 'Unknown token ''%s'' in the option line of %s.', t, filepath);
    end
    k = k + 1;
end
end
