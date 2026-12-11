from __future__ import annotations

import subprocess
from pathlib import Path

from harness import dual_slot, frame_table, stop_policy, synth_parse, wave_parse

ROOT = Path(__file__).resolve().parents[1]
RUNS = ROOT / "data" / "runs"


def _run(script: str) -> tuple[bool, str]:
    path = ROOT / "scripts" / script
    RUNS.mkdir(parents=True, exist_ok=True)
    proc = subprocess.run(
        ["sh", str(path)],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
        timeout=180,
    )
    text = ((proc.stdout or "") + chr(10) + (proc.stderr or "")).strip()
    return proc.returncode == 0, text


def catalog_view() -> dict:
    names = (ROOT / "data" / "fixtures" / "scenario_names.txt").read_text(
        encoding="utf-8"
    ).splitlines()
    return {
        "title": "线册首页",
        "summary": f"已装夹具 {len(names)} 套，覆盖回路、奇偶、节拍、断流、邻线与合装",
        "lines": [
            "本册主骨是异步成帧，不是队列满空，也不是行场像素窗。",
            "夹具只作现象样本；通关要仿真、综合晾单与页面对拍同时站住。",
        ],
        "table": {
            "headers": ["序号", "夹具"],
            "rows": [[str(i), n] for i, n in enumerate(names, 1)],
        },
        "ok": True,
    }


def _stop_obs_rows() -> list[list[str]]:
    """从 sim.log 抄出发沿线拍对每个止位拍的记录。"""
    p = RUNS / "sim.log"
    if not p.exists():
        return []
    rows = []
    for ln in p.read_text(encoding="utf-8", errors="replace").splitlines():
        if not ln.startswith("STOP_OBS "):
            continue
        rec: dict[str, str] = {}
        for tok in ln.split()[1:]:
            if "=" in tok:
                k, v = tok.split("=", 1)
                rec[k] = v
        rows.append([
            rec.get("byte", "??"),
            rec.get("sample", "?"),
            rec.get("window_low", "?"),
            "收下" if rec.get("accept") == "1" else "拒收",
        ])
    return rows


def run_tx_wave() -> dict:
    ok, log = _run("run_sim.sh")
    lines = [ln for ln in log.splitlines() if ln.strip()][-12:]
    pole_rows = _stop_obs_rows()
    policy = stop_policy.policy_name()
    # 止位拍记录要能解释放行/拦下：干净帧采样为高、无窗口低拍 -> 收下（两侧口径皆然）
    explains = all(r[1] == "1" and r[2] == "0" and r[3] == "收下" for r in pole_rows) if pole_rows else False
    return {
        "title": "发沿线拍",
        "summary": (
            f"发送沿与回路字节已对齐；止位拍采样为高、无窗口低拍，按“{stop_policy.policy_label()}”"
            "均放行干净帧"
            if ok and explains else ("发送沿与回路字节已对齐，并记下止位拍" if ok else "发沿线拍未过")
        ),
        "lines": lines or ["（无输出）"],
        "table": {
            "headers": ["字节", "止位采样", "窗口低拍", "结论"],
            "rows": pole_rows
            or [["回路激励", "通过" if ok else "失败", "—", wave_parse.sim_banner()]],
        },
        "ok": ok,
    }


def rx_view() -> dict:
    ok = (RUNS / "sim.log").exists() and "TB_PASS" in (RUNS / "sim.log").read_text(
        encoding="utf-8", errors="replace"
    )
    # 收字成列与止位裁决同边：以止位样本的收字结果为准，止位页判过才认列
    cur = stop_policy.policy_name()
    log = (RUNS / f"stop_{cur}.log").read_text(encoding="utf-8", errors="replace") \
        if (RUNS / f"stop_{cur}.log").exists() else ""
    samples: list[list[str]] = []
    for ln in log.splitlines():
        if not ln.startswith("STOP_SAMPLE "):
            continue
        parts = ln.split()
        name = stop_policy.NAMES.get(parts[1], parts[1])
        accept = "accept=1" in ln
        samples.append([name, "入列" if accept else "未入列"])
    stop_ok = bool(stop_view().get("ok"))
    ok = ok and stop_ok
    return {
        "title": "收字成列",
        "summary": (
            f"接收字节列与期望对齐；止位口径“{stop_policy.policy_label()}”下，毛刺帧"
            f"{'可入列' if cur == 'loose' else '不得入列'}"
            if ok else "收字成列与止位口径尚未对齐"
        ),
        "lines": [
            "成列只展示可读字节与过否，不甩原始结构包。",
            f"止位样本入列情况随口径走：当前“{stop_policy.policy_label()}”。",
        ],
        "table": {
            "headers": ["止位样本", "是否入列"],
            "rows": samples or [["（尚未跑止位裁决）", "待跑"]],
        },
        "ok": ok,
    }


