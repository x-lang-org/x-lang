#!/usr/bin/env python3
"""Map the Zig 0.17.1 toolchain inventory onto verified X CLI counterparts.

``MAPPING`` is keyed by ``group/name`` from ``data/zig_inventory.json`` and
maps to ``(status, x_tokens, note)``.  Unlisted items default to a gap.
Covered entries only cite tokens registered in ``x_cli_catalog.CATALOG``;
non-goal entries always carry an explicit reason note.
"""

from __future__ import annotations

import pathlib
import sys

if __package__ in (None, ""):
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import common
import x_cli_catalog

_INVENTORY = common.load_inventory("zig")
_ITEMS = _INVENTORY["items"]
_CATALOG = x_cli_catalog.CATALOG


def _covered(x: str, note: str) -> tuple[str, str, str]:
    return ("covered", x, note)


def _ng(note: str) -> tuple[str, str, str]:
    return ("non_goal", "", note)


_OVERRIDES: dict[str, tuple[str, str, str]] = {
    # -- top-level commands ------------------------------------------------
    "zig/build-exe": _covered(
        "x build",
        "X 编译 X 源文件为可执行文件（经 C23 后端与外部 C 编译器）；Zig 的构建缓存/目标选项多数仍为缺口",
    ),
    "zig/build-obj": _covered(
        "x build -c",
        "调整：zig build-obj 从源码只生成目标文件而不链接；x build -c 先把 X 源码 lower 为 C23 再调用外部 C 编译器 -c 产出对象文件（不链接）",
    ),
    "zig/run": _covered("x run", "编译到临时可执行文件并运行，程序参数经 `--` 透传"),
    "zig/version": _covered("x version", "打印工具链版本；x --version/-V 为别名"),
    "zig/help": _covered("x help", "打印总帮助，对应 x help / x --help"),
    "zig/env": _covered(
        "x env",
        "调整：zig env 输出 Zig 路径/缓存与环境 zon；x env 输出 X 解析的 XROOT/XVERSION/XSTDLIB/XCACHE/XCC/XCFLAGS/XOS/XARCH/XTARGET",
    ),
    "zig/cc": _ng(
        "zig cc 是 drop-in C 编译器驱动，X 不是 C 编译器；X 构建时通过 X_CC 调用外部 C 编译器（默认即 zig cc）"
    ),
    "zig/c++": _ng("zig c++ 是 drop-in C++ 编译器驱动；X 不实现 C++，非目标"),
    "zig/dlltool": _ng("Zig 提供的 Windows dlltool 替代工具，属外部 binutils 生态，非 X 工具链目标"),
    "zig/ar": _ng("Zig 提供的 ar 替代工具，属外部 binutils 生态，非 X 工具链目标"),
    "zig/objcopy": _ng("Zig 提供的 objcopy 替代工具，属外部 binutils 生态，非 X 工具链目标"),
    "zig/objdump": _ng("Zig 提供的 objdump 替代工具，属外部 binutils 生态，非 X 工具链目标"),
    "zig/ranlib": _ng("Zig 提供的 ranlib 替代工具，属外部 binutils 生态，非 X 工具链目标"),
    "zig/lib": _ng("Zig 提供的 Windows lib.exe 替代工具，属外部 binutils 生态，非 X 工具链目标"),
    "zig/rc": _ng("Zig 提供的 Windows rc.exe 替代工具，属外部资源编译工具，非 X 工具链目标"),
    "zig/translate-c": _ng("C 到 Zig 源码翻译器，属于 Zig 生态迁移工具，非 X 工具链目标"),
    "zig/reduce": _ng("Zig 编译器 bug 报告最小化工具，针对 Zig 编译器开发流程，非 X 工具链目标"),
    "zig/zen": _ng("打印 Zig 官方格言，属 Zig 文化命令，非 X 工具链目标"),
    "zig/std": _ng("在浏览器打开 Zig 标准库文档，属 Zig 文档浏览器集成，非 X 工具链目标"),
    "zig/fetch": _ng("从网络拉取包并写入 build.zig.zon 依赖，属网络包管理器生态；X 零第三方依赖、不做网络获取"),
    "zig/libc": _ng("打印 Zig 捆绑的 libc 头文件/glibc 版本信息；X 不捆绑 libc，非目标"),
    "zig/fmt": _covered(
        "x fmt",
        "调整：zig fmt 格式化 .zig 源码；x fmt 以规范风格格式化 .x 源码（保留注释、幂等）",
    ),
    "zig/ast-check": _covered(
        "x check",
        "调整：zig ast-check 只检查语法树；x check 运行完整前端（parse+loader+interface+lower）且不调用 C 编译器",
    ),
    "zig/init": _covered(
        "x init",
        "调整：zig init 生成 build.zig 与 src/main.zig；x init 在目录中生成最小 main.x（暂无 x.mod/build 脚本）",
    ),
    "zig/test": _covered(
        "x test",
        "调整：zig test 编译并运行文件内 test 块；x test 发现并编译运行 *_test.x（比较 .out 与退出码）",
    ),
    # -- general options ---------------------------------------------------
    "zig/-h": _covered("x -h", "-h/--help 打印帮助，对应 x -h / x --help"),
    # -- per-command options -----------------------------------------------
    "zig build-exe/-h": _covered("x build -h", "打印 build-exe 帮助，对应 x build -h/--help"),
    "zig build-exe/-O": _covered(
        "x build -O",
        "调整：Zig 的 -O [Debug|ReleaseSafe|ReleaseFast|ReleaseSmall] 与 X 的 -O <0|1|2|3|s> 语义不同，均为优化级别选择",
    ),
    "zig build-exe/-target": _covered(
        "x build --target",
        "调整：X 仅支持 host 与列出的 5 个三元组（<arch>-<os>-<abi> 形式不同）；不支持任意 Zig target 语法",
    ),
    "zig build-exe/-femit-bin[=path]": _covered(
        "x build -o",
        "输出机器码路径对应 x build -o output（调整：X 由外部 C 编译器生成最终可执行文件）",
    ),
    "zig build-obj/-femit-bin[=path]": _covered(
        "x build -c / x build -o",
        "调整：zig build-obj -femit-bin=path 指定目标文件输出路径；x build -c 经外部 C 编译器只编译为对象文件（不链接），-o <path> 指定输出文件或目录",
    ),
    "zig build-lib/-isystem": _covered(
        "x build -isystem",
        "调整：Zig -isystem [dir] 添加 SYSTEM 头搜索目录；x build -isystem <dir> 校验目录存在后向外部 C 编译器透传（X 不单独构建库，-I 仍是 X 模块搜索路径）",
    ),
    "zig build-exe/-isystem": _covered(
        "x build -isystem",
        "调整：Zig -isystem [dir] 添加 SYSTEM 头搜索目录；x build -isystem <dir> 校验目录存在后向外部 C 编译器透传（-I 仍是 X 模块搜索路径）",
    ),
    "zig build-obj/-isystem": _covered(
        "x build -isystem",
        "调整：Zig -isystem [dir] 添加 SYSTEM 头搜索目录；x build -isystem <dir> 校验目录存在后向外部 C 编译器透传（生成 C 编译时生效）",
    ),
    "zig run/-isystem": _covered(
        "x run -isystem",
        "调整：Zig -isystem [dir] 添加 SYSTEM 头搜索目录；x run -isystem <dir> 校验目录存在后向外部 C 编译器透传",
    ),
    "zig build-exe/-L[d]": _covered(
        "x build -L",
        "调整：Zig -L[d] 添加库搜索路径；x build -L <dir> 校验目录存在后向外部 C 编译器转发 -L <dir>（置于 -o 之后与默认链接库之前；X 不做 Zig 库解析）",
    ),
    "zig build-lib/-L[d]": _covered(
        "x build -L",
        "调整：Zig -L[d] 添加库搜索路径；x build -L <dir> 校验目录存在后向外部 C 编译器转发 -L <dir>（X 不单独链接库）",
    ),
    "zig build-obj/-L[d]": _covered(
        "x build -L",
        "调整：Zig -L[d] 添加库搜索路径；x build -L <dir> 校验目录存在后向外部 C 编译器转发 -L <dir>（X 在 -c 模式同样转发链接选项）",
    ),
    "zig run/-L[d]": _covered(
        "x run -L",
        "调整：Zig -L[d] 添加库搜索路径；x run -L <dir> 校验目录存在后向外部 C 编译器转发 -L <dir>",
    ),
    "zig build-lib/-O": _covered(
        "x build -O",
        "调整：Zig 的 -O [Debug|ReleaseSafe|ReleaseFast|ReleaseSmall] 与 X 的 -O <0|1|2|3|s> 语义不同，均为优化级别选择（X 不单独构建库）",
    ),
    "zig build-obj/-O": _covered(
        "x build -O",
        "调整：Zig 的 -O [Debug|ReleaseSafe|ReleaseFast|ReleaseSmall] 与 X 的 -O <0|1|2|3|s> 语义不同，均为优化级别选择",
    ),
    "zig build-lib/-target": _covered(
        "x build --target",
        "调整：X 仅支持 host 与列出的 5 个三元组（<arch>-<os>-<abi> 形式不同）；不支持任意 Zig target 语法（X 不单独构建库）",
    ),
    "zig build-obj/-target": _covered(
        "x build --target",
        "调整：X 仅支持 host 与列出的 5 个三元组（<arch>-<os>-<abi> 形式不同）；不支持任意 Zig target 语法",
    ),
    "zig build-exe/-femit-asm[=path]": _covered(
        "x build -S",
        "调整：Zig -femit-asm 产出 .s 汇编（可与可执行产物并存）；x build -S 让外部 C 编译器把生成的 C23 编译为 .s 汇编（不链接）",
    ),
    "zig build-lib/-femit-asm[=path]": _covered(
        "x build -S",
        "调整：Zig -femit-asm 产出 .s 汇编；x build -S 经外部 C 编译器把生成的 C23 编译为 .s 汇编（X 不单独构建库）",
    ),
    "zig build-obj/-femit-asm[=path]": _covered(
        "x build -S",
        "调整：Zig -femit-asm 产出 .s 汇编；x build -S 经外部 C 编译器把生成的 C23 编译为 .s 汇编",
    ),
    "zig build-exe/--verbose-cc": _covered(
        "x build -x",
        "调整：Zig 显示 C 编译器调用；x build -x 在执行前打印 C 编译器命令行",
    ),
    "zig build-exe/--verbose-link": _covered(
        "x build -x",
        "调整：Zig 显示链接器调用；x build -x 打印的 C 编译器命令行包含链接步骤",
    ),
    "zig build-lib/--verbose-cc": _covered(
        "x build -x",
        "调整：Zig 显示 C 编译器调用；x build -x 在执行前打印 C 编译器命令行",
    ),
    "zig build-lib/--verbose-link": _covered(
        "x build -x",
        "调整：Zig 显示链接器调用；x build -x 打印的 C 编译器命令行包含链接步骤",
    ),
    "zig build-obj/--verbose-cc": _covered(
        "x build -x",
        "调整：Zig 显示 C 编译器调用；x build -x 打印 C 编译器命令行（编译对象时可与 -c 同用）",
    ),
    "zig run/-h": _covered("x run -h", "打印 run 帮助，对应 x run -h/--help"),
    "zig run/-O": _covered(
        "x run -O",
        "调整：Zig -O [mode] 与 X -O <0|1|2|3|s> 均为优化级别选择",
    ),
    "zig build/-h": _covered("x build -h", "打印 build 帮助，对应 x build -h/--help（调整：Zig build 需 build.zig）"),
    "zig init/-h": _covered("x init -h", "打印 init 帮助，对应 x init -h/--help"),
    "zig fmt/--ast-check": _covered("x fmt --ast-check", "仅做解析检查，不输出格式化结果"),
    "zig fmt/--check": _covered("x fmt --check", "检查格式是否有差异（有差异退出 1）"),
    "zig fmt/--color": _covered(
        "x --color",
        "调整：zig fmt --color [auto|off|on] 对应 x 全局 --color=auto|always|never（off≈never, on≈always）",
    ),
    "zig fmt/--stdin": _covered("x fmt", "调整：zig fmt --stdin 从标准输入读取；x fmt 无文件参数时默认读取 stdin 写到 stdout"),
    "zig fmt/--zon": _ng("格式化 build.zig.zon 清单；X 不使用 ZON 清单格式，非目标"),
    "zig fmt/-h": _covered("x fmt -h", "打印 fmt 帮助，对应 x fmt -h/--help"),
    "zig test/-h": _covered("x test -h", "打印 test 帮助，对应 x test -h/--help"),
    "zig build/--verbose": _covered(
        "x build -x",
        "调整：zig build --verbose 在执行前打印构建命令；x build -x 在执行前打印 C 编译器命令行",
    ),
    "zig build/--color": _covered(
        "x --color",
        "调整：zig build --color [auto|off|on] 对应 x 全局 --color=auto|always|never",
    ),
    "zig build-exe/--color": _covered(
        "x --color",
        "调整：zig build-exe --color [auto|off|on] 对应 x 全局 --color=auto|always|never",
    ),
    "zig run/--verbose-cc": _covered(
        "x run -x",
        "调整：Zig 显示 C 编译器调用；x run -x 在编译前打印 C 编译器命令行（随后运行程序）",
    ),
    "zig run/--verbose-link": _covered(
        "x run -x",
        "调整：Zig 显示链接器调用；x run -x 打印的 C 编译器命令行包含链接步骤",
    ),
    "zig test/--verbose-cc": _covered(
        "x test -v",
        "调整：Zig 显示 C 编译器调用；x test -v 打印 compile <file>: <C 编译器命令行> 与运行信息",
    ),
    "zig test/--verbose-link": _covered(
        "x test -v",
        "调整：Zig 显示链接器调用；x test -v 打印的编译命令行包含链接步骤",
    ),
    "zig run/--color": _covered(
        "x --color",
        "调整：zig run --color [auto|off|on] 对应 x 全局 --color=auto|always|never",
    ),
    "zig test/--color": _covered(
        "x --color",
        "调整：zig test --color [auto|off|on] 对应 x 全局 --color=auto|always|never",
    ),
    # -- environment variables --------------------------------------------
    "zig env/CC": _covered(
        "env X_CC",
        "C 编译器命令：调整：Zig 的 CC 环境变量与 X 的 X_CC 都指定构建使用的 C 编译器",
    ),
    "zig env/ZIG_GLOBAL_CACHE_DIR": _covered(
        "env X_CACHE",
        "调整：Zig 全局缓存目录环境变量与 X 的 X_CACHE/XCACHE 缓存目录概念对应（位置/布局不同）",
    ),
}

