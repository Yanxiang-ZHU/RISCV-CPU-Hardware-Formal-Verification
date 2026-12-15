"""Build the editable PPTX edition of the final presentation.

Text content is identical to Presentation/build/slides.html; figures are the
PNG rasters rendered by make_figures.py.
"""
import os
from pptx import Presentation
from pptx.util import Inches, Pt, Emu
from pptx.dml.color import RGBColor
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR

HERE = os.path.dirname(os.path.abspath(__file__))
FIG = os.path.abspath(os.path.join(HERE, "..", "figures"))
OUT = os.path.abspath(os.path.join(HERE, "..", "E6863_Final_Presentation.pptx"))

INK = RGBColor(0x1B, 0x1B, 0x1B)
NAVY = RGBColor(0x2B, 0x4F, 0x72)
RUST = RGBColor(0xA0, 0x52, 0x2D)
SAGE = RGBColor(0x4F, 0x6F, 0x5A)
MUTED = RGBColor(0x6B, 0x72, 0x80)
GREY = RGBColor(0x4B, 0x55, 0x63)
LIGHT = RGBColor(0xF4, 0xF5, 0xF6)
RULE = RGBColor(0xC9, 0xCD, 0xD2)
FONT = "Times New Roman"
MONO = "Consolas"

prs = Presentation()
prs.slide_width = Inches(13.333)
prs.slide_height = Inches(7.5)
BLANK = prs.slide_layouts[6]

L = 0.67
CW = 12.0


def add_slide():
    return prs.slides.add_slide(BLANK)


def box(slide, x, y, w, h):
    tb = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = tb.text_frame
    tf.word_wrap = True
    tf.margin_left = 0
    tf.margin_right = 0
    tf.margin_top = 0
    tf.margin_bottom = 0
    return tf


def para(tf, text, size=11.5, bold=False, color=INK, italic=False, font=FONT,
         space_before=0, space_after=4, first=False, align=PP_ALIGN.LEFT):
    p = tf.paragraphs[0] if first else tf.add_paragraph()
    p.alignment = align
    p.space_before = Pt(space_before)
    p.space_after = Pt(space_after)
    r = p.add_run()
    r.text = text
    r.font.size = Pt(size)
    r.font.bold = bold
    r.font.italic = italic
    r.font.name = font
    r.font.color.rgb = color
    return p


def header(slide, kicker, title):
    tf = box(slide, L, 0.38, CW, 0.26)
    para(tf, kicker.upper(), size=8.5, color=MUTED, first=True, space_after=0)
    tf = box(slide, L, 0.62, CW, 0.62)
    para(tf, title, size=25, bold=True, first=True, space_after=0)
    ln = slide.shapes.add_shape(1, Inches(L), Inches(1.28), Inches(CW), Emu(12700))
    ln.fill.solid(); ln.fill.fore_color.rgb = INK; ln.line.fill.background()


def takeaway(slide, text, rule_y=6.62):
    ln = slide.shapes.add_shape(1, Inches(L), Inches(rule_y), Inches(CW), Emu(9525))
    ln.fill.solid(); ln.fill.fore_color.rgb = RULE; ln.line.fill.background()
    bar = slide.shapes.add_shape(1, Inches(L), Inches(rule_y + 0.12), Inches(0.14), Inches(0.045))
    bar.fill.solid(); bar.fill.fore_color.rgb = NAVY; bar.line.fill.background()
    tf = box(slide, L + 0.24, rule_y + 0.06, CW - 0.24, 0.5)
    para(tf, text, size=11.5, first=True, space_after=0)


def footer(slide, n):
    tf = box(slide, L, 7.17, 6.0, 0.2)
    para(tf, "CSEE E6863 · Final Presentation", size=7.5, color=RGBColor(0x9C, 0xA3, 0xAF),
         first=True, space_after=0)
    tf = box(slide, 12.05, 7.17, 0.6, 0.2)
    para(tf, str(n), size=7.5, color=RGBColor(0x9C, 0xA3, 0xAF), first=True,
         space_after=0, align=PP_ALIGN.RIGHT)


