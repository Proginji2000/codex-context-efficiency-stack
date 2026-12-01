#!/usr/bin/env python3
"""P21 healthcheck: read-only, offline by default, no model/embedding call.

Usage: p21-healthcheck.py [--aw-dir DIR] [--net]
--net adds local-only HTTP (127.0.0.1) and the GitHub broker whoami; it never
contacts a model API. Output: one compact JSON object; exit 1 if any FAIL.
"""
import argparse, json, os, shutil, sqlite3, subprocess, sys, urllib.request

def run(cmd, t=10):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=t)
        return r.returncode, r.stdout.strip()
    except Exception as e:
        return 99, str(e)[:80]

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--aw-dir", default=os.path.expanduser("~/projects/agent-workspace"))
    ap.add_argument("--net", action="store_true")
    a = ap.parse_args()
    out = {}

    def put(k, status, **kw):
        out[k] = {"status": status, **kw}

    rc, s = run(["systemctl", "show", "agent-workspace.service", "-p", "ActiveState,MainPID,NRestarts"])
    kv = dict(l.split("=", 1) for l in s.splitlines() if "=" in l)
    put("service", "PASS" if kv.get("ActiveState") == "active" else "FAIL", **kv)

    du = shutil.disk_usage("/")
    mem = {l.split(":")[0]: int(l.split()[1]) // 1024 for l in open("/proc/meminfo") if ":" in l}
    avail, swap = mem.get("MemAvailable", 0), mem.get("SwapTotal", 0)
    put("resources", "PARTIAL" if avail < 300 and swap == 0 else "PASS",
        disk_free_gb=du.free // 2**30, mem_available_mb=avail, swap_mb=swap,
        load1=os.getloadavg()[0])

    try:
        c = sqlite3.connect(f"file:{a.aw_dir}/data/workspace.db?mode=ro", uri=True, timeout=3)
        c.execute("pragma query_only=1")
        q = lambda s: c.execute(s).fetchall()
        qc = q("pragma quick_check")[0][0]
        ms = dict(q("select * from memory_settings"))
        pend = q("select count(*) from memory_outbox where delivered_at is null")[0][0]
        met = dict(q("select * from memory_sync_metrics"))
        noproj = q("select count(*) from memories where project_id is null or project_id=''")[0][0]
        put("sqlite", "PASS" if qc == "ok" else "FAIL", quick_check=qc, fk_violations=len(q("pragma foreign_key_check")))
        wr = ms.get("writes_enabled")
        put("memory", "PASS" if wr == 0 and met.get("failed", 0) == 0 and noproj == 0 else "FAIL",
            writes_enabled=wr, outbox_pending=pend, failed=met.get("failed"),
            memories=q("select count(*) from memories")[0][0], memories_without_project=noproj)
        put("runs", "PASS", by_status=dict(q("select state,count(*) from engine_run_outbox group by 1")),
            leases=q("select count(*) from engine_lease")[0][0])
    except Exception as e:
        put("sqlite", "FAIL", error=str(e)[:100])

    if a.net:
        try:
            with urllib.request.urlopen("http://127.0.0.1:8787/api/health", timeout=5) as r:
                put("api", "PASS" if r.status == 200 else "FAIL", http=r.status)
        except Exception as e:
            put("api", "FAIL", error=str(e)[:80])
        rc, s = run(["sudo", "-n", "-u", "gh-broker", "/usr/local/libexec/aw-gh", "whoami"])
        put("github_broker", "PASS" if "authenticated=yes" in s else "FAIL")
    else:
        put("api", "NOT MEASURED", reason="offline mode")
        put("github_broker", "NOT MEASURED", reason="offline mode")

    out["overall"] = "FAIL" if any(v["status"] == "FAIL" for v in out.values() if isinstance(v, dict)) else "OK"
    print(json.dumps(out, separators=(",", ":")))
    sys.exit(1 if out["overall"] == "FAIL" else 0)

main()
