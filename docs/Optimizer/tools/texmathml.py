"""Tiny LaTeX-subset -> MathML Core converter for the tuner docs (no dependencies).

Covers what docs/Optimizer/scan_parameters_equations.md uses: \\frac, \\text, \\mathbf,
\\mathsf, \\left/\\right, sub/superscripts, \\sum, Greek, common relations and spaces.
Bold and sans-serif letters become Unicode math alphanumerics (MathML Core ignores
mathvariant other than 'normal'). Unknown commands raise an error, never pass silently.
"""
import html
import re

GREEK = {"alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "eta": "η",
         "theta": "θ", "lambda": "λ", "mu": "μ", "pi": "π", "rho": "ρ", "sigma": "σ",
         "tau": "τ", "varphi": "φ", "phi": "ϕ", "omega": "ω", "Gamma": "Γ", "Delta": "Δ",
         "Sigma": "Σ", "Omega": "Ω", "Phi": "Φ",
         # added for the Milestone 8 pages
         "varepsilon": "ε", "xi": "ξ", "nu": "ν", "kappa": "κ", "chi": "χ", "psi": "ψ",
         "Lambda": "Λ", "Theta": "Θ", "Psi": "Ψ"}
OPS = {"le": "≤", "ge": "≥", "ne": "≠", "to": "→", "pm": "±", "times": "×", "cdot": "·",
       "dots": "…", "ldots": "…", "propto": "∝", "Longleftrightarrow": "⟺", "approx": "≈",
       "infty": "∞", "lvert": "|", "rvert": "|", "lVert": "‖", "rVert": "‖", "%": "%",
       "angle": "∠", "in": "∈", "Rightarrow": "⇒",
       # added for the Milestone 8 pages
       "leftarrow": "←", "gets": "←", "gg": "≫", "ll": "≪", "sim": "∼", "mid": "∣",
       "cdots": "⋯", "geq": "≥", "leq": "≤", "neq": "≠", "|": "‖", "ast": "∗",
       "lfloor": "⌊", "rfloor": "⌋", "lceil": "⌈", "rceil": "⌉", "forall": "∀"}
FUNCS = {"log", "max", "min", "arg", "sin", "cos", "exp",
         "ln", "det", "mod", "asin", "arccos", "median", "mean"}   # the last seven added for Milestone 8
ACCENTS = {"hat": "^", "tilde": "~", "bar": "¯"}     # added for Milestone 8
LETTERS = {"ell": "ℓ"}                                # added for Milestone 8
BIG = {"sum": "∑"}
SPACES = {",": "0.167em", "quad": "1em", "qquad": "2em", ";": "0.278em", " ": "0.25em"}
TOKEN = re.compile(r"\\[a-zA-Z]+|\\.|[{}^_]|\d+(?:\.\d+)?|[a-zA-Z]|\s+|.", re.S)


def styled(ch, style):
    if style == "bold" and ch.isalpha() and ch.isascii():
        base = 0x1D400 if ch.isupper() else 0x1D41A
        return chr(base + ord(ch.upper() if ch.isupper() else ch) - (ord("A") if ch.isupper() else ord("a")))
    if style == "sans" and ch.isalpha() and ch.isascii():
        base = 0x1D5A0 if ch.isupper() else 0x1D5BA
        return chr(base + ord(ch) - (ord("A") if ch.isupper() else ord("a")))
    return ch


