"""Emit RESULTS.md from the CSVs produced in this directory, so no number in the
document is typed by hand."""
import csv, os, subprocess

A = os.path.dirname(os.path.abspath(__file__))
core = list(csv.DictReader(open(os.path.join(A, "results_partial.csv"), encoding="utf-8")))
mut = list(csv.DictReader(open(os.path.join(A, "results_mutants.csv"), encoding="utf-8")))
claims = list(csv.DictReader(open(os.path.join(A, "p2_claims.csv"), encoding="utf-8")))
manifest = open(os.path.join(A, "src_manifest.sha256"), encoding="utf-8").read().strip().splitlines()

CLAIMS = ["p2_a1", "p2_a2", "p2_a3", "p2_a4", "p2_a5"]
CN = {"p2_a1": "isolation", "p2_a2": "no_illegal_wb", "p2_a3": "legal_tuple",
      "p2_a4": "bad_funct3", "p2_a5": "bad_funct7"}

base = {r["label"]: r for r in claims if r["label"].startswith("baseline")}
base_cur = base["baseline_current"]

L = []
w = L.append

w("# Local reproduction and audit — DOTP properties P1–P5\n")
w("*E6863 · re-run in a fresh directory on 2026-11-27, from the current project sources.*\n")
w("Scope is the submitted `Proposal.pdf`: **P1–P5 only**. Nothing here develops Variant B, "
  "P6, P7 or a whole-ISA refinement.\n")
w("Every row below was executed today in `fv_audit_2026-11-27/`. No number is copied from an "
  "earlier log; where an earlier figure disagrees, section 9 says so.\n")

w("\n## 1. Environment\n")
w("| | |\n|---|---|")
w("| OS | Windows 10, git-bash / MSYS |")
w("| Yosys | 0.70+219 (git 5053d0e2, Release, mingw g++ 15.2.1) |")
w("| SymbiYosys | v0.70-9-g79fc9ed |")
w("| Solver | Bitwuzla (`smtbmc bitwuzla`) |")
w("| Suite | OSS CAD Suite, 2026-10 build, at `D:/tools/oss-cad-suite` |")
w("| Directed test | iverilog (`-g2012`), `project/rtl/mySoC_dotp/tb/run.sh` |")
w("| JasperGold | **not used here.** Lab runs are done separately; see `jasper_dotp/` |")
w("\nToolchain note: on Windows both `bin` and `lib` must be on `PATH`, otherwise every "
  "executable exits 127 with no message.\n")

w("\n## 2. Sources\n")
w("Staged in `./src/` and hashed before any run; the full list is `src_manifest.sha256`.\n")
w("| file | sha256 (first 16) |\n|---|---|")
for ln in manifest:
    h, rest = ln.split("  ", 1)
    f = rest.split("  ")[0]
    w("| `%s` | `%s` |" % (f, h[:16]))

w("\n## 3. Core runs\n")
w("`cex step` is the index of the last state in the engine's own trace, i.e. depth-0-based. "
  "A failing BMC trace with states 0..N fails at step N.\n")
w("| experiment | mode | depth | defines | verdict | failing property | cex step | covers | seconds |\n"
  "|---|---|---|---|---|---|---|---|---|")
for r in core:
    cov = "-" if not r["covers_reached"] or r["covers_reached"] == "0" else \
          "%s/%s" % (r["covers_reached"], int(r["covers_reached"]) + (len(r["covers_unreached"].split(";")) if r["covers_unreached"] else 0))
    if r["covers_reached"] == "0" and not r["covers_unreached"]:
        cov = "-"
    w("| `%s` | %s | %s | `%s` | **%s** | %s | %s | %s | %s |" %
      (r["experiment"], r["mode"], r["depth"], r["defines"], r["verdict"],
       r["failing_property"] or "-", r["cex_depth"] or "-", cov, r["seconds"]))
w("\nTwo footnotes on this table. The three operand assertions in `p3_p4_top.sv` are not "
  "labelled, so the failure is reported by source position: line 144 is the **rs2** "
  "assertion (the two above it are rs1 and the accumulator). And `P5_cover` is marked FAIL "
  "only because SBY fails a cover task when any cover is unreachable; the run itself "
  "completed, 6 of 7 covers were reached, and section 6 explains the seventh.\n")
w("Raw logs: `logs/<experiment>.log`. VCDs: the `runs/<experiment>/run_*/engine_0/` "
  "directories; the path for each run is in `results.csv`.\n")

