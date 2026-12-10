# CLAUDE.md — x-conformance

**多实现/多后端一致性套件**（ADR-017）：TOML 用例 + 解释器 oracle 门禁，任何后端/实现都必须通过同一组用例。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)、架构主文档 §5.15 / §10.12。

## 布局

- `src/lib.rs`：`Case`/`LoadedCase`/`CaseError`（字段：`id`、`source`、`stdout`、`exit_code`、`stderr_contains`、`spec`、`tier`；`[targets]` 的 `tier1`/`tier2`）、递归发现 `discover()`（跳过 `known-diff/`）、glob 过滤 `matches_filter`、`Oracle` trait 与 `InterpreterOracle`、`compare`/`run_case`。
- `src/toml.rs`：零依赖 TOML 子集解析器（段、字符串/三引号、整数、布尔、数组、注释、行尾注释；重复键/段报错）。未知键拒绝（防拼写错误静默通过）。
- `src/main.rs`：CLI（`--root`、`--filter GLOB`、`--backend interpreter|xir-exec|ts|zig|native|llvm|python|rust|c|java|csharp|swift|erlang`、`--list`、`--json`），退出码 0=全过、1=有失败、2=用法/加载错误。子集模式（`xir-exec`/`ts`/`zig`/`native`/`llvm`/`python`/`rust`/`c`/`java`/`csharp`/`swift`/`erlang`）下集外用例报 skip 不计失败，仅 stderr 措辞不一致不计失败（实现相关）；默认 interpreter 模式严格比较。
- `tests/conformance/core/`：M5 基线 105 例（arith/bool/strings/collections/control/functions/types/option/stdlib/scope/effects/errors/lex），按 SPEC 章节演进。`source` 可为内联三引号文本或相对用例文件的 `.x` 文件路径。id 缺省由相对路径推导（`core/arith/add.toml` → `core/arith/add`）。
- `tests/suite.rs`：CI 门禁——全套对解释器 oracle 必须全绿（≥100 例），子集 oracle（XIR 执行器、TS、Zig、Native、LLVM、Python、Rust、C、Java、C#、Swift、Erlang）各有交叉测试（凡能跑必一致、支持数 ≥40 防静默缩水；node/zig/python/rustc/javac/dotnet/swiftc/erlc 缺失分别跳过对应门禁），`cargo test` 即跑。

## oracle 语义

`InterpreterOracle` 与 `x run` 同路径：`Session` + `DiskModuleLoader`（注入标准库前导，`X_ROOT` 可定位仓库根）→ `prepare` → `check` → 解释执行并捕获 stdout。parse/check/运行错误统一为 `Outcome{exit_code: 1, stderr}`。整条路跑在 64 MiB 栈线程上（前导注入后解析递归深，默认栈会溢出；CLI 类型检查同理用 32 MiB）。捕获用 `Interpreter::{capture_output,take_captured_output}`。

`XirOracle` 是第二 oracle：driver `check` → MIR → SSA → Perceus 插入 → XIR → `x_xir::XirExecutor` 执行 `main`（与 `--emit xir` 共用路径）。当前 105/105 例通过（try/catch 经 MIR 错误标志传播降级，无集外嗅探守卫）；集外用例（多数 extern）返回 `Err` 表示跑不了；`tests/suite.rs` 的交叉测试要求凡能跑必与期望一致（错误措辞除外）且支持数 ≥40，防止子集静默缩水。

`TsXirOracle` 是第三 oracle（第一个真实发射后端）：同一下降路径到 XIR → `x_codegen_typescript::xir::emit_module` → 临时 `.js` → `node` 执行；node 缺失或集外返回 `Err`。当前 105/105 例通过。两 oracle 共用 `lower_source_to_xir`（try/catch 已在 MIR 层降级为普通全局标志操作，无源码嗅探守卫）。

`ZigXirOracle` 是第四 oracle（第一个 Tier1 发射后端）：同一下降 → `x_codegen_zig::xir::emit_module` → 临时 `.zig` → `zig run` 执行；zig 缺失或集外返回 `Err`；suite 有交叉门禁（支持数 ≥40，`zig run` 逐例编译约 1–2 分钟）。当前 104/105 例通过（空程序无 `main` 按硬报错跳过）。

`NativeXirOracle` 是第五 oracle（直出机器码后端）：同一下降 → `x_codegen_native::xir::emit_object_bytes`（宿主 ABI：Windows=Win64/COFF，其余=SysV/ELF）→ 临时目标文件 → `zig cc` 链接 → 运行；zig 缺失或集外返回 `Err`；stdout 的 `\r\n` 归一化为 `\n`（Windows CRT 文本模式）；suite 有交叉门禁（支持数 ≥40）。当前 104/105 例通过（与 Zig 持平；集合切片含 XValue 参数整取 40B 落地修复，聚合切片含 `*struct` 裸指针类与生成式 `__x_print_ptr`，闭包切片含头字 cmp 链分发与 assign/边赋值/store 的类转换）。

`LlvmXirOracle` 是第六 oracle（LLVM IR 文本后端）：同一下降 → `x_codegen_llvm::xir::emit_module` → 临时 `.ll` → `zig cc -target <host>`（zig 内置 clang 接受 `.ll`，无需本机 LLVM）编译链接 → 运行；非 x86_64 宿主、无 `main`、zig 缺失或集外返回 `Err`；stdout `\r\n` 归一化；suite 有交叉门禁（支持数 ≥40）。当前 104/105 例通过（仅空程序无 `main` 跳过，与 Zig/Native 持平）。

