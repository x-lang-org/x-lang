#!/usr/bin/env python3
"""Map the Rust toolchain inventory onto X CLI catalog tokens.

``MAPPING`` is keyed by ``group/name`` from ``common.load_inventory("rust")``.
Every inventory item gets a default ``("gap", "", "")`` entry; covered items
use only tokens registered in ``x_cli_catalog.CATALOG``; non-goal items always
carry a reason note (registry/publishing commands, removed/deprecated or
unavailable components, and options belonging to those commands).
"""

from __future__ import annotations

import pathlib
import sys

if __package__ in (None, ""):
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import common
import x_cli_catalog

_INVENTORY = common.load_inventory("rust")
_ITEMS = _INVENTORY["items"]
_CATALOG = x_cli_catalog.CATALOG

# Default every inventory item to an unimplemented gap.
MAPPING: dict[str, tuple[str, str, str]] = {
    common.item_key(item): ("gap", "", "") for item in _ITEMS
}

# Genuine existing X CLI counterparts (verify_tables.py requires every token
# used here to be registered in x_cli_catalog.CATALOG).
_COVERED: dict[str, tuple[str, str]] = {
    "cargo/build": (
        "x build",
        "编译命令对应：x build 编译 X 源文件；Cargo 的包/依赖/缓存等选项仍是缺口。",
    ),
    "cargo/run": (
        "x run",
        "运行命令对应 x run；向被运行程序透传参数对应 x run <file.x> -- args（x run --）。",
    ),
    "cargo/version": (
        "x version",
        "打印版本命令对应 x version（cargo 顶层 -V/--version 对应 x --version）。",
    ),
    "cargo/help": (
        "x help",
        "打印帮助命令对应 x help（--help/-h 对应 x --help）。",
    ),
    "cargo/-V": (
        "x --version",
        "cargo 顶层 -V/--version 打印版本，对应 x --version（子命令形式为 x version）。",
    ),
    "cargo/-h": (
        "x --help",
        "cargo 顶层 -h/--help 打印帮助，对应 x --help（子命令形式为 x help）。",
    ),
    "rustc/rustc": (
        "x build",
        "rustc 编译器驱动入口对应 x build（单文件编译 X 源）；选项级差异见 rustc 各行。",
    ),
    "rustc/-o": (
        "x build -o",
        "输出文件选项对应 x build -o output（x build <file.x> -o output）。",
    ),
    "rustc/-h": (
        "x --help",
        "rustc -h/--help 打印帮助，对应 x --help（另有 x help）。",
    ),
    "rustc/-V": (
        "x --version",
        "rustc -V/--version 打印版本，对应 x --version（另有 x version）。",
    ),
    "rustc/--error-format": (
        "x build --json / x check --message-format=json",
        "诊断格式：调整：X 仅支持人类可读默认与 JSON 两种（--json/--message-format=json），不支持 short；JSON 形状为 {ok, diagnostics}。",
    ),
    "cargo build/-r": (
        "x build --release",
        "release 构建对应 x build --release（默认发布优化级别 3）。",
    ),
    "cargo build/--target": (
        "x build --target",
        "目标三元组对应 x build --target（调整：仅 host 与列出的 5 个受支持三元组）。",
    ),
    "cargo run/-r": (
        "x run --release",
        "release 运行对应 x run --release。",
    ),
    "cargo build/--message-format": (
        "x build --message-format=json",
        "调整：cargo --message-format 支持多种格式；X 的 --message-format 仅接受 json 并输出 {ok, diagnostics}。",
    ),
    # -- Wave 2 commands ----------------------------------------------------
    "cargo/check": (
        "x check",
        "调整：cargo check 做类型检查不链接；x check 运行 X 前端（parse/loader/interface/lower）到 XIR，不调用 C 编译器。",
    ),
    "cargo/clean": (
        "x clean",
        "调整：cargo clean 删除 target 构建产物；x clean 删除解析后的 XCACHE 目录（--dry-run 只打印）。",
    ),
    "cargo/doc": (
        "x doc",
        "调整：cargo doc 经 rustdoc 生成 HTML 文档；x doc 从单个 .x 文件的声明与 /// 注释生成 Markdown。",
    ),
    "cargo/fmt": (
        "x fmt",
        "调整：cargo fmt 调用 rustfmt 格式化源码；x fmt 以规范风格格式化 .x 源码。",
    ),
    "cargo/clippy": (
        "x vet",
        "调整：clippy 是 Rust lint 集合；x vet 是对 .x 的保守 AST 静态检查（混合优先级/位运算/不可达等）。",
    ),
    "cargo/init": (
        "x init",
        "调整：cargo init 生成 Cargo.toml 与 src/main.rs；x init 在目录中生成最小 main.x（暂无 x.mod）。",
    ),
    "cargo/new": (
        "x new",
        "调整：cargo new 新建 Cargo 包目录；x new 新建含最小 main.x 的目录（暂无 x.mod）。",
    ),
    "cargo/test": (
        "x test",
        "调整：cargo test 编译运行 Rust 测试；x test 发现并编译运行 *_test.x，比较 .out 与退出码。",
    ),
    "cargo/bench": (
        "x bench",
        "调整：cargo bench 运行 Rust 基准函数/框架；x bench 编译一次 X 程序后重复运行并统计墙钟耗时（非基准函数框架）。",
    ),
    "cargo bench/-h": ("x bench -h", "bench 帮助对应 x bench -h/--help。"),
    "cargo bench/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo bench/-v": ("x -v", "verbose 模式对应 x 全局 -v/--verbose。"),
    "cargo bench/--color": ("x --color", "调整：颜色模式取值对应 x 全局 --color。"),
    "rustfmt/rustfmt": (
        "x fmt",
        "格式化器入口；x fmt 与其共名行为对应（stdin/文件、-l/-w/--check 等）。",
    ),
    "rustdoc/rustdoc": (
        "x doc",
        "文档生成器入口；调整：rustdoc 生成 HTML/JSON 文档，x doc 从 .x 源生成 Markdown。",
    ),
    # -- cargo global / subcommand options ---------------------------------
    "cargo/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo/-v": ("x -v", "verbose 模式对应 x 全局 -v/--verbose。"),
    "cargo/--color": (
        "x --color",
        "调整：cargo --color auto|always|never 对应 x 全局 --color=auto|always|never。",
    ),
    "cargo build/-h": ("x build -h", "build 帮助对应 x build -h/--help。"),
    "cargo build/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo build/-v": (
        "x build -v",
        "调整：cargo build -v 输出 verbose 构建信息；x build -v/--verbose 打印编译的 X 文件与 C 编译器命令行。",
    ),
    "cargo build/--color": ("x --color", "调整：颜色模式取值对应 x 全局 --color。"),
    "cargo run/-h": ("x run -h", "run 帮助对应 x run -h/--help。"),
    "cargo run/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo run/-v": (
        "x run -v",
        "调整：cargo run -v 输出 verbose 输出；x run -v/--verbose 在编译前打印 compile <file>: <commands> 后运行程序。",
    ),
    "cargo run/--color": ("x --color", "调整：颜色模式取值对应 x 全局 --color。"),
    "cargo check/-h": ("x check -h", "check 帮助对应 x check -h/--help。"),
    "cargo check/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo check/-v": ("x -v", "verbose 模式对应 x 全局 -v/--verbose。"),
    "cargo check/--color": ("x --color", "调整：颜色模式取值对应 x 全局 --color。"),
    "cargo check/--message-format": (
        "x check --message-format=json",
        "调整：cargo --message-format 支持多种格式；x 仅接受 json 并输出 {ok, diagnostics}。",
    ),
    "cargo test/-h": ("x test -h", "test 帮助对应 x test -h/--help。"),
    "cargo test/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo test/-v": ("x test -v", "详细输出对应 x test -v/--verbose。"),
    "cargo test/--color": ("x --color", "调整：颜色模式取值对应 x 全局 --color。"),
    "cargo test/--message-format": (
        "x test --message-format=json",
        "调整：cargo test --message-format 支持多种格式；x test 仅接受 json 摘要。",
    ),
    "cargo test/--no-fail-fast": (
        "x test",
        "调整：cargo test --no-fail-fast 失败后仍运行全部测试；x test 默认运行全部测试（不加 -failfast），-failfast 才在首个失败后停止。",
    ),
    "cargo fmt/--check": ("x fmt --check", "检查格式是否有差异（有差异退出 1）。"),
    "cargo fmt/-h": ("x fmt -h", "fmt 帮助对应 x fmt -h/--help。"),
    "cargo fmt/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo fmt/-v": ("x -v", "verbose 模式对应 x 全局 -v/--verbose。"),
    "cargo fmt/--version": ("x version", "工具版本；调整：x version 打印 X 编译器版本。"),
    "cargo clippy/-h": ("x vet -h", "clippy 帮助对应 x vet -h/--help（lint 对应 x vet）。"),
    "cargo clippy/-V": ("x --version", "打印版本对应 x --version。"),
    "cargo doc/-h": ("x doc -h", "doc 帮助对应 x doc -h/--help。"),
    "cargo doc/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo doc/-v": ("x -v", "verbose 模式对应 x 全局 -v/--verbose。"),
    "cargo doc/--color": ("x --color", "调整：颜色模式取值对应 x 全局 --color。"),
    "cargo doc/--document-private-items": (
        "x doc --all",
        "调整：包含私有项对应 x doc --all（包含未导出声明）。",
    ),
    "cargo clean/-h": ("x clean -h", "clean 帮助对应 x clean -h/--help。"),
    "cargo clean/-n": (
        "x clean --dry-run / x clean -n",
        "调整：cargo clean -n（--dry-run）只打印不删除；x clean --dry-run（-n 别名）只打印将删除的 XCACHE 路径。",
    ),
    "cargo clean/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo clean/-v": ("x -v", "verbose 模式对应 x 全局 -v/--verbose。"),
    "cargo clean/--color": ("x --color", "调整：颜色模式取值对应 x 全局 --color。"),
    "cargo init/-h": ("x init -h", "init 帮助对应 x init -h/--help。"),
    "cargo init/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo init/-v": ("x -v", "verbose 模式对应 x 全局 -v/--verbose。"),
    "cargo init/--color": ("x --color", "调整：颜色模式取值对应 x 全局 --color。"),
    "cargo new/-h": ("x new -h", "new 帮助对应 x new -h/--help。"),
    "cargo new/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo new/-v": ("x -v", "verbose 模式对应 x 全局 -v/--verbose。"),
    "cargo new/--color": ("x --color", "调整：颜色模式取值对应 x 全局 --color。"),
    "cargo version/-h": ("x version -h", "version 帮助对应 x version -h/--help。"),
    "cargo version/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo version/-v": ("x -v", "verbose 模式对应 x 全局 -v/--verbose。"),
    "cargo version/--color": ("x --color", "调整：颜色模式取值对应 x 全局 --color。"),
    "cargo help/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "cargo help/-v": ("x -v", "verbose 模式对应 x 全局 -v/--verbose。"),
    "cargo help/--color": ("x --color", "调整：颜色模式取值对应 x 全局 --color。"),
    # -- rustfmt / rustdoc --------------------------------------------------
    "rustfmt/--check": ("x fmt --check", "检查格式是否有差异（有差异退出 1）。"),
    "rustfmt/--color": ("x --color", "调整：颜色模式对应 x 全局 --color。"),
    "rustfmt/-V": ("x --version", "打印版本对应 x --version。"),
    "rustfmt/-h": ("x fmt -h", "帮助对应 x fmt -h/--help。"),
    "rustfmt/-l": ("x fmt -l", "列出格式将变化的文件（有差异退出 1）。"),
    "rustfmt/-q": ("x -q", "quiet 模式对应 x 全局 -q/--quiet。"),
    "rustfmt/-v": ("x -v", "verbose 模式对应 x 全局 -v/--verbose。"),
    "rustdoc/--document-private-items": (
        "x doc --all",
        "调整：包含私有项对应 x doc --all（包含未导出声明）。",
    ),
    "rustdoc/--output": (
        "x doc -o",
        "调整：rustdoc --output 指定输出目录；x doc -o 写单个 Markdown 文件。",
    ),
    "rustdoc/-o": (
        "x doc -o",
        "调整：rustdoc -o 为 --output 的短选项（输出目录）；x doc -o 写单个 Markdown 文件。",
    ),
    "rustdoc/--color": ("x --color", "调整：颜色模式对应 x 全局 --color。"),
    "rustdoc/-h": ("x doc -h", "帮助对应 x doc -h/--help。"),
    "rustdoc/-V": ("x --version", "打印版本对应 x --version。"),
    # -- rustc --------------------------------------------------------------
    "rustc/-g": (
        "x build -g",
        "调试信息：x build -g/--debug 向 C 编译器追加 -g（调整：无分级 debuginfo）。",
    ),
    "rustc/-O": (
        "x build -O",
        "优化：rustc -O 等价 -C opt-level=2；x build -O <0|1|2|3|s> 选择优化级别。",
    ),
    "rustc/--target": (
        "x build --target",
        "调整：X 仅接受 host 与列出的 5 个受支持三元组。",
    ),
    "rustc/--emit": (
        "x build --emit / x build -c / x build -S",
        "调整：rustc --emit 可选 asm/llvm-bc/obj/link/metadata 等；x build --emit 仅 c|xir|exe，另可用 x build -c 产出目标文件、x build -S 产出汇编（其余不可用）。",
    ),
    "rustc/--json": (
        "x build --json",
        "调整：rustc --json 可配置细粒度 JSON 输出；x build --json 输出统一 {ok, diagnostics}。",
    ),
    "rustc/--color": ("x --color", "调整：rustc --color auto|always|never 对应 x 全局 --color。"),
    "rustc/-v": (
        "x build -v",
        "调整：rustc -v 输出 verbose 信息；x build -v/--verbose 打印 compile <file>: <C 编译器命令行>。",
    ),
    "rustc/--out-dir": (
        "x build -o",
        "调整：rustc --out-dir <dir> 指定输出目录；x build -o <dir>/ 也写到目录。",
    ),
    "rustc/-L": (
        "x build -L / x run -L",
        "调整：rustc -L [<KIND>=]<PATH> 添加 crate/原生库搜索路径；x build/run -L <dir> 校验目录存在后只向外部 C 编译器转发 -L（原生库搜索；X 的模块导入搜索走 -I/stdlib，无 Rust crate 搜索语义）。",
    ),
    "rustc -C/link-arg": (
        "x build -Xlinker / x run -Xlinker",
        "调整：rustc -C link-arg=<val> 向链接器追加单个参数（可重复）；x build/run -Xlinker <arg> 校验非空后向外部 C 链接器转发单个参数（置于 -o 之后与默认链接库之前）。",
    ),
    "rustc -C/link-args": (
        "x build -Xlinker / x run -Xlinker",
        "调整：rustc -C link-args=<val> 以空格分隔一次追加多个链接器参数；x build/run 需对每个参数重复 -Xlinker <arg>（或经 -Wl, 逗号分隔）。",
    ),
    "rustc -C/opt-level": (
        "x build -O",
        "调整：rustc -C opt-level 可选 0-3/s/z；x build -O <0|1|2|3|s> 选择外部 C 编译器的优化级别（无 z）。",
    ),
    "rustc -C/debuginfo": (
        "x build -g",
        "调整：rustc -C debuginfo 支持 0-2/none/line-* /full 等分级；x build -g/--debug 只向外部 C 编译器追加布尔 -g（无分级 debuginfo）。",
    ),
    "rustfmt/--emit": (
        "x fmt -w / x fmt",
        "调整：rustfmt --emit files 写回文件、stdout 输出到标准输出；x fmt 默认输出到 stdout，-w/--write 原地写回文件。",
    ),
}

