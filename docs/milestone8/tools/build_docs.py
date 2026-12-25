r"""Build the Milestone 8 description: Markdown + LaTeX pages -> offline HTML (MathML) + PDF.

The pages are in docs/milestone8/pages/*.md; the output goes to "Milestone 8/docs/", beside the
figures that "Milestone 8/docs/figures/make_figures.m" draws. The math goes through the tuner's
dependency-free converter (docs/Optimizer/tools/texmathml.py), the page structure through a
superset of docs/Optimizer/tools/md2html.py:

  # / ## / ### headings (each gets an id), paragraphs, '- ' and '1. ' lists (one level, with
  continuation lines), pipe tables, '> ' blockquotes, '---' rules, ``` fenced code, **bold**,
  *italic*, `code`, [text](link), ![caption](figures/x.png) figures (alone on a line),
  $...$ and $$ ... $$ math, and glossary links:
      [[term]]          -> the glossary entry whose ### heading is that term (case ignored)
      [[term|shown]]    -> the same, showing other text (the wiki order; [[term\|shown]] in a table)
  A glossary link to a term with no entry is an error, never a dead link. Each glossary entry
  gets a "Used in" line listing the pages that link to it.

Search: every page has a search box in its top bar. The index (one entry per heading: page,
section, anchor, text) is written as search_index.js for the pages (a script file, which a
browser loads from file:// where it would refuse a JSON fetch) and as search_index.json for the
app's Help > Search.

Usage (repo root):
    python -I docs/milestone8/tools/build_docs.py            # HTML and PDF
    python -I docs/milestone8/tools/build_docs.py --no-pdf   # HTML only
"""
import html
import json
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "docs", "Optimizer", "tools"))
from texmathml import to_mathml  # noqa: E402

PAGES_DIR = os.path.join(REPO, "docs", "milestone8", "pages")
OUT_DIR = os.path.join(REPO, "Milestone 8", "docs")
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"

# (file stem, title in the navigation bar), in reading order
PAGES = [("index", "Overview"), ("gap_mvdr", "Gap MVDR"), ("max_sinr", "Max SINR"),
         ("simulator", "The simulator"), ("user_guide", "User guide"), ("inputs", "Your arrays"),
         ("figures", "Reading the figures"),
         ("validation", "Validation"), ("glossary", "Glossary")]
# One page per plot of the app, under "Reading the figures" (its index), in the app's order; the
# app's "?" on each plot opens its page. Not in the navigation bar: each has a breadcrumb and
# previous / next links.
PLOT_PAGES = [("figure_tiles", "The result tiles"), ("figure_packets", "The MER of each packet"),
              ("figure_jammer", "The jammer and gap MVDR's decisions"),
              ("figure_spectrogram", "The spectrograms"),
              ("figure_summary", "The summary table"), ("figure_weights", "The weights"),
              ("figure_beam", "The beam pattern"),
              ("figure_window", "The loading window"), ("figure_loss", "The estimated loss"),
              ("figure_monte_carlo", "The Monte-Carlo check"), ("figure_sweep", "The SNR × JNR maps"),
              ("figure_jammer_map", "The jammer map")]
PLOT_PARENT = ("figures", "Reading the figures")
ALL_PAGES = PAGES + PLOT_PAGES

