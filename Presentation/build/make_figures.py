"""Generate the slide figures (SVG sources + PNG rasters for PPTX).

Run:  python Presentation/build/make_figures.py
Outputs: Presentation/figures/*.svg and *.png
"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
FIGDIR = os.path.abspath(os.path.join(HERE, "..", "figures"))
CHROME = r"C:/Program Files/Google/Chrome/Application/chrome.exe"
os.makedirs(FIGDIR, exist_ok=True)

NAVY = "#2b4f72"
RUST = "#a0522d"
SAGE = "#4f6f5a"
INK = "#1b1b1b"
GREY = "#8d99a6"
RULE = "#c9cdd2"

FONT = "Times New Roman, Times, serif"


def hdr(w, h):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" '
            f'viewBox="0 0 {w} {h}" font-family="{FONT}">'
            f'<rect width="{w}" height="{h}" fill="#ffffff"/>')


def tb(x, y, t, size=14, fill=INK, anchor="middle", weight="normal", style="normal"):
    return (f'<text x="{x}" y="{y}" font-size="{size}" fill="{fill}" text-anchor="{anchor}" '
            f'font-weight="{weight}" font-style="{style}">{t}</text>')


# --------------------------------------------------------------------------
# Figure 1 - five-stage pipeline with the P1-P5 property mapping
# --------------------------------------------------------------------------
def fig_pipeline():
    W, H = 900, 322
    s = [hdr(W, H)]
    stages = [("IF", "Fetch"), ("ID", "Decode + RF"), ("EX", "DOTP ALU"),
              ("MEM", "Memory"), ("WB", "Commit")]
    bw, bh, y = 142, 70, 122
    xs = [24 + i * 176 for i in range(5)]
    for i, (name, sub) in enumerate(stages):
        x = xs[i]
        s.append(f'<rect x="{x}" y="{y}" width="{bw}" height="{bh}" rx="6" '
                 f'fill="#ffffff" stroke="{NAVY}" stroke-width="1.6"/>')
        s.append(tb(x + bw / 2, y + 32, name, 22, NAVY, weight="bold"))
        s.append(tb(x + bw / 2, y + 54, sub, 13, INK))
        if i < 4:
            x0 = x + bw
            s.append(f'<line x1="{x0 + 2}" y1="{y + bh / 2}" x2="{x0 + 30}" y2="{y + bh / 2}" '
                     f'stroke="{INK}" stroke-width="1.4"/>')
            s.append(f'<polygon points="{x0 + 30},{y + bh / 2 - 5} {x0 + 38},{y + bh / 2} '
                     f'{x0 + 30},{y + bh / 2 + 5}" fill="{INK}"/>')
    # property badges above the stages they constrain
    badges = [(1, "P2", NAVY), (2, "P1  ·  P4", NAVY), (4, "P3", NAVY), (0, "P5", SAGE)]
    for idx, label, col in badges:
        x = xs[idx]
        w = 44 if len(label) <= 2 else 92
        s.append(f'<rect x="{x + bw / 2 - w / 2}" y="70" width="{w}" height="26" rx="4" '
                 f'fill="#ffffff" stroke="{col}" stroke-width="1.3"/>')
        s.append(tb(x + bw / 2, 88, label, 14, col, weight="bold"))
        s.append(f'<line x1="{x + bw / 2}" y1="96" x2="{x + bw / 2}" y2="{y}" '
                 f'stroke="{col}" stroke-width="1" stroke-dasharray="2 3"/>')
    # forwarding arc: WB -> EX
    x_wb, x_ex = xs[4] + bw / 2, xs[2] + bw / 2
    yb = y + bh + 4
    s.append(f'<path d="M {x_wb} {yb} L {x_wb} {yb + 34} L {x_ex} {yb + 34} L {x_ex} {yb + 2}" '
             f'fill="none" stroke="{NAVY}" stroke-width="1.5" stroke-dasharray="5 4"/>')
    s.append(f'<polygon points="{x_ex - 5},{yb + 6} {x_ex},{yb + 1} {x_ex + 5},{yb + 6}" fill="{NAVY}"/>')
    s.append(tb((x_wb + x_ex) / 2, yb + 52, "P4 forwarding: rs1, rs2, old rd  (EX/MEM, MEM/WB)", 13, NAVY))
    # progress bracket under the whole pipeline
    yb2 = yb + 72
    s.append(f'<path d="M {xs[0] + 2} {yb2} L {xs[0] + 2} {yb2 + 12} L {xs[4] + bw - 2} {yb2 + 12} '
             f'L {xs[4] + bw - 2} {yb2}" fill="none" stroke="{SAGE}" stroke-width="1.5"/>')
    s.append(tb(W / 2, yb2 + 30, "P5 completion: an accepted DOTP retires — bounded at 3 cycles", 13, SAGE))
    # squash marker
    s.append(tb(xs[1] + bw / 2, 62, "", 12))
    s.append(tb(W - 20, 22, "squash on flush: instr \u2190 0x00000013 (addi x0,x0,0), rd = 0", 12, RUST, anchor="end"))
    s.append("</svg>")
    return "".join(s)


# --------------------------------------------------------------------------
# Figure 2 - two-track verification workflow
# --------------------------------------------------------------------------
def fig_workflow():
    W, H = 900, 380
    s = [hdr(W, H)]
    def box(x, y, w, h, label, sub=None, col=INK, fill="#ffffff", size=14):
        s.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="5" fill="{fill}" '
                 f'stroke="{col}" stroke-width="1.4"/>')
        if sub:
            s.append(tb(x + w / 2, y + h / 2 - 4, label, size, col, weight="bold"))
            s.append(tb(x + w / 2, y + h / 2 + 14, sub, 11.5, INK))
        else:
            s.append(tb(x + w / 2, y + h / 2 + 5, label, size, col, weight="bold"))
    def arrow(x1, y1, x2, y2, col=INK):
        import math
        s.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{col}" stroke-width="1.3"/>')
        a = math.atan2(y2 - y1, x2 - x1)
        px, py = x2 - 7 * math.cos(a), y2 - 7 * math.sin(a)
        ox, oy = 4 * math.sin(a), -4 * math.cos(a)
        s.append(f'<polygon points="{x2},{y2} {px + ox},{py + oy} {px - ox},{py - oy}" fill="{col}"/>')

    box(20, 16, 250, 54, "Specification", "DOTP semantics, legal encoding", NAVY)
    box(330, 16, 250, 54, "SVA harness", "assertion + monitor ports", NAVY)
    arrow(270, 43, 328, 43)

    s.append(tb(20, 108, "JasperGold FPV 2024.06p002  \u00b7  lab", 14, NAVY, anchor="start", weight="bold"))
    for i, t in enumerate(["analyze -sv12  \u2192  elaborate", "prove -all  (unbounded)", "property table  \u00b7  covers",
                           "counterexample waveform"]):
        box(20, 120 + i * 44, 380, 32, t, None, NAVY, size=12.5)
        if i < 3:
            arrow(210, 152 + i * 44, 210, 162 + i * 44)
    s.append(tb(470, 108, "SymbiYosys  \u00b7  local mirror", 14, RUST, anchor="start", weight="bold"))
    for i, t in enumerate(["read_verilog -formal", "smtbmc bitwuzla  (bmc / prove)", "mutation campaign",
                           "simulation cross-check"]):
        box(470, 120 + i * 44, 380, 32, t, None, RUST, size=12.5)
        if i < 3:
            arrow(660, 152 + i * 44, 660, 162 + i * 44)

    box(150, 318, 600, 42, "Evidence ledger:  run id  \u00b7  commit  \u00b7  assumptions  \u00b7  mode  \u00b7  bound  \u00b7  verdict  \u00b7  log",
        None, INK, fill="#f4f5f6", size=12.5)
    arrow(210, 300, 290, 317)
    arrow(660, 300, 610, 317)

    SAGE_L = "#4f6f5a"
    s.append(f'<path d="M 750 339 L 876 339 L 876 43 L 586 43" fill="none" stroke="{SAGE}" '
             f'stroke-width="1.5" stroke-dasharray="5 4"/>')
    s.append(f'<polygon points="586,43 593,38 593,48" fill="{SAGE}"/>')
    s.append(tb(590, 34, "repair behind a define, then re-run", 12, SAGE, anchor="start", style="italic"))
    s.append("</svg>")
    return "".join(s)


# --------------------------------------------------------------------------
# Figure 3 - instruction-tagged ghost travelling down the pipeline
# --------------------------------------------------------------------------
def fig_ghost():
    W, H = 900, 250
    s = [hdr(W, H)]
    xs = [20, 235, 450, 665]
    labels = ["ID/EX", "EX/MEM", "MEM/WB", "Retire"]
    bw, bh, y = 200, 66, 64
    for i, (x, lab) in enumerate(zip(xs, labels)):
        s.append(f'<rect x="{x}" y="{y}" width="{bw}" height="{bh}" rx="5" fill="#ffffff" '
                 f'stroke="{NAVY}" stroke-width="1.5"/>')
        s.append(tb(x + bw / 2, y + 24, lab, 16, NAVY, weight="bold"))
        s.append(tb(x + bw / 2, y + 44, "(valid, tag, rd, is_dotp)", 12.5, INK))
        if i < 3:
            s.append(f'<line x1="{x + bw + 2}" y1="{y + bh / 2}" x2="{x + bw + 13}" y2="{y + bh / 2}" '
                     f'stroke="{INK}" stroke-width="1.4"/>')
            s.append(f'<polygon points="{x + bw + 13},{y + bh / 2 - 5} {x + bw + 21},{y + bh / 2} '
                     f'{x + bw + 13},{y + bh / 2 + 5}" fill="{INK}"/>')
    s.append(tb(450, 44, "the tag travels with the instruction", 13, INK, style="italic"))
    # squash box
    s.append(f'<rect x="20" y="{y + bh + 30}" width="415" height="46" rx="5" fill="#fbf6f2" '
             f'stroke="{RUST}" stroke-width="1.3"/>')
    s.append(tb(227, y + bh + 50, "squash only at its own ID/EX boundary:", 12.5, RUST))
    s.append(tb(227, y + bh + 67, "instr \u2190 0x00000013  (addi x0,x0,0)   and   rd = 0", 12.5, INK))
    # no-shortcut note
    s.append(f'<rect x="465" y="{y + bh + 30}" width="415" height="46" rx="5" fill="#ffffff" '
             f'stroke="{GREY}" stroke-width="1.2"/>')
    s.append(tb(672, y + bh + 50, "no shortcut clears the ghost:", 12.5, GREY))
    s.append(tb(672, y + bh + 67, "an unrelated write to the same rd cannot retire it", 12.5, INK))
    s.append("</svg>")
    return "".join(s)


# --------------------------------------------------------------------------
# Figure 4 - formal vs directed simulation mutation detection (matplotlib)
# --------------------------------------------------------------------------
def fig_mutation():
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    plt.rcParams.update({
        "font.family": "serif", "font.serif": ["Times New Roman"],
        "font.size": 13, "axes.spines.top": False, "axes.spines.right": False,
        "savefig.dpi": 200,
    })
    rows = ["Formal\n(P1/P2 miters)", "Directed simulation\n(108 instructions)"]
    vals = [10, 6]
    fig, ax = plt.subplots(figsize=(5.6, 2.9))
    y = [1, 0]
    bars = ax.barh(y, vals, height=0.42, color=["#2b4f72", "#8d99a6"])
    for b, v in zip(bars, vals):
        ax.text(v + 0.18, b.get_y() + b.get_height() / 2, f"{v} / 10",
                va="center", ha="left", fontsize=13)
    ax.set_yticks(y)
    ax.set_yticklabels(rows, fontsize=12.5)
    ax.set_xlim(0, 11.6)
    ax.set_xticks([])
    ax.set_xlabel("real defects detected, of 10", fontsize=12)
    for s in ("left", "bottom"):
        ax.spines[s].set_visible(False)
    ax.tick_params(axis="y", length=0)
    fig.text(0.06, 0.02,
             "two equivalent mutants (24-bit truncation, operand swap): both tools correctly report no difference",
             fontsize=9.6, color="#444444")
    fig.subplots_adjust(left=0.30, right=0.99, top=0.97, bottom=0.24)
    out = os.path.join(FIGDIR, "fig_mutation.png")
    fig.savefig(out, facecolor="white")
    plt.close(fig)
    return out


def svg_to_png(svg_path, png_path, w, h, scale=2):
    html = os.path.join(HERE, "_svgwrap.html")
    with open(svg_path, encoding="utf-8") as f:
        svg = f.read()
    with open(html, "w", encoding="utf-8") as f:
        f.write('<!doctype html><html><body style="margin:0;background:#fff">'
                + svg.replace(f'width="{w}" height="{h}"',
                              f'style="width:{w}px;height:{h}px;display:block" width="{w}" height="{h}"',
                              1)
                + "</body></html>")
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                    f"--force-device-scale-factor={scale}",
                    f"--window-size={w},{h}",
                    "--screenshot=" + png_path.replace("\\", "/"),
                    "file:///" + html.replace("\\", "/").replace(" ", "%20")],
                   check=True, capture_output=True)
    os.remove(html)


if __name__ == "__main__":
    figs = [("fig_pipeline", fig_pipeline(), 900, 322),
            ("fig_workflow", fig_workflow(), 900, 380),
            ("fig_ghost", fig_ghost(), 900, 250)]
    for name, svg, w, h in figs:
        p = os.path.join(FIGDIR, name + ".svg")
        with open(p, "w", encoding="utf-8") as f:
            f.write(svg)
        svg_to_png(p, os.path.join(FIGDIR, name + ".png"), w, h)
        print("wrote", p)
    print("wrote", fig_mutation())