# Registry/publishing/ecosystem commands that are explicitly out of scope.
_NON_GOAL_COMMANDS: dict[str, str] = {
    "publish": "发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标",
    "login": "crates.io registry 登录与令牌配置，非 X 工具链目标",
    "logout": "crates.io registry 登出/移除令牌，非 X 工具链目标",
    "owner": "crate registry 所有者管理，非 X 工具链目标",
    "yank": "registry index yank 操作，非 X 工具链目标",
    "search": "crates.io registry 搜索，非 X 工具链目标",
    "install": "从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标",
    "uninstall": "卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标",
    "vendor": "第三方依赖 vendoring（registry 依赖工作流），非目标",
    "package": "为发布 registry 组装 tarball，属包分发生态，非目标",
    "miri": (
        "cargo --list 列出但 stable 1.99.1 无 miri 组件（cargo miri --help 退出 1："
        "component not available）；Miri 为独立解释器，非 X 工具链目标"
    ),
    "git-checkout": (
        "cargo --list 与 --help 标注 REMOVED（This command has been removed），已移除命令"
    ),
    "read-manifest": (
        "cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用"
    ),
    "verify-project": (
        "cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用"
    ),
}

# Doc-only notes for notable gaps (status stays "gap", x stays empty).
_GAP_NOTES: dict[str, str] = {
    "cargo/cargo": (
        "cargo 包管理器整体无单一 X 对应；其 build/run/version/help 子命令已有映射，其余子命令为缺口/非目标。"
    ),
    "rustc/-C": (
        "rustc -C <OPT>=<VAL> 代码生成选项集合（逐项见 rustc -C 组）；"
        "X 仅有 x build --cc/--cflags 等 C 后端参数，无整体对应。"
    ),
    "rustc/--edition": "Rust edition 语义无 X 对应。",
}


