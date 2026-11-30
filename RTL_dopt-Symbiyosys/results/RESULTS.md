# Local reproduction and audit — DOTP properties P1–P5

*E6863 · re-run in a fresh directory on 2026-11-27, from the current project sources.*

Scope is the submitted `Proposal.pdf`: **P1–P5 only**. Nothing here develops Variant B, P6, P7 or a whole-ISA refinement.

Every row below was executed today in `fv_audit_2026-11-27/`. No number is copied from an earlier log; where an earlier figure disagrees, section 9 says so.


## 1. Environment

| | |
|---|---|
| OS | Windows 10, git-bash / MSYS |
| Yosys | 0.70+219 (git 5053d0e2, Release, mingw g++ 15.2.1) |
| SymbiYosys | v0.70-9-g79fc9ed |
| Solver | Bitwuzla (`smtbmc bitwuzla`) |
| Suite | OSS CAD Suite, 2026-10 build, at `D:/tools/oss-cad-suite` |
| Directed test | iverilog (`-g2012`), `project/rtl/mySoC_dotp/tb/run.sh` |
| JasperGold | **not used here.** Lab runs are done separately; see `jasper_dotp/` |

Toolchain note: on Windows both `bin` and `lib` must be on `PATH`, otherwise every executable exits 127 with no message.


## 2. Sources

Staged in `./src/` and hashed before any run; the full list is `src_manifest.sha256`.

| file | sha256 (first 16) |
|---|---|
| `alu.v` | `9464bd46a29ff3f8` |
| `branch_predictor.v` | `963c32dc9164f2dd` |
| `control_unit.v` | `701ada15cc1a4f9a` |
| `control_unit_base.v` | `e8e212474d13fc7d` |
| `control_unit_prefix.v` | `5393022412ed0d44` |
| `dotp_events.svh` | `57705b590936bbbb` |
| `forwarding_unit.v` | `dd370617c67c5406` |
| `golden_dotp.v` | `a359b45609fde765` |
| `hazard_detection_unit.v` | `cf1c456984a59e82` |
| `immediate_gen.v` | `2191ca56a61373ce` |
| `myCPU.v` | `9f4f6e55298cb915` |
| `myCPU_p4.v` | `d2bd38feff3af4d1` |
| `p1_miter.v` | `5cf8e31f3dc52853` |
| `p2_audit_miter.sv` | `1ddd314d34a6545c` |
| `p2_audit_miter_prefix.sv` | `6a6f7ed178ba913c` |
| `p3_p4_top.sv` | `a8368f5cdef3f0fd` |
| `p3b_top.sv` | `c03efa1e5200196a` |
| `p4_top.sv` | `de20fa6088706904` |
| `p5_top.sv` | `3548bb85259aaab5` |
| `register_file.v` | `18eccecf500d331c` |

## 3. Core runs

`cex step` is the index of the last state in the engine's own trace, i.e. depth-0-based. A failing BMC trace with states 0..N fails at step N.

| experiment | mode | depth | defines | verdict | failing property | cex step | covers | seconds |
|---|---|---|---|---|---|---|---|---|
| `P1_prove` | bmc | 1 | `-` | **PASS** | - | - | - | 0.8 |
| `P1_cover` | cover | 1 | `-` | **PASS** | - | - | 2/2 | 0.6 |
| `P2_prefix` | bmc | 1 | `-` | **FAIL** | p2_a5_bad_funct7 | 0 | - | 0.6 |
| `P2_current` | bmc | 1 | `-` | **FAIL** | p2_a5_bad_funct7 | 0 | - | 0.6 |
| `P2_cover` | cover | 1 | `-` | **PASS** | - | - | 6/6 | 0.6 |
| `P3b_flush` | bmc | 10 | `-DS2_FIX` | **PASS** | - | - | - | 17.2 |
| `P3b_cover` | cover | 10 | `-DS2_FIX` | **PASS** | - | - | 7/7 | 24.4 |
| `P3a_P4_orig` | bmc | 10 | `-` | **FAIL** | p3_p4_top.sv:144.87-145.86 | 5 | - | 21.5 |
| `P3a_P4_s2fix` | bmc | 10 | `-DS2_FIX` | **PASS** | - | - | - | 19.1 |
| `P3a_P4_cover` | cover | 10 | `-DS2_FIX` | **PASS** | - | - | 11/11 | 56.1 |
| `P4_acc_buggy` | bmc | 9 | `-DDOTP_NO_ACC_FWD -DCONCRETE_PROGRAM` | **FAIL** | p4_top.sv:113.76-117.88 | 6 | - | 39.0 |
| `P4_acc_fixed` | bmc | 9 | `-DCONCRETE_PROGRAM` | **PASS** | - | - | - | 14.4 |
| `P5_prove` | bmc | 14 | `-DS2_FIX` | **PASS** | - | - | - | 29.7 |
| `P5_cover` | cover | 14 | `-DS2_FIX` | **FAIL** | - | - | 6/7 | 87.0 |

