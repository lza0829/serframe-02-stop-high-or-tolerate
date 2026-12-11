#!/bin/sh
# 通关并卷的脚本侧合取：波形回路（发沿线拍/止位裁决）+ 综合晾单 + 邻线禁串 + 多页对拍。
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
"$ROOT/scripts/run_sim.sh"
"$ROOT/scripts/run_stop.sh"
"$ROOT/scripts/run_parity.sh"
"$ROOT/scripts/run_neighbor.sh"
"$ROOT/scripts/run_synth.sh"
echo "CONJ_PASS" | tee "$ROOT/data/runs/conj.log"
