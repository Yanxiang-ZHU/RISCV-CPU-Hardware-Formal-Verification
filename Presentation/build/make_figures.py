"""Build the slide figures (SVG, 1160 px wide, bright palette).

Run:  python Presentation/build/make_figures.py
Outputs: Presentation/figures/*.svg  (and *@2x.png for the PPTX edition)
"""
import os
import subprocess
from PIL import ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FIGDIR = os.path.abspath(os.path.join(HERE, "..", "figures"))
CHROME = r"C:/Program Files/Google/Chrome/Application/chrome.exe"
os.makedirs(FIGDIR, exist_ok=True)

# ---------------------------------------------------------------- palette
INK   = "#1F2328"
MUT   = "#6B7280"
WHITE = "#FFFFFF"

RED,    RED_T,    RED_D    = "#E4572E", "#FFE3DA", "#C23B18"
TEAL,   TEAL_T,   TEAL_D   = "#2A9D8F", "#D9F4EE", "#1F7A70"
AMBER,  AMBER_T,  AMBER_D  = "#F2A541", "#FFF0D2", "#C9822A"
PURPLE, PURPLE_T, PURPLE_D = "#7D5BA6", "#EEE5F8", "#5E4086"
GREEN,  GREEN_T,  GREEN_D  = "#4C956C", "#DCF1E3", "#2F7348"
CYAN,   CYAN_T,   CYAN_D   = "#3FA9CC", "#D9F1FA", "#2B7F9C"

SERIF = "Times New Roman, Times, serif"
MONO  = "Consolas, Courier New, monospace"

_FONT = {}
_FONT_PATH = {
    ("serif", False, False): r"C:/Windows/Fonts/times.ttf",
    ("serif", True, False):  r"C:/Windows/Fonts/timesbd.ttf",
    ("serif", False, True):  r"C:/Windows/Fonts/timesi.ttf",
    ("mono", False, False):  r"C:/Windows/Fonts/consola.ttf",
    ("mono", True, False):   r"C:/Windows/Fonts/consolab.ttf",
}


def tw(s, size, bold=False, italic=False, mono=False):
    key = (mono, bold, italic) if not mono else ("mono", bold, False)
    key = (key[0] if not mono else "mono", bold, italic)
    k = (key, size)
    if k not in _FONT:
        _FONT[k] = ImageFont.truetype(_FONT_PATH[key], size)
    return _FONT[k].getlength(s)


def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