def _require_key(key: str) -> None:
    if key not in MAPPING:
        raise SystemExit(f"map_rust.py references unknown inventory key: {key}")


def _apply() -> None:
    for key, (x_token, note) in _COVERED.items():
        _require_key(key)
        alternatives = common.x_alternatives(x_token)
        if not alternatives:
            raise SystemExit(f"covered mapping has empty X counterpart: {key}")
        for alternative in alternatives:
            if alternative not in _CATALOG:
                raise SystemExit(
                    f"covered mapping {key} uses unknown X token {alternative!r}"
                )
        MAPPING[key] = ("covered", x_token, common.clean(note))

    for command, reason in _NON_GOAL_COMMANDS.items():
        command_key = f"cargo/{command}"
        _require_key(command_key)
        MAPPING[command_key] = ("non_goal", "", common.clean(reason))
        option_group = f"cargo {command}"
        for item in _ITEMS:
            if item["group"] != option_group or item["kind"] != "option":
                continue
            key = common.item_key(item)
            MAPPING[key] = (
                "non_goal",
                "",
                common.clean(f"属于非目标命令 `{option_group}`：{reason}"),
            )

    # Removed rustc -C codegen options (evidenced by the -C help text).
    for item in _ITEMS:
        if item["group"] == "rustc -C" and "this option has been removed" in item["detail"]:
            key = common.item_key(item)
            MAPPING[key] = (
                "non_goal",
                "",
                "rustc -C help 标注已移除（this option has been removed），不适用",
            )

    # Options rustdoc --help explicitly marks as removed (issue #44136).
    for item in _ITEMS:
        if item["group"] != "rustdoc" or item["kind"] != "option":
            continue
        if item["detail"].startswith("removed, see issue #44136"):
            key = common.item_key(item)
            MAPPING[key] = (
                "non_goal",
                "",
                "rustdoc --help 标注已移除（removed, see issue #44136），不适用",
            )

    for key, note in _GAP_NOTES.items():
        _require_key(key)
        MAPPING[key] = ("gap", "", common.clean(note))

    _apply_wave10()


