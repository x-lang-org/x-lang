# CLAUDE.md — x-lir

**LIR / XIR（低层 IR）**：类 C 结构，**绝大多数代码生成后端的统一输入**。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 根类型（`src/lib.rs`）

- **`Program { declarations: Vec<Declaration> }`**
- **`Declaration`**：`Function`、`GlobalVar`、`Struct`、`Class`、`Enum`、`Import`、`ExternFunction` 等。
- **`Function`**：`name`、`parameters`、`return_type`、`body: Block`。
- **`Statement` / `Expression` / `Type`**：后端发射时最常匹配的结构。

## 降阶与优化

- **`lower_mir_to_lir`**（`src/lower.rs`）：MIR → LIR。CFG 结构化把 `if`/`else` 合流点定为两臂的最近公共**后支配点**：区域出口既包括跳出区域的边，也包括以 `return`/`abort` 结束的终结块；任一侧入口本身可以作为合流点（短路 `or`/`and` 的 MIR 会把第二个条件线程到公共测试块，形成 `b -> a`）。缺了这两条时 `find_join_point` 落到“公共可达块”启发式，把后续语句复制进两个分支，LIR 规模随条件数指数增长（reverse-complement 的 15 条 `if` 曾生成 180 万行 LIR、734 MB Zig）。回归测试 `short_circuit_chain_structuring_stays_linear`。
- **`peephole_optimize_program`** / `peephole_optimize_function`（`src/peephole.rs`）：窥孔优化。
- **`optimize_string_builders`**（`src/string_builder.rs`）：把循环内 `s = s + rhs` 提升为 `x_sb_new/x_sb_append/x_sb_finish`；由 `PipelineOptions::string_builder` 对 Native/Zig 开启，不匹配的模式原样保留。
- **`use_arena_alloc`**（`src/arena.rs`）：把编译器生成的 `malloc` 改走运行时 bump arena；由 `PipelineOptions::arena_alloc` 开启。
- **`use_rc_alloc`**（`src/rc_alloc.rs`）：把编译器生成的聚合分配与 Perceus 复用接到引用计数堆。`(T *) malloc(size)` / `(T *) x_alloc_bytes(size)` 改写为 `(T *) xrt_alloc_fields(size, XRT_KIND_STRUCT, mask, 0)`；`MirInstruction::Reuse` 降为的 `(T *) x_reuse_bytes(old, size)` 改写为 `(T *) xrt_reuse_fields(old, size, XRT_KIND_STRUCT, mask, 0)`。掩码由 LIR `Struct`/`Class` 声明推导：第 i 位表示 payload 偏移 `8*i` 的字段可能是 RC 值（字符串、`XValue` 盒、聚合指针）；运行时在引用计数归零时递归释放这些字段。`xrt_reuse_fields` 在唯一引用且容量足够时原地回收：先释放旧掩码字段、清零 payload、把注册表项换成新掩码；共享或容量不足时消费旧引用并新分配。仅改写 `(NamedStruct *) ...` 形状，用户 `malloc` 与非聚合分配不受影响。
- **`forward_single_use_temporaries`**：总是启用的单次使用临时变量前递。
- **`eliminate_dead_local_stores`**：删除再次写入前从未被读取的纯标量赋值。
- **`propagate_constant_globals`**：从不写入/取地址的模块级全局在函数体内直接使用字面量。初始化器可以是字面量，也可以是只含字面量与纯运算符的常量表达式（`1 << 20`、`(1 << 20) - 1`），并可引用其它常量全局（`KEYS_PER_CLIP = TRACKS * KEYS`）：按依赖链迭代求值；写入/取地址的过滤先于求值，以被写入全局为输入的表达式自然不求值。
- **`fold_constants`**（`src/const_fold.rs`）：常量折叠 + 块内常量传播 + 未读纯局部定义删除；浮点只做逐字面量求值与精确恒等元，不做重结合。
- **`inline_repeated_locals`**（`src/forward.rs`）：重复读取的廉价临时量内联（rematerialization）。只写一次、读 2~4 次的标量局部量，右值是廉价纯表达式（字面量/变量/算术（无除法取模）/转换/白名单 `fabs` 与 `x_list_get_*`（含检查式））时，在使用点重新求值并删除定义；读内存的右值限制为 2 次读（再多就是真实访存亏损），且定义到最后一个读取之间的语句必须不写右值读到/取地址的变量。先于 CSE 执行。始终启用。
- **`eliminate_common_subexpressions`**（`src/cse.rs`）：块内纯标量子表达式提升（典型是重复出现的下标算术 `i * 3`）；只依赖 IR 形状，要求块内变量稳定、子表达式不会陷阱。同一列表槽的重复读取（`x_list_get_{int,int_unchecked,double,double_unchecked,str,ptr}(基准, 下标)`）也作为候选合并——`inline_repeated_locals` 重物化会把 `packed = pair[c]` 复制到两个使用点，CSE 再把它合并成一个临时量；读内存的候选额外要求首次到末次出现之间不含其它调用、不经字段/下标/指针赋值写内存（纯读原语本身与普通标量赋值不影响）。
- **`sink_pure_into_branch`**（`src/sink.rs`）：纯计算下沉。临时量只写一次、是标量局部量、全部读取都落在同一个 `if` 分支里时，把定义从 `if` 之前移到分支开头；分支不执行就省掉整段计算（接触求解循环里的两个倒数除法约占常路径 15%）。右值须为纯表达式（算术/比较/位运算/转换/内存读/白名单 `sqrt`、`fabs`、`strlen`、`x_str_char_at`、`x_list_len` 与运行时 `x_list_get_*`（含检查式））；定义与 `if` 之间的语句不得写右值读到的变量：允许纯赋值/纯表达式语句、无 else 的纯条件 `if`（递归同规则）与 `compound`，右值读内存时中间写入的目标必须是非取地址标量局部量；函数含 `goto`/`label` 时整体跳过。下沉按原顺序插入分支开头，分支自己的写入都在其后，求值顺序与内存状态不变。始终启用。
- **`simplify_loop_flags`**（`src/loop_flag.rs`）：循环退出标志化简。把 `found = 0; while (true) { if (!(A && found == 0)) break; …; found = 1 }` 还原成 `if (!A) break; … break;`，省掉每轮的标志比较以及命中后回顶部再比较一次（anim 的键区间扫描约 15%）。也支持哨兵循环 `go = 1; while (true) { if (!(go == 1)) break; …; go = 0 }`：条件就是标志本身，条件整句删除（JSON 解析器的对象循环）。条件：标志是未取地址的标量局部量、函数内只读一次（即退出条件）、写入只有循环前紧邻的初始化与循环内尾部的退出值；尾部指其后（含祖先块）只剩 `continue`/`break`/`empty`，途中只经过 `if`/`compound`；初始化字面量必须等于条件里的继续值（首轮检查必然落空）；组合条件另一侧须是纯且不陷阱的标量测试（无调用、内存访问、除法/取模、赋值/自增），不读标志本身；函数含 `goto`/`label` 时跳过。始终启用。
- **`lower_guard_flags`**（`src/guard_flag.rs`）：守卫标志提前退出。`alive = true; …; if (a0 未命中) alive = false; if (alive) { … }` 还原成 C 里提前 `return` 的形状：每个 `alive = false` 换成“复制循环尾部（自增/continue）并继续循环”，随后展开 `if (alive)` 守卫、从 `alive && …` 组合条件里删掉 alive。失败路径不再物化/归一化 bool，也不再逐段测试标志（raycast 的包围盒轴测试约 +8%）。条件：标志是 `bool` 标量局部量（非参数、未取地址、函数无 `goto`）；循环体顶层恰有一处 `flag = true` 且在其它引用之前；其余写入全是字面量 `flag = false`；读取只出现在无 else 的 `if (flag)` / `if (flag && …)` 条件里（flag 为最左合取项、整条条件只读一次）；函数级读写计数与循环体内计数相等（循环外无使用）；每个失败点之后只能经过标志守卫 if、其它失败赋值、空语句或它们的 `compound`；循环尾部非空、以 `continue`/`break`/`return` 结尾且前导只含表达式语句。始终启用。
- 注意：`compile --emit lir` 使用默认关闭的选项、不经过这些 pass；需要观察真实编译路径时用 `X_DUMP_LIR=1`。

## 调试

```bash
cd tools/x-cli && cargo run -- compile path/to/file.x --emit lir
```

## 测试

```bash
cd compiler && cargo test -p x-lir
```
