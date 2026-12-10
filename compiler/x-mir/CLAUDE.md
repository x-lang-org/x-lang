# CLAUDE.md — x-mir

**MIR（中层 IR）**：控制流图形式；**Perceus** 风格内存分析（dup/drop/reuse）主要在这里。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 模块与入口

| 模块 | 作用 |
|------|------|
| `lower` | **`lower_hir_to_mir`** → `MirLowerResult` / `MirLowerError` |
| `mir` | MIR 数据结构（`pub use mir::*`） |
| `ssa` | **`lower_mir_to_ssa`** / `lower_function_to_ssa` / `verify_ssa`：CFG 支配分析、支配边界、按活跃性剪枝的 phi 插入、支配树重命名；SSA 验证器检查单一定义、phi 前驱完整性与定义支配使用 |
| `perceus_ssa` | **`analyze_ownership`** / `verify_rc`：SSA 上的 RC 类型分类、显式 dup/drop 站点、返回所有权转移、`drop`→同类型 `alloc` 的 reuse 候选；RC 验证器做 may-dropped 前向数据流，报告 use-after-drop / double-drop / phi 边上的 use-after-drop；phi 与指令定义会清除该值上一轮迭代的 dropped 状态（循环内 drop 后重新定义是安全的）。本模块只分析；实际插入见 `perceus_insert` |
| `borrow` | **`infer_borrows`** / `BorrowReport`：Perceus 第一步的借用推断。RC 参数按 caller-owned 借用、用户函数 RC 返回为 owned；`Alloc`/`Dup`/`Reuse` 与已知分配型运行时构造为 owned，`Assign` 作为别名解析到 canonical owner（`alias_of`/`owner_of`），投影、`Cast`、未知 extern 为 borrowed；混合 phi 视为 owned 并要求借用入边 `dup`。写字段/索引/指针、`return`、`drop`、`reuse`、phi 入边是 consume 位点，借用值位于 consume 位点时报告 `requires_dup`；`x_list_push_ptr`/`x_list_set_ptr` 把裸指针存入类型化列表（运行时只按值保存、不 retain），其 payload 参数也是 consume 位点——否则调用方随后的 drop 会释放列表仍指向的对象 |
| `perceus_insert` | **`insert_dups` / `insert_drops` / `insert_reuse` / `insert_perceus_ops`**：在 SSA 上真正插入 Perceus 操作。`insert_dups` 在 consume 位点前/前驱末端插入 `Dup` 并改写被消费操作数；`insert_drops` 用 owner-aware 活跃性，在每个“引用在此死亡”的使用块内、最后一次使用之后插入 `Drop`——consume 块（store/return/phi 入边/reuse/显式 drop）、终结符读取该值的块与 live-out 块跳过；活跃性只计**向上暴露**的用途（同块内先定义后使用的值不算 live-in），否则循环体内分配且同块使用的引用会经回边显示为 live-out，导致每轮迭代泄漏；被插入 drop 的块在同一执行路径上互斥，因此兄弟分支各释放一次，不会双重释放。同块内的借用投影（`FieldAccess`/`ArrayAccess`/`Load`/`Cast`）与借用返回值把使用算到基对象上（liveness root），基对象不会在投影仍被使用时提前释放。对每个 owner 还做 all-paths 可用性分析（must 分析，前驱交集；定义、消费块与已释放块为 kill）：按**逆后序**尝试块——汇合块即使索引更小也排在其分支之后，释放后立即 kill 可用性，保证同一路径只在支配侧释放一次；若某块在所有入边上确定持有该引用、本块不使用也不消费、且不是 live-out，则在块末补 `Drop`，覆盖菱形中一支把值存入对象而另一支完全不触碰、switch 各分支臂、以及循环出口的路径。环内块（Kosaraju SCC 标记）只接受在环内定义的值（循环 phi 或循环体内分配），循环不变量在环外/出口释放，避免每次迭代重复释放。每轮只补一个块并立即 kill 可用性，避免空块链重复释放。`insert_reuse` 把同块内 `Drop x` 与其后同分配类型的 `Alloc T` 合成 `Reuse x`（要求中间不读 `x`，类型不含 `Unknown`）；聚合的 `Alloc` 记录 payload 类型（`Struct T`）而值是指针（`Pointer(Struct T)`），匹配时两者都接受。`Reuse` 携带 `ty`/`size`，LIR 将其降为 `x_reuse_bytes`，`x-lir::use_rc_alloc` 再改写为带字段掩码的 `xrt_reuse_fields`：唯一引用原地回收（先释放旧掩码字段、清零 payload、登记新掩码），共享/容量不足时消费旧引用并新分配。无 drop 也无 consume 位点的 owned 值计为 `skipped`（宁可泄漏、不双重释放）。插入后模块通过 `verify_ssa` + `verify_rc`，且再次运行不重复插入 |
| `perceus` | **`analyze_hir`**、`PerceusAnalyzer`、`OwnershipFact`、`ReuseAnalysis` 等 |
| `const_prop` | `constant_propagation` |
| `dead_code` | `dead_code_elimination` |

