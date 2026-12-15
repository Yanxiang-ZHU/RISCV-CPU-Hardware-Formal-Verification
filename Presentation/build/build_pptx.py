"""Build the editable PPTX edition from the rendered PDF.

Each slide is placed as a full-bleed 16:9 picture of the PDF page (so the
design is exactly what the PDF shows) and carries its speaker notes.
Requires: E6863_Final_Presentation.pdf from build_pdf.py.

Usage:  python Presentation/build/build_pptx.py
"""
import os

import pymupdf
from pptx import Presentation
from pptx.util import Inches, Emu

HERE = os.path.dirname(os.path.abspath(__file__))
DECK = os.path.abspath(os.path.join(HERE, ".."))
PDF = os.path.join(DECK, "E6863_Final_Presentation.pdf")
OUT = os.path.join(DECK, "E6863_Final_Presentation.pptx")
PAGES = os.path.join(HERE, "_pages")
os.makedirs(PAGES, exist_ok=True)

NOTES = [
    "Five properties on one custom instruction, checked by two independent tools. The claim is not that the CPU was verified — it is exactly what was proven, at what bound, and what stayed open.",
    "DOTP reads rs1, rs2 and the old rd, and writes one accumulated result back. Baseline is a five-stage RV32I core. The property map shows where each obligation attaches: P2 to decode, P1 to the ALU, P4 to the operand selection feeding that ALU, P3 to writeback, P5 to retirement.",
    "P1 is the clean case: the ALU is combinational, so depth 1 is exhaustive over all 2^96 operand triples. The same property takes about a second locally and about five minutes in JasperGold — the price of an unbounded proof. The signedness mutant gives a different answer and is caught at bound 1.",
    "P2 was the first real bug: the decoder checked funct3 and never funct7, so any word with funct3 = 000 decoded as DOTP. 0x0200000B is the witness: funct7 = 0000001. JasperGold's decoder contract goes from 4 of 7 to 7 of 7 after the AND-guard. Isolation could not have found it — it excludes custom-0 by design.",
    "P3 uses a four-deep ghost that carries an instruction tag: the tag travels with the instruction through ID/EX, EX/MEM, MEM/WB to retirement, so a writeback is credited to the instruction it belongs to. A flush substitutes addi x0,x0,0 with rd = 0, and x0 is protected by three read muxes and the write gate. J18 integrates the same properties: 38 of 38, two of them vacuously true and reported as such.",
    "P4 checks that every operand comes from the newest producer — and that is how S2 surfaced. The jump link PC+4 lives in MEM/WB (0x8), the branch target in EX/MEM (0xc); rs1 took the link correctly, rs2 took the target. The rs2 bypass had no jump branch. Separately, S3: a stall cleared only the nine control fields. Both were reproduced, then fixed behind a define. J12 goes from 8 of 10 to 10 of 10.",
    "P5: an accepted DOTP writes back three cycles later — proven in J18. The direct liveness query, s_eventually, stayed undetermined at the 120 s limit; the 64-cycle bound is a search limit, not a proof. This is the honest limit of the work.",
    "The comparison: same property, two independent runs. JasperGold supplies the unbounded proof, covers and counterexample waveforms; SymbiYosys is re-runnable, hosts the mutation campaign and the simulation cross-check. Where the numbers differ in strength they are stated as they are — and no locally produced number is ever called a JasperGold result.",
    "Same 12 mutants, same program under test. Formal catches 10 of 10 real faults, the directed test 6 of 10. It missed a 16-bit truncation, an illegal write-enable default, a register-field swap and a spurious load. The swap is invisible to any functional test because the dot product is commutative. Two mutants are genuinely equivalent and both tools correctly report no difference.",
    "Standing: P1 unbounded, P2 the decoding contract, P3 writeback identity / x0 / squash, P4 forwarding and operand capture, P5 bounded three-cycle completion, and the monitor copy proven equivalent to the shipping core. Not proven: unbounded liveness, whole-ISA refinement, the local S3 revision against the J18 source, and anything outside the free-clock symbolic-reset model.",
]


def main():
    doc = pymupdf.open(PDF)
    prs = Presentation()
    prs.slide_width = Inches(13.333)
    prs.slide_height = Inches(7.5)
    blank = prs.slide_layouts[6]
    zoom = 2.0
    for i, pg in enumerate(doc):
        pix = pg.get_pixmap(matrix=pymupdf.Matrix(zoom, zoom))
        png = os.path.join(PAGES, "slide_%02d.png" % (i + 1))
        pix.save(png)
        s = prs.slides.add_slide(blank)
        s.shapes.add_picture(png, 0, 0, width=prs.slide_width, height=prs.slide_height)
        if i < len(NOTES):
            s.notes_slide.notes_text_frame.text = NOTES[i]
    prs.save(OUT)
    print("wrote", OUT, os.path.getsize(OUT), "bytes,", len(doc), "slides")


if __name__ == "__main__":
    main()
