# CLAUDE.md — x-codegen-erlang

**Erlang 后端**：生成 **Erlang/OTP** 模块源码；变量需符合 **大写/下划线开头** 等语法规则。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 主要类型（`src/lib.rs`）

- **`ErlangBackend`**、**`ErlangBackendConfig`**（`module_name` 等）。
- **`ErlangBackend::new`**：默认模块名 **`x_module`**（可配置）。
- **`impl x_codegen::CodeGenerator for ErlangBackend`**：**`generate_from_ast`** 与 **`generate_from_lir`** 均存在；`while`/`loop` 等通过尾递归辅助函数实现。
- 内部状态：**`loop_counter`**（唯一循环辅助函数名）、**`exports`** 列表。

## 路线图

- 见同目录 **`TODO.md`**（若有）：如 HIR 直出等待办项。

## XIR 发射器（Tier2）

`src/xir.rs` 的 `emit_module` 从统一 XIR 发射单个 Erlang 模块 `main.erl`（模块名 `main`），自带运行时前导：Erlang 不可变，故执行器身份模型以 ETS 堆实现——每个 list/map/struct 值是 `{Tag, Id}` 引用堆单元格；生成函数把 SSA 槽位装进 Erlang map 线程化传递，dispatch 循环是尾递归函数 `xloop_*`（一个块一个子句，末尾尾调用后继状态或返回值）。陷阱经 `xdie` 抛出，由生成 `main/0` catch 后 `halt(1)`。`x_from_ptr_owned`/`x_as_ptr` 与 `x_from_ptr` 同臂恒等（ETS 引用值模型下装箱/反箱均为身份）。

- 整数：Erlang 整数任意精度，64 位溢出须显式检查（`xint_checked` 及 min/-1 卫兵）；浮点除零手动 IEEE 化（`xfloat_div`：±inf/NaN 经二进制构造，Erlang 原生 `/` 除零抛错）；字符串按 Unicode 码点列表（`unicode:characters_to_list`）索引/子串/比较。
- 模块全局存进程字典 `{xglobal, Name}`，`xinit_globals()` 从字面量 `init` 初始化（`main/0` 入口调用）。
- 闭包：`xcall` 按堆结构体的类型名经 `xcall_dispatch` 分发到同名提升函数，捕获字段依次传入。
- 浮点 Display：整数值 `~.1f` 一位小数、其余 `float_to_binary(short)` 最短往返 + 指数展开为位置记数（与执行器一致）；入口 `io:setopts(standard_io, [{encoding, unicode}])` 强制 Unicode 输出。
- 无 `main` 时 `main/0` 只做初始化后返回（与执行器空程序语义一致），未发射的死辅助函数补同元数桩（`xdie` 占位），已发射函数对它们的引用不能悬空。
- 子集外硬报错，绝不静默近似；无 main 时例外：未发射辅助函数仅补桩。
- `ErlangXirBackend` 适配 `x_codegen::Backend`（Tier2，产物 `main.erl`，走共享 legalize 并挂载窄化 cast 与比较选择，发射器接受 `trunc*` op（target cmp 经短名命中既有 cmp 臂））。
- CLI：`x compile <file> --emit erl-xir` 打印生成源码（既有 LIR 阶段名 `erlang`/`erl` 不变）。
- conformance：`ErlangXirOracle`（`erlc` 缺失跳过，编译失败计 skip；单测含真实 erlc 编译路径）。已在 OTP 29 上实跑 `--backend erlang`：实编译发现并修复两处子句语法缺陷——dispatch 循环最后一个 state 子句误用 `.` 收尾（致兜底子句 `xloop_*(_, _)` 变成同名重复定义），以及 cond_br 的 `case` 两子句之间缺 `;`；修复前 2/104 编译通过、修复后 62/104，其余用例的完整复跑暂缓（本机 Swift 亦因长路径未启用安装失败，两个 Tier2 后端的实跑验证暂缓）；suite 门禁仍设支持数 ≥40 防缩水。

## 测试

```bash
cd compiler && cargo test -p x-codegen-erlang
```
