function problems = layout_problems(root)
% ══════════════════════════════════════════════════════════════════
% LAYOUT_PROBLEMS
% Every visible component under a window or tab that is cut off, or
% whose text does not fit in the space it has.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (tests)
% ══════════════════════════════════════════════════════════════════
%
%   problems = LAYOUT_PROBLEMS(root)
%
%   root      a uifigure or a uitab, laid out on screen (drawnow first;
%             the window must be visible: a hidden window may lay out at
%             another size)
%   problems  cell of strings, one per problem, each naming the tab, the
%             section and the text concerned; {} when everything fits
%
%   What counts as a problem:
%     - a component pushed out of a fixed-size container (no scrolling)
%       or squeezed below the height of one line of its text; a button
%       lower than its text and its border (its text is clipped);
%     - a label, button, check box, drop-down or text field whose text is
%       wider than the component;
%     - a read-only text area whose text, wrapped, needs more lines than
%       it shows;
%     - a table column (of fixed width) whose header or cells are wider
%       than the column, or a table whose rows do not all show, unless
%       its Tag is 'scrolls' (lists the user can make long).
%
%   Text widths are measured in an invisible figure with the component's
%   own font; MARGIN covers the difference between the two renderers
%   (calibrated on labels in 'fit' columns, which the window sizes to
%   their text: the window's text is 1 to 3 % wider). Components in a
%   'fit' column are sized to their text, so their width is not checked.

MARGIN = 1.03;                      % measured widths are scaled up by this
MIN_LINE = 14;                      % the height of one line of 12 px text (px)
LINE = 1.17;                        % a text area's line height, per pixel of font size
AREA_PADDING = [10, 6];             % a text area's padding: horizontal, vertical (px)
BUTTON_PADDING = 4;                 % a button's border and margins, above and below its text (px)
ROW_HEIGHT = 23;                    % a table row (12 px font)
HEADER_HEIGHT = 27;                 % a table's header row

meter = text_meter();
cleanup = onCleanup(@() delete(meter.figure));
types = {'uilabel', 'uibutton', 'uicheckbox', 'uidropdown', 'uieditfield', 'uinumericeditfield', ...
         'uitextarea', 'uitable'};
problems = {};
components = findall(root, '-property', 'Position');
for k = 1:numel(components)
    c = components(k);
    if ~ismember(c.Type, types) || ~is_shown(c)
        continue
    end
    where = location(c);
    position = c.Position;
    if ~in_scrolling(c) && (position(2) < -1 || position(4) < MIN_LINE)
        problems{end + 1} = sprintf('%s: %s "%s" is cut off (%d x %d px at y = %d)', where, c.Type, ...
            shorten(shown_text(c)), round(position(3)), round(position(4)), round(position(2))); %#ok<AGROW>
        continue
    end
    width = @(s) MARGIN * meter.width(s, c.FontName, c.FontSize, c.FontWeight);
    if strcmp(c.Type, 'uibutton') && position(4) < LINE * c.FontSize + BUTTON_PADDING   % a 16 px "?" lost its dot
        problems{end + 1} = sprintf('%s: button "%s" is %d px high; its text needs %d', where, ...
            shorten(shown_text(c)), round(position(4)), ceil(LINE * c.FontSize + BUTTON_PADDING)); %#ok<AGROW>
        continue
    end
    switch c.Type
        case 'uitextarea'
            lines = wrapped_lines(c.Value, position(3) - AREA_PADDING(1), width);
            shown = floor((position(4) - AREA_PADDING(2)) / (LINE * c.FontSize));
            if lines > shown
                problems{end + 1} = sprintf('%s: text "%s" needs %d lines, shows %d', where, ...
                    shorten(strjoin(cellstr(c.Value), ' ')), lines, shown); %#ok<AGROW>
            end
        case 'uitable'
            problems = [problems, table_problems(c, where, width, ROW_HEIGHT, HEADER_HEIGHT)]; %#ok<AGROW>
        otherwise
            text = shown_text(c);
            if isempty(text) || in_fit_column(c)
                continue
            end
            room = position(3) - padding_of(c.Type);
            if width(text) > room
                problems{end + 1} = sprintf('%s: %s "%s" needs %d px, has %d', where, c.Type, shorten(text), ...
                    round(width(text)), round(room)); %#ok<AGROW>
            end
    end
end
end

% ════════════════════════════════════════════════════════════════════
% HELPERS
% ════════════════════════════════════════════════════════════════════

function meter = text_meter()
% Text extents in an invisible figure: width(text, font, size, weight)
% and line(font, size), in pixels.
figure_handle = figure('Visible', 'off');
ax = axes(figure_handle, 'Units', 'pixels', 'Position', [1, 1, 400, 400]);
probe = text(ax, 0, 0, '', 'Units', 'pixels', 'FontUnits', 'pixels', 'Interpreter', 'none');
meter.figure = figure_handle;
meter.width = @(s, font, size, weight) measure(probe, s, font, size, weight, 3);
end

function value = measure(probe, s, font, size, weight, index)
set(probe, 'String', s, 'FontName', font, 'FontSize', size, 'FontWeight', weight);
extent = probe.Extent;
value = extent(index);
end

function n = wrapped_lines(value, room, width)
% The lines a text needs once its words wrap at room pixels.
paragraphs = cellstr(value);
n = 0;
for p = 1:numel(paragraphs)
    words = strsplit(strtrim(paragraphs{p}), ' ');
    line = '';
    count = 1;
    for w = 1:numel(words)
        candidate = strtrim([line, ' ', words{w}]);
        if ~isempty(line) && width(candidate) > room
            count = count + 1;
            line = words{w};
        else
            line = candidate;
        end
    end
    n = n + count;
end
end

function problems = table_problems(t, where, width, row_height, header_height)
problems = {};
names = cellstr(t.ColumnName);
widths = t.ColumnWidth;
data = t.Data;
if istable(data)
    data = table2cell(data);
end
for j = 1:numel(names)
    if ~iscell(widths) || j > numel(widths) || ~isnumeric(widths{j})
        continue                                         % 'auto' or 'fit': sized by MATLAB
    end
    room = widths{j} - 8;                                % a cell's padding
    header_room = widths{j} - 18;                        % and the header's, with its sort mark
    if width(names{j}) > header_room
        problems{end + 1} = sprintf('%s: table header "%s" needs %d px, has %d', where, names{j}, ...
            round(width(names{j})), round(header_room)); %#ok<AGROW>
    end
    if ~strcmp(t.Tag, 'scrolls') && size(data, 2) >= j
        cells = cellfun(@cell_text, data(:, j), 'UniformOutput', false);
        for i = 1:numel(cells)
            if width(cells{i}) > room
                problems{end + 1} = sprintf('%s: table cell "%s" needs %d px, has %d', where, ...
                    shorten(cells{i}), round(width(cells{i})), round(room)); %#ok<AGROW>
            end
        end
    end
end
if ~strcmp(t.Tag, 'scrolls') && ~isempty(data)
    needed = header_height + size(data, 1) * row_height;
    if needed > t.Position(4)
        problems{end + 1} = sprintf('%s: table shows %d of its %d rows', where, ...
            max(0, floor((t.Position(4) - header_height) / row_height)), size(data, 1)); %#ok<AGROW>
    end
end
end

function s = cell_text(x)
if ischar(x)
    s = x;
elseif isstring(x)
    s = char(x);
elseif islogical(x)
    s = '';
else
    s = num2str(x);
end
end

function room = padding_of(type)
% The pixels a component keeps for itself beside its text.
switch type
    case 'uilabel'
        room = 0;
    case 'uibutton'
        room = 8;
    case 'uicheckbox'
        room = 20;
    case 'uidropdown'
        room = 28;
    otherwise                                             % edit fields
        room = 8;
end
end

function text = shown_text(c)
switch c.Type
    case {'uilabel', 'uibutton', 'uicheckbox'}
        text = char(strjoin(cellstr(c.Text), ' '));
    case 'uidropdown'
        text = char(c.Value);
        if isprop(c, 'ItemsData') && ~isempty(c.ItemsData)
            text = c.Items{cellfun(@(d) isequal(d, c.Value), c.ItemsData)};
        end
    case 'uieditfield'
        text = char(c.Value);
    case 'uinumericeditfield'
        text = sprintf(c.ValueDisplayFormat, c.Value);
    case 'uitextarea'
        text = strjoin(cellstr(c.Value), ' ');
    otherwise
        text = '';
end
end

function shown = is_shown(c)
% The component and every container above it are visible, and every tab
% above it is its group's selected tab.
shown = true;
node = c;
while ~isempty(node) && ~isa(node, 'matlab.ui.Root')
    if isprop(node, 'Visible') && strcmp(node.Visible, 'off')
        shown = false;
        return
    end
    if strcmp(node.Type, 'uitab') && node.Parent.SelectedTab ~= node
        shown = false;
        return
    end
    node = node.Parent;
end
end

function fit = in_fit_column(c)
% In a grid column sized to its contents.
fit = false;
grid = c.Parent;
if ~strcmp(grid.Type, 'uigridlayout') || ~isprop(c, 'Layout') || isempty(c.Layout)
    return
end
widths = grid.ColumnWidth;
columns = c.Layout.Column;
fit = numel(columns) == 1 && columns <= numel(widths) && ischar(widths{columns}) && strcmp(widths{columns}, 'fit');
end

function scrolling = in_scrolling(c)
% Inside a container that scrolls, being outside the visible part is fine.
scrolling = false;
node = c.Parent;
while ~isempty(node) && ~isa(node, 'matlab.ui.Root')
    if isprop(node, 'Scrollable') && strcmp(node.Scrollable, 'on')
        scrolling = true;
        return
    end
    if ismember(node.Type, {'uipanel', 'uitab', 'figure'})
        return                                           % the nearest container decides
    end
    node = node.Parent;
end
end

function where = location(c)
% "Tab > panel title" for a message.
parts = {};
node = c.Parent;
while ~isempty(node) && ~isa(node, 'matlab.ui.Root')
    if strcmp(node.Type, 'uitab')
        parts = [{node.Title}, parts]; %#ok<AGROW>
    elseif strcmp(node.Type, 'uipanel') && ~isempty(node.Tag)
        parts = [parts, {node.Tag}]; %#ok<AGROW>
    end
    node = node.Parent;
end
where = strjoin(parts, ' > ');
if isempty(where)
    where = 'window';
end
end

function s = shorten(s)
s = char(s);
if numel(s) > 48
    s = [s(1:45), '...'];
end
end