def callout(slide, x, y, w, accent, label, lines, box_h=None, fill=LIGHT):
    """lines: list of (text, bold, mono)"""
    h = box_h if box_h else 0.42 + 0.22 * len(lines)
    rect = slide.shapes.add_shape(1, Inches(x), Inches(y), Inches(w), Inches(h))
    rect.fill.solid(); rect.fill.fore_color.rgb = fill
    rect.line.color.rgb = RULE; rect.line.width = Pt(0.75)
    bar = slide.shapes.add_shape(1, Inches(x), Inches(y), Inches(0.035), Inches(h))
    bar.fill.solid(); bar.fill.fore_color.rgb = accent; bar.line.fill.background()
    tf = box(slide, x + 0.16, y + 0.09, w - 0.28, h - 0.12)
    para(tf, label.upper(), size=8, color=accent, first=True, space_after=3)
    for t, b, mono in lines:
        para(tf, t, size=10.5, bold=b, font=MONO if mono else FONT, space_after=3)
    return y + h


def table(slide, x, y, w, col_w, rows, size=10, header_row=True, hl_rows=()):
    nrows, ncols = len(rows), len(rows[0])
    gt = slide.shapes.add_table(nrows, ncols, Inches(x), Inches(y), Inches(w),
                                Inches(0.30 * nrows)).table
    for j, cw in enumerate(col_w):
        gt.columns[j].width = Inches(cw)
    for i, row in enumerate(rows):
        gt.rows[i].height = Inches(0.28)
        for j, val in enumerate(row):
            cell = gt.cell(i, j)
            cell.margin_left = Inches(0.02)
            cell.margin_right = Inches(0.06)
            cell.margin_top = Inches(0.02)
            cell.margin_bottom = Inches(0.02)
            cell.fill.solid()
            cell.fill.fore_color.rgb = RGBColor(0xFF, 0xFF, 0xFF)
            tf = cell.text_frame
            tf.word_wrap = True
            p = tf.paragraphs[0]
            if j > 0 and not isinstance(val, str):
                val = str(val)
            if j == ncols - 1:
                p.alignment = PP_ALIGN.CENTER
            r = p.add_run(); r.text = str(val)
            r.font.size = Pt(size if not (header_row and i == 0) else size - 1)
            r.font.name = FONT
            r.font.bold = (header_row and i == 0) or (i in hl_rows)
            r.font.color.rgb = GREY if (header_row and i == 0) else INK
    return y + 0.28 * nrows


def pic(slide, name, x, y, w):
    path = os.path.join(FIG, name)
    im = slide.shapes.add_picture(path, Inches(x), Inches(y), width=Inches(w))
    return y + im.height / 914400


# ======================================================================= 1
s = add_slide()
tf = box(s, L, 0.45, CW, 0.25)
para(tf, "CSEE E6863 · FORMAL VERIFICATION · FINAL PRESENTATION", size=8.5, color=MUTED, first=True)
tf = box(s, L, 0.85, 11.4, 1.5)
para(tf, "Formal Verification of a Custom Signed INT8", size=33, bold=True, first=True, space_after=0)
para(tf, "Dot-Product Accumulate Instruction in RISC-V", size=33, bold=True, space_after=0)
tf = box(s, L, 2.55, 11.2, 0.8)
para(tf, "Five properties, one custom instruction, two independent tools — what the proofs settle, "
         "and where they stop.", size=15, italic=True, color=GREY, first=True)
tf = box(s, L, 3.55, CW, 0.3)
para(tf, "Yanxiang Zhu (yz5479)      Zitong He (zh2770)      Columbia University · Fall 2026",
     size=11.5, color=GREY, first=True)