class Fig:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.e = []

    def raw(self, s):
        self.e.append(s)

    def rect(self, x, y, w, h, fill="none", stroke=None, rx=0, sw=2, dash=None):
        a = (f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{rx}" '
             f'fill="{fill}"')
        if stroke:
            a += f' stroke="{stroke}" stroke-width="{sw}"'
        if dash:
            a += f' stroke-dasharray="{dash}"'
        self.raw(a + "/>")

    def txt(self, x, y, s, size=15, fill=INK, anchor="start", bold=False,
            italic=False, mono=False, family=None, rotate=None):
        fam = family or (MONO if mono else SERIF)
        a = (f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" fill="{fill}" '
             f'text-anchor="{anchor}" font-family="{fam}"')
        if bold:
            a += ' font-weight="bold"'
        if italic:
            a += ' font-style="italic"'
        if rotate:
            a += f' transform="rotate({rotate} {x:.1f} {y:.1f})"'
        self.raw(a + f'>{esc(s)}</text>')

    def mid(self, cx, cy, s, size=15, fill=INK, bold=False, mono=False, italic=False):
        self.txt(cx, cy + size * 0.35, s, size, fill, "middle", bold, italic, mono)

    def line(self, x1, y1, x2, y2, col=INK, sw=2, dash=None):
        a = f'<line x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}" stroke="{col}" stroke-width="{sw}"'
        if dash:
            a += f' stroke-dasharray="{dash}"'
        self.raw(a + "/>")

    def path(self, pts, col=INK, sw=2, dash=None, arrow_at_end=False, head=9):
        if arrow_at_end and len(pts) >= 2:
            (x1, y1), (x2, y2) = pts[-2], pts[-1]
            import math
            a = math.atan2(y2 - y1, x2 - x1)
            x2s, y2s = x2 - head * math.cos(a), y2 - head * math.sin(a)
            pts = pts[:-1] + [(x2s, y2s)]
            ox, oy = head * 0.45 * math.sin(a), -head * 0.45 * math.cos(a)
            self.raw(f'<polygon points="{x2:.1f},{y2:.1f} {x2s + ox:.1f},{y2s + oy:.1f} '
                     f'{x2s - ox:.1f},{y2s - oy:.1f}" fill="{col}"/>')
        d = "M " + " L ".join(f"{x:.1f} {y:.1f}" for x, y in pts)
        a = f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{sw}" stroke-linejoin="round"'
        if dash:
            a += f' stroke-dasharray="{dash}"'
        self.raw(a + "/>")

    def arrow(self, x1, y1, x2, y2, col=INK, sw=2, head=10, dash=None):
        import math
        a = math.atan2(y2 - y1, x2 - x1)
        x2s, y2s = x2 - head * math.cos(a), y2 - head * math.sin(a)
        self.line(x1, y1, x2s, y2s, col, sw, dash)
        ox, oy = head * 0.45 * math.sin(a), -head * 0.45 * math.cos(a)
        self.raw(f'<polygon points="{x2:.1f},{y2:.1f} {x2s + ox:.1f},{y2s + oy:.1f} '
                 f'{x2s - ox:.1f},{y2s - oy:.1f}" fill="{col}"/>')

    def circle(self, cx, cy, r, fill, stroke=None, sw=2):
        a = f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{r:.1f}" fill="{fill}"'
        if stroke:
            a += f' stroke="{stroke}" stroke-width="{sw}"'
        self.raw(a + "/>")

    def svg(self):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.w}" height="{self.h}" '
                f'viewBox="0 0 {self.w} {self.h}">'
                f'<rect width="{self.w}" height="{self.h}" fill="#FFFFFF"/>'
                + "".join(self.e) + "</svg>")

    def save(self, name):
        p = os.path.join(FIGDIR, name + ".svg")
        open(p, "w", encoding="utf-8").write(self.svg())
        return p


def svg_to_png(svg_path, png_path, w, h, scale=2.5):
    html = os.path.join(HERE, "_svgwrap.html")
    svg = open(svg_path, encoding="utf-8").read()
    open(html, "w", encoding="utf-8").write(
        '<!doctype html><html><body style="margin:0;background:#fff">'
        + svg.replace(f'width="{w}" height="{h}"',
                      f'style="width:{w}px;height:{h}px;display:block" width="{w}" height="{h}"', 1)
        + "</body></html>")
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                    f"--force-device-scale-factor={scale}", f"--window-size={w},{h}",
                    "--screenshot=" + png_path.replace("\\", "/"),
                    "file:///" + html.replace("\\", "/").replace(" ", "%20")],
                   check=True, capture_output=True)
    os.remove(html)


# =====================================================================
# 1. target: the pipeline and where P1-P5 attach
# =====================================================================
def fig_target():
    W, H = 1160, 352
    f = Fig(W, H)
    stages = [("IF", "fetch", CYAN_T, CYAN), ("ID", "decode", RED_T, RED),
              ("EX", "DOTP ALU", AMBER_T, AMBER), ("MEM", "memory", GREEN_T, GREEN),
              ("WB", "writeback", PURPLE_T, PURPLE)]
    bw, bh, gap = 196, 112, 32
    x0 = (W - (5 * bw + 4 * gap)) / 2
    y = 96
    xs = [x0 + i * (bw + gap) for i in range(5)]
    for i, (nm, sub, tint, col) in enumerate(stages):
        x = xs[i]
        f.rect(x, y, bw, bh, fill=tint, stroke=col, rx=10, sw=2.5)
        f.mid(x + bw / 2, y + 42, nm, 30, col, bold=True)
        f.mid(x + bw / 2, y + 80, sub, 15, INK)
        if i < 4:
            f.arrow(x + bw + 3, y + bh / 2, xs[i + 1] - 3, y + bh / 2, INK, 2.5, 11)

    def badge(cx, cy, label, col):
        f.circle(cx, cy, 21, col)
        f.mid(cx, cy, label, 16, WHITE, bold=True)

    badge(xs[1] + bw / 2, 48, "P2", RED)
    badge(xs[2] + bw / 2 - 30, 48, "P1", AMBER_D)
    badge(xs[2] + bw / 2 + 30, 48, "P4", TEAL)
    badge(xs[4] + bw / 2, 48, "P3", PURPLE)

    # forwarding arc WB -> EX
    xw, xe = xs[4] + bw / 2, xs[2] + bw / 2
    yb = y + bh
    f.path([(xw, yb + 2), (xw, yb + 30), (xe, yb + 30), (xe, yb + 4)],
           col=CYAN_D, sw=2.2, dash="6 5", arrow_at_end=True, head=10)
    f.txt((xw + xe) / 2, yb + 22, "forwarding", 15, CYAN_D, "middle", italic=True)

    # P5 bracket
    ybr = yb + 58
    f.line(x0, ybr + 12, x0, ybr, INK, 2)
    f.line(x0, ybr, x0 + 5 * bw + 4 * gap, ybr, INK, 2)
    f.line(x0 + 5 * bw + 4 * gap, ybr, x0 + 5 * bw + 4 * gap, ybr + 12, INK, 2)
    badge(x0 + 22, ybr + 38, "P5", TEAL)
    f.txt(x0 + 54, ybr + 45, "an accepted DOTP retires three cycles later", 17, INK, "start")
    return f.save("fig_target")


