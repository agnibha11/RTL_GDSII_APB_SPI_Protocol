# Source this file, do not execute it:  source setup/env.sh
# Puts the project's yosys, openroad and klayout-asap7 first on PATH, for this
# shell only. Set SPI_TOOLS or ORFS_DIR beforehand if you installed elsewhere.
export SPI_TOOLS="${SPI_TOOLS:-$HOME/tools}"
export ORFS_DIR="${ORFS_DIR:-$HOME/OpenROAD-flow-scripts}"
_spi_setup="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
case ":$PATH:" in
  *":$_spi_setup/bin:"*) ;;
  *) export PATH="$_spi_setup/bin:$PATH" ;;
esac
unset _spi_setup
# Only present after `setup/install.sh --extras`: DRC and LVS helpers
export KLAYOUT_PYTHON="$SPI_TOOLS/klayout-venv/bin/python"
export ASAP7_CDL="$SPI_TOOLS/asap7-cdl/asap7sc7p5t_28_R.lefpins.cdl $SPI_TOOLS/asap7-cdl/tapcell_stub.cdl"
