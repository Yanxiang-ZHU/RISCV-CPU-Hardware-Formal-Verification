"""Task A, mutation campaign: 12 injected defects, re-run in this directory.

Each mutant is applied to the staged source in ./src (alu.v for arithmetic
mutants, control_unit.v for decode mutants), then faced with:
  * the formal harness used for that module (P1 miter / P2 contract miter)
  * the existing 108-instruction iverilog bring-up, which is the directed test
Each row records the verdict, the failing property, the counterexample step, the
runtime, and whether the directed test noticed.
"""
import csv, glob, hashlib, os, re, shutil, subprocess, time

A = os.path.dirname(os.path.abspath(__file__))
S = os.path.join(A, "src")
RUN = os.path.join(A, "runs")
LOG = os.path.join(A, "logs")
SIM = r"D:/Columbia/6863 Formal Verification/project/rtl/mySoC_dotp"
WORK = r"D:/temp/audit_sim"   # native path: Python file ops on Windows cannot open /d/...

BIN = "D:/tools/oss-cad-suite/bin"
ENV = dict(os.environ)
ENV["PATH"] = (BIN + os.pathsep + "D:/tools/oss-cad-suite/lib" + os.pathsep
               + ENV.get("PATH", ""))
ENV["YOSYSHQ_ROOT"] = "D:/tools/oss-cad-suite"

ALU = open(os.path.join(S, "alu.v"), encoding="utf-8").read()
CU = open(os.path.join(S, "control_unit.v"), encoding="utf-8").read()

SEXT_X = "{{24{x[8*i+7]}}, x[8*i +: 8]}"
SEXT_Y = "{{24{y[8*i+7]}}, y[8*i +: 8]}"

M = [
    # id, module, description, substitutions, expected class
    ("A1_zero_ext", "alu", "sign extension replaced by zero extension",
     [(SEXT_X, "{24'b0, x[8*i +: 8]}"), (SEXT_Y, "{24'b0, y[8*i +: 8]}")], "real"),
    ("A2_acc_dropped", "alu", "accumulator dropped",
     [("result = acc + dotp4(a, b);", "result = dotp4(a, b);")], "real"),
    ("A3_lane_shift", "alu", "lane pairing shifted x[i]*y[i+1]",
     [(SEXT_Y, "{{24{y[8*((i+1)%4)+7]}}, y[8*((i+1)%4) +: 8]}")], "real"),
    ("A4_trunc24", "alu", "adder tree truncated to 24 bits",
     [("            dotp4 = s;", "            dotp4 = {{8{s[23]}}, s[23:0]};")], "equivalent"),
    ("A5_trunc16", "alu", "adder tree truncated to 16 bits",
     [("            dotp4 = s;", "            dotp4 = {{16{s[15]}}, s[15:0]};")], "real"),
    ("A6_swap_xy", "alu", "operand order swapped inside each product",
     [("""                p = $signed({{24{x[8*i+7]}}, x[8*i +: 8]}) *
                    $signed({{24{y[8*i+7]}}, y[8*i +: 8]});""",
       """                p = $signed({{24{y[8*i+7]}}, y[8*i +: 8]}) *
                    $signed({{24{x[8*i+7]}}, x[8*i +: 8]});""")], "equivalent"),
    ("A7_unsigned_mul", "alu", "products taken as unsigned bytes",
     [("$signed({{24{x[8*i+7]}}, x[8*i +: 8]})", "({24'b0, x[8*i +: 8]})"),
      ("$signed({{24{y[8*i+7]}}, y[8*i +: 8]})", "({24'b0, y[8*i +: 8]})")], "real"),
    ("C1_alu_src", "cu", "decode sets alu_src = 1",
     [("""                if (instr[14:12] == 3'b000) begin
                    reg_write = 1;
                    alu_src   = 0;""",
       """                if (instr[14:12] == 3'b000) begin
                    reg_write = 1;
                    alu_src   = 1;""")], "real"),
    ("C2_no_writeback", "cu", "decode drops reg_write",
     [("""                if (instr[14:12] == 3'b000) begin
                    reg_write = 1;""",
       """                if (instr[14:12] == 3'b000) begin
                    reg_write = 0;""")], "real"),
    ("C3_illegal_wb", "cu", "default case asserts reg_write",
     [("""            default: begin
                reg_write  = 0;""",
       """            default: begin
                reg_write  = 1;""")], "real"),
    ("C4_rs_swap", "cu", "rs1/rs2 taken from the wrong bits",
     [("""                    rs1       = instr[19:15];
                    rs2       = instr[24:20];""",
       """                    rs1       = instr[24:20];
                    rs2       = instr[19:15];""")], "real"),
    ("C5_spurious_load", "cu", "decode sets mem_read",
     [("""                if (instr[14:12] == 3'b000) begin
                    reg_write = 1;""",
       """                if (instr[14:12] == 3'b000) begin
                    reg_write = 1;
                    mem_read  = 1;""")], "real"),
]


