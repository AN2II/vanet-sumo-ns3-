#!/usr/bin/env python3
"""
Projet 9 – VANET : analyse des résultats NS-3.

Lit ns3/results/results.csv et results_distance.csv, agrège par configuration
(moyenne ± écart-type sur les graines) et produit :
  - figures/*.png  (une figure par série d'expériences)
  - summary.csv    (tableau agrégé)
  - summary.md     (tableau Markdown prêt pour le rapport)

Usage : python3 plot_results.py [--results ../ns3/results] [--out .]
"""
import argparse
import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

INK = "#1f2328"
MUTED = "#6e7781"
GRID = "#e6e8eb"
# palette catégorielle fixe (ordre constant : V2V, V2I, I2V, PHY)
C = ["#2f6fb3", "#d4752b", "#3d9b6a", "#8a5cc7"]


def style(ax, xlabel, ylabel, title):
    ax.set_title(title, loc="left", fontsize=12, color=INK, pad=10)
    ax.set_xlabel(xlabel, color=MUTED)
    ax.set_ylabel(ylabel, color=MUTED)
    ax.grid(True, axis="y", color=GRID, linewidth=0.8)
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    for s in ("left", "bottom"):
        ax.spines[s].set_color(GRID)
    ax.tick_params(colors=MUTED)


def agg(df, by):
    g = df.groupby(by)
    m = g.mean(numeric_only=True)
    s = g.std(numeric_only=True).fillna(0)
    return m, s


def line(ax, x, m, s, col, label, color):
    ax.errorbar(x, m[col], yerr=s[col], color=color, marker="o", ms=6, lw=2,
                capsize=3, label=label)


def series_fig(df, label, xcol, xlabel, out, title_prefix):
    d = df[df.label == label]
    m, s = agg(d, xcol)
    x = m.index.values

    fig, axes = plt.subplots(1, 3, figsize=(15, 4.4))
    ax = axes[0]
    line(ax, x, m, s, "pdrV2v", "V2V (CAM, R ≤ 250 m)", C[0])
    line(ax, x, m, s, "pdrV2i", "V2I (unicast → RSU)", C[1])
    line(ax, x, m, s, "pdrI2v", "I2V (alerte, R ≤ 250 m)", C[2])
    ax.set_ylim(0, 102)
    style(ax, xlabel, "PDR (%)", f"{title_prefix} – taux de délivrance")
    ax.legend(frameon=False, fontsize=9)

    ax = axes[1]
    line(ax, x, m, s, "delayV2v", "V2V", C[0])
    line(ax, x, m, s, "delayV2i", "V2I", C[1])
    line(ax, x, m, s, "delayI2v", "I2V", C[2])
    ax.set_ylim(bottom=0)
    style(ax, xlabel, "Délai moyen (ms)", f"{title_prefix} – délai de bout en bout")
    ax.legend(frameon=False, fontsize=9)

    ax = axes[2]
    tot = m["dropCollision"] + m["dropWeak"] + m["dropOther"]
    share = 100 * m["dropCollision"] / tot.replace(0, 1)
    ax.bar([str(v) for v in x], share, color=C[3], width=0.6)
    for i, v in enumerate(share):
        ax.text(i, v + 1, f"{v:.0f}%", ha="center", color=INK, fontsize=9)
    ax.set_ylim(0, 100)
    style(ax, xlabel, "Part des pertes PHY dues aux collisions (%)",
          f"{title_prefix} – collisions")
    fig.tight_layout()
    fig.savefig(out, dpi=150)
    plt.close(fig)
    return m, s


def distance_fig(dist, out):
    d = dist[dist.label == "density"]
    g = d.groupby(["nVehicles", "distMin"]).agg(expected=("expected", "sum"),
                                               received=("received", "sum")).reset_index()
    g["pdr"] = 100 * g.received / g.expected.replace(0, 1)
    fig, ax = plt.subplots(figsize=(8, 4.4))
    for i, (n, grp) in enumerate(g.groupby("nVehicles")):
        grp = grp[grp.distMin < 500]
        ax.plot(grp.distMin + 25, grp.pdr, marker="o", ms=5, lw=2,
                color=plt.cm.Blues(0.35 + 0.2 * i), label=f"N = {n}")
    ax.set_ylim(0, 102)
    style(ax, "Distance émetteur–récepteur (m, centre de tranche de 50 m)", "PDR V2V (%)",
          "PDR des CAM en fonction de la distance (10 Hz, 20 dBm)")
    ax.legend(frameon=False, fontsize=9, title="Densité")
    fig.tight_layout()
    fig.savefig(out, dpi=150)
    plt.close(fig)
    return g


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--results", default=os.path.join(os.path.dirname(__file__), "..", "ns3", "results"))
    ap.add_argument("--out", default=os.path.dirname(__file__) or ".")
    a = ap.parse_args()
    figdir = os.path.join(a.out, "figures")
    os.makedirs(figdir, exist_ok=True)

    df = pd.read_csv(os.path.join(a.results, "results.csv"))
    dist = pd.read_csv(os.path.join(a.results, "results_distance.csv"))

    tables = []
    for label, xcol, xlabel, title in [
        ("density", "nVehicles", "Nombre de véhicules", "A. Densité"),
        ("beacon", "beaconHz", "Fréquence des CAM (Hz)", "B. Fréquence des balises"),
        ("txpower", "txPower", "Puissance d'émission (dBm)", "C. Puissance"),
        ("rsu", "nRsu", "Nombre de RSU", "D. Infrastructure"),
    ]:
        if (df.label == label).sum() == 0:
            continue
        m, s = series_fig(df, label, xcol, xlabel, os.path.join(figdir, f"{label}.png"), title)
        t = m[["pdrV2v", "delayV2v", "pdrV2i", "delayV2i", "thrV2iKbps", "pdrI2v", "delayI2v",
               "phyTx", "dropCollision", "dropWeak", "offeredKbps"]].copy()
        t.insert(0, "serie", label)
        t["pdrV2v_std"] = s["pdrV2v"]
        tables.append(t.reset_index().rename(columns={xcol: "x"}).assign(param=xcol))

    g = distance_fig(dist, os.path.join(figdir, "distance.png"))
    g.to_csv(os.path.join(a.out, "summary_distance.csv"), index=False)

    summary = pd.concat(tables, ignore_index=True)
    summary.to_csv(os.path.join(a.out, "summary.csv"), index=False, float_format="%.2f")
    with open(os.path.join(a.out, "summary.md"), "w") as f:
        for label, t in summary.groupby("serie", sort=False):
            f.write(f"\n### Série {label}\n\n")
            f.write("| " + t.param.iloc[0] + " | PDR V2V % (±σ) | délai V2V ms | PDR V2I % | délai V2I ms | débit V2I kbit/s | PDR I2V % | délai I2V ms | trames PHY | pertes collision | pertes signal faible | charge offerte kbit/s |\n")
            f.write("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |\n")
            for _, r in t.iterrows():
                f.write(f"| {r.x:g} | {r.pdrV2v:.1f} (±{r.pdrV2v_std:.1f}) | {r.delayV2v:.2f} | {r.pdrV2i:.1f} | {r.delayV2i:.2f} | {r.thrV2iKbps:.0f} | {r.pdrI2v:.1f} | {r.delayI2v:.2f} | {r.phyTx:.0f} | {r.dropCollision:.0f} | {r.dropWeak:.0f} | {r.offeredKbps:.0f} |\n")
    print(summary.to_string())
    print(f"\nFigures -> {figdir}")


if __name__ == "__main__":
    main()
