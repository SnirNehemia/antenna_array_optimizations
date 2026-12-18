function config = read_config(config_path)
% ══════════════════════════════════════════════════════════════════
% READ_CONFIG
% Read the bench's YAML configuration file into a struct (base MATLAB, no
% YAML toolbox). Checking it is validate_config's job.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench
% ══════════════════════════════════════════════════════════════════
%
%   config = READ_CONFIG(config_path)
%
%   THE SUBSET READ (all bench_config.yaml uses):
%     - "key: value" scalars: integers, floats (1.0e-6), true / false,
%       null / ~ (-> []), quoted or unquoted strings;
%     - inline lists [a, b] (numbers -> row vector, else a cell);
%     - inline maps {a: 1, b: 2} (-> struct);
%     - nested mappings by indentation;
%     - block sequences "- ": of mappings (-> cell of structs) or of
%       scalars / inline lists (-> cell of values);
%     - "#" comments (outside quotes) and blank lines.
%
%   Inputs:
%       config_path : path to the YAML file.
%
%   Outputs:
%       config : struct mirroring the file's mapping.

if ~isfile(config_path)
    error('read_config:NoFile', 'Configuration file not found: %s', config_path);
end
raw_lines = regexp(fileread(config_path), '\r\n|\r|\n', 'split');
content = {};
indent = [];
for i = 1:numel(raw_lines)
    line = strip_comment(raw_lines{i});
    if isempty(strtrim(line))
        continue;
    end
    if contains(line, sprintf('\t'))
        error('read_config:Tab', '%s, line %d: use spaces, not tabs, for indentation.', config_path, i);
    end
    content{end + 1, 1} = strtrim(line); %#ok<AGROW>
    indent(end + 1, 1) = numel(regexp(line, '^ *', 'match', 'once')); %#ok<AGROW>
end
n = numel(content);
position = 1;                          % [MATLAB] shared cursor of the nested parsers
if n == 0
    error('read_config:Empty', 'The configuration file %s is empty.', config_path);
end
config = parse_node();
if position <= n
    error('read_config:Indent', '%s: unexpected indentation at "%s".', config_path, content{position});
end

    function value = parse_node()
        if is_dash(content{position})
            value = parse_sequence(indent(position));
        else
            value = parse_mapping(indent(position));
        end
    end

    function map = parse_mapping(base)
        map = struct();
        while position <= n && indent(position) == base && ~is_dash(content{position})
            line = content{position};
            colon = find(line == ':', 1, 'first');
            if isempty(colon)
                error('read_config:Syntax', '%s: expected "key: value", got "%s".', config_path, line);
            end
            key = strtrim(line(1:colon - 1));
            rest = strtrim(line(colon + 1:end));
            if ~isvarname(key)
                error('read_config:Key', '%s: "%s" is not a valid key.', config_path, key);
            end
            if isfield(map, key)
                error('read_config:Duplicate', '%s: the key "%s" appears twice.', config_path, key);
            end
            position = position + 1;
            if isempty(rest)
                if position <= n && indent(position) > base
                    map.(key) = parse_node();
                else
                    map.(key) = [];
                end
            else
                map.(key) = parse_scalar(rest);
            end
        end
    end

    function sequence = parse_sequence(base)
        sequence = {};
        while position <= n && indent(position) == base && is_dash(content{position})
            item = strtrim(content{position}(2:end));
            if is_scalar_item(item)
                sequence{end + 1, 1} = parse_scalar(item); %#ok<AGROW>
                position = position + 1;
            else
                % "- key: value" becomes a mapping line two deeper, parsed with
                % its continuation lines as one node.
                content{position} = item;
                indent(position) = base + 2;
                sequence{end + 1, 1} = parse_node(); %#ok<AGROW>
            end
        end
    end
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function yes = is_dash(text)
yes = strcmp(text, '-') || (numel(text) >= 2 && strcmp(text(1:2), '- '));
end

function yes = is_scalar_item(text)
% A sequence item that is a value, not "key: value".
yes = isempty(text) || any(text(1) == '[{"''') || isempty(regexp(text, '^[A-Za-z_]\w*\s*:', 'once'));
end

function out = strip_comment(line)
% Remove a # comment, ignoring # inside quotes.
in_single = false;
in_double = false;
out = line;
for i = 1:numel(line)
    c = line(i);
    if c == '''' && ~in_double
        in_single = ~in_single;
    elseif c == '"' && ~in_single
        in_double = ~in_double;
    elseif c == '#' && ~in_single && ~in_double
        out = line(1:i - 1);
        return;
    end
end
end

function value = parse_scalar(text)
% A YAML scalar, inline list or inline map from its text.
text = strtrim(text);
if isempty(text) || strcmp(text, 'null') || strcmp(text, '~')
    value = [];
    return;
end
if startsWith(text, '[') && endsWith(text, ']')
    parts = split_top_level(text(2:end - 1));
    if isempty(parts)
        value = [];
        return;
    end
    values = cell(1, numel(parts));
    all_numeric = true;
    for i = 1:numel(parts)
        values{i} = parse_scalar(parts{i});
        all_numeric = all_numeric && isnumeric(values{i}) && isscalar(values{i});
    end
    if all_numeric
        value = cell2mat(values);
    else
        value = values;
    end
    return;
end
if startsWith(text, '{') && endsWith(text, '}')
    value = struct();
    for part = split_top_level(text(2:end - 1))
        colon = find(part{1} == ':', 1, 'first');
        key = strtrim(part{1}(1:max(colon - 1, 0)));
        if isempty(colon) || ~isvarname(key)
            error('read_config:Syntax', 'Bad inline map entry "%s" in "%s".', part{1}, text);
        end
        value.(key) = parse_scalar(part{1}(colon + 1:end));
    end
    return;
end
if numel(text) >= 2 && ((text(1) == '"' && text(end) == '"') || (text(1) == '''' && text(end) == ''''))
    value = text(2:end - 1);
    return;
end
if strcmp(text, 'true')
    value = true;
    return;
end
if strcmp(text, 'false')
    value = false;
    return;
end
number = str2double(text);
if ~isnan(number)
    value = number;
    return;
end
value = text;
end

function parts = split_top_level(text)
% Split on commas that are not inside brackets, braces or quotes.
parts = {};
depth = 0;
quote = '';
start = 1;
for i = 1:numel(text)
    c = text(i);
    if ~isempty(quote)
        if c == quote
            quote = '';
        end
    elseif c == '"' || c == ''''
        quote = c;
    elseif c == '[' || c == '{'
        depth = depth + 1;
    elseif c == ']' || c == '}'
        depth = depth - 1;
    elseif c == ',' && depth == 0
        parts{end + 1} = strtrim(text(start:i - 1)); %#ok<AGROW>
        start = i + 1;
    end
end
last = strtrim(text(start:end));
if ~isempty(last) || ~isempty(parts)
    parts{end + 1} = last;
end
end
