# X 工具链逐项对应表：Rust 1.99.1 工具链（rustc/cargo/rustfmt/clippy/rustdoc）

> 审计日期：2026-12-24 · 基线：Rust 1.99.1 (rustc, cargo, rustfmt 1.10.0, clippy 0.1.99, rustdoc) · 由 `compiler/tools/toolchain_coverage/gen_tables.py` 从 `data/rust_inventory.json` 与 `map_rust.py` 生成；请勿手工编辑。

- 来源项总数：**1048**
- 有 X 对应（✅）：**111**
- 未覆盖缺口（☐）：**716**
- 非目标/不适用（—）：**221**
- 覆盖率（✅/(✅+☐)，不含非目标）：**13.42%**（111/827）

状态口径：**✅** 表示 X 工具链已有经 `x_cli_catalog.py` 登记并由 `compiler/tests/toolchain_cli/run.py` 或 stage1 parity 验证的对应；**☐** 为尚未实现/未核对的缺口；**—** 为非目标或不适用（说明列逐条给出理由，不计入覆盖率分母）。

## 统计

| 类别 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| 总计 | 1048 | 111 | 716 | 221 |

### 按类型

| 类型 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| 命令 (`command`) | 46 | 16 | 16 | 14 |
| 选项 (`option`) | 1002 | 95 | 700 | 207 |

### 分组分布

| 分组 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| `cargo` | 56 | 18 | 24 | 14 |
| `cargo add` | 31 | 0 | 31 | 0 |
| `cargo bench` | 37 | 4 | 33 | 0 |
| `cargo build` | 39 | 7 | 32 | 0 |
| `cargo check` | 38 | 5 | 33 | 0 |
| `cargo clean` | 18 | 5 | 13 | 0 |
| `cargo clippy` | 13 | 2 | 11 | 0 |
| `cargo config` | 9 | 0 | 9 | 0 |
| `cargo doc` | 36 | 5 | 31 | 0 |
| `cargo fetch` | 11 | 0 | 11 | 0 |
| `cargo fix` | 42 | 0 | 42 | 0 |
| `cargo fmt` | 9 | 5 | 4 | 0 |
| `cargo generate-lockfile` | 12 | 0 | 12 | 0 |
| `cargo help` | 9 | 3 | 6 | 0 |
| `cargo info` | 11 | 0 | 11 | 0 |
| `cargo init` | 15 | 4 | 11 | 0 |
| `cargo install` | 38 | 0 | 0 | 38 |
| `cargo locate-project` | 12 | 0 | 12 | 0 |
| `cargo login` | 10 | 0 | 0 | 10 |
| `cargo logout` | 10 | 0 | 0 | 10 |
| `cargo metadata` | 16 | 0 | 16 | 0 |
| `cargo new` | 15 | 4 | 11 | 0 |
| `cargo owner` | 15 | 0 | 0 | 15 |
| `cargo package` | 28 | 0 | 0 | 28 |
| `cargo pkgid` | 11 | 0 | 11 | 0 |
| `cargo publish` | 25 | 0 | 0 | 25 |
| `cargo read-manifest` | 10 | 0 | 0 | 10 |
| `cargo remove` | 15 | 0 | 15 | 0 |
| `cargo report` | 9 | 0 | 9 | 0 |
| `cargo run` | 26 | 5 | 21 | 0 |
| `cargo rustc` | 37 | 0 | 37 | 0 |
| `cargo rustdoc` | 36 | 0 | 36 | 0 |
| `cargo search` | 12 | 0 | 0 | 12 |
| `cargo test` | 40 | 6 | 34 | 0 |
| `cargo tree` | 26 | 0 | 26 | 0 |
| `cargo uninstall` | 12 | 0 | 0 | 12 |
| `cargo update` | 16 | 0 | 16 | 0 |
| `cargo vendor` | 14 | 0 | 0 | 14 |
| `cargo verify-project` | 10 | 0 | 0 | 10 |
| `cargo version` | 9 | 4 | 5 | 0 |
| `cargo yank` | 14 | 0 | 0 | 14 |
| `rustc` | 36 | 14 | 22 | 0 |
| `rustc -C` | 54 | 4 | 46 | 4 |
| `rustdoc` | 91 | 7 | 79 | 5 |
| `rustfmt` | 15 | 9 | 6 | 0 |

## 完整项表（1048 行）

