# CLAUDE.md — x-cli

**命令行**：二进制名 **`x`**（`Cargo.toml` 中 `[[bin]] name = "x"`）。编排解析 → 类型检查 → HIR → MIR → LIR → 后端。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 关键源文件

| 文件 | 作用 |
|------|------|
| `src/main.rs` | `clap` 子命令路由、`--verbose` / `-C` 等全局参数 |
| `src/pipeline.rs` | **`run_pipeline`** → `PipelineOutput { ast, hir, mir, lir }`；标准库路径、`ModuleResolver`、`type_check_with_big_stack*` |
| `src/commands/run.rs` | 解释执行路径（`x_interpreter::Interpreter::run`） |
| `src/commands/check.rs` | 仅解析 + 类型检查 |
| `src/commands/compile.rs` | **`--emit`**：`tokens`、`ast`、`hir`、`mir`、`lir`、`zig`、`c`、`rust`、`ts`、`js`、`dotnet`、`native`/`obj`（直出目标文件字节）等；**`--target`**：`native`（默认走 `x-codegen-native`；x86_64 Linux → ELF，x86_64 Windows → COFF）、`wasm*`、`zig`、`ts` 等 |

## 后端选择（`compile.rs` 摘要）

- **`Target::Native`**：`x_codegen_native::NativeBackend` 直出可重定位目标文件（x86_64 Linux → ELF，x86_64 Windows → COFF），再链接：Linux 主机用 `link_object_linux`（`cc`/`clang`/`gcc`），Windows 主机或交叉目标用 `link_object_zig`（`zig cc -target <triple>`，并一并编译 `xrt.c`）；不调用外部汇编器。
- **Zig 路径**：`x_codegen_zig::ZigBackend` + 系统 **`zig`** 编译。
- 其他：`TypeScriptBackend`、`RustBackend`、`CSharpBackend` 等按 `x_codegen::Target` 分支。

## XIR 调试输出

`x compile <file> --emit xir --print-ir-after-all` 打印未优化的 XIR，以及 `const-fold`、`dce` 每个 pass 后的确定性快照（与真实编译共用 `x_xir::PassManager`）。该 flag 接受 `--emit xir|xir-legal`；`--emit xir-legal` 额外跑共享 pass 并做宿主目标合法化（`x_xir::legalize_for_target` 盖 `target` 属性 + `x_xir::select_target_intrinsics` 数学内建选择 + `x_xir::select_target_casts` 窄化 cast 选择 + `x_xir::select_target_cmps` 比较选择，报告头含 `intrinsics=<n> casts=<n> cmps=<n>`）。`--emit zig-xir`/`ts-xir`/`llvm-xir`/`py-xir`/`rs-xir`/`c-xir`/`java-xir`/`cs-xir`/`swift-xir`/`erl-xir` 走同一下降路径后由 XIR 发射后端（`x-codegen-zig::xir`/`x-codegen-typescript::xir`/`x-codegen-llvm::xir`/`x-codegen-python::xir`/`x-codegen-rust::xir`/`x-codegen-c::xir`/`x-codegen-java::xir`/`x-codegen-csharp::xir`/`x-codegen-swift::xir`/`x-codegen-erlang::xir`）打印生成源码；`--emit native-xir` 由 `x-codegen-native::xir` 直出目标文件字节并写入源文件同名 `.o`/`.obj`。普通编译仍走 LIR，不会静默忽略；`--xir`（flag 门控、实验）则把主编译路径切到 XIR：经 `BackendRegistry` 对 native/zig/llvm Tier1 后端做 legalize→emit→link（`--no-link` 只写 `.o`/`.obj`、Zig 源码或 `.ll`），子集外硬报错不回退 LIR。LLVM 文本后端自身不实现 `link`，CLI 始终保留生成的 `.ll` 并调用 `zig cc -target <宿主三元组>` 编译链接（与 conformance 的 `LlvmXirOracle` 同一路径，无需本机 LLVM/clang）。

## 编译流水线选项（`pipeline.rs`）
`PipelineOptions { typed_lists, string_builder, arena_alloc }` 仅对 **Native / Zig** 目标开启（`run`、`check`、`--emit` 使用默认关闭的选项，便于查看未优化的 IR）：

- **`typed_lists`**：MIR 为 `[T]` 索引/写入生成类型化运行时原语（`x_list_get_double/int/ptr/str`、`x_list_set_*`、`x_list_push_*`），native 与 Zig 在调用点内联为带 kind/边界检查的直接槽读写；关闭时回退到 `__index__` + `x_as_*`。
- **`string_builder`**：LIR pass `optimize_string_builders` 把循环内 `s = s + rhs` 提升为 `x_sb_new/append/finish`，`finish` 在 `s` 被当作值使用前插入。
- **`arena_alloc`**：LIR pass `use_arena_alloc` 把编译器生成的 `malloc` 改走运行时 bump arena。
- **`X_DUMP_LIR=1`** 会在真实编译路径打印 pass 之后的 LIR；排查“pass 是否生效”时用它，而不是 `--emit lir`（后者不经过 pass）。

## 构建与测试

```bash
cd tools/x-cli && cargo build
cd tools && cargo test -p x-cli
```

## 依赖提示

需要 **Zig 0.16+** 在 `PATH` 中才能走完 Zig/Wasm 完整链接；纯 `run`/`check` 不依赖 Zig。

Rust LLVM 和有 Clang 的 Native 宿主链接优先使用系统库。若缺少 `x_now_ns` 、`x_string_hash`、`compute_pi_digits` 或正则辅助符号，可通过 `XLLVM` 指定 xllvm 可执行文件，或将 xllvm 加入 PATH，让 CLI 编译并链接 相应的 X 版 libx 模块。仍有旧运行时符号时，CLI 会继续链接 xrt 中尚未迁移的实现。
