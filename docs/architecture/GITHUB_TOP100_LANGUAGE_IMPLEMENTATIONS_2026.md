# GitHub Top 100 编程语言实现分析 2026

**第二个透镜：社区采用度 · 与 TIOBE 搜索热度交叉验证**

| 项 | 值 |
|---|---|
| 快照日期 | 2026-12-08 |
| 候选池 | 211 个语言实现项目（另列 44 个排除项及理由） |
| 排名口径 | GitHub REST API `stargazers_count` 降序；并列按 `full_name` 升序 |
| 截断边界 | #100 `marcobambini/gravity` 4,597 ★；#101 `janet-lang/janet` 4,506 ★ |
| 证据分布 | S 24 · D 75 · B 1（定义见 §1.5） |
| 配套文档 | [COMPILER_ARCHITECTURE_2026.md](./COMPILER_ARCHITECTURE_2026.md) v2.0（设计结论）、[TIOBE_COMPILER_ANALYSIS_2026.md](./TIOBE_COMPILER_ANALYSIS_2026.md)（第一轮证据） |
| 原始数据 | [data/candidates_2026-12-08.json](./data/candidates_2026-12-08.json)、[data/github_top100_2026-12-08.json](./data/github_top100_2026-12-08.json)、[data/github_raw_2026-12-08.json](./data/github_raw_2026-12-08.json) |
| 性质 | 证据分析；不修改编译器代码、`examples/`、`CLAUDE.md` 或 `ARCHITECTURE_REVIEW.md` |

> **排名不是质量排名。** Star 衡量“社区关注”，受营销、教程、历史积累与品牌影响。本文用 Star 选样本，不用 Star 判优劣；架构判断一律回到源码路径与证据等级。

---

## 目录