Two footnotes on this table. The three operand assertions in `p3_p4_top.sv` are not labelled, so the failure is reported by source position: line 144 is the **rs2** assertion (the two above it are rs1 and the accumulator). And `P5_cover` is marked FAIL only because SBY fails a cover task when any cover is unreachable; the run itself completed, 6 of 7 covers were reached, and section 6 explains the seventh.

Raw logs: `logs/<experiment>.log`. VCDs: the `runs/<experiment>/run_*/engine_0/` directories; the path for each run is in `results.csv`.


## 4. P2: the decode contract, claim by claim

`sby` stops at the first failing assertion, so a bare FAIL on a decode mutant is not by itself evidence that the mutation was caught: the current decoder already fails `bad_funct7`. Each claim was therefore evaluated separately with `sat -prove`.

| decoder | isolation | no_illegal_wb | legal_tuple | bad_funct3 | bad_funct7 |
|---|---|---|---|---|---|
| `baseline_prefix` | PASS | PASS | PASS | FAIL | FAIL |
| `baseline_current` | PASS | PASS | PASS | PASS | FAIL |
| `C1_alu_src` | PASS | PASS | FAIL | PASS | FAIL |
| `C2_no_writeback` | PASS | PASS | FAIL | PASS | PASS |
| `C3_illegal_wb` | FAIL | FAIL | PASS | PASS | FAIL |
| `C4_rs_swap` | PASS | PASS | FAIL | PASS | FAIL |
| `C5_spurious_load` | PASS | PASS | FAIL | PASS | FAIL |

Reading:

- `baseline_prefix` is the decoder as it stood at proposal time (opcode only). It fails **both** format halves: `funct3` and `funct7`.
- `baseline_current` is the main RTL today. `funct3` is guarded, `funct7` is not.
- So S1 is half fixed. 128 of the 128 `funct7` values still decode as DOTP whenever `funct3 = 000` and the opcode is custom-0.

Counterexample word from the run (`P2_current`, step 0): `instr = 0x0200000B` (opcode `0001011`, `funct3 = 000`, `funct7 = 0000001`, `rd = x0`). The pre-fix decoder has an additional witness, `0x4200500B` (`funct3 = 101`), which is the value first reported on 2026-11-26.


## 5. P4: two distinct forwarding defects

### 5.1 S2 — the rs2 bypass has no jump selection (main RTL is still affected)

Run `P3a_P4_orig` fails at step 5. The failing state:

```
m_id_ex_alu_op      10010    a DOTP is in EX
m_id_ex_rs1_addr    4
m_id_ex_rs2_addr    4
m_mem_wb_rd         4        MEM/WB is writing x4
m_mem_wb_value      0x8      wb_value = PC+4 = 8  (the producer is a jal)
m_alu_a             0x8      rs1 bypass: correct
m_alu_b             0xC      rs2 bypass: MEM_WB_ALU_RESULT (the target), not wb_value
```

`myCPU.v`'s `alu_in2` makes no `MEM_WB_JUMP` / `EX_MEM_JUMP` selection, while `alu_in1` does. The fix lives **only** in the monitored copy, behind `-D S2_FIX`; the main RTL still has the defect. Diff: `S2_bypass.diff` (the `alu_in2` hunk; the port-list hunks are harness plumbing).

With `-DS2_FIX` the same harness passes at depth 10 and all 11 covers are reached (`P3a_P4_s2fix`, `P3a_P4_cover`).

### 5.2 The accumulator path (the original O2)

Run `P4_acc_buggy` compiles the RTL with `-DDOTP_NO_ACC_FWD` on a pinned six-instruction program and fails at step 6: a DOTP in EX has `m_id_ex_acc = 0`, `EX_MEM` is writing the same register with value 1, and `m_acc_fwd = 0`. The same build without the define, and the same harness, passes (`P4_acc_fixed`).