架构位置：**HIR → MIR → LIR**；MIR 输出作为 `x-lir::lower::lower_mir_to_lir` 的输入。

## 类型化容器（`MirLowerOptions::typed_lists`）

- HIR 的 `Array(elem)` 降为 **`MirType::List(elem)`**（动态元素为 `List(Unknown)`），元素类型在 MIR 中不再一律擦成 `XValue`。
- **容器类型是一等值类型（R1）**：`construct_list_hinted` 构造的列表值与 `for i in a..b` 物化的 range 列表始终携带 `MirType::List(elem)`，与后端是否消费类型化原语无关；`typed_lists` 只决定原语选择。`--emit xir` 因此显示 `[i64]` 而不是 `struct XValue { }`；XIR 各后端把 `list<T>` 与其共享的 XValue 动态表示统一处理（`x-abi` 布局），不再各自决定容器类型擦除。
- 开启 `typed_lists`（Native/Zig 目标）时，`[T]` 的索引/写入/构造降为类型化运行时原语：`x_list_get_double/int/ptr/str`、`x_list_set_*`、`x_list_push_*`、`x_str_char_at`；关闭时保持 `__index__` + `x_as_*` 动态路径。两条路径语义一致，后端可对原语内联。
- 解箱判断使用操作数的**实际 MIR 类型**，不是 HIR 推断类型；同类型 `Cast` 降为 no-op。
- 布局常量的唯一来源是 **`x-abi`**（`runtime_layout` 派生 `XRT_*`/`XTag`/`XKind`）：`library/runtime/xrt.h` 的宏与 x-abi 漂移单测互锁，`xrt.c` 用 `_Static_assert` 校验结构偏移；native 的列表快速路径与循环提升装载、Zig 的 `__XValueLayout`/`__XListLayout` 均派生自 x-abi（Zig 前导带 `comptime` 检查），后端不再复制同值字面量。

## 与 x-hir 的关系

Perceus 分析既可填充 HIR 的 `perceus_info`，也在本 crate 内对 CFG 做细粒度事实推导（以当前实现为准）；改内存策略时优先读本目录 `perceus/` 与 `lower/`。

## 全局常量初始化（`lower.rs::const_eval_global_init`）

全局初始化器只由字面量、已求值的不可变常量和纯算术/位运算构成时（`1 << 20`、`DIM * DIM * DIM`、`KEYS_PER_CLIP = TRACKS * KEYS`），在 lowering 期折成静态初值（`MirGlobal.initializer`），不再生成 `__x_global_init` 赋值。求值规则与 LIR 常量折叠一致：整数 checked（溢出/除零/移位越界不求值），浮点同精度 `+ - * /`（除零不求值）；`Typed(...)` 包装直接穿透。不可变常量按声明顺序进入 `constant_globals`，后续初始化器可引用；可变全局不参与，避免其它初始化器读到运行时值。可变全局只有字面量初始化器走原有的静态初始化，表达式初始化仍在 `main` 里运行时赋值（保持初始化顺序语义）。静态化后 `x-lir::propagate_constant_globals` 才能把这些全局的读取传播为字面量。

## 枚举变体名与无标注返回类型推断（`lower.rs` / `mir.rs`）

- `MirStruct` 带 **`variants: Vec<String>`**（声明序，即 tag 序；Option 为 `["None", "Some"]`），`lower_struct` 填充后经 x-xir 的 `lower_struct` 落为 `x.core.struct` 的 `variants` 字符串数组属性，供 XIR 发射后端的聚合打印（`T.V` 形态）使用。
- 无返回标注的函数（HIR 声明类型缺省 `Unit`）：`lower_function` 在声明类型为 `Unit`/`Unknown` 且全部 `Return` 操作数一致为某个非 unit 类型时推断返回类型，并登记回 `ctx.functions`（含 `ClassInfo.methods`），使后降的调用方与全局类型推断看到正确类型。保守限制：被声明**之后**才降的被调函数在调用方已降时仍看到声明类型——既有行为，不回改。