- [第 1 章 方法与范围](#第-1-章-方法与范围)
- [第 2 章 Top 100 全表](#第-2-章-top-100-全表)
- [第 3 章 Top 20 深读](#第-3-章-top-20-深读)
- [第 4 章 80 个抽样聚合](#第-4-章-80-个抽样聚合)
- [第 5 章 与 TIOBE 第一轮的交叉验证](#第-5-章-与-tiobe-第一轮的交叉验证)
- [第 6 章 对 X 的 15 条发现](#第-6-章-对-x-的-15-条发现)
- [附录 A：候选池与排除清单](#附录-a候选池与排除清单)
- [附录 B：数据源与复现](#附录-b数据源与复现)
- [附录 C：类别与维度定义](#附录-c类别与维度定义)
- [附录 D：术语](#附录-d术语)

---

## 第 1 章 方法与范围

### 1.1 为什么需要第二个透镜

第一轮用 TIOBE Top 100 语言回答“世界上有哪些编译器实现路径”。TIOBE 的单位是**语言**，指标是搜索热度；它无法回答“开发者实际把哪些实现放进收藏夹、写进项目”。

第二轮改用 GitHub 项目作为单位、Star 作为排序信号。两个透镜的分工：

| 透镜 | 单位 | 信号 | 能回答 | 不能回答 |
|---|---|---|---|---|
| TIOBE 2026-12 | 语言 | 搜索热度 | 语言生态的广度、家族谱系 | 哪个实现被实际采用 |
| GitHub Top 100 | 仓库 | Star 关注度 | 实现层面的共识、工具链期待、社区入口 | 编译器内部质量、性能、正确性 |

两轮排名**不可直接比较**：一种语言可以有多个实现（Python 在榜 5 个），一个实现也可以服务多种语言（GraalVM、Roslyn）。本文只在“实现家族/机制”层面做交叉验证。

### 1.2 候选池构建

候选池目标 200–350 个，实际 **211 个**。四类来源合并、去重、人工复核：

| 来源 | 做法 | 贡献 |
|---|---|---|
| 第一轮已覆盖 | TIOBE 文档的约 40 个开源代表 + 10 个家族代表 | 保证两轮可比 |
| GitHub topic 搜索 | `programming-language`、`compiler`、`interpreter`、`virtual-machine`、`transpiler` 各取 Star 前 100 | 发现未预置的新项目 |
| 已知官方实现 | Go、Rust、Zig、Swift、Kotlin、CPython、Node、Deno、Bun、TypeScript、OpenJDK、GraalVM、.NET、Roslyn 等 | 补足未打 topic 的大项目 |
| 替代/多实现 | PyPy、RustPython、MicroPython、JRuby、TruffleRuby、IronPython、Mono、GraalPy、HHVM、mruby、Artichoke | 支撑“多实现/一致性”分析 |

每个候选在 `data/candidates_2026-12-08.json` 中记录：`full_name`、`language_implemented`、`category`、`sources`、`inclusion_note`、星数/复刻数、GitHub `language`、`archived`、`created_at`、`pushed_at`、`description`。

### 1.3 纳入与排除

**纳入标准（须同时满足）**：

1. 仓库的**主要产物**是某个编程语言的编译器、解释器、VM 或运行时，不是库/框架/IDE/包管理器。
2. 目标语言是通用/脚本/系统/函数式/JVM/CLR/JS/Wasm 类语言，有独立语言规范或实现边界。
3. 仓库公开可访问，默认分支含实现源码（不是仅文档/规范/教程）。
4. 官方实现、独立实现、替代实现、字节码 VM 均可；monorepo 按一个项目计。
5. 归档项目可纳入，但必须标注 `archived` 与最后活跃时间。

**排除类别（44 项，详见附录 A）**：

| 排除项 | 例子 | 理由 |
|---|---|---|
| 编译器基础设施 | LLVM/MLIR、Cranelift、QBE、Binaryen、wasm-tools、wabt | 不是某一语言的实现；作为“后端/IR”在第一轮已分析 |
| awesome/教程/书/课程 | awesome-compilers、craftinginterpreters | 不是实现项目 |
| 纯库/框架/IDE | tree-sitter、ANTLR、rust-analyzer、Biome、Prettier、esbuild、VS Code、Neovim | 不是语言运行时/编译器主体 |
| 专域语言 | SQL、HDL、Solidity、Lean/Coq/Agda/Idris/F*/Dafny、Nix、Dhall、Jsonnet、CUE、Starlark、Typst | 严格范围只收通用语言实现 |
| 浏览器/游戏引擎 monorepo | WebKit、Gecko、Chromium、Godot | 主体不是语言实现；其 JS/GDScript 组件作为“组件案例”注记，不参与 Star 排名 |
| 仅规范/文档 | csharplang、tc39 提案 | 无实现 |

**边界案例与判定**（每个都写入候选 JSON 的 `inclusion_note`）：

| 项目 | 判定 | 理由 |
|---|---|---|
| `microsoft/TypeScript` | 纳入 | 官方 TypeScript 编译器；2026 年检查器/发射器在 `tsc/`（Go），JS 包是 API 传输层 |
| `microsoft/typescript-go` | 纳入但标注归档 | TypeScript 7 原生移植的暂存仓库；已归档，开发并入 `microsoft/TypeScript` |
| `nodejs/node`、`denoland/deno`、`oven-sh/bun` | 纳入 | JS/TS 运行时，含语言前端、模块系统与执行引擎 |
| `v8/v8`、`meta/hermes`、`bellard/quickjs` | 纳入 | 独立 JS 引擎/运行时 |
| `wasmtime`、`wasmer`、`WasmEdge`、`wasm3`、`wazero`、`wasm-micro-runtime` | 纳入 | WebAssembly 运行时/VM，有独立验证器、编译器、执行器 |
| `tinygo-org/tinygo`、`gopherjs`、`traefik/yaegi` | 纳入 | Go 的替代编译器/解释器 |
| `rui314/chibicc`、`rui314/8cc`、`kanaka/mal` | 纳入（教学/参考） | 完整语言实现，虽以教学为目的；单独标注类别，避免与生产编译器混算 |
| `modular/modular` | 纳入但证据 B | 仓库含 Mojo 标准库与 MAX 运行时，Mojo 编译器闭源；Star 高不代表架构公开 |
| Bash、Austral、Hare、Jai | 排除 | 官方仓库不在 GitHub（Savannah/GitLab/sr.ht）或闭源，无法按 GitHub Star 公平排名 |

### 1.4 星数快照与排序

- 数据源：GitHub REST API（`gh api repos/{owner}/{repo}`），抓取时间 2026-12-08。
- 字段：`stargazers_count`、`forks_count`、`language`、`archived`、`created_at`、`pushed_at`、`description`、`default_branch`、`topics`。
- 排序：`stargazers_count` 降序；并列按 `full_name` 升序（本快照无并列）。
- 截断：#100 `marcobambini/gravity` 4,597 ★；#101 `janet-lang/janet` 4,506 ★；#102–#105 记录在 JSON 的 `boundary` 字段。
- 星数是**时点值**，会随月份变化；本文不追更，复现命令见附录 B。
- 归档项目：Top 100 中仅 `microsoft/typescript-go` 为 `archived=true`；其 Star 仍按快照计入，但在架构注记中说明。

### 1.5 证据等级与阅读方法

| 等级 | 含义 | 本轮用法 | 数量 |
|---|---|---|---|
| S | 读了仓库中的关键源码文件/目录，结论带仓库内路径 | Top 20（Mojo 为 B）+ 5 个补充源码复核（Elixir、typescript-go、OpenJDK、Graal、ChezScheme） | 24 |
| D | 读了 README/官方文档/源码树顶层结构 | 其余 75 个抽样项目 | 75 |
| B | 只能从元数据/产物/行为推断 | 不透明/部分开源项目（Mojo） | 1 |
| C | 无公开实现资料 | 严格范围内未使用 | 0 |

**Top 20 深读方法**：用 GitHub API 的 `git/trees?recursive=1` 列目录，再用 `contents/{path}` 取关键文件前 260 行；不整仓 clone。每个项目至少读：入口/driver、1 个 IR/字节码/类型定义、1 个后端或运行时路径、README/设计文档。

**80 个抽样方法**：README + 顶层源码树 + `languages` 统计 + 最近提交；不逐行阅读。每条架构注记都能回溯到仓库目录名或 README 事实。

**半深读**：Top 20 以 JS/系统语言为主，另从 21–100 选 Elixir（函数式/BEAM）、OpenJDK（JVM/JIT）、Graal（图 IR/Truffle）、ChezScheme（nanopass/自举），并加入榜外的 SWI-Prolog（逻辑语言），用于覆盖 Top 20 缺失的家族。`microsoft/typescript-go` 作为归档/迁移案例单独复核源码树，不另写完整 profile。

### 1.6 局限

1. **Star ≠ 质量/活跃度**：营销、教程、品牌与历史积累会放大 Star。`mal`（10,783 ★）是教学项目，`chibicc`（12,028 ★）是教学编译器；`ChezScheme`（7,394 ★）的架构复杂度远高于多个更高星项目。
2. **候选池是“已知实现全集”的近似**：人工复核能覆盖主流与常见替代实现，但不可能穷尽 GitHub 全量；漏项在附录 A 说明。
3. **monorepo 语言误判**：GitHub 的 `language` 字段按字节数统计，常把 C++ 引擎标成 JavaScript、把 Go 编译器标成 TypeScript；本文以源码树/README 为准。
4. **API tree 截断**：超大仓库的递归 tree 会截断；改用 `contents` 逐目录读取，仍可能有遗漏。
5. **快照时点**：2026-12-08 的 Star 与目录结构；2026 年多处仓库发生重构（TypeScript→Go、V 移除 V1、Julia 拆分 Compiler/JuliaLowering/JuliaSyntax、Bun 迁 Rust、Deno core 移 `libs/core`），旧路径会失效。
6. **排名口径的边界**：按 Star 取前 100 会系统性排除“低星但架构独特”的项目（如榜外的 Janet、Koka、SWI-Prolog），本文用半深读与第一轮家族分析补足。

---

## 第 2 章 Top 100 全表

### 2.1 表 A：排名、语言与类别

> 星数为 2026-12-08 快照；证据等级见 §1.5；类别定义见附录 C。

| # | 仓库 | Stars | 实现的语言 | 实现语言 | 类别 | 证据 | 一句话架构注记 |
|---:|---|---:|---|---|---|---|---|
| 1 | [golang/go](https://github.com/golang/go) | 139,562 | Go | Go | 官方实现 | S | gc 编译器：noder→typecheck→inline/escape→SSA→obj，运行时自带调度器与三色 GC。 |
| 2 | [nodejs/node](https://github.com/nodejs/node) | 123,666 | JavaScript | C++/JavaScript | 运行时/VM | S | Node 是 V8 嵌入层；V8 用 Ignition+Sparkplug+Maglev+Turbofan/Turboshaft 分层执行，Map 隐藏类。 |
| 3 | [rust-lang/rust](https://github.com/rust-lang/rust) | 122,553 | Rust | Rust | 官方实现 | S | 查询驱动编译器的标杆：HIR/MIR 多层、增量 dep-graph、trait 求解与单态化，后端 LLVM。 |
| 4 | [microsoft/TypeScript](https://github.com/microsoft/TypeScript) | 112,029 | TypeScript | Go（tsc/）+ TypeScript（JS API） | 官方实现 | S | 2026 年官方编译器迁至 Go（tsc/internal），JS 包变为同步子进程/Wasip1-Wasm 传输层。 |
| 5 | [denoland/deno](https://github.com/denoland/deno) | 109,158 | TypeScript, JavaScript | Rust | 运行时/VM | S | deno_core 以 Op 系统桥接 Rust 与 V8；SWC 转译 TS/JSX，类型检查另跑 tsc 并缓存。 |
| 6 | [oven-sh/bun](https://github.com/oven-sh/bun) | 97,369 | JavaScript, TypeScript | Rust（+Zig/C++ 历史） | 运行时/VM | S | Rust workspace：sema/bundler/install/aot，保留 JavaScriptCore 执行；bun build --compile 走 AOT 管线。 |
| 7 | [python/cpython](https://github.com/python/cpython) | 78,051 | Python | C | 官方实现 | S | PEG 解析→AST→CFG→字节码；ceval 计算跳转；Python/jit.c 提供 copy-and-patch 分层 JIT。 |
| 8 | [swiftlang/swift](https://github.com/swiftlang/swift) | 70,688 | Swift | C++ | 官方实现 | S | AST→SIL→SIL 优化（OSSA）→IRGen→LLVM；ARC 在 SIL 层插入 retain/release。 |
| 9 | [PowerShell/PowerShell](https://github.com/PowerShell/PowerShell) | 56,441 | PowerShell | C# | 官方实现 | S | Parser→AST→Compiler 生成表达式树；LightCompiler 生成栈机指令，热代码交给 DLR 编译。 |
| 10 | [JetBrains/kotlin](https://github.com/JetBrains/kotlin) | 53,805 | Kotlin | Kotlin | 官方实现 | S | K2 前端 FIR 完成解析与检查，Fir2Ir 转 IR，后端分别生成 JVM 字节码、JS、Native、Wasm。 |
| 11 | [JuliaLang/julia](https://github.com/JuliaLang/julia) | 49,328 | Julia | Julia/C++ | 官方实现 | S | 多重派发驱动特化：类型推断产出 SSA IR，LLVM JIT；顶层与未编译路径走解释器。 |
| 12 | [babel/babel](https://github.com/babel/babel) | 44,089 | JavaScript, TypeScript | TypeScript/JavaScript | 转译器 | S | 纯 AST 转译器：parse→traverse/transform→generate，无类型检查与运行时。 |
| 13 | [ziglang/zig](https://github.com/ziglang/zig) | 43,636 | Zig | Zig | 官方实现 | S | Sema 把 ZIR 语义化为 AIR，代码生成消费 AIR；自带 x86_64 后端并保留 LLVM 后端。 |
| 14 | [php/php-src](https://github.com/php/php-src) | 41,900 | PHP | C | 官方实现 | S | re2c/Lemon 解析→AST→zend_compile 生成 opcodes；Zend VM 执行，opcache JIT 编译热点。 |
| 15 | [nushell/nushell](https://github.com/nushell/nushell) | 41,350 | Nushell | Rust | 官方实现 | S | nu-protocol 定义 IrBlock/Instruction，nu-engine 的 eval_ir 解释执行；值语义面向表格数据。 |
| 16 | [vlang/v](https://github.com/vlang/v) | 38,213 | V | V | 官方实现 | S | V3 编译器：vlib/v/types/checker.v 检查，mir 与 ssa 分层，后端含 C、amd64 原生、自举 V、Wasm。 |
| 17 | [fish-shell/fish-shell](https://github.com/fish-shell/fish-shell) | 34,700 | Fish | Rust | 官方实现 | S | 手写解析器产出 AST，parse_execution 直接遍历求值；Rust 重写后无字节码层。 |
| 18 | [swc-project/swc](https://github.com/swc-project/swc) | 34,223 | JavaScript, TypeScript | Rust | 转译器 | S | Rust 版 JS/TS 工具链：swc_ecma_parser/ast/transforms/codegen/minifier，按 crate 组合。 |
| 19 | [carbon-language/carbon-lang](https://github.com/carbon-language/carbon-lang) | 34,014 | Carbon | C++ | 新语言 | S | 实验性工具链：lex→parse→check 生成 SemIR，lower 直接下降 LLVM IR；与 C++ 互操作是核心目标。 |
| 20 | [modular/modular](https://github.com/modular/modular) | 30,261 | Mojo | Mojo/Python/C++ | 新语言 | B | 仓库主体是 MAX 推理服务与 Mojo 标准库；Mojo 编译器未开源，架构结论只能到 B 级。 |
| 21 | [elixir-lang/elixir](https://github.com/elixir-lang/elixir) | 26,855 | Elixir | Elixir/Erlang | 官方实现 | S | Elixir 编译器是 Erlang 后端前端：elixir_expand 宏展开，elixir_erl 翻译为 Erlang AST 后交给 compile。 |
| 22 | [microsoft/typescript-go](https://github.com/microsoft/typescript-go) | 26,033 | TypeScript | Go | 替代实现 | S | TypeScript 7 原生移植的归档暂存库；已并入 microsoft/TypeScript 的 tsc/ 目录，本行仅作历史快照。 |
| 23 | [v8/v8](https://github.com/v8/v8) | 25,363 | JavaScript | C++ | 运行时/VM | D | Ignition 解释器+Sparkplug/Maglev/Turbofan/Turboshaft；隐藏类与内联缓存是动态语言优化的核心。 |
| 24 | [ruby/ruby](https://github.com/ruby/ruby) | 23,902 | Ruby | Ruby/C/Rust | 官方实现 | D | MRI：parse.y→AST→iseq；YJIT 用 Rust 生成机器码，GC 支持对象压缩。 |
| 25 | [oxc-project/oxc](https://github.com/oxc-project/oxc) | 23,853 | JavaScript, TypeScript | Rust | 转译器 | D | Rust 实现的 JS/TS 工具集，强调解析与 lint 吞吐；不含运行时。 |
| 26 | [openjdk/jdk](https://github.com/openjdk/jdk) | 23,614 | Java | Java/C++ | 官方实现 | S | javac 前端产出 ClassFile；HotSpot 模板解释器+C1/C2 分层编译，多种低暂停 GC。 |
| 27 | [RustPython/RustPython](https://github.com/RustPython/RustPython) | 22,535 | Python | Rust | 替代实现 | D | Rust 重写的 Python 解释器，目标是 CPython 3 兼容与可嵌入；栈式字节码执行。 |
| 28 | [micropython/micropython](https://github.com/micropython/micropython) | 22,272 | Python | C | 替代实现 | D | 面向微控制器的 Python 子集：紧凑字节码、可移植端口层、内置 GC。 |
| 29 | [gleam-lang/gleam](https://github.com/gleam-lang/gleam) | 22,197 | Gleam | Rust | 官方实现 | D | Rust 编写的 Gleam 编译器，后端生成 Erlang 或 JavaScript，复用宿主运行时与 GC。 |
| 30 | [oracle/graal](https://github.com/oracle/graal) | 21,769 | Java, JavaScript, Ruby, Python | Java | 运行时/VM | S | Graal 编译器以图 IR 分阶段优化；Truffle 用 AST 解释器+部分求值；Native Image 做 AOT。 |
| 31 | [wasmerio/wasmer](https://github.com/wasmerio/wasmer) | 21,280 | WebAssembly | Rust | 运行时/VM | D | 多后端 Wasm 运行时：Cranelift/LLVM/Singlepass，另有解释器；以库与 CLI 形式嵌入。 |
| 32 | [dotnet/roslyn](https://github.com/dotnet/roslyn) | 20,809 | C#, VB.NET | C# | 官方实现 | D | C#/VB 编译器即平台：语法树、语义模型、分析器与代码修复 API 全部公开。 |
| 33 | [crystal-lang/crystal](https://github.com/crystal-lang/crystal) | 20,537 | Crystal | Crystal | 官方实现 | D | Ruby 风格语法+全局类型推断，编译为 LLVM 原生代码；Boehm 风格 GC。 |
| 34 | [bytecodealliance/wasmtime](https://github.com/bytecodealliance/wasmtime) | 18,959 | WebAssembly | Rust | 运行时/VM | D | Wasm 运行时：Cranelift 将 Wasm 降为 CLIF 再生成机器码；组件模型与 WASI 的主要实现。 |
| 35 | [meta/hhvm](https://github.com/meta/hhvm) | 18,690 | PHP, Hack | C++ | 替代实现 | D | PHP/Hack 的高性能实现：HackC 前端、HHBC 字节码、JIT 后端；与 PHP 生态部分兼容。 |
| 36 | [dotnet/runtime](https://github.com/dotnet/runtime) | 18,490 | C#, F#, VB.NET | C#/C++ | 官方实现 | D | .NET 运行时：RyuJIT、NativeAOT、解释器与分层编译；BCL 与 GC 同仓。 |
| 37 | [nim-lang/Nim](https://github.com/nim-lang/Nim) | 18,428 | Nim | Nim | 官方实现 | D | Nim 编译器把类型化 AST 生成 C/C++/JS；默认 ARC/ORC 确定性内存管理。 |
| 38 | [tinygo-org/tinygo](https://github.com/tinygo-org/tinygo) | 18,197 | Go | Go | 替代实现 | D | 复用 Go 前端与 SSA，换 LLVM 后端面向微控制器与 Wasm；运行时裁剪。 |
| 39 | [AssemblyScript/assemblyscript](https://github.com/AssemblyScript/assemblyscript) | 18,050 | AssemblyScript | TypeScript | 新语言 | D | TypeScript 子集编译为 Wasm；自带编译器用 TS 编写，依赖 Binaryen 生成 Wasm。 |
| 40 | [exaloop/codon](https://github.com/exaloop/codon) | 16,873 | Python, Codon | Python/C++ | 新语言 | D | Python 语法的 AOT 编译器，面向高性能与 GPU；类型推断后下降 LLVM。 |
| 41 | [jashkenas/coffeescript](https://github.com/jashkenas/coffeescript) | 16,599 | CoffeeScript | CoffeeScript/JavaScript | 转译器 | D | CoffeeScript 到 JavaScript 的经典转译器；无类型检查与运行时。 |
| 42 | [Nuitka/Nuitka](https://github.com/Nuitka/Nuitka) | 15,273 | Python | Python | 转译器 | D | 把 Python 模块编译为 C，再交给系统编译器；复用 CPython C-API 与对象模型。 |
| 43 | [scala/scala](https://github.com/scala/scala) | 14,548 | Scala | Scala/Java | 官方实现 | D | Scala 2 编译器：nsc 前端与后端生成 JVM 字节码；隐式与类型推断是前端难点。 |
| 44 | [gopherjs/gopherjs](https://github.com/gopherjs/gopherjs) | 13,208 | Go | Go | 转译器 | D | 把 Go 编译为 JavaScript，含 goroutine 调度与 GC 的 JS 模拟层。 |
| 45 | [odin-lang/Odin](https://github.com/odin-lang/Odin) | 12,485 | Odin | Odin/C++ | 官方实现 | D | 数据导向的系统语言；手动内存管理，LLVM 后端，强调编译期元编程。 |
| 46 | [erlang/otp](https://github.com/erlang/otp) | 12,377 | Erlang | Erlang/C | 官方实现 | D | Erlang 编译器+运行时：BEAM 字节码、轻量进程、每进程 GC 与热更新。 |
| 47 | [rui314/chibicc](https://github.com/rui314/chibicc) | 12,028 | C | C | 教学/参考 | D | 教学型 C11 编译器：手写 lexer/parser，直接生成 x86-64 汇编，代码量小、可读性高。 |
| 48 | [mono/mono](https://github.com/mono/mono) | 11,478 | C#, CLI | C#/C | 替代实现 | D | .NET Framework 的开源实现：C# 编译器、CLR 运行时、JIT/AOT 与多平台支持。 |
| 49 | [meta/hermes](https://github.com/meta/hermes) | 11,471 | JavaScript | C++ | 运行时/VM | D | 为 React Native 优化的 JS 引擎：预编译字节码、低启动开销；Static Hermes 增加 AOT。 |
| 50 | [gcc-mirror/gcc](https://github.com/gcc-mirror/gcc) | 11,403 | C, C++, Fortran, Ada, Go | C++ | 官方实现 | D | GCC 多语言前端+中端 GIMPLE+后端 RTL；插件与多目标支持成熟。 |
| 51 | [dart-lang/sdk](https://github.com/dart-lang/sdk) | 11,375 | Dart | Dart/C++ | 官方实现 | D | CFE 产出 Kernel IR；VM 走 JIT/AOT，Web 后端生成 JS/Wasm；分析器与编译器共享前端。 |
| 52 | [bellard/quickjs](https://github.com/bellard/quickjs) | 11,174 | JavaScript | C | 运行时/VM | D | 小型可嵌入 JS 引擎：无 JIT，字节码解释器+引用计数；启动快、体积小。 |
| 53 | [clojure/clojure](https://github.com/clojure/clojure) | 10,997 | Clojure | Java | 官方实现 | D | Clojure 编译器在 JVM 上把形式编译为字节码；持久数据结构与 STM 是语言核心。 |
| 54 | [cython/cython](https://github.com/cython/cython) | 10,914 | Python, Cython | Python/Cython | 转译器 | D | Python 超集转译为 C/C++ 扩展模块；可声明 C 类型以获得接近原生的性能。 |
| 55 | [WasmEdge/WasmEdge](https://github.com/WasmEdge/WasmEdge) | 10,880 | WebAssembly | C++ | 运行时/VM | D | 面向边缘与云原生的 Wasm 运行时；解释器+LLVM AOT，支持 WASI 与扩展。 |
| 56 | [kanaka/mal](https://github.com/kanaka/mal) | 10,783 | Lisp | 多语言 | 教学/参考 | D | Make-a-Lisp：用数十种语言实现同一 Lisp 解释器，是跨语言实现对照的独特样本。 |
| 57 | [lua/lua](https://github.com/lua/lua) | 10,499 | Lua | C | 官方实现 | D | 小而完整的语言实现：单遍编译器生成寄存器字节码，C API 与 GC 紧耦合。 |
| 58 | [reasonml/reason](https://github.com/reasonml/reason) | 10,342 | Reason | OCaml | 转译器 | D | Reason 语法前端，输出 OCaml AST（再走 OCaml 或 Melange/BuckleScript 到 JS）。 |
| 59 | [xonsh/xonsh](https://github.com/xonsh/xonsh) | 9,715 | Xonsh | Python | 官方实现 | D | Python 超集 shell：把命令替换/子进程语法编译成 Python AST 后执行。 |
| 60 | [clojure/clojurescript](https://github.com/clojure/clojurescript) | 9,392 | ClojureScript | Clojure | 转译器 | D | Clojure 到 JavaScript 的编译器，输出兼容 Google Closure Advanced 优化的代码。 |
| 61 | [chakra-core/ChakraCore](https://github.com/chakra-core/ChakraCore) | 9,266 | JavaScript | C++ | 运行时/VM | D | 微软 Edge 旧版 JS 引擎：多级 JIT 与并发 GC；已归档但仍可嵌入。 |
| 62 | [mvdan/sh](https://github.com/mvdan/sh) | 9,251 | Shell | Go | 替代实现 | D | Go 实现的 shell 解析/格式化/解释器，支持 POSIX/Bash/Zsh/mksh；同时提供库 API。 |
| 63 | [purescript/purescript](https://github.com/purescript/purescript) | 8,938 | PureScript | Haskell | 官方实现 | D | Haskell 编写的 PureScript 编译器：类型检查后经 CoreFn 生成 JS。 |
| 64 | [traefik/yaegi](https://github.com/traefik/yaegi) | 8,506 | Go | Go | 替代实现 | D | Go 解释器：直接解释 Go AST，支持把脚本嵌入 Go 程序。 |
| 65 | [wren-lang/wren](https://github.com/wren-lang/wren) | 8,207 | Wren | C | 官方实现 | D | 小体积类原型语言：单趟编译器+字节码 VM，GC 简单，易嵌入。 |
| 66 | [wasm3/wasm3](https://github.com/wasm3/wasm3) | 8,110 | WebAssembly | C | 运行时/VM | D | 轻量 Wasm 解释器，强调可移植性与启动速度；作者已声明进入低维护。 |
| 67 | [elm/compiler](https://github.com/elm/compiler) | 7,952 | Elm | Haskell | 官方实现 | D | Haskell 实现的 Elm 编译器：强类型前端，输出 JS；以错误信息友好著称。 |
| 68 | [boa-dev/boa](https://github.com/boa-dev/boa) | 7,749 | JavaScript | Rust | 运行时/VM | D | Rust 实现的 JS 引擎，目标 ECMAScript 合规；含字节码 VM 与实验 JIT。 |
| 69 | [google/closure-compiler](https://github.com/google/closure-compiler) | 7,709 | JavaScript | Java | 转译器 | D | Java 编写的 JS 优化编译器：类型检查+ADVANCED 模式全局优化与代码缩减。 |
| 70 | [rescript-lang/rescript](https://github.com/rescript-lang/rescript) | 7,493 | ReScript | OCaml | 官方实现 | D | OCaml 实现的 ReScript 编译器，直接生成可读 JS；快速增量构建是卖点。 |
| 71 | [jerryscript-project/jerryscript](https://github.com/jerryscript-project/jerryscript) | 7,423 | JavaScript | C | 运行时/VM | D | 面向 IoT 的超轻量 JS 引擎：无 JIT、内存占用极小、可裁剪。 |
| 72 | [cisco/ChezScheme](https://github.com/cisco/ChezScheme) | 7,394 | Scheme | Scheme/C | 官方实现 | S | nanopass 编译器典范：上百个小 pass 逐层下降，运行期 C 内核+精确 GC，自举构建。 |
| 73 | [HaxeFoundation/haxe](https://github.com/HaxeFoundation/haxe) | 6,978 | Haxe | OCaml | 官方实现 | D | OCaml 实现的多目标编译器：统一类型系统，后端覆盖 JS、C++、JVM、C#、Python 等。 |
| 74 | [unisonweb/unison](https://github.com/unisonweb/unison) | 6,814 | Unison | Haskell | 新语言 | D | 以内容寻址代码库为核心的语言：定义按哈希存储，支持增量与分布式代码同步。 |
| 75 | [ocaml/ocaml](https://github.com/ocaml/ocaml) | 6,663 | OCaml | OCaml/C | 官方实现 | D | OCaml 5 重写运行期支持域与效果处理器；编译器经 Lambda/Cmm 下降，双后端。 |
| 76 | [brython-dev/brython](https://github.com/brython-dev/brython) | 6,606 | Python | Python/JavaScript | 转译器 | D | 在浏览器中运行 Python：把 Python AST 转译为 JS，并实现内置类型与 DOM 绑定。 |
| 77 | [imba/imba](https://github.com/imba/imba) | 6,516 | Imba | Imba/JavaScript | 新语言 | D | 面向 Web  UI 的语言：编译到 JS，语法内建标签与响应式更新。 |
| 78 | [wazero/wazero](https://github.com/wazero/wazero) | 6,503 | WebAssembly | Go | 运行时/VM | D | 零 CGO 的 Go Wasm 运行时：纯 Go 解释器与编译后端，便于嵌入 Go 服务。 |
| 79 | [rui314/8cc](https://github.com/rui314/8cc) | 6,429 | C | C | 教学/参考 | D | chibicc 的前身：小型 C11 编译器，已停止维护，作为教学参考仍有价值。 |
| 80 | [elves/elvish](https://github.com/elves/elvish) | 6,403 | Elvish | Go | 官方实现 | D | Go 实现的表达式型 shell，值管道与结构化数据是其特色。 |
| 81 | [scala/scala3](https://github.com/scala/scala3) | 6,349 | Scala | Scala | 官方实现 | D | Scala 3 编译器（Dotty）：新类型系统与 given/implicit，IR 后端覆盖 JVM/JS/Native。 |
| 82 | [roc-lang/roc](https://github.com/roc-lang/roc) | 6,341 | Roc | Zig/Rust | 新语言 | D | Roc 以平台/应用分离为设计核心；新编译器用 Zig 重写，内存管理基于 RC 与复用。 |
| 83 | [wasm-micro-runtime/wasm-micro-runtime](https://github.com/wasm-micro-runtime/wasm-micro-runtime) | 6,251 | WebAssembly | C | 运行时/VM | D | 面向嵌入式与边缘的 Wasm 运行时：小型解释器+多种 AOT/JIT，可裁剪到很小体积。 |
| 84 | [ponylang/ponyc](https://github.com/ponylang/ponyc) | 6,238 | Pony | C/C++（编译器）/Pony 运行时 | 新语言 | D | Actor 模型语言：编译期能力安全与数据竞争检查，运行期 ORCA 内存管理。 |
| 85 | [svaarala/duktape](https://github.com/svaarala/duktape) | 6,219 | JavaScript | C | 运行时/VM | D | 可嵌入 JS 引擎：强调可移植性与小体积，引用计数+标记清扫处理环。 |
| 86 | [luau-lang/luau](https://github.com/luau-lang/luau) | 6,207 | Luau | C++ | 官方实现 | D | Roblox 的 Lua 方言：渐进类型、字节码 VM 与可选 native codegen；仓库含 Compiler/VM/CodeGen。 |
| 87 | [carp-lang/Carp](https://github.com/carp-lang/Carp) | 6,125 | Carp | Haskell | 转译器 | D | Haskell 实现的静态 Lisp，编译到 C；编译期借用检查替代 GC。 |
| 88 | [c3lang/c3c](https://github.com/c3lang/c3c) | 6,051 | C3 | C | 新语言 | D | C 的现代化演进：模块、泛型、错误处理，编译器用 C 编写并走 LLVM。 |
| 89 | [alangpierce/sucrase](https://github.com/alangpierce/sucrase) | 5,885 | TypeScript, JavaScript | TypeScript | 转译器 | D | 以速度为目标的小型 TS/JSX 转译器：跳过完整 AST，按 token 做局部变换。 |
| 90 | [LuaJIT/LuaJIT](https://github.com/LuaJIT/LuaJIT) | 5,869 | Lua | C | 替代实现 | D | Lua 的跟踪 JIT：热点循环记录为 trace 后编译，FFI 与低开销是特色。 |
| 91 | [mruby/mruby](https://github.com/mruby/mruby) | 5,626 | Ruby | C | 替代实现 | D | 轻量 Ruby：可嵌入、可裁剪，RiteVM 执行字节码；与 MRI 生态部分兼容。 |
| 92 | [apache/groovy](https://github.com/apache/groovy) | 5,501 | Groovy | Java | 官方实现 | D | JVM 上的动态语言：运行时把 Groovy AST 编译为字节码，支持静态编译模式。 |
| 93 | [CanadaHonk/porffor](https://github.com/CanadaHonk/porffor) | 5,488 | JavaScript | TypeScript | 转译器 | D | 全 AOT 的 JS 引擎：JS 经自有 IR 生成 C，再编译为原生可执行文件，无解释器/JIT。 |
| 94 | [hylang/hy](https://github.com/hylang/hy) | 5,450 | Hy | Python | 转译器 | D | 嵌入 Python 的 Lisp：把 Hy 形式转换为 Python AST，复用 CPython 运行时。 |
| 95 | [racket/racket](https://github.com/racket/racket) | 5,241 | Racket | Racket/C | 官方实现 | D | 语言导向编程的代表：宏展开到 core，linklet 编译与 JIT；运行期支持多语言。 |
| 96 | [opal/opal](https://github.com/opal/opal) | 4,927 | Ruby | Ruby | 转译器 | D | Ruby 到 JavaScript 的源到源编译器，附带 Ruby 核心库/标准库的 JS 实现。 |
| 97 | [scala-js/scala-js](https://github.com/scala-js/scala-js) | 4,715 | Scala.js | Scala | 转译器 | D | Scala 到 JS 的编译器：基于 Scala IR 做链接期优化（DCE、去虚化）。 |
| 98 | [scala-native/scala-native](https://github.com/scala-native/scala-native) | 4,713 | Scala Native | Scala/C++ | 转译器 | D | Scala 到原生代码：NIR 链接后下降 LLVM，自带 GC 与 C 互操作。 |
| 99 | [babashka/babashka](https://github.com/babashka/babashka) | 4,653 | Clojure | Clojure/Java | 替代实现 | D | 面向脚本的 Clojure：SCI 解释器+GraalVM native-image，启动毫秒级。 |
| 100 | [marcobambini/gravity](https://github.com/marcobambini/gravity) | 4,597 | Gravity | C | 新语言 | D | C 实现的可嵌入动态语言：类 Swift 语法、字节码 VM、零外部依赖。 |


### 2.2 表 B：架构矩阵

> “IR 层”只列仓库中可验证的层，不推断闭源部分；“内存模型”区分语言运行时自身与宿主/目标运行时；“增量”指编译器/工具链级增量，不是包管理器缓存。

| # | 执行模型 | 内存模型 | IR 层 | 后端/目标 | 工具链 | 增量 |
|---:|---|---|---|---|---|---|
| 1 | AOT | 并发标记清扫 GC（非移动） | AST→IR→SSA | amd64/arm64/riscv64/wasm 等 | gofmt/gopls/go mod | 构建缓存 |
| 2 | JIT（分层） | 分代 GC（Scavenger+Mark-Compact） | AST→Ignition 字节码→图 IR | x64/arm64/arm/riscv64 等 | npm/inspector/snapshot | 代码缓存 |
| 3 | AOT | 所有权+借用检查（无 GC） | AST→HIR→THIR→MIR→LLVM IR | LLVM（x86/arm/riscv/wasm 等） | cargo/rustfmt/clippy/rust-analyzer | 查询式 dep-graph（red-green） |
| 4 | 转译+类型检查 | 宿主 GC | AST+类型图 | JavaScript/声明文件/Wasm | tsserver/LSP/API/wasip1-wasm | --incremental/项目引用 |
| 5 | JIT（V8） | V8 GC+Rust 所有权 | SWC AST→V8 字节码 | x64/arm64 | fmt/lint/test/LSP/deno.json | 模块/代码/类型检查缓存 |
| 6 | JIT（JSC）+AOT | JSC GC+Rust 所有权 | AST→字节码；AOT IR | 原生 x64/arm64 | bundler/test/包管理/lockfile | 无 |
| 7 | 字节码 VM+分层 JIT | 引用计数+分代循环 GC | AST→指令序列→CFG→字节码 | CPython 字节码 | REPL/venv/pydoc | .pyc |
| 8 | AOT | ARC | AST→SIL（OSSA）→LLVM IR | LLVM（Apple/Linux/Wasm） | SourceKit-LSP/swift-format/SPM | 模块缓存 |
| 9 | 表达式树+轻量解释器（阈值 JIT） | .NET GC | AST→LINQ Expression Tree | .NET IL | PSReadLine/模块/调试器 | 无 |
| 10 | AOT | JVM GC / Native GC | FIR→IR→字节码/LLVM | JVM/JS/Native/Wasm | IntelliJ/KSP/Gradle | Gradle 增量 |
| 11 | JIT（LLVM ORC）+解释器 | 并行标记清扫 GC | AST→lowered IR→类型化 SSA→LLVM IR | LLVM（x86/arm/ppc/riscv） | REPL/Pkg/预编译 | pkgimage/预编译缓存 |
| 12 | 转译 | 宿主 JS GC | AST | JavaScript+source map | 插件/preset/REPL | 无 |
| 13 | AOT+comptime 解释 | 手动分配器（无 GC） | AST→ZIR→AIR→机器码 | 自研 x86_64/arm64/riscv64/wasm+LLVM | zig fmt/build/test | Zcu 增量 |
| 14 | 字节码 VM+opcache JIT | 引用计数+循环 GC+请求分配器 | AST→opcodes | Zend 字节码/DynASM JIT | composer/phpdbg/PECL | opcache |
| 15 | IR 解释器 | Rust 所有权/Arc | AST→寄存器式 IR | 无 | 结构化管道/插件 | 无 |
| 16 | AOT | 手动+autofree（默认无 GC） | AST→checker→MIR→SSA | C/amd64/V/Wasm | v fmt/v vet/vpm | 无（快速全量） |
| 17 | AST 树遍历 | Rust 所有权 | AST | 无 | 自动建议/补全 | 无 |
| 18 | 转译 | Rust 所有权 | AST+transform pass | JavaScript/TypeScript | 插件（Wasm）/minifier | 无 |
| 19 | AOT | 手动+所有权模型（规划） | 解析树→SemIR→LLVM IR | LLVM | LSP/fmt/driver | 无 |
| 20 | JIT/AOT（闭源编译器） | 所有权/值语义 | MLIR/LLVM（仓库外） | CPU/GPU | MAX 服务/包 | 未知 |
| 21 | BEAM 字节码 | BEAM 每进程 GC | AST→展开→Erlang abstract forms→BEAM | BEAM | Mix/IEx/LS | 无 |
| 22 | 转译+类型检查 | Go GC | AST+类型图 | JavaScript/声明文件 | tsc CLI/LSP | 未知 |
| 23 | JIT（分层） | 分代 GC | 字节码→Turbofan/Turboshaft 图 | x64/arm64/arm/ia32/riscv64 等 | inspector/d8 | 代码缓存 |
| 24 | 字节码 VM+YJIT | 标记清扫 GC+压缩 | AST→iseq 字节码 | 字节码/YJIT 机器码 | irb/gem/bundler/RBS | 无 |
| 25 | 转译/静态分析 | Rust 所有权 | AST | JavaScript | parser/linter/formatter | 无 |
| 26 | 字节码 VM+C1/C2 JIT | G1/ZGC/Shenandoah 等 | AST→字节码 | JVM 字节码 | javac/jshell/javadoc | 无 |
| 27 | 字节码 VM | Rust 所有权+GC 对象 | AST→字节码 | 字节码/Wasm | REPL/内嵌 API | 无 |
| 28 | 字节码 VM | 标记清扫 GC | AST→字节码 | MCU/Unix/Wasm | REPL/mpy-cross | .mpy |
| 29 | 转译/AOT | 目标运行时 | AST→类型化 AST→Erlang/JS | BEAM/JavaScript | LSP/fmt/包管理 | 无 |
| 30 | JIT+Truffle+AOT | 宿主 GC | 图 IR→LIR | AMD64/AArch64 | polyglot/Espresso/Native Image | 无 |
| 31 | JIT+解释器 | 线性内存+宿主 | Wasm→IR | x64/arm64 | WASI/包注册表 | 无 |
| 32 | 编译到 IL | .NET GC | 语法树→绑定树→IL | IL | Compiler API/分析器/LSP | 无 |
| 33 | AOT（LLVM） | 保守标记清扫 GC | AST→类型化→LLVM IR | LLVM | shards/fmt | 无 |
| 34 | JIT（Cranelift） | 线性内存+GC 提案 | Wasm→CLIF | x64/arm64/riscv64/s390x | WASI/wasm-tools 生态 | 无 |
| 35 | JIT+字节码 | 请求堆 GC | AST→HHBC→机器码 | x64/arm64 | Hack 类型检查器 | 无 |
| 36 | JIT+AOT+解释器 | 分代 GC | IL→JIT IR | x64/arm64/arm/wasm 等 | BCL/CLI | ReadyToRun |
| 37 | AOT（C/C++/JS） | ARC/ORC 或 refc GC | AST→类型化→C | C/C++/JS/ObjC | nimble/fmt | 无 |
| 38 | AOT（LLVM） | 保守 GC/无 GC | Go SSA→LLVM IR | LLVM（wasm/arm/avr/riscv） | tinygo CLI | 无 |
| 39 | AOT 到 Wasm | 手动/可选 GC | AST→IR→Wasm | WebAssembly | asc/loader | 无 |
| 40 | AOT（LLVM） | GC/引用计数 | AST→IR→LLVM IR | LLVM | codon CLI/GPU | 无 |
| 41 | 转译 | 宿主 JS GC | AST | JavaScript | coffee REPL | 无 |
| 42 | AOT 经 C | CPython 引用计数 | AST→C | C | nuitka CLI/插件 | ccache |
| 43 | AOT（JVM） | JVM GC | AST→类型化→字节码 | JVM | sbt/scaladoc | Zinc 增量 |
| 44 | 转译 | Go GC 模拟 | Go SSA→JS | JavaScript | gopherjs CLI | 无 |
| 45 | AOT（LLVM） | 手动分配器 | AST→LLVM IR | LLVM | odin CLI/fmt | 无 |
| 46 | BEAM VM | 每进程 GC | Core Erlang→BEAM | BEAM | rebar3/observer/debugger | 无 |
| 47 | AOT | 手动 | AST→汇编 | x86-64 | 无 | 无 |
| 48 | JIT+AOT | 分代 GC | IL→IR | x64/arm/arm64/wasm | mcs/msbuild | 无 |
| 49 | 字节码+可选 JIT/AOT | 分代 GC | AST→字节码 | 原生/字节码 | hermesc/调试器 | 字节码缓存 |
| 50 | AOT | 手动/无 GC | GENERIC→GIMPLE→RTL | 数十种目标 | gcc/gdb/binutils 生态 | 无 |
| 51 | JIT+AOT | 分代 GC | AST→Kernel→IL | 原生/JS/Wasm | pub/analyzer/dartdev | 增量 kernel |
| 52 | 字节码 VM | 引用计数+循环回收 | AST→字节码 | 字节码 | qjs REPL | 无 |
| 53 | 运行时编译到 JVM 字节码 | JVM GC | AST→字节码 | JVM | REPL/CLI/deps | 无 |
| 54 | 转译到 C | CPython 引用计数 | AST→C | C/C++ | cythonize/编译器指令 | 无 |
| 55 | 解释器+AOT/JIT | 线性内存 | Wasm→内部 IR | x64/arm64 | WASI/插件 | AOT 缓存 |
| 56 | 树遍历解释器 | 宿主 | AST | 宿主语言 | 11 步教程 | 无 |
| 57 | 寄存器字节码 VM | 增量标记清扫 GC | AST→字节码 | 字节码 | luac/REPL | 无 |
| 58 | 转译 | OCaml/JS GC | AST→OCaml AST | OCaml/JavaScript | refmt | 无 |
| 59 | Python 解释器 | Python GC | Python AST | Python | shell 集成 | 无 |
| 60 | 转译 | JS GC | AST→JS | JavaScript（ Closure 优化） | lein/cljs REPL | 无 |
| 61 | JIT（Simple/Full） | 分代 GC | AST→字节码→IR | x64/arm | ChakraHost | 代码缓存 |
| 62 | AST 解释器 | Go GC | AST | 无 | shfmt/解析库 | 无 |
| 63 | 转译 | JS GC | AST→CoreFn→JS | JavaScript | spago/purs | 增量编译 |
| 64 | AST 解释器 | Go GC | Go AST | 无 | 嵌入 API/REPL | 无 |
| 65 | 字节码 VM | 标记清扫 GC | AST→字节码 | 字节码 | wren CLI | 无 |
| 66 | 解释器 | 线性内存 | Wasm→字节码 | 多平台 | wasm3 CLI | 无 |
| 67 | 转译 | JS GC | AST→JS | JavaScript | elm make/REPL | 无 |
| 68 | 字节码 VM+实验 JIT | GC | AST→字节码 | 字节码 | boa CLI | 无 |
| 69 | 转译/优化 | JVM GC | AST | JavaScript | ADVANCED 优化/类型检查 | 无 |
| 70 | 转译 | JS GC | AST→JS | JavaScript | rescript CLI/LSP | 增量构建 |
| 71 | 字节码解释器 | 引用计数+标记清扫 | AST→字节码 | MCU | jerry CLI/调试器 | 快照 |
| 72 | AOT 原生 | 精确 GC | AST→nanopass→机器码 | x86_64/arm64/ppc | REPL/编译文件 | 增量编译 |
| 73 | 转译 | 目标运行时 | AST→类型化→目标 | JS/C++/JVM/C#/Python 等 | haxelib/LSP | 无 |
| 74 | 解释/JIT | GC | AST→ABT→运行时 | 解释器/JIT | UCM/代码库 | 内容寻址代码库 |
| 75 | 字节码+原生 | 分代 GC | AST→Lambda→Cmm | 原生/字节码 | opam/dune/ocamlformat | 无 |
| 76 | 转译 | JS GC | Python AST→JS | JavaScript（浏览器） | brython.js | 无 |
| 77 | 转译 | JS GC | AST→JS | JavaScript | bundler/编辑器 | 无 |
| 78 | 解释器+编译器 | 线性内存 | Wasm→内部 IR | Go 支持的所有平台 | Go 库 API | 编译缓存 |
| 79 | AOT | 手动 | AST→汇编 | x86-64 | 无 | 无 |
| 80 | AST 解释器 | Go GC | AST | 无 | 交互 shell/脚本 | 无 |
| 81 | AOT（JVM/JS/Native） | JVM/目标 GC | AST→Dotty IR→字节码 | JVM/JS/Native | sbt/scaladoc/LSP | Zinc 增量 |
| 82 | AOT | 引用计数+借用优化 | AST→IR→LLVM/Wasm | LLVM/Wasm | roc CLI/LSP | 无 |
| 83 | 解释器+AOT/JIT | 线性内存 | Wasm→内部 IR | x64/arm/riscv/xtensa | WAMR CLI/嵌入 API | AOT 缓存 |
| 84 | AOT（LLVM） | ORCA（RC+环检测） | AST→IR→LLVM IR | LLVM | ponyc/corral | 无 |
| 85 | 字节码解释器 | 引用计数+循环 GC | AST→字节码 | 多平台 | duk CLI/调试器 | 无 |
| 86 | 字节码 VM+可选原生代码 | 标记清扫 GC | AST→字节码 | 字节码/原生 | luau CLI/分析器 | 无 |
| 87 | 转译到 C | 借用检查/手动 | AST→C | C | carp REPL | 无 |
| 88 | AOT（LLVM） | 手动/临时分配器 | AST→LLVM IR | LLVM | c3c CLI | 无 |
| 89 | 转译 | 宿主 JS GC | Token/AST 轻量变换 | JavaScript | CLI/API | 无 |
| 90 | JIT（trace） | 增量 GC | 字节码→trace IR | x86/x64/arm/arm64/mips/ppc | luajit CLI | 无 |
| 91 | 字节码 VM | 标记清扫 GC | AST→字节码（RiteVM） | 字节码 | mrbc/mirb | 无 |
| 92 | 运行时编译到 JVM 字节码 | JVM GC | AST→字节码 | JVM | gradle/控制台 | 无 |
| 93 | AOT | 待确认 | AST→IR→C | C/原生 | porf CLI | 无 |
| 94 | 转译 | Python GC | Lisp AST→Python AST | Python | hy REPL | 无 |
| 95 | 字节码 VM+JIT | 精确 GC | AST→linklet→字节码 | 字节码/JIT | raco/drracket | 无 |
| 96 | 转译 | JS GC | Ruby AST→JS | JavaScript | opal CLI/rack | 无 |
| 97 | 转译 | JS GC | Scala IR→JS | JavaScript/Wasm（实验） | sbt 插件 | 增量链接 |
| 98 | AOT（LLVM） | GC（Boehm/Immix） | Scala IR→LLVM IR | LLVM | sbt 插件 | 增量链接 |
| 99 | 解释器+GraalVM native image | JVM/GraalVM GC | Clojure AST→SCI 解释 | 原生可执行 | bb 脚本/任务 | 无 |
| 100 | 字节码 VM | 标记清扫 GC | AST→字节码 | 字节码 | gravity CLI | 无 |


### 2.3 分布

> 统计单位为 100 个项目，不是 100 种语言；同一语言可有多个实现。星数中位数用于观察“哪类项目更受关注”，不代表架构优劣。

#### 类别

| 取值 | 项目数 | 星数中位数 |
|---|---:|---:|
| 官方实现 | 41 | 18,428 |
| 转译器 | 18 | 8,550 |
| 运行时/VM | 17 | 11,174 |
| 替代实现 | 11 | 11,478 |
| 新语言 | 10 | 6,665 |
| 教学/参考 | 3 | 10,783 |

#### 执行模型

| 取值 | 项目数 | 星数中位数 |
|---|---:|---:|
| AOT | 27 | 16,873 |
| 转译 | 22 | 8,445 |
| JIT | 17 | 23,614 |
| 字节码 VM | 13 | 10,499 |
| 树遍历 | 11 | 8,506 |
| 分层/混合 | 10 | 11,474 |

#### 内存模型

| 取值 | 项目数 | 星数中位数 |
|---|---:|---:|
| 宿主/线性内存 | 42 | 9,553 |
| 追踪式 GC | 27 | 11,375 |
| 手动/所有权 | 18 | 23,194 |
| 引用计数 | 10 | 11,044 |
| ARC | 2 | 44,558 |
| 未知 | 1 | 5,488 |



### 2.4 读表注意

- **类别是“主要产物”的分类**，不是质量分级：`official` 与 `educational` 都可能写出高质量实现；`transpiler` 也可能有复杂 IR（如 Scala.js 的链接期优化）。
- **内存模型的 `host` 包含两类**：转译器/前端复用宿主 GC（JS、JVM、Python），以及 Wasm 运行时的线性内存（由 guest 自行管理）。因此“GC 73 个”不能直接读成“73 个运行时自带 GC”；按 `memory_class` 拆分后是：追踪式 GC 27、引用计数 10、ARC 2、手动/所有权 18、宿主/线性内存 42、未知 1。
- **执行模型允许重叠**：V8 同时是 JIT 与字节码 VM；V 同时有 C/amd64/V/Wasm 后端；表 B 的记录是“主路径”，不是全部能力。
- **`archived`**：仅 `microsoft/typescript-go`；其 Star 保留，但在第 3 章说明“已并入 TypeScript 主仓”。

---

## 第 3 章 Top 20 深读

### 3.0 分布与阅读说明

Top 20 的类别分布：官方实现 14、运行时/VM 3（Node、Deno、Bun）、转译器 2（Babel、SWC）、新语言 1（Mojo）。语言分布以 JS/TS 与系统语言为主，另有 Python、Swift、PowerShell、Kotlin、Julia、PHP、Nushell、V、Fish、Carbon。

三点阅读提示：

1. **Mojo 是唯一的 B 级**：仓库公开的是标准库、MAX 服务与运行时，编译器闭源；不能从 30,261 ★ 推断其编译架构。
2. **TypeScript 的“实现语言”在 2026 年变了**：官方检查器/发射器已迁到 `microsoft/TypeScript` 的 `tsc/`（Go）；`microsoft/typescript-go` 是已归档的暂存库。
3. **Bun 已重写为 Rust workspace**，但仍以 JavaScriptCore 执行 JS；不要把它读成“Rust 写的 JS 引擎”。

每个 profile 的固定结构：实现语言/入口 → IR/类型 → 内存 → 执行/后端 → 工具链/增量 → 对 XCA2 的启示 → 证据路径。

---

### 3.1 golang/go — 139,562 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | Go |
| 入口 | `src/cmd/compile/main.go` → `src/cmd/compile/internal/gc/main.go` |
| 流水线 | parse/noder → typecheck → inline/escape → ssagen → SSA → obj |
| IR | AST → `cmd/compile/internal/ir` → SSA（value/block/`memory` 边） |
| 类型 | `cmd/compile/internal/types`；`go/types` 共享语言规则 |
| 内存 | 并发三色标记清扫；非分代、非移动；写屏障；size-class 分配器 |
| 执行 | AOT；无 JIT |
| 后端 | amd64/arm64/riscv64/loong64/ppc64/s390x/wasm 等 |
| 工具链 | gofmt/gopls/go mod；构建缓存 |
| 增量 | 包级构建缓存，不是编译器查询增量 |
| 证据 | S：`src/cmd/compile/internal/gc/main.go`、`src/cmd/compile/internal/ssa/README.md`、`src/runtime/mgc.go`、`src/runtime/malloc.go` |

**对 XCA2 的启示**：Go 证明“SSA + 显式 memory 依赖边”足以支撑一个多架构 AOT 编译器，而不需要 LLVM。它的 `memory` 值把副作用顺序编码进数据流，是 XCA2 在 MIR 层处理效果/可变状态时可以借鉴的轻量方案；但其 SSA 是后端专用，不复用于增量查询——XCA2 的 MIR 需要比 Go 更早承载类型与所有权信息。

---

### 3.2 nodejs/node — 123,666 ★ · 运行时/VM

| 项 | 内容 |
|---|---|
| 实现语言 | C++/JavaScript |
| 入口 | `src/node.cc`、`src/node_main.cc`；`src/env.cc` 管理 Isolate/上下文 |
| 流水线 | JS 源码 → V8 解析 → Ignition 字节码 → 分层 JIT |
| IR | AST → 字节码 → Turbofan/Turboshaft 图 IR |
| 类型 | 动态；V8 `Map` 隐藏类 + inline cache 承担“形状” |
| 内存 | Orinoco 分代 GC（Scavenger + Mark-Compact） |
| 执行 | JIT：Ignition → Sparkplug → Maglev → Turbofan/Turboshaft |
| 后端 | x64/arm64/arm/ia32/riscv64/ppc64/s390x/loong64 |
| 工具链 | libuv 事件循环、inspector、snapshot；npm 在仓库外 |
| 增量 | V8 代码缓存/快照 |
| 证据 | S：`deps/v8/src/compiler/pipeline.cc`、`deps/v8/src/interpreter/interpreter.cc`、`deps/v8/src/objects/map.h`、`src/env.cc` |

**对 XCA2 的启示**：Node 是“嵌入器 + 引擎”分工的典型：语言语义在 V8，I/O 与模块在 Node。XCA2 的 `x-driver` 应保持同样的边界——driver 负责会话/目标/链接，运行时负责语义。V8 的四级执行说明动态语言需要“先能跑，再优化”的梯度；X 首版不 JIT，但解释器/AOT 两档必须共享同一 FIR/MIR（ADR-015）。

---

### 3.3 rust-lang/rust — 122,553 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | Rust |
| 入口 | `compiler/rustc_driver`（re-export `rustc_driver_impl`）→ `rustc_interface::run_compiler` |
| 流水线 | lex/parse → HIR → THIR → MIR → MIR 优化 → monomorphize → LLVM |
| IR | AST → HIR → THIR → MIR（CFG+SSA）→ LLVM IR |
| 类型 | `rustc_middle::ty`：trait 求解、region/borrowck、单态化 |
| 内存 | 所有权 + 借用检查；无 GC |
| 执行 | AOT |
| 后端 | LLVM（x86/arm/riscv/wasm 等） |
| 工具链 | cargo/rustfmt/clippy/rust-analyzer；`rustc_private` 不稳定 |
| 增量 | `rustc_incremental`：dep-graph 序列化 + red-green 查询缓存 |
| 证据 | S：`compiler/rustc_interface/src/lib.rs`、`rustc_middle/src/mir/mod.rs`、`rustc_mir_transform/src/lib.rs`、`rustc_codegen_llvm/src/lib.rs`、`rustc_incremental/src/lib.rs` |

**对 XCA2 的启示**：rustc 是“查询 + 多层 IR + 增量”的完整证据链，直接支撑 ADR-001/004/010。但 `rustc_private` 的不稳定 API 也是反面教材：XCA2 的 driver/compiler-as-library 必须从第一天定义稳定边界（ADR-014），不能把内部查询类型暴露给插件。MIR 的 `Body`/`BasicBlock`/`Place` 形状可作为 X-MIR 的对照，但 X 的 Perceus 需要在 MIR 上额外维护 RC 平衡。

---

### 3.4 microsoft/TypeScript — 112,029 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | Go（`tsc/`）+ TypeScript（`packages/typescript` JS API） |
| 入口 | `tsc/cmd/tsc`；`tsc/internal/compiler/program.go` 组织 Program/Checker |
| 流水线 | scanner → parser → binder → checker → emitter |
| IR | AST + 类型图；无运行时代码 |
| 类型 | 结构化类型、条件类型、泛型；类型在发射时擦除 |
| 内存 | 宿主 GC（Go/JS） |
| 执行 | 转译 + 类型检查；不执行用户程序 |
| 后端 | JavaScript、`.d.ts`、source map；`packages/typescript-wasip1-wasm` |
| 工具链 | tsserver/LSP、Compiler API、Wasip1-Wasm 构建 |
| 增量 | `--incremental`、项目引用、`.tsbuildinfo` |
| 证据 | S：`tsc/internal/compiler/program.go`、`tsc/internal/checker/checker.go`、`packages/typescript/src/api/syncChannel.ts`、`packages/typescript/src/wasm/index.ts` |

**对 XCA2 的启示**：2026 年 TypeScript 把原生编译器迁到 Go，同时保留 JS API：`syncChannel.ts` 用 MessagePack 经 stdin/stdout 同步调用子进程，`wasm/index.ts` 则加载 `wasip1/wasm` 构建。这说明“编译器即库”不等于“同进程链接”——**稳定的进程/字节协议 + Wasm 构建**也是可行形态。XCA2 的 `.xif` 与 driver API 应同时支持进程内和跨进程两种消费方式；类型擦除也提醒 X：运行时不依赖类型信息，但工具链必须保留完整类型图。

---

### 3.5 denoland/deno — 109,158 ★ · 运行时/VM

| 项 | 内容 |
|---|---|
| 实现语言 | Rust |
| 入口 | `cli/main.rs` → `deno::main`；`libs/core` 提供 JsRuntime |
| 流水线 | 模块图 → SWC 转译 → V8 编译执行；类型检查另跑 tsc |
| IR | SWC AST → V8 字节码/JIT 图 |
| 类型 | TypeScript 类型检查（tsc），运行期擦除 |
| 内存 | V8 GC + Rust 所有权 |
| 执行 | JIT（V8） |
| 后端 | x64/arm64（V8） |
| 工具链 | fmt/lint/test/LSP/deno.json/lockfile |
| 增量 | 模块图、代码缓存、类型检查缓存（`cli/cache`） |
| 证据 | S：`cli/main.rs`、`libs/core/ops.rs`、`runtime/transpile.rs`、`cli/type_checker.rs`、`cli/cache/mod.rs` |

**对 XCA2 的启示**：Deno 的 `Op` 系统是 Rust↔JS 的稳定 ABI：`#[op2]` 声明参数/返回值，运行时生成快速调用路径；这比“字符串匹配运行时函数”可靠得多，呼应 XCA2 的“无隐藏运行时语义”。它的缓存分层（模块图、代码、类型检查、增量）也证明：**增量不是单一编译器 pass，而是多层缓存的产品化**。

---

### 3.6 oven-sh/bun — 97,369 ★ · 运行时/VM

| 项 | 内容 |
|---|---|
| 实现语言 | Rust（workspace；历史上有 Zig/C++） |
| 入口 | `Cargo.toml` workspace；`src/bun.js.rs` 绑定 JSC |
| 流水线 | parser/sema → bundler → JSC 字节码；`bun build --compile` 走 AOT |
| IR | `src/ast`、`src/sema`、`src/aot`（load→lower→link→emit） |
| 类型 | TypeScript 类型擦除；`src/sema` 做作用域/绑定分析 |
| 内存 | JSC GC + Rust 所有权 |
| 执行 | JIT（JSC）+ AOT 可执行文件 |
| 后端 | 原生 x64/arm64；JS 引擎内字节码 |
| 工具链 | bundler、test runner、包管理、lockfile、formatter/linter |
| 增量 | 无编译器级增量（依赖 bundler 缓存） |
| 证据 | S：`Cargo.toml`、`src/bundler/transpiler.rs`、`src/aot/compile.rs`、`src/js/README.md` |

**对 XCA2 的启示**：Bun 把“运行时 + 包管理 + bundler + AOT”放进一个 Rust workspace，说明语言采用的竞争单位是**工具链整体**，不是单个编译器。`src/aot/compile.rs` 的 load/lower/link/emit 分阶段与 XIR 的分层思路同构；其 `src/js/README.md` 用预处理器把内置模块编译成惰性数组，是“运行时内建库”的一种极端优化，X 的 stdlib 不需要这样做，但应学习其“内建模块有稳定 ID、跳过解析器”的思路。

---

### 3.7 python/cpython — 78,051 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | C |
| 入口 | `Parser/parser.c`（pegen 生成）→ `Python/compile.c` → `Python/ceval.c` |
| 流水线 | PEG 解析 → AST → 符号表 → 指令序列 → CFG 优化 → 字节码 |
| IR | AST → 指令序列 → CFG → 字节码；`Python/jit.c` copy-and-patch |
| 类型 | 动态；类型槽/描述符；无静态检查 |
| 内存 | 引用计数 + 分代循环 GC；pymalloc |
| 执行 | 字节码 VM（计算跳转）+ 分层 JIT |
| 后端 | CPython 字节码 |
| 工具链 | REPL/venv/pydoc；pip 在仓库外 |
| 增量 | `.pyc` 缓存 |
| 证据 | S：`Python/compile.c`、`Python/flowgraph.c`、`Python/bytecodes.c`、`Python/ceval.c`、`Python/gc.c`、`Objects/obmalloc.c`、`Parser/parser.c` |

**对 XCA2 的启示**：CPython 是“简单字节码 + 引用计数 + 循环 GC”的长期证明：引用计数处理绝大多数对象，循环 GC 只兜底环。X 的 Perceus 把这两步前移到编译期，方向正确，但必须补上“环”的运行时答案（ADR-006）。CPython 的 `jit.c` 也说明分层 JIT 可以在不改变字节码 ABI 的前提下逐步加入——X 的 M0–M7 不实现 JIT，但应保留字节码/解释器作为 oracle。

---

### 3.8 swiftlang/swift — 70,688 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | C++ |
| 入口 | `lib/Driver/Driver.cpp`；前端 `lib/Parse/Parser.cpp`、`lib/Sema` |
| 流水线 | parse → typecheck → SILGen → SIL 优化（OSSA）→ IRGen → LLVM |
| IR | AST → SIL（SSA，含所有权/ARC 指令）→ LLVM IR |
| 类型 | 强类型 + 泛型 + 协议；类型检查在 Sema |
| 内存 | ARC（编译期插入 retain/release） |
| 执行 | AOT（另有 LLDB/JIT 场景） |
| 后端 | LLVM（Apple/Linux/Wasm） |
| 工具链 | SourceKit-LSP/swift-format/SPM |
| 增量 | 模块缓存/增量编译 |
| 证据 | S：`lib/Driver/Driver.cpp`、`lib/SIL/IR/SILFunction.cpp`、`lib/SILOptimizer/PassManager/PassPipeline.cpp`、`lib/SILGen/SILGen.cpp`、`lib/IRGen/GenDecl.cpp` |

**对 XCA2 的启示**：SIL 是“高层 IR 承载所有权语义”的最佳样本：`SILFunction`/`SILBasicBlock` 在 SSA 上直接表达 `strong_retain`/`strong_release`/`load [copy]`，优化器在 OSSA 上做 ARC 优化。XCA2 的 MIR 也应把 `dup/drop/reuse` 作为一等指令，而不是 HIR 分析后的附加元数据；否则 Perceus 无法与 SSA 优化共享数据流。

---

### 3.9 PowerShell/PowerShell — 56,441 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | C# |
| 入口 | `src/powershell/Program.cs`；`engine/parser/Parser.cs`、`tokenizer.cs`、`ast.cs` |
| 流水线 | tokenize → parse AST → `Compiler.cs` 生成 LINQ Expression Tree → LightCompiler |
| IR | AST → Expression Tree → 栈机指令 |
| 类型 | 动态；PowerShell 类型转换/绑定在运行时 |
| 内存 | .NET GC |
| 执行 | 轻量解释器；超过阈值交给 DLR 编译为 IL |
| 后端 | .NET IL |
| 工具链 | PSReadLine/模块/调试器 |
| 增量 | 无 |
| 证据 | S：`engine/parser/Compiler.cs`、`engine/interpreter/LightCompiler.cs`、`engine/interpreter/Interpreter.cs`、`engine/ExecutionContext.cs` |

**对 XCA2 的启示**：PowerShell 用 `System.Linq.Expressions` 作为 AST 与执行器之间的 IR：`LightCompiler` 生成栈机指令，`Interpreter` 的注释明确说“避免先编译 IL 再 JIT，用更快的编译时间换更慢的执行”。这是“解释器优先、热代码再编译”的教科书式实现，与 ADR-015 的执行分层一致；也说明表达式树可以作为低成本 IR，但优化能力有限，X 的 XIR 不能停在这一层。

---

### 3.10 JetBrains/kotlin — 53,805 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | Kotlin |
| 入口 | `compiler/cli/cli-jvm/.../K2JVMCompiler.kt` |
| 流水线 | FIR（解析/检查）→ Fir2Ir → IR 优化 → 后端 |
| IR | FIR → IR（`IrFunction`/`IrClass`）→ JVM 字节码/JS/LLVM/Wasm |
| 类型 | K2 前端：泛型、空安全、契约、上下文接收者 |
| 内存 | JVM GC / Kotlin Native GC |
| 执行 | AOT（多后端） |
| 后端 | JVM（ASM）、JS、Native（LLVM）、Wasm |
| 工具链 | IntelliJ/KSP/Gradle；增量编译 |
| 增量 | Gradle 增量 + 编译器增量缓存 |
| 证据 | S：`compiler/fir/entrypoint/.../analyse.kt`、`.../convertToIr.kt`、`compiler/ir/ir.tree/.../IrFunction.kt`、`compiler/backend/.../ClassFileFactory.kt` |

**对 XCA2 的启示**：K2 的 FIR→IR 分工清晰：FIR 负责名字解析/类型检查/诊断，IR 负责 lowering 与后端。XCA2 的 FIR 与 X-MIR 应保持同样的“前端不携带后端细节、后端不重推类型”边界。Kotlin 的多后端也证明：共享 IR 必须按目标能力合法化，而不是每个后端各自解释源码语义（ADR-009）。

---

### 3.11 JuliaLang/julia — 49,328 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | Julia/C++ |
| 入口 | `Compiler/src/Compiler.jl`（编译器作为标准库）；`src/toplevel.c` |
| 流水线 | JuliaSyntax 解析 → JuliaLowering → 类型推断 → SSA IR → LLVM JIT |
| IR | AST → lowered IR → 类型化 SSA（`Compiler/src/ssair/ir.jl`）→ LLVM IR |
| 类型 | 多重派发 + 特化；类型推断驱动代码生成 |
| 内存 | 并行标记清扫 GC（`src/gc-stock.c`） |
| 执行 | JIT（LLVM ORC）+ 解释器（`src/interpreter.c`） |
| 后端 | LLVM（x86/arm/ppc/riscv 等） |
| 工具链 | REPL/Pkg/预编译；LanguageServer.jl 在外部 |
| 增量 | pkgimage/预编译缓存 |
| 证据 | S：`Compiler/src/Compiler.jl`、`Compiler/src/typeinfer.jl`、`Compiler/src/ssair/ir.jl`、`JuliaSyntax/src/JuliaSyntax.jl`、`JuliaLowering/src/linear_ir.jl`、`src/interpreter.c`、`src/codegen.cpp`、`src/gc-stock.c` |

**对 XCA2 的启示**：Julia 2026 年把编译器拆成 `Compiler/`、`JuliaLowering/`、`JuliaSyntax/` 三个标准库，说明“编译器即库”不仅是 API 形态，也可以是**模块边界**：语法、lowering、优化各自可独立测试/替换。XCA2 的 `x-syntax`/`x-semantic`/`x-mir` 拆分与此同构；Julia 的解释器作为 JIT 未覆盖路径的兜底，也支撑“解释器 + AOT/JIT 分层”的路线。

---

### 3.12 babel/babel — 44,089 ★ · 转译器

| 项 | 内容 |
|---|---|
| 实现语言 | TypeScript/JavaScript |
| 入口 | `packages/babel-parser/src/index.ts`；`babel-core/src/transformation/index.ts` |
| 流水线 | parse → normalizeFile → traverse/transform（plugins/presets）→ generate |
| IR | AST（`@babel/types`）+ visitor path |
| 类型 | 无类型检查；只做语法转译 |
| 内存 | 宿主 JS GC |
| 执行 | 转译 |
| 后端 | JavaScript + source map |
| 工具链 | 插件/preset 生态、REPL |
| 增量 | 无（缓存由外部工具负责） |
| 证据 | S：`packages/babel-core/src/transformation/index.ts`、`babel-traverse/src/path/index.ts`、`babel-generator/src/printer.ts`、`babel-types/src/index.ts` |

**对 XCA2 的启示**：Babel 的核心不是 IR，而是**插件协议**：`Visitor` + `Path` 把“在哪个节点做什么替换”标准化，生态因此爆发。X 的工具链若要做 lint/格式化/迁移，也应提供稳定的 AST/CST visitor 协议，而不是让每个工具直接匹配内部枚举。Babel 不做类型检查，也说明“转译器”与“编译器”是不同产品：X 的 Tier2 源码后端可以借鉴其 source map/打印器，但不能借鉴其语义深度。

---

### 3.13 ziglang/zig — 43,636 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | Zig |
| 入口 | `src/main.zig`；`src/Compilation.zig` 组织编译单元 |
| 流水线 | AST → ZIR → Sema 语义分析 → AIR → 代码生成 |
| IR | ZIR（未类型化）→ AIR（已分析，`src/Air.zig`）→ 机器码 |
| 类型 | comptime 类型计算；`InternPool` 统一类型/值 |
| 内存 | 手动分配器；无 GC；`defer`/`errdefer` |
| 执行 | AOT + comptime 解释器 |
| 后端 | 自研 x86_64/arm64/riscv64/wasm + LLVM |
| 工具链 | zig fmt/build/test |
| 增量 | `Zcu` 增量编译 |
| 证据 | S：`src/Sema.zig`、`src/Air.zig`、`src/Zcu.zig`、`src/codegen/x86_64/CodeGen.zig`、`src/codegen/llvm.zig`、`src/link/Elf.zig` |

**对 XCA2 的启示**：Zig 的 ZIR→AIR 是“未类型化前端 → 已类型化低层 IR”的清晰分界：Sema 同时做类型检查、comptime 求值、安全检查和 AIR 生成，`Air.zig` 明确说“每个函数一个 Air 实例，由 codegen 消费”。XCA2 的 FIR→MIR 也应保证 MIR **不含未解析名字/未定类型**；Zig 自研 x86_64 后端 + LLVM 双轨，也验证了“Tier1 自研 + LLVM 文本”的可行性。

---

### 3.14 php/php-src — 41,900 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | C |
| 入口 | `sapi/cli/php_cli.c`；`Zend/zend_language_parser.y`（Lemon） |
| 流水线 | re2c 词法 + Lemon 语法 → AST → `zend_compile.c` → opcodes |
| IR | AST → opcode 数组（`zend_op_array`） |
| 类型 | 动态；zval 联合体 + 类型标注 |
| 内存 | 引用计数 + 循环 GC；请求级分配器 |
| 执行 | Zend VM（`zend_vm_def.h`）+ opcache JIT（DynASM） |
| 后端 | Zend 字节码 / 原生 JIT |
| 工具链 | composer/PECL/phpdbg（部分在仓库外） |
| 增量 | opcache |
| 证据 | S：`Zend/zend_compile.c`、`Zend/zend_vm_def.h`、`Zend/zend_execute.c`、`Zend/zend_gc.c`、`Zend/zend_alloc.c`、`ext/opcache/jit` |

**对 XCA2 的启示**：PHP 的 opcode 数组是“字节码即 ABI”的典型：编译产物可缓存、可 JIT、可被扩展消费。X 的 `.xif` 若只存签名，不存可执行体，就无法支持这种“预编译 + 运行时加载”；FIR 的“完整冗余”应至少允许序列化到可重新 lower 的程度。PHP 的引用计数 + 循环 GC 也再次证明：环需要独立机制，Perceus 不能只靠 drop。

---

### 3.15 nushell/nushell — 41,350 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | Rust |
| 入口 | `crates/nu-cli/src/repl.rs`、`eval_file.rs` |
| 流水线 | lex → parse AST（`nu-parser`）→ 编译为 `IrBlock` → `eval_ir` |
| IR | AST → 寄存器式 IR（`nu-protocol/src/ir/mod.rs`） |
| 类型 | 结构化值（table/list/record）；`Value` 动态 |
| 内存 | Rust 所有权/`Arc` |
| 执行 | IR 解释器 |
| 后端 | 无（进程内） |
| 工具链 | 结构化管道、插件、补全 |
| 增量 | 无 |
| 证据 | S：`crates/nu-parser/src/parser.rs`、`crates/nu-protocol/src/ast/mod.rs`、`crates/nu-protocol/src/ir/mod.rs`、`crates/nu-engine/src/eval_ir.rs` |

**对 XCA2 的启示**：Nushell 证明 shell 也需要 IR：`IrBlock` 含 `instructions`/`spans`/`data`/`register_count`，`ScopeRegion` 记录内联块的作用域区间；这比 AST 树遍历更适合做补全/调试/性能分析。X 的 `run` 若长期停留在 AST 解释器，会错过这类工具能力；但 Nushell 没有后端，也说明“IR”不必等于“机器码”。

---

### 3.16 vlang/v — 38,213 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | V |
| 入口 | `cmd/v/v.v` |
| 流水线 | scanner → parser → checker（`vlib/v/types/checker.v`）→ MIR → SSA → 后端 |
| IR | AST → MIR（`vlib/v/mir/mir.v`）→ SSA（`vlib/v/ssa/builder.v`） |
| 类型 | 结构化类型/泛型/option；checker 25k+ 行 |
| 内存 | 手动 + autofree；默认无 GC |
| 执行 | AOT |
| 后端 | C、amd64 原生、自举 V、Wasm |
| 工具链 | v fmt/v vet/vpm |
| 增量 | 无（强调快速全量编译） |
| 证据 | S：`vlib/v/types/checker.v`、`vlib/v/mir/mir.v`、`vlib/v/ssa/builder.v`、`vlib/v/gen/c/`、`vlib/v/gen/amd64/gen.v`、`vlib/v/gen/v/gen.v` |

**对 XCA2 的启示**：V 在 2026 年移除了 V1、把 V3 设为默认，说明“自举 + 多后端”可以在小团队内迭代，但代价是兼容性/稳定性压力。它的 MIR→SSA→多后端路径与 XCA2 相似；`gen/amd64` 与 `gen/c` 并存也验证“原生后端 + 源码后端”的双轨。X 应避免 V 的“快速全量”路线与增量查询的冲突：查询引擎的收益在大型项目，V 的收益在小项目启动速度，两者需要不同优化目标。

---

### 3.17 fish-shell/fish-shell — 34,700 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | Rust（2023 年从 C++ 重写） |
| 入口 | `src/bin/fish.rs` |
| 流水线 | 手写 tokenizer/parser → AST → `parse_execution.rs` 直接求值 |
| IR | AST（`src/ast.rs`、`src/parse_tree.rs`） |
| 类型 | 动态；变量/作用域在解析期确定 |
| 内存 | Rust 所有权 |
| 执行 | 树遍历 |
| 后端 | 无 |
| 工具链 | 自动建议/补全/语法高亮 |
| 增量 | 无 |
| 证据 | S：`src/parser.rs`、`src/ast.rs`、`src/parse_execution.rs`、`src/parse_tree.rs`、`src/exec.rs` |

**对 XCA2 的启示**：Fish 是“没有 IR 也能成为高质量语言实现”的反例：手写解析器 + 直接求值 + Rust 性能，足以支撑交互式 shell。它不是 X 的目标形态（X 需要多后端/优化），但提醒架构评审：**IR 层数应与优化需求匹配**，不要为了“架构完整”而给树遍历解释器强加 SSA。

---

### 3.18 swc-project/swc — 34,223 ★ · 转译器

| 项 | 内容 |
|---|---|
| 实现语言 | Rust |
| 入口 | `crates/swc_ecma_parser/src/lib.rs`；`crates/swc/src/lib.rs` 组合 |
| 流水线 | lexer → parser → AST → transforms → codegen；minifier 独立 |
| IR | AST（`swc_ecma_ast`）+ transform pass |
| 类型 | TypeScript 语法解析；不做类型检查 |
| 内存 | Rust 所有权 |
| 执行 | 转译/压缩 |
| 后端 | JavaScript/TypeScript |
| 工具链 | Wasm 插件、minifier、bundler（spack） |
| 增量 | 无 |
| 证据 | S：`crates/swc_ecma_parser/src/lib.rs`、`crates/swc_ecma_ast/src/lib.rs`、`crates/swc_ecma_transforms/src/lib.rs`、`crates/swc_ecma_codegen/src/lib.rs`、`crates/swc_ecma_minifier/src/lib.rs` |

**对 XCA2 的启示**：SWC 的 crate 分解（parser/ast/transforms/codegen/minifier/common）是 Rust 工具链的模块化范本：每个 crate 可独立版本化、独立测试、被不同产品组合。X 的 `x-*` crate 也应保持“一个 crate 一个不变量”，但注意 SWC 的 AST 是公开 API，导致向后兼容压力；X 的内部 IR 应默认私有，只对稳定接口暴露 `.xif`。

---

### 3.19 carbon-language/carbon-lang — 34,014 ★ · 新语言

| 项 | 内容 |
|---|---|
| 实现语言 | C++ |
| 入口 | `toolchain/driver/driver.cpp` |
| 流水线 | lex（`toolchain/lex`）→ parse（`toolchain/parse`）→ check（`toolchain/check`）→ SemIR → lower → LLVM |
| IR | 解析树 → SemIR（`toolchain/sem_ir/file.h`）→ LLVM IR |
| 类型 | 强类型 + 泛型/接口；与 C++ 互操作 |
| 内存 | 手动 + 所有权模型（规划中） |
| 执行 | AOT |
| 后端 | LLVM |
| 工具链 | LSP/fmt/driver 子命令 |
| 增量 | 无（实验阶段） |
| 证据 | S：`toolchain/driver/driver.cpp`、`toolchain/parse/context.cpp`、`toolchain/check/check.cpp`、`toolchain/sem_ir/file.h`、`toolchain/lower/lower.cpp`、`toolchain/lex/tokenized_buffer.cpp` |

**对 XCA2 的启示**：Carbon 的 SemIR 是“显式、可检查、面向工具”的高层 IR：`File` 内含 `Inst`、`NameScope`、`Generic`、`Vtable` 等结构，lower 直接到 LLVM。它证明“新语言可以从第一天就设计可检查的 IR”，而不是先做 AST 解释器；但 Carbon 仍是实验项目，说明 C++ 互操作与所有权模型的复杂度会拖慢落地。X 的 FIR 应比 SemIR 更早定义序列化/验证器。

---

### 3.20 modular/modular — 30,261 ★ · 新语言（证据 B）

| 项 | 内容 |
|---|---|
| 实现语言 | Mojo/Python/C++ |
| 入口 | `max/mojo/max/_driver`、`_runtime`、`_plugin`；`max/python/max/interpreter.py` |
| 流水线 | Mojo 源码 →（闭源编译器）→ MLIR/LLVM；仓库内可见标准库与运行时 |
| IR | 仓库外（MLIR/LLVM 推断，未验证） |
| 类型 | Mojo 强类型 + 所有权/值语义（文档） |
| 内存 | 所有权/值语义（文档） |
| 执行 | JIT/AOT（编译器闭源） |
| 后端 | CPU/GPU |
| 工具链 | MAX 推理服务、包管理 |
| 增量 | 未知 |
| 证据 | B：`max/README.md`、`max/mojo/max/_driver/__init__.mojo`、`max/mojo/test/compile_test/compile.mojo`、`max/python/max/interpreter.py` |

**对 XCA2 的启示**：Mojo 是“Star 高但架构不可验证”的边界案例：仓库公开的是 MAX 推理服务、Mojo 标准库与运行时绑定，编译器不在其中。它可以作为“AI/GPU 语言”的需求证据（Python 语法 + 系统性能 + GPU），但不能作为编译架构证据。本文把它标为 B，并在所有跨项目统计中单列，避免用 30k ★ 给闭源架构加权。

---

### 3.21 半深读：elixir-lang/elixir — 26,855 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | Elixir/Erlang |
| 入口 | `lib/elixir/src/elixir_compiler.erl`、`elixir_parser.yrl`（yecc） |
| 流水线 | 源码 → quoted AST → 宏展开（`elixir_expand.erl`）→ Erlang abstract forms（`elixir_erl.erl`）→ BEAM |
| IR | Elixir AST → 展开 AST → Erlang AST → BEAM 字节码 |
| 类型 | 动态；协议/行为；无静态类型 |
| 内存 | BEAM 每进程 GC |
| 执行 | BEAM 字节码 VM |
| 后端 | BEAM |
| 工具链 | Mix/IEx/Language Server |
| 增量 | 无（Mix 编译缓存） |
| 证据 | S：`lib/elixir/src/elixir_compiler.erl`、`elixir_erl.erl`、`elixir_expand.erl`、`elixir_parser.yrl` |

**对 XCA2 的启示**：Elixir 是“前端复用宿主编译器”的典型：它不生成机器码，而是把宏展开后的 AST 翻译成 Erlang forms，交给 `compile` 模块。X 的 Tier2 源码后端可以借鉴这种“生成目标语言 AST，而不是字符串拼接”的做法；宏展开阶段也说明：**语法糖必须在进入核心 IR 前完全消除**，否则后端会被迫理解所有语言特性。

---

### 3.22 半深读：openjdk/jdk — 23,614 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | Java/C++ |
| 入口 | `src/jdk.compiler/.../main/JavaCompiler.java`、`parser/JavacParser.java` |
| 流水线 | parse → enter → attr/typecheck（`comp/Attr.java`）→ gen（`jvm/Gen.java`）→ ClassFile |
| IR | AST（JCTree）→ 类型化树 → 字节码 |
| 类型 | 名义类型 + 泛型擦除 + 注解处理 |
| 内存 | G1/ZGC/Shenandoah 等 |
| 执行 | 模板解释器 + C1/C2 分层 JIT |
| 后端 | JVM 字节码 |
| 工具链 | javac/jshell/javadoc |
| 增量 | 无（构建工具负责） |
| 证据 | S：`JavaCompiler.java`、`JavacParser.java`、`comp/Attr.java`、`jvm/Gen.java`、`hotspot/share/opto/compile.cpp`、`interpreter/templateInterpreter.cpp`、`gc/g1/g1CollectedHeap.cpp` |

**对 XCA2 的启示**：javac 是“前端直接生成稳定字节码 ABI”的典范：ClassFile 格式三十年不变，使 JVM 生态可以独立演进。X 的 `.xif` 应学习这种“稳定接口 + 多实现”的思路；HotSpot 的分层 JIT（解释器→C1→C2）则说明执行分层需要独立的 profiling/去优化机制，X 首版不 JIT 是正确的范围控制。

---

### 3.23 半深读：oracle/graal — 21,769 ★ · 运行时/VM

| 项 | 内容 |
|---|---|
| 实现语言 | Java |
| 入口 | `compiler/.../GraalCompiler.java`；`truffle/.../TruffleLanguage.java` |
| 流水线 | 字节码/AST → StructuredGraph → 高中低 tier phases → LIR → 机器码 |
| IR | 图 IR（`Graph.java`）+ LIR（`LIR.java`） |
| 类型 | JVMCI 类型系统；Truffle 动态类型 + 特化 |
| 内存 | 宿主 GC |
| 执行 | JIT（Graal）+ Truffle AST 解释 + Native Image AOT |
| 后端 | AMD64/AArch64 |
| 工具链 | Polyglot API/Espresso/Native Image |
| 增量 | 无 |
| 证据 | S：`GraalCompiler.java`、`phases/Phase.java`、`lir/LIR.java`、`graph/Graph.java`、`TruffleLanguage.java`、`NativeImageGenerator.java`、`Engine.java` |

**对 XCA2 的启示**：Graal 的图 IR + 分阶段 phase suite 证明“优化管线可以按高/中/低 tier 组织”，每层只保留少量不变量；Truffle 的“AST 解释器 + 部分求值”则是动态语言的另一条 JIT 路径。X 不引入 Graal，但其“图 IR 作为优化核心、LIR 作为发射前形态”的分层可作为 XIR 方言划分的参照。

---

### 3.24 半深读：cisco/ChezScheme — 7,394 ★ · 官方实现

| 项 | 内容 |
|---|---|
| 实现语言 | Scheme/C |
| 入口 | `s/compile.ss`；`IMPLEMENTATION.md` |
| 流水线 | 宏展开 → cp0/cptypes/cpletrec 等源到源 pass → cpnanopass（上百个小 pass）→ 机器码 |
| IR | 多级 nanopass 语言（`np-languages.ss`），逐层降低 |
| 类型 | 动态；运行期检查 |
| 内存 | 精确 GC（C 内核） |
| 执行 | AOT 原生 |
| 后端 | x86_64/arm64/ppc32 等 |
| 工具链 | REPL/编译文件/自举 |
| 增量 | 增量编译/库 |
| 证据 | S：`s/cpnanopass.ss`、`s/cp0.ss`、`s/base-lang.ss`、`c/gc.c`、`c/alloc.c`、`IMPLEMENTATION.md` |

**对 XCA2 的启示**：Chez 是“nanopass 哲学”的极致：每个 pass 只做一件小事，语言定义随 pass 逐层缩小，正确性容易局部验证。XCA2 的 XIR 方言不必复制上百层，但应学习“每层有形式化语法 + 验证器”的做法；Chez 的自举也说明编译器源码本身可以是语言的最佳测试集。

---

### 3.25 半深读（榜外）：SWI-Prolog/swipl-devel — 逻辑语言代表

| 项 | 内容 |
|---|---|
| 实现语言 | C/Prolog |
| 入口 | `src/pl-wam.c`；`boot/init.pl` 自举 |
| 流水线 | 读项 → 编译为 WAM 指令（`pl-comp.c`）→ 执行 |
| IR | WAM 指令/谓词子句 |
| 类型 | 动态；模式匹配/回溯 |
| 内存 | 分代/增量 GC（`pl-gc.c`）+ 栈/堆分段 |
| 执行 | WAM VM + 动态索引 + tabling（`pl-tabling.c`） |
| 后端 | WAM |
| 工具链 | REPL/调试器/包 |
| 增量 | 无 |
| 证据 | S：`src/pl-wam.c`、`pl-comp.c`、`pl-index.c`、`pl-tabling.c`、`pl-gc.c`、`boot/init.pl` |

**对 XCA2 的启示**：SWI-Prolog 不在 Star 榜内，但补足了 Top 20 缺失的逻辑语言范式：WAM 的“编译为专用指令 + 动态索引 + tabling”说明专用 VM 仍能在通用语言生态中生存。X 的模式匹配决策树（ADR-011 相关）可借鉴其索引机制；但 X 不走逻辑语言路线，此 profile 只作为家族覆盖，不进入排名统计。

---

## 第 4 章 80 个抽样聚合

### 4.1 抽样口径

第 21–100 名共 80 个项目。每个项目读 README、顶层目录树、`languages` 统计与最近提交；不逐行读源码。证据等级统一为 D（Mojo 已是 B，不在 80 内）。聚合统计如下。

### 4.2 分布

| 维度 | 分布 |
|---|---|
| 类别 | 官方 28、转译器 16、运行时/VM 14、替代实现 11、新语言 8、教学 3 |
| 执行模型 | AOT 20、转译 19、字节码 VM 13、JIT 11、树遍历 9、分层/混合 8 |
| 内存模型 | 宿主/线性内存 36、追踪式 GC 24、手动/所有权 10、引用计数 8、ARC 1、未知 1 |
| 星数中位数 | 9,329 ★（Top 20 为 43,636 ★） |
| 明确 Wasm 后端目标 | 9 个（全榜 15 个；另 6 个 Wasm 运行时单列） |
| 工具链含 LSP/分析器 | 8 个（表 B 的保守计数；外部 LSP 未计入） |
| 编译器级增量 | 19 个（全榜 31 个） |
| IR 列有分层箭头 | 70 个；其中 18 个只有 AST（或 AST→目标源码），没有独立 IR |

> 这些计数来自表 B 的结构化字段，是“可验证的显式声明”，不是对每个仓库的穷尽审计。转译器的“宿主 GC”、Wasm 运行时的“线性内存”都归入 `host`，避免把宿主能力算成实现自身的 GC。

### 4.3 五条聚合洞察

**1）两端分化：完整编译器 vs 薄转译器。**

80 个项目中，28 个官方实现、14 个运行时/VM 具备“前端 + IR + 执行/后端”的完整链路；16 个转译器则只做“AST → 目标源码”。中间形态（只有 AST 解释器、没有 IR）集中在 shell、教学实现与小语言。XCA2 的目标是完整链路，但应允许 Tier2 源码后端只消费 XIR 的合法化子集，避免为每个目标复制前端。

**2）手写解析器是绝对主流，生成器只用于成熟/遗留语法。**

25 个深读/半深读项目中，21 个手写解析器；生成器只有 3 个：CPython 的 pegen、PHP 的 re2c/Lemon、Elixir 的 yecc。原因不是“生成器不好”，而是手写解析器更容易做错误恢复、增量重解析、保留 trivia——这正是 X-Syntax 无损 CST 的需求。X 应坚持手写 lexer/parser，不引入 parser generator。

**3）SSA 不是普遍需求，而是“优化型编译器”的标志。**

在深读项目中，Go、Rust、Swift、Julia、Zig、V8、Graal、Chez 使用 SSA/图 IR；CPython、PHP、Lua、QuickJS、PowerShell、Nushell、Fish 使用字节码/表达式树/树遍历。分界不在语言是否“高级”，而在是否要做全局优化/寄存器分配。XCA2 的 SSA MIR 是为 Tier1 优化服务的；解释器路径可以直接消费 FIR 或低层字节码，不必强行走 SSA。

**4）内存管理呈“三极”：追踪式 GC、引用计数、手动/所有权。**

全榜 100 个项目中，追踪式 GC 27、引用计数 10、ARC 2、手动/所有权 18、宿主/线性内存 42。托管语言仍以 GC 为默认；RC 集中在 Swift/Pony/Nim/Carp/Roc/PHP 等“确定性/低延迟”路线；手动/所有权集中在新系统语言（Zig、Odin、C3、V、Carbon）。X 的 Perceus 属于 RC 极，且是少数把 RC 前移到编译期做 borrow/reuse 的实现——这是差异化，不是主流。

**5）Wasm 同时是“后端目标”和“运行时类别”。**

全榜 15 个语言实现明确把 Wasm 作为后端目标：Rust/Go/Zig/Swift/Kotlin/Dart/TinyGo/AssemblyScript/Roc 等把它当后端；另有 6 个 Wasm 运行时（Wasmtime/Wasmer/WasmEdge/wasm3/wazero/WAMR）进入 Top 100。Wasm 已不是“浏览器附属”，而是独立部署目标。XCA2 的选择是**由 LLVM 文本后端导出 `wasm32-wasi`**，而不是新增独立 Wasm 后端；这样复用 LLVM 的目标合法化/结构化/链接，避免再维护一套 Wasm ABI 与组件模型。

> 计数口径：15 个“语言实现把用户程序编译到 Wasm”（含 Scala.js 实验性后端；`microsoft/TypeScript` 的 `backend_targets` 含 Wasm，指其编译器自身可分发为 Wasm，不计入）；6 个“本身是 Wasm 运行时”的项目单列。

### 4.4 异常值

| 项目 | 为什么异常 | 对架构评审的价值 |
|---|---|---|
| `kanaka/mal`（10,783 ★） | 同一 Lisp 解释器用数十种语言实现，按 11 步教学组织 | 跨语言实现对照的最佳样本；证明“解释器核心”可以极小 |
| `rui314/chibicc`（12,028 ★） / `8cc`（6,429 ★） | 教学型 C 编译器，直接生成 x86-64 汇编 | 证明“小体积、单文件、无 IR 优化”也能完整实现 C11 子集 |
| `CanadaHonk/porffor`（5,488 ★） | 全 AOT 的 JS 引擎：JS→自有 IR→C→原生，无解释器/JIT | 挑战“JS 必须 JIT”的假设；AOT + 运行时库是可行路线 |
| `luau-lang/luau`（6,207 ★） | 字节码 VM + 可选 native codegen，仓库含 Compiler/VM/CodeGen | 渐进类型 + 双执行模式的样本 |
| `roc-lang/roc`（6,341 ★） | 新编译器用 Zig 重写，强调平台/应用分离与 RC | “新语言重写编译器”的 2026 案例；架构未稳定 |
| `cisco/ChezScheme`（7,394 ★） | nanopass 编译器，上百个小 pass，自举 | 低星但架构复杂度高，说明 Star 与质量无关 |
| `microsoft/typescript-go`（26,033 ★，归档） | 原生移植完成后的暂存库 | 高星归档项目；排名需标注 archived |

---

## 第 5 章 与 TIOBE 第一轮的交叉验证

### 5.1 映射：GitHub 项目 → 第一轮 10 家族

GitHub 类别（official/transpiler/...）与 TIOBE 家族不是一一对应；下表按“主要架构证据”做映射，一个项目可出现在多行。

| 第一轮家族 | GitHub 证据（代表项目） | 第一轮结论 | 本轮判定 |
|---|---|---|---|
| 1 静态 + SSA + LLVM/机器码 | Go、Rust、Swift、Zig、Julia、Carbon、Crystal、Nim、Odin、C3、TinyGo、GCC、chibicc | SSA/phi、pass pipeline、target 描述 | **证实**；但 Go/Zig 证明自研后端可行，LLVM 非唯一 |
| 2 托管字节码 + 分层 JIT | OpenJDK、Kotlin、Scala、Roslyn、.NET、Mono、Groovy、Clojure、PowerShell | 字节码 ABI、分层、去优化 | **证实**；分层是托管语言默认，X 首版不 JIT 但需预留 |
| 3 动态解释器 + 特化/JIT | CPython、V8/Node、Deno、Bun、Ruby、PHP、QuickJS、LuaJIT、Luau、Hermes | 特化、inline cache、解释器作 oracle | **证实**；动态语言需要执行梯度，但 AOT（Porffor）是反例 |
| 4 查询驱动/增量/IDE | rustc、TypeScript/tsgo、Kotlin K2、Roslyn、ReScript、Scala.js/Native | 查询图、红绿树、错误恢复、取消 | **证实**；增量从 IDE 特性变为编译器核心 |
| 5 多层 IR/方言 | rustc、Swift SIL、Zig AIR、Julia SSA、Carbon SemIR、Chez nanopass、Graal 图 IR | 每层少而不变量、渐进 lowering、legality | **证实**；层数收敛为 3–5 层，每层配验证器 |
| 6 函数式/效果/类型类 | OCaml、Scala 3、PureScript、Elm、Roc、Unison、Racket、Clojure、Gleam、Elixir | 字典传递、模式匹配决策树、evidence | **部分证实**；效果系统采用度低，仍是设计赌注 |
| 7 RC/所有权 | Swift ARC、Rust 所有权、Pony ORCA、Nim ARC/ORC、Carp、Roc、PHP RC+GC | borrow/reuse/drop specialization、循环收集 | **证实**；RC 是小众但稳定的路线，X 的 Perceus 有同行 |
| 8 源到源/多目标 | TypeScript、Babel、SWC、oxc、Sucrase、CoffeeScript、GopherJS、Nuitka、Cython、Reason、ClojureScript、Haxe、Brython、Imba、Opal、Scala.js、porffor、Hy | 共享 shim、source map、结构化控制流 | **证实**；转译器是生态最大的一类，但架构深度差异极大 |
| 9 VM/并发运行时 | BEAM/Erlang/Elixir、JVM、CLR、Dart、Wasmtime、Wasmer、WasmEdge、wasm3、wazero、WAMR | 进程隔离、验证器、调度、快照 | **证实**；Wasm 运行时成为独立家族 |
| 10 专用/声明式 | （严格范围排除 SQL/HDL/证明助手） | 优化器为中心、RETE、领域 IR | **未验证**；留作后续专域语言研究 |

### 5.2 被证实的结论

1. **查询/增量是大型编译器的核心**：rustc 的 `rustc_incremental` dep-graph、TypeScript 的 `--incremental`、Kotlin 的 Gradle 增量、ReScript/Scala.js 的增量链接。XCA2 的 ADR-001 不是超前设计，而是跟随主流。
2. **多层 IR 各守少量不变量**：Swift SIL 的 OSSA、Zig 的 ZIR/AIR、Julia 的 SSA、Carbon 的 SemIR、Chez 的 nanopass，均以“每层可验证”为目标。XCA2 的 FIR/MIR/XIR 分层成立，但必须为每层写验证器。
3. **SSA 是优化型编译器的共识**：Go、Rust、Swift、Julia、Zig、V8、Graal、Chez 全部使用 SSA/图 IR。ADR-004 无需修改。
4. **接口文件与独立编译是大型项目标配**：Rust 的 `.rmeta`/rlib、TypeScript 的 `.d.ts`/`.tsbuildinfo`、Kotlin 的 TASTy、OCaml 的 `.cmi/.cmx`、Go 的 export data。ADR-010 的 `.xif` 方向正确，且应比原计划更早落地。
5. **编译器即库/稳定 API 是生态杠杆**：TypeScript 的 Compiler API、Roslyn 的 SyntaxTree/SemanticModel、Kotlin 的 FIR/IR、Deno/Bun 的嵌入 API。XCA2 需要 ADR-014。
6. **Wasm 是重要部署目标**：15/100 个项目把 Wasm 作为语言后端目标，Wasmtime/Wasmer/WAMR 等形成独立运行时家族。数据支持“需要 Wasm target”，但 X 选择经 LLVM 后端导出，不新增独立后端（ADR-013）。
7. **诊断质量是采用口碑**：Elm 以“编译错误像老师”著称，Rust 的 `--explain`/JSON 诊断、TypeScript 的快速修复、Carbon 的 LSP。XCA2 的“诊断即数据”应升级为诊断快照测试。
8. **手写解析器 + 无损 CST 是工具链前提**：21/25 深读项目手写解析器；formatter/LSP 的需求驱动了 trivia 保留。X-Syntax 的方向正确。

### 5.3 被挑战的结论

| 第一轮判断 | 挑战证据 | 对 XCA2 的影响 |
|---|---|---|
| “JIT 不是首版必需” | 17 个 JIT + 10 个分层/混合项目；主流动态语言几乎都有 JIT | 保持“首版不 JIT”，但 ADR-015 明确解释器/字节码接口，避免未来 JIT 重写前端 |
| “GC 不是 X 的路线” | 27 个追踪式 GC + 10 个 RC + 2 个 ARC；托管语言仍以 GC 为默认 | 保持 Perceus，但补“宿主/FFI 边界”和“环收集器”说明；不把 GC 当作落后 |
| “LLVM 生态引力强，但可自研” | Top 100 中至少 12 个项目用 LLVM（Swift/Kotlin Native/Carbon/Crystal/Nim/Odin/TinyGo/Roc/Scala Native/Julia/LLVM 系） | 保持零重依赖；Tier1 自研 + LLVM 文本双轨，避免 libLLVM 绑定 |
| “效果系统是下一代方向” | Top 100 中明确实现效果系统的只有 OCaml 5（effect handlers）等少数；Koka 未进榜 | 保持效果系统作为差异化赌注，但把 evidence passing 的运行时开销纳入基准，不做“为效果而效果”的优化 |
| “编译器架构越完整越好” | `mal`/`chibicc`/`fish` 等高星项目架构简单；`Chez` 低星但复杂 | 架构应与优化目标匹配；XCA2 的完整性针对多后端/增量/AI 友好，不是通用标准 |

### 5.4 反例与边界

- **高星但架构简单**：`mal`（教学）、`chibicc`/`8cc`（教学 C）、`fish`（树遍历 shell）、`Gravity`（小型字节码 VM）。它们的 Star 来自“可读/可学/可嵌入”，不是架构复杂度。
- **低星但架构独特**：`ChezScheme`（7,394 ★，nanopass）、`Janet`（4,506 ★，榜外）、`SWI-Prolog`（榜外，WAM/tabling）。Star 排名会系统性低估这类项目。
- **高星但架构不可验证**：`modular/modular`（30,261 ★，编译器闭源）。本文标 B，不把它纳入架构统计的强证据。
- **高星但已归档/迁移**：`microsoft/typescript-go`（26,033 ★，归档），其架构证据已并入 `microsoft/TypeScript`。

### 5.5 对 XCA2 的净结论

第一轮的 XCA2 骨架（查询、无损 CST、FIR/MIR/XIR、Perceus、证据传递、能力化后端、`.xif`）在 GitHub 数据下**没有被推翻**；被强化的是“工具链/生态”维度（Wasm 目标验证、driver API、包管理、一致性套件），被削弱的是“效果系统是主流”的叙事。第二轮因此不是改方向，而是**补生态层**：在不引入重依赖的前提下，把 XCA2 从“编译器内核”扩展为“语言实现平台”。

---

## 第 6 章 对 X 的 15 条发现

每条格式：**证据 → 对 XCA2 的影响 → 决策**。决策分为“保持 / 修订 / 新增 ADR”。

### 6.1 分层执行是动态语言的默认答案

- **证据**：V8（Ignition→Sparkplug→Maglev→Turbofan）、CPython（字节码+copy-and-patch JIT）、PowerShell（表达式树+阈值编译）、Julia（JIT+解释器）、LuaJIT（trace JIT）。
- **影响**：X 若首版只有 AOT，REPL/脚本体验会落后；若首版就做 JIT，范围会失控。
- **决策**：**保持**“解释器 + AOT、首版不 JIT”，**新增 ADR-015** 定义执行分层与 JIT 预留接口（字节码/IR 稳定、profiling 钩子、去优化元数据）。

### 6.2 静态 AOT 语言并未统一到 LLVM

- **证据**：Go 自研 SSA/obj 后端、Zig 自研 x86_64 后端、V 的 C/amd64/V/Wasm 多后端、Chez 自研机器码；同时 Swift/Kotlin Native/Carbon/Crystal/Nim/Odin/TinyGo/Roc 使用 LLVM。
- **影响**：X 的“零重依赖 + 自研后端”不是孤例；但 LLVM 仍是多数静态语言的选择，X 不能宣称“LLVM 将被取代”。
- **决策**：**保持** Tier1 自研 Native/Zig + LLVM 文本多轨；LLVM 文本后端兼作 `wasm32-wasi` 目标，不新增独立 Wasm 后端；不引入 libLLVM。

### 6.3 托管语言仍以追踪式 GC 为默认

- **证据**：全榜追踪式 GC 27、宿主 GC 42；JVM/CLR/BEAM/V8/JSC/CPython/Ruby/PHP 全部有 GC。
- **影响**：Perceus 是差异化路线，不是“行业默认”；X 必须在文档中明确“为什么不用 GC”，并用基准证明 RC 的延迟/吞吐优势。
- **决策**：**保持** Perceus + 堆头 RC；**修订**运行时章节，补“与宿主 GC/FFI 的边界”和“环收集器默认关闭”的成本说明。

### 6.4 RC/所有权路线有稳定同行

- **证据**：Swift ARC、Rust 所有权、Pony ORCA、Nim ARC/ORC、Carp 借用检查、Roc RC、PHP 引用计数+循环 GC。
- **影响**：X 的 Perceus 不是孤立赌注；Swift 的 SIL 证明“高层 IR 承载所有权”可行，PHP 证明“RC+环收集”可产品化。
- **决策**：**保持** ADR-005/006；**修订** MIR 设计，明确 `dup/drop/reuse` 是一等指令（对齐 SIL），而不是 HIR 元数据。

### 6.5 SSA 是优化型编译器的共识

- **证据**：Go SSA、rustc MIR、Swift SIL、Julia SSA、Zig AIR、V8 Turbofan/Turboshaft、Graal 图 IR、Chez nanopass。
- **影响**：ADR-004 是正确的；没有 SSA，Tier1 的寄存器分配/全局优化无法实现。
- **决策**：**保持** ADR-004；M4 的验收必须包含“SSA 验证器 + 至少 3 个全局优化 pass”。

### 6.6 多层 IR 收敛为 3–5 层

- **证据**：Rust（HIR/THIR/MIR/LLVM）、Swift（AST/SIL/LLVM）、Zig（AST/ZIR/AIR/机器码）、Julia（AST/lowered/SSA/LLVM）、Carbon（parse tree/SemIR/LLVM）、Chez（nanopass 多级）。
- **影响**：XCA2 的 FIR/MIR/XIR 三层是合理区间；层数过多会增加维护成本，过少会把语义压到后端。
- **决策**：**保持** 三层；**修订**为每层增加“形式化语法 + 验证器 + 稳定打印”，避免 IR 成为“结构体集合”。

### 6.7 接口文件/独立编译是大型项目标配

- **证据**：Rust `.rmeta`/rlib、TypeScript `.d.ts`/`.tsbuildinfo`、Kotlin TASTy、OCaml `.cmi/.cmx`、Go export data、Java ClassFile。
- **影响**：`.xif` 不是可选优化，而是增量/多包/多实现的基础。
- **决策**：**修订**路线：`.xif` 从 M3 提前到 M2 的最小可用版本（签名+效果+borrow+实例），M3 补内容哈希/依赖图。

### 6.8 查询/增量从 IDE 特性变为编译器核心

- **证据**：rustc 的 dep-graph、TypeScript 的增量/项目引用、Kotlin 的增量编译、ReScript/Scala.js 的增量链接、Deno 的多层缓存。
- **影响**：X-Query 是 XCA2 的地基，不是“LSP 优化”。
- **决策**：**保持** ADR-001；M1 的验收必须是“未改动文件零重算 + 取消 + 并行确定性”。

### 6.9 编译器即库/稳定 API 是生态杠杆

- **证据**：TypeScript Compiler API、Roslyn SyntaxTree/SemanticModel、Kotlin FIR/IR、Deno/Bun 嵌入 API；反例是 rustc 的 `rustc_private` 不稳定。
- **影响**：X 若只提供 CLI，LSP/格式化/包管理/第三方工具都会重复实现前端。
- **决策**：**新增 ADR-014**：`x-driver` 提供稳定 Session/查询/诊断 API；内部 IR 默认私有，只通过 `.xif`/JSON 诊断/稳定 visitor 暴露。

### 6.10 Wasm 是重要部署目标，但不需要独立后端

- **证据**：全榜 15 个语言实现把 Wasm 作为后端目标；Rust/Go/Zig/Swift/Kotlin/Dart/TinyGo/AssemblyScript 把它当后端；另有 6 个 Wasm 运行时（Wasmtime/Wasmer/WasmEdge/wasm3/wazero/WAMR）进入 Top 100。
- **影响**：X 需要能产出 `wasm32-wasi`，但“需要 target”不等于“需要自研 Wasm 发射器”；独立后端会带来 32 位 ABI、Wasm 结构化、导入/导出、组件模型与另一套测试矩阵。
- **决策**：**新增 ADR-013**：Wasm 由 `x-codegen-llvm` 导出（`wasm32-wasi`/`wasm32-unknown-unknown`），driver 调用 `clang`/`llc` 链接；不设 `x-wasm`/`x-codegen-wasm`；M6 验证，组件模型/GC 不承诺。

### 6.11 包管理/工作区/构建缓存是语言体验的一部分

- **证据**：Cargo、Go modules、npm、Deno 的 lockfile/缓存、Bun 的包管理、Mix、SwiftPM、Kotlin Gradle。
- **影响**：语言采用度越来越取决于“开箱即用”的工具链，而不是编译器单点性能。
- **决策**：**新增 ADR-016**：定义 workspace/package/lockfile/内容寻址缓存的最小模型；M6 交付，不引入外部包管理器。

### 6.12 多实现生态需要一致性套件

- **证据**：Python（CPython/PyPy/RustPython/MicroPython）、Ruby（MRI/JRuby/TruffleRuby/mruby）、JS（V8/JSC/SpiderMonkey/Hermes/QuickJS）、C#（Roslyn/Mono/.NET）、Scheme（Chez/Racket/...）。
- **影响**：X 若未来有多个实现/后端，没有 conformance suite 就会语义漂移；当前已有 Java 字符串比较 bug 的先例。
- **决策**：**新增 ADR-017**：把一致性套件从“测试策略”提升为 ADR；定义语言级测试格式、后端矩阵、允许的目标差异（浮点/顺序）。

### 6.13 诊断质量是采用口碑

- **证据**：Elm 的错误信息、Rust 的 `--explain`/JSON、TypeScript 的快速修复、Carbon 的 LSP；反之，诊断差的编译器即使架构先进也难获社区。
- **影响**：XCA2 的“诊断是数据”需要产品化：错误码、span、修复建议、快照测试、JSON 输出。
- **决策**：**保持**诊断即数据；**修订**第 10 章，增加“诊断快照测试 + 错误码稳定性”门禁。

### 6.14 手写解析器是主流，生成器不是默认

- **证据**：25 个深读项目中 21 个手写；生成器仅 CPython（pegen）、PHP（re2c/Lemon）、Elixir（yecc）。
- **影响**：X-Syntax 的手写 CST/错误恢复方向正确；引入 parser generator 会牺牲 trivia/增量重解析。
- **决策**：**保持**手写 lexer/parser；不新增 parser generator 依赖。

### 6.15 效果系统采用度低，但仍是 X 的设计赌注

- **证据**：Top 100 中明确实现效果系统的只有 OCaml 5 等少数；Koka 未进榜；主流语言用异常/async/回调替代。
- **影响**：效果系统不会带来“Star 红利”，但它是 X 与主流语言差异化的核心；放弃它会让 X 变成“又一个 Rust/Go”。
- **决策**：**保持** evidence passing + one-shot 默认；**修订**基准策略：为 effect handler 增加运行时开销/代码体积的专项基准，用数据回答“代价是否可接受”。

### 6.16 决策汇总

| # | 发现 | 决策 | 对应 ADR/章节 |
|---:|---|---|---|
| 1 | 分层执行是默认 | 保持 + 新增 ADR-015 | 主文档 §5.13 |
| 2 | AOT 未统一到 LLVM | 保持自研多轨 | 主文档 §5.7 |
| 3 | GC 仍是主流 | 保持 Perceus + 修订边界 | 主文档 §5.8 |
| 4 | RC/所有权有同行 | 保持 + 修订 MIR | ADR-005/006 |
| 5 | SSA 是共识 | 保持 | ADR-004 |
| 6 | 多层 IR 3–5 层 | 保持 + 验证器 | 主文档 §5.4–5.6 |
| 7 | 接口文件标配 | 修订（前移） | ADR-010 |
| 8 | 查询/增量核心化 | 保持 | ADR-001 |
| 9 | 编译器即库 | 新增 ADR-014 | 主文档 §5.12 |
| 10 | Wasm 是重要部署目标 | 经 LLVM 导出，不设独立后端 | ADR-013 / 主文档 §5.11 |
| 11 | 包管理/缓存 | 新增 ADR-016 | 主文档 §5.14 |
| 12 | 多实现一致性 | 新增 ADR-017 | 主文档 §5.15 |
| 13 | 诊断口碑 | 修订测试 | 主文档 §10.13 |
| 14 | 手写解析器 | 保持 | 主文档 §5.3 |
| 15 | 效果系统赌注 | 保持 + 基准 | ADR-007 |

---

## 附录 A：候选池与排除清单

### A.1 候选池规模

| 项 | 数量 |
|---|---:|
| 候选项目（抓取元数据） | 211 |
| 元数据抓取失败 | 0 |
| 进入 Top 100 | 100 |
| 未进入 Top 100 但保留在候选池 | 111 |
| 排除项（不入候选池） | 44 |

### A.2 排除项分类

| 类别 | 数量 | 代表 |
|---|---:|---|
| 编译器基础设施 | 6 | LLVM/MLIR、Binaryen、wasm-tools、wabt、Emscripten、tree-sitter/ANTLR（工具） |
| 浏览器/游戏引擎 monorepo | 4 | WebKit、Gecko、Chromium、Godot |
| 编辑器/IDE | 4 | VS Code、Neovim、Emacs、Vim |
| 格式化/检查/打包工具 | 7 | rust-analyzer、Biome、Rome、Prettier、ESLint、esbuild |
| 专域语言/证明助手 | 19 | SQLite/DuckDB/Postgres、Verilator、Solidity、Lean/Coq/Agda/Idris2/F*/Dafny、Z3、Nix、Dhall、Jsonnet、CUE、Starlark、Typst、NASM |
| 非 GitHub 官方仓库/闭源 | 4 | Bash（Savannah）、Austral（GitLab）、Hare（sr.ht）、Jai（闭源） |

> 完整逐项理由见 `data/candidates_2026-12-08.json` 的 `excluded` 字段。

### A.3 边界案例复核

| 项目 | 结论 | 复核要点 |
|---|---|---|
| TypeScript | 纳入 | 2026 年官方编译器在 `tsc/`（Go），仓库仍是 TypeScript 语言的官方实现 |
| typescript-go | 纳入、标归档 | 原生移植暂存库，已归档；不重复计入架构统计的强证据 |
| node/deno/bun | 纳入 | 运行时包含语言前端/模块/执行，不是纯库 |
| wasmtime/wasmer/WasmEdge/wasm3/wazero/WAMR | 纳入 | 独立 Wasm 验证器/编译器/执行器 |
| TinyGo/GopherJS/yaegi | 纳入 | Go 的替代编译器/解释器 |
| mal/chibicc/8cc | 纳入、标教学 | 完整实现，但以教学为目的；不用于“生产架构”结论 |
| modular | 纳入、标 B | Mojo 编译器闭源；Star 高不等于架构公开 |

---

## 附录 B：数据源与复现

### B.1 抓取步骤

```bash
# 1. 候选池（211 项）已固化；逐项取元数据（仅复核时执行）
jq -r '.candidates[].full_name' data/candidates_2026-12-08.json |
  while read -r repo; do
    gh api "repos/$repo" \
      --jq '{full_name, stargazers_count, forks_count, language, archived, created_at, pushed_at, description}'
  done > raw.jsonl

# 2. 排序：star 降序，并列按 full_name 升序，取前 100
jq -s 'sort_by(-.stargazers_count, .full_name) | .[0:100]' raw.jsonl > top100.json

# 3. Top 20 深读（不 clone）
gh api repos/{owner}/{repo}/git/trees/main?recursive=1
gh api repos/{owner}/{repo}/contents/{path}

# 4. 80 抽样
gh api repos/{owner}/{repo}/readme
gh api repos/{owner}/{repo}/contents
gh api repos/{owner}/{repo}/languages
```

> 本次快照的 `stargazers_count` 已写入 `data/candidates_2026-12-08.json`，因此第 2 步也可直接对该文件的 `candidates` 数组排序复现；`data/github_top100_2026-12-08.json` 是排序后的存档，表 A/B 以它为准。

### B.2 复现边界

- 星数是 2026-12-08 的值；重新抓取会得到不同排名。
- 排名口径固定为 `stargazers_count`；若两项目并列，按 `full_name` 升序。
- 第 100/101 名边界：`marcobambini/gravity` 4,597 ★ vs `janet-lang/janet` 4,506 ★；第 102–105 名：`dotnet/fsharp` 4,360、`zsh-users/zsh` 4,355、`quickjs-ng/quickjs` 4,279、`koka-lang/koka` 4,151。
- 所有表内星数必须与 `github_top100_2026-12-08.json` 一致；不一致视为文档 bug。

---

## 附录 C：类别与维度定义

### C.1 类别

| 类别 | 定义 | 例子 |
|---|---|---|
| `official` | 语言官方/基金会维护的实现 | Go、Rust、CPython、OpenJDK |
| `alternative` | 同一语言的独立/替代实现 | RustPython、MicroPython、Mono、HHVM |
| `runtime-vm` | 独立运行时/VM/引擎，可能服务多种语言 | V8、Deno、Bun、Wasmtime、Graal |
| `transpiler` | 源到源编译器，不直接生成机器码 | Babel、SWC、TypeScript、GopherJS |
| `new-language` | 新语言的首个实现 | Zig、Carbon、Mojo、Roc、Pony |
| `educational` | 以教学/参考为目的的完整实现 | mal、chibicc、8cc |

### C.2 执行模型

| 取值 | 定义 |
|---|---|
| `AOT` | 编译期为目标生成代码/字节码，运行期不重编译 |
| `JIT` | 运行期编译热点（含分层 JIT） |
| `bytecode-vm` | 生成字节码并由 VM 解释执行 |
| `tree-walk` | 直接遍历 AST/表达式树求值 |
| `transpile` | 输出另一种语言源码，由目标工具链继续处理 |
| `mixed` | 同时具备两种以上主路径（如解释+JIT、字节码+AOT） |

### C.3 内存模型

| 取值 | 定义 |
|---|---|
| `tracing-gc` | 标记/清扫/复制等追踪式 GC |
| `rc` | 引用计数（含循环收集） |
| `arc` | 编译期插入的自动引用计数（Swift） |
| `manual` | 手动分配/所有权/借用，无自动回收 |
| `host` | 复用宿主运行时 GC，或 Wasm 线性内存 |
| `unknown` | 公开资料不足 |

### C.4 证据等级

见 §1.5。S 必须给出仓库内路径；D 至少读 README/顶层树；B 只从产物/行为推断；C 无公开资料。

---

## 附录 D：术语

| 术语 | 含义 |
|---|---|
| AOT | Ahead-of-Time，提前编译 |
| JIT | Just-in-Time，运行期编译 |
| SSA | Static Single Assignment，静态单赋值 |
| CFG | Control Flow Graph，控制流图 |
| MIR | Mid-level IR，中层 IR |
| FIR | Fully-typed IR，X 的完整类型化 IR |
| XIR | X 的方言化低层 IR |
| RC | Reference Counting，引用计数 |
| ARC | Automatic Reference Counting，自动引用计数 |
| Perceus | Koka 的编译期 RC/复用算法 |
| Evidence passing | 效果处理器以证据/字典参数传递的实现方式 |
| .xif | X 接口文件（签名/效果/borrow/实例） |
| Wasm | WebAssembly |
| WASI | WebAssembly System Interface |

更完整的编译器术语见 [TIOBE_COMPILER_ANALYSIS_2026.md 附录 C](./TIOBE_COMPILER_ANALYSIS_2026.md#附录-c术语表)。

---

*本文是第二轮证据文档；设计结论与 ADR 修订见 [COMPILER_ARCHITECTURE_2026.md](./COMPILER_ARCHITECTURE_2026.md) v2.0。*