tiles = [("2^96", "operand triples covered exhaustively by the P1 miter"),
         ("38 / 38", "assertions proven on the integrated CPU (J18, JasperGold FPV)"),
         ("10 / 10", "real mutations caught by formal, against 6 / 10 by directed simulation")]
tw = (CW - 0.5) / 3
for i, (num, cap) in enumerate(tiles):
    x = L + i * (tw + 0.25)
    ln = s.shapes.add_shape(1, Inches(x), Inches(4.75), Inches(tw), Emu(19050))
    ln.fill.solid(); ln.fill.fore_color.rgb = NAVY; ln.line.fill.background()
    tf = box(s, x, 4.83, tw, 0.5)
    para(tf, num, size=22, bold=True, color=NAVY, first=True, space_after=0)
    tf = box(s, x, 5.35, tw, 0.6)
    para(tf, cap, size=9.5, color=GREY, first=True)
tf = box(s, L, 6.95, 10.0, 0.25)
para(tf, "Evidence archive: repository README · branch v2.0-final_result", size=8, color=RGBColor(0x9C, 0xA3, 0xAF),
     first=True)
tf = box(s, 12.05, 7.17, 0.6, 0.2)
para(tf, "1", size=7.5, color=RGBColor(0x9C, 0xA3, 0xAF), first=True, align=PP_ALIGN.RIGHT)

# ======================================================================= 2
s = add_slide()
header(s, "Motivation and objective", "A silent wrong answer is the hard failure mode")
tf = box(s, L, 1.48, 5.1, 2.0)
para(tf, "DOTP is a custom-0 extension. It reads two packed register operands and the old destination "
         "value, and writes one accumulated result back.", size=12, first=True, space_after=8)
for t in ["It touches every place a pipeline hazard can hide: decode, ALU, writeback, forwarding, squash.",
          "A wrong result raises no exception and breaks no control flow. Only a golden reference or a proof catches it.",
          "Simulation cannot enumerate the space: 2^32 instruction words and 2^96 operand triples.",
          "So the project asks five questions — one per boundary — and answers each with a tool that is "
          "allowed to be loud when it is not sure."]:
    para(tf, "•  " + t, size=11, space_after=6)
cards = [("P1", "Arithmetic. Does the datapath compute the specified sum for every operand triple?"),
         ("P2", "Decode. Does the decoder accept exactly the legal encoding — and nothing else?"),
         ("P3", "Writeback. Does the value reach the right register, and is x0 never touched?"),
         ("P4", "Dependencies. Does every operand see the newest producer — including load-use and jump-link?"),
         ("P5", "Completion. Does an accepted DOTP eventually retire?")]
cy = 1.46
for cid, q in cards:
    r = s.shapes.add_shape(1, Inches(6.3), Inches(cy), Inches(6.35), Inches(0.78))
    r.fill.solid(); r.fill.fore_color.rgb = RGBColor(0xFF, 0xFF, 0xFF)
    r.line.color.rgb = RULE; r.line.width = Pt(0.75)
    bar = s.shapes.add_shape(1, Inches(6.3), Inches(cy), Inches(0.04), Inches(0.78))
    bar.fill.solid(); bar.fill.fore_color.rgb = NAVY; bar.line.fill.background()
    tf = box(s, 6.42, cy + 0.14, 0.55, 0.4)
    para(tf, cid, size=13, bold=True, color=NAVY, first=True)
    tf = box(s, 6.95, cy + 0.11, 5.55, 0.6)
    para(tf, q, size=10.5, first=True)
    cy += 0.92
takeaway(s, "Each of the five is a place where the baseline RV32I core has no DOTP obligation yet — "
            "and where a proof, not a test, has to start.")
footer(s, 2)

