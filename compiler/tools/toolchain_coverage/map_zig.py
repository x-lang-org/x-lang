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
    "zig/cc": _covered(
        "x zig cc",
        "调整：x zig cc 校验参数后转发宿主 zig cc（X 自身的 C 驱动为 x cc）",
    ),
    "zig/c++": _ng("zig c++ 是 drop-in C++ 编译器驱动；X 不实现 C++，非目标"),
    "zig/dlltool": _ng("Zig 提供的 Windows dlltool 替代工具，属外部 binutils 生态，非 X 工具链目标"),
    "zig/ar": _covered(
        "x zig ar",
        "调整：x zig ar 转发宿主 zig ar（X 原生归档器为 x ar）",
    ),
    "zig/objcopy": _covered(
        "x zig objcopy",
        "调整：x zig objcopy 转发宿主 zig objcopy（X 原生对象裁剪为 x strip）",
    ),
    "zig/objdump": _covered(
        "x zig objdump",
        "调整：x zig objdump 转发宿主 zig objdump（X 原生对象检查为 x objdump）",
    ),
    "zig/ranlib": _covered(
        "x zig ranlib",
        "调整：x zig ranlib 转发宿主 zig ranlib（X 原生归档索引为 x ar s）",
    ),
    "zig/lib": _ng("Zig 提供的 Windows lib.exe 替代工具，属外部 binutils 生态，非 X 工具链目标"),
    "zig/rc": _ng("Zig 提供的 Windows rc.exe 替代工具，属外部资源编译工具，非 X 工具链目标"),
    "zig/translate-c": _covered(
        "x zig translate-c",
        "调整：x zig translate-c 转发宿主 zig translate-c（C 到 Zig 迁移工具，非 X 语言目标）",
    ),
    "zig/reduce": _ng("Zig 编译器 bug 报告最小化工具，针对 Zig 编译器开发流程，非 X 工具链目标"),
    "zig/zen": _covered("x zig zen", "调整：x zig zen 原生打印 Zig 格言（兼容命令）"),
    "zig/std": _ng("在浏览器打开 Zig 标准库文档，属 Zig 文档浏览器集成，非 X 工具链目标"),
    "zig/fetch": _ng("从网络拉取包并写入 build.zig.zon 依赖，属网络包管理器生态；X 零第三方依赖、不做网络获取"),
    "zig/libc": _ng("打印 Zig 捆绑的 libc 头文件/glibc 版本信息；X 不捆绑 libc，非目标"),
    "zig/build": _covered(
        "x zig build",
        "调整：x zig build 要求 build.zig 存在后转发宿主 zig build（X 自身构建为 x build）",
    ),
    "zig/build-lib": _covered(
        "x zig build-lib",
        "调整：x zig build-lib 转发宿主 zig build-lib（X 不单独构建库，可用 x build -c 产出对象）",
    ),
    "zig/targets": _covered(
        "x zig targets",
        "调整：x zig targets 原生列出支持的架构/OS/ABI（--json 输出 JSON 对象）",
    ),
    "zig/test-obj": _covered(
        "x zig test-obj",
        "调整：x zig test-obj 转发宿主 zig test-obj（构建测试对象不链接）",
    ),
    "zig/cache-cat": _ng("Zig 内部缓存文件查看器（cache-cat），针对 Zig 缓存布局，非 X 工具链目标"),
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
    # ---- Wave 10: x zig init -m and zig env driver (host `zig env` output) --
    "zig init/-m": _covered(
        "x zig init",
        "调整：zig init -m/--minimal 只写 src/main.zig（不写 build.zig/build.zig.zon）；x zig init -m/--minimal 同样只写 src/main.zig",
    ),
    # zig env is implemented by forwarding to the host `zig env` (native
    # fallback when zig is absent), so the environment entries it reports are
    # covered by `x zig env` as a passthrough group; the variables that have
    # direct X equivalents are mapped to their env tokens instead.
    "zig env/ZIG_LIB_DIR": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_LIB_DIR 等条目由宿主 zig 输出）"),
    "zig env/ZIG_LOCAL_CACHE_DIR": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_LOCAL_CACHE_DIR 由宿主 zig 输出）"),
    "zig env/ZIG_LOCAL_PKG_DIR": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_LOCAL_PKG_DIR 由宿主 zig 输出）"),
    "zig env/ZIG_LIBC": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_LIBC 由宿主 zig 输出）"),
    "zig env/ZIG_VERBOSE_CC": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_VERBOSE_CC 由宿主 zig 输出）"),
    "zig env/ZIG_VERBOSE_CMD": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_VERBOSE_CMD 由宿主 zig 输出）"),
    "zig env/ZIG_VERBOSE_LINK": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_VERBOSE_LINK 由宿主 zig 输出）"),
    "zig env/ZIG_DEBUG_CMD": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_DEBUG_CMD 由宿主 zig 输出）"),
    "zig env/ZIG_BUILD_ERROR_STYLE": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_BUILD_ERROR_STYLE 由宿主 zig 输出）"),
    "zig env/ZIG_BUILD_MULTILINE_ERRORS": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_BUILD_MULTILINE_ERRORS 由宿主 zig 输出）"),
    "zig env/ZIG_BUILD_SUMMARY": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_BUILD_SUMMARY 由宿主 zig 输出）"),
    "zig env/ZIG_IS_AVOIDING_CALLING_ITSELF": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_IS_AVOIDING_CALLING_ITSELF 由宿主 zig 输出）"),
    "zig env/ZIG_IS_DETECTING_LIBC_PATHS": _covered("x zig env", "调整：x zig env 转发宿主 zig env（ZIG_IS_DETECTING_LIBC_PATHS 由宿主 zig 输出）"),
    # Toolchain-search / system variables reported by `zig env` that X does not
    # consume: explicit non-goals.
    "zig env/C_INCLUDE_PATH": _ng("宿主 C 编译器头搜索环境变量（zig env 报告），X 通过 x cc -I/--cflags 控制，非目标"),
    "zig env/CPLUS_INCLUDE_PATH": _ng("宿主 C++ 头搜索环境变量（zig env 报告），X 不实现 C++，非目标"),
    "zig env/CLICOLOR_FORCE": _ng("第三方 clicolor 约定环境变量（zig env 报告），X 用 --color，非目标"),
    "zig env/HOME": _ng("宿主主目录环境变量（zig env 报告），非 X 配置项，非目标"),
    "zig env/HOMEBREW_PREFIX": _ng("macOS Homebrew 前缀（zig env 报告），非目标"),
    "zig env/LIBRARY_PATH": _ng("宿主动态库搜索环境变量（zig env 报告），非 X 配置项，非目标"),
    "zig env/LOCALAPPDATA": _ng("Windows 本地应用数据目录（zig env 报告），非 X 配置项，非目标"),
    "zig env/NIX_CFLAGS_COMPILE": _ng("Nix 构建环境变量（zig env 报告），非目标"),
    "zig env/NIX_CFLAGS_LINK": _ng("Nix 构建环境变量（zig env 报告），非目标"),
    "zig env/NIX_LDFLAGS": _ng("Nix 构建环境变量（zig env 报告），非目标"),
    "zig env/NO_COLOR": _ng("no-color.org 约定环境变量（zig env 报告），X 用 --color，非目标"),
    "zig env/PKG_CONFIG": _ng("pkg-config 工具路径（zig env 报告），X 不调用 pkg-config，非目标"),
    "zig env/PROGRAMDATA": _ng("Windows ProgramData 目录（zig env 报告），非 X 配置项，非目标"),
    "zig env/XDG_CACHE_HOME": _ng("XDG 缓存目录约定（zig env 报告），X 缓存用 X_CACHE，非目标"),
}

