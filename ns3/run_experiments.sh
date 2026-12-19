#!/usr/bin/env bash
# =============================================================================
#  Campagne d'expériences VANET (Projet 9)
#   A) Influence de la densité de véhicules        (N = 20, 40, 80, 120)
#   B) Influence de la fréquence des balises CAM   (1, 2, 5, 10, 20 Hz)
#   C) Influence de la puissance d'émission        (10 ... 30 dBm)
#   D) Influence du nombre de RSU                  (1 vs 4)
#  Chaque point est répété avec 3 graines (seeds) pour moyenner.
#  Les runs s'exécutent en parallèle (JOBS = nombre de cœurs) ; chaque run écrit
#  son propre CSV dans results/runs/, puis tout est fusionné dans results.csv.
#  Un run déjà présent dans results/runs/ n'est pas relancé (reprise possible).
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")"
export TRACES="${TRACES:-../sumo/out}"
export OUT="${OUT:-results}"
export SIM_TIME="${SIM_TIME:-100}"
SEEDS="${SEEDS:-1 2 3}"
JOBS="${JOBS:-$(nproc)}"
mkdir -p "$OUT/runs"

one() { # label N beaconHz txPower nRsu seed
  local f="$OUT/runs/$1_N$2_b$3_tx$4_rsu$5_s$6"
  if [ -s "$f.csv" ]; then echo "  [skip] $f"; return; fi
  ./vanet-sim --trace="$TRACES/mobility_$2.tcl" --nVehicles="$2" --simTime="$SIM_TIME" \
     --beaconHz="$3" --txPower="$4" --nRsu="$5" --seed="$6" \
     --out="$f.csv" --label="$1" > "$f.log" 2>&1
  echo "  [done] $1 N=$2 beacon=$3Hz tx=$4dBm rsu=$5 seed=$6"
}
export -f one

{
  for N in 20 40 80 120; do for s in $SEEDS; do echo "density $N 10 20 4 $s"; done; done
  for hz in 1 2 5 10 20; do for s in $SEEDS; do echo "beacon 80 $hz 20 4 $s"; done; done
  for tx in 10 15 20 25 30; do for s in $SEEDS; do echo "txpower 80 10 $tx 4 $s"; done; done
  for r in 1 4; do for s in $SEEDS; do echo "rsu 80 10 20 $r $s"; done; done
} | xargs -P "$JOBS" -L 1 bash -c 'one $0 $1 $2 $3 $4 $5'

# fusion
head -1 "$(ls "$OUT"/runs/*.csv | grep -v _distance | head -1)" > "$OUT/results.csv"
for f in "$OUT"/runs/*.csv; do case "$f" in *_distance.csv) ;; *) tail -n +2 "$f" >> "$OUT/results.csv";; esac; done
head -1 "$(ls "$OUT"/runs/*_distance.csv | head -1)" > "$OUT/results_distance.csv"
for f in "$OUT"/runs/*_distance.csv; do tail -n +2 "$f" >> "$OUT/results_distance.csv"; done
echo "Terminé -> $OUT/results.csv ($(($(wc -l < "$OUT/results.csv") - 1)) runs)"