# Non-goal command groups: their option rows inherit the command's reason.
_NON_GOAL_GROUPS: dict[str, str] = {
    "zig cc": "属于非目标命令 `zig cc`（drop-in C 编译器驱动）",
    "zig c++": "属于非目标命令 `zig c++`（drop-in C++ 编译器驱动）",
    "zig dlltool": "属于非目标命令 `zig dlltool`（binutils 替代工具）",
    "zig lib": "属于非目标命令 `zig lib`（binutils 替代工具）",
    "zig rc": "属于非目标命令 `zig rc`（Windows 资源编译替代工具）",
    "zig translate-c": "属于非目标命令 `zig translate-c`（C 到 Zig 翻译器）",
    "zig reduce": "属于非目标命令 `zig reduce`（Zig 编译器缺陷最小化工具）",
    "zig std": "属于非目标命令 `zig std`（浏览器文档）",
    "zig zen": "属于非目标命令 `zig zen`（格言输出）",
    "zig objcopy": "Zig 提供的 objcopy 替代工具，属外部 binutils 生态，非 X 工具链目标",
    "zig objdump": "Zig 提供的 objdump 替代工具，属外部 binutils 生态，非 X 工具链目标",
    "zig ar": "Zig 提供的 ar 替代工具，属外部 binutils 生态，非 X 工具链目标",
    "zig ranlib": "Zig 提供的 ranlib 替代工具，属外部 binutils 生态，非 X 工具链目标",
}


