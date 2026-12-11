from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RUNS = ROOT / "data" / "runs"
POLICY_FILE = ROOT / "policies" / "active_stop.txt"

NAMES = {
    "clean": "干净对照",
    "short_glitch_front": "短毛刺·前段",
    "long_glitch_front": "长毛刺·前段",
    "short_glitch_back": "短毛刺·后段",
    "long_glitch_back": "长毛刺·后段",
}

ORDER = [
    "clean",
    "short_glitch_front",
    "long_glitch_front",
    "short_glitch_back",
    "long_glitch_back",
]


def policy_name() -> str:
    """从磁盘读当前止位口径；缺失或未知时回落 strict。"""
    try:
        val = POLICY_FILE.read_text(encoding="utf-8").strip().split()
    except OSError:
        return "strict"
    if val and val[0].lower() == "loose":
        return "loose"
    return "strict"


def policy_label() -> str:
    return "毛刺可过" if policy_name() == "loose" else "高电平才收束"


def _parse_log(path: Path) -> dict[str, dict]:
    rows: dict[str, dict] = {}
    if not path.exists():
        return rows
    for ln in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if not ln.startswith("STOP_SAMPLE "):
            continue
        parts = ln.split()
        rec: dict[str, str] = {}
        name = parts[1]
        for tok in parts[2:]:
            if "=" in tok:
                k, v = tok.split("=", 1)
                rec[k] = v
        rows[name] = rec
    return rows


def sample_table() -> list[list[str]]:
    """用当前口径一侧的仿真日志，给出四档毛刺 + 对照的收字结果。"""
    which = policy_name()
    rows = _parse_log(RUNS / f"stop_{which}.log")
    out: list[list[str]] = []
    for key in ORDER:
        rec = rows.get(key, {})
        accept = rec.get("accept", "?")
        if accept == "1":
            verdict = f"收下 {rec.get('data', '??')}"
        elif accept == "0":
            verdict = "拒收"
        else:
            verdict = "待跑"
        kind = "对照" if key == "clean" else "毛刺"
        out.append([NAMES[key], kind, verdict])
    return out


def opposite_table() -> list[list[str]]:
    """另一侧口径的结果，用来核对短/长毛刺两档是否整套互换。"""
    other = "loose" if policy_name() == "strict" else "strict"
    rows = _parse_log(RUNS / f"stop_{other}.log")
    out: list[list[str]] = []
    for key in ORDER:
        rec = rows.get(key, {})
        accept = rec.get("accept", "?")
        verdict = f"收下 {rec.get('data', '??')}" if accept == "1" else ("拒收" if accept == "0" else "待跑")
        out.append([NAMES[key], verdict])
    return out


GLITCH_KEYS = [k for k in ORDER if k != "clean"]


def swap_ok() -> bool:
    """四档毛刺结果在当前口径与对侧口径之间必须整套互补；干净对照两侧都保持绿灯。"""
    cur = _parse_log(RUNS / f"stop_{policy_name()}.log")
    other_name = "loose" if policy_name() == "strict" else "strict"
    oth = _parse_log(RUNS / f"stop_{other_name}.log")
    for key in GLITCH_KEYS:
        if key not in cur or key not in oth:
            return False
        if cur[key].get("accept") == oth[key].get("accept"):
            return False
    # 干净对照两侧都必须收下
    if cur.get("clean", {}).get("accept") != "1" or oth.get("clean", {}).get("accept") != "1":
        return False
    return True


def clean_green() -> bool:
    cur = _parse_log(RUNS / f"stop_{policy_name()}.log")
    return cur.get("clean", {}).get("accept") == "1"


def glitch_accepts() -> list[bool]:
    cur = _parse_log(RUNS / f"stop_{policy_name()}.log")
    return [cur.get(k, {}).get("accept") == "1" for k in ORDER if k != "clean"]


def hooks_connected() -> tuple[bool, bool]:
    """止位旁路钩 / 粘灯旁路钩是否已接上（BYPASS=0）。

    直通未接时（BYPASS=1），止位裁决恒放过、粘灯恒不亮，页面口径会与收字成列脱节。
    这里直接核对顶层对两只钩的挂接参数。
    """
    top = ROOT / "rtl" / "uart_top.v"
    try:
        text = top.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return False, False
    # 实例化点必须显式 BYPASS(0)（接上），不接受默认直通
    stop_ok = re.search(r"stop_bypass\s*#\s*\(\s*\.BYPASS\s*\(\s*0\s*\)\s*\)", text) is not None
    sticky_ok = re.search(r"sticky_bypass\s*#\s*\(\s*\.BYPASS\s*\(\s*0\s*\)\s*\)", text) is not None
    return stop_ok, sticky_ok


def hooks_ok() -> bool:
    s, k = hooks_connected()
    return s and k


def set_policy(name: str) -> str:
    """把当前口径写盘；冷启动后各脚本从该文件重读，保证认准同一口径。"""
    val = "loose" if str(name).strip().lower() == "loose" else "strict"
    POLICY_FILE.write_text(val + "\n", encoding="utf-8")
    return val


def toggle_policy_view() -> dict:
    cur = policy_name()
    nxt = set_policy("loose" if cur == "strict" else "strict")
    return {
        "title": "止位口径已调换",
        "summary": f"止位口径已从“{('毛刺可过' if cur == 'loose' else '高电平才收束')}”"
        f"调到“{('毛刺可过' if nxt == 'loose' else '高电平才收束')}”",
        "lines": [
            f"当前口径：{('毛刺可过' if nxt == 'loose' else '高电平才收束')}（{nxt}）",
            "切换后请重跑止位裁决与止位对拍：短/长毛刺的收字结论应整套互换。",
            "该口径已写盘，冷启动后重跑仍然认同一口径。",
        ],
        "table": {
            "headers": ["项", "结果"],
            "rows": [["止位口径", "毛刺可过" if nxt == "loose" else "高电平才收束"]],
        },
        "ok": True,
    }
