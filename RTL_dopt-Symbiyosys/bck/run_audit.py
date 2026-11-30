"""Task A runner: re-execute every experiment in a fresh directory, from the
sources staged in ./src, and record the evidence the report needs.

For each run it captures:
  experiment id, sby script, task, tool versions, sources (by hash), the define
  set, proof mode, depth, wall-clock seconds, verdict, counterexample depth, and
  the path of the VCD the engine wrote.

Nothing is copied from earlier logs; every row below is executed here.
"""
import csv, glob, hashlib, json, os, re, subprocess, time

A = os.path.dirname(os.path.abspath(__file__))
S = os.path.join(A, "src")
RUN = os.path.join(A, "runs")
LOG = os.path.join(A, "logs")
os.makedirs(RUN, exist_ok=True)
os.makedirs(LOG, exist_ok=True)

BIN = "D:/tools/oss-cad-suite/bin"
ENV = dict(os.environ)
ENV["PATH"] = (BIN + os.pathsep + "D:/tools/oss-cad-suite/lib" + os.pathsep
               + ENV.get("PATH", ""))
ENV["YOSYSHQ_ROOT"] = "D:/tools/oss-cad-suite"

CORE = ["alu.v", "control_unit.v", "forwarding_unit.v", "hazard_detection_unit.v",
        "immediate_gen.v", "register_file.v", "branch_predictor.v"]


def sha(name):
    p = os.path.join(S, name)
    return hashlib.sha256(open(p, "rb").read()).hexdigest()[:16] if os.path.exists(p) else "-"


def up(xs):
    """SBY resolves [files] against the run directory, so the staged sources are
    addressed as ../../src/<name>; the [script] lines use the flat basenames SBY
    copies into <task>/src/."""
    return ["../../src/" + x for x in xs]


def sby_text(task, mode, depth, files, script, engines="smtbmc bitwuzla"):
    return ("[tasks]\n%s\n\n[options]\n%s: mode %s\n%s: depth %d\n\n[engines]\n%s\n\n"
            "[files]\n%s\n\n[script]\n%s\n" % (task, task, mode, task, depth, engines,
                                               "\n".join(files), "\n".join(script)))


def engine_dir(d, task):
    # sby prefixes the work dir with the script name: run.sby + task prove ->
    # <rundir>/run_prove/engine_0. Glob it rather than guess the prefix.
    hits = sorted(glob.glob(os.path.join(d, "*", "engine_0")))
    hits = [h for h in hits if ("_" + task) in os.path.basename(os.path.dirname(h))]
    return hits[0] if hits else os.path.join(d, task, "engine_0")


def cex_depth(d, task):
    f = os.path.join(engine_dir(d, task), "trace.smtc")
    if not os.path.exists(f):
        return ""
    n = len([l for l in open(f, errors="replace") if l.startswith("state ")])
    return str(max(0, n - 1))


def witness(d, task):
    """First-state input values from the engine's own testbench, so the
    counterexample is reported as a number rather than as a line number."""
    tb = os.path.join(engine_dir(d, task), "trace_tb.v")
    if not os.path.exists(tb):
        return ""
    txt = open(tb, errors="replace").read()
    out = []
    for sig in ("PI_instr", "PI_a", "PI_b", "PI_acc"):
        m = re.search(r"%s = 32'b([01xz]+);" % sig, txt)
        if m and set(m.group(1)) <= set("01"):
            out.append("%s=0x%08X" % (sig[3:], int(m.group(1), 2)))
    return " ".join(out)


def vcd_path(d, task):
    for p in sorted(glob.glob(os.path.join(engine_dir(d, task), "trace*.vcd"))):
        return os.path.relpath(p, A).replace(os.sep, "/")
    return ""


