# CLAUDE.md — x-codegen

**代码生成公共层**：trait、配置、共享缓冲与 XIR 重导出。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 核心 trait（`src/lib.rs`）

```rust
pub trait CodeGenerator {
    type Config;
    type Error;
    fn new(config: Self::Config) -> Self;
    fn generate_from_ast(&mut self, program: &AstProgram) -> Result<CodegenOutput, Self::Error>;
    fn generate_from_hir(&mut self, hir: &x_hir::Hir) -> Result<CodegenOutput, Self::Error>;
    fn generate_from_lir(&mut self, lir: &x_lir::Program) -> Result<CodegenOutput, Self::Error>;
}
```

- **`CodegenOutput`**：`files: Vec<OutputFile>`，每个含 `path`、`content`、`file_type`。
- **`DynamicCodeGenerator`**：类型擦除、供 CLI 动态分发；部分后端默认 `generate_from_lir` 未实现会返回 `UnsupportedFeature`。

## XIR 后端契约（`src/backend.rs`）

XCA2 的目标接口，与上面的 legacy `CodeGenerator` 并存：

```rust
pub trait Backend {
    type Config;
    fn capabilities(&self) -> BackendCapabilities;
    fn legalize(&self, ctx: &mut x_xir::Context, module: &mut x_xir::Module, target: &TargetSpec) -> Result<(), BackendError>;
    fn emit(&mut self, ctx: &x_xir::Context, module: &x_xir::Module, out: &mut dyn Write) -> Result<EmitOutput, BackendError>;
    fn link(&self, artifacts: &[Artifact], output: &Path, options: &LinkOptions) -> Result<(), BackendError>;
}
```

- `Tier` / `BackendCapabilities`（structured CFG、SIMD、指针宽度等）描述后端能力。
- `DynBackend` 为 `Backend` 提供类型擦除；`BackendRegistry` 用 `BTreeMap` 保证名称顺序稳定。
- `BackendError::{Unsupported, Legalize, Emit, Link, Verification, Io}` 统一错误面。
- 已注册适配器（13 个发射器）：Tier1 为 Zig/Native/LLVM，Tier2 为 TS/Python/Rust/C/Java/C#/Swift/Erlang；legalize 均走共享 `x_xir::legalize_for_target` + 指令选择 `select_target_intrinsics`（数学内建）+ `select_target_casts`（窄化 cast → `trunc8|16|32`）+ `select_target_cmps`（比较 → `x.target.<arch>.cmp`），多数 emit 克隆 `Context`（`structure_region` 需 `&mut` 分配槽位）；既有后端仍走 `CodeGenerator` + LIR。

## 其他常用项

- **`CodeBuffer`**（`src/utils.rs`）：缩进与拼接，后端普遍持有一个实例。
- **`headers`** / **`generate_header_with_version`**：生成文件头注释。
- **`src/xir/`**：XIR 相关定义（`pub use xir::*`）。
- **`Target` / `OutputFormat` / `FileType`**（`src/target.rs`）：CLI `compile` 与后端选择。

## 测试

```bash
cd compiler && cargo test -p x-codegen
```
