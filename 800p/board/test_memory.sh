#!/usr/bin/env bash
set -euo pipefail
model="$(realpath "$1")"
root="$(cd "$(dirname "$0")/.." && pwd)"
bindir="$(dirname "$(command -v xvlog)")"
vivado="$(cd "$bindir/.." && pwd)"
mkdir -p "$root/build/memory"
cd "$root/build/memory"
xvlog "$model" "$vivado/data/verilog/src/glbl.v"
xvlog -sv "$root"/board/jmr_hyperram_*.sv "$root/rtl/engines/jmr_ddr3_sram_bridge.sv" "$root/tests/tb_a200t_sram.sv"
xelab -L unisims_ver -L unimacro_ver -L secureip -s memory tb_a200t_sram glbl
xsim memory -runall | tee model.log
grep -q HYPERRAM_SRAM_PASS model.log
