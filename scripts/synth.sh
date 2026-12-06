#!/usr/bin/env bash
# Синтез UART: Yosys (+ghdl-plugin) -> Lattice ECP5 (nextpnr: розміщення, трасування, Fmax)
# та оцінка ресурсів для Xilinx Artix-7 (synth_xilinx). Запуск: ./scripts/synth.sh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build reports
SRC="rtl/baud_gen.vhd rtl/uart_tx.vhd rtl/uart_rx.vhd rtl/uart_top.vhd"

# 1) Lattice ECP5
yosys -m ghdl -q -l reports/yosys_ecp5.log -p "
  ghdl --std=08 $SRC -e uart_top;
  synth_ecp5 -top uart_top -json build/uart_ecp5.json;
  tee -o reports/utilization_ecp5.txt stat"
nextpnr-ecp5 --25k --package CABGA256 --json build/uart_ecp5.json \
  --lpf constraints/uart_ecp5.lpf --lpf-allow-unconstrained \
  --textcfg build/uart_ecp5.config --freq 100 --seed 1 \
  --report reports/nextpnr_report.json 2> reports/nextpnr_ecp5.log
{ grep -E "TRELLIS_COMB:|TRELLIS_FF:|TRELLIS_IO:|DCCA:" reports/nextpnr_ecp5.log | tail -4
  grep "Max frequency" reports/nextpnr_ecp5.log | tail -1; } | sed 's/^Info: *//' | tee reports/timing_ecp5.txt

# 2) Xilinx Artix-7 (лише логічний синтез, оцінка ресурсів)
yosys -m ghdl -q -l reports/yosys_xc7.log -p "
  ghdl --std=08 $SRC -e uart_top;
  synth_xilinx -family xc7 -top uart_top -flatten;
  tee -o reports/utilization_xc7.txt stat"
echo ">>> SYNTHESIS DONE"