CSS = """
body { font-family: "Segoe UI", Arial, sans-serif; max-width: 980px; margin: 0 auto 40px; padding: 0 24px;
       color: #1d1d1f; line-height: 1.5; font-size: 14.5px; }
nav { position: sticky; top: 0; background: #fff; border-bottom: 1px solid #ccc; padding: 10px 0 8px;
      margin-bottom: 18px; font-size: 13.5px; z-index: 1; }
nav a { margin-right: 16px; color: #0b5cad; text-decoration: none; }
nav a.here { color: #1d1d1f; font-weight: 600; }
nav { display: flex; flex-wrap: wrap; align-items: center; } nav .brand { margin-right: 16px; }
#search { margin-left: auto; width: 210px; padding: 3px 8px; font: inherit; border: 1px solid #bbb;
          border-radius: 4px; }
#results { display: none; position: absolute; right: 0; top: 100%; width: 520px; max-height: 70vh;
           overflow-y: auto; background: #fff; border: 1px solid #bbb; border-radius: 6px;
           box-shadow: 0 6px 18px rgba(0,0,0,.15); padding: 4px 0; }
#results a { display: block; margin: 0; padding: 7px 12px; color: #1d1d1f; text-decoration: none; }
#results a:hover, #results a.on { background: #eef4fb; }
#results b { display: block; color: #0b5cad; font-weight: 600; } #results span { font-size: 12.5px; color: #444; }
#results mark { background: #ffe58f; padding: 0; } #results p { margin: 6px 12px; color: #666; }
.line { display: inline-block; width: 32px; vertical-align: middle; margin-right: 10px; }
.crumb { margin: 18px 0 -6px; font-size: 13px; color: #555; } .crumb a { color: #0b5cad; text-decoration: none; }
.pager { display: flex; justify-content: space-between; margin-top: 28px; padding-top: 10px;
         border-top: 1px solid #ddd; font-size: 13.5px; } .pager a { color: #0b5cad; text-decoration: none; }
.thumbs { display: grid; grid-template-columns: repeat(auto-fill, minmax(280px, 1fr)); gap: 16px; margin: 16px 0; }
.thumbs a { display: block; border: 1px solid #ddd; border-radius: 6px; padding: 10px; color: #1d1d1f;
            text-decoration: none; } .thumbs a:hover { border-color: #0b5cad; }
.thumbs img { width: 100%; height: 150px; object-fit: contain; display: block; margin-bottom: 8px; }
.thumbs b { display: block; margin-bottom: 4px; } .thumbs span { font-size: 13px; color: #444; }
h1 { font-size: 26px; border-bottom: 2px solid #1d1d1f; padding-bottom: 6px; }
h2 { font-size: 20px; margin-top: 34px; border-bottom: 1px solid #ccc; padding-bottom: 4px; }
h3 { font-size: 16px; margin-top: 24px; }
table { border-collapse: collapse; margin: 12px 0; font-size: 13px; width: 100%; }
th, td { border: 1px solid #c8c8c8; padding: 5px 8px; vertical-align: top; text-align: left; }
th { background: #f0f0f2; }
code { font-family: Consolas, monospace; background: #f3f3f5; padding: 0 3px; border-radius: 3px; font-size: 12.5px; }
pre { background: #f6f6f8; border: 1px solid #ddd; border-radius: 4px; padding: 8px 12px; overflow-x: auto;
      font-size: 12.5px; line-height: 1.4; }
pre code { background: none; padding: 0; }
blockquote { border-left: 4px solid #d08700; background: #fff8e8; margin: 12px 0; padding: 6px 14px; }
hr { border: none; border-top: 1px solid #ddd; margin: 26px 0; }
figure { margin: 16px 0 20px; text-align: center; }
figure img { max-width: 100%; border: 1px solid #e2e2e2; }
figcaption { font-size: 13px; color: #444; margin-top: 6px; text-align: left; }
a.g { color: inherit; text-decoration: none; border-bottom: 1px dotted #0b5cad; }
p.used { font-size: 12.5px; color: #555; margin-top: -4px; }
.math-display { margin: 10px 0 12px 28px; padding: 4px 0; overflow-x: auto; overflow-y: hidden; }
math { font-family: "Cambria Math", "STIX Two Math", serif; font-size: 1.08em; }
footer { margin-top: 40px; border-top: 1px solid #ddd; padding-top: 8px; font-size: 12px; color: #666; }
@media print {
  body { margin: 0 auto; font-size: 12px; } nav { display: none; }
  h2, h3 { page-break-after: avoid; } table, figure, pre { page-break-inside: avoid; }
  #search, #results { display: none !important; }
  .thumbs { grid-template-columns: 1fr 1fr; }   /* two cards a row, each whole on one page */
  .thumbs a { break-inside: avoid; page-break-inside: avoid; } .thumbs img { height: 130px; }
}
"""


