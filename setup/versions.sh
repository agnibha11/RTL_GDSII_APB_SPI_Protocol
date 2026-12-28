# Tool versions this flow was tested with. Sourced by install.sh.
# Each can be overridden from the environment.

# OpenROAD publishes daily builds and keeps only the newest few. If this tag is
# gone, install.sh uses the newest available build instead.
: "${OPENROAD_TAG:=26Q4-4911-gb6acd764df}"

# OSS CAD Suite: provides Yosys 0.72. Yosys must be 0.68 or newer.
: "${OSS_CAD_DATE:=2026-12-27}"
: "${OSS_CAD_SHA256:=b45d4794c5828ee305d8450d1c86fac694f93e0130c562c0ad964e74eacefd69}"

# OpenROAD-flow-scripts: ASAP7 platform files and abc_speed.script
: "${ORFS_COMMIT:=20253ba8421cf2d9e57001da128d8b7e37b40468}"

# Optional extras
: "${KLAYOUT_PY_VERSION:=0.30.14}"
: "${ASAP7_COMMIT:=d24f8b857ff74cf5b21ab18a7e1b11a3954c449b}"
: "${ASAP7_CDL_COMMIT:=97f13d43256d3c43e76688d90e6d4f708669351c}"
: "${ASAP7_CDL_SHA256:=8b24bde5e920f28bd7c8361990d8d0dd039152d614cc017c73a3c3ab736a0b4b}"
