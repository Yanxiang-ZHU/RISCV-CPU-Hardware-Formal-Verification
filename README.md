# Formal Verification of a Custom Signed INT8 DOTP Instruction in RISC-V

CSEE E6863 — Columbia University | Yanxiang Zhu (yz5479), Zitong He (zh2770)

A four-lane signed INT8 dot-product accumulate (DOTP) instruction is added to an existing
five-stage RV32I core. This repository is the source and evidence archive for its formal
verification: two independent tools, five property groups, and a ledger in which every
verdict traces back to a log.

| Property | Verification target | JasperGold (lab) | SymbiYosys (local mirror) |
|---|---|---|---|
| P1 | Arithmetic equivalence | J01 / J02 | Combinational miter and mutations |
| P2 | Decode and legacy isolation | J17 4/7 → J17_FIX 7/7 | Decoder audits and repaired P2 regression |
| P3 | Writeback, x0, squash | J14 / J15 / J16 / J18 | Bounded ghost and register-file checks |
| P4 | Forwarding, load-use, operand capture | J10 / J12 / J18 | Operand matrix, accumulator mutation, S3 |
| P5 | Instruction completion | J18 bounded response proven; J19 direct liveness undetermined | Instruction-tagged ghost, BMC depth 12 and 16 |

## Documents

- `E6863_Final_Report.pdf` — the final report.
- `E6863_Status_Report_2026-11-30.pdf` — the midterm status report it supersedes.
- `Presentation/` — final slide deck: `E6863_Final_Presentation.pdf` and the editable
  `E6863_Final_Presentation.pptx` (speaker notes are in the PPTX; figures in `Presentation/figures/`).

## Repository structure

```
Formal-Verification-JasperGold/      lab FPV evidence: harnesses, RTL snapshot, per-property results
  RTL/                               exact J18 source + Baseline/ override files
  P1_Arithmetic/ … P5_Completion/    Code/ (SV / SVA harnesses) and Results/ (proof tables, CEX, logs)
  Results/proof_summary.csv          the consolidated console ledger (all J-runs)
  Results/source_inventory.csv       archive member → SHA-256 provenance table
  README.md                          per-run source configuration, harness location and lab settings
Formal-Verification-SymbiYosys/      local Yosys / SymbiYosys mirror
  RTL/                               final RTL (S1/S2/S3 fixes, monitored CPU) + Baseline/ snapshot
  P1_Arithmetic/ … P5_Completion/    Code/ (miters, top-level SVA harnesses) and Results/ (CSV + logs)
  Cross_Checks/Equivalence/          monitor-copy equivalence (myCPU vs myCPU_p4)
  Cross_Checks/Simulation/           129-row simulation regression
  README.md                          defines, depths, model limits per result
FVMethodology-FIFO/                  warm-up exercise (FIFO tutorial), not part of the project claims
fig/                                 lab screenshots from the tutorial and midterm
```

The two tool folders carry their own `README.md`; read those before re-running anything —
they state which RTL revision each experiment used and which defines reproduce a defect.

## Tools and environment

- **JasperGold FPV 2024.06p002** (Cadence, computer lab). Retained settings: dual-edge clock
  `clk`, reset `rst`, array threshold 16384, multiplier threshold 80, 120 s time limit
  (J17 used 60 s; J01 ran without a bound). Scripts are Tcl: `analyze -sv12` → elaborate →
  clock/reset → `prove -all` → report.
- **Yosys 0.70+219**, **SymbiYosys v0.70-9** with `smtbmc bitwuzla` (OSS CAD Suite),
  **Icarus Verilog 14.0** and **Verilator 5.053** for the simulation cross-check.

The launch scripts (Tcl, SBY, Yosys scripts) were intentionally omitted from this archive: the
harness sources, not the driver files, are what the results depend on. The blocks below are the
minimal drivers that reproduce the headline runs.

## How to run the SymbiYosys jobs

Each job needs only its `[options]`, `[files]` and `[engines]` block. Run `sby -f <job>.sby` from
the folder that holds the `.sby` file; the paths below are relative to `Formal-Verification-SymbiYosys/`.

**P1 — arithmetic miter (combinational, exhaustive at depth 1)**

```
[options]
mode prove
depth 1
[files]
RTL/alu.v
P1_Arithmetic/Code/golden_dotp.v
P1_Arithmetic/Code/p1_miter.v
[engines]
smtbmc bitwuzla
```

