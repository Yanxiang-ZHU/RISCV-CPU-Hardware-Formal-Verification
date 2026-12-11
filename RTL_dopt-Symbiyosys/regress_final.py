#!/usr/bin/env python3
"""P1 + P2 regression for the final stage.

Runs the two property groups that are supposed to be *closed* after the S1/S2
repairs, against any staged source directory, and records what it sees.

    python regress_final.py            # src/  (S1+S2 fixed)  -> results_final/fixed_*
    python regress_final.py --src src_midterm --tag midterm
                                       # pre-fix snapshot      -> results_final/midterm_*

P1  alu.v  vs golden_dotp.v, exhaustive over 2^96 operand triples, depth 1.
P2  the five decode claims over 2^32 instruction words, evaluated one at a
    time with `sat -prove`, because `sby` stops at the first failing assertion
    and a bare FAIL is not evidence that a given claim was the one that broke.

Sources are copied into each run directory so the sby [files] section can use
flat names -- SBY resolves [files] relative to the *run* directory, not to the
.sby file, which is the single most common way to lose an hour on Windows.

Nothing here writes a verdict it did not observe.
"""
import argparse
import csv
import hashlib
import os
import re
import shutil
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
SBY_BIN = r"D:/tools/oss-cad-suite/bin"
SBY_ROOT = r"D:/tools/oss-cad-suite"

ENV = dict(os.environ)
ENV["PATH"] = SBY_BIN + os.pathsep + SBY_ROOT + r"\lib" + os.pathsep + ENV.get("PATH", "")
ENV["YOSYSHQ_ROOT"] = SBY_ROOT

CLAIMS = ["p2_a1", "p2_a2", "p2_a3", "p2_a4", "p2_a5"]
CLAIM_NAMES = {
    "p2_a1": "isolation",
    "p2_a2": "no_illegal_wb",
    "p2_a3": "legal_tuple",
    "p2_a4": "bad_funct3",
    "p2_a5": "bad_funct7",
}


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()[:16]


def run_sby(rundir, task, mode, depth, files, script, engines="smtbmc bitwuzla"):
    """Write <rundir>/run.sby for one task and execute it. Returns the log text."""
    txt = ["[tasks]", task, "", "[options]", "%s: mode %s" % (task, mode),
           "%s: depth %d" % (task, depth), "", "[engines]", engines, "",
           "[files]", "\n".join(files), "", "[script]", "\n".join(script), ""]
    os.makedirs(rundir, exist_ok=True)
    sby = os.path.join(rundir, "run.sby")
    open(sby, "w", encoding="utf-8", newline="\n").write("\n".join(txt))
    p = subprocess.run("sby -f run.sby %s" % task, cwd=rundir, env=ENV, shell=True,
                       capture_output=True, encoding="utf-8", errors="replace")
    out = (p.stdout or "") + (p.stderr or "")
    open(os.path.join(rundir, "console.txt"), "w", encoding="utf-8").write(out)
    return out


def verdict_of(out):
    for tag, v in (("DONE (PASS", "PASS"), ("DONE (FAIL", "FAIL"),
                   ("DONE (ERROR", "ERROR"), ("DONE (TIMEOUT", "TIMEOUT")):
        if tag in out:
            return v
    return "UNKNOWN"


def engine_dir(rundir, task):
    hits = sorted(glob_glob(os.path.join(rundir, "*", "engine_0")))
    for h in hits:
        if os.path.basename(os.path.dirname(h)).endswith("_" + task):
            return h
    return hits[0] if hits else os.path.join(rundir, task, "engine_0")


def glob_glob(pat):
    import glob
    return glob.glob(pat)


def covers(out):
    reached = len(re.findall(r"Reached cover statement", out))
    unreached = re.findall(r"Unreached cover statement at \S+: (\S+)", out)
    return reached, ",".join(unreached)