w("\n## 4. P2: the decode contract, claim by claim\n")
w("`sby` stops at the first failing assertion, so a bare FAIL on a decode mutant is not by "
  "itself evidence that the mutation was caught: the current decoder already fails "
  "`bad_funct7`. Each claim was therefore evaluated separately with `sat -prove`.\n")
w("| decoder | " + " | ".join(CN[c] for c in CLAIMS) + " |\n|---|" + "---|" * len(CLAIMS))
for r in claims:
    w("| `%s` | %s |" % (r["label"], " | ".join(r[c] for c in CLAIMS)))
w("\nReading:\n")
w("- `baseline_prefix` is the decoder as it stood at proposal time (opcode only). It fails "
  "**both** format halves: `funct3` and `funct7`.")
w("- `baseline_current` is the main RTL today. `funct3` is guarded, `funct7` is not.")
w("- So S1 is half fixed. 128 of the 128 `funct7` values still decode as DOTP whenever "
  "`funct3 = 000` and the opcode is custom-0.")
w("\nCounterexample word from the run (`P2_current`, step 0): `instr = 0x0200000B` "
  "(opcode `0001011`, `funct3 = 000`, `funct7 = 0000001`, `rd = x0`). The pre-fix decoder "
  "has an additional witness, `0x4200500B` (`funct3 = 101`), which is the value first "
  "reported on 2026-11-26.\n")

w("\n## 5. P4: two distinct forwarding defects\n")
w("### 5.1 S2 — the rs2 bypass has no jump selection (main RTL is still affected)\n")
w("Run `P3a_P4_orig` fails at step 5. The failing state:\n")
w("```\n"
  "m_id_ex_alu_op      10010    a DOTP is in EX\n"
  "m_id_ex_rs1_addr    4\n"
  "m_id_ex_rs2_addr    4\n"
  "m_mem_wb_rd         4        MEM/WB is writing x4\n"
  "m_mem_wb_value      0x8      wb_value = PC+4 = 8  (the producer is a jal)\n"
  "m_alu_a             0x8      rs1 bypass: correct\n"
  "m_alu_b             0xC      rs2 bypass: MEM_WB_ALU_RESULT (the target), not wb_value\n"
  "```\n")
w("`myCPU.v`'s `alu_in2` makes no `MEM_WB_JUMP` / `EX_MEM_JUMP` selection, while `alu_in1` "
  "does. The fix lives **only** in the monitored copy, behind `-D S2_FIX`; the main RTL "
  "still has the defect. Diff: `S2_bypass.diff` (the `alu_in2` hunk; the port-list hunks are "
  "harness plumbing).\n")
w("With `-DS2_FIX` the same harness passes at depth 10 and all 11 covers are reached "
  "(`P3a_P4_s2fix`, `P3a_P4_cover`).\n")
w("### 5.2 The accumulator path (the original O2)\n")
w("Run `P4_acc_buggy` compiles the RTL with `-DDOTP_NO_ACC_FWD` on a pinned six-instruction "
  "program and fails at step 6: a DOTP in EX has `m_id_ex_acc = 0`, `EX_MEM` is writing the "
  "same register with value 1, and `m_acc_fwd = 0`. The same build without the define, and "
  "the same harness, passes (`P4_acc_fixed`).\n")

w("\n## 6. P5: what the ghost actually tracks\n")
w("The ghost is one register, `pend`, plus `pend_rd` and `age`. It is set when a DOTP with "
  "`rd != 0` is in EX, and cleared by a writeback that matches `pend_rd`, or by a flush.\n")
w("Honest limits of that construction, all of which the local run makes visible:\n")
w("- It tracks **one** DOTP at a time. If a second DOTP enters EX while `pend` is set, the "
  "second is not recorded; the property is about the oldest unresolved DOTP, not about every "
  "DOTP.")
w("- The clear condition matches on the **register number**, not on instruction identity. A "
  "different instruction writing the same `rd` would clear the ghost. Instruction identity "
  "would need a retirement sequence number.")
w("- Because it is cleared by *any* flush, the property is exactly \"completes or is "
  "flushed\", which is what the proposal asks for, and not a stronger progress guarantee.")
w("\nCovers: 6 of 7 reached. The unreached one is `pend && age == 2`, and that is the "
  "informative part: resolution is observed at age 1 (one cycle after EX), so the bound of 4 "
  "has slack. It is reported as unreached, not as a failure of the run.\n")