| 状态 | 分组 | 来源项 | 类型 | X 对应 | 说明 |
| --- | --- | --- | --- | --- | --- |
| ✅ | `cargo` | `--color` | 选项 | `x --color` | 调整：cargo --color auto\|always\|never 对应 x 全局 --color=auto\|always\|never。 |
| ☐ | `cargo` | `--config` | 选项 | — |  |
| ☐ | `cargo` | `--explain` | 选项 | — |  |
| ☐ | `cargo` | `--frozen` | 选项 | — |  |
| ☐ | `cargo` | `--list` | 选项 | — |  |
| ☐ | `cargo` | `--locked` | 选项 | — |  |
| ☐ | `cargo` | `--offline` | 选项 | — |  |
| ☐ | `cargo` | `-C` | 选项 | — |  |
| ✅ | `cargo` | `-h` | 选项 | `x --help` | cargo 顶层 -h/--help 打印帮助，对应 x --help（子命令形式为 x help）。 |
| ✅ | `cargo` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ✅ | `cargo` | `-V` | 选项 | `x --version` | cargo 顶层 -V/--version 打印版本，对应 x --version（子命令形式为 x version）。 |
| ✅ | `cargo` | `-v` | 选项 | `x -v` | verbose 模式对应 x 全局 -v/--verbose。 |
| ☐ | `cargo` | `-Z` | 选项 | — |  |
| ☐ | `cargo` | `add` | 命令 | — |  |
| ✅ | `cargo` | `bench` | 命令 | `x bench` | 调整：cargo bench 运行 Rust 基准函数/框架；x bench 编译一次 X 程序后重复运行并统计墙钟耗时（非基准函数框架）。 |
| ✅ | `cargo` | `build` | 命令 | `x build` | 编译命令对应：x build 编译 X 源文件；Cargo 的包/依赖/缓存等选项仍是缺口。 |
| ☐ | `cargo` | `cargo` | 命令 | — | cargo 包管理器整体无单一 X 对应；其 build/run/version/help 子命令已有映射，其余子命令为缺口/非目标。 |
| ✅ | `cargo` | `check` | 命令 | `x check` | 调整：cargo check 做类型检查不链接；x check 运行 X 前端（parse/loader/interface/lower）到 XIR，不调用 C 编译器。 |
| ✅ | `cargo` | `clean` | 命令 | `x clean` | 调整：cargo clean 删除 target 构建产物；x clean 删除解析后的 XCACHE 目录（--dry-run 只打印）。 |
| ✅ | `cargo` | `clippy` | 命令 | `x vet` | 调整：clippy 是 Rust lint 集合；x vet 是对 .x 的保守 AST 静态检查（混合优先级/位运算/不可达等）。 |
| ☐ | `cargo` | `config` | 命令 | — |  |
| ✅ | `cargo` | `doc` | 命令 | `x doc` | 调整：cargo doc 经 rustdoc 生成 HTML 文档；x doc 从单个 .x 文件的声明与 /// 注释生成 Markdown。 |
| ☐ | `cargo` | `fetch` | 命令 | — |  |
| ☐ | `cargo` | `fix` | 命令 | — |  |
| ✅ | `cargo` | `fmt` | 命令 | `x fmt` | 调整：cargo fmt 调用 rustfmt 格式化源码；x fmt 以规范风格格式化 .x 源码。 |
| ☐ | `cargo` | `generate-lockfile` | 命令 | — |  |
| — | `cargo` | `git-checkout` | 命令 | — | cargo --list 与 --help 标注 REMOVED（This command has been removed），已移除命令 |
| ✅ | `cargo` | `help` | 命令 | `x help` | 打印帮助命令对应 x help（--help/-h 对应 x --help）。 |
| ☐ | `cargo` | `info` | 命令 | — |  |
| ✅ | `cargo` | `init` | 命令 | `x init` | 调整：cargo init 生成 Cargo.toml 与 src/main.rs；x init 在目录中生成最小 main.x（暂无 x.mod）。 |
| — | `cargo` | `install` | 命令 | — | 从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| ☐ | `cargo` | `locate-project` | 命令 | — |  |
| — | `cargo` | `login` | 命令 | — | crates.io registry 登录与令牌配置，非 X 工具链目标 |
| — | `cargo` | `logout` | 命令 | — | crates.io registry 登出/移除令牌，非 X 工具链目标 |
| ☐ | `cargo` | `metadata` | 命令 | — |  |
| — | `cargo` | `miri` | 命令 | — | cargo --list 列出但 stable 1.99.1 无 miri 组件（cargo miri --help 退出 1：component not available）；Miri 为独立解释器，非 X 工具链目标 |
| ✅ | `cargo` | `new` | 命令 | `x new` | 调整：cargo new 新建 Cargo 包目录；x new 新建含最小 main.x 的目录（暂无 x.mod）。 |
| — | `cargo` | `owner` | 命令 | — | crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo` | `package` | 命令 | — | 为发布 registry 组装 tarball，属包分发生态，非目标 |
| ☐ | `cargo` | `pkgid` | 命令 | — |  |
| — | `cargo` | `publish` | 命令 | — | 发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo` | `read-manifest` | 命令 | — | cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用 |
| ☐ | `cargo` | `remove` | 命令 | — |  |
| ☐ | `cargo` | `report` | 命令 | — |  |
| ✅ | `cargo` | `run` | 命令 | `x run` | 运行命令对应 x run；向被运行程序透传参数对应 x run <file.x> -- args（x run --）。 |
| ☐ | `cargo` | `rustc` | 命令 | — |  |
| ☐ | `cargo` | `rustdoc` | 命令 | — |  |
| — | `cargo` | `search` | 命令 | — | crates.io registry 搜索，非 X 工具链目标 |
| ✅ | `cargo` | `test` | 命令 | `x test` | 调整：cargo test 编译运行 Rust 测试；x test 发现并编译运行 *_test.x，比较 .out 与退出码。 |
| ☐ | `cargo` | `tree` | 命令 | — |  |
| — | `cargo` | `uninstall` | 命令 | — | 卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| ☐ | `cargo` | `update` | 命令 | — |  |
| — | `cargo` | `vendor` | 命令 | — | 第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo` | `verify-project` | 命令 | — | cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用 |
| ✅ | `cargo` | `version` | 命令 | `x version` | 打印版本命令对应 x version（cargo 顶层 -V/--version 对应 x --version）。 |
| — | `cargo` | `yank` | 命令 | — | registry index yank 操作，非 X 工具链目标 |
| ☐ | `cargo add` | `--base` | 选项 | — |  |
| ☐ | `cargo add` | `--branch` | 选项 | — |  |
| ☐ | `cargo add` | `--build` | 选项 | — |  |
| ☐ | `cargo add` | `--color` | 选项 | — |  |
| ☐ | `cargo add` | `--config` | 选项 | — |  |
| ☐ | `cargo add` | `--default-features` | 选项 | — |  |
| ☐ | `cargo add` | `--dev` | 选项 | — |  |
| ☐ | `cargo add` | `--frozen` | 选项 | — |  |
| ☐ | `cargo add` | `--git` | 选项 | — |  |
| ☐ | `cargo add` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo add` | `--locked` | 选项 | — |  |
| ☐ | `cargo add` | `--no-default-features` | 选项 | — |  |
| ☐ | `cargo add` | `--no-optional` | 选项 | — |  |
| ☐ | `cargo add` | `--no-public` | 选项 | — |  |
| ☐ | `cargo add` | `--offline` | 选项 | — |  |
| ☐ | `cargo add` | `--optional` | 选项 | — |  |
| ☐ | `cargo add` | `--path` | 选项 | — |  |
| ☐ | `cargo add` | `--public` | 选项 | — |  |
| ☐ | `cargo add` | `--registry` | 选项 | — |  |
| ☐ | `cargo add` | `--rename` | 选项 | — |  |
| ☐ | `cargo add` | `--rev` | 选项 | — |  |
| ☐ | `cargo add` | `--tag` | 选项 | — |  |
| ☐ | `cargo add` | `--target` | 选项 | — |  |
| ☐ | `cargo add` | `-F` | 选项 | — |  |
| ☐ | `cargo add` | `-h` | 选项 | — |  |
| ☐ | `cargo add` | `-m` | 选项 | — |  |
| ☐ | `cargo add` | `-n` | 选项 | — |  |
| ☐ | `cargo add` | `-p` | 选项 | — |  |
| ☐ | `cargo add` | `-q` | 选项 | — |  |
| ☐ | `cargo add` | `-v` | 选项 | — |  |
| ☐ | `cargo add` | `-Z` | 选项 | — |  |
| ☐ | `cargo bench` | `--all` | 选项 | — |  |
| ☐ | `cargo bench` | `--all-features` | 选项 | — |  |
| ☐ | `cargo bench` | `--all-targets` | 选项 | — |  |
| ☐ | `cargo bench` | `--bench` | 选项 | — |  |
| ☐ | `cargo bench` | `--benches` | 选项 | — |  |
| ☐ | `cargo bench` | `--bin` | 选项 | — |  |
| ☐ | `cargo bench` | `--bins` | 选项 | — |  |
| ✅ | `cargo bench` | `--color` | 选项 | `x --color` | 调整：颜色模式取值对应 x 全局 --color。 |
| ☐ | `cargo bench` | `--config` | 选项 | — |  |
| ☐ | `cargo bench` | `--example` | 选项 | — |  |
| ☐ | `cargo bench` | `--examples` | 选项 | — |  |
| ☐ | `cargo bench` | `--exclude` | 选项 | — |  |
| ☐ | `cargo bench` | `--frozen` | 选项 | — |  |
| ☐ | `cargo bench` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo bench` | `--lib` | 选项 | — |  |
| ☐ | `cargo bench` | `--locked` | 选项 | — |  |
| ☐ | `cargo bench` | `--message-format` | 选项 | — |  |
| ☐ | `cargo bench` | `--no-default-features` | 选项 | — |  |
| ☐ | `cargo bench` | `--no-fail-fast` | 选项 | — |  |
| ☐ | `cargo bench` | `--no-run` | 选项 | — |  |
| ☐ | `cargo bench` | `--offline` | 选项 | — |  |
| ☐ | `cargo bench` | `--profile` | 选项 | — |  |
| ☐ | `cargo bench` | `--target` | 选项 | — |  |
| ☐ | `cargo bench` | `--target-dir` | 选项 | — |  |
| ☐ | `cargo bench` | `--test` | 选项 | — |  |
| ☐ | `cargo bench` | `--tests` | 选项 | — |  |
| ☐ | `cargo bench` | `--timings` | 选项 | — |  |
| ☐ | `cargo bench` | `--unit-graph` | 选项 | — |  |
| ☐ | `cargo bench` | `--workspace` | 选项 | — |  |
| ☐ | `cargo bench` | `-F` | 选项 | — |  |
| ✅ | `cargo bench` | `-h` | 选项 | `x bench -h` | bench 帮助对应 x bench -h/--help。 |
| ☐ | `cargo bench` | `-j` | 选项 | — |  |
| ☐ | `cargo bench` | `-m` | 选项 | — |  |
| ☐ | `cargo bench` | `-p` | 选项 | — |  |
| ✅ | `cargo bench` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ✅ | `cargo bench` | `-v` | 选项 | `x -v` | verbose 模式对应 x 全局 -v/--verbose。 |
| ☐ | `cargo bench` | `-Z` | 选项 | — |  |
| ☐ | `cargo build` | `--all` | 选项 | — |  |
| ☐ | `cargo build` | `--all-features` | 选项 | — |  |
| ☐ | `cargo build` | `--all-targets` | 选项 | — |  |
| ☐ | `cargo build` | `--artifact-dir` | 选项 | — |  |
| ☐ | `cargo build` | `--bench` | 选项 | — |  |
| ☐ | `cargo build` | `--benches` | 选项 | — |  |
| ☐ | `cargo build` | `--bin` | 选项 | — |  |
| ☐ | `cargo build` | `--bins` | 选项 | — |  |
| ✅ | `cargo build` | `--color` | 选项 | `x --color` | 调整：颜色模式取值对应 x 全局 --color。 |
| ☐ | `cargo build` | `--config` | 选项 | — |  |
| ☐ | `cargo build` | `--example` | 选项 | — |  |
| ☐ | `cargo build` | `--examples` | 选项 | — |  |
| ☐ | `cargo build` | `--exclude` | 选项 | — |  |
| ☐ | `cargo build` | `--frozen` | 选项 | — |  |
| ☐ | `cargo build` | `--future-incompat-report` | 选项 | — |  |
| ☐ | `cargo build` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo build` | `--keep-going` | 选项 | — |  |
| ☐ | `cargo build` | `--lib` | 选项 | — |  |
| ☐ | `cargo build` | `--locked` | 选项 | — |  |
| ✅ | `cargo build` | `--message-format` | 选项 | `x build --message-format=json` | 调整：cargo --message-format 支持多种格式；X 的 --message-format 仅接受 json 并输出 {ok, diagnostics}。 |
| ☐ | `cargo build` | `--no-default-features` | 选项 | — |  |
| ☐ | `cargo build` | `--offline` | 选项 | — |  |
| ☐ | `cargo build` | `--profile` | 选项 | — |  |
| ✅ | `cargo build` | `--target` | 选项 | `x build --target` | 目标三元组对应 x build --target（调整：仅 host 与列出的 5 个受支持三元组）。 |
| ☐ | `cargo build` | `--target-dir` | 选项 | — |  |
| ☐ | `cargo build` | `--test` | 选项 | — |  |
| ☐ | `cargo build` | `--tests` | 选项 | — |  |
| ☐ | `cargo build` | `--timings` | 选项 | — |  |
| ☐ | `cargo build` | `--unit-graph` | 选项 | — |  |
| ☐ | `cargo build` | `--workspace` | 选项 | — |  |
| ☐ | `cargo build` | `-F` | 选项 | — |  |
| ✅ | `cargo build` | `-h` | 选项 | `x build -h` | build 帮助对应 x build -h/--help。 |
| ☐ | `cargo build` | `-j` | 选项 | — |  |
| ☐ | `cargo build` | `-m` | 选项 | — |  |
| ☐ | `cargo build` | `-p` | 选项 | — |  |
| ✅ | `cargo build` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ✅ | `cargo build` | `-r` | 选项 | `x build --release` | release 构建对应 x build --release（默认发布优化级别 3）。 |
| ✅ | `cargo build` | `-v` | 选项 | `x build -v` | 调整：cargo build -v 输出 verbose 构建信息；x build -v/--verbose 打印编译的 X 文件与 C 编译器命令行。 |
| ☐ | `cargo build` | `-Z` | 选项 | — |  |
| ☐ | `cargo check` | `--all` | 选项 | — |  |
| ☐ | `cargo check` | `--all-features` | 选项 | — |  |
| ☐ | `cargo check` | `--all-targets` | 选项 | — |  |
| ☐ | `cargo check` | `--bench` | 选项 | — |  |
| ☐ | `cargo check` | `--benches` | 选项 | — |  |
| ☐ | `cargo check` | `--bin` | 选项 | — |  |
| ☐ | `cargo check` | `--bins` | 选项 | — |  |
| ✅ | `cargo check` | `--color` | 选项 | `x --color` | 调整：颜色模式取值对应 x 全局 --color。 |
| ☐ | `cargo check` | `--config` | 选项 | — |  |
| ☐ | `cargo check` | `--example` | 选项 | — |  |
| ☐ | `cargo check` | `--examples` | 选项 | — |  |
| ☐ | `cargo check` | `--exclude` | 选项 | — |  |
| ☐ | `cargo check` | `--frozen` | 选项 | — |  |
| ☐ | `cargo check` | `--future-incompat-report` | 选项 | — |  |
| ☐ | `cargo check` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo check` | `--keep-going` | 选项 | — |  |
| ☐ | `cargo check` | `--lib` | 选项 | — |  |
| ☐ | `cargo check` | `--locked` | 选项 | — |  |
| ✅ | `cargo check` | `--message-format` | 选项 | `x check --message-format=json` | 调整：cargo --message-format 支持多种格式；x 仅接受 json 并输出 {ok, diagnostics}。 |
| ☐ | `cargo check` | `--no-default-features` | 选项 | — |  |
| ☐ | `cargo check` | `--offline` | 选项 | — |  |
| ☐ | `cargo check` | `--profile` | 选项 | — |  |
| ☐ | `cargo check` | `--target` | 选项 | — |  |
| ☐ | `cargo check` | `--target-dir` | 选项 | — |  |
| ☐ | `cargo check` | `--test` | 选项 | — |  |
| ☐ | `cargo check` | `--tests` | 选项 | — |  |
| ☐ | `cargo check` | `--timings` | 选项 | — |  |
| ☐ | `cargo check` | `--unit-graph` | 选项 | — |  |
| ☐ | `cargo check` | `--workspace` | 选项 | — |  |
| ☐ | `cargo check` | `-F` | 选项 | — |  |
| ✅ | `cargo check` | `-h` | 选项 | `x check -h` | check 帮助对应 x check -h/--help。 |
| ☐ | `cargo check` | `-j` | 选项 | — |  |
| ☐ | `cargo check` | `-m` | 选项 | — |  |
| ☐ | `cargo check` | `-p` | 选项 | — |  |
| ✅ | `cargo check` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ☐ | `cargo check` | `-r` | 选项 | — |  |
| ✅ | `cargo check` | `-v` | 选项 | `x -v` | verbose 模式对应 x 全局 -v/--verbose。 |
| ☐ | `cargo check` | `-Z` | 选项 | — |  |
| ✅ | `cargo clean` | `--color` | 选项 | `x --color` | 调整：颜色模式取值对应 x 全局 --color。 |
| ☐ | `cargo clean` | `--config` | 选项 | — |  |
| ☐ | `cargo clean` | `--doc` | 选项 | — |  |
| ☐ | `cargo clean` | `--frozen` | 选项 | — |  |
| ☐ | `cargo clean` | `--locked` | 选项 | — |  |
| ☐ | `cargo clean` | `--offline` | 选项 | — |  |
| ☐ | `cargo clean` | `--profile` | 选项 | — |  |
| ☐ | `cargo clean` | `--target` | 选项 | — |  |
| ☐ | `cargo clean` | `--target-dir` | 选项 | — |  |
| ☐ | `cargo clean` | `--workspace` | 选项 | — |  |
| ✅ | `cargo clean` | `-h` | 选项 | `x clean -h` | clean 帮助对应 x clean -h/--help。 |
| ☐ | `cargo clean` | `-m` | 选项 | — |  |
| ✅ | `cargo clean` | `-n` | 选项 | `x clean --dry-run / x clean -n` | 调整：cargo clean -n（--dry-run）只打印不删除；x clean --dry-run（-n 别名）只打印将删除的 XCACHE 路径。 |
| ☐ | `cargo clean` | `-p` | 选项 | — |  |
| ✅ | `cargo clean` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ☐ | `cargo clean` | `-r` | 选项 | — |  |
| ✅ | `cargo clean` | `-v` | 选项 | `x -v` | verbose 模式对应 x 全局 -v/--verbose。 |
| ☐ | `cargo clean` | `-Z` | 选项 | — |  |
| ☐ | `cargo clippy` | `--explain` | 选项 | — |  |
| ☐ | `cargo clippy` | `--fix` | 选项 | — |  |
| ☐ | `cargo clippy` | `--frozen` | 选项 | — |  |
| ☐ | `cargo clippy` | `--locked` | 选项 | — |  |
| ☐ | `cargo clippy` | `--manifest-path` | 选项 | — |  |
| ☐ | `cargo clippy` | `--no-deps` | 选项 | — |  |
| ☐ | `cargo clippy` | `--offline` | 选项 | — |  |
| ☐ | `cargo clippy` | `-A` | 选项 | — |  |
| ☐ | `cargo clippy` | `-D` | 选项 | — |  |
| ☐ | `cargo clippy` | `-F` | 选项 | — |  |
| ✅ | `cargo clippy` | `-h` | 选项 | `x vet -h` | clippy 帮助对应 x vet -h/--help（lint 对应 x vet）。 |
| ✅ | `cargo clippy` | `-V` | 选项 | `x --version` | 打印版本对应 x --version。 |
| ☐ | `cargo clippy` | `-W` | 选项 | — |  |
| ☐ | `cargo config` | `--color` | 选项 | — |  |
| ☐ | `cargo config` | `--config` | 选项 | — |  |
| ☐ | `cargo config` | `--frozen` | 选项 | — |  |
| ☐ | `cargo config` | `--locked` | 选项 | — |  |
| ☐ | `cargo config` | `--offline` | 选项 | — |  |
| ☐ | `cargo config` | `-h` | 选项 | — |  |
| ☐ | `cargo config` | `-q` | 选项 | — |  |
| ☐ | `cargo config` | `-v` | 选项 | — |  |
| ☐ | `cargo config` | `-Z` | 选项 | — |  |
| ☐ | `cargo doc` | `--all` | 选项 | — |  |
| ☐ | `cargo doc` | `--all-features` | 选项 | — |  |
| ☐ | `cargo doc` | `--bin` | 选项 | — |  |
| ☐ | `cargo doc` | `--bins` | 选项 | — |  |
| ✅ | `cargo doc` | `--color` | 选项 | `x --color` | 调整：颜色模式取值对应 x 全局 --color。 |
| ☐ | `cargo doc` | `--config` | 选项 | — |  |
| ✅ | `cargo doc` | `--document-private-items` | 选项 | `x doc --all` | 调整：包含私有项对应 x doc --all（包含未导出声明）。 |
| ☐ | `cargo doc` | `--example` | 选项 | — |  |
| ☐ | `cargo doc` | `--examples` | 选项 | — |  |
| ☐ | `cargo doc` | `--exclude` | 选项 | — |  |
| ☐ | `cargo doc` | `--frozen` | 选项 | — |  |
| ☐ | `cargo doc` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo doc` | `--keep-going` | 选项 | — |  |
| ☐ | `cargo doc` | `--lib` | 选项 | — |  |
| ☐ | `cargo doc` | `--locked` | 选项 | — |  |
| ☐ | `cargo doc` | `--message-format` | 选项 | — |  |
| ☐ | `cargo doc` | `--no-default-features` | 选项 | — |  |
| ☐ | `cargo doc` | `--no-deps` | 选项 | — |  |
| ☐ | `cargo doc` | `--offline` | 选项 | — |  |
| ☐ | `cargo doc` | `--open` | 选项 | — |  |
| ☐ | `cargo doc` | `--output-format` | 选项 | — |  |
| ☐ | `cargo doc` | `--profile` | 选项 | — |  |
| ☐ | `cargo doc` | `--target` | 选项 | — |  |
| ☐ | `cargo doc` | `--target-dir` | 选项 | — |  |
| ☐ | `cargo doc` | `--timings` | 选项 | — |  |
| ☐ | `cargo doc` | `--unit-graph` | 选项 | — |  |
| ☐ | `cargo doc` | `--workspace` | 选项 | — |  |
| ☐ | `cargo doc` | `-F` | 选项 | — |  |
| ✅ | `cargo doc` | `-h` | 选项 | `x doc -h` | doc 帮助对应 x doc -h/--help。 |
| ☐ | `cargo doc` | `-j` | 选项 | — |  |
| ☐ | `cargo doc` | `-m` | 选项 | — |  |
| ☐ | `cargo doc` | `-p` | 选项 | — |  |
| ✅ | `cargo doc` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ☐ | `cargo doc` | `-r` | 选项 | — |  |
| ✅ | `cargo doc` | `-v` | 选项 | `x -v` | verbose 模式对应 x 全局 -v/--verbose。 |
| ☐ | `cargo doc` | `-Z` | 选项 | — |  |
| ☐ | `cargo fetch` | `--color` | 选项 | — |  |
| ☐ | `cargo fetch` | `--config` | 选项 | — |  |
| ☐ | `cargo fetch` | `--frozen` | 选项 | — |  |
| ☐ | `cargo fetch` | `--locked` | 选项 | — |  |
| ☐ | `cargo fetch` | `--offline` | 选项 | — |  |
| ☐ | `cargo fetch` | `--target` | 选项 | — |  |
| ☐ | `cargo fetch` | `-h` | 选项 | — |  |
| ☐ | `cargo fetch` | `-m` | 选项 | — |  |
| ☐ | `cargo fetch` | `-q` | 选项 | — |  |
| ☐ | `cargo fetch` | `-v` | 选项 | — |  |
| ☐ | `cargo fetch` | `-Z` | 选项 | — |  |
| ☐ | `cargo fix` | `--all` | 选项 | — |  |
| ☐ | `cargo fix` | `--all-features` | 选项 | — |  |
| ☐ | `cargo fix` | `--all-targets` | 选项 | — |  |
| ☐ | `cargo fix` | `--allow-dirty` | 选项 | — |  |
| ☐ | `cargo fix` | `--allow-no-vcs` | 选项 | — |  |
| ☐ | `cargo fix` | `--allow-staged` | 选项 | — |  |
| ☐ | `cargo fix` | `--bench` | 选项 | — |  |
| ☐ | `cargo fix` | `--benches` | 选项 | — |  |
| ☐ | `cargo fix` | `--bin` | 选项 | — |  |
| ☐ | `cargo fix` | `--bins` | 选项 | — |  |
| ☐ | `cargo fix` | `--broken-code` | 选项 | — |  |
| ☐ | `cargo fix` | `--color` | 选项 | — |  |
| ☐ | `cargo fix` | `--config` | 选项 | — |  |
| ☐ | `cargo fix` | `--edition` | 选项 | — |  |
| ☐ | `cargo fix` | `--edition-idioms` | 选项 | — |  |
| ☐ | `cargo fix` | `--example` | 选项 | — |  |
| ☐ | `cargo fix` | `--examples` | 选项 | — |  |
| ☐ | `cargo fix` | `--exclude` | 选项 | — |  |
| ☐ | `cargo fix` | `--frozen` | 选项 | — |  |
| ☐ | `cargo fix` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo fix` | `--keep-going` | 选项 | — |  |
| ☐ | `cargo fix` | `--lib` | 选项 | — |  |
| ☐ | `cargo fix` | `--locked` | 选项 | — |  |
| ☐ | `cargo fix` | `--message-format` | 选项 | — |  |
| ☐ | `cargo fix` | `--no-default-features` | 选项 | — |  |
| ☐ | `cargo fix` | `--offline` | 选项 | — |  |
| ☐ | `cargo fix` | `--profile` | 选项 | — |  |
| ☐ | `cargo fix` | `--target` | 选项 | — |  |
| ☐ | `cargo fix` | `--target-dir` | 选项 | — |  |
| ☐ | `cargo fix` | `--test` | 选项 | — |  |
| ☐ | `cargo fix` | `--tests` | 选项 | — |  |
| ☐ | `cargo fix` | `--timings` | 选项 | — |  |
| ☐ | `cargo fix` | `--workspace` | 选项 | — |  |
| ☐ | `cargo fix` | `-F` | 选项 | — |  |
| ☐ | `cargo fix` | `-h` | 选项 | — |  |
| ☐ | `cargo fix` | `-j` | 选项 | — |  |
| ☐ | `cargo fix` | `-m` | 选项 | — |  |
| ☐ | `cargo fix` | `-p` | 选项 | — |  |
| ☐ | `cargo fix` | `-q` | 选项 | — |  |
| ☐ | `cargo fix` | `-r` | 选项 | — |  |
| ☐ | `cargo fix` | `-v` | 选项 | — |  |
| ☐ | `cargo fix` | `-Z` | 选项 | — |  |
| ☐ | `cargo fmt` | `--all` | 选项 | — |  |
| ✅ | `cargo fmt` | `--check` | 选项 | `x fmt --check` | 检查格式是否有差异（有差异退出 1）。 |
| ☐ | `cargo fmt` | `--manifest-path` | 选项 | — |  |
| ☐ | `cargo fmt` | `--message-format` | 选项 | — |  |
| ✅ | `cargo fmt` | `--version` | 选项 | `x version` | 工具版本；调整：x version 打印 X 编译器版本。 |
| ✅ | `cargo fmt` | `-h` | 选项 | `x fmt -h` | fmt 帮助对应 x fmt -h/--help。 |
| ☐ | `cargo fmt` | `-p` | 选项 | — |  |
| ✅ | `cargo fmt` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ✅ | `cargo fmt` | `-v` | 选项 | `x -v` | verbose 模式对应 x 全局 -v/--verbose。 |
| ☐ | `cargo generate-lockfile` | `--color` | 选项 | — |  |
| ☐ | `cargo generate-lockfile` | `--config` | 选项 | — |  |
| ☐ | `cargo generate-lockfile` | `--frozen` | 选项 | — |  |
| ☐ | `cargo generate-lockfile` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo generate-lockfile` | `--locked` | 选项 | — |  |
| ☐ | `cargo generate-lockfile` | `--offline` | 选项 | — |  |
| ☐ | `cargo generate-lockfile` | `--publish-time` | 选项 | — |  |
| ☐ | `cargo generate-lockfile` | `-h` | 选项 | — |  |
| ☐ | `cargo generate-lockfile` | `-m` | 选项 | — |  |
| ☐ | `cargo generate-lockfile` | `-q` | 选项 | — |  |
| ☐ | `cargo generate-lockfile` | `-v` | 选项 | — |  |
| ☐ | `cargo generate-lockfile` | `-Z` | 选项 | — |  |
| ✅ | `cargo help` | `--color` | 选项 | `x --color` | 调整：颜色模式取值对应 x 全局 --color。 |
| ☐ | `cargo help` | `--config` | 选项 | — |  |
| ☐ | `cargo help` | `--frozen` | 选项 | — |  |
| ☐ | `cargo help` | `--locked` | 选项 | — |  |
| ☐ | `cargo help` | `--offline` | 选项 | — |  |
| ☐ | `cargo help` | `-h` | 选项 | — |  |
| ✅ | `cargo help` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ✅ | `cargo help` | `-v` | 选项 | `x -v` | verbose 模式对应 x 全局 -v/--verbose。 |
| ☐ | `cargo help` | `-Z` | 选项 | — |  |
| ☐ | `cargo info` | `--color` | 选项 | — |  |
| ☐ | `cargo info` | `--config` | 选项 | — |  |
| ☐ | `cargo info` | `--frozen` | 选项 | — |  |
| ☐ | `cargo info` | `--index` | 选项 | — |  |
| ☐ | `cargo info` | `--locked` | 选项 | — |  |
| ☐ | `cargo info` | `--offline` | 选项 | — |  |
| ☐ | `cargo info` | `--registry` | 选项 | — |  |
| ☐ | `cargo info` | `-h` | 选项 | — |  |
| ☐ | `cargo info` | `-q` | 选项 | — |  |
| ☐ | `cargo info` | `-v` | 选项 | — |  |
| ☐ | `cargo info` | `-Z` | 选项 | — |  |
| ☐ | `cargo init` | `--bin` | 选项 | — |  |
| ✅ | `cargo init` | `--color` | 选项 | `x --color` | 调整：颜色模式取值对应 x 全局 --color。 |
| ☐ | `cargo init` | `--config` | 选项 | — |  |
| ☐ | `cargo init` | `--edition` | 选项 | — |  |
| ☐ | `cargo init` | `--frozen` | 选项 | — |  |
| ☐ | `cargo init` | `--lib` | 选项 | — |  |
| ☐ | `cargo init` | `--locked` | 选项 | — |  |
| ☐ | `cargo init` | `--name` | 选项 | — |  |
| ☐ | `cargo init` | `--offline` | 选项 | — |  |
| ☐ | `cargo init` | `--registry` | 选项 | — |  |
| ☐ | `cargo init` | `--vcs` | 选项 | — |  |
| ✅ | `cargo init` | `-h` | 选项 | `x init -h` | init 帮助对应 x init -h/--help。 |
| ✅ | `cargo init` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ✅ | `cargo init` | `-v` | 选项 | `x -v` | verbose 模式对应 x 全局 -v/--verbose。 |
| ☐ | `cargo init` | `-Z` | 选项 | — |  |
| — | `cargo install` | `--all-features` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--bin` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--bins` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--branch` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--color` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--config` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--debug` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--example` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--examples` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--frozen` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--git` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--ignore-rust-version` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--index` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--keep-going` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--list` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--locked` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--message-format` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--no-default-features` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--no-track` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--offline` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--path` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--profile` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--registry` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--rev` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--root` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--tag` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--target` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--target-dir` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--timings` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `--version` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `-F` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `-f` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `-h` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `-j` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `-n` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `-q` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `-v` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo install` | `-Z` | 选项 | — | 属于非目标命令 `cargo install`：从 registry 安装 Rust 二进制，属 Cargo 包分发生态，非目标 |
| ☐ | `cargo locate-project` | `--color` | 选项 | — |  |
| ☐ | `cargo locate-project` | `--config` | 选项 | — |  |
| ☐ | `cargo locate-project` | `--frozen` | 选项 | — |  |
| ☐ | `cargo locate-project` | `--locked` | 选项 | — |  |
| ☐ | `cargo locate-project` | `--message-format` | 选项 | — |  |
| ☐ | `cargo locate-project` | `--offline` | 选项 | — |  |
| ☐ | `cargo locate-project` | `--workspace` | 选项 | — |  |
| ☐ | `cargo locate-project` | `-h` | 选项 | — |  |
| ☐ | `cargo locate-project` | `-m` | 选项 | — |  |
| ☐ | `cargo locate-project` | `-q` | 选项 | — |  |
| ☐ | `cargo locate-project` | `-v` | 选项 | — |  |
| ☐ | `cargo locate-project` | `-Z` | 选项 | — |  |
| — | `cargo login` | `--color` | 选项 | — | 属于非目标命令 `cargo login`：crates.io registry 登录与令牌配置，非 X 工具链目标 |
| — | `cargo login` | `--config` | 选项 | — | 属于非目标命令 `cargo login`：crates.io registry 登录与令牌配置，非 X 工具链目标 |
| — | `cargo login` | `--frozen` | 选项 | — | 属于非目标命令 `cargo login`：crates.io registry 登录与令牌配置，非 X 工具链目标 |
| — | `cargo login` | `--locked` | 选项 | — | 属于非目标命令 `cargo login`：crates.io registry 登录与令牌配置，非 X 工具链目标 |
| — | `cargo login` | `--offline` | 选项 | — | 属于非目标命令 `cargo login`：crates.io registry 登录与令牌配置，非 X 工具链目标 |
| — | `cargo login` | `--registry` | 选项 | — | 属于非目标命令 `cargo login`：crates.io registry 登录与令牌配置，非 X 工具链目标 |
| — | `cargo login` | `-h` | 选项 | — | 属于非目标命令 `cargo login`：crates.io registry 登录与令牌配置，非 X 工具链目标 |
| — | `cargo login` | `-q` | 选项 | — | 属于非目标命令 `cargo login`：crates.io registry 登录与令牌配置，非 X 工具链目标 |
| — | `cargo login` | `-v` | 选项 | — | 属于非目标命令 `cargo login`：crates.io registry 登录与令牌配置，非 X 工具链目标 |
| — | `cargo login` | `-Z` | 选项 | — | 属于非目标命令 `cargo login`：crates.io registry 登录与令牌配置，非 X 工具链目标 |
| — | `cargo logout` | `--color` | 选项 | — | 属于非目标命令 `cargo logout`：crates.io registry 登出/移除令牌，非 X 工具链目标 |
| — | `cargo logout` | `--config` | 选项 | — | 属于非目标命令 `cargo logout`：crates.io registry 登出/移除令牌，非 X 工具链目标 |
| — | `cargo logout` | `--frozen` | 选项 | — | 属于非目标命令 `cargo logout`：crates.io registry 登出/移除令牌，非 X 工具链目标 |
| — | `cargo logout` | `--locked` | 选项 | — | 属于非目标命令 `cargo logout`：crates.io registry 登出/移除令牌，非 X 工具链目标 |
| — | `cargo logout` | `--offline` | 选项 | — | 属于非目标命令 `cargo logout`：crates.io registry 登出/移除令牌，非 X 工具链目标 |
| — | `cargo logout` | `--registry` | 选项 | — | 属于非目标命令 `cargo logout`：crates.io registry 登出/移除令牌，非 X 工具链目标 |
| — | `cargo logout` | `-h` | 选项 | — | 属于非目标命令 `cargo logout`：crates.io registry 登出/移除令牌，非 X 工具链目标 |
| — | `cargo logout` | `-q` | 选项 | — | 属于非目标命令 `cargo logout`：crates.io registry 登出/移除令牌，非 X 工具链目标 |
| — | `cargo logout` | `-v` | 选项 | — | 属于非目标命令 `cargo logout`：crates.io registry 登出/移除令牌，非 X 工具链目标 |
| — | `cargo logout` | `-Z` | 选项 | — | 属于非目标命令 `cargo logout`：crates.io registry 登出/移除令牌，非 X 工具链目标 |
| ☐ | `cargo metadata` | `--all-features` | 选项 | — |  |
| ☐ | `cargo metadata` | `--color` | 选项 | — |  |
| ☐ | `cargo metadata` | `--config` | 选项 | — |  |
| ☐ | `cargo metadata` | `--filter-platform` | 选项 | — |  |
| ☐ | `cargo metadata` | `--format-version` | 选项 | — |  |
| ☐ | `cargo metadata` | `--frozen` | 选项 | — |  |
| ☐ | `cargo metadata` | `--locked` | 选项 | — |  |
| ☐ | `cargo metadata` | `--no-default-features` | 选项 | — |  |
| ☐ | `cargo metadata` | `--no-deps` | 选项 | — |  |
| ☐ | `cargo metadata` | `--offline` | 选项 | — |  |
| ☐ | `cargo metadata` | `-F` | 选项 | — |  |
| ☐ | `cargo metadata` | `-h` | 选项 | — |  |
| ☐ | `cargo metadata` | `-m` | 选项 | — |  |
| ☐ | `cargo metadata` | `-q` | 选项 | — |  |
| ☐ | `cargo metadata` | `-v` | 选项 | — |  |
| ☐ | `cargo metadata` | `-Z` | 选项 | — |  |
| ☐ | `cargo new` | `--bin` | 选项 | — |  |
| ✅ | `cargo new` | `--color` | 选项 | `x --color` | 调整：颜色模式取值对应 x 全局 --color。 |
| ☐ | `cargo new` | `--config` | 选项 | — |  |
| ☐ | `cargo new` | `--edition` | 选项 | — |  |
| ☐ | `cargo new` | `--frozen` | 选项 | — |  |
| ☐ | `cargo new` | `--lib` | 选项 | — |  |
| ☐ | `cargo new` | `--locked` | 选项 | — |  |
| ☐ | `cargo new` | `--name` | 选项 | — |  |
| ☐ | `cargo new` | `--offline` | 选项 | — |  |
| ☐ | `cargo new` | `--registry` | 选项 | — |  |
| ☐ | `cargo new` | `--vcs` | 选项 | — |  |
| ✅ | `cargo new` | `-h` | 选项 | `x new -h` | new 帮助对应 x new -h/--help。 |
| ✅ | `cargo new` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ✅ | `cargo new` | `-v` | 选项 | `x -v` | verbose 模式对应 x 全局 -v/--verbose。 |
| ☐ | `cargo new` | `-Z` | 选项 | — |  |
| — | `cargo owner` | `--color` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `--config` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `--frozen` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `--index` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `--locked` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `--offline` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `--registry` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `--token` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `-a` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `-h` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `-l` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `-q` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `-r` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `-v` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo owner` | `-Z` | 选项 | — | 属于非目标命令 `cargo owner`：crate registry 所有者管理，非 X 工具链目标 |
| — | `cargo package` | `--all-features` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--allow-dirty` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--color` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--config` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--exclude` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--exclude-lockfile` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--frozen` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--index` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--keep-going` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--locked` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--message-format` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--no-default-features` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--no-metadata` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--no-verify` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--offline` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--registry` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--target` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--target-dir` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `--workspace` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `-F` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `-h` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `-j` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `-l` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `-m` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `-p` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `-q` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `-v` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| — | `cargo package` | `-Z` | 选项 | — | 属于非目标命令 `cargo package`：为发布 registry 组装 tarball，属包分发生态，非目标 |
| ☐ | `cargo pkgid` | `--color` | 选项 | — |  |
| ☐ | `cargo pkgid` | `--config` | 选项 | — |  |
| ☐ | `cargo pkgid` | `--frozen` | 选项 | — |  |
| ☐ | `cargo pkgid` | `--locked` | 选项 | — |  |
| ☐ | `cargo pkgid` | `--offline` | 选项 | — |  |
| ☐ | `cargo pkgid` | `-h` | 选项 | — |  |
| ☐ | `cargo pkgid` | `-m` | 选项 | — |  |
| ☐ | `cargo pkgid` | `-p` | 选项 | — |  |
| ☐ | `cargo pkgid` | `-q` | 选项 | — |  |
| ☐ | `cargo pkgid` | `-v` | 选项 | — |  |
| ☐ | `cargo pkgid` | `-Z` | 选项 | — |  |
| — | `cargo publish` | `--all-features` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--allow-dirty` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--color` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--config` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--exclude` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--frozen` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--index` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--keep-going` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--locked` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--no-default-features` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--no-verify` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--offline` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--registry` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--target` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--target-dir` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `--workspace` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `-F` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `-h` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `-j` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `-m` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `-n` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `-p` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `-q` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `-v` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo publish` | `-Z` | 选项 | — | 属于非目标命令 `cargo publish`：发布到 crates.io registry，属包注册/分发服务，非 X 工具链目标 |
| — | `cargo read-manifest` | `--color` | 选项 | — | 属于非目标命令 `cargo read-manifest`：cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用 |
| — | `cargo read-manifest` | `--config` | 选项 | — | 属于非目标命令 `cargo read-manifest`：cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用 |
| — | `cargo read-manifest` | `--frozen` | 选项 | — | 属于非目标命令 `cargo read-manifest`：cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用 |
| — | `cargo read-manifest` | `--locked` | 选项 | — | 属于非目标命令 `cargo read-manifest`：cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用 |
| — | `cargo read-manifest` | `--offline` | 选项 | — | 属于非目标命令 `cargo read-manifest`：cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用 |
| — | `cargo read-manifest` | `-h` | 选项 | — | 属于非目标命令 `cargo read-manifest`：cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用 |
| — | `cargo read-manifest` | `-m` | 选项 | — | 属于非目标命令 `cargo read-manifest`：cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用 |
| — | `cargo read-manifest` | `-q` | 选项 | — | 属于非目标命令 `cargo read-manifest`：cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用 |
| — | `cargo read-manifest` | `-v` | 选项 | — | 属于非目标命令 `cargo read-manifest`：cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用 |
| — | `cargo read-manifest` | `-Z` | 选项 | — | 属于非目标命令 `cargo read-manifest`：cargo --list 标注 DEPRECATED（建议改用 cargo metadata --no-deps），不适用 |
| ☐ | `cargo remove` | `--build` | 选项 | — |  |
| ☐ | `cargo remove` | `--color` | 选项 | — |  |
| ☐ | `cargo remove` | `--config` | 选项 | — |  |
| ☐ | `cargo remove` | `--dev` | 选项 | — |  |
| ☐ | `cargo remove` | `--frozen` | 选项 | — |  |
| ☐ | `cargo remove` | `--locked` | 选项 | — |  |
| ☐ | `cargo remove` | `--offline` | 选项 | — |  |
| ☐ | `cargo remove` | `--target` | 选项 | — |  |
| ☐ | `cargo remove` | `-h` | 选项 | — |  |
| ☐ | `cargo remove` | `-m` | 选项 | — |  |
| ☐ | `cargo remove` | `-n` | 选项 | — |  |
| ☐ | `cargo remove` | `-p` | 选项 | — |  |
| ☐ | `cargo remove` | `-q` | 选项 | — |  |
| ☐ | `cargo remove` | `-v` | 选项 | — |  |
| ☐ | `cargo remove` | `-Z` | 选项 | — |  |
| ☐ | `cargo report` | `--color` | 选项 | — |  |
| ☐ | `cargo report` | `--config` | 选项 | — |  |
| ☐ | `cargo report` | `--frozen` | 选项 | — |  |
| ☐ | `cargo report` | `--locked` | 选项 | — |  |
| ☐ | `cargo report` | `--offline` | 选项 | — |  |
| ☐ | `cargo report` | `-h` | 选项 | — |  |
| ☐ | `cargo report` | `-q` | 选项 | — |  |
| ☐ | `cargo report` | `-v` | 选项 | — |  |
| ☐ | `cargo report` | `-Z` | 选项 | — |  |
| ☐ | `cargo run` | `--all-features` | 选项 | — |  |
| ☐ | `cargo run` | `--bin` | 选项 | — |  |
| ✅ | `cargo run` | `--color` | 选项 | `x --color` | 调整：颜色模式取值对应 x 全局 --color。 |
| ☐ | `cargo run` | `--config` | 选项 | — |  |
| ☐ | `cargo run` | `--example` | 选项 | — |  |
| ☐ | `cargo run` | `--frozen` | 选项 | — |  |
| ☐ | `cargo run` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo run` | `--keep-going` | 选项 | — |  |
| ☐ | `cargo run` | `--locked` | 选项 | — |  |
| ☐ | `cargo run` | `--message-format` | 选项 | — |  |
| ☐ | `cargo run` | `--no-default-features` | 选项 | — |  |
| ☐ | `cargo run` | `--offline` | 选项 | — |  |
| ☐ | `cargo run` | `--profile` | 选项 | — |  |
| ☐ | `cargo run` | `--target` | 选项 | — |  |
| ☐ | `cargo run` | `--target-dir` | 选项 | — |  |
| ☐ | `cargo run` | `--timings` | 选项 | — |  |
| ☐ | `cargo run` | `--unit-graph` | 选项 | — |  |
| ☐ | `cargo run` | `-F` | 选项 | — |  |
| ✅ | `cargo run` | `-h` | 选项 | `x run -h` | run 帮助对应 x run -h/--help。 |
| ☐ | `cargo run` | `-j` | 选项 | — |  |
| ☐ | `cargo run` | `-m` | 选项 | — |  |
| ☐ | `cargo run` | `-p` | 选项 | — |  |
| ✅ | `cargo run` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ✅ | `cargo run` | `-r` | 选项 | `x run --release` | release 运行对应 x run --release。 |
| ✅ | `cargo run` | `-v` | 选项 | `x run -v` | 调整：cargo run -v 输出 verbose 输出；x run -v/--verbose 在编译前打印 compile <file>: <commands> 后运行程序。 |
| ☐ | `cargo run` | `-Z` | 选项 | — |  |
| ☐ | `cargo rustc` | `--all-features` | 选项 | — |  |
| ☐ | `cargo rustc` | `--all-targets` | 选项 | — |  |
| ☐ | `cargo rustc` | `--bench` | 选项 | — |  |
| ☐ | `cargo rustc` | `--benches` | 选项 | — |  |
| ☐ | `cargo rustc` | `--bin` | 选项 | — |  |
| ☐ | `cargo rustc` | `--bins` | 选项 | — |  |
| ☐ | `cargo rustc` | `--color` | 选项 | — |  |
| ☐ | `cargo rustc` | `--config` | 选项 | — |  |
| ☐ | `cargo rustc` | `--crate-type` | 选项 | — |  |
| ☐ | `cargo rustc` | `--example` | 选项 | — |  |
| ☐ | `cargo rustc` | `--examples` | 选项 | — |  |
| ☐ | `cargo rustc` | `--frozen` | 选项 | — |  |
| ☐ | `cargo rustc` | `--future-incompat-report` | 选项 | — |  |
| ☐ | `cargo rustc` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo rustc` | `--keep-going` | 选项 | — |  |
| ☐ | `cargo rustc` | `--lib` | 选项 | — |  |
| ☐ | `cargo rustc` | `--locked` | 选项 | — |  |
| ☐ | `cargo rustc` | `--message-format` | 选项 | — |  |
| ☐ | `cargo rustc` | `--no-default-features` | 选项 | — |  |
| ☐ | `cargo rustc` | `--offline` | 选项 | — |  |
| ☐ | `cargo rustc` | `--print` | 选项 | — |  |
| ☐ | `cargo rustc` | `--profile` | 选项 | — |  |
| ☐ | `cargo rustc` | `--target` | 选项 | — |  |
| ☐ | `cargo rustc` | `--target-dir` | 选项 | — |  |
| ☐ | `cargo rustc` | `--test` | 选项 | — |  |
| ☐ | `cargo rustc` | `--tests` | 选项 | — |  |
| ☐ | `cargo rustc` | `--timings` | 选项 | — |  |
| ☐ | `cargo rustc` | `--unit-graph` | 选项 | — |  |
| ☐ | `cargo rustc` | `-F` | 选项 | — |  |
| ☐ | `cargo rustc` | `-h` | 选项 | — |  |
| ☐ | `cargo rustc` | `-j` | 选项 | — |  |
| ☐ | `cargo rustc` | `-m` | 选项 | — |  |
| ☐ | `cargo rustc` | `-p` | 选项 | — |  |
| ☐ | `cargo rustc` | `-q` | 选项 | — |  |
| ☐ | `cargo rustc` | `-r` | 选项 | — |  |
| ☐ | `cargo rustc` | `-v` | 选项 | — |  |
| ☐ | `cargo rustc` | `-Z` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--all-features` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--all-targets` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--bench` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--benches` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--bin` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--bins` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--color` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--config` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--example` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--examples` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--frozen` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--keep-going` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--lib` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--locked` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--message-format` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--no-default-features` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--offline` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--open` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--output-format` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--profile` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--target` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--target-dir` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--test` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--tests` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--timings` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `--unit-graph` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `-F` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `-h` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `-j` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `-m` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `-p` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `-q` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `-r` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `-v` | 选项 | — |  |
| ☐ | `cargo rustdoc` | `-Z` | 选项 | — |  |
| — | `cargo search` | `--color` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| — | `cargo search` | `--config` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| — | `cargo search` | `--frozen` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| — | `cargo search` | `--index` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| — | `cargo search` | `--limit` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| — | `cargo search` | `--locked` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| — | `cargo search` | `--offline` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| — | `cargo search` | `--registry` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| — | `cargo search` | `-h` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| — | `cargo search` | `-q` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| — | `cargo search` | `-v` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| — | `cargo search` | `-Z` | 选项 | — | 属于非目标命令 `cargo search`：crates.io registry 搜索，非 X 工具链目标 |
| ☐ | `cargo test` | `--all` | 选项 | — |  |
| ☐ | `cargo test` | `--all-features` | 选项 | — |  |
| ☐ | `cargo test` | `--all-targets` | 选项 | — |  |
| ☐ | `cargo test` | `--bench` | 选项 | — |  |
| ☐ | `cargo test` | `--benches` | 选项 | — |  |
| ☐ | `cargo test` | `--bin` | 选项 | — |  |
| ☐ | `cargo test` | `--bins` | 选项 | — |  |
| ✅ | `cargo test` | `--color` | 选项 | `x --color` | 调整：颜色模式取值对应 x 全局 --color。 |
| ☐ | `cargo test` | `--config` | 选项 | — |  |
| ☐ | `cargo test` | `--doc` | 选项 | — |  |
| ☐ | `cargo test` | `--example` | 选项 | — |  |
| ☐ | `cargo test` | `--examples` | 选项 | — |  |
| ☐ | `cargo test` | `--exclude` | 选项 | — |  |
| ☐ | `cargo test` | `--frozen` | 选项 | — |  |
| ☐ | `cargo test` | `--future-incompat-report` | 选项 | — |  |
| ☐ | `cargo test` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo test` | `--lib` | 选项 | — |  |
| ☐ | `cargo test` | `--locked` | 选项 | — |  |
| ✅ | `cargo test` | `--message-format` | 选项 | `x test --message-format=json` | 调整：cargo test --message-format 支持多种格式；x test 仅接受 json 摘要。 |
| ☐ | `cargo test` | `--no-default-features` | 选项 | — |  |
| ✅ | `cargo test` | `--no-fail-fast` | 选项 | `x test` | 调整：cargo test --no-fail-fast 失败后仍运行全部测试；x test 默认运行全部测试（不加 -failfast），-failfast 才在首个失败后停止。 |
| ☐ | `cargo test` | `--no-run` | 选项 | — |  |
| ☐ | `cargo test` | `--offline` | 选项 | — |  |
| ☐ | `cargo test` | `--profile` | 选项 | — |  |
| ☐ | `cargo test` | `--target` | 选项 | — |  |
| ☐ | `cargo test` | `--target-dir` | 选项 | — |  |
| ☐ | `cargo test` | `--test` | 选项 | — |  |
| ☐ | `cargo test` | `--tests` | 选项 | — |  |
| ☐ | `cargo test` | `--timings` | 选项 | — |  |
| ☐ | `cargo test` | `--unit-graph` | 选项 | — |  |
| ☐ | `cargo test` | `--workspace` | 选项 | — |  |
| ☐ | `cargo test` | `-F` | 选项 | — |  |
| ✅ | `cargo test` | `-h` | 选项 | `x test -h` | test 帮助对应 x test -h/--help。 |
| ☐ | `cargo test` | `-j` | 选项 | — |  |
| ☐ | `cargo test` | `-m` | 选项 | — |  |
| ☐ | `cargo test` | `-p` | 选项 | — |  |
| ✅ | `cargo test` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ☐ | `cargo test` | `-r` | 选项 | — |  |
| ✅ | `cargo test` | `-v` | 选项 | `x test -v` | 详细输出对应 x test -v/--verbose。 |
| ☐ | `cargo test` | `-Z` | 选项 | — |  |
| ☐ | `cargo tree` | `--all-features` | 选项 | — |  |
| ☐ | `cargo tree` | `--charset` | 选项 | — |  |
| ☐ | `cargo tree` | `--color` | 选项 | — |  |
| ☐ | `cargo tree` | `--config` | 选项 | — |  |
| ☐ | `cargo tree` | `--depth` | 选项 | — |  |
| ☐ | `cargo tree` | `--exclude` | 选项 | — |  |
| ☐ | `cargo tree` | `--frozen` | 选项 | — |  |
| ☐ | `cargo tree` | `--locked` | 选项 | — |  |
| ☐ | `cargo tree` | `--no-dedupe` | 选项 | — |  |
| ☐ | `cargo tree` | `--no-default-features` | 选项 | — |  |
| ☐ | `cargo tree` | `--offline` | 选项 | — |  |
| ☐ | `cargo tree` | `--prefix` | 选项 | — |  |
| ☐ | `cargo tree` | `--prune` | 选项 | — |  |
| ☐ | `cargo tree` | `--target` | 选项 | — |  |
| ☐ | `cargo tree` | `--workspace` | 选项 | — |  |
| ☐ | `cargo tree` | `-d` | 选项 | — |  |
| ☐ | `cargo tree` | `-e` | 选项 | — |  |
| ☐ | `cargo tree` | `-F` | 选项 | — |  |
| ☐ | `cargo tree` | `-f` | 选项 | — |  |
| ☐ | `cargo tree` | `-h` | 选项 | — |  |
| ☐ | `cargo tree` | `-i` | 选项 | — |  |
| ☐ | `cargo tree` | `-m` | 选项 | — |  |
| ☐ | `cargo tree` | `-p` | 选项 | — |  |
| ☐ | `cargo tree` | `-q` | 选项 | — |  |
| ☐ | `cargo tree` | `-v` | 选项 | — |  |
| ☐ | `cargo tree` | `-Z` | 选项 | — |  |
| — | `cargo uninstall` | `--bin` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo uninstall` | `--color` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo uninstall` | `--config` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo uninstall` | `--frozen` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo uninstall` | `--locked` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo uninstall` | `--offline` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo uninstall` | `--root` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo uninstall` | `-h` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo uninstall` | `-p` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo uninstall` | `-q` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo uninstall` | `-v` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| — | `cargo uninstall` | `-Z` | 选项 | — | 属于非目标命令 `cargo uninstall`：卸载 cargo install 的二进制，属 Cargo 包分发生态，非目标 |
| ☐ | `cargo update` | `--color` | 选项 | — |  |
| ☐ | `cargo update` | `--config` | 选项 | — |  |
| ☐ | `cargo update` | `--frozen` | 选项 | — |  |
| ☐ | `cargo update` | `--ignore-rust-version` | 选项 | — |  |
| ☐ | `cargo update` | `--locked` | 选项 | — |  |
| ☐ | `cargo update` | `--offline` | 选项 | — |  |
| ☐ | `cargo update` | `--precise` | 选项 | — |  |
| ☐ | `cargo update` | `--recursive` | 选项 | — |  |
| ☐ | `cargo update` | `-b` | 选项 | — |  |
| ☐ | `cargo update` | `-h` | 选项 | — |  |
| ☐ | `cargo update` | `-m` | 选项 | — |  |
| ☐ | `cargo update` | `-n` | 选项 | — |  |
| ☐ | `cargo update` | `-q` | 选项 | — |  |
| ☐ | `cargo update` | `-v` | 选项 | — |  |
| ☐ | `cargo update` | `-w` | 选项 | — |  |
| ☐ | `cargo update` | `-Z` | 选项 | — |  |
| — | `cargo vendor` | `--color` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `--config` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `--frozen` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `--locked` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `--no-delete` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `--offline` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `--respect-source-config` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `--versioned-dirs` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `-h` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `-m` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `-q` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `-s` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `-v` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo vendor` | `-Z` | 选项 | — | 属于非目标命令 `cargo vendor`：第三方依赖 vendoring（registry 依赖工作流），非目标 |
| — | `cargo verify-project` | `--color` | 选项 | — | 属于非目标命令 `cargo verify-project`：cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用 |
| — | `cargo verify-project` | `--config` | 选项 | — | 属于非目标命令 `cargo verify-project`：cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用 |
| — | `cargo verify-project` | `--frozen` | 选项 | — | 属于非目标命令 `cargo verify-project`：cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用 |
| — | `cargo verify-project` | `--locked` | 选项 | — | 属于非目标命令 `cargo verify-project`：cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用 |
| — | `cargo verify-project` | `--offline` | 选项 | — | 属于非目标命令 `cargo verify-project`：cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用 |
| — | `cargo verify-project` | `-h` | 选项 | — | 属于非目标命令 `cargo verify-project`：cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用 |
| — | `cargo verify-project` | `-m` | 选项 | — | 属于非目标命令 `cargo verify-project`：cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用 |
| — | `cargo verify-project` | `-q` | 选项 | — | 属于非目标命令 `cargo verify-project`：cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用 |
| — | `cargo verify-project` | `-v` | 选项 | — | 属于非目标命令 `cargo verify-project`：cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用 |
| — | `cargo verify-project` | `-Z` | 选项 | — | 属于非目标命令 `cargo verify-project`：cargo --list 标注 DEPRECATED（Cargo issue #14679），不适用 |
| ✅ | `cargo version` | `--color` | 选项 | `x --color` | 调整：颜色模式取值对应 x 全局 --color。 |
| ☐ | `cargo version` | `--config` | 选项 | — |  |
| ☐ | `cargo version` | `--frozen` | 选项 | — |  |
| ☐ | `cargo version` | `--locked` | 选项 | — |  |
| ☐ | `cargo version` | `--offline` | 选项 | — |  |
| ✅ | `cargo version` | `-h` | 选项 | `x version -h` | version 帮助对应 x version -h/--help。 |
| ✅ | `cargo version` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ✅ | `cargo version` | `-v` | 选项 | `x -v` | verbose 模式对应 x 全局 -v/--verbose。 |
| ☐ | `cargo version` | `-Z` | 选项 | — |  |
| — | `cargo yank` | `--color` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `--config` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `--frozen` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `--index` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `--locked` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `--offline` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `--registry` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `--token` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `--undo` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `--version` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `-h` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `-q` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `-v` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| — | `cargo yank` | `-Z` | 选项 | — | 属于非目标命令 `cargo yank`：registry index yank 操作，非 X 工具链目标 |
| ☐ | `rustc` | `--cap-lints` | 选项 | — |  |
| ☐ | `rustc` | `--cfg` | 选项 | — |  |
| ☐ | `rustc` | `--check-cfg` | 选项 | — |  |
| ✅ | `rustc` | `--color` | 选项 | `x --color` | 调整：rustc --color auto\|always\|never 对应 x 全局 --color。 |
| ☐ | `rustc` | `--crate-name` | 选项 | — |  |
| ☐ | `rustc` | `--crate-type` | 选项 | — |  |
| ☐ | `rustc` | `--diagnostic-width` | 选项 | — |  |
| ☐ | `rustc` | `--edition` | 选项 | — | Rust edition 语义无 X 对应。 |
| ✅ | `rustc` | `--emit` | 选项 | `x build --emit / x build -c / x build -S` | 调整：rustc --emit 可选 asm/llvm-bc/obj/link/metadata 等；x build --emit 仅 c\|xir\|exe，另可用 x build -c 产出目标文件、x build -S 产出汇编（其余不可用）。 |
| ✅ | `rustc` | `--error-format` | 选项 | `x build --json / x check --message-format=json` | 诊断格式：调整：X 仅支持人类可读默认与 JSON 两种（--json/--message-format=json），不支持 short；JSON 形状为 {ok, diagnostics}。 |
| ☐ | `rustc` | `--explain` | 选项 | — |  |
| ☐ | `rustc` | `--extern` | 选项 | — |  |
| ☐ | `rustc` | `--force-warn` | 选项 | — |  |
| ✅ | `rustc` | `--json` | 选项 | `x build --json` | 调整：rustc --json 可配置细粒度 JSON 输出；x build --json 输出统一 {ok, diagnostics}。 |
| ✅ | `rustc` | `--out-dir` | 选项 | `x build -o` | 调整：rustc --out-dir <dir> 指定输出目录；x build -o <dir>/ 也写到目录。 |
| ☐ | `rustc` | `--print` | 选项 | — |  |
| ☐ | `rustc` | `--remap-path-prefix` | 选项 | — |  |
| ☐ | `rustc` | `--remap-path-scope` | 选项 | — |  |
| ☐ | `rustc` | `--sysroot` | 选项 | — |  |
| ✅ | `rustc` | `--target` | 选项 | `x build --target` | 调整：X 仅接受 host 与列出的 5 个受支持三元组。 |
| ☐ | `rustc` | `--test` | 选项 | — |  |
| ☐ | `rustc` | `-A` | 选项 | — |  |
| ☐ | `rustc` | `-C` | 选项 | — | rustc -C <OPT>=<VAL> 代码生成选项集合（逐项见 rustc -C 组）；X 仅有 x build --cc/--cflags 等 C 后端参数，无整体对应。 |
| ☐ | `rustc` | `-D` | 选项 | — |  |
| ☐ | `rustc` | `-F` | 选项 | — |  |
| ✅ | `rustc` | `-g` | 选项 | `x build -g` | 调试信息：x build -g/--debug 向 C 编译器追加 -g（调整：无分级 debuginfo）。 |
| ✅ | `rustc` | `-h` | 选项 | `x --help` | rustc -h/--help 打印帮助，对应 x --help（另有 x help）。 |
| ✅ | `rustc` | `-L` | 选项 | `x build -L / x run -L` | 调整：rustc -L [<KIND>=]<PATH> 添加 crate/原生库搜索路径；x build/run -L <dir> 校验目录存在后只向外部 C 编译器转发 -L（原生库搜索；X 的模块导入搜索走 -I/stdlib，无 Rust crate 搜索语义）。 |
| ☐ | `rustc` | `-l` | 选项 | — |  |
| ✅ | `rustc` | `-O` | 选项 | `x build -O` | 优化：rustc -O 等价 -C opt-level=2；x build -O <0\|1\|2\|3\|s> 选择优化级别。 |
| ✅ | `rustc` | `-o` | 选项 | `x build -o` | 输出文件选项对应 x build -o output（x build <file.x> -o output）。 |
| ✅ | `rustc` | `-V` | 选项 | `x --version` | rustc -V/--version 打印版本，对应 x --version（另有 x version）。 |
| ✅ | `rustc` | `-v` | 选项 | `x build -v` | 调整：rustc -v 输出 verbose 信息；x build -v/--verbose 打印 compile <file>: <C 编译器命令行>。 |
| ☐ | `rustc` | `-W` | 选项 | — |  |
| ☐ | `rustc` | `@path` | 选项 | — |  |
| ✅ | `rustc` | `rustc` | 命令 | `x build` | rustc 编译器驱动入口对应 x build（单文件编译 X 源）；选项级差异见 rustc 各行。 |
| — | `rustc -C` | `ar` | 选项 | — | rustc -C help 标注已移除（this option has been removed），不适用 |
| ☐ | `rustc -C` | `code-model` | 选项 | — |  |
| ☐ | `rustc -C` | `codegen-units` | 选项 | — |  |
| ☐ | `rustc -C` | `collapse-macro-debuginfo` | 选项 | — |  |
| ☐ | `rustc -C` | `control-flow-guard` | 选项 | — |  |
| ☐ | `rustc -C` | `debug-assertions` | 选项 | — |  |
| ✅ | `rustc -C` | `debuginfo` | 选项 | `x build -g` | 调整：rustc -C debuginfo 支持 0-2/none/line-* /full 等分级；x build -g/--debug 只向外部 C 编译器追加布尔 -g（无分级 debuginfo）。 |
| ☐ | `rustc -C` | `default-linker-libraries` | 选项 | — |  |
| ☐ | `rustc -C` | `dlltool` | 选项 | — |  |
| ☐ | `rustc -C` | `dwarf-version` | 选项 | — |  |
| ☐ | `rustc -C` | `embed-bitcode` | 选项 | — |  |
| ☐ | `rustc -C` | `extra-filename` | 选项 | — |  |
| ☐ | `rustc -C` | `force-frame-pointers` | 选项 | — |  |
| ☐ | `rustc -C` | `force-unwind-tables` | 选项 | — |  |
| ☐ | `rustc -C` | `help` | 选项 | — |  |
| ☐ | `rustc -C` | `incremental` | 选项 | — |  |
| — | `rustc -C` | `inline-threshold` | 选项 | — | rustc -C help 标注已移除（this option has been removed），不适用 |
| ☐ | `rustc -C` | `instrument-coverage` | 选项 | — |  |
| ☐ | `rustc -C` | `jump-tables` | 选项 | — |  |
| ✅ | `rustc -C` | `link-arg` | 选项 | `x build -Xlinker / x run -Xlinker` | 调整：rustc -C link-arg=<val> 向链接器追加单个参数（可重复）；x build/run -Xlinker <arg> 校验非空后向外部 C 链接器转发单个参数（置于 -o 之后与默认链接库之前）。 |
| ✅ | `rustc -C` | `link-args` | 选项 | `x build -Xlinker / x run -Xlinker` | 调整：rustc -C link-args=<val> 以空格分隔一次追加多个链接器参数；x build/run 需对每个参数重复 -Xlinker <arg>（或经 -Wl, 逗号分隔）。 |
| ☐ | `rustc -C` | `link-dead-code` | 选项 | — |  |
| ☐ | `rustc -C` | `link-self-contained` | 选项 | — |  |
| ☐ | `rustc -C` | `linker` | 选项 | — |  |
| ☐ | `rustc -C` | `linker-features` | 选项 | — |  |
| ☐ | `rustc -C` | `linker-flavor` | 选项 | — |  |
| ☐ | `rustc -C` | `linker-plugin-lto` | 选项 | — |  |
| ☐ | `rustc -C` | `llvm-args` | 选项 | — |  |
| ☐ | `rustc -C` | `lto` | 选项 | — |  |
| ☐ | `rustc -C` | `metadata` | 选项 | — |  |
| ☐ | `rustc -C` | `no-prepopulate-passes` | 选项 | — |  |
| ☐ | `rustc -C` | `no-redzone` | 选项 | — |  |
| — | `rustc -C` | `no-stack-check` | 选项 | — | rustc -C help 标注已移除（this option has been removed），不适用 |
| ☐ | `rustc -C` | `no-vectorize-loops` | 选项 | — |  |
| ☐ | `rustc -C` | `no-vectorize-slp` | 选项 | — |  |
| ✅ | `rustc -C` | `opt-level` | 选项 | `x build -O` | 调整：rustc -C opt-level 可选 0-3/s/z；x build -O <0\|1\|2\|3\|s> 选择外部 C 编译器的优化级别（无 z）。 |
| ☐ | `rustc -C` | `overflow-checks` | 选项 | — |  |
| ☐ | `rustc -C` | `panic` | 选项 | — |  |
| ☐ | `rustc -C` | `passes` | 选项 | — |  |
| ☐ | `rustc -C` | `prefer-dynamic` | 选项 | — |  |
| ☐ | `rustc -C` | `profile-generate` | 选项 | — |  |
| ☐ | `rustc -C` | `profile-use` | 选项 | — |  |
| ☐ | `rustc -C` | `relocation-model` | 选项 | — |  |
| ☐ | `rustc -C` | `relro-level` | 选项 | — |  |
| ☐ | `rustc -C` | `remark` | 选项 | — |  |
| ☐ | `rustc -C` | `rpath` | 选项 | — |  |
| ☐ | `rustc -C` | `save-temps` | 选项 | — |  |
| — | `rustc -C` | `soft-float` | 选项 | — | rustc -C help 标注已移除（this option has been removed），不适用 |
| ☐ | `rustc -C` | `split-debuginfo` | 选项 | — |  |
| ☐ | `rustc -C` | `strip` | 选项 | — |  |
| ☐ | `rustc -C` | `symbol-mangling-version` | 选项 | — |  |
| ☐ | `rustc -C` | `target-cpu` | 选项 | — |  |
| ☐ | `rustc -C` | `target-feature` | 选项 | — |  |
| ☐ | `rustc -C` | `unsafe-allow-abi-mismatch` | 选项 | — |  |
| ☐ | `rustdoc` | `--cap-lints` | 选项 | — |  |
| ☐ | `rustdoc` | `--cfg` | 选项 | — |  |
| ☐ | `rustdoc` | `--check` | 选项 | — |  |
| ☐ | `rustdoc` | `--check-cfg` | 选项 | — |  |
| ☐ | `rustdoc` | `--check-theme` | 选项 | — |  |
| ✅ | `rustdoc` | `--color` | 选项 | `x --color` | 调整：颜色模式对应 x 全局 --color。 |
| ☐ | `rustdoc` | `--crate-name` | 选项 | — |  |
| ☐ | `rustdoc` | `--crate-type` | 选项 | — |  |
| ☐ | `rustdoc` | `--crate-version` | 选项 | — |  |
| ☐ | `rustdoc` | `--default-setting` | 选项 | — |  |
| ☐ | `rustdoc` | `--default-theme` | 选项 | — |  |
| ☐ | `rustdoc` | `--diagnostic-width` | 选项 | — |  |
| ☐ | `rustdoc` | `--disable-minification` | 选项 | — |  |
| ☐ | `rustdoc` | `--display-doctest-warnings` | 选项 | — |  |
| ☐ | `rustdoc` | `--doctest-build-arg` | 选项 | — |  |
| ☐ | `rustdoc` | `--document-hidden-items` | 选项 | — |  |
| ✅ | `rustdoc` | `--document-private-items` | 选项 | `x doc --all` | 调整：包含私有项对应 x doc --all（包含未导出声明）。 |
| ☐ | `rustdoc` | `--edition` | 选项 | — |  |
| ☐ | `rustdoc` | `--emit` | 选项 | — |  |
| ☐ | `rustdoc` | `--enable-index-page` | 选项 | — |  |
| ☐ | `rustdoc` | `--error-format` | 选项 | — |  |
| ☐ | `rustdoc` | `--extern` | 选项 | — |  |
| ☐ | `rustdoc` | `--extern-html-root-takes-precedence` | 选项 | — |  |
| ☐ | `rustdoc` | `--extern-html-root-url` | 选项 | — |  |
| ☐ | `rustdoc` | `--force-warn` | 选项 | — |  |
| ☐ | `rustdoc` | `--generate-link-to-definition` | 选项 | — |  |
| ☐ | `rustdoc` | `--generate-macro-expansion` | 选项 | — |  |
| ☐ | `rustdoc` | `--generate-redirect-map` | 选项 | — |  |
| ☐ | `rustdoc` | `--html-after-content` | 选项 | — |  |
| ☐ | `rustdoc` | `--html-before-content` | 选项 | — |  |
| ☐ | `rustdoc` | `--html-in-header` | 选项 | — |  |
| ☐ | `rustdoc` | `--html-no-source` | 选项 | — |  |
| ☐ | `rustdoc` | `--include-parts-dir` | 选项 | — |  |
| ☐ | `rustdoc` | `--index-page` | 选项 | — |  |
| ☐ | `rustdoc` | `--json` | 选项 | — |  |
| ☐ | `rustdoc` | `--markdown-after-content` | 选项 | — |  |
| ☐ | `rustdoc` | `--markdown-before-content` | 选项 | — |  |
| ☐ | `rustdoc` | `--markdown-css` | 选项 | — |  |
| ☐ | `rustdoc` | `--markdown-no-toc` | 选项 | — |  |
| ☐ | `rustdoc` | `--markdown-playground-url` | 选项 | — |  |
| ☐ | `rustdoc` | `--merge` | 选项 | — |  |
| ☐ | `rustdoc` | `--merge-doctests` | 选项 | — |  |
| ☐ | `rustdoc` | `--no-capture` | 选项 | — |  |
| — | `rustdoc` | `--no-defaults` | 选项 | — | rustdoc --help 标注已移除（removed, see issue #44136），不适用 |
| ☐ | `rustdoc` | `--no-run` | 选项 | — |  |
| ✅ | `rustdoc` | `--output` | 选项 | `x doc -o` | 调整：rustdoc --output 指定输出目录；x doc -o 写单个 Markdown 文件。 |
| ☐ | `rustdoc` | `--parts-out-dir` | 选项 | — |  |
| — | `rustdoc` | `--passes` | 选项 | — | rustdoc --help 标注已移除（removed, see issue #44136），不适用 |
| ☐ | `rustdoc` | `--persist-doctests` | 选项 | — |  |
| ☐ | `rustdoc` | `--playground-url` | 选项 | — |  |
| — | `rustdoc` | `--plugin-path` | 选项 | — | rustdoc --help 标注已移除（removed, see issue #44136），不适用 |
| — | `rustdoc` | `--plugins` | 选项 | — | rustdoc --help 标注已移除（removed, see issue #44136），不适用 |
| ☐ | `rustdoc` | `--read-doc-meta-dir` | 选项 | — |  |
| ☐ | `rustdoc` | `--remap-path-prefix` | 选项 | — |  |
| ☐ | `rustdoc` | `--remap-path-scope` | 选项 | — |  |
| ☐ | `rustdoc` | `--resource-suffix` | 选项 | — |  |
| ☐ | `rustdoc` | `--scrape-examples-output-path` | 选项 | — |  |
| ☐ | `rustdoc` | `--scrape-examples-target-crate` | 选项 | — |  |
| ☐ | `rustdoc` | `--scrape-tests` | 选项 | — |  |
| ☐ | `rustdoc` | `--show-coverage` | 选项 | — |  |
| ☐ | `rustdoc` | `--show-type-layout` | 选项 | — |  |
| ☐ | `rustdoc` | `--sort-modules-by-appearance` | 选项 | — |  |
| ☐ | `rustdoc` | `--static-root-path` | 选项 | — |  |
| ☐ | `rustdoc` | `--sysroot` | 选项 | — |  |
| ☐ | `rustdoc` | `--target` | 选项 | — |  |
| ☐ | `rustdoc` | `--test` | 选项 | — |  |
| ☐ | `rustdoc` | `--test-args` | 选项 | — |  |
| ☐ | `rustdoc` | `--test-builder` | 选项 | — |  |
| ☐ | `rustdoc` | `--test-builder-wrapper` | 选项 | — |  |
| ☐ | `rustdoc` | `--test-run-directory` | 选项 | — |  |
| ☐ | `rustdoc` | `--test-runtool` | 选项 | — |  |
| ☐ | `rustdoc` | `--test-runtool-arg` | 选项 | — |  |
| ☐ | `rustdoc` | `--theme` | 选项 | — |  |
| ☐ | `rustdoc` | `--with-examples` | 选项 | — |  |
| ☐ | `rustdoc` | `--write-doc-meta-dir` | 选项 | — |  |
| ☐ | `rustdoc` | `-A` | 选项 | — |  |
| ☐ | `rustdoc` | `-C` | 选项 | — |  |
| ☐ | `rustdoc` | `-D` | 选项 | — |  |
| ☐ | `rustdoc` | `-e` | 选项 | — |  |
| ☐ | `rustdoc` | `-F` | 选项 | — |  |
| ✅ | `rustdoc` | `-h` | 选项 | `x doc -h` | 帮助对应 x doc -h/--help。 |
| ☐ | `rustdoc` | `-L` | 选项 | — |  |
| ✅ | `rustdoc` | `-o` | 选项 | `x doc -o` | 调整：rustdoc -o 为 --output 的短选项（输出目录）；x doc -o 写单个 Markdown 文件。 |
| — | `rustdoc` | `-r` | 选项 | — | rustdoc --help 标注已移除（removed, see issue #44136），不适用 |
| ✅ | `rustdoc` | `-V` | 选项 | `x --version` | 打印版本对应 x --version。 |
| ☐ | `rustdoc` | `-v` | 选项 | — |  |
| ☐ | `rustdoc` | `-W` | 选项 | — |  |
| ☐ | `rustdoc` | `-w` | 选项 | — |  |
| ☐ | `rustdoc` | `-Z` | 选项 | — |  |
| ☐ | `rustdoc` | `@path` | 选项 | — |  |
| ✅ | `rustdoc` | `rustdoc` | 命令 | `x doc` | 文档生成器入口；调整：rustdoc 生成 HTML/JSON 文档，x doc 从 .x 源生成 Markdown。 |
| ☐ | `rustfmt` | `--backup` | 选项 | — |  |
| ✅ | `rustfmt` | `--check` | 选项 | `x fmt --check` | 检查格式是否有差异（有差异退出 1）。 |
| ✅ | `rustfmt` | `--color` | 选项 | `x --color` | 调整：颜色模式对应 x 全局 --color。 |
| ☐ | `rustfmt` | `--config` | 选项 | — |  |
| ☐ | `rustfmt` | `--config-path` | 选项 | — |  |
| ☐ | `rustfmt` | `--edition` | 选项 | — |  |
| ✅ | `rustfmt` | `--emit` | 选项 | `x fmt -w / x fmt` | 调整：rustfmt --emit files 写回文件、stdout 输出到标准输出；x fmt 默认输出到 stdout，-w/--write 原地写回文件。 |
| ☐ | `rustfmt` | `--print-config` | 选项 | — |  |
| ☐ | `rustfmt` | `--style-edition` | 选项 | — |  |
| ✅ | `rustfmt` | `-h` | 选项 | `x fmt -h` | 帮助对应 x fmt -h/--help。 |
| ✅ | `rustfmt` | `-l` | 选项 | `x fmt -l` | 列出格式将变化的文件（有差异退出 1）。 |
| ✅ | `rustfmt` | `-q` | 选项 | `x -q` | quiet 模式对应 x 全局 -q/--quiet。 |
| ✅ | `rustfmt` | `-V` | 选项 | `x --version` | 打印版本对应 x --version。 |
| ✅ | `rustfmt` | `-v` | 选项 | `x -v` | verbose 模式对应 x 全局 -v/--verbose。 |
| ✅ | `rustfmt` | `rustfmt` | 命令 | `x fmt` | 格式化器入口；x fmt 与其共名行为对应（stdin/文件、-l/-w/--check 等）。 |
