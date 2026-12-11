#!/bin/sh
# 读取当前止位口径（policies/active_stop.txt）：strict / loose。
# 冷启动后从磁盘重读，保证重跑仍认准同一口径。
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
POLICY_FILE="$ROOT/policies/active_stop.txt"

stop_policy_name() {
    if [ -f "$POLICY_FILE" ]; then
        p="$(tr -d ' \t\r\n' < "$POLICY_FILE" | head -c 16)"
        case "$p" in
            loose|LOOSE) echo loose ;;
            strict|STRICT) echo strict ;;
            *) echo strict ;;
        esac
    else
        echo strict
    fi
}

stop_policy_flag() {
    if [ "$(stop_policy_name)" = "loose" ]; then
        echo 0
    else
        echo 1
    fi
}