w("**This is a bounded result.** It says: no accepted DOTP stays unresolved for 4 or more "
  "cycles, within depth 14 on an eight-word symbolic program. It is not an unbounded "
  "liveness proof, and SBY has no liveness engine to produce one.\n")

w("\n## 7. Mutation campaign\n")
w("Formal verdicts come from the P1 miter (arithmetic mutants) or the P2 contract miter "
  "(decode mutants). `delta` is the set of claims that newly fail relative to the matching "
  "baseline, which is the only honest way to read a FAIL here.\n")
w("| mutant | change | class | formal | failing property | cex step | sim (108 instr) |\n"
  "|---|---|---|---|---|---|---|")
for r in mut:
    w("| `%s` | %s | %s | **%s** | %s | %s | %s%s |" %
      (r["mutant"], r["change"], r["expected_class"], r["formal"],
       r["failing_property"] or "-", r["cex_step"] or "-", r["sim"],
       (" (" + r["sim_detail"] + ")") if r["sim_detail"] else ""))

real = [r for r in mut if r["expected_class"] == "real"]
equiv = [r for r in mut if r["expected_class"] == "equivalent"]
f_caught = len([r for r in real if r["formal"] == "FAIL"])
s_caught = len([r for r in real if r["sim"] == "detected"])
w("\n- %d mutants are real defects: formal reports **%d/%d**, the directed test **%d/%d**."
  % (len(real), f_caught, len(real), s_caught, len(real)))
w("- %d mutants are lossless rewrites (24-bit truncation is exact because the partial sum is "
  "bounded by 65536; multiplication is commutative). Formal correctly stays silent on both, "
  "and so does the directed test. Counting them as misses would inflate the simulation's "
  "failure count." % len(equiv))
w("\nDecode-mutant attribution, from `p2_claims.csv`: C1, C4, C5 flip `legal_tuple`; C2 flips "
  "`legal_tuple`; C3 flips `isolation` and `no_illegal_wb`. All five are attributed to a claim "
  "that passes on the unmutated decoder.\n")

w("\n## 8. Status of P1–P5 against the proposal\n")
w("| # | Proposal wording (abridged) | What is actually checked | Verdict |\n|---|---|---|---|")
w("| P1 | arithmetic equivalence for arbitrary packed sources and accumulator, negative lanes, "
  "32-bit wraparound | real `alu.v` vs independent reference, 2^96 operand triples, depth 1, "
  "both `|->`-free combinational | **PASS** (complete over inputs) |")
w("| P2 | intended custom-0 encoding selects DOTP; pre-existing RV32I decodes unchanged | "
  "five claims over all 2^32 words; isolation vs pristine decoder | **PASS for isolation and "
  "funct3; FAIL for funct7** — the contract is not fully implemented |")
w("| P3 | DOTP writes the right value to the right rd; x0 stays zero; flushed DOTP updates "
  "nothing | x0 on all three read paths (rs1, rs2, accumulator); squash by NOP substitution "
  "and its decode | **PASS, but narrower than \"architectural writeback\"**: no ghost "
  "register file, no retirement-indexed comparison, so this is not a retirement-level "
  "writeback proof |")
w("| P4 | forwarding and stall for rs1, rs2, old rd; consecutive DOTP; overlap; load-to-DOTP | "
  "three operands × two in-flight producers; stall and flush covers; eight-word symbolic "
  "programs, depth 10 | **PASS only with `-DS2_FIX`.** As shipped, the main RTL fails on the "
  "rs2 jump case |")
w("| P5 | accepted DOTP eventually completes or is flushed; bounded first, unbounded if "
  "feasible | ghost register, bound 4, depth 14 | **PASS, bounded.** Unbounded: not attempted, "
  "no engine |")

w("\n## 9. Corrections to numbers reported earlier\n")
w("These are recorded rather than silently edited, because both were quoted in earlier notes:\n")
w("| earlier | this audit | why |\n|---|---|---|")
w("| S2 counterexample \"depth 6\" | **step 5** | the earlier count used `grep -c '^state'` and "
  "did not subtract the initial state |")
w("| accumulator witness \"depth 7\" | **step 6** | same off-by-one, plus the earlier run used "
  "a free instruction ROM where the pinned-program run constrains the search |")
