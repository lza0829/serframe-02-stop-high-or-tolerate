#!/bin/sh
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/data/runs"
mkdir -p "$OUT"
cd "$ROOT"
. "$ROOT/scripts/_stop_policy.sh"
STRICT="$(stop_policy_flag)"
RTL="rtl/baud_gen.v rtl/parity_unit.v rtl/uart_tx.v rtl/uart_rx.v rtl/break_watch.v rtl/mid_pulse.v rtl/sticky_err.v rtl/sticky_bypass.v rtl/stop_bypass.v rtl/dual_lane.v rtl/batch_lane.v rtl/uart_top.v"
iverilog -g2012 -I rtl -DSF_STOP_STRICT=$STRICT -o "$OUT/parity.vvp" $RTL tb/tb_uart_parity.v
vvp "$OUT/parity.vvp" | tee "$OUT/parity.log"
grep -q "TB_PASS" "$OUT/parity.log"
echo "PARITY_PASS" | tee -a "$OUT/parity.log"
