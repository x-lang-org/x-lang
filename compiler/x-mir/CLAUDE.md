# CLAUDE.md — x-mir

**MIR（中层 IR）**：控制流图形式；**Perceus** 风格内存分析（dup/drop/reuse）主要在这里。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 模块与入口

| 模块 | 作用 |
|------|------|
| `lower` | **`lower_hir_to_mir`** → `MirLowerResult` / `MirLowerError` |
| `mir` | MIR 数据结构（`pub use mir::*`） |
| `perceus` | **`analyze_hir`**、`PerceusAnalyzer`、`OwnershipFact`、`ReuseAnalysis` 等 |
| `const_prop` | `constant_propagation` |
| `dead_code` | `dead_code_elimination` |

架构位置：**HIR → MIR → LIR**；MIR 输出作为 `x-lir::lower::lower_mir_to_lir` 的输入。

## 类型化容器（`MirLowerOptions::typed_lists`）

- HIR 的 `Array(elem)` 降为 **`MirType::List(elem)`**（动态元素为 `List(Unknown)`），元素类型在 MIR 中不再一律擦成 `XValue`。
- 开启 `typed_lists`（Native/Zig 目标）时，`[T]` 的索引/写入/构造降为类型化运行时原语：`x_list_get_double/int/ptr/str`、`x_list_set_*`、`x_list_push_*`、`x_str_char_at`；关闭时保持 `__index__` + `x_as_*` 动态路径。两条路径语义一致，后端可对原语内联。
- 解箱判断使用操作数的**实际 MIR 类型**，不是 HIR 推断类型；同类型 `Cast` 降为 no-op。
- 布局常量由 `library/runtime/xrt.h` 的 `XRT_*` 宏定义（native 在 `x86_64.rs` 中复制同值常量，Zig 用 `@offsetOf` 断言），`xrt.c` 用 `_Static_assert` 校验结构偏移。

## 与 x-hir 的关系

Perceus 分析既可填充 HIR 的 `perceus_info`，也在本 crate 内对 CFG 做细粒度事实推导（以当前实现为准）；改内存策略时优先读本目录 `perceus/` 与 `lower/`。

## 全局常量初始化（`lower.rs::const_eval_global_init`）

全局初始化器只由字面量、已求值的不可变常量和纯算术/位运算构成时（`1 << 20`、`DIM * DIM * DIM`、`KEYS_PER_CLIP = TRACKS * KEYS`），在 lowering 期折成静态初值（`MirGlobal.initializer`），不再生成 `__x_global_init` 赋值。求值规则与 LIR 常量折叠一致：整数 checked（溢出/除零/移位越界不求值），浮点同精度 `+ - * /`（除零不求值）；`Typed(...)` 包装直接穿透。不可变常量按声明顺序进入 `constant_globals`，后续初始化器可引用；可变全局不参与，避免其它初始化器读到运行时值。可变全局只有字面量初始化器走原有的静态初始化，表达式初始化仍在 `main` 里运行时赋值（保持初始化顺序语义）。静态化后 `x-lir::propagate_constant_globals` 才能把这些全局的读取传播为字面量。

## 测试

```bash
cd compiler && cargo test -p x-mir
```
