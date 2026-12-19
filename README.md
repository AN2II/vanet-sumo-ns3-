# Projet – VANET : communications V2V/V2I avec SUMO et NS-3

Simulation d'un réseau véhiculaire urbain : SUMO génère la mobilité (grille
Manhattan 800 m × 800 m, 20 à 120 véhicules), NS-3 simule les communications
IEEE 802.11p entre véhicules (CAM en broadcast) et avec des RSU (rapports
unicast V2I, alertes I2V), et mesure PDR, délai, débit et pertes PHY.

```
vanet/
├── README.md
├── sumo/
│   ├── generate_scenario.sh     # réseau + trajets + simulation + export ns-2
│   └── out/                     # manhattan.net.xml, trips_N.rou.xml, fcd_N.xml, mobility_N.tcl
├── ns3/
│   ├── vanet-sim.cc             # programme de simulation NS-3 (C++)
│   ├── build.sh                 # compilation contre les bibliothèques ns-3
│   ├── run_experiments.sh       # campagne (densité, fréquence CAM, puissance, RSU)
│   └── results/                 # results.csv, results_distance.csv, runs/
└── analysis/
    ├── plot_results.py          # agrégation + figures
    ├── figures/                 # density.png, beacon.png, txpower.png, rsu.png, distance.png
    ├── summary.csv / summary.md # tableaux agrégés (moyenne ± écart-type)
    └── summary_distance.csv
```

## Prérequis

| Outil | Version testée | Installation |
| --- | --- | --- |
| SUMO | 1.28 | `pip install eclipse-sumo` (ou `apt install sumo sumo-tools`) |
| NS-3 | 3.44 | `pip install ns3` (binaire + en-têtes) **ou** installation classique depuis les sources |
| g++ | 13 (C++20) | `apt install build-essential` |
| Python | 3.10+ | `pip install pandas matplotlib` |

## Reproduction (≈ 1 h sur 2 cœurs)

```bash
# 1. Mobilité SUMO : produit sumo/out/mobility_{20,40,80,120}.tcl
cd sumo && ./generate_scenario.sh 100 && cd ..

# 2. Compilation NS-3
cd ns3 && ./build.sh

# 3. Un run isolé
./vanet-sim --trace=../sumo/out/mobility_40.tcl --nVehicles=40 --beaconHz=10 --txPower=20 --out=results/test.csv

# 4. Campagne complète (3 graines par point, parallèle)
./run_experiments.sh        # -> results/results.csv, results/results_distance.csv

# 5. Analyse
cd ../analysis && python3 plot_results.py
```

### Utilisation avec une installation ns-3 classique

Copier `ns3/vanet-sim.cc` dans `<ns-3>/scratch/` puis :

```bash
./ns3 build
./ns3 run "vanet-sim --trace=/chemin/mobility_40.tcl --nVehicles=40"
```

## Paramètres de `vanet-sim`

| Option | Défaut | Rôle |
| --- | --- | --- |
| `--trace` | mobility_40.tcl | Trace de mobilité ns-2 (SUMO/traceExporter) |
| `--nVehicles` | 40 | Nombre de véhicules (= nœuds de la trace) |
| `--simTime` | 100 | Durée (s) |
| `--beaconHz` | 10 | Fréquence des CAM (Hz) |
| `--txPower` | 20 | Puissance d'émission (dBm) |
| `--nRsu` | 4 | 1 RSU au centre ou 4 aux carrefours |
| `--v2iInterval`, `--i2vInterval` | 1 | Période des rapports V2I et alertes I2V (s) |
| `--range` | 250 | Rayon R (m) pour le calcul du PDR géométrique |
| `--statsStart` | 30 | Début de la fenêtre de mesure (s) |
| `--dataRate` | OfdmRate6MbpsBW10MHz | Mode PHY 802.11p |
| `--nakagami` | true | Évanouissement Nakagami-m |
| `--out`, `--label`, `--seed` | | Sortie CSV, étiquette de série, graine |

## Colonnes de `results.csv`

`camSent, camExpected, camRx, pdrV2v, delayV2v` (ms), `v2iSent, v2iRx, pdrV2i,
delayV2i, thrV2iKbps`, `i2vExpected, i2vRx, pdrI2v, delayI2v`, `phyTx,
dropCollision, dropWeak, dropOther`, `offeredKbps` (charge offerte au canal).
`results_distance.csv` donne le PDR V2V par tranche de 50 m.

## Interface web (`ui/`)

```bash
pip install flask          # (une fois)
cd ui && python3 app.py    # puis ouvrir http://localhost:8050
```

Trois onglets :

- **Simulation** — choisir les paramètres (véhicules, fréquence CAM, puissance,
  RSU, rayon R…), lancer, suivre la progression sur la carte animée de la grille
  (cliquer sur un véhicule pour voir son rayon R et ses voisins), puis lire les
  métriques V2V / V2I / I2V, la courbe de PDR au fil de la simulation et le PDR
  par distance.
- **Historique** — toutes les simulations lancées depuis l'interface (`ui/runs/`) ;
  cliquer sur plusieurs lignes pour les comparer.
- **Campagne** — les résultats de `ns3/run_experiments.sh` (séries A à D) en
  PDR, délai ou pertes PHY.

L'interface compile `vanet-sim` automatiquement au premier lancement si besoin
(`ns3/build.sh`) et nécessite les traces `sumo/out/mobility_N.tcl`. Chart.js est
inclus dans `ui/static/` : l'interface fonctionne sans connexion internet.
