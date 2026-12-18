function found = search_docs(index, query, n_max)
% ══════════════════════════════════════════════════════════════════
% SEARCH_DOCS
% Search the documentation's index (docs/search_index.json, written with
% the pages): the same rule as the search box on every page.
%
% Part of: not_my_jam -- Milestone 8 anti-jam bench (GUI)
% ══════════════════════════════════════════════════════════════════
%
%   found = SEARCH_DOCS(index, query, n_max)
%
%   Inputs:
%       index : struct array from jsondecode(search_index.json), one entry
%               per section: page, page_title, section, anchor, text.
%       query : the words typed (case ignored; one-letter and filler words
%               such as 'the' or 'what' skipped).
%       n_max : the most results returned.
%
%   Outputs:
%       found : struct array, best first: page, anchor, title ('Page >
%               Section'), snippet (the text around the first word found),
%               score. Every word must appear in the section (its page
%               title, heading or text); a word in the heading counts most,
%               and the phrase typed (without filler at its ends) more.

found = struct('page', {}, 'anchor', {}, 'title', {}, 'snippet', {}, 'score', {});
STOP = {'the', 'an', 'of', 'and', 'or', 'to', 'in', 'on', 'is', 'are', 'it', 'its', 'what', 'does', 'do', ...
        'how', 'why', 'for', 'with', 'by', 'at', 'this', 'that', 'be', 'can', 'i'};   % as the pages' search box
words = strsplit(lower(strtrim(query)));
filler = cellfun(@numel, words) < 2 | ismember(words, STOP);
tokens = words;
words = words(~filler);
if isempty(words)
    return
end
first = find(~filler, 1);                                % the phrase, without filler at its ends
last = find(~filler, 1, 'last');
core = strjoin(tokens(first:last), ' ');
if last == first
    core = '';
end
phrase = lower(strtrim(query));
for k = 1:numel(index)
    e = index(k);
    head = lower([e.page_title, ' ', e.section]);
    section = lower(e.section);
    body = lower(e.text);
    score = 0;
    for w = words
        in_head = contains(head, w{1});
        n = numel(strfind(body, w{1}));
        if ~in_head && n == 0
            score = -1;
            break
        end
        score = score + 20 * contains(section, w{1}) + 5 * in_head + min(n, 10);
    end
    if score < 0
        continue
    end
    if contains(section, phrase)
        score = score + 30;
    end
    if ~isempty(core) && contains(head, core)
        score = score + 60;
    elseif ~isempty(core) && contains(body, core)
        score = score + 40;
    end
    title = e.page_title;
    if ~strcmp(e.section, e.page_title)
        title = sprintf('%s > %s', e.page_title, e.section);
    end
    found(end + 1) = struct('page', e.page, 'anchor', e.anchor, 'title', title, ...
                            'snippet', snippet(e.text, words), 'score', score); %#ok<AGROW>
end
[~, order] = sort([found.score], 'descend');
found = found(order(1:min(end, n_max)));
end

% ────────────────────────── HELPER FUNCTIONS ──────────────────────

function text = snippet(text, words)
% About 200 characters around the first word found.
low = lower(text);
at = inf;
for w = words
    k = strfind(low, w{1});
    if ~isempty(k)
        at = min(at, k(1));
    end
end
if isinf(at)
    at = 1;
end
first = max(1, at - 70);
last = min(numel(text), first + 199);
text = [repmat('... ', 1, double(first > 1)), text(first:last), repmat(' ...', 1, double(last < numel(text)))];
end
