# Formal Verification of a Custom Signed INT8 DOTP Instruction in RISC-V

CSEE E6863 — Columbia University | Yanxiang Zhu and Zitong He

This repository is the curated source and evidence archive for the two verification tracks. The five property groups follow the project proposal.

| Property | Verification target | JasperGold | SymbiYosys |
|---|---|---|---|
| P1 | Arithmetic equivalence | J01/J02 | Combinational miter and mutations |
| P2 | Decode and legacy isolation | J17: 4/7 to 7/7 proven | Decoder audits and repaired P2 regression |
| P3 | Writeback, x0, squash | J14/J15/J16/J18 | Bounded ghost and RF-related checks |
| P4 | Forwarding, load-use, operand capture | J10/J12/J18 | Operand matrix, accumulator mutation, S3 |
| P5 | Instruction completion | J18 fixed response proven; J19 direct liveness undetermined | Tagged/slot ghost BMC, depths 12 and 16 |

- [JasperGold](JasperGold/README.md): lab proofs, SVA harnesses, screenshots and selected logs.
- [SymbiYosys](SymbiYosys/README.md): local RTL, formal harnesses, bounded proof results, mutations and simulation cross-checks.

**Version boundary:** JasperGold's J18 is the S1/S2-repaired CPU. The local final source also contains S3 changes. The two are not byte-identical or functionally proven equivalent to each other. The 38/38 J18 results must not be attributed to the local S3 version. J19 timed out; no direct unbounded liveness proof was obtained. Some forwarding assertions were vacuous because their antecedents were unreachable.

Only hand-written RTL, SV/SVA properties, selected counterexamples, key proof logs, result tables and a historical lab record are retained. Tcl, Python, SBY/Yosys launch scripts, caches, generated netlists, solver databases and duplicate run trees are intentionally omitted. This is a source/evidence archive, not a one-command runnable release. Keep the original three archives for full reproduction. See `Results/source_inventory.csv` inside each tool folder for original archive paths and SHA-256 values. The original CSV log/VCD paths are preserved for provenance and may refer to paths in the full archives rather than this curated directory.