def engine_dir(d):
    hits = sorted(glob.glob(os.path.join(d, "*", "engine_0")))
    return hits[0] if hits else ""


def cex_step(d):
    e = engine_dir(d)
    f = os.path.join(e, "trace.smtc") if e else ""
    if not f or not os.path.exists(f):
        return ""
    n = len([l for l in open(f, errors="replace") if l.startswith("state ")])
    return str(max(0, n - 1))


def run_formal(eid, module, text):
    d = os.path.join(RUN, eid)
    os.makedirs(d, exist_ok=True)
    fn = "alu_mut.v" if module == "alu" else "control_unit_mut.v"
    open(os.path.join(d, fn), "w", encoding="utf-8").write(text)
    if module == "alu":
        files = [fn, "../../src/golden_dotp.v", "../../src/p1_miter.v"]
        script = ["read_verilog -sv %s golden_dotp.v p1_miter.v" % fn,
                  "prep -top p1_miter", "flatten"]
    else:
        files = [fn, "../../src/control_unit_base.v", "../../src/dotp_events.svh",
                 "../../src/p2_audit_miter.sv"]
        script = ["read_verilog -formal -sv -I. %s control_unit_base.v p2_audit_miter.sv" % fn,
                  "prep -top p2_audit_miter", "flatten"]
    sby = ("[tasks]\nprove\n\n[options]\nprove: mode bmc\nprove: depth 1\n\n"
           "[engines]\nsmtbmc bitwuzla\n\n[files]\n%s\n\n[script]\n%s\n"
           % ("\n".join(files), "\n".join(script)))
    open(os.path.join(d, "run.sby"), "w", encoding="utf-8").write(sby)
    t0 = time.time()
    p = subprocess.run("sby -f run.sby prove", cwd=d, env=ENV, shell=True,
                       capture_output=True, encoding="utf-8", errors="replace")
    dt = time.time() - t0
    out = p.stdout + p.stderr
    open(os.path.join(LOG, "MUT_" + eid + ".log"), "w", encoding="utf-8").write(out)
    verdict = ("PASS" if "DONE (PASS" in out else
               "FAIL" if "DONE (FAIL" in out else
               "ERROR" if "DONE (ERROR" in out else "UNKNOWN")
    m = re.search(r"Assert failed in \S+: (\S+)", out)
    return verdict, (m.group(1) if m else ""), cex_step(d) if verdict == "FAIL" else "", round(dt, 1)


def run_sim(eid, module, text):
    d = os.path.join(WORK, eid)
    if os.path.isdir(d):
        shutil.rmtree(d)
    os.makedirs(WORK, exist_ok=True)
    shutil.copytree(SIM, d)
    target = os.path.join(d, "alu.v" if module == "alu" else "control_unit.v")
    open(target, "w", encoding="utf-8").write(text)
    p = subprocess.run("bash run.sh", cwd=os.path.join(d, "tb"), env=ENV,
                       shell=True, capture_output=True, encoding="utf-8", errors="replace", timeout=300)
    out = p.stdout + p.stderr
    if "ALL CHECKS PASSED" in out:
        return "pass", ""
    m = re.search(r"(\d+) errors", out)
    if "RESULT" in out:
        return "detected", (m.group(1) + " errors" if m else "failed")
    return "error", (out.strip().splitlines() or ["no output"])[-1][:60]


rows = []
for eid, module, desc, subs, klass in M:
    text = ALU if module == "alu" else CU
    for old, new in subs:
        if old not in text:
            raise SystemExit("!! substitution not found for %s: %r" % (eid, old[:60]))
        text = text.replace(old, new, 1)
    verdict, prop, step, secs = run_formal(eid, module, text)
    sim, simd = run_sim(eid, module, text)
    rows.append(dict(mutant=eid, module=module, change=desc, expected_class=klass,
                     formal=verdict, failing_property=prop, cex_step=step,
                     seconds=secs, sim=sim, sim_detail=simd,
                     src_sha256=hashlib.sha256(text.encode()).hexdigest()[:16],
                     log="logs/MUT_%s.log" % eid))
    print("%-16s %-10s formal=%-5s %-18s step=%-3s sim=%-9s %s" %
          (eid, klass, verdict, prop, step, sim, simd))

with open(os.path.join(A, "results_mutants.csv"), "w", newline="", encoding="utf-8") as fh:
    w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
    w.writeheader(); w.writerows(rows)
print("\nwrote results_mutants.csv (%d rows)" % len(rows))
