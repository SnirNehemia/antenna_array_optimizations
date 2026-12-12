"""Minimal Markdown -> HTML for docs/Optimizer/scan_parameters_equations.md.

Renders the equations document to HTML (then print it to PDF with Edge, see below).

Handles: # headings, paragraphs, '- ' lists (one level), numbered lists, pipe
tables, '> ' blockquotes, '---' rules, **bold**, *italic*, `code`, bare URLs,
and the escaped '\\|' inside table cells, plus LaTeX math ($...$ inline, $$ ... $$ display
blocks) through texmathml.py (MathML, rendered natively by Edge/Chrome; no dependencies).

Usage (repo root):
    python -I docs/Optimizer/tools/md2html.py docs/Optimizer/scan_parameters_equations.md docs/Optimizer/scan_parameters_equations.html
    msedge --headless=new --no-pdf-header-footer --print-to-pdf=<abs path>.pdf file:///<abs path>.html
"""
import html
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from texmathml import to_mathml  # noqa: E402

CSS = """
body { font-family: "Segoe UI", Arial, sans-serif; max-width: 980px; margin: 32px auto; padding: 0 24px;
       color: #1d1d1f; line-height: 1.5; font-size: 14.5px; }
h1 { font-size: 26px; border-bottom: 2px solid #1d1d1f; padding-bottom: 6px; }
h2 { font-size: 20px; margin-top: 34px; border-bottom: 1px solid #ccc; padding-bottom: 4px; }
h3 { font-size: 16px; margin-top: 24px; }
table { border-collapse: collapse; margin: 12px 0; font-size: 13px; width: 100%; }
th, td { border: 1px solid #c8c8c8; padding: 5px 8px; vertical-align: top; text-align: left; }
th { background: #f0f0f2; }
code { font-family: Consolas, monospace; background: #f3f3f5; padding: 0 3px; border-radius: 3px; font-size: 12.5px; }
blockquote { border-left: 4px solid #d08700; background: #fff8e8; margin: 12px 0; padding: 6px 14px; }
hr { border: none; border-top: 1px solid #ddd; margin: 26px 0; }
.math-display { margin: 10px 0 12px 28px; overflow-x: auto; }
math { font-family: "Cambria Math", "STIX Two Math", serif; font-size: 1.08em; }
@media print { body { margin: 0 auto; font-size: 12px; } h2 { page-break-after: avoid; } table { page-break-inside: avoid; } }
"""


def inline(text):
    text = text.replace("\\|", "\x00")
    parts = re.split(r"(`[^`]+`)", text)
    out = []
    for part in parts:
        if part.startswith("`") and part.endswith("`") and len(part) > 1:
            out.append("<code>" + html.escape(part[1:-1]) + "</code>")
            continue
        s = html.escape(part, quote=False).replace("&amp;nbsp;", "&nbsp;")
        s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", s)
        s = re.sub(r"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])", r"<em>\1</em>", s)
        s = re.sub(r"(https?://[^\s<)]+)", r'<a href="\1">\1</a>', s)
        out.append(s)
    return "".join(out).replace("\x00", "|")


def split_row(line):
    cells = line.strip().replace("\\|", "\x00").strip("|").split("|")
    return [c.strip().replace("\x00", "\\|") for c in cells]


def convert(md):
    lines = md.splitlines()
    out, i, para = [], 0, []

    def flush():
        if para:
            out.append("<p>" + inline(" ".join(para)) + "</p>")
            para.clear()

    while i < len(lines):
        line = lines[i]
        stripped = line.strip()
        if not stripped:
            flush(); i += 1; continue
        m = re.match(r"^(#{1,4})\s+(.*)$", stripped)
        if m:
            flush(); n = len(m.group(1))
            out.append(f"<h{n}>{inline(m.group(2))}</h{n}>"); i += 1; continue
        if stripped == "---":
            flush(); out.append("<hr>"); i += 1; continue
        if stripped.startswith("|") and i + 1 < len(lines) and re.match(r"^\|[\s:|-]+\|$", lines[i + 1].strip()):
            flush()
            head = split_row(stripped)
            rows = []
            i += 2
            while i < len(lines) and lines[i].strip().startswith("|"):
                rows.append(split_row(lines[i])); i += 1
            out.append("<table><thead><tr>" + "".join(f"<th>{inline(c)}</th>" for c in head) + "</tr></thead><tbody>")
            for r in rows:
                out.append("<tr>" + "".join(f"<td>{inline(c)}</td>" for c in r) + "</tr>")
            out.append("</tbody></table>")
            continue
        if stripped.startswith("> "):
            flush(); quote = []
            while i < len(lines) and lines[i].strip().startswith(">"):
                quote.append(lines[i].strip()[1:].strip()); i += 1
            out.append("<blockquote>" + inline(" ".join(quote)) + "</blockquote>")
            continue
        m_ul = re.match(r"^- (.*)$", stripped)
        m_ol = re.match(r"^\d+\.\s+(.*)$", stripped)
        if m_ul or m_ol:
            flush(); tag = "ul" if m_ul else "ol"; items = []
            pattern = r"^- (.*)$" if m_ul else r"^\d+\.\s+(.*)$"
            while i < len(lines):
                s = lines[i].strip()
                m2 = re.match(pattern, s)
                if m2:
                    items.append(m2.group(1)); i += 1
                elif s and lines[i].startswith("  ") and items:
                    items[-1] += " " + s; i += 1
                else:
                    break
            out.append(f"<{tag}>" + "".join(f"<li>{inline(it)}</li>" for it in items) + f"</{tag}>")
            continue
        para.append(stripped); i += 1
    flush()
    return "\n".join(out)


MATH = []


def extract_math(md):
    """Replace $$...$$ blocks and $...$ spans (outside `code`) by placeholders."""
    out, lines, i = [], md.splitlines(), 0
    while i < len(lines):
        if lines[i].strip() == "$$":
            j = i + 1
            while lines[j].strip() != "$$":
                j += 1
            MATH.append(to_mathml(" ".join(l.strip() for l in lines[i + 1:j]), display=True))
            out.append(f"\x01{len(MATH) - 1}\x01")
            i = j + 1
            continue
        parts = re.split(r"(`[^`]+`)", lines[i])
        for k in range(0, len(parts), 2):
            def repl(m):
                MATH.append(to_mathml(m.group(1)))
                return f"\x02{len(MATH) - 1}\x02"
            parts[k] = re.sub(r"\$([^$]+?)\$", repl, parts[k])
        out.append("".join(parts))
        i += 1
    return "\n".join(out)


def restore_math(body):
    body = re.sub(r"<p>\x01(\d+)\x01</p>", lambda m: '<div class="math-display">' + MATH[int(m.group(1))] + "</div>", body)
    return re.sub(r"\x02(\d+)\x02", lambda m: MATH[int(m.group(1))], body)


def main(src, dst):
    md = open(src, encoding="utf-8").read()
    title = re.search(r"^#\s+(.*)$", md, re.M).group(1)
    body = restore_math(convert(extract_math(md)))
    page = (f'<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8">'
            f"<title>{html.escape(title)}</title><style>{CSS}</style></head>\n<body>\n{body}\n</body></html>\n")
    open(dst, "w", encoding="utf-8", newline="\n").write(page)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