def cex_step(rundir, task):
    smtc = os.path.join(engine_dir(rundir, task), "trace.smtc")
    if not os.path.exists(smtc):
        return ""
    n = sum(1 for l in open(smtc, errors="replace") if l.startswith("state "))
    return str(max(0, n - 1))


def witness(rundir, task):
    tb = os.path.join(engine_dir(rundir, task), "trace_tb.v")
    if not os.path.exists(tb):
        return ""
    txt = open(tb, errors="replace").read()
    out = []
    for sig in ("PI_instr", "PI_a", "PI_b", "PI_acc"):
        m = re.search(r"%s = 32'b([01xz]+);" % sig, txt)
        if m and set(m.group(1)) <= set("01"):
            out.append("%s=0x%08X" % (sig[3:], int(m.group(1), 2)))
    return " ".join(out)


def vcd_of(rundir, task):
    for p in sorted(glob_glob(os.path.join(engine_dir(rundir, task), "trace*.vcd"))):
        return os.path.relpath(p, rundir).replace(os.sep, "/")
    return ""


def stage(srcline, rundir, names):
    """Copy the named sources into rundir so [files] can be flat."""
    os.makedirs(rundir, exist_ok=True)
    got = []
    for n in names:
        src = os.path.join(srcline, n)
        if not os.path.exists(src):
            raise SystemExit("missing source: %s" % src)
        shutil.copy(src, rundir)
        got.append(n)
    return got


# --------------------------------------------------------------------------
# P1
# --------------------------------------------------------------------------
def do_p1(srcline, runs, rows, tag):
    d = os.path.join(runs, "P1_prove")
    files = stage(srcline, d, ["alu.v", "golden_dotp.v", "p1_miter.v"])
    script = ["read_verilog -formal -sv alu.v golden_dotp.v p1_miter.v",
              "prep -top p1_miter"]
    for mode, depth, task in (("prove", 1, "prove"), ("cover", 1, "cover")):
        t0 = time.time()
        out = run_sby(d, task, mode, depth, files, script)
        dt = time.time() - t0
        v = verdict_of(out)
        reached, un = covers(out)
        if mode == "cover" and reached:
            v = "PASS" if not un else "PARTIAL"
        rows.append(dict(
            group="P1", experiment="P1_%s" % task, mode=mode, depth=depth,
            defines="-", verdict=v, failing_property="", cex_step="",
            covers_reached=reached, covers_unreached=un, witness="",
            seconds="%.1f" % dt,
            sources=";".join("%s=%s" % (n, sha(os.path.join(srcline, n))) for n in files),
            vcd=vcd_of(d, task), log="runs/P1_prove/console.txt"))
        print("  P1_%-5s %-8s %.1fs  covers=%s/%s%s" % (
            task, v, dt, reached, 2, ("  " + un) if un else ""))


# --------------------------------------------------------------------------
# P2
# --------------------------------------------------------------------------
def stage_p2(srcline, rundir, decoder_file):
    """decoder_file is the RTL to judge; it is normalised to `module control_unit`
    so the generic miter can instantiate it."""
    os.makedirs(rundir, exist_ok=True)
    txt = open(os.path.join(srcline, decoder_file), encoding="utf-8", newline="").read()
    txt = re.sub(r"module\s+control_unit\w*\s*\(", "module control_unit(", txt, count=1)
    open(os.path.join(rundir, "control_unit.v"), "w", encoding="utf-8", newline="").write(txt)
    shutil.copy(os.path.join(srcline, "control_unit_base.v"), rundir)
    shutil.copy(os.path.join(srcline, "p2_audit_miter.sv"), rundir)
    shutil.copy(os.path.join(srcline, "dotp_events.svh"), rundir)
    return ["control_unit.v", "control_unit_base.v", "p2_audit_miter.sv", "dotp_events.svh"]