# ======================================================================= 3
s = add_slide()
header(s, "Instruction semantics and pipeline scope", "One instruction, five places it can go wrong")
tf = box(s, L, 1.50, 4.6, 1.35)
para(tf, "rd' = ( rd + Σ i=0..3 sext8(rs1_i) · sext8(rs2_i) ) mod 2^32", size=14, first=True, space_after=8)
para(tf, "opcode 0001011  (custom-0)", size=10.5, font=MONO, space_after=1)
para(tf, "funct3 000", size=10.5, font=MONO, space_after=1)
para(tf, "funct7 0000000", size=10.5, font=MONO, space_after=8)
para(tf, "Four signed byte products accumulated into the old destination value. Executed in EX; it adds "
         "no memory state and no new control transfer.", size=10, color=GREY, space_after=6)
para(tf, "Baseline: a five-stage RV32I core. Legacy instructions must stay unaffected — that constraint "
         "is part of P2, not a side claim.", size=10, color=GREY)
pic(s, "fig_pipeline.png", 5.45, 1.50, 7.2)
tf = box(s, 5.45, 4.25, 7.2, 0.7)
para(tf, "Property map on the five-stage pipeline. P1 and P4 meet in EX, P2 in ID, P3 at WB, and P5 "
         "spans the whole path from decode to retirement.", size=9, color=MUTED, first=True)
takeaway(s, "The instruction is small; the obligation it creates is not — one encoding word, three "
            "operand paths, one retirement latency.")
footer(s, 3)

# ======================================================================= 4
s = add_slide()
header(s, "Verification methodology", "Two tools, one decomposition")
tf = box(s, L, 1.48, 4.6, 2.2)
for t in ["JasperGold FPV (Cadence 2024.06p002, lab). Unbounded proofs, covers, counterexample "
          "waveforms. The claims we report come from here.",
          "Yosys / SymbiYosys / Bitwuzla (local). Every claim is mirrored and re-run, plus a mutation "
          "campaign and a simulation cross-check. Never reported as a JasperGold result.",
          "Monitor equivalence. The harness observes a copy of the core with explicit monitor ports; "
          "that copy is proven equivalent to the shipping RTL."]:
    para(tf, "•  " + t, size=10.5, first=(t.startswith("Jasper")), space_after=7)
callout(s, L, 3.95, 4.6, SAGE, "Equivalence, not assumption",
        [("equiv_simple -seq 5; equiv_induct -seq 5 proves 1171 / 1171 $equiv cells, 0 unproven.",
          False, False)], box_h=0.75)
pic(s, "fig_workflow.png", 5.45, 1.44, 7.2)
tf = box(s, 5.45, 4.95, 7.2, 0.6)
para(tf, "Each property exists once as a specification, and twice as a run — once in the lab tool, "
         "once locally — in the same evidence ledger.", size=9, color=MUTED, first=True)
takeaway(s, "Decomposition was not a style choice: the monolithic attempt reached 9 / 13 with four "
            "properties undetermined at the 120 s limit (J13); split by stage it becomes 18 / 18 (J14) "
            "and 21 / 21 (J15).")
footer(s, 4)

# ======================================================================= 5
s = add_slide()
header(s, "P1 · arithmetic equivalence", "An exhaustive check that fits in a second")
tf = box(s, L, 1.50, 5.6, 0.9)
para(tf, "A combinational miter compares the DOTP ALU against an independent golden model. Inputs a, b "
         "and acc are free 32-bit symbols; the assertion is rdut == rgold.", size=11.5, first=True)
table(s, L, 2.42, 5.6, [1.85, 1.35, 1.7, 0.7],
      [["Run", "Tool", "Result", "Time"],
       ["P1 miter, depth 1 (prove)", "SBY / Bitwuzla", "PASS, 2/2 covers", "1.0 s"],
       ["J01", "JasperGold", "proven, unbounded, 4/4", "302.6 s"],
       ["J02 signedness mutant", "JasperGold", "CEX at bound 1", "—"]],
      size=9.5, hl_rows=(1, 2))
