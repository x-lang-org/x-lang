#!/usr/bin/env python3
"""Render the X toolchain coverage tables and README from inventories + maps.

Usage:
    python -I compiler/tools/toolchain_coverage/gen_tables.py

Outputs (all UTF-8 without BOM, LF, trailing newline):
  doc/toolchain-coverage/{c,go,zig,rust}.md
  doc/toolchain-coverage/x-cli.md
  doc/toolchain-coverage/README.md
"""

from __future__ import annotations

import sys

if __package__ in (None, ""):
    import pathlib

    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import common
import core_loop_audit
import x_cli_catalog

LANGS = ("c", "go", "zig", "rust")

TITLES = {
    "c": "C（clang 22 驱动 + binutils 伴随工具）",
    "go": "Go 1.27.5 工具链",
    "zig": "Zig 0.17.1 工具链",
    "rust": "Rust 1.99.1 工具链（rustc/cargo/rustfmt/clippy/rustdoc）",
}


def sorted_items(items):
    return sorted(items, key=lambda it: (it["group"].casefold(), it["group"], it["name"].casefold(), it["name"]))


def collect(lang: str):
    inv = common.load_inventory(lang)
    mapping = common.load_mapping(lang)
    rows = []
    for item in sorted_items(inv["items"]):
        key = common.item_key(item)
        entry = common.normalize_entry(mapping.get(key), key)
        rows.append((item, entry))
    total = len(rows)
    counts = {s: 0 for s in common.STATUS_ORDER}
    for _item, entry in rows:
        counts[entry["status"]] += 1
    return inv, rows, total, counts


def render_lang(lang: str) -> str:
    inv, rows, total, counts = collect(lang)
    display = inv.get("baseline", {}).get("display", lang)
    by_kind: dict[str, dict[str, int]] = {}
    by_group: dict[str, dict[str, int]] = {}
    for item, entry in rows:
        for bucket, key in ((by_kind, item["kind"]), (by_group, item["group"])):
            slot = bucket.setdefault(key, {"total": 0, "covered": 0, "gap": 0, "non_goal": 0})
            slot["total"] += 1
            slot[entry["status"]] += 1
    feasible = counts["covered"] + counts["gap"]
    pct = (100.0 * counts["covered"] / feasible) if feasible else 100.0
    lines: list[str] = []
    lines.append(f"# X 工具链逐项对应表：{TITLES[lang]}")
    lines.append("")
    lines.append(
        f"> 审计日期：{common.AUDIT_DATE} · 基线：{common.clean(display)} · "
        f"由 `compiler/tools/toolchain_coverage/gen_tables.py` 从 `data/{lang}_inventory.json` "
        f"与 `map_{lang}.py` 生成；请勿手工编辑。"
    )
    lines.append("")
    lines.append(f"- 来源项总数：**{total}**")
    lines.append(f"- 有 X 对应（✅）：**{counts['covered']}**")
    lines.append(f"- 未覆盖缺口（☐）：**{counts['gap']}**")
    lines.append(f"- 非目标/不适用（—）：**{counts['non_goal']}**")
    lines.append(
        f"- 覆盖率（✅/(✅+☐)，不含非目标）：**{pct:.2f}%**（{counts['covered']}/{feasible}）"
    )
    lines.append("")
    lines.append(
        "状态口径：**✅** 表示 X 工具链已有经 `x_cli_catalog.py` 登记并由 "
        "`compiler/tests/toolchain_cli/run.py` 或 stage1 parity 验证的对应；**☐** 为尚未实现/未核对的缺口；"
        "**—** 为非目标或不适用（说明列逐条给出理由，不计入覆盖率分母）。"
    )
    lines.append("")
    lines.append("## 统计")
    lines.append("")
    lines.append("| 类别 | 总数 | ✅ | ☐ | — |")
    lines.append("| --- | ---: | ---: | ---: | ---: |")
    lines.append(
        f"| 总计 | {total} | {counts['covered']} | {counts['gap']} | {counts['non_goal']} |"
    )
    lines.append("")
    lines.append("### 按类型")
    lines.append("")
    lines.append("| 类型 | 总数 | ✅ | ☐ | — |")
    lines.append("| --- | ---: | ---: | ---: | ---: |")
    for kind in ("command", "option", "env", "manifest", "topic"):
        if kind not in by_kind:
            continue
        slot = by_kind[kind]
        lines.append(
            f"| {common.KINDS[kind]} (`{kind}`) | {slot['total']} | {slot['covered']} | {slot['gap']} | {slot['non_goal']} |"
        )
    lines.append("")
    lines.append("### 分组分布")
    lines.append("")
    lines.append("| 分组 | 总数 | ✅ | ☐ | — |")
    lines.append("| --- | ---: | ---: | ---: | ---: |")
    for group in sorted(by_group, key=lambda g: (g.casefold(), g)):
        slot = by_group[group]
        lines.append(
            f"| {common.code(group)} | {slot['total']} | {slot['covered']} | {slot['gap']} | {slot['non_goal']} |"
        )
    lines.append("")
    lines.append(f"## 完整项表（{total} 行）")
    lines.append("")
    lines.append("| 状态 | 分组 | 来源项 | 类型 | X 对应 | 说明 |")
    lines.append("| --- | --- | --- | --- | --- | --- |")
    for item, entry in rows:
        mark = common.STATUS_MARK[entry["status"]]
        x_cell = common.code(entry["x"]) if entry["x"] else "—"
        note = entry["note"]
        lines.append(
            "| {} | {} | {} | {} | {} | {} |".format(
                mark,
                common.code(item["group"]),
                common.code(item["name"]),
                common.KINDS[item["kind"]],
                x_cell,
                common.esc(note) if note else "",
            )
        )
    lines.append("")
    return "\n".join(lines)


