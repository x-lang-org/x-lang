# CLAUDE.md — x-codegen-c

**C 后端**：Tier2 XIR 发射器（`src/xir.rs` 的 `emit_module`）。旧 `--emit c`（LIR 路径）仍借用 Rust 后端生成 C 风格代码，与本发射器无关。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## XIR 发射器（Tier2）

`emit_module` 从统一 XIR 发射可执行 C99 源码，自带运行时前导：标签联合 `XValue` 逐一对应参考执行器的 `ExecValue`（含 Display 与全部运算语义，陷阱经 `_xdie` 打印到 stderr 并退出 1；`x_from_ptr_owned`/`x_as_ptr` 与 `x_from_ptr` 同臂恒等——本值模型下装箱/反箱均为身份）。

- dispatch 状态机形态（每块一个 `case`，边赋值先算临时再写槽位）；C 需预先声明原型（模块序收集，带元数）；函数名前缀 `_xfn_`。
- 模块全局用文件级 `static XValue` + `_xinit_globals()`（`main` 入口调用）。
- 结构体用堆 `XStruct`（`type_name`/`variants`/`field_names`/`fields`），`_xstruct_lit` 深拷贝名字；列表/映射为可增长堆数组。
- 闭包：`_xcall` 按 `type_name` 与模块收集的静态元数分发到提升函数。
- 浮点 Display：整数值走 `%.1f`；其余用 `%.*g` 最短往返并把指数形式展开为位置记数（与执行器一致，Rust Display 从不用指数）。
- 无 `main` 时发射空 `main`（与执行器空程序语义一致），未发射的死辅助函数补同元数桩（`_xdie` 占位），已发射函数对它们的引用不能悬空。
- 子集外硬报错，绝不静默近似；无 main 时例外：未发射辅助函数仅补桩。
- `CXirBackend` 适配 `x_codegen::Backend`（Tier2，产物 `main.c`，走共享 legalize 并挂载窄化 cast 与比较选择，发射器接受 `trunc*` op（target cmp 经短名命中既有 cmp 臂））。
- CLI：`x compile <file> --emit c-xir` 打印生成源码。
- conformance：`CXirOracle`（`zig cc` 缺失跳过，编译失败计 skip）**105/105**，与执行器/TS/Python/Rust 齐平。

## 测试

```bash
cd compiler && cargo test -p x-codegen-c
```