tf = box(s, L, 3.55, 5.6, 0.7)
para(tf, "The same property, roughly 300× apart in wall time: the industrial tool pays above all for the "
         "unbounded proof and its abstraction bookkeeping.", size=9.5, color=MUTED, first=True)
callout(s, L, 4.25, 5.6, NAVY, "Why depth 1 is enough",
        [("The block is combinational, so a depth-1 proof ranges over all 2^96 operand triples. It is a "
          "complete proof for the modeled inputs, not a bounded sample.", False, False)], box_h=0.82)
callout(s, 6.45, 1.50, 6.2, RUST, "Mutation: sign extension replaced by zero extension",
        [("a = b = 0xFFFFFFFF, acc = 0xFFFFFFFF", False, True),
         ("Correct signed lanes give 3; the mutant treats 0xFF as 255 and gives 260099. Both tools "
          "reject it — Jasper at bound 1, SymbiYosys at depth 1.", False, False)], box_h=1.02)
callout(s, 6.45, 2.72, 6.2, MUTED, "What it does not say",
        [("The proof covers the ALU as modeled. It says nothing about how operands reach the ALU — "
          "that is P4.", False, False)], box_h=0.78)
takeaway(s, "Arithmetic is the one property where formal does not merely help: it replaces exhaustive "
            "simulation entirely.")
footer(s, 5)

# ======================================================================= 6
s = add_slide()
header(s, "P2 · decoder correctness", "The decoder checked funct3 and forgot funct7")
r = s.shapes.add_shape(1, Inches(L), Inches(1.50), Inches(6.0), Inches(0.92))
r.fill.solid(); r.fill.fore_color.rgb = RGBColor(0xFF, 0xFF, 0xFF)
r.line.color.rgb = RUST; r.line.width = Pt(1)
tf = box(s, L + 0.14, 1.56, 5.7, 0.8)
para(tf, "BEFORE — ORIGINAL DECODER", size=8, color=RUST, first=True, space_after=3)
para(tf, "opcode == 0001011 && funct3 == 000  →  DOTP", size=10.5, font=MONO, space_after=2)
para(tf, "funct7 is never examined: 0x0200000B (funct7 = 1) still selects DOTP.", size=9, color=GREY)
tf = box(s, L + 2.9, 2.47, 0.3, 0.3)
para(tf, "↓", size=13, first=True)
r = s.shapes.add_shape(1, Inches(L), Inches(2.78), Inches(6.0), Inches(0.66))
r.fill.solid(); r.fill.fore_color.rgb = RGBColor(0xFF, 0xFF, 0xFF)
r.line.color.rgb = NAVY; r.line.width = Pt(1)
tf = box(s, L + 0.14, 2.84, 5.7, 0.55)
para(tf, "AFTER — REPAIRED DECODER", size=8, color=NAVY, first=True, space_after=3)
para(tf, "opcode == 0001011 && funct3 == 000 && funct7 == 0000000  →  DOTP", size=10, font=MONO)
callout(s, L, 3.62, 6.0, RUST, "Witnesses",
        [("0x4200500B   funct3 = 101 (local)", False, True),
         ("0x0200000B   funct7 = 1 (local)", False, True),
         ("0xE1080F8B   funct3 = 0, funct7 = 112 (Jasper)", False, True)], box_h=1.12)
table(s, 6.95, 1.50, 5.7, [0.95, 2.95, 1.8],
      [["Run", "Scope", "Proven"],
       ["J04", "original decoder", "1 / 3  +2 CEX"],
       ["J06", "partial repair (funct3 only)", "2 / 3"],
       ["J07", "full candidate", "3 / 3"],
       ["J09", "legacy isolation", "2 / 2"],
       ["J17", "decoder contract, before", "4 / 7"],
       ["J17_FIX", "decoder contract, after", "7 / 7"]],
      size=9.5, hl_rows=(5, 6))