# =====================================================================
# 2. P1: 4-lane datapath + golden comparison
# =====================================================================
def fig_p1():
    W, H = 1160, 300
    f = Fig(W, H)
    ys = [88, 143, 198, 253]
    f.txt(116, 60, "rs1", 17, INK, "middle", italic=True)
    f.txt(298, 60, "rs2", 17, INK, "middle", italic=True)
    for i, yc in enumerate(ys):
        f.rect(70, yc - 19, 92, 38, fill=AMBER_T, stroke=AMBER, rx=7, sw=1.8)
        f.mid(116, yc, f"rs1[{3 - i}]", 15, AMBER_D)
        f.circle(206, yc, 17, WHITE, stroke=INK, sw=1.8)
        f.mid(206, yc, "x", 16, INK, bold=True)
        f.rect(250, yc - 19, 92, 38, fill=TEAL_T, stroke=TEAL, rx=7, sw=1.8)
        f.mid(296, yc, f"rs2[{3 - i}]", 15, TEAL_D)
        f.line(342, yc, 380, yc, INK, 1.8)
    f.line(380, ys[0], 380, ys[-1], INK, 1.8)
    f.arrow(380, (ys[0] + ys[-1]) / 2, 404, (ys[0] + ys[-1]) / 2, INK, 1.8, 9)
    f.rect(404, 76, 118, 196, fill=AMBER_T, stroke=AMBER, rx=10, sw=2.2)
    f.mid(463, 152, "\u03a3", 44, AMBER_D, bold=True)
    f.mid(463, 212, "4 products", 14, AMBER_D)
    f.arrow(524, 174, 546, 174, INK, 1.8, 9)
    f.circle(590, 174, 40, TEAL_T, stroke=TEAL, sw=2.2)
    f.mid(590, 172, "+ rd", 17, TEAL_D, bold=True)
    f.arrow(632, 174, 660, 174, INK, 1.8, 9)
    f.rect(660, 134, 118, 80, fill=PURPLE_T, stroke=PURPLE, rx=10, sw=2.2)
    f.mid(719, 174, "rd'", 32, PURPLE_D, bold=True)

    # golden comparison, right
    f.rect(840, 78, 150, 58, fill=WHITE, stroke=INK, rx=8, sw=1.8)
    f.mid(915, 107, "DUT ALU", 17, INK, bold=True)
    f.rect(840, 212, 150, 58, fill=WHITE, stroke=INK, rx=8, sw=1.8)
    f.mid(915, 241, "golden model", 16, INK, bold=True)
    f.circle(1062, 174, 28, GREEN_T, stroke=GREEN, sw=2.5)
    f.mid(1062, 174, "=", 26, GREEN_D, bold=True)
    f.arrow(992, 116, 1038, 158, INK, 1.8, 9)
    f.arrow(992, 232, 1038, 190, INK, 1.8, 9)
    f.mid(1062, 232, "proven", 17, GREEN_D, bold=True)
    f.mid(1062, 254, "2^96 inputs", 14, MUT)
    return f.save("fig_p1")


