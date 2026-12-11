#!/usr/bin/env python3
"""BMC-only sweeps for the S3/S4 investigation.

`mode prove` runs basecase and k-induction in parallel and reports whichever
fails first; an induction failure is NOT a counterexample (it only says the
induction hypothesis is too weak).  Every conclusion below therefore comes from
`mode bmc`, which is sound from the reset state and gives real counterexamples
or nothing.

Sources are copied flat into the run directory because SBY resolves [files]
relative to the run directory, not the .sby file.
"""
import csv, os, re, shutil, subprocess, sys, time

A = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.abspath(os.path.join(A, "..", "src"))
RUN = os.path.join(A, "runs_bmc")
LOG = os.path.join(A, "logs_bmc")
for d in (RUN, LOG):
    os.makedirs(d, exist_ok=True)

ENV = dict(os.environ)
ENV["PATH"] = ("D:/tools/oss-cad-suite/bin" + os.pathsep
               + "D:/tools/oss-cad-suite/lib" + os.pathsep + ENV.get("PATH", ""))
ENV["YOSYSHQ_ROOT"] = "D:/tools/oss-cad-suite"

CORE = ["myCPU_p4.v", "alu.v", "control_unit.v", "register_file.v",
        "immediate_gen.v", "forwarding_unit.v", "hazard_detection_unit.v",
        "branch_predictor.v"]
ALL = CORE + ["p_s3s4_top.sv", "p_s3_store.sv"]
STORE = CORE + ["p_s3_store.sv"]

# group, defines, depth
GROUPS = [
    ("S3_store",        ["CONCRETE_STORE"], 10, "p_s3_store"),
    ("S3_store_free",   [], 10, "p_s3_store"),
    ("S3_bubble",       ["G_S3S4_BUBBLE"], 12, "p_s3s4_top"),
    ("S3_loaduse_rs1",  ["G_S3S4_FWD", "CONCRETE_LOADUSE", "DEP_RS1"], 12, "p_s3s4_top"),
    ("S3_loaduse_rs2",  ["G_S3S4_FWD", "CONCRETE_LOADUSE", "DEP_RS2"], 12, "p_s3s4_top"),
    ("S3_loaduse_acc",  ["G_S3S4_FWD", "CONCRETE_LOADUSE", "DEP_ACC"], 12, "p_s3s4_top"),
    ("S4_wb_align",     ["G_S3S4_WB"], 12, "p_s3s4_top"),
    ("S3_freeprog_bubble", ["G_S3S4_BUBBLE"], 14, "p_s3s4_top"),
    ("S3_freeprog_fwd", ["G_S3S4_FWD"], 14, "p_s3s4_top"),
]


def sby_text(depth, defines, top="p_s3s4_top"):
    dflags = " ".join("-D" + d for d in defines)
    files = STORE if top == "p_s3_store" else ALL
    body = "p_s3_store.sv" if top == "p_s3_store" else "p_s3s4_top.sv"
    return "\n".join([
        "[options]", "mode bmc", "depth %d" % depth, "multiclock on", "",
        "[engines]", "smtbmc bitwuzla", "",
        "[files]", "\n".join(files), "",
        "[script]",
        "read_verilog -formal -sv " + " ".join(CORE),
        "read_verilog -formal -sv %s %s" % (dflags, body),
        "prep -top %s" % top, "",
    ])


def run(group, defines, depth, top="p_s3s4_top"):
    d = os.path.join(RUN, group)
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d, exist_ok=True)
    for n in ALL:
        shutil.copy(os.path.join(SRC, n), os.path.join(d, n))
    open(os.path.join(d, "run.sby"), "w", encoding="utf-8", newline="\n").write(
        sby_text(depth, defines, top))

    t0 = time.time()
    p = subprocess.run("sby -f run.sby", cwd=d, env=ENV, shell=True,
                       capture_output=True, encoding="utf-8", errors="replace")
    dt = time.time() - t0
    out = (p.stdout or "") + (p.stderr or "")
    open(os.path.join(LOG, "%s_bmc.log" % group), "w", encoding="utf-8").write(out)

    if "DONE (PASS" in out:
        verdict = "PASS"
    elif "DONE (FAIL" in out:
        verdict = "FAIL"
    elif "DONE (ERROR" in out:
        verdict = "ERROR"
    else:
        verdict = "UNKNOWN"

    # the failing assertion and the step it failed at
    am = re.search(r"Assert failed in \S+: (\S+)", out)
    step = re.search(r"Assert failed.*?step (\d+)", out)
    if not step:
        m2 = re.findall(r"Checking assertions in step (\d+)", out)
        step_text = m2[-1] if m2 else ""
    else:
        step_text = step.group(1)

    vcd = ""
    for root, _, files in os.walk(os.path.join(d, "run")):
        for f in files:
            if f.startswith("trace") and f.endswith(".vcd"):
                vcd = os.path.relpath(os.path.join(root, f), A).replace("\\", "/")
    return dict(group=group, mode="bmc", depth=depth,
                defines=" ".join(defines), verdict=verdict,
                failing_property=am.group(1) if am else "",
                step=step_text, seconds="%.1f" % dt, vcd=vcd,
                log=os.path.relpath(os.path.join(LOG, "%s_bmc.log" % group), A))


def main():
    only = os.environ.get("ONLY")
    rows = []
    for grp in GROUPS:
        group, defines, depth = grp[0], grp[1], grp[2]
        top = grp[3] if len(grp) > 3 else "p_s3s4_top"
        if only and group not in only.split(","):
            continue
        r = run(group, defines, depth, top)
        rows.append(r)
        print("%-22s %-5s depth=%-3s %6.1fs  %-24s %s" % (
            group, r["verdict"], r["depth"], float(r["seconds"]),
            r["failing_property"] or "-", r["vcd"] or ""))
    out = os.path.join(A, "results_s3s4_bmc.csv")
    with open(out, "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)
    print("\nwrote", os.path.relpath(out, A))


if __name__ == "__main__":
    main()
