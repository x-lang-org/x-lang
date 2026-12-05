# CLAUDE.md — x-codegen-zig

**Zig 后端**：从 **AST**（及 trait 中的 HIR/LIR 路径）生成 **Zig 0.16** 风格源码，再由系统 **`zig`** 编译为本机或 Wasm。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 主要类型（`src/lib.rs`）

- **`ZigBackend`** + **`ZigBackendConfig`**（`output_dir`、`optimize`、`debug_info`、**`target: ZigTarget`**）。
- **`ZigTarget`**：`Native`、`Wasm32Wasi`、`Wasm32Freestanding` → `as_zig_target()` / `output_extension()`。
- 实现 **`x_codegen::CodeGenerator`**（文件末尾 `impl CodeGenerator for ZigBackend`）：主路径为 **`generate_from_lir`**（AST 路径已移除）；生成前会做 `transform_xvalue_method_calls`（含 `fuse_list_get_unbox` 把 `__index__` + 解箱融合为 `x_list_get_double/int`）。

## 优化说明

`x compile` 默认使用 **ReleaseFast**（`ZigBackendConfig::optimize`）；`--debug` 生成未优化版本。数值循环在 Debug 下会慢约 20 倍。

代码生成会按 IR 形状/类型做以下通用优化（不含任何 benchmark 特判）：

- **列表读写融合**：`transform_xvalue_method_calls` 中的 `fuse_list_get_unbox` 把相邻的 `__index__` + `x_as_double`/`x_as_int` 改写为 `x_list_get_double`/`x_list_get_int`；类型化列表路径另有 `__x_list_get_*`/`__x_list_set_*` 辅助函数。
- **短字面量字符串比较**：`==`/`!=` 一侧为字符串字面量时生成 `xStrEqLit(__s, __lit)`，直接按字节比较并检查 NUL 终止符，避免通用字符串比较的间接调用。
- **浮点/整数混合算术**：当浮点表达式的一侧是整数变量或整数字面量时，对非浮点操作数生成 `@as(f64, @floatFromInt(...))`，避免 Zig 类型错误。
- **字符串构建器**：pipeline 的 `string_builder` 选项传入后，循环内 `s = s + rhs` 走 `x_sb_append`（运行时摊还 O(1)）。

内部大量使用 **`x_codegen::CodeBuffer`**、`x_codegen::headers`，并匹配 **`x_parser::ast`** 的 `ExpressionKind`、`StatementKind` 等。

## 环境与 CLI

- 本机需 **Zig 0.16+**（当前在 0.17.1 上测试）；CLI 在 `tools/x-cli/src/commands/compile.rs` 中在 Zig 目标下构造 `ZigBackend` 并调用 `zig build-exe` 等。生成代码已对齐 0.16+ stdlib API（如小写 `@typeInfo` 标签 `.pointer`、`std.net.Server`）。

## 测试

```bash
cd compiler && cargo test -p x-codegen-zig
```
