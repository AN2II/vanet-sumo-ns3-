"""Construit les modules de graphiques du rapport à partir des runs (JSON)."""
import glob
import json
import sys

import pandas as pd

sys.path.insert(0, "/home/claude/vanet/analysis")
from doc_chart import line_chart  # noqa: E402

R = "/home/claude/vanet/ns3/results/runs"


def load():
    df = pd.concat([pd.read_csv(f) for f in glob.glob(f"{R}/*.csv") if "distance" not in f])
    df = df[df.label != "label"]
    for c in df.columns[1:]:
        df[c] = pd.to_numeric(df[c])
    df = df.drop_duplicates(["label", "nVehicles", "beaconHz", "txPower", "nRsu", "seed"])
    dd = pd.concat([pd.read_csv(f) for f in glob.glob(f"{R}/*_distance.csv")])
    dd = dd[dd.label != "label"]
    for c in dd.columns[1:]:
        dd[c] = pd.to_numeric(dd[c])
    dd = dd.drop_duplicates(["label", "nVehicles", "beaconHz", "txPower", "seed", "distMin"])
    return df, dd


def pdr_rows(d, xcol):
    rows = []
    for x, r in d.groupby(xcol)[["pdrV2v", "pdrV2i", "pdrI2v"]].mean().iterrows():
        rows += [{"x": float(x) if xcol == "beaconHz" else int(x), "serie": "V2V (CAM)", "v": round(r.pdrV2v, 1)},
                 {"x": float(x) if xcol == "beaconHz" else int(x), "serie": "V2I (vers RSU)", "v": round(r.pdrV2i, 1)},
                 {"x": float(x) if xcol == "beaconHz" else int(x), "serie": "I2V (alerte RSU)", "v": round(r.pdrI2v, 1)}]
    return rows


if __name__ == "__main__":
    which = sys.argv[1]
    title = sys.argv[2]
    df, dd = load()
    out = {}
    if which == "density":
        d = df[df.label == "density"]
        out["c1"] = line_chart("pdr-densite", title, pdr_rows(d, "nVehicles"),
                               "Nombre de véhicules (CAM 10 Hz, 20 dBm, 4 RSU)", "PDR (%)", "V2V (CAM)", unit=" %")
        g = dd[dd.label == "density"].groupby(["nVehicles", "distMin"]).agg(e=("expected", "sum"), r=("received", "sum")).reset_index()
        g["pdr"] = 100 * g.r / g.e
        rows2 = [{"x": int(r.distMin + 25), "serie": f"N = {int(r.nVehicles)}", "v": round(r.pdr, 1)} for _, r in g.iterrows() if r.distMin < 500]
        out["c2"] = line_chart("pdr-distance", sys.argv[3], rows2,
                               "Distance émetteur–récepteur (m, centre de tranche de 50 m)", "PDR V2V (%)", "N = 120", unit=" %", x_suffix=" m", shades=True)
    elif which == "beacon":
        d = df[df.label == "beacon"]
        out["c1"] = line_chart("pdr-balises", title, pdr_rows(d, "beaconHz"),
                               "Fréquence des CAM (Hz) — N = 80, 20 dBm, 4 RSU", "PDR (%)", "V2V (CAM)", unit=" %", x_suffix=" Hz")
    elif which == "txpower":
        d = df[df.label == "txpower"]
        out["c1"] = line_chart("pdr-puissance", title, pdr_rows(d, "txPower"),
                               "Puissance d'émission (dBm) — N = 80, CAM 10 Hz, 4 RSU", "PDR (%)", "V2V (CAM)", unit=" %", x_suffix=" dBm")
    json.dump(out, open(f"/home/claude/vanet/analysis/charts_{which}.json", "w"), ensure_ascii=False)
    for k, v in out.items():
        print(k, len(v))