## Lambda 提升（闭包，`lower.rs`）

- `HirExpression::Lambda` 降为闭包对象 + 提升函数：构造点按值捕获自由变量（`collect_free_in_block` 自由变量分析，种子 = lambda 参数；块内 `let`/模式绑定离开恢复；嵌套 lambda 自由变量向上传递），由 `FunctionLowerer.lifts` 队列排队，`HirToMirLowerer::drain_lifts` 在每个外层函数（声明/方法/构造器/合成 main）登记后 FIFO 降级。捕获解析只认当前作用域的局部/参数（快照语义，与解释器一致）；全局/函数/枚举变体不捕获，提升体经 ctx 正常解析。
- 表示：合成结构体 `__Closure_<外层函数>_<seq>`（字段 `[__fn_id] ++ cap_*`；`__fn_id` 首字由 alloc 的 type_id 头占据，构造点不写）与**同名**提升函数配对。提升函数参数 = `[__closure_self] ++ captures ++ 显式参数`；函数值经 `x.rc.alloc` 产生，间接调用 `Call{func: Local}` 由各 XIR 后端按结构体名/type_id/__xtype 分发。死函数消除把 `__Closure…` 的 Alloc 当根。
- 命名函数作值（`Variable` 命中 `ctx.functions`）走零捕获包装提升（合成体仅转发调用）；直接调用点仍直调（`lower_call` 全局函数守卫，且全局*变量*被调时先物化为局部避免 Global 操作数误作直调符号）。HIR 的 `Typed(Variable(f), Function(..))` 包装在调用分流与返回类型处剥层。
- 无标注函数仅有 Unknown 型 Return 操作数（如 `return f(x)` 间接调用）时返回类型推断为 `Unknown` 而非保持 `Unit`，调用点保留结果。

## Try/catch 错误传播降级（`lower.rs`）

- 合成全局 `__x_err_flag: Int64`（0=无错）与 `__x_err_val: String`（消息，文案与解释器 `运行时错误: 除以零/模除零` 一致）：prescan 经 `hir_has_try` 发现 Try（声明/方法/构造器/模块语句递归）时才登记，无 Try 的模块不引入。
- 进入 try：保存外层 flag/val 到局部并清零 flag；正文降级期 `try_stack` 压入本 try 分发块。错误产生点：正文中整数除/模的零检查（`lower_binary`，置 flag=1+消息跳分发）、调用返回后（`lower_expression` Call 漏斗的 `emit_error_check`，接住被调函数内未捕获错误留下的 flag）、语句边界（`lower_block` 每条语句后检查，接住嵌套 try 未捕获路径）。无错误时检查只多一次分支。
- 分发块：取**首个** catch（`exception_type` 不参与选择，与解释器 `handle_catches` 一致），绑定变量 = `__x_err_val`（String 型局部）后清零 flag，跑 catch 体；或无 catch 时直接跑 finally。finally 在成功/捕获/未捕获三条路径上内联，进入时保存挂起 flag 并清零、正常走完恢复（`lower_finally`），finally 自身错误标旗立即分发（覆盖挂起错误，与解释器一致）。catch 正常结束恢复进入 try 时保存的外层状态。未捕获路径保留 flag=1 落汇合，由外层边界检查或函数级陷阱块（恒 `1/0` 除法，各后端以错误退出；catch/finally 内无在体 try 时的检查目标）接管。
- 已知限制：① return/break/continue 穿越 try 时 finally 不执行（需拦截 Return 降级复制 finally，待后续）；② 被调函数内无 try 包裹的裸除零仍在被调方陷阱退出（跨函数传播只覆盖被调方内部 try 未捕获后留旗者；通用解需错误返回 ABI，如返回值加错误通道）；③ 解释器的 try 进入快照恢复（`execute_try` 的 vars restore）不复制——块内 `let` 不逃逸、对外层变量赋值在 try 后保留。

## 测试

```bash
cd compiler && cargo test -p x-mir
```