def stop_view() -> dict:
    """止位裁决页：四档毛刺 + 干净对照，按当前口径给收字结论。"""
    ok_stop, log = _run("run_stop.sh")
    policy = stop_policy.policy_name()
    table = stop_policy.sample_table()
    swap = stop_policy.swap_ok()
    clean = stop_policy.clean_green()
    accepts = stop_policy.glitch_accepts()
    # 当前口径下四档毛刺应当同一命运，且与口径相符
    want = policy == "loose"
    consistent = bool(accepts) and all(a == want for a in accepts)
    ok = ok_stop and clean and consistent
    return {
        "title": "止位裁决",
        "summary": f"当前口径：{stop_policy.policy_label()}"
        + ("，四档毛刺复现一致" if ok else "，样本尚未对齐"),
        "lines": [
            f"当前口径：{stop_policy.policy_label()}（{policy}）",
            "毛刺只落在止位窗口前段/后段，不碰止位采样拍，用来区分两档口径。",
            "干净对照两侧都必须绿灯；四档毛刺收字与否整套听口径。",
            *[ln for ln in log.splitlines() if ln.strip()][-6:],
        ],
        "table": {"headers": ["样本", "类别", "结果"], "rows": table},
        "ok": ok,
    }


def stop_swap_view() -> dict:
    """对拍页：换到对面口径后，四档毛刺的收字结论必须整套互换。"""
    ok_stop, _ = _run("run_stop.sh")
    swap = stop_policy.swap_ok()
    return {
        "title": "止位对拍",
        "summary": "两档口径下四档毛刺结论整套互换" if swap else "尚未形成整套互换",
        "lines": [
            f"当前口径：{stop_policy.policy_label()}",
            "同一批毛刺样本，换口径后有无收字必须整套翻转。",
        ],
        "table": {"headers": ["样本", "对面口径结果"], "rows": stop_policy.opposite_table()},
        "ok": ok_stop and swap,
    }


def edges_view() -> dict:
    ok_stop, _ = _run("run_stop.sh")
    policy = stop_policy.policy_name()
    accepts = stop_policy.glitch_accepts()
    want = policy == "loose"
    consistent = bool(accepts) and all(a == want for a in accepts)
    clean = stop_policy.clean_green()
    glitch_pass = "放行" if want else "拦下"
    rows = [
        ["起位", "拉低开帧"],
        ["数据位", "低位先出"],
        ["止位（干净）", "拉高收束，放行"],
        [f"止位（毛刺·{stop_policy.policy_label()}）", f"{glitch_pass}毛刺帧"],
    ]
    return {
        "title": "起止格位",
        "summary": f"起位拉低、止位按“{stop_policy.policy_label()}”裁决"
        if (ok_stop and consistent and clean)
        else "起止格位与收字成列尚未对齐",
        "lines": [
            "起位必须能在线上看到一段低电平。",
            f"当前止位口径：{stop_policy.policy_label()}；毛刺命运与此一致，与收字成列同边。",
            "起位、数据位对外表现不变；只有止位对毛刺的放行与否随口径走。",
        ],
        "table": {"headers": ["格位", "对外观感"], "rows": rows},
        "ok": bool(ok_stop and consistent and clean),
    }


def parity_view() -> dict:
    ok, log = _run("run_parity.sh")
    return {
        "title": "奇偶裁定",
        "summary": "奇偶夹具已跑通" if ok else "奇偶裁定未过",
        "lines": [ln for ln in log.splitlines() if ln.strip()][-10:] or ["（无输出）"],
        "table": {
            "headers": ["用例", "数据", "期望"],
            "rows": frame_table.parity_rows(),
        },
        "ok": ok,
    }