# Non-goal command groups: their option rows inherit the command's reason.
_NON_GOAL_GROUPS: dict[str, str] = {
    "zig cc": "属于非目标命令 `zig cc`（drop-in C 编译器驱动）",
    "zig c++": "属于非目标命令 `zig c++`（drop-in C++ 编译器驱动）",
    "zig dlltool": "属于非目标命令 `zig dlltool`（binutils 替代工具）",
    "zig lib": "属于非目标命令 `zig lib`（binutils 替代工具）",
    "zig rc": "属于非目标命令 `zig rc`（Windows 资源编译替代工具）",
    "zig reduce": "属于非目标命令 `zig reduce`（Zig 编译器缺陷最小化工具）",
    "zig std": "属于非目标命令 `zig std`（浏览器文档）",
    "zig cache-cat": "属于非目标命令 `zig cache-cat`（Zig 内部缓存查看器）",
    "zig libc": "属于非目标命令 `zig libc`（打印 Zig 捆绑 libc 信息）",
    "zig fetch": "属于非目标命令 `zig fetch`（网络包获取）",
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


# ---------------------------------------------------------------------------
# Wave 10: core-loop `x zig` driver (forwarding policy).
#
# `x zig <cmd>` validates arguments and forwards to the host `zig` tool for
# build/build-exe/build-lib/build-obj/test/test-obj/run/fmt/cc/ar/objdump/
# objcopy/ranlib/ast-check/translate-c; init/targets/env/zen/version are
# native.  Rows of forwarded commands are covered by the matching
# `x zig <cmd>` token.  Platform-specific linker/Darwin/WebAssembly options and
# Zig-compiler-internal debug/LLVM switches are explicit non-goals; the rest
# stay honest gaps.
# ---------------------------------------------------------------------------

_ZIG_FORWARD_GROUPS = {
    "zig build-exe": "x zig build-exe",
    "zig build-lib": "x zig build-lib",
    "zig build-obj": "x zig build-obj",
    "zig test": "x zig test",
    "zig test-obj": "x zig test-obj",
    "zig run": "x zig run",
    "zig fmt": "x zig fmt",
    "zig ast-check": "x zig ast-check",
    "zig translate-c": "x zig translate-c",
    "zig cc": "x zig cc",
    "zig ar": "x zig ar",
    "zig objdump": "x zig objdump",
    "zig objcopy": "x zig objcopy",
    "zig ranlib": "x zig ranlib",
    "zig build": "x zig build",
}

# Explicit non-goal option names inside the forwarded zig commands.
_ZIG_PLATFORM_NON_GOAL = {
    # Darwin/macOS-specific
    "-dead_strip": "Darwin/macOS 专属链接选项（-dead_strip），非 X 工具链目标",
    "-dead_strip_dylibs": "Darwin/macOS 专属链接选项，非目标",
    "-F[dir]": "Darwin framework 搜索目录，非目标",
    "-framework": "Darwin framework 链接，非目标",
    "-weak_framework": "Darwin weak framework 链接，非目标",
    "-needed_framework": "Darwin needed framework，非目标",
    "-needed_library": "Darwin needed library，非目标",
    "-headerpad": "Darwin 加载命令头部填充，非目标",
    "-headerpad_max_install_names": "Darwin 加载命令头部填充，非目标",
    "-install_name=[value]": "Darwin dylib install name，非目标",
    "-pagezero_size": "Darwin __PAGEZERO 段大小，非目标",
    "-search_dylibs_first": "Darwin 动态库优先搜索规则，非目标",
    "-search_dylibs_only": "Darwin 动态库优先搜索规则，非目标",
    "-search_paths_first": "Darwin 库搜索规则，非目标",
    "-search_paths_first_static": "Darwin 库搜索规则，非目标",
    "-search_static_first": "Darwin 库搜索规则，非目标",
    "-search_static_only": "Darwin 库搜索规则，非目标",
    "-ObjC": "Darwin Objective-C 静态库强制加载，非目标",
    "--entitlements": "Darwin 代码签名 entitlements，非目标",
    "-pagezero_size[=value]": "Darwin __PAGEZERO 段大小，非目标",
    # WebAssembly-specific
    "--export-memory": "WebAssembly 专属导出选项，非目标",
    "--export-table": "WebAssembly 专属导出选项，非目标",
    "--export=[value]": "WebAssembly 专属导出选项，非目标",
    "--global-base=[addr]": "WebAssembly 全局数据基址，非目标",
    "--growable-table": "WebAssembly 函数表增长选项，非目标",
    "--import-memory": "WebAssembly 内存导入，非目标",
    "--import-symbols": "WebAssembly 符号导入，非目标",
    "--import-table": "WebAssembly 函数表导入，非目标",
    "--initial-memory=[bytes]": "WebAssembly 初始线性内存大小，非目标",
    "--max-memory=[bytes]": "WebAssembly 最大线性内存大小，非目标",
    "--shared-memory": "WebAssembly 共享内存，非目标",
    "-mexec-model=[value]": "WASI 执行模型，非目标",
    "-municode": "Windows 专属 wmain/wWinMain 入口选项，非目标",
    # LLVM / Zig-compiler internals
    "-flto": "Zig LLVM LTO 开关，非 X 工具链目标（X 后端为 C23）",
    "-fno-lto": "Zig LLVM LTO 开关，非目标",
    "-flibllvm": "直接使用 LLVM API 的后端开关，非目标",
    "-fno-libllvm": "直接使用 LLVM API 的后端开关，非目标",
    "-flld": "强制使用 LLD 链接器，非目标",
    "-fno-lld": "强制使用 LLD 链接器，非目标",
    "-fclang": "强制使用 Clang 作为 C 后端，非目标（x cc 已转发宿主 clang）",
    "-fno-clang": "强制使用 Clang 作为 C 后端，非目标",
    "-fllvm": "Zig LLVM 后端开关，非目标",
    "-fno-llvm": "Zig LLVM 后端开关，非目标",
    "-ffuzz": "Zig fuzz 插桩，X 无 fuzz 框架，非目标",
    "-fno-fuzz": "Zig fuzz 插桩开关，非目标",
    "-fvalgrind": "Valgrind 客户端请求插桩，非目标",
    "-fno-valgrind": "Valgrind 客户端请求插桩开关，非目标",
    "-fsanitize-thread": "ThreadSanitizer 插桩，非目标",
    "-fno-sanitize-thread": "ThreadSanitizer 插桩开关，非目标",
    "-fsanitize-c[=mode]": "Zig C UB 检测插桩，非目标",
    "-fno-sanitize-c": "Zig C UB 检测插桩开关，非目标",
    "-fubsan-rt": "ubsan 运行时链接开关，非目标",
    "-fno-ubsan-rt": "ubsan 运行时链接开关，非目标",
    "-fcompiler-rt": "compiler-rt 链接开关，非目标",
    "-fno-compiler-rt": "compiler-rt 链接开关，非目标",
    "-fstack-report": "Zig 栈大小诊断报告，非目标",
    "-ferror-tracing": "Zig 错误回溯插桩，非目标",
    "-fno-error-tracing": "Zig 错误回溯插桩开关，非目标",
    "-femit-docs[=path]": "Zig 内建 HTML 文档产出，X 文档为 x doc，非目标",
    "-fno-emit-docs": "Zig 内建 HTML 文档产出开关，非目标",
    "-femit-h[=path]": "Zig 生成 C 头文件（.h），X 不生成 C 头文件，非目标",
    "-fno-emit-h": "Zig 生成 C 头文件开关，非目标",
    "-femit-implib[=path]": "Windows DLL 导入库生成，非目标",
    "-fno-emit-implib": "Windows DLL 导入库生成开关，非目标",
    "-fdll-export-fns": "Windows DLL 导出标记，非目标",
    "-fno-dll-export-fns": "Windows DLL 导出标记开关，非目标",
    "-feach-lib-rpath": "逐动态库 rpath，非目标",
    "-fno-each-lib-rpath": "逐动态库 rpath 开关，非目标",
    "-fpatchable-function-entry=[num]": "LLVM 函数入口补丁 NOP，非目标",
    "-fopt-bisect-limit=[limit]": "LLVM 优化 pass 二分限制，非目标",
    "-rcflags": "Windows 资源编译选项，非目标",
    "-rcincludes=[type]": "Windows 资源编译包含类型，非目标",
    "-dlltool": "Windows dlltool 专属，非目标",
    "-cflags": "仅对后续 C 源文件生效的额外 C 编译选项（Zig 混合编译 C），X 用 x cc --cflags，非目标",
    "-D[macro]=[value]": "Zig 混合编译 C 源文件时的 C 宏定义；X 的 C 宏用 x cc -D 或 x build -D，非目标",
    "-femit-llvm-bc[=path]": "产出 LLVM bitcode，非目标",
    "-femit-llvm-ir[=path]": "产出 LLVM IR，非目标",
    "-fno-emit-llvm-bc": "LLVM bitcode 产出开关，非目标",
    "-fno-emit-llvm-ir": "LLVM IR 产出开关，非目标",
    "--verbose-llvm-bc=[path]": "LLVM bitcode 调试输出，非目标",
    "--verbose-llvm-ir[=path]": "LLVM IR 调试输出，非目标",
    "--verbose-llvm-cpu-features": "LLVM CPU 特性调试输出，非目标",
    "--verbose-generic-instances": "Zig 泛型实例调试输出，非目标",
    "--verbose-intern-pool": "Zig InternPool 调试输出，非目标",
    "--verbose-air": "Zig AIR 调试输出，非目标",
    "--debug-compile-errors": "Zig 编译器内部崩溃诊断，非目标",
    "--debug-incremental": "Zig 增量编译内部调试，非目标",
    "--debug-link-snapshot": "Zig 链接器内部状态转储，非目标",
    "--debug-log": "Zig 编译器调试日志，非目标",
    "--debug-rt[=mode]": "Zig compiler-rt 调试构建开关，非目标",
    "-ffuzz": "Zig fuzz 插桩，非目标",
    "-fsingle-threaded": "Zig 单线程假设，非目标",
    "-ffuzz": "Zig fuzz 插桩，非目标",
    "-femit-llvm-bc[=path]": "LLVM bitcode 产出，非目标",
    "-femit-llvm-ir[=path]": "LLVM IR 产出，非目标",
}

# Names that the host zig accepts and that x zig forwards verbatim (not
# rejected by x zig); those in _ZIG_PLATFORM_NON_GOAL are recorded as
# non-goals with their reason instead of being counted as covered.
_ZIG_PLATFORM_LABEL_DARWIN = "Darwin/macOS 专属选项，非 X 工具链目标"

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
        elif item["group"] in _ZIG_FORWARD_GROUPS and item["kind"] == "option":
            token = _ZIG_FORWARD_GROUPS[item["group"]]
            if token not in _CATALOG:
                raise SystemExit(f"zig forward token not in catalog: {token!r}")
            if item["name"] in _ZIG_PLATFORM_NON_GOAL:
                mapping[key] = ("non_goal", "", _ZIG_PLATFORM_NON_GOAL[item["name"]])
            elif item["name"] in ("--color",):
                mapping[key] = ("covered", "x --color", "调整：--color [auto|off|on] 对应 x 全局 --color=auto|always|never")
            else:
                mapping[key] = ("covered", token, f"调整：x zig {item['group'].split(' ', 1)[1]} 校验参数后转发宿主 zig（保持原选项语义）")
        else:
            mapping[key] = ("gap", "", "")
    return mapping


MAPPING: dict[str, tuple[str, str, str]] = _build_mapping()
