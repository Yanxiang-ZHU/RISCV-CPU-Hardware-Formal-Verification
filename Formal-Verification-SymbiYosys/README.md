# SymbiYosys / Yosys / Bitwuzla

`RTL/` contains the supplied final local source, including S1/S2/S3 fixes and the monitored CPU. `RTL/Baseline/` contains exact audit-era replacement files wherever the bytes differ from final source. Select the appropriate revision rather than compiling both. The audit snapshot matches the original `src_midterm` code after line-ending normalization; the exact audit bytes are kept to match archived result hashes.

| Group | Retained code and results |
|---|---|
| P1 | Independent golden model, miter, original and fixed regression, ALU mutation outcomes |
| P2 | Decoder miters, base and prefix decoder, encoding helpers, per-claim audit, S1 diffs and witnesses |
| P3 | Flush checker, final P3/P5 ghost, S4 alignment checker and bounded results |
| P4 | Forwarding matrix and accumulator checker, S3 checker versions and before/after results, VCDs |
| P5 | Original pending monitor, final ghost results and cover witness; final ghost source shared at P3_Writeback/Code/p_ghost_top.sv |
| Cross_Checks | Instrumentation equivalence result and simulation regression; these are cross-property evidence, not a sixth proposal property |

### Verification configuration

- P1/P2 are combinational, depth 1. P1 miter compares independent signed-byte arithmetic; P2 miter checks exact decoder tuple and legacy isolation. P1/P2 result tables state `bmc`, `prove` or `sat-prove` as actually reported.
- Midterm P3/P4/P5 run configurations and defines are in each `Results/Midterm/rerun_results.csv`; use the audit-era RTL overrides and the audit-era checker copies if present. Do not interpret induction failure as a reachable CEX.
- Final ghost uses `myCPU_p4` and `p_ghost_top`, `multiclock on`, `smtbmc bitwuzla`, BMC depths 12/16, `G_P3` or `G_P5`, and `CONCRETE_DOTP` for pinned DOTP groups. These are bounded checks in a restricted symbolic-ROM model, not unbounded proofs. The final source snapshots for the inspected P3/P5 deep runs match current RTL exactly.
- Final S3 uses `P4_Dependencies/Code/p_s3_final.sv` from the actual S3 run snapshots (different from the later S4 version); S4 uses `P3_Writeback/Code/S4_alignment/p_s3_final.sv`. S3/S4 BMC depth 12; defines `G_S3_BUB`, `G_S3_FWD`, `G_S3_STORE`, or `G_S4_WB`, and `CONCRETE_STORE` for pinned groups. Before-fix reproduction uses `DOTP_NO_MEM_FWD_GATE` and `DOTP_NO_BUBBLE_CLEAR` as reported. Some original before-fix logs were overwritten by after-fix runs; the summary CSV records both but is not a replacement for the missing raw logs.
- The 1171/1171 `$equiv` result was obtained with Yosys `equiv_make`, `equiv_simple -seq 5`, `equiv_induct -seq 5`, `equiv_status -assert`. This is the monitor-equivalence experiment, not equivalence of the local and Jasper repaired CPU revisions. A separate output-miter attempt is labeled independently.

Simulation regression: 129 recorded rows, 86 PASS, 0 FAIL, 41 BLOCKED, 2 UNKNOWN. These are result rows, not 129 independent passing tests. Testbench/board infrastructure is not included in the uploaded source archive; original log paths are retained. Mutation results distinguish artificial variants from real RTL defects. The per-claim decoder audit matters because the earlier decoder baseline already failed the funct7 check.

All RTL and checker files are copied without editing. The result CSVs retain original verdicts and bounds. Launch scripts, generated databases, duplicate run snapshots and transient simulation artifacts are intentionally omitted. Full reproduction requires the original archives and tool environment.
