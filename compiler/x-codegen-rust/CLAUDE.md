# CLAUDE.md — x-codegen-rust

**Rust 后端**：从 **AST** 与 **LIR** 发射 Rust 源码（见 `src/lib.rs` 中的 `RustBackend` / `RustBackendConfig`）。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 说明

- 本 crate **当前未实现** `x_codegen::CodeGenerator` trait（与 Zig/TS 等不同），以 **`RustBackend`** 上的生成方法及 CLI 调用为准。
- 大量使用 **`x_lir`** 类型（`Program`、`Expression`、`Statement` 等）与 **`x_codegen::CodegenOutput`** / **`OutputFile`**。

## XIR 发射器（Tier2）

`src/xir.rs` 的 `emit_module` 从统一 XIR 发射 Rust 源码，自带运行时前导（`PRELUDE`）：`XValue` 枚举逐一对应参考执行器的 `ExecValue`（含 `Display` 与全部运算语义）。`x_from_ptr_owned`/`x_as_ptr` 与 `x_from_ptr` 同臂恒等（本值模型下装箱/反箱均为身份）。

- dispatch 状态机形态（每块一个 `match _state` 分支，边赋值先算临时再写槽位）；函数名前缀 `_xfn_`；用户函数优先于前导外的同名 extern 走分发。
- 模块全局用 `thread_local!` + `RefCell<XValue>`；结构体用 `Rc<RefCell<StructObj>>`（`type_name`/`variants`/`field_names`/`fields`）。
- 闭包：`_xcall` 按结构体的 `type_name` 与模块收集的静态元数分发到提升函数。
- 无 `main` 时发射空 `fn main() {}`（与执行器空程序语义一致），未发射的死辅助函数补同元数桩（`panic!` 占位），已发射函数对它们的引用不能悬空。
- `main` 用 `catch_unwind` 包裹 `_xfn_main()`，panic 以退出码 1 结束（与其它后端一致，而非 rustc 默认 101）。
- 子集外硬报错，绝不静默近似；无 main 时例外：未发射辅助函数仅补桩。
- `RustXirBackend` 适配 `x_codegen::Backend`（Tier2，产物 `main.rs`，走共享 legalize 并挂载窄化 cast 与比较选择，发射器接受 `trunc*` op（target cmp 经短名命中既有 cmp 臂））。
- CLI：`x compile <file> --emit rs-xir` 打印生成源码。
- conformance：`RustXirOracle`（rustc 缺失跳过）**105/105**，与执行器/TS/Python 齐平。

## 测试

```bash
cd compiler && cargo test -p x-codegen-rust
```
