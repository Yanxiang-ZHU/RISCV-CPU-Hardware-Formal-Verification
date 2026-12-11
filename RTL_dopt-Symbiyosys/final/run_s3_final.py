#!/usr/bin/env python3
"""S3 campaign against p_s3_final.sv.  BMC only -- `mode prove` reports an
induction failure as FAIL and that is not a counterexample.

Sources are copied flat into the run directory because SBY resolves [files]
relative to the run directory, not the .sby file.
"""
import csv, os, shutil, subprocess, time, re

A = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.abspath(os.path.join(A, "..", "src"))
RUN = os.path.join(A, "runs_s3")
LOG = os.path.join(A, "logs_s3")
for d in (RUN, LOG):
    os.makedirs(d, exist_ok=True)

ENV = dict(os.environ)
ENV["PATH"] = ("D:/tools/oss-cad-suite/bin" + os.pathsep + "D:/tools/oss-cad-suite/lib"
               + os.pathsep + ENV.get("PATH", ""))
ENV["YOSYSHQ_ROOT"] = "D:/tools/oss-cad-suite"

CORE = ["myCPU_p4.v", "alu.v", "control_unit.v", "register_file.v",
        "immediate_gen.v", "forwarding_unit.v", "hazard_detection_unit.v",
        "branch_predictor.v"]
FILES = CORE + ["p_s3_final.sv"]

GROUPS = [
    ("S3_bub_free",        ["G_S3_BUB"], 12),
    ("S3_bub_pinned",      ["G_S3_BUB", "CONCRETE_STORE"], 12),
    ("S3_fwd_free",        ["G_S3_FWD"], 12),
    ("S3_fwd_pinned",      ["G_S3_FWD", "CONCRETE_STORE"], 12),
    ("S3_store_free",      ["G_S3_STORE"], 12),
    ("S3_store_pinned",    ["G_S3_STORE", "CONCRETE_STORE"], 12),
    ("S4_wb_free",         ["G_S4_WB"], 12),
    ("S4_wb_pinned",       ["G_S4_WB", "CONCRETE_STORE"], 12),
]


def sby_text(depth, defines):
    dflags = " ".join("-D" + d for d in defines)
    return "\n".join([
        "[options]", "mode bmc", "depth %d" % depth, "multiclock on", "",
        "[engines]", "smtbmc bitwuzla", "",
        "[files]", "\n".join(FILES), "",
        "[script]",
        "read_verilog -formal -sv " + " ".join(CORE),
        "read_verilog -formal -sv %s p_s3_final.sv" % dflags,
        "prep -top p_s3_final", "",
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
    steps = re.findall(r"Checking assertions in step (\d+)", out)
    reached = re.findall(r"Reached cover statement in step (\d+).*?: (\S+) \(", out)
    unreach = re.findall(r"Unreached cover statement at \S+: (\S+) \(", out)
    vcd = ""
    for root, _, files in os.walk(os.path.join(d, "run")):
        for f in files:
            if f.startswith("trace") and f.endswith(".vcd"):
                vcd = os.path.relpath(os.path.join(root, f), A).replace("\\", "/")
    return dict(group=group, mode="bmc", depth=depth, defines=" ".join(defines),
                verdict=verdict,
                failing_property=am.group(1) if am else "",
                last_step=steps[-1] if steps else "",
                covers_reached=len(reached), covers_unreached=len(unreach),
                unreached_list=";".join(unreach),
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
        print("%-22s %-5s depth=%-3s %6.1fs  %-40s cov=%s/%s" % (
            group, r["verdict"], r["depth"], float(r["seconds"]),
            r["failing_property"] or "-", r["covers_reached"],
            r["covers_reached"] + r["covers_unreached"]))
    out = os.path.join(A, "results_s3.csv")
    with open(out, "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
        w.writeheader(); w.writerows(rows)
    print("\nwrote", os.path.relpath(out, A))


if __name__ == "__main__":
    main()
