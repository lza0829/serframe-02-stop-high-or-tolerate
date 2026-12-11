#!/bin/sh
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/data/runs"
mkdir -p "$OUT"
cd "$ROOT"
. "$ROOT/scripts/_stop_policy.sh"
STRICT="$(stop_policy_flag)"
# 空钩可综合占位；止位/粘灯两只旁路钩单编，确认已接上（BYPASS=0）
iverilog -g2012 -I rtl -DSF_STOP_STRICT=$STRICT -o "$OUT/hooks.vvp" \
  rtl/mid_pulse.v rtl/sticky_err.v rtl/sticky_bypass.v rtl/stop_bypass.v \
  rtl/dual_lane.v rtl/batch_lane.v rtl/break_watch.v tb/tb_neighbor_dual.v
vvp "$OUT/hooks.vvp" | tee "$OUT/hooks.log"

iverilog -g2012 -I rtl -DSF_STOP_STRICT=$STRICT -o "$OUT/hooks_stop.vvp" \
  rtl/sticky_bypass.v rtl/stop_bypass.v tb/tb_hooks_stop.v
vvp "$OUT/hooks_stop.vvp" | tee "$OUT/hooks_stop.log"
grep -q "TB_PASS" "$OUT/hooks_stop.log"

echo "HOOKS_PASS" | tee -a "$OUT/hooks.log"