def slug(text):
    text = re.sub(r"<[^>]+>|\x02\d+\x02", "", text).lower()
    return re.sub(r"[^a-z0-9]+", "-", text).strip("-")


class Page:
    def __init__(self, stem, glossary):
        self.stem = stem
        self.glossary = glossary          # slug -> set of page stems linking to it (None: collecting)
        self.math = []
        self.used = set()

    # ── math ──────────────────────────────────────────────────────
    def extract_math(self, md):
        out, lines, i = [], md.splitlines(), 0
        in_code = False
        while i < len(lines):
            if lines[i].strip().startswith("```"):
                in_code = not in_code
                out.append(lines[i]); i += 1; continue
            if in_code:
                out.append(lines[i]); i += 1; continue
            if lines[i].strip() == "$$":
                j = i + 1
                while lines[j].strip() != "$$":
                    j += 1
                self.math.append(to_mathml(" ".join(l.strip() for l in lines[i + 1:j]), display=True))
                out.append(f"\x01{len(self.math) - 1}\x01")
                i = j + 1
                continue
            parts = re.split(r"(`[^`]+`)", lines[i])
            for k in range(0, len(parts), 2):
                def repl(m):
                    self.math.append(to_mathml(m.group(1)))
                    return f"\x02{len(self.math) - 1}\x02"
                parts[k] = re.sub(r"(?<!\\)\$([^$]+?)\$", repl, parts[k])
            out.append("".join(parts).replace("\\$", "$"))
            i += 1
        return "\n".join(out)

    def restore_math(self, body):
        body = re.sub(r"<p>\x01(\d+)\x01</p>",
                      lambda m: '<div class="math-display">' + self.math[int(m.group(1))] + "</div>", body)
        return re.sub(r"\x02(\d+)\x02", lambda m: self.math[int(m.group(1))], body)

    # ── inline ────────────────────────────────────────────────────
    def glossary_link(self, m):
        inner = m.group(1).replace("\x00", "|")    # an escaped \| inside a table cell
        term, shown = inner.split("|", 1) if "|" in inner else (inner, inner)
        key = slug(term)
        if self.glossary is not None:
            if key not in self.glossary:
                raise ValueError(f"{self.stem}.md: [[{inner}]] has no glossary entry '{key}'")
            if self.stem != "glossary":
                self.glossary[key].add(self.stem)
        href = f"#{key}" if self.stem == "glossary" else f"glossary.html#{key}"
        return f'<a class="g" href="{href}">{shown}</a>'

    def inline(self, text):
        text = text.replace("\\|", "\x00")
        parts = re.split(r"(`[^`]+`)", text)
        out = []
        for part in parts:
            if part.startswith("`") and part.endswith("`") and len(part) > 1:
                out.append("<code>" + html.escape(part[1:-1]) + "</code>")
                continue
            s = html.escape(part, quote=False).replace("&amp;nbsp;", "&nbsp;")
            s = re.sub(r"\{\{line:(#[0-9A-Fa-f]{6}):(solid|dotted|dashed)\}\}",   # a plot's line, drawn
                       r'<span class="line" style="border-top: 3px \2 \1"></span>', s)
            s = re.sub(r"\[\[([^\]]+)\]\]", self.glossary_link, s)
            s = re.sub(r"\[([^\]]+)\]\(([^)\s]+)\)", r'<a href="\2">\1</a>', s)
            s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", s)
            s = re.sub(r"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])", r"<em>\1</em>", s)
            out.append(s)
        return "".join(out).replace("\x00", "|")

    # ── blocks ────────────────────────────────────────────────────
    def convert(self, md):
        lines = md.splitlines()
        out, i, para = [], 0, []
        entry = [None]                    # the glossary entry being written

        def flush():
            if para:
                out.append("<p>" + self.inline(" ".join(para)) + "</p>")
                para.clear()

        def close_entry():
            if self.stem == "glossary" and entry[0] is not None and self.glossary is not None:
                pages = [title for stem, title in ALL_PAGES if stem in self.glossary[entry[0]]]
                links = ", ".join(f'<a href="{stem}.html">{title}</a>' for stem, title in ALL_PAGES
                                  if stem in self.glossary[entry[0]])
                if pages:
                    out.append(f'<p class="used">Used in: {links}</p>')
            entry[0] = None

        def split_row(line):
            cells = line.strip().replace("\\|", "\x00").strip("|").split("|")
            return [c.strip().replace("\x00", "\\|") for c in cells]

        while i < len(lines):
            line = lines[i]
            stripped = line.strip()
            if not stripped:
                flush(); i += 1; continue
            if stripped.startswith("::: thumb "):      # a grid of linked thumbnails: page | image | title | line
                flush(); cards = []
                while i < len(lines) and lines[i].strip().startswith("::: thumb "):
                    page, image, name, line_text = [x.strip() for x in lines[i].strip()[10:].split("|")]
                    cards.append(f'<a href="{page}.html"><img src="{image}" alt="{html.escape(name)}">'
                                 f'<b>{html.escape(name)}</b><span>{self.inline(line_text)}</span></a>')
                    i += 1
                out.append('<div class="thumbs">' + "".join(cards) + "</div>"); continue
            if stripped.startswith("```"):
                flush(); j = i + 1
                while not lines[j].strip().startswith("```"):
                    j += 1
                out.append("<pre><code>" + html.escape("\n".join(lines[i + 1:j])) + "</code></pre>")
                i = j + 1; continue
            m = re.match(r"^(#{1,4})\s+(.*)$", stripped)
            if m:
                flush(); n = len(m.group(1))
                if n <= 3:
                    close_entry()
                key = slug(m.group(2))
                if self.stem == "glossary" and n == 3:
                    entry[0] = key
                out.append(f'<h{n} id="{key}">{self.inline(m.group(2))}</h{n}>'); i += 1; continue
            m = re.match(r"^!\[([^\]]*)\]\(([^)\s]+)\)$", stripped)
            if m:
                flush()
                out.append(f'<figure><img src="{m.group(2)}" alt="{html.escape(re.sub(r"<[^>]+>", "", m.group(1)))}">'
                           f"<figcaption>{self.inline(m.group(1))}</figcaption></figure>")
                i += 1; continue
            if stripped == "---":
                flush(); out.append("<hr>"); i += 1; continue
            if stripped.startswith("|") and i + 1 < len(lines) and re.match(r"^\|[\s:|-]+\|$", lines[i + 1].strip()):
                flush()
                head = split_row(stripped)
                rows = []
                i += 2
                while i < len(lines) and lines[i].strip().startswith("|"):
                    rows.append(split_row(lines[i])); i += 1
                out.append("<table><thead><tr>" + "".join(f"<th>{self.inline(c)}</th>" for c in head)
                           + "</tr></thead><tbody>")
                for r in rows:
                    out.append("<tr>" + "".join(f"<td>{self.inline(c)}</td>" for c in r) + "</tr>")
                out.append("</tbody></table>")
                continue
            if stripped.startswith("> "):
                flush(); quote = []
                while i < len(lines) and lines[i].strip().startswith(">"):
                    quote.append(lines[i].strip()[1:].strip()); i += 1
                out.append("<blockquote>" + self.inline(" ".join(quote)) + "</blockquote>")
                continue
            m_ul = re.match(r"^- (.*)$", stripped)
            m_ol = re.match(r"^\d+\.\s+(.*)$", stripped)
            if m_ul or m_ol:
                flush(); tag = "ul" if m_ul else "ol"; items = []
                pattern = r"^- (.*)$" if m_ul else r"^\d+\.\s+(.*)$"
                while i < len(lines):
                    s = lines[i].strip()
                    m2 = re.match(pattern, s)
                    if m2 and not lines[i].startswith("  "):
                        items.append(m2.group(1)); i += 1
                    elif s and lines[i].startswith("  ") and items:
                        items[-1] += " " + s; i += 1
                    else:
                        break
                out.append(f"<{tag}>" + "".join(f"<li>{self.inline(it)}</li>" for it in items) + f"</{tag}>")
                continue
            para.append(stripped); i += 1
        flush()
        close_entry()
        return "\n".join(out)

    def render(self, md):
        title = re.search(r"^#\s+(.*)$", md, re.M).group(1)
        self.math = []
        body = self.restore_math(self.convert(self.extract_math(md)))
        stems = [stem for stem, _ in PLOT_PAGES]
        here = PLOT_PARENT[0] if self.stem in stems else self.stem
        nav = "".join(f'<a href="{stem}.html"{" class=\"here\"" if stem == here else ""}>{t}</a>'
                      for stem, t in PAGES)
        if self.stem in stems:                         # a plot's page: breadcrumb and pager
            k = stems.index(self.stem)
            crumb = (f'<p class="crumb"><a href="{PLOT_PARENT[0]}.html">{PLOT_PARENT[1]}</a> &rsaquo; '
                     f'{html.escape(PLOT_PAGES[k][1])}</p>\n')
            previous = (f'<a href="{PLOT_PAGES[k - 1][0]}.html">&larr; {html.escape(PLOT_PAGES[k - 1][1])}</a>'
                        if k > 0 else f'<a href="{PLOT_PARENT[0]}.html">&larr; {PLOT_PARENT[1]}</a>')
            following = (f'<a href="{PLOT_PAGES[k + 1][0]}.html">{html.escape(PLOT_PAGES[k + 1][1])} &rarr;</a>'
                         if k + 1 < len(PLOT_PAGES) else f'<a href="{PLOT_PARENT[0]}.html">{PLOT_PARENT[1]} &rarr;</a>')
            body = crumb + body + f'\n<div class="pager">{previous}{following}</div>'
        return (f'<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8">'
                f"<title>{html.escape(re.sub(r'[`*]', '', title))}</title><style>{CSS}</style></head>\n<body>\n"
                f'<nav><span class="brand">not_my_jam</span>{nav}'
                f'<input id="search" type="search" placeholder="Search the docs" aria-label="Search the docs">'
                f'<div id="results"></div></nav>\n{body}\n'
                f"<footer>not_my_jam, Milestone 8: anti-jam beamforming bench. December 2026.</footer>\n"
                f'<script src="search_index.js"></script><script>{SEARCH_JS}</script>\n'
                f"</body></html>\n")