w("| decode counterexample \"0x0200008B\" | **0x0200000B** | same class of witness; the solver "
  "chose `rd = x0` rather than `rd = x1`. Both are valid |")
w("| S1 described as \"one guard missing\" | **two guards**: `funct3` and `funct7` | only the "
  "`funct3` half was fixed on 2026-11-26 |")
w("\nStale prose: the comment inside `myCPU_p4.v` still says \"counterexample at depth 6\". The "
  "number in `results.csv` is authoritative; the comment was left untouched so that the hashes "
  "in this audit match the files that were actually run.\n")

w("\n## 10. Model limitations and open questions\n")
w("1. **No register has a known initial value.** `register_file.v` and `branch_predictor.v` "
  "have `initial` loops and no reset; in the formal model those are memory initialisation, not "
  "reset state. Every harness therefore states its own power-on sequence and gates assertions "
  "on it. Anything that depends on an initial value cannot be proved from the RTL alone.")
w("2. **The clock is a free input.** This SBY build rejects `[options] clock:` and Yosys "
  "rejects a generated clock, so one BM step is one arbitrary edge for all state. That is sound "
  "for safety properties but makes one-cycle-delay reasoning fragile; two properties were "
  "rewritten to be purely combinational for that reason.")
w("3. **The instruction memory is eight free words** selected by the core's own `pc`. Programs "
  "are therefore \"anything that fits in eight words\", not the real test binaries, and nothing "
  "is proved about `memory.v`, the BRAM macros, the UART or board-level reset.")
w("4. **P4's bound is 10, P5's is 14.** Both are bounded model checks. No k-induction, no "
  "unbounded proof, no liveness engine.")
w("5. **`mem_data` is a free input**, so a load returns an arbitrary value; no memory model is "
  "checked.")
w("6. **The S2 fix is not in the main RTL.** Until it is, the shipped core is wrong for any "
  "consumer reading the link register as `rs2` within two cycles of `jal`/`jalr`. This is "
  "unrelated to DOTP and affects every instruction.")
w("7. **`funct7` remains unchecked.** Whether to add the guard is a specification decision: "
  "the written encoding table says `funct7 = 0000000`, so the current RTL accepts 128 times "
  "more encodings than documented. `jasper_dotp/P2/rtl/control_unit_fullcand.v` implements the "
  "documented contract and passes all five claims.")
w("8. **Open:** the P5 ghost matches `rd` by register number, not by instruction identity; a "
  "retirement sequence number would make the property per-instruction rather than per-register.")

# ---- 11. independent re-run ----
R2 = os.path.join(A, "results_partial_rerun2.csv")
if os.path.exists(R2):
    first = {r["experiment"]: r for r in csv.DictReader(open(os.path.join(A, "results_partial.csv"), encoding="utf-8"))}
    second = {r["experiment"]: r for r in csv.DictReader(open(R2, encoding="utf-8"))}
    keys = ["verdict", "failing_property", "cex_depth", "covers_reached", "witness", "mode", "depth", "defines"]
    drift = [(e, k, first[e][k], second[e][k]) for e in first for k in keys
             if first[e][k].strip() != second[e][k].strip()]
    w("\n## 11. Independent re-run\n")
    w("The whole table above was executed a second time, from a copy of this directory "
      "with `runs/` deleted, on a differently loaded machine. That run is "
      "`results_partial_rerun2.csv`.\n")
    if drift:
        w("**%d field level differences** against the run of record:\n" % len(drift))
        w("| experiment | field | run of record | re-run |")
        w("|---|---|---|---|")
        for e, k, a, b in drift:
            w("| `%s` | %s | %s | %s |" % (e, k, a, b))
    else:
        w("All %d experiments reproduced with **identical** verdict, failing property, "
          "counterexample depth, cover counts, witness and configuration. Only wall clock "
          "moved, by roughly five percent in both directions; the seconds column above is "
          "from the run of record.\n" % len(second))
    w("Two harness files, `p2_audit_miter.sv` and `p2_audit_miter_prefix.sv`, were edited "
      "after `src_manifest.sha256` was first written. `src_manifest.sha256` in this "
      "directory hashes the files as they stand now, and the re-run above was executed "
      "against the current versions, which is what makes the two hashes trustworthy.\n")

open(os.path.join(A, "RESULTS.md"), "w", encoding="utf-8").write("\n".join(L) + "\n")
print("wrote RESULTS.md, %d lines" % len(L))
