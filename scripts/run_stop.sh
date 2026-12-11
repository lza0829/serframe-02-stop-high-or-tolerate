#!/bin/sh
# 止位裁决脚跑：严格（高电平才收束）/ 宽松（毛刺可过）两档口径各跑一遍，
# 并记录当前选用口径（policies/active_stop.txt）。
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/data/runs"
mkdir -p "$OUT"
cd "$ROOT"
. "$ROOT/scripts/_stop_policy.sh"

RTL="rtl/baud_gen.v rtl/parity_unit.v rtl/uart_tx.v rtl/uart_rx.v rtl/break_watch.v rtl/mid_pulse.v rtl/sticky_bypass.v rtl/stop_bypass.v rtl/dual_lane.v rtl/batch_lane.v rtl/uart_top.v"

run_one() {
    tag="$1"; strict="$2"
    iverilog -g2012 -I rtl -DSF_STOP_STRICT=$strict -o "$OUT/stop_$tag.vvp" $RTL tb/tb_uart_stopbit.v
    vvp "$OUT/stop_$tag.vvp" | tee "$OUT/stop_$tag.log"
    grep -q "TB_PASS" "$OUT/stop_$tag.log"
}

run_one strict 1
run_one loose 0

POLICY="$(stop_policy_name)"
echo "STOP_POLICY=$POLICY" | tee "$OUT/stop_policy.log"
echo "STOP_PASS" | tee -a "$OUT/stop_policy.log"