# The search box: every word must appear in a section (its heading or its text); a word in the
# heading counts most, and the phrase typed (without filler words at its ends) more still. Filler
# words (STOP, as in the app's search_docs.m) are skipped. Enter opens the first result, the arrows move, Esc closes.
SEARCH_JS = r"""
(function () {
  var box = document.getElementById('search'), out = document.getElementById('results');
  var index = window.NOT_MY_JAM_INDEX || [], chosen = -1, links = [];
  var STOP = ['the', 'an', 'of', 'and', 'or', 'to', 'in', 'on', 'is', 'are', 'it', 'its', 'what', 'does', 'do',
              'how', 'why', 'for', 'with', 'by', 'at', 'this', 'that', 'be', 'can', 'i'];
  function esc(t) { return t.replace(/[&<>"]/g, function (c) {
    return {'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;'}[c]; }); }
  function mark(t, words) {
    var h = esc(t);
    words.forEach(function (w) { h = h.replace(new RegExp('(' + esc(w).replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + ')', 'gi'),
                                                '<mark>$1</mark>'); });
    return h; }
  function snippet(text, words) {
    var low = text.toLowerCase(), at = low.indexOf(words[0]);
    words.forEach(function (w) { var k = low.indexOf(w); if (k >= 0 && (at < 0 || k < at)) at = k; });
    var start = Math.max(0, at - 70), end = Math.min(text.length, start + 200);
    return (start > 0 ? '... ' : '') + text.slice(start, end) + (end < text.length ? ' ...' : ''); }
  function search(query) {
    var words = query.toLowerCase().split(/\s+/).filter(function (w) { return w.length > 1 && STOP.indexOf(w) < 0; });
    if (!words.length) return [];
    var tokens = query.toLowerCase().trim().split(/\s+/);           // the phrase, without filler at its ends
    while (tokens.length && (tokens[0].length < 2 || STOP.indexOf(tokens[0]) >= 0)) tokens.shift();
    while (tokens.length && (tokens[tokens.length - 1].length < 2 || STOP.indexOf(tokens[tokens.length - 1]) >= 0))
      tokens.pop();
    var phrase = tokens.length > 1 ? tokens.join(' ') : '';
    var found = [];
    index.forEach(function (e) {
      var head = (e.page_title + ' ' + e.section).toLowerCase(), body = e.text.toLowerCase(), score = 0;
      for (var i = 0; i < words.length; i++) {
        var w = words[i], inHead = head.indexOf(w) >= 0, n = body.split(w).length - 1;
        if (!inHead && !n) return;
        score += (e.section.toLowerCase().indexOf(w) >= 0 ? 20 : 0) + (inHead ? 5 : 0) + Math.min(n, 10);
      }
      if (e.section.toLowerCase().indexOf(query.toLowerCase().trim()) >= 0) score += 30;
      if (phrase && head.indexOf(phrase) >= 0) score += 60;
      else if (phrase && body.indexOf(phrase) >= 0) score += 40;
      found.push({e: e, score: score, words: words});
    });
    return found.sort(function (a, b) { return b.score - a.score; }).slice(0, 15); }
  function show() {
    var found = search(box.value);
    chosen = -1;
    if (!box.value.trim()) { out.style.display = 'none'; return; }
    out.innerHTML = found.length ? found.map(function (f) {
      var e = f.e, href = e.page + (e.anchor ? '#' + e.anchor : '');
      return '<a href="' + href + '"><b>' + esc(e.page_title) + (e.section !== e.page_title ? ' &rsaquo; ' +
             mark(e.section, f.words) : '') + '</b><span>' + mark(snippet(e.text, f.words), f.words) + '</span></a>';
    }).join('') : '<p>Nothing found. Every word must appear in the same section.</p>';
    links = out.querySelectorAll('a');
    out.style.display = 'block'; }
  function move(step) {
    if (!links.length) return;
    if (chosen >= 0) links[chosen].className = '';
    chosen = (chosen + step + links.length) % links.length;
    links[chosen].className = 'on';
    links[chosen].scrollIntoView({block: 'nearest'}); }
  box.addEventListener('input', show);
  box.addEventListener('focus', function () { if (box.value.trim()) show(); });
  box.addEventListener('keydown', function (ev) {
    if (ev.key === 'ArrowDown') { move(1); ev.preventDefault(); }
    else if (ev.key === 'ArrowUp') { move(-1); ev.preventDefault(); }
    else if (ev.key === 'Enter' && links.length) { window.location.href = links[Math.max(chosen, 0)].href; }
    else if (ev.key === 'Escape') { out.style.display = 'none'; box.blur(); } });
  document.addEventListener('click', function (ev) {
    if (ev.target !== box && !out.contains(ev.target)) out.style.display = 'none'; });
  var q = new URLSearchParams(window.location.search).get('q');
  if (q) { box.value = q; show(); }
})();
"""


