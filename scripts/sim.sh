#!/usr/bin/env bash
# Симуляція UART у GHDL (VHDL-2008). Запуск із кореня репозиторію: ./scripts/sim.sh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build reports
SRC="rtl/baud_gen.vhd rtl/uart_tx.vhd rtl/uart_rx.vhd rtl/uart_top.vhd tb/tb_uart.vhd"
ghdl -a --std=08 --workdir=build $SRC
ghdl -e --std=08 --workdir=build -o build/tb_uart tb_uart
./build/tb_uart --stop-time=10ms --vcd=build/tb_uart.vcd 2>&1 | sed 's#^tb/tb_uart.vhd:[0-9]*:[0-9]*:##' | tee reports/sim_log.txt
grep -q "TEST PASSED" reports/sim_log.txt && echo ">>> SIMULATION OK" || { echo ">>> SIMULATION FAILED"; exit 1; }