def render_cli_catalog() -> str:
    lines = [
        "# X CLI 目录（工具链审计基线）",
        "",
        f"> 审计日期：{common.AUDIT_DATE} · 由 `compiler/tools/toolchain_coverage/gen_tables.py` 从 "
        "`x_cli_catalog.py` 生成；`CATALOG` 中的每个 token 都有实现与测试对应，"
        "四张工具链表中的 ✅ 对应项必须引用这里的 token。",
        "",
        "| 类别 | 条目 | 说明 |",
        "| --- | --- | --- |",
    ]
    kind_zh = {"x": "X CLI", "env": "环境变量", "manifest": "清单"}
    for token in sorted(x_cli_catalog.CATALOG, key=lambda t: (t.split(" ", 1)[0], t)):
        prefix = token.split(" ", 1)[0]
        if prefix not in kind_zh:
            continue
        lines.append(
            f"| {kind_zh[prefix]} | {common.code(token)} | {common.esc(x_cli_catalog.CATALOG[token])} |"
        )
    lines.append("")
    return "\n".join(lines)


def core_loop_rows() -> list[str]:
    rows: list[str] = []
    for lang in LANGS:
        r = core_loop_audit.audit(lang)
        rows.append(
            f"| {lang} | {r['total']} | {r['covered']} | {r['gap']} | {r['non_goal']} | {r['pct']:.2f}% |"
        )
    return rows


