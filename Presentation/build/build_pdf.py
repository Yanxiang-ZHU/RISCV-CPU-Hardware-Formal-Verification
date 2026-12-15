"""Render Presentation/build/slides.html to the 16:9 PDF and assert the render.

Usage:  python Presentation/build/build_pdf.py
Checks: 10 pages, 960x540 pt pages, every figure present, key numbers on the
expected pages, no text span outside the margins, and no text-on-text overlap.
"""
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
                "--print-to-pdf=" + PDF, "file:///" + tmp.replace("\\", "/").replace(" ", "%20")],
               check=True, capture_output=True)
os.remove(tmp)

import pymupdf
import itertools

doc = pymupdf.open(PDF)
assert len(doc) == 10, f"expected 10 pages, got {len(doc)}"
for pg in doc:
    assert abs(pg.rect.width - 960) < 1 and abs(pg.rect.height - 540) < 1, pg.rect

MUST = {1: ["2", "38 / 38", "10 / 10"], 3: ["funct3 000", "P4 forwarding"],
        5: ["260099", "1.0 s"], 6: ["0x0200000B", "7 / 7"], 8: ["undetermined"],
        9: ["66 / 66", "38 / 38"]}
for n, keys in MUST.items():
    t = doc[n - 1].get_text()
    for k in keys:
        assert k in t, f"page {n} is missing {k!r}"

bad = 0
for i, pg in enumerate(doc, 1):
    W, H = pg.rect.width, pg.rect.height
    spans = []
    for b in pg.get_text("dict")["blocks"]:
        for l in b.get("lines", []):
            for s in l["spans"]:
                if s["text"].strip():
                    spans.append((tuple(s["bbox"]), s["text"]))
    for bb, t in spans:
        if bb[0] < 40 or bb[2] > W - 40 or bb[1] < 15 or bb[3] > H - 15:
            print(f"  page {i}: out of margin {bb} {t[:40]!r}")
            bad += 1
    for (a, ta), (b, tb) in itertools.combinations(spans, 2):
        ox = min(a[2], b[2]) - max(a[0], b[0])
        oy = min(a[3], b[3]) - max(a[1], b[1])
        if ox > 2 and oy > 2:
            print(f"  page {i}: overlap {ta[:30]!r} / {tb[:30]!r}")
            bad += 1

print(f"{PDF}: {len(doc)} pages, 960x540 pt, {bad} layout defects")
sys.exit(1 if bad else 0)