callout(s, 6.95, 3.52, 5.7, MUTED, "Isolation could not have found this",
        [("The legacy-isolation check deliberately exempts custom-0, so an over-accepting custom-0 word "
          "passes it. Only a property that pins the legal tuple catches the defect.", False, False)],
        box_h=0.95)
tf = box(s, 6.95, 4.60, 5.7, 0.5)
para(tf, "The fix changes hardware decoding, not assumptions: illegal words remain reachable as cover "
         "targets.", size=9, color=MUTED, first=True)
takeaway(s, "The repair is one AND-guard. Finding it needed a contract written independently of the decoder.")
footer(s, 6)

# ======================================================================= 7
s = add_slide()
header(s, "P3 / P4 · writeback, forwarding and dependencies",
       "Follow the instruction, not the register number")
pic(s, "fig_ghost.png", L, 1.42, 8.6)
tf = box(s, L, 3.72, 6.0, 1.7)
para(tf, "P3 — identity and quiescence", size=11.5, bold=True, color=NAVY, first=True, space_after=4)
for t in ["The writeback address and value belong to the staying instruction's own rd.",
          "A squashed instruction is replaced by addi x0,x0,0 and never writes a real register.",
          "x0 is protected at its three read muxes and at the write gate we && rd != 0."]:
    para(tf, "•  " + t, size=10, space_after=4)
tf = box(s, 6.95, 3.72, 5.7, 1.9)
para(tf, "P4 — and the one baseline defect it exposed", size=11.5, bold=True, color=RUST, first=True,
     space_after=4)
para(tf, "S2 jump-link forwarding. The rs2 bypass returned the branch target (0xc) where PC+4 (0x8) was "
         "required. Not a DOTP bug — a pre-existing defect P4 had to get past.", size=9.5, space_after=4)
para(tf, "S3 stall bubble. A stall cleared only the nine control fields; the ID/EX datapath kept the "
         "previous instruction. forward_mem also ignored REG_WRITE.", size=9.5, space_after=4)
tf = box(s, 6.95, 5.42, 5.7, 0.4)
para(tf, "J14 18 / 18 · J15 21 / 21 · J18 38 / 38 on the integrated CPU.", size=9, color=MUTED, first=True)
takeaway(s, "The tag, not the register number, is what makes the ghost an assertion about an instruction "
            "rather than a coincidence of addresses.")
footer(s, 7)

# ======================================================================= 8
s = add_slide()
header(s, "P5 · completion, and what formal does better",
       "Bounded progress is provable; liveness was not")
y = callout(s, L, 1.50, 6.3, NAVY, "Proven — bounded response (J18)",
            [("accept_dotp |-> ##3 (g_wb_valid && MEM_WB_REG_WRITE)", False, True),
             ("Every accepted DOTP writes back within three cycles, to its own rd.", False, False)],
            box_h=0.95)
y = callout(s, L, 2.60, 6.3, RUST, "Attempted — direct liveness (J19)",
            [("s_eventually (g_wb_valid && MEM_WB_REG_WRITE) stayed undetermined at the 120 s limit; the "
              "64-cycle bound is a search limit, not a proof.", False, False)], box_h=0.88)
callout(s, L, 3.62, 6.3, SAGE, "Local mirror — instruction-tagged ghost",
        [("BMC depths 12 and 16, G_P3 and G_P5: 6 / 6 PASS. Bounded, in a symbolic-ROM model.", False, False)],
        box_h=0.78)
pic(s, "fig_mutation.png", 7.25, 1.50, 5.4)
tf = box(s, 7.25, 4.10, 5.4, 1.2)
para(tf, "Same 12 candidate modifications, judged by the P1/P2 formal miters and by a 108-instruction "
         "directed test.", size=8.5, color=MUTED, first=True, space_after=4)
