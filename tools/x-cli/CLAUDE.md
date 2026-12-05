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
