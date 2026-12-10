# CLAUDE.md — x-xir

**XIR**（X Intermediate Representation）：XCA2 的统一低级 IR，所有后端的唯一输入格式。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 定位

```text
SSA MIR ──lower──▶ XIR ──legalize/rewrite──▶ 后端
```

`x-lir` 仍是默认代码生成的活跃路径；`x-xir` 以 `--emit xir|xir-legal|zig-xir|ts-xir|llvm-xir|native-xir`、driver 查询、参考执行器与 TS/Zig/LLVM/Native 等发射后端并行存在。flag 门控的 `--xir` 主路径已经经 `BackendRegistry` 驱动 Tier1 的 native/zig/llvm（legalize→emit→link，子集外硬报错，不回退 LIR）；默认 `x compile` 仍走 LIR。`Context` 可 Clone（后端 trait 的 `emit(&Context)` 需要）。

## 数据模型（`src/ir.rs` / `src/context.rs` / `src/id.rs`）

| 类型 | 含义 |
|------|------|
| `Context` | 符号/类型/位置的 interning；SSA 值表（`alloc_value` / `value_type`）；六方言注册 |
| `Module` | 顶层 `Operation` 列表（`x.core.func`、`x.core.global`、`x.core.struct`、extern） |
| `Operation` | `name` + operands + results + successors + regions + attrs + location |
| `Region` / `Block` | 块 0 是入口；块参数等价 phi；`Block.terminator` 必须存在（验证器检查） |
| `Successor` | 目标块 + 显式传递的值（验证器检查数量与类型） |
| `Type` | Unit/Bool/Int/Float/Pointer/Array/List/Function/Tuple/Struct/Opaque，结构 hash-consing |

- 值/类型/符号 id 只在其 `Context` 内有意义；成对保存请用 `XirModule`。
- 方言：`x.core`、`x.mir`、`x.rc`、`x.effect`、`x.abi` 为封闭集合；`x.target` 开放，但验证前必须 legalize。

## 模块

| 文件 | 作用 |
|------|------|
| `src/verifier.rs` | 方言/操作白名单、终结符形状、后继 arity/类型、SSA 支配、嵌套 region 捕获、`x.target` 未 legalize 报错 |
| `src/print.rs` | 稳定的文本格式（`deterministic`；attr 按 interned symbol 顺序打印） |
| `src/conversion.rs` | `ConversionTarget`（op/type/dialect 合法集）+ `RewritePattern` + 嵌套 region 固定点重写（上限 1024 轮）；非法 op/type 绝不静默跳过 |
| `src/pass.rs` | `Pass` / `PassManager`；默认每个 pass 后验证；可选快照供 `--print-ir-after-all` 使用 |
| `src/passes.rs` | `ConstFoldPass`（i64/bool 的常量折叠，溢出/除零/越界移位保守跳过）与 `DcePass`（删除无用的 `x.core.const`/`assign`，迭代到不动点）；`standard_pipeline()` = const-fold → dce，`standard_pipeline_with(options)` 供打印/快照复用同一 pass 列表 |
| `src/analysis.rs` | `reachable_blocks`、`compute_dominators`、`analyze_reducibility`（回边 + 去掉回边后的环检测） |
| `src/lower.rs` | SSA MIR → XIR：phi→块参数、常量/全局物化为 SSA、直接调用 `callee` 属性、间接调用前置 callee operand、extern/global/struct 模块级 op（struct 的 `variants` 数组属性来自 `MirStruct.variants`）；`Unknown` MIR 类型落为 `opaque unknown`；`List(elem)` 落为 `Type::List`（R1：构造的列表值与 range 列表在 MIR 即携带该类型，`--emit xir` 显示 `[i64]`；各发射后端把 `list<T>` 与其共享的 XValue 动态表示统一处理，不在后端各自决定擦除）。extern 运行时声明仍按盒装签名（如 `x_list_push(struct XValue, struct XValue)`），值类型不影响调用适配 |
| `src/abi.rs` | XIR `Type` → `x_abi::AbiType`：结构体按 C 布局、指针/list/opaque/function 统一 Pointer、不支持位宽报错 |
| `src/structured.rs` | 结构化控制流：每个块一个 dispatch state，块参数分配槽位，边赋值保留 phi 语义；返回/不可达结束循环；`reloop_region` 快速路径数据层：直连 `if`/`loop`/`switch` 树（`Reloop`），限直线链/菱形/while 头（支配+可达回边判定）/switch-to-merge，证明不了的形状返回 `None` 回退 dispatch，绝不静默近似 |
| `src/legalize.rs` | 目标合法化共享部分：验证（拒绝提前出现的 `x.target`）→ 每 region 结构化校验并计数（reducible/dispatch）→ 顶层 op 盖 `target`/`target.pointer_width` 属性 → 再验证；`TargetLegalizePass` 供 pipeline 使用。`select_target_intrinsics` 按目标架构把对 `sqrt`/`floor`/`ceil`/`fabs`/`pow`/`abs` 的 `x.core.call` 重写为 `x.target.<arch>.<name>`（返回重写数，以 `allow_target_ops` 再验证）；`select_target_casts` 把到 `Int(8|16|32)` 的 `x.core.cast` 重写为 `x.target.<arch>.trunc8|16|32`（保留 `to` 类型属性；执行器与全部发射器已消费，并在各自 `legalize` 中挂载）；`select_target_cmps` 把 `x.core.cmp` 重写为 `x.target.<arch>.cmp`（保留 `predicate` 属性；发射器经短名分发天然命中既有 `cmp` 臂，无需新增臂；全部 11 个 `legalize` 适配器已挂载，`selected_cmp_*` 单测覆盖） |
| `src/exec.rs` | 参考执行器（第一个直接消费 XIR 的后端）：执行结构化状态机子集（Int/Bool/Float/Str/Unit/Char、算术/比较/位运算、直接/间接（闭包）调用、打印转换 `x_from_*`/`x_print`/`puts`/`x_str_concat`/`x_substring`/`strlen`/数学 extern（`x_from_*` 身份组含 MIR 运行时装箱外部符号 `x_from_ptr_owned` 与反箱 `x_as_ptr`——子集堆块不释放，二者在 XIR 层均为恒等）、动态列表/映射 `x_list_*`/`x_map_*`/`__index__`、堆聚合 `x.rc.alloc`/`x.core.set_field`/`x.core.field`（引用单元格结构体对象，字段按声明元数据布局，与解释器同语义）、`x.mir.dup`、`x.core.cast`；集合越界读与 xrt 一致：Int 0/`""`/Unit），步数上限防发散；模块全局在 `run()` 启动时按字面量 `init`（缺省零值）种子化，函数内 `x.core.global` 引用取当前值快照、`x.core.store` 写回；集外操作硬报错。conformance 以它作 oracle（105/105 全过；TS 同为 104，Zig/Native/LLVM 103——空程序在编译后端按硬报错设计跳过，无 `main` 时执行器按空运行）交叉验证 |

