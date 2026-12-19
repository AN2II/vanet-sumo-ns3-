#!/usr/bin/env python3
"""
Interface web du projet VANET (SUMO + NS-3).

Lancement :   cd ui && python3 app.py        → http://localhost:8050

Le serveur Flask :
  - sert la page static/index.html ;
  - expose la trace de mobilité SUMO (pour l'animation de la carte) ;
  - lance ./vanet-sim en sous-processus avec les paramètres choisis et
    relaie sa progression (PROGRESS t ...) ;
  - renvoie les résultats de chaque run (CSV) et ceux de la campagne.
"""
import csv
import glob
import json
import os
import re
import subprocess
import threading
import time
import uuid

from flask import Flask, jsonify, request, send_from_directory

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
NS3 = os.path.join(ROOT, "ns3")
SUMO_OUT = os.path.join(ROOT, "sumo", "out")
RUNS = os.path.join(HERE, "runs")
os.makedirs(RUNS, exist_ok=True)

app = Flask(__name__, static_folder=os.path.join(HERE, "static"), static_url_path="/static")
jobs = {}           # id -> dict(status, log, progress, params, result)
jobs_lock = threading.Lock()

# ------------------------------------------------------------------ helpers

def available_traces():
    out = []
    for f in sorted(glob.glob(os.path.join(SUMO_OUT, "mobility_*.tcl"))):
        n = int(re.search(r"mobility_(\d+)\.tcl", f).group(1))
        out.append(n)
    return sorted(out)


_trace_cache = {}


def parse_trace(n):
    """Trace ns-2 -> {dt, frames: [[x,y]*n par seconde], nodes}"""
    if n in _trace_cache:
        return _trace_cache[n]
    path = os.path.join(SUMO_OUT, f"mobility_{n}.tcl")
    init = {}
    events = {}
    for line in open(path):
        m = re.match(r'\$node_\((\d+)\) set ([XY])_ ([-\d.]+)', line)
        if m:
            init.setdefault(int(m.group(1)), [None, None])
            init[int(m.group(1))][0 if m.group(2) == "X" else 1] = float(m.group(3))
            continue
        m = re.match(r'\$ns_ at ([\d.]+) "\$node_\((\d+)\) setdest ([-\d.]+) ([-\d.]+) ([\d.]+)"', line)
        if m:
            t = int(float(m.group(1)))
            events.setdefault(t, {})[int(m.group(2))] = (float(m.group(3)), float(m.group(4)))
    tmax = max(events) + 1 if events else 0
    frames = []
    cur = {i: list(init.get(i, [-50, -50])) for i in range(n)}
    seen = set()
    for t in range(tmax + 1):
        if t in events:
            for i, (x, y) in events[t].items():
                cur[i] = [x, y]
                seen.add(i)
        frames.append([[round(cur[i][0], 1), round(cur[i][1], 1)] if i in seen else None for i in range(n)])
    data = {"nodes": n, "dt": 1, "frames": frames, "area": 800}
    _trace_cache[n] = data
    return data


def read_csv_row(path):
    with open(path) as f:
        rows = list(csv.DictReader(f))
    if not rows:
        return None
    r = rows[-1]
    return {k: (float(v) if re.match(r"^-?[\d.]+(e[-+]?\d+)?$", v) else v) for k, v in r.items()}