# Zig-implementation-specific backend options that are non-goals for X:
# X emits C23 and delegates to an external C compiler, so it has no LLVM
# backend switch or LLVM IR/BC artifacts and no Zig-internal IR (AIR /
# InternPool) debug dumps.  Kept intentionally narrow; other Zig emission
# controls such as -fno-emit-bin stay gaps.
_LLVM_BACKEND_OPTIONS = frozenset(
    {
        "-fllvm",
        "-fno-llvm",
        "-femit-llvm-ir[=path]",
        "-femit-llvm-bc[=path]",
    }
)
_COMPILER_INTERNAL_DEBUG_OPTIONS = frozenset(
    {
        "--verbose-air",
        "--verbose-generic-instances",
        "--verbose-intern-pool",
        "--verbose-llvm-ir",
    }
)
_LLVM_BACKEND_NOTE = (
    "Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，"
    "不选择 LLVM 后端也不产出 LLVM IR/BC，非目标"
)
_INTERNAL_DEBUG_NOTE = (
    "Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标"
)


def _build_mapping() -> dict[str, tuple[str, str, str]]:
    keys = [common.item_key(item) for item in _ITEMS]
    if len(set(keys)) != len(keys):
        raise SystemExit("zig inventory has duplicate group/name keys")
    known = set(keys)
    for key, entry in _OVERRIDES.items():
        if key not in known:
            raise SystemExit(f"map_zig override not in inventory: {key}")
        status, x, note = entry
        if status == "covered":
            alts = common.x_alternatives(x)
            if not alts:
                raise SystemExit(f"covered item {key} has no X counterpart")
            for alt in alts:
                if alt not in _CATALOG:
                    raise SystemExit(f"covered item {key} uses unknown X token {alt!r}")
            if not note.strip():
                raise SystemExit(f"covered item {key} lacks a note")
        if status == "non_goal" and not note.strip():
            raise SystemExit(f"non_goal item {key} lacks a reason")
    mapping: dict[str, tuple[str, str, str]] = {}
    for item in _ITEMS:
        key = common.item_key(item)
        if key in _OVERRIDES:
            mapping[key] = _OVERRIDES[key]
        elif item["group"] in _NON_GOAL_GROUPS:
            mapping[key] = ("non_goal", "", _NON_GOAL_GROUPS[item["group"]])
        elif item["name"] in _LLVM_BACKEND_OPTIONS:
            mapping[key] = ("non_goal", "", _LLVM_BACKEND_NOTE)
        elif item["name"] in _COMPILER_INTERNAL_DEBUG_OPTIONS:
            mapping[key] = ("non_goal", "", _INTERNAL_DEBUG_NOTE)
        else:
            mapping[key] = ("gap", "", "")
    return mapping


MAPPING: dict[str, tuple[str, str, str]] = _build_mapping()
