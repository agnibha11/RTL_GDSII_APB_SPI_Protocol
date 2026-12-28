#!/usr/bin/env bash
# Run the RTL-to-GDSII flow in build/, so the tracked results are not touched.
#
#   setup/run_flow.sh                  every stage, from a clean copy
#   setup/run_flow.sh cts global_route only these stages, on the existing build
#
# The Tcl scripts expect the project at $HOME/Documents/Projects/RTL_GDS_SPI and
# ORFS at $HOME/OpenROAD-flow-scripts, so they run with HOME set to build/home.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); repo=$(dirname "$here")
source "$here/env.sh"
all=(synthesis floorplan placement cts global_route detail_route physical_signoff gds_generation verification_signoff)
home=$repo/build/home; proj=$home/Documents/Projects/RTL_GDS_SPI; logs=$repo/build/logs

for s in "$@"; do
  [[ " ${all[*]} " == *" $s "* ]] || { echo "unknown stage: $s"; echo "stages: ${all[*]}"; exit 2; }
done
[ -f "$ORFS_DIR/flow/platforms/asap7/setRC.tcl" ] || { echo "Tools are missing. Run setup/install.sh first."; exit 1; }
if [ $# -eq 0 ]; then stages=("${all[@]}"); rm -rf "$repo/build/home" "$repo/build/logs"
else stages=("$@"); [ -d "$proj" ] || { echo "No build yet. Run setup/run_flow.sh without arguments first."; exit 1; }; fi

mkdir -p "$proj"/{netlists/GDSII,reports/images,LIBERTY,constraints} "$logs"
ln -sfn "$ORFS_DIR" "$home/OpenROAD-flow-scripts"
ln -sfn home/Documents/Projects/RTL_GDS_SPI "$repo/build/results"
cp -r "$repo/rtl" "$repo/scripts" "$proj/"
cp "$repo/constraints/constraints.sdc" "$proj/constraints/"

cd "$proj"
for s in "${stages[@]}"; do
  printf '%-22s' "$s"; t=$SECONDS; rc=0
  if [ "$s" = synthesis ]; then HOME=$home yosys -c scripts/synthesis.tcl > "$logs/$s.log" 2>&1 || rc=$?
  else HOME=$home openroad -exit "scripts/$s.tcl" > "$logs/$s.log" 2>&1 || rc=$?; fi
  if [ $rc != 0 ]; then echo "FAILED (exit $rc), see build/logs/$s.log"; tail -n 5 "$logs/$s.log"; exit 1; fi
  echo "done  $((SECONDS - t)) s"
done
echo; echo "Results: build/results/{netlists,reports}   Logs: build/logs"
echo "Layout:  klayout-asap7 build/results/netlists/GDSII/spi_top.gds"
