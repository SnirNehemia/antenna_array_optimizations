function out_paths = build_reviews(publish_dir)
% ══════════════════════════════════════════════════════════════════
% BUILD_REVIEWS
% Builds the six approaches-review pages: the overview, the deep dive for
% the client's engineers, the internal deep dive, and the two short briefs
% (the client manager's, and the internal pre-meeting refresher), and the
% catalogue of every algorithm written.
%
% Part of: Antenna Array Pattern Optimization Tool -- anti-jam OFDM test,
%          approaches review (approaches_review/README.md)
% ══════════════════════════════════════════════════════════════════
%
%   out_paths = BUILD_REVIEWS()
%   out_paths = BUILD_REVIEWS(publish_dir)
%
%   Fills each template with the shared CSS / JS and the measured data from
%   extract_review_data, and writes self-contained pages to
%   docs/anti-jammer-OFDM/. The deep dive has one template: blocks between
%   <!--INTERNAL--> and <!--/INTERNAL--> appear only in the internal page.
%
%   Inputs:
%       publish_dir : OPTIONAL folder for the same pages without the
%                     <!doctype>/<html>/<head> wrapper (the form claude.ai
%                     artifacts take). Omitted: not written.
%
%   Output:
%       out_paths : cell array of the files written.

this_folder = fileparts(mfilename('fullpath'));
repo_root   = fullfile(this_folder, '..', '..', '..');
docs_dir    = fullfile(repo_root, 'docs', 'anti-jammer-OFDM');

data = extract_review_data();
data_json = jsonencode(data);                 % [MATLAB] R2020a: no PrettyPrint
common_css = fileread(fullfile(this_folder, 'review_common.css'));
common_js  = [fileread(fullfile(this_folder, 'review_common.js')), newline, ...
              fileread(fullfile(this_folder, 'review_situations.js')), newline, ...
              fileread(fullfile(this_folder, 'review_earlier.js'))];

overview = fill(fileread(fullfile(this_folder, 'overview_template.html')), common_css, common_js, data_json);
deep     = fill(fileread(fullfile(this_folder, 'deep_dive_template.html')), common_css, common_js, data_json);
brief    = fill(fileread(fullfile(this_folder, 'brief_client_template.html')), common_css, common_js, data_json);
refresh  = fill(fileread(fullfile(this_folder, 'brief_internal_template.html')), common_css, common_js, data_json);
algos    = fill(fileread(fullfile(this_folder, 'algorithms_template.html')), common_css, common_js, data_json);

pages = struct('name', {'approaches_overview', 'approaches_deep_dive', 'approaches_deep_dive_internal', ...
                        'approaches_brief', 'approaches_brief_internal', 'approaches_algorithms'}, ...
               'body', {overview, variant(deep, false), variant(deep, true), brief, refresh, algos});

out_paths = {};
for k = 1:numel(pages)
    if contains(pages(k).body, '/*__') || contains(pages(k).body, '__TITLE_SUFFIX__')
        error('build_reviews:Placeholder', 'An unfilled placeholder remains in %s.', pages(k).name);
    end
    out_paths{end + 1} = write_text(fullfile(docs_dir, [pages(k).name, '.html']), wrap(pages(k).body)); %#ok<AGROW>
    if nargin >= 1 && ~isempty(publish_dir)
        if ~exist(publish_dir, 'dir'), mkdir(publish_dir); end
        out_paths{end + 1} = write_text(fullfile(publish_dir, [pages(k).name, '.html']), pages(k).body); %#ok<AGROW>
    end
end
fprintf('wrote:\n%s\n', strjoin(out_paths, newline));
end

% ────────────────────────── HELPERS ───────────────────────────────

function text = fill(text, css, js, data_json)
text = strrep(text, '/*__COMMON_CSS__*/', css);
text = strrep(text, '/*__COMMON_JS__*/', js);
text = strrep(text, '/*__DATA__*/null', data_json);
end

function text = variant(text, internal)
% Keeps or drops the internal-only blocks of the deep dive.
if internal
    text = strrep(text, '<!--INTERNAL-->', '');
    text = strrep(text, '<!--/INTERNAL-->', '');
    text = strrep(text, '__TITLE_SUFFIX__', ' (Internal)');
else
    text = regexprep(text, '<!--INTERNAL-->.*?<!--/INTERNAL-->', '');   % [MATLAB] '.' matches newlines
    text = strrep(text, '__TITLE_SUFFIX__', '');
end
if contains(text, 'INTERNAL-->')
    error('build_reviews:Markers', 'Unbalanced INTERNAL markers in the deep-dive template.');
end
end

function text = wrap(body)
% A complete HTML document for the repository copy.
text = sprintf(['<!doctype html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n', ...
    '<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">\n', ...
    '%s\n</html>\n'], body);
end

function path = write_text(path, text)
file_id = fopen(path, 'w', 'n', 'UTF-8');
if file_id < 0
    error('build_reviews:Write', 'Cannot write %s.', path);
end
fprintf(file_id, '%s', text);
fclose(file_id);
end