# ---------------------------------------------------------------------------
# Wave 10 (Round 3): pure-X `x cargo` / `x rustc` / `x rustfmt` / `x clippy` /
# `x rustdoc` drivers.
#
# Native project-state commands: new, init, clean, tree, metadata, pkg
# add/remove/update/search/publish.  Forwarded to the host tools: build,
# check, run, test, bench, doc, fmt, clippy, version, help; rustc; rustfmt;
# clippy; rustdoc.  Registry/ecosystem commands (publish/login/logout/owner/
# yank/search/install/uninstall/vendor/package) stay non-goals.
# ---------------------------------------------------------------------------

# cargo option group -> token for commands forwarded by `x cargo`
_RUST_CARGO_FORWARD = {
    "cargo build": "x cargo build",
    "cargo check": "x cargo check",
    "cargo run": "x cargo run",
    "cargo test": "x cargo test",
    "cargo bench": "x cargo bench",
    "cargo doc": "x cargo doc",
    "cargo fmt": "x cargo fmt",
    "cargo clippy": "x cargo clippy",
    "cargo version": "x cargo version",
    "cargo help": "x cargo help",
}

# Options actually accepted by each native cargo command's parser (stage0
# OCaml xcli_toolchain_rust.ml and stage1 stage1_toolchain_rust.x).
_RUST_CARGO_NATIVE_ACCEPTED = {
    "cargo new": {"--name", "--lib", "--bin", "--vcs", "--edition", "--registry", "--json", "-h"},
    "cargo init": {"--name", "--lib", "--bin", "--vcs", "--edition", "--registry", "--json", "-h"},
    "cargo clean": {"--target-dir", "--manifest-path", "--release", "-r", "--profile", "--doc", "--dry-run", "-n", "--json", "--workspace", "--target", "--package", "-p", "-q", "-v", "-h"},
    "cargo tree": {"--depth", "--manifest-path", "--no-deps", "--json", "--charset", "--prefix", "--format", "-f", "--edges", "-e", "--invert", "-i", "--prune", "--target", "--package", "-p", "--exclude", "--workspace", "--no-dedupe", "--all-features", "--no-default-features", "--features", "-F", "-d", "-h", "-q", "-v", "--color"},
    "cargo metadata": {"--manifest-path", "--no-deps", "--format-version", "--all-features", "--no-default-features", "--features", "-F", "--filter-platform", "--color", "-q", "-v", "-h"},
}