## 6. P5: what the ghost actually tracks

The ghost is one register, `pend`, plus `pend_rd` and `age`. It is set when a DOTP with `rd != 0` is in EX, and cleared by a writeback that matches `pend_rd`, or by a flush.

Honest limits of that construction, all of which the local run makes visible:

- It tracks **one** DOTP at a time. If a second DOTP enters EX while `pend` is set, the second is not recorded; the property is about the oldest unresolved DOTP, not about every DOTP.
- The clear condition matches on the **register number**, not on instruction identity. A different instruction writing the same `rd` would clear the ghost. Instruction identity would need a retirement sequence number.
- Because it is cleared by *any* flush, the property is exactly "completes or is flushed", which is what the proposal asks for, and not a stronger progress guarantee.

Covers: 6 of 7 reached. The unreached one is `pend && age == 2`, and that is the informative part: resolution is observed at age 1 (one cycle after EX), so the bound of 4 has slack. It is reported as unreached, not as a failure of the run.

**This is a bounded result.** It says: no accepted DOTP stays unresolved for 4 or more cycles, within depth 14 on an eight-word symbolic program. It is not an unbounded liveness proof, and SBY has no liveness engine to produce one.


## 7. Mutation campaign

Formal verdicts come from the P1 miter (arithmetic mutants) or the P2 contract miter (decode mutants). `delta` is the set of claims that newly fail relative to the matching baseline, which is the only honest way to read a FAIL here.

| mutant | change | class | formal | failing property | cex step | sim (108 instr) |
|---|---|---|---|---|---|---|
| `A1_zero_ext` | sign extension replaced by zero extension | real | **FAIL** | p1_miter.v:41.15-41.29 | 0 | detected (10 errors) |
| `A2_acc_dropped` | accumulator dropped | real | **FAIL** | p1_miter.v:41.15-41.29 | 0 | detected (9 errors) |
| `A3_lane_shift` | lane pairing shifted x[i]*y[i+1] | real | **FAIL** | p1_miter.v:41.15-41.29 | 0 | detected (10 errors) |
| `A4_trunc24` | adder tree truncated to 24 bits | equivalent | **PASS** | - | - | pass |
| `A5_trunc16` | adder tree truncated to 16 bits | real | **FAIL** | p1_miter.v:41.15-41.29 | 0 | pass |
| `A6_swap_xy` | operand order swapped inside each product | equivalent | **PASS** | - | - | pass |
| `A7_unsigned_mul` | products taken as unsigned bytes | real | **FAIL** | p1_miter.v:41.15-41.29 | 0 | detected (10 errors) |
| `C1_alu_src` | decode sets alu_src = 1 | real | **FAIL** | p2_a5_bad_funct7 | 0 | detected (10 errors) |
| `C2_no_writeback` | decode drops reg_write | real | **FAIL** | p2_a3_legal_tuple | 0 | detected (3 errors) |
| `C3_illegal_wb` | default case asserts reg_write | real | **FAIL** | p2_a5_bad_funct7 | 0 | pass |
| `C4_rs_swap` | rs1/rs2 taken from the wrong bits | real | **FAIL** | p2_a5_bad_funct7 | 0 | pass |
| `C5_spurious_load` | decode sets mem_read | real | **FAIL** | p2_a5_bad_funct7 | 0 | pass |

- 10 mutants are real defects: formal reports **10/10**, the directed test **6/10**.
- 2 mutants are lossless rewrites (24-bit truncation is exact because the partial sum is bounded by 65536; multiplication is commutative). Formal correctly stays silent on both, and so does the directed test. Counting them as misses would inflate the simulation's failure count.

Decode-mutant attribution, from `p2_claims.csv`: C1, C4, C5 flip `legal_tuple`; C2 flips `legal_tuple`; C3 flips `isolation` and `no_illegal_wb`. All five are attributed to a claim that passes on the unmutated decoder.


## 8. Status of P1–P5 against the proposal

