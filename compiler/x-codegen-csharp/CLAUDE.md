# CLAUDE.md — x-codegen-csharp

**C# 后端**：生成 **C# 14 / .NET 10** 风格源码；**`impl x_codegen::CodeGenerator for CSharpBackend`**。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 主要类型（`src/lib.rs`）

- **`CSharpBackend`**、**`CSharpConfig`**（可选 **`namespace`**）。
- 使用 **`x_parser::ast`** 与 **`x_lir::Program`**；内部跟踪 **`current_class`** 以生成实例方法。
- **`CSharpResult<T>`** = `Result<T, x_codegen::CodeGenError>`。

## XIR 发射器（Tier2）

`src/xir.rs` 的 `emit_module` 从统一 XIR 发射单个 `Program.cs`（`static class Program`，含 `using` 前导），自带运行时前导：标签类 `XValue`（嵌套 `XList`/`XMap`/`XStruct`）逐一对应参考执行器的 `ExecValue`（含 Display 与全部运算语义；陷阱经 `_xdie` 抛异常，由生成 `Main` 的 try/catch 转退出码 1；`x_from_ptr_owned`/`x_as_ptr` 与 `x_from_ptr` 同臂恒等——本值模型下装箱/反箱均为身份）。

- dispatch 状态机形态（switch on `_state`；Return/Unreachable 结尾的 case 不发 `break`——C# 禁止 switch section 自然穿透）；函数名前缀 `_xfn_`；整数常量字面量带 `L` 后缀。
- 模块全局用 `static XValue` + `_xinit_globals()`（`Main` 入口调用）。
- 闭包：`_xcall` 按结构体的 `typeName` 与模块收集的静态元数分发到提升函数。
- 浮点 Display：整数值 `F1` 定点一位、其余 `R` 往返最短数字 + 指数展开为位置记数（与执行器一致）；入口 `Console.OutputEncoding = Encoding.UTF8`；字符串字面量全部非 ASCII 转义 `\uXXXX`（输出纯 ASCII，不依赖编译器源编码假设）。
- 无 `main` 时发射返回 0 的空 `Main`（与执行器空程序语义一致），未发射的死辅助函数补同元数桩（`_xdie` 占位），已发射函数对它们的引用不能悬空。
- 子集外硬报错，绝不静默近似；无 main 时例外：未发射辅助函数仅补桩。
- `CSharpXirBackend` 适配 `x_codegen::Backend`（Tier2，产物 `Program.cs`，走共享 legalize 并挂载窄化 cast 与比较选择，发射器接受 `trunc*` op（target cmp 经短名命中既有 cmp 臂））。
- CLI：`x compile <file> --emit cs-xir` 打印生成源码。
- conformance：`CsharpXirOracle`（`dotnet` 缺失跳过；临时目录 + 脚手架 csproj + `dotnet build` 查退出码 + 直跑 dll——不用文件式 `dotnet run`，其恢复警告污染 stdout）**105/105**，与执行器/TS/Python/Rust/C/Java 齐平。

## 测试

```bash
cd compiler && cargo test -p x-codegen-csharp
```
