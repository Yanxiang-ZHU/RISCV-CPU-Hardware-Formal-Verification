#!/usr/bin/env python3
"""P3 / P5 campaign on the instruction-specific ghost pipeline.

BMC only.  `mode prove` reports an induction failure as FAIL and that is not a
counterexample, so nothing here is concluded from `prove`.
"""
import csv, os, shutil, subprocess, time, re

A = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.abspath(os.path.join(A, "..", "src"))
RUN = os.path.join(A, "runs_ghost")
LOG = os.path.join(A, "logs_ghost")
for d in (RUN, LOG):
    os.makedirs(d, exist_ok=True)

ENV = dict(os.environ)
ENV["PATH"] = ("D:/tools/oss-cad-suite/bin" + os.pathsep + "D:/tools/oss-cad-suite/lib"
               + os.pathsep + ENV.get("PATH", ""))
ENV["YOSYSHQ_ROOT"] = "D:/tools/oss-cad-suite"

CORE = ["myCPU_p4.v", "alu.v", "control_unit.v", "register_file.v",
        "immediate_gen.v", "forwarding_unit.v", "hazard_detection_unit.v",
        "branch_predictor.v"]
FILES = CORE + ["p_ghost_top.sv"]

GROUPS = [
    ("P5_free",      ["G_P5"], 12),
    ("P5_dotp",      ["G_P5", "CONCRETE_DOTP"], 12),
    ("P3_free",      ["G_P3"], 12),
    ("P3_dotp",      ["G_P3", "CONCRETE_DOTP"], 12),
    ("P5_deep",      ["G_P5"], 16),
    ("P3_deep",      ["G_P3"], 16),
]


def sby_text(depth, defines):
    dflags = " ".join("-D" + d for d in defines) or ""
    return "\n".join([
        "[options]", "mode bmc", "depth %d" % depth, "multiclock on", "",
        "[engines]", "smtbmc bitwuzla", "",
        "[files]", "\n".join(FILES), "",
        "[script]",
        "read_verilog -formal -sv " + " ".join(CORE),
        "read_verilog -formal -sv %s p_ghost_top.sv" % dflags,
        "prep -top p_ghost_top", "",
    ])


def run(group, defines, depth):
    d = os.path.join(RUN, group)
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d, exist_ok=True)
    for n in FILES:
        shutil.copy(os.path.join(SRC, n), os.path.join(d, n))
    open(os.path.join(d, "run.sby"), "w", encoding="utf-8", newline="\n").write(
        sby_text(depth, defines))
    t0 = time.time()
    p = subprocess.run("sby -f run.sby", cwd=d, env=ENV, shell=True,
                       capture_output=True, encoding="utf-8", errors="replace")
    dt = time.time() - t0
    out = (p.stdout or "") + (p.stderr or "")
    open(os.path.join(LOG, "%s.log" % group), "w", encoding="utf-8").write(out)

    if "DONE (PASS" in out: verdict = "PASS"
    elif "DONE (FAIL" in out: verdict = "FAIL"
    elif "DONE (ERROR" in out: verdict = "ERROR"
    else: verdict = "UNKNOWN"

    am = re.search(r"Assert failed in \S+: (\S+)", out)
    reached = len(re.findall(r"Reached cover statement", out))
    unreach = re.findall(r"Unreached cover statement at \S+: (\S+) \(", out)
    vcd = ""
    for root, _, files in os.walk(os.path.join(d, "run")):
        for f in files:
            if f.startswith("trace") and f.endswith(".vcd"):
                vcd = os.path.relpath(os.path.join(root, f), A).replace("\\", "/")
    return dict(group=group, mode="bmc", depth=depth, defines=" ".join(defines),
                verdict=verdict, failing_property=am.group(1) if am else "",
                covers_reached=reached, covers_unreached=len(unreach),
                seconds="%.1f" % dt, vcd=vcd,
                log=os.path.relpath(os.path.join(LOG, "%s.log" % group), A))


def main():
    only = os.environ.get("ONLY")
    rows = []
    for group, defines, depth in GROUPS:
        if only and group not in only.split(","):
            continue
        r = run(group, defines, depth)
        rows.append(r)
        print("%-16s %-5s depth=%-3s %6.1fs  %-30s cov=%s un=%s" % (
            group, r["verdict"], r["depth"], float(r["seconds"]),
            r["failing_property"] or "-", r["covers_reached"],
            r["covers_unreached"]))
    out = os.path.join(A, "results_ghost.csv")
    with open(out, "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
        w.writeheader(); w.writerows(rows)
    print("\nwrote", os.path.relpath(out, A))


if __name__ == "__main__":
    main()