## 结构化控制流语义

`structure_region(context, region)` 返回 `StructuredFlow`：

- `params`：入口块参数的槽位，由后端用函数参数初始化；
- `states[i].args`：该块参数的槽位；块内 op 与 transition 仍引用原始块参数值，后端通过该表解析到槽位；
- `Transition::{Goto, CondBranch, Switch}` 携带 `Edge.assignments`（目标槽位 ← 边传递值），执行顺序是“先赋值、再跳 state”；
- `Return` / `Unreachable` 结束 dispatch 循环；
- `reducible` 标记源 CFG 是否可归约。`structure_region` 对所有 CFG 都发状态机（架构规定的不可归约回退）；`reloop_region` 在此之上为可归约形状构建直连树，形状不合（多入口循环、非 cond_br 循环头、无法证明汇合、重复访问、未覆盖可达块）返回 `None`——这是有意的正确性优先取舍，不是静默失配；四个发射后端（TS/Zig/Native/LLVM）均已按树发射（证明不了则整函数回退 dispatch）；
- 终结符只接受 `x.core.{br,cond_br,switch,ret,unreachable}`；其他 op 返回 `StructureError`。

## CLI / driver

- `x compile <file> --emit xir`：完整流水线 → SSA → 验证 → Perceus 插入 → `lower_mir_module_with_ssa` → 验证 → 打印。
- `x compile <file> --emit xir-legal`：同上 + const-fold/dce + 目标合法化（宿主 `x_abi::TargetSpec`），打印合法化报告头与盖章后的模块；输出确定性。
- `x compile <file> --emit zig-xir` / `--emit ts-xir` / `--emit llvm-xir`：同一下降路径后由 Zig/TS/LLVM 发射后端生成源码文本并打印（子集外硬报错）。
- `x compile <file> --emit xir --print-ir-after-all`：先打印未优化模块，再依次打印 const-fold、dce 之后的确定性快照（`--emit xir-legal` 时末尾再打印合法化快照）。该 flag 只接受 `--emit xir|xir-legal`；普通编译路径尚未消费 XIR，因此不静默忽略。快照与 `--emit xir-legal` 的非打印路径共用 `standard_pipeline_with`/`standard_pipeline`，不做手工复制；`tests/passes.rs::print_ir_after_all_is_deterministic` 钉死“两个独立 Context 构建同一模块 → 快照逐字节相同、重复打印相同、pass 重跑为不动点”。
- driver：`XirQuery` / `Session::xir(file)` 返回 `Arc<XirModule>`（Context 与 Module 成对）。

## 测试

```bash
cd compiler && cargo test -p x-xir
```

覆盖：数据模型/构建器、验证器 12 项、打印 3 项、转换 6 项、PassManager 6 项（含打印确定性）、XIR pass 4 项、lowering 3 项、结构化与 relooper 10 项（真实 lowering 输出 + 手工 CFG）、lib 单测（含 ABI 与可归约性）。