# =====================================================================
# 3. P2: the instruction word, the two witnesses
# =====================================================================
def fig_p2():
    W, H = 1160, 468
    f = Fig(W, H)
    fields = [(31, 25, "funct7", PURPLE, PURPLE_T), (24, 20, "rs2", CYAN, CYAN_T),
              (19, 15, "rs1", TEAL, TEAL_T), (14, 12, "funct3", RED, RED_T),
              (11, 7, "rd", AMBER, AMBER_T), (6, 0, "opcode", GREEN, GREEN_T)]
    bw = 30
    x0 = 100

    def field_x(hi, lo):
        return x0 + (31 - hi) * bw, (hi - lo + 1) * bw

    # generic word
    for hi, lo, nm, col, tint in fields:
        x, w = field_x(hi, lo)
        f.rect(x, 78, w, 52, fill=tint, stroke=col, rx=4, sw=1.8)
        f.txt(x + w / 2, 66, nm, 15, col, "middle", bold=True)
    f.txt(x0 - 12, 112, "fields", 14, MUT, "end")

    # original vs repaired checks
    checks_orig = {"opcode": True, "funct3": True, "funct7": False}
    checks_new = {"opcode": True, "funct3": True, "funct7": True}
    for row, (lab, chk, y) in enumerate([("original", checks_orig, 158),
                                        ("repaired", checks_new, 188)]):
        f.txt(x0 - 12, y + 6, lab, 14, MUT, "end")
        for hi, lo, nm, col, tint in fields:
            x, w = field_x(hi, lo)
            if nm in chk:
                ok = chk[nm]
                f.txt(x + w / 2, y + 6, "\u2713" if ok else "\u2717", 18,
                      GREEN_D if ok else RED_D, "middle", bold=True)
            else:
                f.txt(x + w / 2, y + 5, "\u00b7", 18, MUT, "middle")

    def witness(val, y, bad_field, note):
        f.txt(x0, y - 12, f"0x{val:08X}  \u2192  DOTP", 19, INK, "start", bold=True, mono=True)
        bits = format(val, "032b")
        for i, b in enumerate(bits):
            bx = x0 + i * bw
            f.rect(bx, y, bw, 46, fill=WHITE, stroke="#E3E6EA", sw=1)
            f.txt(bx + bw / 2, y + 30, b, 16, INK, "middle", mono=True)
        for hi, lo, nm, col, tint in fields:
            if nm == bad_field:
                x, w = field_x(hi, lo)
                f.rect(x - 3, y - 4, w + 6, 54, fill="none", stroke=RED_D, rx=4, sw=3)
                f.txt(x + w / 2, y + 68, note, 16, RED_D, "middle", bold=True)

    witness(0x0200000B, 236, "funct7", "funct7 = 0000001 \u2014 must be 0000000")
    witness(0x4200500B, 366, "funct3", "funct3 = 101 \u2014 must be 000")
    return f.save("fig_p2")


# =====================================================================
# 4. P3: instruction-tagged ghost + squash
# =====================================================================
def fig_p3():
    W, H = 1160, 316
    f = Fig(W, H)
    boxes = [("ID/EX", RED_T, RED), ("EX/MEM", AMBER_T, AMBER),
             ("MEM/WB", GREEN_T, GREEN), ("retire", PURPLE_T, PURPLE)]
    bw, bh, gap = 230, 100, 60
    x0 = 30
    y = 52
    xs = [x0 + i * (bw + gap) for i in range(4)]
    for i, (nm, tint, col) in enumerate(boxes):
        x = xs[i]
        f.rect(x, y, bw, bh, fill=tint, stroke=col, rx=10, sw=2.5)
        f.mid(x + bw / 2, y + 32, nm, 21, col, bold=True)
        # tag pill
        f.rect(x + bw / 2 - 82, y + 52, 164, 32, fill=col, rx=16)
        f.mid(x + bw / 2, y + 68, "tag 7 \u00b7 rd x5", 14, WHITE, bold=True)
        if i < 3:
            f.arrow(x + bw + 2, y + bh / 2, xs[i + 1] - 2, y + bh / 2, INK, 2.5, 11)

    # squash strip
    f.rect(x0, 196, 520, 82, fill=RED_T, stroke=RED, rx=10, sw=2.2)
    f.mid(x0 + 260, 222, "flush at ID/EX: instr \u2192 0x00000013 (addi x0,x0,0)", 16, RED_D)
    f.mid(x0 + 260, 250, "rd = 0 \u2192 never a write to a real register", 16, RED_D)

    f.rect(596, 196, 534, 82, fill=GREEN_T, stroke=GREEN, rx=10, sw=2.2)
    f.mid(863, 222, "x0: three read muxes + write gate (we \u2227 rd \u2260 0)", 16, GREEN_D)
    f.mid(863, 250, "the ghost clears only on this instruction's own writeback", 16, GREEN_D)
    return f.save("fig_p3")