def search_entries(stem, title, page_html):
    """One entry per heading: the page, the section, its anchor and its text (no tags)."""
    body = page_html.split("</nav>", 1)[1].split("<footer>", 1)[0]
    body = re.sub(r"<math.*?</math>", " (formula) ", body, flags=re.S)
    parts = re.split(r'(<h[1-4] id="[^"]+">.*?</h[1-4]>)', body, flags=re.S)
    entries, anchor, section = [], "", title
    def add(text):
        text = html.unescape(re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", text))).strip()
        if text or anchor:
            entries.append({"page": stem + ".html", "page_title": title, "section": section,
                            "anchor": anchor, "text": text})
    pending = parts[0]
    for k in range(1, len(parts), 2):
        add(pending)
        m = re.match(r'<h[1-4] id="([^"]+)">(.*?)</h[1-4]>', parts[k], flags=re.S)
        anchor = m.group(1)
        section = html.unescape(re.sub(r"<[^>]+>", "", m.group(2))).strip()
        pending = parts[k + 1] if k + 1 < len(parts) else ""
    add(pending)
    return entries


def wait_for_file(path, timeout_s=120):
    """Edge returns before its print job has written the PDF: wait until the file exists and has
    stopped growing."""
    last, start = -1, time.time()
    while time.time() - start < timeout_s:
        size = os.path.getsize(path) if os.path.isfile(path) else -1
        if size > 0 and size == last:
            return
        last = size
        time.sleep(1.0)
    raise RuntimeError(f"Edge wrote no {path} within {timeout_s} s")


def glossary_terms(md):
    return {slug(m.group(1)): set() for m in re.finditer(r"^###\s+(.*)$", md, re.M)}


def main(make_pdf):
    sources = {}
    for stem, _ in ALL_PAGES:
        path = os.path.join(PAGES_DIR, stem + ".md")
        sources[stem] = open(path, encoding="utf-8").read()
    glossary = glossary_terms(sources["glossary"])
    # Two passes: the first collects which pages use each glossary term, the second writes.
    for stem, _ in ALL_PAGES:
        if stem != "glossary":
            Page(stem, glossary).render(sources[stem])
    os.makedirs(OUT_DIR, exist_ok=True)
    unused = [k for k, v in glossary.items() if not v]
    rendered = {stem: Page(stem, glossary).render(sources[stem]) for stem, _ in ALL_PAGES}
    entries = []
    for stem, title in ALL_PAGES:
        entries += search_entries(stem, title, rendered[stem])
    data = json.dumps(entries, ensure_ascii=False)
    open(os.path.join(OUT_DIR, "search_index.json"), "w", encoding="utf-8", newline="\n").write(data)
    open(os.path.join(OUT_DIR, "search_index.js"), "w", encoding="utf-8", newline="\n").write(
        "window.NOT_MY_JAM_INDEX = " + data + ";\n")
    print(f"search index: {len(entries)} sections")
    for stem, _ in ALL_PAGES:
        page = rendered[stem]
        html_path = os.path.join(OUT_DIR, stem + ".html")
        open(html_path, "w", encoding="utf-8", newline="\n").write(page)
        missing = [src for src in re.findall(r'<img src="([^"]+)"', page)
                   if not os.path.isfile(os.path.join(OUT_DIR, src))]
        print(f"{stem}.html{'  MISSING FIGURES: ' + ', '.join(missing) if missing else ''}")
        if make_pdf:
            pdf_path = os.path.join(OUT_DIR, stem + ".pdf")
            if os.path.exists(pdf_path):
                os.remove(pdf_path)
            subprocess.run([EDGE, "--headless=new", "--no-pdf-header-footer", f"--print-to-pdf={pdf_path}",
                            "file:///" + html_path.replace("\\", "/")],
                           check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120)
            wait_for_file(pdf_path)
    if unused:
        print("glossary terms no page links to:", ", ".join(unused))


if __name__ == "__main__":
    main("--no-pdf" not in sys.argv)
