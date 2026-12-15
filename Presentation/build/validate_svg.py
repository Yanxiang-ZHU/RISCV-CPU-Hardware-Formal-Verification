"""Validate the slide figures: text stays inside the canvas and no two text
spans overlap.  Run: python Presentation/build/validate_svg.py"""
import itertools
import os
import sys

import pymupdf

FIGDIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "figures"))
NAMES = ["fig_target", "fig_p1", "fig_p2", "fig_p3", "fig_p4", "fig_p5", "fig_mutation"]

bad = 0
for nm in NAMES:
    doc = pymupdf.open(os.path.join(FIGDIR, nm + ".svg"))
    pg = doc[0]
    W, H = pg.rect.width, pg.rect.height
    spans = []
    for b in pg.get_text("dict")["blocks"]:
        for l in b.get("lines", []):
            for s in l["spans"]:
                if s["text"].strip():
                    spans.append((tuple(s["bbox"]), s["text"]))
    out = [t for bb, t in spans if bb[0] < -1 or bb[2] > W + 1 or bb[1] < -1 or bb[3] > H + 1]
    ov = []
    for (a, ta), (b, tb) in itertools.combinations(spans, 2):
        ox = min(a[2], b[2]) - max(a[0], b[0])
        oy = min(a[3], b[3]) - max(a[1], b[1])
        if ox > 2 and oy > 2:
            ov.append((ta[:34], tb[:34]))
    print(f"{nm:14s} {W:.0f}x{H:.0f}  spans={len(spans):3d}  out={len(out)}  overlaps={len(ov)}")
    for t in out:
        print("    OUT:", repr(t[:60]))
    for a, b in ov:
        print("    OVL:", repr(a), "/", repr(b))
    bad += len(out) + len(ov)

sys.exit(1 if bad else 0)