def read_dist(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return [{"distMin": float(r["distMin"]), "distMax": float(r["distMax"]), "pdr": float(r["pdr"]),
                 "expected": int(float(r["expected"]))} for r in csv.DictReader(f)]


def ensure_binary():
    exe = os.path.join(NS3, "vanet-sim")
    if os.path.exists(exe):
        return True, ""
    p = subprocess.run(["bash", "build.sh"], cwd=NS3, capture_output=True, text=True)
    return os.path.exists(exe), (p.stdout + p.stderr)[-2000:]


# ------------------------------------------------------------------ run job

def run_job(jid, params):
    job = jobs[jid]
    ok, log = ensure_binary()
    if not ok:
        job.update(status="error", log=job["log"] + "Compilation échouée :\n" + log)
        return
    out = os.path.join(RUNS, f"{jid}.csv")
    cmd = [os.path.join(NS3, "vanet-sim"),
           f"--trace={os.path.join(SUMO_OUT, 'mobility_%d.tcl' % params['nVehicles'])}",
           f"--nVehicles={params['nVehicles']}", f"--simTime={params['simTime']}",
           f"--beaconHz={params['beaconHz']}", f"--txPower={params['txPower']}",
           f"--nRsu={params['nRsu']}", f"--range={params['range']}", f"--seed={params['seed']}",
           f"--camPayload={params['camPayload']}", f"--nakagami={'true' if params['nakagami'] else 'false'}",
           f"--statsStart={params['statsStart']}", "--progress=true", f"--out={out}", f"--label=ui"]
    job["log"] += "$ " + " ".join(os.path.basename(c) if i == 0 else c for i, c in enumerate(cmd)) + "\n"
    t0 = time.time()
    try:
        p = subprocess.Popen(cmd, cwd=NS3, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
        job["pid"] = p.pid
        for line in p.stdout:
            if line.startswith("PROGRESS"):
                parts = line.split()
                job["progress"] = float(parts[1])
                job["live"] = {kv.split("=")[0]: float(kv.split("=")[1]) for kv in parts[2:]}
                job["series"].append({"t": job["progress"], "v2v": job["live"].get("v2vPdr", 0), "v2i": job["live"].get("v2iPdr", 0)})
            else:
                job["log"] += line
        p.wait()
    except Exception as e:  # noqa: BLE001
        job.update(status="error", log=job["log"] + f"\nErreur : {e}\n")
        return
    job["elapsed"] = round(time.time() - t0, 1)
    if p.returncode != 0 or not os.path.exists(out):
        job.update(status="error", log=job["log"] + f"\nvanet-sim a quitté avec le code {p.returncode}\n")
        return
    job["result"] = read_csv_row(out)
    job["distance"] = read_dist(out.replace(".csv", "_distance.csv"))
    job["status"] = "done"
    with open(os.path.join(RUNS, f"{jid}.json"), "w") as f:
        json.dump({k: v for k, v in job.items() if k != "log"}, f)


# ------------------------------------------------------------------ routes

@app.route("/")
def index():
    return send_from_directory(app.static_folder, "index.html")


@app.route("/api/config")
def config():
    return jsonify({
        "traces": available_traces(),
        "binary": os.path.exists(os.path.join(NS3, "vanet-sim")),
        "defaults": {"nVehicles": 40, "simTime": 60, "beaconHz": 10, "txPower": 20, "nRsu": 4,
                     "range": 250, "seed": 1, "camPayload": 200, "nakagami": True, "statsStart": 30},
    })


@app.route("/api/trace/<int:n>")
def trace(n):
    if n not in available_traces():
        return jsonify({"error": f"mobility_{n}.tcl introuvable — lancez sumo/generate_scenario.sh"}), 404
    return jsonify(parse_trace(n))


@app.route("/api/run", methods=["POST"])
def start_run():
    p = request.get_json(force=True)
    params = {
        "nVehicles": int(p.get("nVehicles", 40)), "simTime": float(p.get("simTime", 60)),
        "beaconHz": float(p.get("beaconHz", 10)), "txPower": float(p.get("txPower", 20)),
        "nRsu": int(p.get("nRsu", 4)), "range": float(p.get("range", 250)), "seed": int(p.get("seed", 1)),
        "camPayload": int(p.get("camPayload", 200)), "nakagami": bool(p.get("nakagami", True)),
        "statsStart": float(p.get("statsStart", 30)),
    }
    if params["nVehicles"] not in available_traces():
        return jsonify({"error": "Aucune trace SUMO pour cette densité"}), 400
    if params["statsStart"] >= params["simTime"]:
        return jsonify({"error": "La fenêtre de mesure doit commencer avant la fin de la simulation"}), 400
    jid = time.strftime("%Y%m%d-%H%M%S") + "-" + uuid.uuid4().hex[:4]
    with jobs_lock:
        jobs[jid] = {"id": jid, "status": "running", "params": params, "log": "", "progress": 0.0,
                     "live": {}, "series": [], "started": time.time()}
    threading.Thread(target=run_job, args=(jid, params), daemon=True).start()
    return jsonify({"id": jid})


@app.route("/api/run/<jid>")
def get_run(jid):
    job = jobs.get(jid)
    if not job:
        path = os.path.join(RUNS, f"{jid}.json")
        if os.path.exists(path):
            return jsonify(json.load(open(path)))
        return jsonify({"error": "run inconnu"}), 404
    tail = job["log"][-4000:]
    return jsonify({**{k: v for k, v in job.items() if k != "log"}, "log": tail})


@app.route("/api/run/<jid>/stop", methods=["POST"])
def stop_run(jid):
    job = jobs.get(jid)
    if job and job.get("pid") and job["status"] == "running":
        try:
            os.kill(job["pid"], 9)
        except OSError:
            pass
        job["status"] = "stopped"
    return jsonify({"ok": True})


@app.route("/api/runs")
def list_runs():
    out = []
    for f in sorted(glob.glob(os.path.join(RUNS, "*.json")), reverse=True):
        try:
            j = json.load(open(f))
            out.append({"id": j["id"], "params": j["params"], "result": j.get("result"), "elapsed": j.get("elapsed")})
        except Exception:  # noqa: BLE001
            continue
    return jsonify(out[:50])


@app.route("/api/campaign")
def campaign():
    path = os.path.join(NS3, "results", "results.csv")
    if not os.path.exists(path):
        return jsonify({"series": {}, "note": "Aucune campagne : lancez ns3/run_experiments.sh"})
    rows = [r for r in csv.DictReader(open(path)) if r["label"] != "label"]
    xcol = {"density": "nVehicles", "beacon": "beaconHz", "txpower": "txPower", "rsu": "nRsu"}
    metrics = ["pdrV2v", "delayV2v", "pdrV2i", "delayV2i", "thrV2iKbps", "pdrI2v", "delayI2v",
               "phyTx", "dropCollision", "dropWeak", "offeredKbps"]
    series = {}
    for label, xc in xcol.items():
        pts = {}
        for r in rows:
            if r["label"] != label:
                continue
            x = float(r[xc])
            pts.setdefault(x, []).append({m: float(r[m]) for m in metrics})
        agg = []
        for x in sorted(pts):
            vals = pts[x]
            mean = {m: sum(v[m] for v in vals) / len(vals) for m in metrics}
            std = {m: (sum((v[m] - mean[m]) ** 2 for v in vals) / len(vals)) ** 0.5 for m in metrics}
            agg.append({"x": x, "n": len(vals), "mean": mean, "std": std})
        if agg:
            series[label] = {"x": xc, "points": agg}
    dist = {}
    dpath = os.path.join(NS3, "results", "results_distance.csv")
    if os.path.exists(dpath):
        acc = {}
        for r in csv.DictReader(open(dpath)):
            if r["label"] != "density":
                continue
            k = (int(float(r["nVehicles"])), float(r["distMin"]))
            e, rx = acc.get(k, (0, 0))
            acc[k] = (e + float(r["expected"]), rx + float(r["received"]))
        for (n, d), (e, rx) in sorted(acc.items()):
            if d < 500 and e:
                dist.setdefault(str(n), []).append({"d": d + 25, "pdr": 100 * rx / e})
    return jsonify({"series": series, "distance": dist})


if __name__ == "__main__":
    port = int(os.environ.get("PORT", 8050))
    print(f"Interface VANET : http://localhost:{port}")
    app.run(host="127.0.0.1", port=port, debug=False, threaded=True)