def run(eid, title, task, mode, depth, files, script, sources, defines="-"):
    d = os.path.join(RUN, eid)
    os.makedirs(d, exist_ok=True)
    sby = os.path.join(d, "run.sby")
    open(sby, "w", encoding="utf-8").write(sby_text(task, mode, depth, up(files), script))
    t0 = time.time()
    p = subprocess.run("sby -f run.sby %s" % task, cwd=d, env=ENV, shell=True,
                       capture_output=True, encoding="utf-8", errors="replace")
    dt = time.time() - t0
    out = p.stdout + p.stderr
    open(os.path.join(LOG, eid + ".log"), "w", encoding="utf-8").write(out)

    if "DONE (PASS" in out:
        verdict = "PASS"
    elif "DONE (FAIL" in out:
        verdict = "FAIL"
    elif "DONE (ERROR" in out:
        verdict = "ERROR"
    else:
        verdict = "UNKNOWN"

    assertn = re.search(r"Assert failed in \S+: (\S+)", out)
    reached = len(re.findall(r"Reached cover statement", out))
    unreached = re.findall(r"Unreached cover statement at \S+: (\S+)", out)

    if ONLY and eid not in ONLY:
        return None
    row = dict(
        experiment=eid, title=title, mode=mode, depth=depth, defines=defines,
        verdict=verdict,
        failing_property=assertn.group(1) if assertn else "",
        cex_depth=cex_depth(d, task) if verdict == "FAIL" else "",
        covers_reached=reached,
        covers_unreached=";".join(u.split(".")[-1] for u in unreached),
        witness=witness(d, task),
        seconds=round(dt, 1),
        src_hashes=";".join("%s=%s" % (s, sha(s)) for s in sources),
        vcd=vcd_path(d, task),
        log="logs/%s.log" % eid,
    )
    print("%-22s %-5s %6.1fs  %-18s cex=%-3s covers=%d/%d" %
          (eid, verdict, dt, row["failing_property"], row["cex_depth"],
           reached, reached + len(unreached)))
    return row


ONLY = os.environ.get('ONLY', '').split(',') if os.environ.get('ONLY') else None
rows = []

# ---------------------------------------------------------------- P1
_r = run("P1_prove", "P1 arithmetic equivalence, 2^96 operand triples",
                "prove", "bmc", 1,
                ["alu.v", "golden_dotp.v", "p1_miter.v"],
                ["read_verilog -sv alu.v golden_dotp.v p1_miter.v",
                 "prep -top p1_miter", "flatten"],
                ["alu.v", "golden_dotp.v", "p1_miter.v"])
if _r: rows.append(_r)
_r = run("P1_cover", "P1 non-vacuity covers",
                "cover", "cover", 1,
                ["alu.v", "golden_dotp.v", "p1_miter.v"],
                ["read_verilog -sv alu.v golden_dotp.v p1_miter.v",
                 "prep -top p1_miter", "flatten"],
                ["alu.v", "golden_dotp.v", "p1_miter.v"])
if _r: rows.append(_r)

# ---------------------------------------------------------------- P2
_r = run("P2_prefix", "P2 contract + isolation, PRE-FIX decoder (opcode only)",
                "prove", "bmc", 1,
                ["control_unit_prefix.v", "control_unit_base.v", "dotp_events.svh",
                 "p2_audit_miter_prefix.sv"],
                ["read_verilog -formal -sv -I. control_unit_prefix.v control_unit_base.v "
                 "p2_audit_miter_prefix.sv", "prep -top p2_audit_miter_prefix", "flatten"],
                ["control_unit_prefix.v", "control_unit_base.v", "p2_audit_miter_prefix.sv"])
if _r: rows.append(_r)
_r = run("P2_current", "P2 contract + isolation, CURRENT decoder (opcode + funct3)",
                "prove", "bmc", 1,
                ["control_unit.v", "control_unit_base.v", "dotp_events.svh",
                 "p2_audit_miter.sv"],
                ["read_verilog -formal -sv -I. control_unit.v control_unit_base.v "
                 "p2_audit_miter.sv", "prep -top p2_audit_miter", "flatten"],
                ["control_unit.v", "control_unit_base.v", "p2_audit_miter.sv"])
if _r: rows.append(_r)
_r = run("P2_cover", "P2 covers",
                "cover", "cover", 1,
                ["control_unit.v", "control_unit_base.v", "dotp_events.svh",
                 "p2_audit_miter.sv"],
                ["read_verilog -formal -sv -I. control_unit.v control_unit_base.v "
                 "p2_audit_miter.sv", "prep -top p2_audit_miter", "flatten"],
                ["control_unit.v", "control_unit_base.v", "p2_audit_miter.sv"])
if _r: rows.append(_r)

# ---------------------------------------------------------------- P3b
_r = run("P3b_flush", "P3b flushed DOTP cannot reach architectural state",
                "prove", "bmc", 10,
                ["myCPU_p4.v"] + CORE + ["p3b_top.sv"],
                ["read_verilog -DS2_FIX -sv myCPU_p4.v"] +
                ["read_verilog -sv %s" % f for f in CORE] +
                ["read_verilog -sv p3b_top.sv", "prep -top p3b_top", "flatten"],
                ["myCPU_p4.v", "p3b_top.sv"],
                defines="-DS2_FIX")