**P2 — decoder contract (combinational)**

```
[options]
mode bmc
depth 1
[files]
RTL/control_unit.v
P2_Decoding/Code/control_unit_base.v
P2_Decoding/Code/p2_audit_miter.sv
[engines]
smtbmc bitwuzla
```

Swap `control_unit.v` for `P2_Decoding/Code/control_unit_prefix.v` to reproduce the partial
(`funct3`-only) decoder, and rename the module in `p2_audit_miter.sv` accordingly if both
decode variants are compiled in one run.

**P3 / P5 — instruction-tagged ghost (sequential, bounded)**

```
[options]
mode bmc
depth 12
multiclock off
[files]
RTL/alu.v
RTL/branch_predictor.v
RTL/control_unit.v
RTL/forwarding_unit.v
RTL/hazard_detection_unit.v
RTL/immediate_gen.v
RTL/register_file.v
RTL/myCPU_p4.v
P3_Writeback/Code/p_ghost_top.sv
[engines]
smtbmc bitwuzla
```

Add `-DG_P3` or `-DG_P5` (one of them defines the assertion group), and `-DCONCRETE_DOTP` for the
pinned-program group. Use `depth 16` for the `*_deep` rows. Do **not** compile `RTL/myCPU.v`
alongside `RTL/myCPU_p4.v` — both define a CPU module. The `myCPU_p4` copy carries monitor ports
only; `RTL/forwarding_unit.v` and `RTL/myCPU*.v` hold the S1/S2/S3 repairs, each reproducible
behind `-DDOTP_NO_FUNCT7_GUARD`, `-DDOTP_NO_S2_FWD`, `-DDOTP_NO_BUBBLE_CLEAR`,
`-DDOTP_NO_MEM_FWD_GATE` and `-DDOTP_NO_ACC_FWD`.

**P4 — operand forwarding matrix** — same file list with `P4_Dependencies/Code/p_fwd_top.sv`,
add one of `-DG_P4_RS1`, `-DG_P4_RS2`, `-DG_P4_ACC`, `-DG_P4_ALL`, `-DG_P4_JUMPLINK`, and
optionally `-DDEP_RS1`/`-DDEP_RS2`/`-DDEP_ACC` or `-DCONCRETE_LOADUSE`.

**S3 / S4 — stall bubble, store and debug alignment** — same file list with
`P4_Dependencies/Code/p_s3_final.sv` (S3) or `P3_Writeback/Code/S4_alignment/p_s3_final.sv`
(S4), define `-DG_S3_BUB`, `-DG_S3_FWD`, `-DG_S3_STORE` or `-DG_S4_WB`; `-DCONCRETE_STORE` for
the pinned program. Depth 12, `mode bmc`. The before-fix verdicts are reproduced with
`-DDOTP_NO_MEM_FWD_GATE -DDOTP_NO_BUBBLE_CLEAR`.

**Monitor equivalence** — `Cross_Checks/Equivalence/Code/p_cpu_equiv.sv` with both CPUs; the
archived run used Yosys directly:

```
yosys -p "read_verilog -formal RTL/alu.v RTL/branch_predictor.v RTL/control_unit.v \
  RTL/forwarding_unit.v RTL/hazard_detection_unit.v RTL/immediate_gen.v RTL/register_file.v \
  RTL/myCPU.v RTL/myCPU_p4.v Cross_Checks/Equivalence/Code/p_cpu_equiv.sv; \
  prep -top p_cpu_equiv; flatten; equiv_simple -seq 5; equiv_induct -seq 5; equiv_status -assert"
```

The recorded result is 1171 / 1171 `$equiv` cells proven, 0 unproven.

## How to run the JasperGold jobs

For each run, open the folder named for the property, read the harness (`j18_top.sv`, `j17_top.sv`,
`p1_wrap_*.sv`, …), then in the GUI or a Tcl file:

```
analyze -sv12 RTL/alu.v RTL/control_unit.v RTL/forwarding_unit.v RTL/hazard_detection_unit.v \
  RTL/immediate_gen.v RTL/register_file.v RTL/branch_predictor.v RTL/myCPU.v \
  P3_Writeback/Code/j18_top.sv
elaborate -top j18_top -clock clk -reset rst
prove -all
report
```