para(tf, "Simulation missed four: 16-bit truncation, illegal write-enable default, register-field swap, "
         "spurious load. The register swap is invisible to any functional test — the dot product is "
         "commutative — and is caught only by the control-tuple property.", size=8.5, color=MUTED)
takeaway(s, "Formal reaches faults a directed test cannot; it still does not hand you liveness for free.")
footer(s, 8)

# ======================================================================= 9
s = add_slide()
header(s, "Final integrated results", "What is proven, and what the proof does not cover")
table(s, L, 1.50, 5.7, [0.95, 2.85, 1.9],
      [["Run", "Scope", "Result"],
       ["J01", "P1 arithmetic", "1 / 1 · unbounded"],
       ["J17_FIX", "P2 decoder contract", "7 / 7"],
       ["J16", "P3 register file", "66 / 66 · 3.2 s"],
       ["J18", "P3 / P4 / P5 integrated CPU", "38 / 38 · 66/71 covers"],
       ["J14 · J15", "compositional P3/P5", "18 / 18 · 21 / 21"],
       ["J19", "P5 direct liveness", "undetermined"]],
      size=9.5, hl_rows=(4,))
tf = box(s, L, 4.05, 5.7, 0.6)
para(tf, "J18: 50.3 s wall time, 120 s limit, two assertions vacuous (unreachable antecedent) and "
         "reported as such — not counted as evidence.", size=9, color=MUTED, first=True)
callout(s, 6.95, 1.50, 5.7, SAGE, "Standing",
        [("P1 unbounded equivalence · P2 legal-tuple contract on the repaired decoder · P3 writeback "
          "identity, x0 and squash · P4 forwarding and operand capture · P5 bounded 3-cycle completion · "
          "monitor copy equivalent to the shipping core (1171 / 1171).", False, False)], box_h=1.5)
callout(s, 6.95, 3.15, 5.7, RUST, "Not proven",
        [("Unbounded liveness · an end-to-end architectural refinement proof of the whole ISA · "
          "equivalence of the local S3 revision with the J18 source · anything outside the symbolic-ROM, "
          "free-clock, reset-gated model.", False, False)], box_h=1.45)
takeaway(s, "A pass is only as strong as the property, the bound, and the model behind it — so this deck "
            "states all three.")
footer(s, 9)

# ======================================================================= 10
s = add_slide()
header(s, "Conclusion", "Four practices that carried the verification")
items = [("Write the specification before the property.",
          "The legal encoding is an independent artifact, not read back from the decoder — that is what "
          "exposed the missing funct7 guard."),
         ("Compose small blocks, then state the bound.",
          "Monolithic 9 / 13 gave way to 18 / 18, 21 / 21 and 38 / 38; every bounded result names its depth "
          "and its model."),
         ("A counterexample is a bug report.",
          "S1, S2 and S3 each came from a trace, were reproduced first, and were then fixed behind a "
          "define that regenerates the failure."),
         ("Say what is not proven.",
          "Bounded completion is not liveness, and an integrated pass is not an ISA refinement proof.")]
yy = 1.52
for i, (h, t) in enumerate(items):
    tf = box(s, L, yy, 0.4, 0.4)
    para(tf, str(i + 1), size=17, bold=True, color=NAVY, first=True)
    tf = box(s, L + 0.45, yy + 0.02, 11.4, 0.75)
    p = para(tf, h + "  ", size=11.5, bold=True, first=True)
    r = p.add_run()
    r.text = t
    r.font.size = Pt(11.5); r.font.name = FONT; r.font.color.rgb = INK
    yy += 0.78
ln = s.shapes.add_shape(1, Inches(L), Inches(4.85), Inches(CW), Emu(9525))
ln.fill.solid(); ln.fill.fore_color.rgb = RULE; ln.line.fill.background()
tf = box(s, L, 4.98, CW, 1.2)
para(tf, "Team contributions. Yanxiang Zhu — local SymbiYosys flow, harnesses, mutation campaign, RTL "
         "repairs. Zitong He — JasperGold lab proofs, SVA checkers, counterexample analysis. Both: "
         "specification, ledger, report.", size=10, color=GREY, first=True, space_after=6)