# =====================================================================
# 5. P4: forwarding, with the S2 counterexample values
# =====================================================================
def fig_p4():
    W, H = 1160, 316
    f = Fig(W, H)
    boxes = [(90, "EX", "dotp x7, x4, x4", AMBER_T, AMBER),
             (450, "MEM", "branch target = 0xc", RED_T, RED),
             (810, "WB", "jal link = PC+4 = 0x8", GREEN_T, GREEN)]
    y, bw, bh = 40, 220, 74
    for x, nm, sub, tint, col in boxes:
        f.rect(x, y, bw, bh, fill=tint, stroke=col, rx=9, sw=2.2)
        f.mid(x + bw / 2, y + 24, nm, 19, col, bold=True)
        f.mid(x + bw / 2, y + 52, sub, 15, INK)
    for (xa, _, _, _, _), (xb, _, _, _, _) in zip(boxes, boxes[1:]):
        f.arrow(xa + bw + 2, y + bh / 2, xb - 2, y + bh / 2, INK, 2.5, 11)

    # operand slots
    f.rect(120, 218, 250, 64, fill=GREEN_T, stroke=GREEN, rx=10, sw=2.4)
    f.mid(245, 250, "rs1 = 0x8  \u2713", 21, GREEN_D, bold=True)
    f.rect(430, 218, 330, 64, fill=RED_T, stroke=RED, rx=10, sw=2.4)
    f.mid(595, 250, "rs2 = 0xc  \u2717  (must be 0x8)", 20, RED_D, bold=True)

    # WB -> rs1 : the jump result (correct)
    f.path([(920, y + bh + 2), (920, 168), (245, 168), (245, 214)],
           col=GREEN, sw=2.4, arrow_at_end=True, head=11)
    # MEM -> rs2 : the branch target (wrong)
    f.arrow(560, y + bh + 2, 560, 214, RED, 2.4, 11)
    # WB -> rs2 : the value that rs2 should have taken
    f.path([(960, y + bh + 2), (960, 190), (700, 190), (700, 214)],
           col=GREEN, sw=2, dash="6 5", arrow_at_end=True, head=10)
    return f.save("fig_p4")


# =====================================================================
# 6. P5: three cycles, and the liveness question
# =====================================================================
def fig_p5():
    W, H = 1160, 286
    f = Fig(W, H)
    cw, x0 = 212, 70
    centers = [x0 + c * cw + cw / 2 for c in range(5)]
    pills = [(0, "accept_dotp", WHITE, INK, INK), (1, "EX", AMBER_T, AMBER, AMBER_D),
             (2, "MEM", GREEN_T, GREEN, GREEN_D), (3, "writeback", TEAL_T, TEAL, TEAL_D)]
    for c, lab, tint, col, tcol in pills:
        cx = centers[c]
        f.txt(cx, 60, f"cycle {c}", 14, MUT, "middle")
        f.rect(cx - 86, 74, 172, 54, fill=tint, stroke=col, rx=27, sw=2.4)
        f.mid(cx, 101, lab, 17, tcol, bold=True)
    # 3-cycle span
    yspan = 168
    f.line(centers[0], yspan, centers[3], yspan, TEAL_D, 2.2)
    f.arrow(centers[0] + 40, yspan, centers[0], yspan, TEAL_D, 2.2, 10)
    f.arrow(centers[3] - 40, yspan, centers[3], yspan, TEAL_D, 2.2, 10)
    f.txt((centers[0] + centers[3]) / 2, yspan - 12, "accept_dotp |-> ##3 writeback", 17,
          TEAL_D, "middle", bold=True)
    # liveness question
    yl = 228
    f.line(x0 + 10, yl, x0 + 4 * cw + cw - 20, yl, AMBER_D, 2, dash="7 6")
    f.txt(x0 + 2 * cw, yl + 26, "s_eventually (writeback)  \u2014  undetermined at the 120 s limit",
          16, AMBER_D, "middle", italic=True)
    return f.save("fig_p5")


