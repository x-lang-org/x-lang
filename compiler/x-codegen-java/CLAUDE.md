# CLAUDE.md — x-codegen-java

**Java 后端**：生成 **Java 25 LTS** 风格源码；**`impl x_codegen::CodeGenerator for JavaBackend`**。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 主要类型（`src/lib.rs`）

- **`JavaBackend`**、**`JavaConfig`**（含 **`class_name`**，默认 `"Main"`）。
- 同时匹配 **`x_parser::ast`** 与 **`x_lir`**（`generate_from_lir` 等）。
- **`JavaResult<T>`** = `Result<T, x_codegen::CodeGenError>`。

## XIR 发射器（Tier2）

`src/xir.rs` 的 `emit_module` 从统一 XIR 发射单个 `Main.java`（`public class Main`），自带运行时前导：标签类 `XValue`（嵌套 `XList`/`XMap`/`XStruct`）逐一对应参考执行器的 `ExecValue`（含 Display 与全部运算语义；陷阱经 `_xdie` 抛异常退出 1；`x_from_ptr_owned`/`x_as_ptr` 与 `x_from_ptr` 同臂恒等——本值模型下装箱/反箱均为身份）。

- dispatch 状态机形态（switch on `_state`；Return/Unreachable 结尾的 case 不发 `break`——javac 对不可达语句是硬错误）；无需原型；函数名前缀 `_xfn_`。
- 模块全局用 `static XValue` + `_xinit_globals()`（`main` 入口调用）。
- 闭包：`_xcall` 按结构体的 `typeName` 与模块收集的静态元数分发到提升函数。
- 整数常量字面量带 `L` 后缀（无后缀超出 int 范围的十进制字面量是 javac 错误）。
- 浮点 Display：整数值 `BigDecimal.setScale(1)`、其余 `stripTrailingZeros().toPlainString()`（与执行器一致）；入口 `System.setOut` 强制 UTF-8（Windows 默认编码会损坏非 ASCII 输出），oracle 以 `javac -encoding UTF-8` 编译。
- 无 `main` 时发射空 `main`（与执行器空程序语义一致），未发射的死辅助函数补同元数桩（`_xdie` 占位），已发射函数对它们的引用不能悬空。
- 子集外硬报错，绝不静默近似；无 main 时例外：未发射辅助函数仅补桩。
- `JavaXirBackend` 适配 `x_codegen::Backend`（Tier2，产物 `Main.java`，走共享 legalize 并挂载窄化 cast 与比较选择，发射器接受 `trunc*` op（target cmp 经短名命中既有 cmp 臂））。
- CLI：`x compile <file> --emit java-xir` 打印生成源码。
- conformance：`JavaXirOracle`（javac 缺失跳过，编译失败计 skip）**105/105**，与执行器/TS/Python/Rust/C 齐平。

## 测试

```bash
cd compiler && cargo test -p x-codegen-java
```