| # | Proposal wording (abridged) | What is actually checked | Verdict |
|---|---|---|---|
| P1 | arithmetic equivalence for arbitrary packed sources and accumulator, negative lanes, 32-bit wraparound | real `alu.v` vs independent reference, 2^96 operand triples, depth 1, both `|->`-free combinational | **PASS** (complete over inputs) |
| P2 | intended custom-0 encoding selects DOTP; pre-existing RV32I decodes unchanged | five claims over all 2^32 words; isolation vs pristine decoder | **PASS for isolation and funct3; FAIL for funct7** — the contract is not fully implemented |
| P3 | DOTP writes the right value to the right rd; x0 stays zero; flushed DOTP updates nothing | x0 on all three read paths (rs1, rs2, accumulator); squash by NOP substitution and its decode | **PASS, but narrower than "architectural writeback"**: no ghost register file, no retirement-indexed comparison, so this is not a retirement-level writeback proof |
| P4 | forwarding and stall for rs1, rs2, old rd; consecutive DOTP; overlap; load-to-DOTP | three operands × two in-flight producers; stall and flush covers; eight-word symbolic programs, depth 10 | **PASS only with `-DS2_FIX`.** As shipped, the main RTL fails on the rs2 jump case |
| P5 | accepted DOTP eventually completes or is flushed; bounded first, unbounded if feasible | ghost register, bound 4, depth 14 | **PASS, bounded.** Unbounded: not attempted, no engine |

## 9. Corrections to numbers reported earlier

These are recorded rather than silently edited, because both were quoted in earlier notes:

| earlier | this audit | why |
|---|---|---|
| S2 counterexample "depth 6" | **step 5** | the earlier count used `grep -c '^state'` and did not subtract the initial state |
| accumulator witness "depth 7" | **step 6** | same off-by-one, plus the earlier run used a free instruction ROM where the pinned-program run constrains the search |
| decode counterexample "0x0200008B" | **0x0200000B** | same class of witness; the solver chose `rd = x0` rather than `rd = x1`. Both are valid |
| S1 described as "one guard missing" | **two guards**: `funct3` and `funct7` | only the `funct3` half was fixed on 2026-11-26 |

Stale prose: the comment inside `myCPU_p4.v` still says "counterexample at depth 6". The number in `results.csv` is authoritative; the comment was left untouched so that the hashes in this audit match the files that were actually run.


## 10. Model limitations and open questions

1. **No register has a known initial value.** `register_file.v` and `branch_predictor.v` have `initial` loops and no reset; in the formal model those are memory initialisation, not reset state. Every harness therefore states its own power-on sequence and gates assertions on it. Anything that depends on an initial value cannot be proved from the RTL alone.
2. **The clock is a free input.** This SBY build rejects `[options] clock:` and Yosys rejects a generated clock, so one BM step is one arbitrary edge for all state. That is sound for safety properties but makes one-cycle-delay reasoning fragile; two properties were rewritten to be purely combinational for that reason.
3. **The instruction memory is eight free words** selected by the core's own `pc`. Programs are therefore "anything that fits in eight words", not the real test binaries, and nothing is proved about `memory.v`, the BRAM macros, the UART or board-level reset.
4. **P4's bound is 10, P5's is 14.** Both are bounded model checks. No k-induction, no unbounded proof, no liveness engine.
5. **`mem_data` is a free input**, so a load returns an arbitrary value; no memory model is checked.
6. **The S2 fix is not in the main RTL.** Until it is, the shipped core is wrong for any consumer reading the link register as `rs2` within two cycles of `jal`/`jalr`. This is unrelated to DOTP and affects every instruction.
7. **`funct7` remains unchecked.** Whether to add the guard is a specification decision: the written encoding table says `funct7 = 0000000`, so the current RTL accepts 128 times more encodings than documented. `jasper_dotp/P2/rtl/control_unit_fullcand.v` implements the documented contract and passes all five claims.
8. **Open:** the P5 ghost matches `rd` by register number, not by instruction identity; a retirement sequence number would make the property per-instruction rather than per-register.

## 11. Independent re-run

The whole table above was executed a second time, from a copy of this directory with `runs/` deleted, on a differently loaded machine. That run is `results_partial_rerun2.csv`.

All 14 experiments reproduced with **identical** verdict, failing property, counterexample depth, cover counts, witness and configuration. Only wall clock moved, by roughly five percent in both directions; the seconds column above is from the run of record.

Two harness files, `p2_audit_miter.sv` and `p2_audit_miter_prefix.sv`, were edited after `src_manifest.sha256` was first written. `src_manifest.sha256` in this directory hashes the files as they stand now, and the re-run above was executed against the current versions, which is what makes the two hashes trustworthy.