def baud_view() -> dict:
    ok, log = _run("run_baud.sh")
    return {
        "title": "节拍疏密",
        "summary": "节拍发生器吐沿正常" if ok else "节拍疏密未过",
        "lines": [ln for ln in log.splitlines() if ln.strip()][-8:] or ["（无输出）"],
        "ok": ok,
    }


def break_view() -> dict:
    ok, log = _run("run_break.sh")
    return {
        "title": "断流标记",
        "summary": "长拉低可记一记断流" if ok else "断流标记未过",
        "lines": [ln for ln in log.splitlines() if ln.strip()][-8:] or ["（无输出）"],
        "ok": ok,
    }


def loop_view() -> dict:
    return {
        "title": "回路对读",
        "summary": wave_parse.sim_banner(),
        "lines": [
            "发送线折回接收后，字节列必须对得上。",
            "对拍与发沿线拍、收字成列同边，缺一未完成。",
        ],
        "table": {"headers": ["序号", "夹具", "状态"], "rows": wave_parse.scenario_rows()},
        "ok": "已绿" in wave_parse.sim_banner(),
    }


def neighbor_view() -> dict:
    ok_n, log = _run("run_neighbor.sh")
    probe = dual_slot.probe_parallel()
    # 两槽并发止位会话日志：确认甲/乙读数各自独立
    slot_log = (RUNS / "neighbor_stop.log").read_text(
        encoding="utf-8", errors="replace"
    ) if (RUNS / "neighbor_stop.log").exists() else ""
    slots: dict[str, dict[str, str]] = {}
    for ln in slot_log.splitlines():
        if not ln.startswith("NEIGHBOR_SLOT "):
            continue
        rec: dict[str, str] = {}
        for tok in ln.split()[1:]:
            if "=" in tok:
                k, v = tok.split("=", 1)
                rec[k] = v
        side = "a" if "a_data" in rec else ("b" if "b_data" in rec else "?")
        slots[side] = rec
    a_slot, b_slot = slots.get("a", {}), slots.get("b", {})
    # 并发止位读数：两槽都收字、字节不相等、止位采样各自为高
    both_accept = a_slot.get("a_accept") == "1" and b_slot.get("b_accept") == "1"
    distinct = a_slot.get("a_data") != b_slot.get("b_data") and bool(a_slot) and bool(b_slot)
    clean_samp_ok = (
        a_slot.get("a_samp") == "1"
        and b_slot.get("b_samp") == "1"
        and a_slot.get("a_wlow") == "0"
        and b_slot.get("b_wlow") == "0"
    )
    probe_slots_ok = both_accept and distinct and clean_samp_ok
    ok = ok_n and probe["ok"] and probe_slots_ok
    return {
        "title": "邻线禁串",
        "summary": probe["note"] if ok else "邻线禁串未过",
        "lines": [
            f"甲槽私有读数：{' '.join(probe['a'])}",
            f"乙槽私有读数：{' '.join(probe['b'])}",
            f"甲槽并发止位：收字 {a_slot.get('a_data', '??')}，采样 {a_slot.get('a_samp', '?')}，"
            f"窗口低拍 {a_slot.get('a_wlow', '?')}",
            f"乙槽并发止位：收字 {b_slot.get('b_data', '??')}，采样 {b_slot.get('b_samp', '?')}，"
            f"窗口低拍 {b_slot.get('b_wlow', '?')}",
            "两槽并发读取，甲/乙止位读数各自独立，干净会话未被止位毛刺裁决串改。",
        ],
        "table": {
            "headers": ["项", "结果"],
            "rows": [
                ["双线旁路激励", "通过" if ok_n else "失败"],
                ["双线程私有读", "分开" if probe["ok"] else "串改"],
                ["并发止位读数", "各自独立" if probe_slots_ok else "串改/污染"],
            ],
        },
        "ok": ok,
    }


def run_synth() -> dict:
    ok, log = _run("run_synth.sh")
    status = synth_parse.synth_status()
    latch_hit = synth_parse.latch_hit(log) if log else status["latch_hit"]
    ok = ok and (not latch_hit) and ("SYNTH_PASS" in log)
    return {
        "title": "综合晾单",
        "summary": "未发现锁存器痕迹" if ok else "综合晾单未过",
        "lines": [ln for ln in log.splitlines() if ln.strip()][-10:] or status["lines"],
        "table": {
            "headers": ["项", "结果"],
            "rows": [
                ["综合脚本", "通过" if ok else "失败"],
                ["锁存器痕迹", "有" if latch_hit else "无"],
            ],
        },
        "ok": ok,
    }


