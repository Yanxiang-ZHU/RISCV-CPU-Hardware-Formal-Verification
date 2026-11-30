# =============================================================================
# P1  DOTP arithmetic equivalence -- correct RTL
#
# Launch from this directory, on an EE teaching machine:
#     cd <copy of this project>/P1
#     jg -fpv run_correct.tcl
#
# All paths are relative to P1/. Nothing here refers to any machine outside
# the lab, and nothing in this file has been run on JasperGold yet -- the
# expected results recorded below were confirmed with the local Yosys/SBY
# mirror of the same checks (see ../README.md, section 5).
#
# Expected: p1_eq PASSES (no counterexample over all 2^96 input triples);
#           all four covers reachable.
# =============================================================================

analyze -sv12 {rtl/alu.v golden/golden_dotp.v wrapper/p1_wrap_correct.sv}

elaborate -top p1_wrap_correct

# The DUT is combinational. The clock exists only because concurrent SVA needs a
# clocking event; there is no state, so no reset is declared and the clock adds
# no assumption on the data being checked.
clock clk

prove -all

if {[catch {report -summary} err]} {
    puts "report -summary not available in this release: $err"
    puts [get_property_list -include {status}]
}