para(tf, "AI usage. AI assistants supported harness drafting and language editing under the team's "
         "direction; every verdict on these slides comes from an archived tool run and was checked by hand.",
     size=10, color=GREY)
takeaway(s, "Thank you — questions welcome.")
footer(s, 10)


NOTES = [
 "Framing sentence: five properties on one custom instruction, checked by two tools. The claim is not 'we verified the CPU' — it is 'here is exactly what was proven, at what bound, and what was left open'.",
 "DOTP is a custom-0 instruction: it reads rs1, rs2 and the old rd, and writes one accumulated result. Why verify rather than test: a wrong result is silent, and the space is 2^32 instruction words by 2^96 operand triples. So the question is split into five properties, one at each stage boundary.",
 "Semantics on the left, property map on the right. P2 is the decoder, P1 the ALU, P4 the operand selection into that ALU, P3 the writeback, P5 that an accepted instruction actually retires. The core itself is a standard five-stage RV32I machine; DOTP is an addition to it.",
 "Two tracks on purpose: the lab runs JasperGold, which gives unbounded proofs, covers and counterexample waveforms; locally we mirror every claim in SymbiYosys, plus mutation and simulation. The harness observes a monitored copy of the core, and that copy is proven equivalent to the shipping RTL — otherwise the sequential results would not transfer. Note the decomposition: the monolithic check hit the time limit with four properties undetermined; splitting per stage closed them.",
 "P1 is the clean case. The ALU is combinational, so a depth-1 proof is exhaustive over all operand triples. The same property takes under a second locally and about five minutes in JasperGold — the price of unbounded proof and abstraction management. The mutation shows the proof has teeth: zero extension instead of sign extension, a different answer, caught at bound 1.",
 "P2 is where the project found its first real bug. The decoder checked funct3 but never funct7, so any word with funct3 = 0 decoded as DOTP. J17 tracks seven assertions on the decoder contract: four pass before the repair, seven after. The point to stress: isolation could never have caught this, because it deliberately excludes custom-0.",
 "P3 and P4 are where a monitor has to be careful. The ghost carries an instruction tag with the instruction, so a writeback is credited to the right instruction and an unrelated write to the same register number cannot clear it. P4 checks the operand values, and that is where the jump-link forwarding bug S2 showed up — the rs2 bypass returned the branch target instead of PC+4. And the stall bubble left the ID/EX datapath stale.",
 "P5 was the honest limit. What we proved is bounded: three cycles from accept to writeback, in J18. The direct liveness query — s_eventually — stayed undetermined at the 120-second limit; the 64-cycle bound is a search limit, not a proof. On the right, the comparison that justifies formal here: ten of ten real mutants caught against six of ten by a directed test, and two equivalent mutants both tools correctly report as equivalent.",
 "The ledger. J18 is the integrated CPU: 38 of 38 assertions, 66 of 71 covers, about 50 seconds. Two of those assertions are vacuous — unreachable antecedents — and we report them rather than counting them. On the right, the two lists that matter: what stands, and what is not proven. In particular, no end-to-end architectural refinement proof, and the local S3 revision is not proven equivalent to the J18 source.",
 "Four practices. Write the spec before the property. Compose small blocks and state the bound. Treat a counterexample as a bug report: reproduce it, then fix behind a define that regenerates the failure. And say what is not proven. Then team contributions and AI usage — the AI supported drafting and language editing; every verdict on these slides comes from an archived tool run.",
]

for sl, note in zip(prs.slides, NOTES):
    sl.notes_slide.notes_text_frame.text = note

os.makedirs(os.path.dirname(OUT), exist_ok=True)
prs.save(OUT)
print("wrote", OUT, os.path.getsize(OUT), "bytes")
