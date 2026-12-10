# CLAUDE.md — x-codegen-typescript

**TypeScript 后端**：**AST → TS 源码**（`generate_from_lir` 等以 `impl CodeGenerator` 为准）。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 主要类型（`src/lib.rs`）

- **`TypeScriptBackend`**、**`TypeScriptBackendConfig`**（`output_dir`、`optimize`、`debug_info`）。
- **`impl x_codegen::CodeGenerator for TypeScriptBackend`**。
- 错误类型：**`TypeScriptResult<T>`** = `Result<T, x_codegen::CodeGenError>`。

依赖 **`x_parser::ast`**；输出经 **`CodeBuffer`** 拼接。

## XIR 发射器（`src/xir.rs`，M5 第一个真实发射后端）

- **`emit_module(context, module) -> Result<String, EmitError>`**：XIR → 可执行 JS 文本（Node 直接运行）。与参考执行器同子集：标量、动态集合与堆聚合（`x.rc.alloc`/`set_field`/`field` 发射为带 `__xtype` 标记的普通 JS 对象，枚举按 `T.V(...)`、对象按 `T{f: v, ...}` 格式化，与解释器一致）、直接调用与闭包间接调用（生成 `$xcall` 按 `__xtype` 分发到同名提升函数并传入捕获字段）、打印转换、`x.mir.dup`/`x.core.cast`；集外操作/未知 callee 硬报错（`EmitError::{UnsupportedOp,UnsupportedCallee,OperandCount,Structure}`），绝不生成对不存在函数的调用。`x_from_ptr_owned`/`x_as_ptr` 与 `x_from_ptr` 同臂恒等（本值模型下装箱/反箱均为身份）。
- 控制流优先用 relooper 树发射（`reloop_region` 证明可归约形状时直发 `if`/`while`/`switch`，旋转循环头 + 标签 `break`/`continue`，边赋值先写临时量保并行 phi 语义）；证明不了的形状（不可归约 CFG、内层循环对外层头的控制流、非空分支跳头/出口）整函数回退 dispatch 状态机形态，对不可归约 CFG 也正确，从不近似。Tier2 完整迁移仍待后续。
- 语义对齐点：整数除/模零检查在发射时生成抛错（JS 默认给 Infinity/NaN），浮点除放行 IEEE；`x_print` 对 Float 值走 `$xfmt` 助手（整数值浮点打印 `3.0`，与解释器 `format_value` 一致），浮点性沿 `x_from_double` 包装/算术/边赋值 fixpoint 传播。
- `main` 存在时尾部生成 `process.exitCode` 传递整数结果的 epilogue。
- 模块全局已支持：模块级 `x.core.global` 发射为 `let $g_<name> = <字面量初值>`，`x.core.store` 写回、函数内引用直接读变量。
- conformance 的 `TsXirOracle` 消费它：emit → 临时 `.js` → `node` 执行（105/105 例通过，含动态列表/映射、堆聚合、闭包、try/catch（MIR 错误标志降级）、`__index__` 字符串索引、`x.mir.dup`/`x.core.cast` 切片；其余子集外。无 `main` 时仅跳过不可发射的死函数以兼容库式模块）。
- 同时实现 `x_codegen::Backend`（`TsXirBackend`，Tier2）供 registry 选择；发射器接受合法化后的 `x.target.*` 内建 op 与窄化 cast 的 `trunc*` op（`legalize` 挂载 `select_target_casts` 与 `select_target_cmps`，cast 臂同机体处理；target cmp 经短名命中既有 cmp 臂）。

## CLI

- `x compile --emit ts` / `--target ts` 等路径在 `tools/x-cli/src/commands/compile.rs` 中选后端。

## 测试

```bash
cd compiler && cargo test -p x-codegen-typescript
```
