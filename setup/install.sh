#!/usr/bin/env bash
# Install the tools this flow needs, without sudo. Safe to run again: finished
# parts are skipped and interrupted downloads resume.
#
#   setup/install.sh              what the flow needs (about 1 GB to download)
#   setup/install.sh --extras     also the KLayout Python module and the ASAP7
#                                 cell netlist, for DRC and LVS work
#   setup/install.sh --full-pdk   also the complete ASAP7 repo (19 GB on disk)
#   setup/install.sh --check      only check what is installed
#
# SPI_TOOLS (default ~/tools) and ORFS_DIR (default ~/OpenROAD-flow-scripts)
# choose the install locations. Versions are pinned in versions.sh.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$here/versions.sh"
source "$here/env.sh"
dl=$SPI_TOOLS/downloads

extras=0 pdk=0 check=0
for a in "$@"; do
  case $a in
    --extras) extras=1 ;; --full-pdk) pdk=1 ;; --check) check=1 ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) echo "unknown option: $a (try --help)" >&2; exit 2 ;;
  esac
done
say() { printf '\n==> %s\n' "$*"; }
die() { echo "ERROR: $*" >&2; exit 1; }
retry() { local i; for i in 1 2 3 4 5; do "$@" && return 0; echo "retry $i: $1 ..." >&2; sleep 3; done; return 1; }

fetch() { # URL FILE: resume until complete; give up at once on an HTTP error
  local i rc
  for i in $(seq 1 200); do
    rc=0; curl -fL --progress-bar -C - --connect-timeout 20 --speed-limit 200 --speed-time 60 -o "$2.part" "$1" || rc=$?
    case $rc in 0) mv "$2.part" "$2"; return 0 ;; 22) return 22 ;; esac
    sleep 3
  done
  return 1
}
verify() { # SHA256 FILE
  echo "$1  $2" | sha256sum -c --quiet - || { rm -f "$2"; die "checksum mismatch, deleted $2. Run again."; }
}