# =====================================================================
# 7. mutation matrix: formal vs directed simulation
# =====================================================================
def fig_mutation():
    W, H = 1160, 496
    f = Fig(W, H)
    rows = [
        ("A1_zero_ext", "zero extension instead of sign extension", "caught", "caught"),
        ("A2_acc_dropped", "accumulator dropped", "caught", "caught"),
        ("A3_lane_shift", "lane pairing shifted", "caught", "caught"),
        ("A4_trunc24", "adder tree truncated to 24 bits", "eq", "eq"),
        ("A5_trunc16", "adder tree truncated to 16 bits", "caught", "missed"),
        ("A6_swap_xy", "operand order swapped", "eq", "eq"),
        ("A7_unsigned_mul", "unsigned products", "caught", "caught"),
        ("C1_alu_src", "decode sets alu_src = 1", "caught", "caught"),
        ("C2_no_writeback", "decode drops reg_write", "caught", "caught"),
        ("C3_illegal_wb", "default case asserts reg_write", "caught", "missed"),
        ("C4_rs_swap", "rs1 / rs2 from the wrong bits", "caught", "missed"),
        ("C5_spurious_load", "decode sets mem_read", "caught", "missed"),
    ]
    x_name, x_desc, x_f, x_s = 40, 250, 720, 880
    yh = 56
    f.txt(x_name, yh, "mutant", 14, MUT)
    f.txt(x_desc, yh, "change", 14, MUT)
    f.txt(x_f, yh, "formal", 15, INK, "middle", bold=True)
    f.txt(x_s, yh, "directed simulation", 15, INK, "middle", bold=True)
    f.line(x_name, yh + 8, 1060, yh + 8, "#E3E6EA", 1.5)

    y = 92
    step = 29
    for nm, desc, rf, rs in rows:
        f.txt(x_name, y, nm, 15, INK, "start", mono=True)
        f.txt(x_desc, y, desc, 14, MUT)
        for x, r in ((x_f, rf), (x_s, rs)):
            if r == "caught":
                f.txt(x, y + 1, "\u2713", 15, GREEN_D, "middle", bold=True)
            elif r == "missed":
                f.txt(x, y + 1, "\u2717", 15, RED_D, "middle", bold=True)
            else:
                f.txt(x, y + 1, "\u2261", 15, MUT, "middle")
        y += step
    ybot = y + 10
    f.line(x_name, ybot - 10, 1060, ybot - 10, "#E3E6EA", 1.5)
    f.txt(x_f, ybot + 26, "10 / 10", 21, GREEN_D, "middle", bold=True)
    f.txt(x_s, ybot + 26, "6 / 10", 21, RED_D, "middle", bold=True)
    f.txt(x_name, ybot + 26, "\u2261  equivalent mutant \u2014 both tools report no difference",
          13, MUT)
    return f.save("fig_mutation")


if __name__ == "__main__":
    built = [fig_target(), fig_p1(), fig_p2(), fig_p3(), fig_p4(), fig_p5(), fig_mutation()]
    for p in built:
        print("wrote", p)
    # rasterise for the PPTX edition
    for name, w, h in [("fig_target", 1160, 352), ("fig_p1", 1160, 300), ("fig_p2", 1160, 468),
                       ("fig_p3", 1160, 316), ("fig_p4", 1160, 316), ("fig_p5", 1160, 286),
                       ("fig_mutation", 1160, 496)]:
        svg_to_png(os.path.join(FIGDIR, name + ".svg"),
                   os.path.join(FIGDIR, name + "@2x.png"), w, h)
    print("rasters done")
