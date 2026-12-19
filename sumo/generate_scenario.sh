#!/usr/bin/env bash
# =============================================================================
#  Projet 9 – VANET V2V/V2I avec SUMO et NS-3
#  Étape 1 : génération du scénario de mobilité urbaine avec SUMO
#
#  Produit, pour chaque densité de véhicules N :
#    - manhattan.net.xml      : réseau routier en grille (Manhattan 5x5, 200 m)
#    - trips_N.rou.xml        : itinéraires aléatoires de N véhicules
#    - fcd_N.xml              : trace de positions (Floating Car Data) à 1 Hz
#    - mobility_N.tcl         : trace au format ns-2 lue par Ns2MobilityHelper
#
#  Usage : ./generate_scenario.sh [SIM_TIME]
# =============================================================================
set -euo pipefail

SUMO_HOME="${SUMO_HOME:-$(python3 -c 'import sumo,sys; print(sumo.SUMO_HOME)' 2>/dev/null || true)}"
if [ -z "$SUMO_HOME" ] || [ ! -d "$SUMO_HOME" ]; then
  echo "SUMO_HOME introuvable. Installez SUMO (apt install sumo sumo-tools) ou pip install eclipse-sumo" >&2
  exit 1
fi
export SUMO_HOME
SUMO_BIN="$SUMO_HOME/bin"
TOOLS="$SUMO_HOME/tools"

SIM_TIME="${1:-100}"          # durée de simulation (s)
DENSITIES="${DENSITIES:-20 40 80 120}"   # nombre de véhicules par scénario
GRID_N=5                      # 5 x 5 intersections
GRID_LEN=200                  # 200 m entre intersections -> zone 800 m x 800 m
OUT="$(cd "$(dirname "$0")" && pwd)/out"
mkdir -p "$OUT"

echo "[1/3] Génération du réseau Manhattan ${GRID_N}x${GRID_N} (${GRID_LEN} m)"
"$SUMO_BIN/netgenerate" --grid --grid.number "$GRID_N" --grid.length "$GRID_LEN" \
    --default.lanenumber 2 --default.speed 13.89 \
    --tls.guess true --no-turnarounds true \
    -o "$OUT/manhattan.net.xml" > /dev/null

for N in $DENSITIES; do
  echo "[2/3] N=$N véhicules : itinéraires aléatoires"
  # période d'insertion = SIM_TIME/N pour que tous les véhicules soient insérés
  # dans les 30 premières secondes ; trajets >= 1200 m pour qu'ils restent
  # présents pendant l'essentiel de la simulation.
  PERIOD=$(python3 -c "print(max(0.2, 30.0/$N))")
  python3 "$TOOLS/randomTrips.py" -n "$OUT/manhattan.net.xml" \
      -o "$OUT/trips_$N.trips.xml" -r "$OUT/trips_$N.rou.xml" \
      -b 0 -e 30 -p "$PERIOD" --seed 42 --validate \
      --min-distance 1200 --fringe-factor 1 \
      --trip-attributes='departLane="best" departSpeed="max"' > /dev/null 2>&1

  cat > "$OUT/sim_$N.sumocfg" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
  <input>
    <net-file value="manhattan.net.xml"/>
    <route-files value="trips_$N.rou.xml"/>
  </input>
  <time>
    <begin value="0"/>
    <end value="$SIM_TIME"/>
    <step-length value="0.1"/>
  </time>
  <output>
    <fcd-output value="fcd_$N.xml"/>
    <fcd-output.geo value="false"/>
    <device.fcd.period value="1"/>
  </output>
  <processing>
    <ignore-route-errors value="true"/>
  </processing>
  <report>
    <no-step-log value="true"/>
    <verbose value="false"/>
  </report>
</configuration>
EOF

  echo "[3/3] N=$N : simulation SUMO (${SIM_TIME}s) + export ns-2"
  ( cd "$OUT" && "$SUMO_BIN/sumo" -c "sim_$N.sumocfg" > /dev/null 2>&1 )
  python3 "$TOOLS/traceExporter.py" --fcd-input "$OUT/fcd_$N.xml" \
      --ns2mobility-output "$OUT/mobility_$N.tcl" > /dev/null
  NV=$(grep -o 'node_([0-9]*)' "$OUT/mobility_$N.tcl" | sort -u | wc -l)
  echo "      -> $OUT/mobility_$N.tcl ($NV nœuds)"
done
echo "Terminé."