def do_p2(srcline, runs, rows, tag, decoder="control_unit.v", label="P2_current"):
    d = os.path.join(runs, label)
    files = stage_p2(srcline, d, decoder)
    script = ["read_verilog -formal -sv control_unit.v control_unit_base.v p2_audit_miter.sv",
              "prep -top p2_audit_miter"]

    # -- per-claim matrix (the only thing that separates "claim X failed"
    #    from "the run stopped early") --
    claim_res = {}
    for c in CLAIMS:
        cmd = ('yosys -q -p "read_verilog -formal -sv control_unit.v control_unit_base.v '
               'p2_audit_miter.sv; prep -top p2_audit_miter; flatten; delete t:\\$check; '
               'sat -verify -prove %s 1 -max 1"' % c)
        p = subprocess.run(cmd, shell=True, cwd=d, capture_output=True,
                           encoding="utf-8", errors="replace", env=ENV)
        claim_res[c] = "PASS" if p.returncode == 0 else "FAIL"
        rows.append(dict(
            group="P2", experiment="%s_claim_%s" % (label, c), mode="sat-prove",
            depth=1, defines="-", verdict=claim_res[c], failing_property=c,
            cex_step="", covers_reached="", covers_unreached="",
            witness="", seconds="",
            sources=";".join("%s=%s" % (n, sha(os.path.join(d, n))) for n in files),
            vcd="", log="runs/%s/console.txt" % label))
    print("  %s claims: %s" % (label, "  ".join(
        "%s=%s" % (CLAIM_NAMES[c], claim_res[c]) for c in CLAIMS)))

    # -- one sby run each for prove and cover, to get depth/runtime/vcd --
    for mode, depth, task in (("prove", 1, "prove"), ("cover", 1, "cover")):
        t0 = time.time()
        out = run_sby(d, task, mode, depth, files, script)
        dt = time.time() - t0
        v = verdict_of(out)
        reached, un = covers(out)
        if mode == "cover" and reached:
            v = "PASS" if not un else "PARTIAL"
        am = re.search(r"Assert failed in \S+: (\S+)", out)
        rows.append(dict(
            group="P2", experiment="%s_%s" % (label, task), mode=mode, depth=depth,
            defines="-", verdict=v, failing_property=am.group(1) if am else "",
            cex_step=cex_step(d, task), covers_reached=reached,
            covers_unreached=un, witness=witness(d, task), seconds="%.1f" % dt,
            sources=";".join("%s=%s" % (n, sha(os.path.join(d, n))) for n in files),
            vcd=vcd_of(d, task), log="runs/%s/console.txt" % label))
        print("  %s_%-5s %-8s %.1fss  covers=%s%s" % (
            label, task, v, dt, reached, ("  unreached=" + un) if un else ""))
    return claim_res


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="src")
    ap.add_argument("--tag", default="fixed")
    a = ap.parse_args()

    srcline = os.path.join(HERE, a.src) if not os.path.isabs(a.src) else a.src
    if not os.path.isdir(srcline):
        sys.exit("no such source dir: %s" % srcline)
    runs = os.path.join(HERE, "runs_final", a.tag)
    shutil.rmtree(runs, ignore_errors=True)
    os.makedirs(runs, exist_ok=True)

    print("source : %s" % srcline)
    print("runs   : %s" % runs)
    rows = []
    do_p1(srcline, runs, rows, a.tag)
    do_p2(srcline, runs, rows, a.tag)

    out = os.path.join(HERE, "results_final", "%s_p1p2.csv" % a.tag)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    cols = ["group", "experiment", "mode", "depth", "defines", "verdict",
            "failing_property", "cex_step", "covers_reached", "covers_unreached",
            "witness", "seconds", "sources", "vcd", "log"]
    with open(out, "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=cols)
        w.writeheader()
        w.writerows(rows)
    print("\nwrote %s (%d rows)" % (os.path.relpath(out, HERE).replace(os.sep, "/"), len(rows)))


if __name__ == "__main__":
    main()
