#!/usr/bin/env bash
# Compilation de vanet-sim.cc directement contre les bibliothèques ns-3.
#
# Deux cas :
#  (a) ns-3 installé par pip ("pip install ns3") : les en-têtes et .so sont
#      dans le paquet Python ; ce script les détecte automatiquement.
#  (b) ns-3 compilé depuis les sources : définir NS3_DIR=/chemin/vers/ns-3
#      (après ./ns3 configure && ./ns3 build), ou plus simplement copier
#      vanet-sim.cc dans scratch/ et lancer ./ns3 run vanet-sim.
set -euo pipefail
cd "$(dirname "$0")"

if [ -z "${NS3_DIR:-}" ]; then
  NS3_DIR="$(python3 -c 'import importlib.util as u, os; s=u.find_spec("ns3"); print(os.path.dirname(s.submodule_search_locations[0]) if s and s.submodule_search_locations else s.submodule_search_locations[0])' 2>/dev/null || true)"
  [ -d "$NS3_DIR/include" ] || NS3_DIR="$(python3 -c 'import importlib.util as u; print(u.find_spec("ns3").submodule_search_locations[0])' 2>/dev/null || true)"
fi
[ -n "$NS3_DIR" ] || { echo "ns-3 introuvable (pip install ns3 ou NS3_DIR=...)" >&2; exit 1; }

INC="$NS3_DIR/include"
LIBDIR="$NS3_DIR/lib64"; [ -d "$LIBDIR" ] || LIBDIR="$NS3_DIR/lib"
VER="$(ls "$LIBDIR" | sed -n 's/^libns\([0-9.]*\)-core\.so$/\1/p' | head -1)"

MODULES="core network internet mobility wifi applications flow-monitor propagation spectrum stats antenna energy"
LIBS=""
for m in $MODULES; do
  [ -f "$LIBDIR/libns${VER}-${m}.so" ] && LIBS="$LIBS -lns${VER}-${m}"
done

echo "ns-3 $VER : $NS3_DIR"
g++ -std=c++20 -O2 -DNS3_LOG_ENABLE -I"$INC" vanet-sim.cc -o vanet-sim \
    -L"$LIBDIR" -Wl,-rpath,"$LIBDIR" $LIBS
echo "OK -> ./vanet-sim --help"
