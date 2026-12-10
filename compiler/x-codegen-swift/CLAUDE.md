# CLAUDE.md — x-codegen-swift

**Swift 后端**：生成 **Swift 6.x** 风格源码；**`impl x_codegen::CodeGenerator for SwiftBackend`**。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 主要类型（`src/lib.rs`）

- **`SwiftBackend`**、**`SwiftBackendConfig`**、**`SwiftTarget`**（`MacOS`、`IOS`、`WatchOS`、`TvOS`、`Linux`）。
- 消费 **`x_parser::ast`** 与 **`x_lir::Program`**（含 `WaitType` 等 X 特有构造的映射）。

## XIR 发射器（Tier2）

`src/xir.rs` 的 `emit_module` 从统一 XIR 发射单文件脚本 `main.swift`（条件导入 Darwin/Glibc/WinSDK 取 `exit` + `import Foundation`），自带运行时前导：标签类 `XValue`（嵌套 `XList`/`XMap`/`XStruct`）逐一对应参考执行器的 `ExecValue`（含 Display 与全部运算语义；陷阱经 `_xdie` 写 stderr 后 `exit(1)`；`x_from_ptr_owned`/`x_as_ptr` 与 `x_from_ptr` 同臂恒等——本值模型下装箱/反箱均为身份）。

- dispatch 状态机形态（switch on `_state`；Swift switch 不穿透，无 `break` 问题）；函数名前缀 `_xfn_`；入口代码固定放文件末尾（顶层按序执行，无 `main` 时为空操作，仅初始化全局）。
- 模块全局用顶层 `var _g_x: XValue = _xunit()` + `_xinit_globals()`（入口调用）。
- 闭包：`_xcall` 按结构体的 `typeName` 与模块收集的静态元数分发到提升函数。
- 浮点 Display：整数值 `%.1f` 一位小数、其余 `String(v)` 最短往返 + 指数展开为位置记数（与执行器一致）；字符串按 Unicode 标量（`unicodeScalars`）建模索引/子串/比较。
- 无 `main` 时入口为空（与执行器空程序语义一致），未发射的死辅助函数补同元数桩（`_xdie` 占位），已发射函数对它们的引用不能悬空。
- 子集外硬报错，绝不静默近似；无 main 时例外：未发射辅助函数仅补桩。
- `SwiftXirBackend` 适配 `x_codegen::Backend`（Tier2，产物 `main.swift`，走共享 legalize 并挂载窄化 cast 与比较选择，发射器接受 `trunc*` op（target cmp 经短名命中既有 cmp 臂））。
- CLI：`x compile <file> --emit swift-xir` 打印生成源码。
- conformance：`SwiftXirOracle`（`swiftc` 缺失跳过，编译失败计 skip；本机开发环境无 swiftc，oracle 尚未实跑验证——发射代码与 Java/C# 形态逐一对应、单测含真实 swiftc 编译路径，有工具链的机器上跑 `--backend swift` 即验证；suite 门禁仍设支持数 ≥40 防缩水）。

## 测试

```bash
cd compiler && cargo test -p x-codegen-swift
```