if _r: rows.append(_r)
_r = run("P3b_cover", "P3b covers",
                "cover", "cover", 10,
                ["myCPU_p4.v"] + CORE + ["p3b_top.sv"],
                ["read_verilog -DS2_FIX -sv myCPU_p4.v"] +
                ["read_verilog -sv %s" % f for f in CORE] +
                ["read_verilog -sv p3b_top.sv", "prep -top p3b_top", "flatten"],
                ["myCPU_p4.v", "p3b_top.sv"],
                defines="-DS2_FIX")
if _r: rows.append(_r)

# ---------------------------------------------------------------- P3a + P4 matrix
P34F = ["myCPU_p4.v"] + CORE + ["p3_p4_top.sv"]
P34S = ["read_verilog -sv myCPU_p4.v"] + ["read_verilog -sv %s" % f for f in CORE] + \
       ["read_verilog -sv p3_p4_top.sv", "prep -top p3_p4_top", "flatten"]
P34SF = ["read_verilog -DS2_FIX -sv myCPU_p4.v"] + ["read_verilog -sv %s" % f for f in CORE] + \
        ["read_verilog -sv p3_p4_top.sv", "prep -top p3_p4_top", "flatten"]

_r = run("P3a_P4_orig", "P3a x0 + P4 operand matrix, RTL as-is (expect S2 failure)",
                "prove", "bmc", 10, P34F, P34S,
                ["myCPU_p4.v", "p3_p4_top.sv"], defines="-")
if _r: rows.append(_r)
_r = run("P3a_P4_s2fix", "P3a x0 + P4 operand matrix, with S2_FIX",
                "prove", "bmc", 10, P34F, P34SF,
                ["myCPU_p4.v", "p3_p4_top.sv"], defines="-DS2_FIX")
if _r: rows.append(_r)
_r = run("P3a_P4_cover", "P3a/P4 covers, with S2_FIX",
                "cover", "cover", 10, P34F, P34SF,
                ["myCPU_p4.v", "p3_p4_top.sv"], defines="-DS2_FIX")
if _r: rows.append(_r)

# ---------------------------------------------------------------- P4 accumulator witness
_r = run("P4_acc_buggy", "P4 accumulator forwarding removed (O2 witness)",
                "prove", "bmc", 9,
                ["myCPU_p4.v"] + CORE + ["p4_top.sv"],
                ["read_verilog -DDOTP_NO_ACC_FWD -sv myCPU_p4.v"] +
                ["read_verilog -sv %s" % f for f in CORE] +
                ["read_verilog -DCONCRETE_PROGRAM -sv p4_top.sv", "prep -top p4_top", "flatten"],
                ["myCPU_p4.v", "p4_top.sv"], defines="-DDOTP_NO_ACC_FWD -DCONCRETE_PROGRAM")
if _r: rows.append(_r)
_r = run("P4_acc_fixed", "P4 accumulator forwarding present, same program",
                "prove", "bmc", 9,
                ["myCPU_p4.v"] + CORE + ["p4_top.sv"],
                ["read_verilog -sv myCPU_p4.v"] +
                ["read_verilog -sv %s" % f for f in CORE] +
                ["read_verilog -DCONCRETE_PROGRAM -sv p4_top.sv", "prep -top p4_top", "flatten"],
                ["myCPU_p4.v", "p4_top.sv"], defines="-DCONCRETE_PROGRAM")
if _r: rows.append(_r)

# ---------------------------------------------------------------- P5
P5F = ["myCPU_p4.v"] + CORE + ["p5_top.sv"]
P5S = ["read_verilog -DS2_FIX -sv myCPU_p4.v"] + ["read_verilog -sv %s" % f for f in CORE] + \
      ["read_verilog -sv p5_top.sv", "prep -top p5_top", "flatten"]
_r = run("P5_prove", "P5 completion within 4 cycles, ghost monitor",
                "prove", "bmc", 14, P5F, P5S,
                ["myCPU_p4.v", "p5_top.sv"], defines="-DS2_FIX")
if _r: rows.append(_r)
_r = run("P5_cover", "P5 covers: both clearing paths, age ladder",
                "cover", "cover", 14, P5F, P5S,
                ["myCPU_p4.v", "p5_top.sv"], defines="-DS2_FIX")
if _r: rows.append(_r)

with open(os.path.join(A, "results_partial.csv"), "w", newline="", encoding="utf-8") as fh:
    w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
    w.writeheader()
    w.writerows(rows)
print("\nwrote results_partial.csv (%d rows)" % len(rows))