`PythonXirOracle` 是第七 oracle（Tier2 Python 后端）：同一下降 → `x_codegen_python::xir::emit_module`（dispatch 形态）→ 临时 `.py` → `python`（回退 `python3`）执行；python 缺失或集外返回 `Err`；stdout `\r\n` 归一化；suite 有交叉门禁（支持数 ≥40）。当前 **105/105 例通过**（含空程序，与执行器/TS 持平）。

`RustXirOracle` 是第八 oracle（Tier2 Rust 后端）：同一下降 → `x_codegen_rust::xir::emit_module`（dispatch 形态，自带运行时前导）→ 临时 `.rs` → `rustc --edition 2021` 编译 → 运行；rustc 缺失、集外或编译失败返回 `Err`（发射失败与 rustc 失败都计 skip，故子集缩水靠支持数门禁 ≥40 兜底）；stdout `\r\n` 归一化；suite 有交叉门禁。当前 **105/105 例通过**（含空程序）。

`CXirOracle` 是第九 oracle（Tier2 C 后端）：同一下降 → `x_codegen_c::xir::emit_module`（dispatch 形态，自带运行时前导）→ 临时 `.c` → `zig cc -lm` 编译 → 运行；zig 缺失、集外或编译失败返回 `Err`（计 skip，子集缩水靠支持数门禁 ≥40 兜底）；stdout `\r\n` 归一化；suite 有交叉门禁。当前 **105/105 例通过**（含空程序）。

`JavaXirOracle` 是第十 oracle（Tier2 Java 后端）：同一下降 → `x_codegen_java::xir::emit_module`（dispatch 形态，自带运行时前导，单文件 `Main.java`）→ 临时目录 → `javac -encoding UTF-8` 编译 → `java` 运行；javac 缺失、集外或编译失败返回 `Err`（计 skip，靠支持数门禁 ≥40 兜底）；生成代码入口强制 UTF-8 输出；stdout `\r\n` 归一化；suite 有交叉门禁。当前 **105/105 例通过**（含空程序）。

`CsharpXirOracle` 是第十一 oracle（Tier2 C# 后端）：同一下降 → `x_codegen_csharp::xir::emit_module`（dispatch 形态，自带运行时前导，单文件 `Program.cs`）→ 临时目录（`Program.cs` + 脚手架 csproj，TFM 由 `dotnet --version` 主版本号推导）→ `dotnet build` 查退出码 → 直跑产物 dll；dotnet 缺失、集外或构建失败返回 `Err`（计 skip，靠支持数门禁 ≥40 兜底）；不用文件式 `dotnet run Program.cs`（NuGet 恢复警告污染 stdout）；生成代码入口强制 UTF-8 输出；stdout `\r\n` 归一化；suite 有交叉门禁。当前 **105/105 例通过**（含空程序）。

`SwiftXirOracle` 是第十二 oracle（Tier2 Swift 后端）：同一下降 → `x_codegen_swift::xir::emit_module`（dispatch 形态，自带运行时前导，单文件 `main.swift`）→ 临时 `.swift` → `swiftc` 编译 → 运行；swiftc 缺失、集外或编译失败返回 `Err`（计 skip，靠支持数门禁 ≥40 兜底）；stdout `\r\n` 归一化；suite 有交叉门禁。当前状态：开发机无 swiftc，oracle 未实跑（诚实标注，待有工具链的机器验证）。

`ErlangXirOracle` 是第十三 oracle（Tier2 Erlang 后端）：同一下降 → `x_codegen_erlang::xir::emit_module`（dispatch 形态，自带运行时前导，单文件 `main.erl`，ETS 堆 + map 槽位线程化）→ 临时目录 → `erlc` 编译 → `erl -s main main` 运行；erlc 缺失、集外或编译失败返回 `Err`（计 skip，靠支持数门禁 ≥40 兜底）；生成代码入口强制 Unicode 输出；stdout `\r\n` 归一化；suite 有交叉门禁。当前状态：**后端口径暂时跳过**（用户决定）。OTP 29 实跑为 62/104，且至少一例在生成的 dispatch 代码中不会终止；oracle 子进程没有超时，故 `cargo test` 会把该门禁标为 `#[ignore]` 避免挂起，待后端补完后再打开。手工运行：`cargo test -p x-conformance -- --ignored supported_cases_pass_against_erlang_oracle`（注意可能挂起）。

## 语义冻结与已知取舍

期望值只许来自「语义正确 + oracle 输出」双重核对。已冻结的解释器语义（SPEC 未另行定义时）：调用帧修改在返回时丢弃（闭包捕获不可变值可靠，捕获可变计数器不可靠，故用例用 `closure_adder` 不用计数器闭包）；块内 `let` 遮蔽只在块内有效、离开恢复外层（`save_block_bindings`），普通赋值穿透块作用域。

## 非目标（后续里程碑）

- CI 目前显式跑 Tier1 四种 oracle（`xir-exec`/`zig`/`native`/`llvm`，见 `.github/workflows/ci.yml`）；Tier2 由 `cargo test` 的交叉门禁在工具链可用时覆盖，gates 扩展到 Tier2 全绿属 M6。
- `known-diff/<backend>.toml` 差异白名单（需 issue/reason/expires ≤90 天）、JUnit 输出、浮点 approx/unordered 规范化。
- 诊断快照（§10.13）独立成型，未并入本套件。

## 测试

```bash
cd compiler && cargo test -p x-conformance
cd compiler && cargo run -q -p x-conformance -- --list
cd compiler && cargo run -q -p x-conformance -- --filter 'core/arith/*' --json
```