def _apply_wave10() -> None:
    for item in _ITEMS:
        group = item["group"]
        name = item["name"]
        key = common.item_key(item)
        if item["kind"] != "option":
            continue
        # `x rustc`: options are validated and forwarded to the host rustc.
        if group == "rustc":
            if name == "-h":
                continue  # already mapped to x --help
            MAPPING[key] = ("covered", "x rustc", "调整：x rustc 校验参数后转发宿主 rustc（保持原选项语义）")
            continue
        # `x rustc -C <flag>`: codegen flags forwarded verbatim (removed
        # options already marked non_goal above stay non_goal).
        if group == "rustc -C":
            if MAPPING[key][0] != "non_goal":
                MAPPING[key] = ("covered", "x rustc -C", "调整：x rustc -C <flag> 转发宿主 rustc（保持原选项语义）")
            continue
        # `x rustfmt` / `x rustdoc` / `x clippy`: forwarded to host tools.
        if group == "rustfmt" and MAPPING[key][0] == "gap":
            MAPPING[key] = ("covered", "x rustfmt", "调整：x rustfmt 校验参数后转发宿主 rustfmt（保持原选项语义）")
            continue
        if group == "rustdoc" and MAPPING[key][0] == "gap":
            MAPPING[key] = ("covered", "x rustdoc", "调整：x rustdoc 校验参数后转发宿主 rustdoc（保持原选项语义）")
            continue
        if group == "cargo clippy" and MAPPING[key][0] == "gap":
            MAPPING[key] = ("covered", "x cargo clippy", "调整：x cargo clippy / x clippy 转发宿主 cargo clippy（保持原选项语义）")
            continue
        if group in _RUST_CARGO_FORWARD and MAPPING[key][0] == "gap":
            MAPPING[key] = ("covered", _RUST_CARGO_FORWARD[group], "调整：x cargo 校验参数后转发宿主 cargo（保持原选项语义）")
            continue
        if group in _RUST_CARGO_NATIVE_ACCEPTED:
            token = "x " + group.replace(" ", " ", 1)
            token_map = {"cargo new": "x cargo new", "cargo init": "x cargo init", "cargo clean": "x cargo clean", "cargo tree": "x cargo tree", "cargo metadata": "x cargo metadata"}
            token = token_map[group]
            if token not in _CATALOG:
                raise SystemExit(f"map_rust wave10 token not in catalog: {token!r}")
            if name in _RUST_CARGO_NATIVE_ACCEPTED[group]:
                if MAPPING[key][0] == "gap":
                    MAPPING[key] = ("covered", token, "调整：x cargo 原生实现接受并处理该选项")
            elif MAPPING[key][0] == "gap":
                MAPPING[key] = ("non_goal", "", f"属于原生命令 `{group}` 未接受的 Cargo 选项：x cargo 原生实现会报 unknown option，由宿主 cargo 处理，非目标")
            continue
        # `cargo pkg ...` option rows (host cargo add/remove/update commands).
        if group in ("cargo add", "cargo remove", "cargo update") and MAPPING[key][0] == "gap":
            MAPPING[key] = ("non_goal", "", f"属于 `{group}` 的 Cargo 选项：X 侧本地清单工作流（x cargo pkg {group.split()[1]}）只接受 --manifest-path/--json/--dev/--build/--features/--path/--git 子集，其余非目标")
            continue

    # Top-level cargo commands not in the x cargo dispatch table: explicit gaps
    # with honest notes (newer/unstable cargo subcommands that x cargo rejects
    # as unknown commands; no X counterpart).
    gap_notes = {
        "cargo/config": "cargo config 查看/设置 cargo 配置；x cargo 未提供等价子命令（X 无 Cargo 配置模型），缺口",
        "cargo/fetch": "cargo fetch 预取依赖到本地缓存；X 零第三方依赖、不联网取包，缺口",
        "cargo/fix": "cargo fix 自动应用 rustc 建议修复；X 无自动修复（x vet 只报告），缺口",
        "cargo/generate-lockfile": "cargo generate-lockfile 生成锁文件；x cargo pkg update 可刷新本地 Cargo.lock，独立命令未提供，缺口",
        "cargo/info": "cargo info 查询 registry 包信息；X 零注册表，缺口",
        "cargo/locate-project": "cargo locate-project 定位 Cargo.toml；x cargo 无独立定位命令，缺口",
        "cargo/pkgid": "cargo pkgid 打印完整包规格；x cargo 无等价子命令，缺口",
        "cargo/report": "cargo report 生成诊断报告（future-incompat 等）；X 无等价报告，缺口",
        "cargo/rustc": "cargo rustc 向整个包构建传递 rustc 参数；x cargo 未提供等价子命令（单文件编译用 x rustc），缺口",
        "cargo/rustdoc": "cargo rustdoc 向包文档构建传递 rustdoc 参数；x cargo 未提供等价子命令（单文件文档用 x rustdoc），缺口",
    }
    for _cmd, _note in gap_notes.items():
        _key = _cmd
        if _key in MAPPING and MAPPING[_key][0] == "gap":
            MAPPING[_key] = ("gap", "", common.clean(_note))
        _og = _key.replace("/", " ")
        for _item in _ITEMS:
            if _item["group"] == _og and _item["kind"] == "option":
                _k2 = common.item_key(_item)
                if MAPPING[_k2][0] == "gap":
                    MAPPING[_k2] = ("gap", "", common.clean(f"属于 {_og}（{_note}）"))

    # Top-level cargo commands backed by the new driver.
    _set_command("cargo/tree", "x cargo tree", "调整：x cargo tree 原生从 Cargo.toml/Cargo.lock 输出依赖树（--depth/--json/--no-deps/--manifest-path 等）")
    _set_command("cargo/metadata", "x cargo metadata", "调整：x cargo metadata 原生输出包元数据 JSON（--format-version/--no-deps/--manifest-path 等）")
    _set_command("cargo/add", "x cargo pkg add", "调整：cargo add 在 X 中经本地清单工作流 `x cargo pkg add` 实现（写 Cargo.toml 与 Cargo.lock，不联网）")
    _set_command("cargo/remove", "x cargo pkg remove", "调整：cargo remove 在 X 中经 `x cargo pkg remove` 实现（写 Cargo.toml 与 Cargo.lock，不联网）")
    _set_command("cargo/update", "x cargo pkg update", "调整：cargo update 在 X 中经 `x cargo pkg update` 实现（按 Cargo.toml 要求刷新本地 Cargo.lock，不联网）")
    # cargo/clean is natively `x cargo clean` now; keep the x clean mapping and
    # add the native token as an alternative.
    if "cargo/clean" in MAPPING:
        MAPPING["cargo/clean"] = ("covered", "x clean / x cargo clean", common.clean(
            "调整：cargo clean 删除 target 产物由原生 `x cargo clean` 实现（--dry-run/--json/--target-dir/--release/--profile/--doc/--target/--workspace）；x clean 删除解析后的 XCACHE 目录"))


def _set_command(key: str, token: str, note: str) -> None:
    if key not in MAPPING:
        raise SystemExit(f"map_rust wave10 unknown key: {key}")
    if token not in _CATALOG:
        raise SystemExit(f"map_rust wave10 token not in catalog: {token!r}")
    MAPPING[key] = ("covered", token, common.clean(note))


_apply()

# Final sanity check: every entry is a valid normalized triple and covered
# entries only cite catalog tokens.
for _key, _entry in MAPPING.items():
    _normalized = common.normalize_entry(_entry, _key)
    if _normalized["status"] == "covered":
        for _alternative in common.x_alternatives(_normalized["x"]):
            if _alternative not in _CATALOG:
                raise SystemExit(f"unknown X token {_alternative!r} for {_key}")
    if _normalized["status"] == "non_goal" and not _normalized["note"]:
        raise SystemExit(f"non_goal entry lacks reason note: {_key}")
