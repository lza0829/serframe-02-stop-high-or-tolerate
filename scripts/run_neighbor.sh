#!/bin/sh
# 邻线禁串：双线旁路直通激励 + 两槽并发接收一条干净止位帧，确认止位读数各自独立。
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/data/runs"
mkdir -p "$OUT"
cd "$ROOT"
. "$ROOT/scripts/_stop_policy.sh"
STRICT="$(stop_policy_flag)"

# 1) 双线旁路直通
iverilog -g2012 -I rtl -o "$OUT/neighbor.vvp" rtl/dual_lane.v tb/tb_neighbor_dual.v
vvp "$OUT/neighbor.vvp" | tee "$OUT/neighbor.log"
grep -q "TB_PASS" "$OUT/neighbor.log"

# 2) 两槽并发止位会话（止位读数不许合并）
RTL="rtl/baud_gen.v rtl/parity_unit.v rtl/uart_tx.v rtl/uart_rx.v rtl/break_watch.v rtl/mid_pulse.v rtl/sticky_err.v rtl/sticky_bypass.v rtl/stop_bypass.v rtl/dual_lane.v rtl/batch_lane.v rtl/uart_top.v"
iverilog -g2012 -I rtl -DSF_STOP_STRICT=$STRICT -o "$OUT/neighbor_stop.vvp" $RTL tb/tb_neighbor_stop.v
vvp "$OUT/neighbor_stop.vvp" | tee "$OUT/neighbor_stop.log"
grep -q "TB_PASS" "$OUT/neighbor_stop.log"

echo "NEIGHBOR_PASS" | tee -a "$OUT/neighbor.log"
