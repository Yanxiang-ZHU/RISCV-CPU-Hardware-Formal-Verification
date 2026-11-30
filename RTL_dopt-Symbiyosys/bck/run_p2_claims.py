"""P2 claim matrix.

SBY reports only the first failing assertion, so a mutant's FAIL is not by itself
evidence that the mutation was detected: the unmutated current decoder already
fails `p2_a5_bad_funct7`, because the funct7 half of the contract is not
implemented. This script therefore evaluates every claim separately with
`sat -prove`, for the two baselines and for each decode mutant, so the audit can
report the *delta* against the matching baseline rather than a bare FAIL.
"""
import csv, os, subprocess

A = os.path.dirname(os.path.abspath(__file__))
S = os.path.join(A, "src")
RUN = os.path.join(A, "runs")
ENV = dict(os.environ)
ENV["PATH"] = ("D:/tools/oss-cad-suite/bin" + os.pathsep + "D:/tools/oss-cad-suite/lib"
               + os.pathsep + ENV.get("PATH", ""))

# wire names, not assertion labels: `sat -prove` resolves signals
CLAIMS = ["p2_a1", "p2_a2", "p2_a3", "p2_a4", "p2_a5"]
NAMES = {"p2_a1": "isolation", "p2_a2": "no_illegal_wb", "p2_a3": "legal_tuple",
         "p2_a4": "bad_funct3", "p2_a5": "bad_funct7"}


def claims_for(dut_file, dut_module, top, label):
    """Evaluate the five claim wires for one decoder."""
    res = {}
    for c in CLAIMS:
        cmd = ('yosys -q -p "read_verilog -formal -sv -I. %s control_unit_base.v '
               'p2_audit_miter_%s.sv; prep -top %s; flatten; delete t:\\$check; '
               'sat -verify -prove %s 1 -max 1"'
               % (dut_file, dut_module, top, c))
        p = subprocess.run(cmd, shell=True, capture_output=True, encoding="utf-8", errors="replace", env=ENV)
        res[c] = "PASS" if p.returncode == 0 else "FAIL"
    return label, res


def main():
    rows = []

    # baselines: the pre-fix decoder and the current decoder, both against the
    # generic miter that instantiates `control_unit`
    for label, f, mod in [("baseline_prefix", "control_unit_prefix.v", "prefix"),
                          ("baseline_current", "control_unit.v", "current")]:
        d = os.path.join(RUN, label)
        os.makedirs(d, exist_ok=True)
        import shutil, re as _re
        txt = open(os.path.join(S, f), encoding="utf-8", newline="").read()
        # the miter instantiates `control_unit`; normalise whichever file was staged
        txt = _re.sub(r"module\s+control_unit\w*\s*\(", "module control_unit(", txt, count=1)
        open(os.path.join(d, "control_unit.v"), "w", encoding="utf-8", newline="").write(txt)
        shutil.copy(os.path.join(S, "control_unit_base.v"), d)
        shutil.copy(os.path.join(S, "p2_audit_miter.sv"), d)
        shutil.copy(os.path.join(S, "dotp_events.svh"), d)
        res = {}
        for c in CLAIMS:
            cmd = ('yosys -q -p "read_verilog -formal -sv -I. control_unit.v control_unit_base.v '
                   'p2_audit_miter.sv; prep -top p2_audit_miter; flatten; delete t:\\$check; '
                   'sat -verify -prove %s 1 -max 1"' % c)
            p = subprocess.run(cmd, shell=True, cwd=d, capture_output=True, text=True, env=ENV)
            res[c] = "PASS" if p.returncode == 0 else "FAIL"
        rows.append(dict(label=label, **res))
        print("%-18s %s" % (label, "  ".join("%s=%s" % (NAMES[c], res[c]) for c in CLAIMS)))

    # decode mutants
    for eid in ["C1_alu_src", "C2_no_writeback", "C3_illegal_wb", "C4_rs_swap", "C5_spurious_load"]:
        import glob as _g
        cands = _g.glob(os.path.join(RUN, eid, "*_prove", "src"))
        if not cands:
            print("skip (no sby src dir):", eid)
            continue
        d = cands[0]
        res = {}
        for c in CLAIMS:
            cmd = ('yosys -q -p "read_verilog -formal -sv -I. control_unit_mut.v '
                   'control_unit_base.v p2_audit_miter.sv; prep -top p2_audit_miter; flatten; '
                   'delete t:\\$check; sat -verify -prove %s 1 -max 1"' % c)
            p = subprocess.run(cmd, shell=True, cwd=d, capture_output=True, text=True, env=ENV)
            res[c] = "PASS" if p.returncode == 0 else "FAIL"
        rows.append(dict(label=eid, **res))
        print("%-18s %s" % (eid, "  ".join("%s=%s" % (NAMES[c], res[c]) for c in CLAIMS)))

    with open(os.path.join(A, "p2_claims.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=["label"] + CLAIMS)
        w.writeheader(); w.writerows(rows)
    print("\nwrote p2_claims.csv")


if __name__ == "__main__":
    main()