need_system() {
  [ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] || die "the prebuilt tools need Linux on x86-64"
  local miss=() c
  for c in git curl dpkg-deb klayout dot python3 gunzip sha256sum; do command -v "$c" >/dev/null || miss+=("$c"); done
  [ ${#miss[@]} -eq 0 ] || die "missing: ${miss[*]}
Install the system packages first (see 'Setup' in README.md)."
}

install_openroad() {
  local root=$SPI_TOOLS/openroad tag=$OPENROAD_TAG base sums deb sha
  [ -x "$root/current/usr/bin/openroad" ] && { echo "OpenROAD: already installed"; return; }
  if [ -x "$root/$tag/usr/bin/openroad" ]; then ln -sfn "$tag" "$root/current"; echo "OpenROAD: already installed"; return; fi
  base=https://github.com/The-OpenROAD-Project/OpenROAD/releases/download
  mkdir -p "$dl/openroad" "$root"
  if ! curl -fsSL --retry 3 -o "$dl/openroad/SHA256SUMS" "$base/$tag/SHA256SUMS"; then
    tag=$(curl -fsSL --retry 3 "https://api.github.com/repos/The-OpenROAD-Project/OpenROAD/releases?per_page=1" |
          python3 -Ic 'import json,sys; print(json.load(sys.stdin)[0]["tag_name"])') || die "cannot list OpenROAD releases"
    [[ $tag =~ ^[A-Za-z0-9._-]+$ ]] || die "unexpected release name: $tag"
    echo "WARNING: tested OpenROAD $OPENROAD_TAG is not available. Using $tag, which is untested with this flow."
    curl -fsSL --retry 3 -o "$dl/openroad/SHA256SUMS" "$base/$tag/SHA256SUMS" || die "no checksums for OpenROAD $tag"
  fi
  deb=openroad_${tag}_amd64.deb
  sha=$(awk -v f="$deb" '$2==f{print $1}' "$dl/openroad/SHA256SUMS"); [ -n "$sha" ] || die "$deb is not in SHA256SUMS"
  say "OpenROAD $tag"
  [ -f "$dl/openroad/$deb" ] || fetch "$base/$tag/$deb" "$dl/openroad/$deb" || die "download failed: $deb"
  verify "$sha" "$dl/openroad/$deb"
  rm -rf "$root/.new"; dpkg-deb -x "$dl/openroad/$deb" "$root/.new"
  rm -rf "${root:?}/$tag"; mv "$root/.new" "$root/$tag"; ln -sfn "$tag" "$root/current"
}

install_yosys() {
  local d=$SPI_TOOLS/oss-cad-suite f=oss-cad-suite-linux-x64-${OSS_CAD_DATE//-/}.tgz
  [ -x "$d/bin/yosys" ] && { echo "Yosys: already installed"; return; }
  [ ! -e "$d" ] || die "$d exists but has no bin/yosys. Move it away and run again."
  say "Yosys (OSS CAD Suite $OSS_CAD_DATE, about 680 MB)"
  mkdir -p "$dl/oss-cad-suite"
  [ -f "$dl/oss-cad-suite/$f" ] || fetch "https://github.com/YosysHQ/oss-cad-suite-build/releases/download/$OSS_CAD_DATE/$f" "$dl/oss-cad-suite/$f" || die "download failed: $f"
  verify "$OSS_CAD_SHA256" "$dl/oss-cad-suite/$f"
  rm -rf "$d.new"; mkdir -p "$d.new"; tar xzf "$dl/oss-cad-suite/$f" --strip-components=1 -C "$d.new"; mv "$d.new" "$d"
}

install_orfs() {
  local p=$ORFS_DIR/flow/platforms/asap7 k f
  if [ -f "$p/setRC.tcl" ]; then echo "OpenROAD-flow-scripts: already present"
  else
    say "OpenROAD-flow-scripts (ASAP7 platform and flow scripts only)"
    if [ -e "$ORFS_DIR" ] && [ ! -f "$ORFS_DIR/.git/spi-setup" ]; then die "$ORFS_DIR exists but has no ASAP7 platform. Set ORFS_DIR to another path."; fi
    git init -q "$ORFS_DIR"; touch "$ORFS_DIR/.git/spi-setup"
    ( cd "$ORFS_DIR"
      git remote get-url origin >/dev/null 2>&1 || git remote add origin https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts.git
      git config core.sparseCheckout true
      printf '%s\n' '/*' '!/flow/platforms/*/' /flow/platforms/asap7/ /flow/platforms/common/ \
        /flow/platforms/sky130hd/lvs/ '!/flow/designs/*/' /flow/designs/asap7/ > .git/info/sparse-checkout
      retry git fetch --depth 1 --filter=blob:none origin "$ORFS_COMMIT"
      retry git checkout -q --detach FETCH_HEAD ) || die "could not fetch OpenROAD-flow-scripts"
  fi
  # ORFS ships these compressed; synthesis.tcl reads them uncompressed
  for k in SIMPLE_RVT_TT_nldm_211120 INVBUF_RVT_TT_nldm_220122 AO_RVT_TT_nldm_211120 OA_RVT_TT_nldm_211120; do
    f=$p/lib/NLDM/asap7sc7p5t_$k.lib
    [ -s "$f" ] || { gunzip -c "$f.gz" > "$f.tmp" && mv "$f.tmp" "$f"; } || die "cannot unpack $f.gz"
  done
  # KLayout technology file with its relative paths made absolute
  mkdir -p "$SPI_TOOLS/spi-env/klayout"
  sed "s|\./platforms/asap7|$ORFS_DIR/flow/platforms/asap7|g" "$p/KLayout/asap7.lyt" > "$SPI_TOOLS/spi-env/klayout/asap7.lyt"
}

install_extras() {
  local c=$SPI_TOOLS/asap7-cdl n=asap7sc7p5t_28_R
  if ! "$KLAYOUT_PYTHON" -Ic 'import klayout.db' 2>/dev/null; then
    say "KLayout Python module"
    python3 -m venv "$SPI_TOOLS/klayout-venv" || die "python3-venv is missing"
    "$SPI_TOOLS/klayout-venv/bin/pip" install -q --retries 20 "klayout==$KLAYOUT_PY_VERSION" || die "pip install klayout failed"
  fi
  if [ ! -s "$c/$n.cdl" ]; then
    say "ASAP7 cell netlist"; mkdir -p "$c"
    fetch "https://raw.githubusercontent.com/The-OpenROAD-Project/asap7sc7p5t_28/$ASAP7_CDL_COMMIT/CDL/LVS/$n.cdl" "$c/$n.cdl" || die "download failed: $n.cdl"
    verify "$ASAP7_CDL_SHA256" "$c/$n.cdl"
  fi
  # The CDL says RESETn/SETn, the LEF says RESETN/SETN. Left as is, OpenROAD's
  # write_cdl leaves both pins unconnected on every flop.
  sed -E '/^\.SUBCKT DFFASRHQNx1_ASAP7_75t_R/,/^\.ENDS/{s/\bRESETn\b/RESETN/g;s/\bSETn\b/SETN/g}' "$c/$n.cdl" > "$c/$n.lefpins.cdl"
  printf '%s\n' '* Not part of ASAP7: its CDL has no TAPCELL, and write_cdl needs one.' \
    '.SUBCKT TAPCELL_ASAP7_75t_R VDD VSS' '.ENDS' > "$c/tapcell_stub.cdl"
}

install_pdk() {
  local d=$SPI_TOOLS/asap7 s
  say "Full ASAP7 repo (up to 9.5 GB to download, 19 GB on disk)"
  [ -d "$d/.git" ] || retry git clone https://github.com/The-OpenROAD-Project/asap7.git "$d" || die "clone failed"
  [ "$(git -C "$d" rev-parse HEAD)" = "$ASAP7_COMMIT" ] || git -C "$d" checkout -q "$ASAP7_COMMIT" || die "cannot check out ASAP7 $ASAP7_COMMIT"
  for s in $(git -C "$d" config -f .gitmodules --get-regexp '\.path$' | awk '{print $2}'); do
    retry git -C "$d" submodule update --init "$s" || die "submodule failed: $s"
  done
}

run_check() {
  local bad=0 v
  ok() { printf '  ok    %s\n' "$*"; }; no() { printf '  FAIL  %s\n' "$*"; bad=1; }
  say "Checking"
  v=$(yosys -V 2>&1 | head -n1) && [[ $v == Yosys* ]] && ok "$v" || no "yosys does not run"
  echo 'puts tcl_ok' > "$work/t.tcl"
  yosys -Q -c "$work/t.tcl" 2>&1 | grep -q tcl_ok && ok "Yosys Tcl scripts" || no "Yosys has no Tcl support"
  if v=$(openroad -version 2>&1); then ok "OpenROAD $v"; else no "openroad does not run: $v"
    ldd "$SPI_TOOLS/openroad/current/usr/bin/openroad" 2>/dev/null | grep 'not found' || true; fi
  v=$(klayout -v 2>&1 | tail -n1) && ok "$v" || no "klayout does not run"
  echo 'digraph{a->b}' | dot -Tpng -o "$work/d.png" 2>/dev/null && ok "Graphviz PNG output" || no "dot cannot write PNG"
  local p=$ORFS_DIR/flow/platforms/asap7 f m=0
  for f in lib/NLDM/asap7sc7p5t_{SIMPLE_RVT_TT_nldm_211120,INVBUF_RVT_TT_nldm_220122,AO_RVT_TT_nldm_211120,OA_RVT_TT_nldm_211120,SEQ_RVT_TT_nldm_220123}.lib \
      lef/asap7_tech_1x_201209.lef lef/asap7sc7p5t_28_R_1x_220121a.lef gds/asap7sc7p5t_28_R_220121a.gds \
      openRoad/make_tracks.tcl setRC.tcl rcx_patterns.rules ../../scripts/abc_speed.script; do
    [ -s "$p/$f" ] || { no "missing $p/$f"; m=1; }
  done
  [ $m = 1 ] || ok "ASAP7 platform files"
  if [ $extras = 1 ]; then
    "$KLAYOUT_PYTHON" -Ic 'import klayout.db' 2>/dev/null && ok "KLayout Python module" || no "KLayout Python module"
    for f in $ASAP7_CDL; do [ -s "$f" ] && ok "$(basename "$f")" || no "missing $f"; done
  fi
  return $bad
}

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
if [ $check = 0 ]; then
  need_system; mkdir -p "$SPI_TOOLS"
  install_openroad; install_yosys; install_orfs
  [ $extras = 0 ] || install_extras
  [ $pdk = 0 ] || install_pdk
fi
run_check || die "setup is not complete"
say "Ready. Next:  source setup/env.sh && setup/run_flow.sh"
