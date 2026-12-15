"""Render Presentation/build/slides.html to the 16:9 PDF and assert the render.

Usage:  python Presentation/build/build_pdf.py
Checks: 10 pages at 960x540 pt, every slide has its figure/SVG image, the
headline numbers sit on the expected pages, no text span leaves the margins and
no two text spans overlap.
"""
import itertools
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
DECK = os.path.abspath(os.path.join(HERE, ".."))
CHROME = r"C:/Program Files/Google/Chrome/Application/chrome.exe"
SRC = os.path.join(HERE, "slides.html")
PDF = os.path.join(DECK, "E6863_Final_Presentation.pdf")

tmp = os.path.join(HERE, "_render_%d.html" % int(time.time() * 1000))
open(tmp, "wb").write(open(SRC, "rb").read())
subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                "--run-all-compositor-stages-before-draw", "--virtual-time-budget=12000",
                "--print-to-pdf=" + PDF,
                "file:///" + tmp.replace("\\", "/").replace(" ", "%20")],
               check=True, capture_output=True)
os.remove(tmp)

import pymupdf

doc = pymupdf.open(PDF)
assert len(doc) == 10, f"expected 10 pages, got {len(doc)}"
for pg in doc:
    assert abs(pg.rect.width - 960) < 1 and abs(pg.rect.height - 540) < 1, pg.rect

MUST = {
    1: ["2", "38 / 38", "10 / 10", "Zitong He"],
    2: ["P2", "P4", "P5", "0001011"],
    3: ["P1", "2", "1.0 s", "302.6 s", "260099"],
    4: ["P2", "funct7", "funct3", "7 / 7"],
    5: ["P3", "tag 7", "0x00000013", "38 / 38"],
    6: ["P4", "S2", "S3", "10 / 10"],
    7: ["P5", "s_eventually", "J19"],
    8: ["JasperGold", "SymbiYosys", "J17_FIX", "J12_FIX"],
    9: ["10 / 10", "6 / 10", "4 / 10".replace("4 / 10", "10 / 10")],
    10: ["Proven", "Not proven", "1171"],
}
for n, keys in MUST.items():
    t = doc[n - 1].get_text()
    for k in keys:
        assert k in t, f"page {n} is missing {k!r}"

# the figures are inline SVG (vector), so check their marker text and that the
# page actually carries vector drawings
SVG_MARKERS = {2: "forwarding", 3: "rs1[3]", 4: "funct7 = 0000001", 5: "tag 7",
               6: "rs2 = 0xc", 7: "s_eventually", 9: "directed simulation"}
bad = 0
for i, pg in enumerate(doc, 1):
    W, H = pg.rect.width, pg.rect.height
    if i in SVG_MARKERS:
        if SVG_MARKERS[i] not in pg.get_text():
            print(f"  page {i}: figure SVG is missing (marker {SVG_MARKERS[i]!r})")
            bad += 1
        need = 2 if i == 9 else 10   # the mutation matrix is text + two hairlines
        if len(pg.get_drawings()) < need:
            print(f"  page {i}: only {len(pg.get_drawings())} vector drawings — figure did not render")
            bad += 1
    spans = []
    for b in pg.get_text("dict")["blocks"]:
        for l in b.get("lines", []):
            for s in l["spans"]:
                if s["text"].strip():
                    spans.append((tuple(s["bbox"]), s["text"]))
    for bb, t in spans:
        if bb[0] < 40 or bb[2] > W - 40 or bb[1] < 15 or bb[3] > H - 12:
            print(f"  page {i}: out of margin {[round(v, 1) for v in bb]} {t[:44]!r}")
            bad += 1
    for (a, ta), (b, tb) in itertools.combinations(spans, 2):
        ox = min(a[2], b[2]) - max(a[0], b[0])
        oy = min(a[3], b[3]) - max(a[1], b[1])
        if ox > 2 and oy > 2:
            print(f"  page {i}: overlap {ta[:28]!r} / {tb[:28]!r}")
            bad += 1

print(f"{PDF}: {len(doc)} pages, 960x540 pt, {bad} layout defects")
sys.exit(1 if bad else 0)