class Parser:
    def __init__(self, tex, display):
        self.toks = [t for t in TOKEN.findall(tex)]
        self.i = 0
        self.display = display

    def peek(self):
        while self.i < len(self.toks) and self.toks[self.i].isspace():
            self.i += 1
        return self.toks[self.i] if self.i < len(self.toks) else None

    def take(self):
        t = self.peek()
        self.i += 1
        return t

    def raw_group(self):
        if self.take() != "{":
            raise ValueError("expected {")
        depth, out = 1, []
        while True:
            t = self.toks[self.i]; self.i += 1
            if t == "{": depth += 1
            elif t == "}":
                depth -= 1
                if depth == 0: return "".join(out)
            out.append(t)

    def expr(self, style=None, stop=("}",)):
        nodes = []
        while True:
            t = self.peek()
            if t is None or t in stop:
                return nodes
            nodes.append(self.scripted(style))

    def fence(self, d):
        d = OPS.get(d[1:], d[1:]) if d.startswith("\\") else d
        if d == ".":
            return ""
        return f'<mo stretchy="true" fence="true" lspace="0" rspace="0">{html.escape(d)}</mo>'

    def scripted(self, style):
        start = self.peek()
        base = self.atom(style)
        sub = sup = None
        while self.peek() in ("^", "_"):
            op = self.take()
            arg = self.atom(style)
            if op == "^": sup = arg
            else: sub = arg
        under = self.display and start in ("\\sum", "\\max", "\\min")
        if sub and sup:
            tag = "munderover" if under else "msubsup"
            return f"<{tag}>{base}{sub}{sup}</{tag}>"
        if sub:
            tag = "munder" if under else "msub"
            return f"<{tag}>{base}{sub}</{tag}>"
        if sup:
            return f"<msup>{base}{sup}</msup>"
        return base

    def group(self, style):
        self.take()  # {
        nodes = self.expr(style)
        if self.take() != "}":
            raise ValueError("unbalanced {")
        return "<mrow>" + "".join(nodes) + "</mrow>"

    def atom(self, style):
        t = self.peek()
        if t == "{":
            return self.group(style)
        self.take()
        if t.startswith("\\"):
            name = t[1:]
            if name == "frac":
                return f"<mfrac>{self.atom(style)}{self.atom(style)}</mfrac>"
            if name == "sqrt":
                return f"<msqrt>{self.atom(style)}</msqrt>"
            if name == "text":
                return f"<mtext>{html.escape(self.raw_group())}</mtext>"
            if name in ("mathbf", "mathsf"):
                return self.atom("bold" if name == "mathbf" else "sans")
            if name in ACCENTS:
                return (f'<mover accent="true">{self.atom(style)}'
                        f'<mo stretchy="false">{ACCENTS[name]}</mo></mover>')
            if name in ("mathrm", "operatorname"):
                return f'<mi mathvariant="normal">{html.escape(self.raw_group())}</mi>'
            if name in LETTERS:
                return f"<mi>{LETTERS[name]}</mi>"
            if name == "left":
                # \left X ... \right Y in its own mrow, so the fences stretch to
                # the enclosed content only.
                opening = self.fence(self.take())
                inner = self.expr(style, stop=("\\right",))
                if self.take() != "\\right":
                    raise ValueError("\\left without \\right")
                closing = self.fence(self.take())
                return "<mrow>" + opening + "".join(inner) + closing + "</mrow>"
            if name in GREEK:
                ch = GREEK[name]
                variant = ' mathvariant="normal"' if ch.isupper() else ""
                return f"<mi{variant}>{ch}</mi>"
            if name in OPS:
                ch = OPS[name]
                if ch in "|‖":   # plain \lvert etc.: no stretching, tight like a bracket
                    return f'<mo stretchy="false" lspace="0" rspace="0">{ch}</mo>'
                return f"<mo>{html.escape(ch)}</mo>"
            if name in FUNCS:
                return f'<mrow><mspace width="0.167em"/><mi>{name}</mi></mrow>'   # thin space as in LaTeX
            if name in BIG:
                return f'<mo largeop="true" movablelimits="false">{BIG[name]}</mo>'
            if name in SPACES:
                return f'<mspace width="{SPACES[name]}"/>'
            raise ValueError(f"unsupported LaTeX command \\{name}")
        if re.match(r"\d", t):
            return f"<mn>{t}</mn>"
        if t.isalpha():
            ch = styled(t, style)
            variant = ' mathvariant="normal"' if style in ("bold", "sans") else ""
            return f"<mi{variant}>{ch}</mi>"
        if t in "^_":
            raise ValueError("dangling script")
        ch = {"-": "−", "'": "′"}.get(t, t)
        if ch == "°":
            return "<mi mathvariant=\"normal\">°</mi>"
        if ch in "()[]":
            return f'<mo stretchy="false">{ch}</mo>'
        return f"<mo>{html.escape(ch)}</mo>"


def to_mathml(tex, display=False):
    p = Parser(tex, display)
    nodes = p.expr()
    if p.peek() is not None:
        raise ValueError(f"unparsed tail in: {tex}")
    mode = ' display="block"' if display else ""
    return f'<math xmlns="http://www.w3.org/1998/Math/MathML"{mode}><mrow>{"".join(nodes)}</mrow></math>'