## 已知缺口

- XIR pass 只有 const-fold、dce 与目标合法化（共享部分，含数学内建、窄化 cast 与比较的指令选择）；SCCP/inline/CSE 等仍在 MIR/LIR。更通用的后端指令选择（产出 `x.target` op）刚起步，已落地三项选择且全部发射器已接入（11 个真工具链验证，Swift/Erlang 代码完成、文本断言通过，真跑待工具链）：数学内建（`select_target_intrinsics`）、窄化 cast（`select_target_casts` → `trunc8|16|32`）、比较（`select_target_cmps` → `x.target.<arch>.cmp`；因发射器按短名分发，target cmp 天然命中既有 `cmp` 臂，只需在各 `legalize` 挂载选择）。一般选择框架未实现。接入中修复两个既存缺陷：Zig cast 臂 `@intCast` 溢出陷阱、Native cast 臂窄化整型全宽搬运不截断，均改为执行器回绕语义（套件无窄化 cast 用例，故此前未暴露）。注意分歧：源级 `as Int8` 在解释器中走兜底恒等（Generic 类型不转换，`300 as Int8` 打印 300），回绕为 XIR 层 cast 语义；两层分歧为既存问题，未在本轮处理。
- 消费 XIR 的有：参考执行器（`exec.rs`）、TypeScript 发射后端（`x-codegen-typescript/src/xir.rs`，relooper 树优先、dispatch 回退）、Zig 发射后端（`x-codegen-zig/src/xir.rs`，第一个 Tier1 发射后端，同样树优先）、Native 机器码发射器（`x-codegen-native/src/xir.rs`，x86_64 SysV/Win64，同样树优先）LLVM 文本发射器（`x-codegen-llvm/src/xir.rs`，经 `zig cc` 编译执行，conformance oracle 104/105）与 Python 发射器（`x-codegen-python/src/xir.rs`，Tier2 首个迁移，dispatch 形态，oracle 105/105）与 Rust 发射器（`x-codegen-rust/src/xir.rs`，Tier2，dispatch 形态、自带运行时前导，oracle 105/105）与 C 发射器（`x-codegen-c/src/xir.rs`，Tier2，dispatch 形态、自带运行时前导，经 `zig cc` 编译，oracle 105/105）与 Java 发射器（`x-codegen-java/src/xir.rs`，Tier2，dispatch 形态、自带运行时前导，经 `javac` 编译，oracle 105/105）与 C# 发射器（`x-codegen-csharp/src/xir.rs`，Tier2，dispatch 形态、自带运行时前导，经 `dotnet build` 编译，oracle 105/105）与 Swift 发射器（`x-codegen-swift/src/xir.rs`，Tier2，dispatch 形态、自带运行时前导，单文件脚本经 `swiftc` 编译，oracle 已接线待工具链实跑）与 Erlang 发射器（`x-codegen-erlang/src/xir.rs`，Tier2，dispatch 形态、自带运行时前导，ETS 堆 + map 槽位线程化 + 尾递归循环，经 `erlc` 编译，oracle 已接线待工具链实跑），子集为标量 + 动态集合 + 堆聚合（`x.rc.alloc`/`set_field`/`field`，对象打印 `T.V(...)`/`T{f: v}`）+ 闭包（MIR lambda 提升、`__Closure…` 结构体与同名提升函数按 type_id/__xtype 分发）；Tier2 发射后端迁移至此全部完成（TS/Python/Rust/C/Java/C#/Swift/Erlang），后续为各后端 relooper 树快路径与指令选择深化。
- 可归约 CFG 的 relooper 树（`reloop_region`）数据层已实现；四个发射后端均已按树发射。
- 布局常量的唯一来源是 `x-abi`：native XIR 发射器的 40 字节宽值布局与 9 个 tag 已派生自 `x_abi::WideValueLayout`（`for_pointer_width` + `tags()`，含钉定单测），集合头/条目尺寸与偏移（含匹配助手内的头字段位移）、条目步长（`imul` 立即数）、列表/映射初始容量派生自 `x_abi::CollectionLayout`（native 单测 `collection_strides_match_abi_layout` 钉死 lea 链与条目尺寸）；native LIR 类型化列表快速路径与循环提升装载的运行时 `XValue`/列表头偏移、`XTag`/`XKind` 已派生自 `x_abi::runtime_layout` 的 `RuntimeConstants` 与具名关联常量（`XVALUE_TAG_*`/`ELEM_KIND_*`，x-abi 单测解析 `xrt.h` 的 `XTag` 枚举防漂移）；Zig 前导的 `__XValueLayout`/`__XListLayout` 及其 `comptime` 检查由 x-abi 生成。`list_view.rs`（native/Zig）只做列表视图分析，不承载布局常量。其它发射器（TS/Python/Rust/Java/C#/Swift/Erlang/LLVM 文本）使用各自目标语言的值表示，不消费 C ABI 布局常量。