def run_suite() -> dict:
    a = run_tx_wave()
    b = run_synth()
    c = neighbor_view()
    e = stop_view()
    g = edges_view()
    s = stop_swap_view()
    p = parity_view()

    # 止位口径一致性：收字成列（stop_view）与起止格位（edges_view）必须同边，
    # 奇偶裁定对毛刺帧的判灭/判绿也必须跟随同一口径。
    policy = stop_policy.policy_name()
    want_accept = policy == "loose"
    stop_samples = stop_policy.glitch_accepts()
    stop_consistent = bool(stop_samples) and all(x == want_accept for x in stop_samples)
    edges_consistent = bool(g.get("ok"))
    swap_ok = stop_policy.swap_ok()
    hooks_ok = stop_policy.hooks_ok()

    parity_log = (RUNS / "parity.log").read_text(encoding="utf-8", errors="replace") \
        if (RUNS / "parity.log").exists() else ""
    parity_glitch_accept = None
    for ln in parity_log.splitlines():
        if ln.startswith("PARITY_GLITCH "):
            for tok in ln.split():
                if tok.startswith("accept="):
                    parity_glitch_accept = tok.split("=", 1)[1] == "1"
    parity_consistent = parity_glitch_accept == want_accept

    lamps = [
        ("发沿线拍", bool(a.get("ok"))),
        ("综合晾单", bool(b.get("ok"))),
        ("邻线禁串", bool(c.get("ok"))),
        ("止位裁决", bool(e.get("ok"))),
        ("起止格位", edges_consistent),
        ("奇偶裁定", bool(p.get("ok")) and parity_consistent),
        ("止位对拍", bool(s.get("ok"))),
    ]
    # 双门：波形回路门（发沿线拍 + 止位裁决）与综合晾单门，缺一不合格
    wave_gate = bool(a.get("ok")) and bool(e.get("ok")) and stop_consistent and hooks_ok
    synth_gate = bool(b.get("ok")) and hooks_ok
    multi_page = edges_consistent and parity_consistent and swap_ok
    ok = wave_gate and synth_gate and bool(c.get("ok")) and multi_page
    return {
        "title": "通关并卷",
        "summary": (
            f"止位口径“{stop_policy.policy_label()}”贯穿多页，双门同时亮绿"
            if ok else "通关并卷未齐"
        ),
        "lines": [
            f"当前止位口径：{stop_policy.policy_label()}（{policy}）",
            f"波形回路门：{'亮' if wave_gate else '灭'}",
            f"综合晾单门：{'亮' if synth_gate else '灭'}",
            f"多页对拍：起止格位{'一致' if edges_consistent else '脱节'}、"
            f"奇偶{'同边' if parity_consistent else '脱节'}、"
            f"短/长毛刺{'整套互换' if swap_ok else '未成套'}",
            f"旁路钩：止位{'已接' if stop_policy.hooks_connected()[0] else '直通未接'}、"
            f"粘灯{'已接' if stop_policy.hooks_connected()[1] else '直通未接'}",
            "缺任一页或任一门则整笔未完成。",
        ],
        "table": {
            "headers": ["合取项", "结果"],
            "rows": [[name, "过" if v else "未过"] for name, v in lamps]
            + [["波形回路门", "亮" if wave_gate else "灭"],
               ["综合晾单门", "亮" if synth_gate else "灭"]],
        },
        "ok": ok,
    }


def guide_view() -> dict:
    return {
        "title": "入门说明",
        "summary": "串帧观测面使用约定",
        "lines": [
            "页面只展示中文摘要、表格与短备忘，不会弹出原始结构包。",
            "先看线册首页，再按需跑发沿线拍、止位裁决、奇偶裁定、节拍疏密、断流标记。",
            "止位裁决页可一键把口径切到对面：高电平才收束 ↔ 毛刺可过；"
            "四档毛刺的收字结论会整套互换，干净对照两侧恒绿。",
            "通关并卷要求多页同时过关；波形回路门与综合晾单门必须同时亮绿。",
            "菜单不用英文缩写或实验室速记词。",
        ],
        "ok": True,
    }