def render_readme(summaries: dict[str, dict]) -> str:
    lines = [
        "# X 工具链覆盖对齐（C / Go / Zig / Rust）",
        "",
        f"> 审计日期：{common.AUDIT_DATE} · 沿用标准库逐项 API 表的老办法："
        "真实工具帮助输出 → inventory JSON → 映射 → 生成表 → verify 脚本锁定计数。",
        "",
        "## 基线",
        "",
        "| 来源 | 基线 | 完整表 | 来源项 | ✅ | ☐ | — | 覆盖率（不含 —） |",
        "| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |",
    ]
    for lang in LANGS:
        s = summaries[lang]
        lines.append(
            "| {} | {} | [{}]({}.md) | {} | {} | {} | {} | {:.2f}% |".format(
                {"c": "C", "go": "Go", "zig": "Zig", "rust": "Rust"}[lang],
                common.esc(s["display"]),
                lang,
                lang,
                s["total"],
                s["covered"],
                s["gap"],
                s["non_goal"],
                s["pct"],
            )
        )
    lines += [
        "",
        "- X 侧目录：[x-cli.md](x-cli.md)（命令、选项、环境变量、清单）。",
        "- 能力矩阵（按领域定性归类）：[../x-toolchain-coverage.md](../x-toolchain-coverage.md)。",
        "",
        "## 口径",
        "",
        "- **✅**：X 工具链已有经核对的对应（`x_cli_catalog.py` 中登记的 token），且由 "
        "`compiler/tests/toolchain_cli/run.py` 或 stage1 parity 测试验证；不能核对的一律不打勾。",
        "- **☐**：尚未实现或尚未核对的缺口，保留在表中不删除。",
        "- **—**：非目标或不适用（如目录/发布服务、其它语言生态专属功能），必须在说明列给出理由，"
        "不计入覆盖率分母。",
        "- 一行对应一个逻辑条目（命令 / 选项 / 环境变量 / 清单 / 帮助主题）；别名合并为同一行并在"
        "语法列保留全部拼写。清单来自本机基线工具的真实帮助输出，脚本在 `compiler/tools/toolchain_coverage/`，"
        "数据在 `data/*_inventory.json`。",
        "- 实现落点：stage0 OCaml `compiler/bin/x.ml` 先行，`compiler/stage1/src/stage1_main.x` / "
        "`stage1_driver.x` 镜像；Round 3 新增 `x cc`/`x ar`/`x nm`/`x objdump`/`x strip`/`x go`/`x zig`/`x cargo`/`x rustc`/`x rustfmt`/`x clippy`/`x rustdoc` 与 `x diff-opt`、"
        "`--pipeline`/`--facts`/`--cache`/`--native`/`--legacy-c`/`--emit-llvm`/`--jit`/`--interp`/`--gc`，并在纯 X stage1（`stage1_toolchain_*.x`、`stage1_cli_hooks.x`）逐项镜像；"
        "stage1 已镜像全部 stage0 CLI 命令与选项"
        "（`help`/`version`/`env`/`check`/`emit-c`/`xir`/`build`/`run`/`test`/`list`/`clean`/`init`/`new`/`mod`/`work`/`bench`/`profile`/`vet`/`doc`/`fmt`，"
        "含 `-C`、`x vet -C`、两批 C 编译器透传选项、`x test` 全部选项（含 `-outputdir`）与顶层/内联汇编）；"
        "`bootstrap_check.py` 通过 + stage0/stage1 差分抽检（`fmt` 在 xfmt 32/32、差分 57/57 下验证；"
        "3 个依赖顶层 `asm` 的 stdlib 测试在 stage1 下复测通过且 emit-c 与 stage0 逐字节一致；"
        "完整 stage1 `test/stdlib` 已通过 **434/434**（2026-12-24，最新 stage1 构建 exe 5,156,864 字节，约 60 分钟；此前 431/434 的 3 项顶层 `asm` 限制已修复），其余限制见 stage1 README）。",
        "",
        "## 核心闭环口径（Round 3）",
        "",
        "- 实测（`python -I compiler/tools/toolchain_coverage/core_loop_audit.py`，固定核心子命令 + 高频选项集合，使用与四张表相同的映射与 `x_cli_catalog.py` 目录）：",
        "",
        "| 语言 | 核心项 | ✅ 覆盖 | ☐ 缺口 | — 非目标 | 核心闭环覆盖率 |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
        *core_loop_rows(),
        "",
        "- 用户拍板口径：**核心子命令 / 高频选项 100% 覆盖** 指每个语言的日常开发闭环——"
        "构建、运行、测试、格式化、检查、文档、模块/清单、清理、初始化——在纯 X 工具链（`x cc`/`x ar`/`x nm`/`x objdump`/`x strip`、`x go`、`x zig`、"
        "`x cargo`/`x rustc`/`x rustfmt`/`x clippy`/`x rustdoc`）中有真实实现（原生或参数校验后转发宿主工具），逐项表用对应 token 打 ✅；"
        "冷门、平台专有（Darwin/WebAssembly/GPU）、上游内部调试（LLVM/AIR/InternPool）与 registry/发布生态选项按核心闭环口径标 `—` 并在说明列给出理由。",
        "- 本机可用的宿主基线工具（Go 1.27.5、Zig 0.17.1、Rust 1.99.1 的 rustc/cargo/rustfmt/clippy/rustdoc、`zig cc`）在 Round 3 被 `x go`/`x zig`/`x cargo` 等驱动"
        "转发使用；X 自身仍是纯 X 实现（stage0 OCaml + stage1 纯 X 镜像），不依赖外部 Go/Zig/Rust 编译器来构建 X。",
        "- 覆盖计数会随映射规则变化；任何 ✅ 都必须对应 `x_cli_catalog.py` 的 token 与 `compiler/tests/toolchain_cli/run.py` Wave 10 测试（86 项，含 `hooks/backend_gc_pipeline`、"
        "`diff_opt/compare`、`toolchain/help_topics`、`toolchain/c_cc_ar_nm_objdump_strip`、`toolchain/go`、`toolchain/zig`、`toolchain/rust_cargo`）。",
        "- C 侧 `clang` 行仍保留 959 个 ☐：这些是 X 不生成也不接受的 C 编译器/codegen/诊断/架构开关（例如 569 个 `-f*`、228 个 `-m*`、25 个 `-g*`），"
        "core-loop 的 C 驱动能力由 `x cc` 覆盖（`-c`/`-S`/`-E`/`-o`/`-O*`/`-g*`/`-I`/`-D`/`-U`/`-L`/`-l`/`-W*`/`-std=`/`--target`/`-x` 与透传开关）；"
        "全量 clang 选项不虚勾。",
        "",
        "## 复现与验证",
        "",
        "```bash",
        "python -I compiler/tools/toolchain_coverage/run_all.py",
        "python -I compiler/tests/toolchain_cli/run.py",
        "python -I compiler/tests/run_all.py",
        "python -I compiler/tools/stage0_verify.py --quick",
        "python -I compiler/stage1/tools/bootstrap_check.py",
        "```",
        "",
        "基线提取边界（如实记录）：",
        "",
        "- C 没有 ISO 标准工具链；本文以本机 `zig cc` 内嵌的 clang 22.1.8 驱动 + msys64 ucrt64 的 "
        "`ar/ranlib/nm/objdump/strip` 为准，gcc 专属项不在基线内。",
        "- Rust 基线不含 `rustup`（工具链管理器，非目标）。",
        "- 各来源的解析限制见对应 `data/<lang>_inventory.json` 的 `baseline.notes`。",
        "",
    ]
    return "\n".join(lines)


def main() -> int:
    summaries = {}
    for lang in LANGS:
        inv, _rows, total, counts = collect(lang)
        feasible = counts["covered"] + counts["gap"]
        pct = (100.0 * counts["covered"] / feasible) if feasible else 100.0
        summaries[lang] = {
            "display": inv.get("baseline", {}).get("display", lang),
            "total": total,
            **counts,
            "pct": pct,
        }
        common.write_text(common.OUT / f"{lang}.md", render_lang(lang))
        print(f"wrote doc/toolchain-coverage/{lang}.md ({total} items)")
    common.write_text(common.OUT / "x-cli.md", render_cli_catalog())
    print(f"wrote doc/toolchain-coverage/x-cli.md ({len(x_cli_catalog.CATALOG)} tokens)")
    common.write_text(common.OUT / "README.md", render_readme(summaries))
    print("wrote doc/toolchain-coverage/README.md")
    return 0


if __name__ == "__main__":
    sys.exit(main())
