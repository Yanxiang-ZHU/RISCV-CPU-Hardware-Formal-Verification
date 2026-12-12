# JasperGold (Cadence FPV 2024.06p002)

`RTL/` is the exact J18 source. `RTL/Baseline/` holds only the two older files that differ from J18; they are replacement files, not additional modules to compile alongside the repaired version. All other CPU RTL files were byte-identical in the supplied J10–J18 archive where present.

| Experiment | Source configuration | Harness location |
|---|---|---|
| J01/J02 | P1 original arithmetic wrapper, correct/mutant ALU | P1_Arithmetic/Code; use `RTL/alu.v` or `RTL/golden_dotp.v` where a byte-identical copy was deduplicated |
| J10/J12 | J18 RTL with both Baseline overrides | P4_Dependencies/Code |
| J12_FIX, J13–J15, J17 baseline | J18 RTL with Baseline/control_unit.v only | P4, P3, P2 Code folders |
| J17_FIX, J18, J10_FINAL | J18 RTL, no overrides | P2, P3, P4 Code folders |
| J16 | J18 register_file.v alone | P3_Writeback/Code/j16_top.sv |
| J19 | J18 plus additional direct liveness assertion | P5_Completion/Code/p5_eventual_completion.sva.txt |

The full J18 checker is stored once in `P3_Writeback/Code/j18_top.sv`; it also contains P4 forwarding/capture and P5 completion assertions. P3/P5 shared ghost code is not split apart because that would change the tested source. J10's simulation uses `j10_sim_top.sv` and `j10_sim.sv` with the baseline core.

Lab settings retained for reference: J10/J12–J15/J18 used dual-edge clock, reset `rst`, array threshold 16384 and multiplier threshold 80. J16 used dual-edge clock and `reset -none`, array threshold 16384. J17 used `clock clk` and `reset -none`. J12–J16/J18 used 120-second limits; J17 used 60 seconds. J01 historical source/record are retained, but the final original lab elaboration log is not available. For J19 use the J18 scope and the archived additional property, with a 120-second limit. No proof was rerun during cleanup.

`Results/proof_summary.csv` is the consolidated report ledger. Selected screenshots use the original WEBP files; early J01–J09 screenshots come from the midterm Overleaf archive. Console files containing only the startup banner and an empty proof-results file were omitted. The original archive remains necessary to reproduce the exact Tcl launch sequence. GUI-only commands and diagnostic assertions are documented in the retained logs, not re-created as tested HDL.