Harness-to-run mapping and the exact source configuration per run are tabulated in
`Formal-Verification-JasperGold/README.md` (which revision, which `Baseline/` override, which
harness). J14 / J15 / J16 are compositional splits of the same properties (J16 is the register
file alone with `reset -none`), and J13 is the monolithic attempt that hit the time limit.

## Where to look for results

| What you want | File |
|---|---|
| All JasperGold runs, one row each | `Formal-Verification-JasperGold/Results/proof_summary.csv` |
| Per-property JasperGold detail | `Formal-Verification-JasperGold/P*_*/Results/` |
| Local P1/P2 ledgers, including mutation rows | `Formal-Verification-SymbiYosys/P1_Arithmetic/Results/`, `…/P2_Decoding/Results/` |
| Ghost (P3/P5) and S3/S4 verdicts | `…/P3_Writeback/Results/ghost_results.csv`, `…/P4_Dependencies/Results/S3_before_after.csv` |
| Simulation regression (129 rows) | `…/Cross_Checks/Simulation/Results/sim_regression.csv` |
| Counterexample waveforms | per-property `Results/Waveforms/` |

Every CSV row records the mode (`bmc` / `prove` / `cover`), the depth, the defines, the verdict,
the failing property, the counterexample step, and the log path.

## Reproducing the main report claims

| Report claim | Source |
|---|---|
| P1 is exhaustive over 2^96 operand triples | `p1_miter.v`, depth 1; `P1_Arithmetic/Results/fixed_regression.csv` |
| J01 proves P1 unbounded in 302.6 s | `Results/proof_summary.csv` |
| Decoder missed `funct7`; `0x0200000B` is the witness | `P2_Decoding/Code/p2_audit_miter.sv`, `per_claim_audit.csv`, `S1_funct7_candidate.diff` |
| J17 4/7 → J17_FIX 7/7 | `Results/proof_summary.csv`, `P2_Decoding/Results/` |
| S2 jump-link forwarding is a real defect | `P4_Dependencies/Results/S2_bypass.diff`, J12 CEX screenshot |
| S3 stall bubble and store forwarding are real defects | `P4_Dependencies/Results/S3_before_after.csv` (before/after verdicts + defines) |
| S4 debug-bus alignment is not a defect | `P3_Writeback/Results/S4_alignment.csv` |
| J16 register file 66/66 | `Results/proof_summary.csv`; harness `P3_Writeback/Code/j16_top.sv` |
| J18 integrated CPU 38/38 (two vacuous) | `Results/proof_summary.csv`; harness `P3_Writeback/Code/j18_top.sv`; 66/71 covers |
| Formal catches 10/10 real mutations, simulation 6/10 | `P1_Arithmetic/Results/mutation_results.csv` |
| P5 bounded 3-cycle response proven; direct liveness undetermined | `j18_top.sv` (`p5_bounded_completion`), `P5_Completion/Code/p5_eventual_completion.sva.txt`, J19 row in `proof_summary.csv` |
| Monitor copy equals the shipping core | `Cross_Checks/Equivalence/Results/equiv_rerun.log` |

## Scope, limitations and provenance notes

- **The proof is not an end-to-end refinement proof.** It establishes five stage-level properties
  over a symbolic-ROM, free-clock, reset-gated model. Unbounded liveness was not proven (J19).
- **JasperGold's J18 is the S1/S2-repaired CPU**; the local final source also contains the S3
  changes, and the two revisions are not proven equivalent to each other. The 38/38 result must
  not be attributed to the local S3 revision.
- **Two J18 assertions are vacuous** (unreachable antecedents) and are reported as such, not
  counted as evidence. J12 had the same issue.
- **Bounded is bounded.** BMC at depth 12 / 16 shows the properties hold from reset; it is not a
  proof for all cycles, and `mode prove` induction failures are not counterexamples.
- **Comment translation.** The RTL copies had Chinese comments in the supplied template; they were
  translated to English for this English-only archive. Logic is unchanged (verified by stripping
  comments and comparing). `Results/source_inventory.csv` records the SHA-256 of the *original*
  archive members, so those hashes refer to the archive, not to the translated copies.
- **Midterm logs are raw.** A few `P*/Results/Midterm/*.log` files still contain the original local
  run-directory path, which was non-ASCII. They were left verbatim as evidence.
- **Simulation rows are result rows, not passing tests:** 129 rows = 86 PASS, 0 FAIL, 41 BLOCKED,
  2 UNKNOWN. Testbench/board infrastructure is not included.
