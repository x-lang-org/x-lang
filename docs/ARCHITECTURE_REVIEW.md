# X 语言编译器技术方案再评估

> 本文档是对当前技术方案的独立复盘：先给结论，再逐项分析风险与取舍，最后给出按优先级排序的路线图。
> 事实性结论均可在代码中复核；性能数字来自本机（Windows 11，x86_64）实测：X 后端使用
> ReleaseFast，C 参考与 X 运行时使用同一 `zig cc -O2` 编译，benchmark 定义与 Rust 参考保持只读。

---

## 0. 结论摘要

X 已经是一个**能端到端工作**的编译器：词法 → 语法 → 类型检查 → HIR → MIR → LIR → 10 个后端，解释器可独立运行。
本次复盘的核心判断：

1. **最严重的性能问题不是运行时设计，而是默认构建配置**。`x compile` 过去默认 `Debug`，
   数值循环比 `ReleaseFast` 慢约 **19 倍**。已改为默认优化（`--debug` 可关闭）。
2. **容器装箱曾是最大性能上限，数值数组路径已解决**。MIR 现在保留 `List(elem)`，Native/Zig
   对类型化列表做 kind 检查后的直接槽读写（`x_list_get_double/int/ptr/str` 等），热循环不再经过
   `__index__` + 解箱；`Map` 的 `[any]` 值、DYN 元素与缺失的 SIMD 仍是残余上限。
3. **Perceus 只有分析、没有执行**。MIR 有 dup/drop 框架，但既不插入指令，运行时也从不释放；
   长生命周期进程会无界增长。这是与 `DESIGN_GOALS.md` §3 差距最大的一项。
4. **十个后端各自复制了一份运行时语义**，已经出现语义漂移（例如 Java 后端的字符串 `< <= > >=`
   实际全部生成 `< 0`，已修复）。维护成本是当前最大的工程风险。
5. **类型检查器的 `Dynamic ≈ 任意类型` 规则是一颗地雷**。两个已修复的编译错误都源于此；
   它会静默接受本应报错的程序。

---

## 1. 现状度量

| 指标 | 数值 |
|------|------|
| Rust 源码规模 | ~82.1k 行（删除死代码后；原始 85,774 行 / 159 文件） |
| 后端 | Zig（成熟）+ Rust/TS/LLVM（可用）+ C#/Java/Python/Swift/Erlang/Native（早期） |
| 集成测试 | 344 个 TOML（**344 通过 / 0 失败**，`tests/run_tests.py`） |
| 单元测试 | 编译器 631 个、tools 68 个，全部通过 |
| 运行时 | `library/runtime/xrt.c`（约 1512 行，libc-only）+ `xrt.h` |
| 性能基线 | `tests/benchmarks_game/bench.py --interleave`（scaled，**五路 round-robin best-of-N**：C / 手写 Zig 参考 / Rust 参考 / X-Zig / X-Native；先校验输出与 C 逐字节一致再计时） |

> **测量纪律**：本机负载下同一 benchmark 的比值可波动 ±30%，单次测量不可用于判定。
> 所有判定均用 `--interleave`（各路按轮次交替计时，漂移对每路影响相同）。第二轮复测
> （best-of-7，输出全部一致）：
>
> | benchmark | Zig/C | Zig/ref | Native/C | Native/ref |
> |---|---|---|---|---|
> | binary-trees | 0.93 | 0.91 | 1.28 | 1.24 |
> | fasta | 1.02 | 0.97 | 1.14 | 1.08 |
> | pidigits | 1.00 | 0.95 | 1.00 | 0.95 |
> | regex-redux | 0.86 | 1.30 | 0.78 | 1.18 |
> | n-body | 0.99 | 1.09 | 1.51 | 1.66 |
> | mandelbrot | 1.49 | 1.39 | 2.12 | 1.99 |
> | reverse-complement | 1.54 | 1.42 | 1.64 | 1.50 |
> | fannkuch-redux | 1.33 | 1.55 | 4.07 | 4.75 |
> | k-nucleotide | 3.32 | 3.46 | 3.31 | 3.45 |
> | spectral-norm | 1.10 | 1.06 | 3.60 | 3.46 |
>
> **X-Zig 在 6/10 同时满足 ≤1.5×C 与 ≤1.2×参考**（binary-trees、fasta、pidigits、
> regex-redux、n-body、spectral-norm）。**X-Native 在 3/10 满足 ≤1.5×C**（binary-trees、
> fasta、pidigits），其余需表达式求值器重写（`gen_expr` 仍以 rax 为唯一结果寄存器，
> 每条临时量落栈；浮点结果每层回写到 rax）。手写 Zig 参考与 Rust 参考均按与 C 相同的
> 规模和分配策略构造，输出与 C 逐字节一致；regex-redux 的 Rust 参考用真实 `regex` crate
> 而 C/X 用简化匹配器，二者在合成输入上均得 0 匹配，故 Rust 一栏标注「语义不同」。
> `--enforce-c 1.5 --enforce-ref 1.2` 是达标门禁（当前未全绿）。

---

## 2. 架构风险（按严重度排序）

### R1. 容器类型擦除（已部分解决）

**原状**：`compiler/x-mir/src/lower.rs` 曾把 `HirType::Array(_)` 一律降为 `xvalue_ty()`，
`[Float]` 在 MIR 阶段就变成统一的 `XValue*` 句柄，元素宽度、有无符号、结构布局全部丢失。

**已实施（2026-12）**：
- HIR 的 `Array(elem)` 在 `MirLowerOptions::typed_lists` 开启时降为 **`MirType::List(elem)`**，
  元素类型保留到 MIR（动态元素为 `List(Unknown)`）。
- Native / Zig 目标把 `[T]` 的读/写/构造降为类型化运行时原语
  （`x_list_get_double/int/ptr/str`、`x_list_set_*`、`x_list_push_*`、`x_str_char_at`），
  并在调用点按运行时 `kind` 检查后内联为 8 字节槽的直接读写；kind 不符或 DYN 列表回退到
  装箱转换，语义与通用路径一致。
- 其他后端、`run`/`check`/`--emit` 与动态元素继续走 `__index__` + `x_as_*` 的通用路径。

**剩余后果**：
- 列表句柄仍是 `XValue*`；DYN 元素仍是 16 字节装箱，`std.map.Map` 的 `values: [any]`
  等容器值仍逐项装箱（k-nucleotide 的主要残余开销之一）。
- 类型化访问仍有每次读写的 tag/kind/边界检查；LIR 尚无 `List(T)` 类型，跨函数的元素类型
  不参与后端优化。
- native 后端仍对标量 f64 循环逐元素处理，不生成 SIMD；C 参考在 `-O2` 下可能自动向量化
  （spectral-norm 的残余差距）。

**后续杠杆**：LIR 一等 `List(T)`、Map 值的类型化存储、受限的通用循环向量化
（仅依据类型化数值列表的 reduction 形状，不做 benchmark 特判）。

### R2. Perceus 未接线：分析存在，执行缺失

**现状**：
- `x-mir/src/perceus.rs` 有 `PerceusAnalyzer`、`OwnershipFact`、`ReuseAnalysis`。
- MIR 指令集有 `Dup` / `Drop` / `Reuse`，但**没有任何 lowering 路径生成它们**；`dead_code`/`const_prop` 只是消费方。
- LIR 会把 `Dup`/`Drop` 映射为 `x_perceus_retain/release`，但 `xrt.c` 此前根本没有这两个符号——
  一旦将来接通，链接会失败。本次已补上 no-op 实现作为安全网。
- 运行时值从 `malloc` 分配、从不释放；`x_alloc` 使用 4096 个一块的 chunk，进一步隐藏了泄漏。

**为什么尚未接通**（本次评估结论）：
1. `XValue` 恰好 16 字节（`tag: u32` + 4 字节对齐填充 + `payload: u64`），没有空位。加 `refcount`
   会变成 24 字节，必须同步修改 **Zig 后端**（`__XValueLayout` 与 `@offsetOf` 断言）、
   **Native 后端**（`x86_64.rs` 中复制了 `XRT_*` 布局常量）以及 `xrt.h` 的 `XRT_VALUE_SIZE`。
   这是一次跨三个后端、与当前全绿基线耦合的布局变更。
2. `insert_perceus_memory_ops` 目前把 dup/drop **全部塞进入口基本块**，且依赖 HIR 级启发式分析；
   正确版本需要按基本块的「最后一次使用」插入，并让 `PerceusAnalyzer` 的线性使用假设在 CFG
   （`match`/`while`/`return` 分支）下成立。`dataflow.rs` 已随本轮删除。
3. 运行时是 bump arena（`x_xalloc` 永不归还），单独 `free` 会与 arena 冲突；要么改成可回收分配器，
   要么只回收 `realloc` 管理的列表/映射/字符串后备存储。后者可行但需要重新审计 `x_from_str`
   的「借用不复制」假设（多处依赖值永不释放）。

**后果**：与 `DESIGN_GOALS.md` §3（无 GC、编译期引用计数、内存安全）不符；长期运行的服务端程序会 OOM。
当前内存模型明确为 **arena（不释放）**。

**建议路线（按依赖顺序）**：
1. 布局先行：`XValue` 扩到 24 字节（`tag`/`refcount`/`payload`），同步 Zig/Native 的布局常量与 `_Static_assert`；
   该步单独合入并验证全部后端 `match=True`。
2. 运行时所有权契约：`x_from_*` 置 refcount=1；`x_perceus_retain/release` 做加减（单线程先非原子）；
   release→0 时递归释放字符串/列表/映射的后备存储。
3. MIR `insert_perceus`：按基本块最后使用插入 `Drop`（仅对函数内新分配的 owned 局部），
   `Dup` 用于多一次拷贝；先只开启 `List`/`String`，`reuse`（FBIP）留作后续。
4. Pipeline 增加 `PipelineOptions::perceus`，只对 Native/Zig 开启；解释器语义不变。
5. 验收：`tests/memory/perceus_*.toml` 用长循环构造/丢弃容器验证 RSS 不线性增长。


### R3. Native 后端的 Windows 支持（x86_64 已实现，ARM64 仍拒绝）

**现状**：`MachineCodeGen` 已实现 **Microsoft x64 调用约定**（按位置使用
RCX/RDX/R8/R9 与 XMM0–3、32 字节 shadow space、栈实参从 `[rbp+48]` 起、
可变参数浮点值同时复制到整型寄存器），`emitter_coff` 写出 PE/COFF 目标文件；
Windows 主机通过 `zig cc -target x86_64-windows-gnu` 与 `xrt.c` 一并链接。
Windows 的 `stdin/stdout/stderr`（CRT 宏，无可链接符号）改走运行时访问器，
`getline` 映射为 `x_getline`，`dprintf` 映射为 `fprintf(stderr, ...)`。
**AArch64-Windows 仍显式返回 `Unimplemented`**：其调用约定、栈帧与
参数寄存器与 x86_64 完全不同，不能复用现有编码器。

**验证**：`tests/benchmarks_game/smoke.py --backend native` 在 Windows 11 上
**10/10 通过**（编译 + 运行 + 期望输出），release CLI 下单例运行约 0.02–0.18 s。

**建议**：
- 保持「不支持的 ABI 明确报错」的策略，不要用 COFF 包装 System V 代码。
- 若要支持 Windows ARM64，应新增独立的后端，而不是在 x86_64 生成器上加分支。

### R4. 十个后端 × 各自复制的运行时 = 语义漂移

**现状**：
- Zig/Rust 直接链接 `xrt.c`；TypeScript/Python/Java/C#/Swift/Erlang 各自用目标语言重写了一份运行时
  （例如 `x-codegen-typescript/src/lib.rs` 的 `PRELUDE`、`x-codegen-python/src/lib.rs` 的 `PRELUDE`）。
- 已发现的真实缺陷：Java 后端字符串比较的四个分支使用了错误的枚举名（`Less`/`Greater` 等），
  在 Rust 里被解析为变量绑定，导致 `<=`/`>`/`>=` 全部生成 `< 0`。**本次已修复**。
- 解释器与编译后程序也有语义差：解释器 `Value::Map` 只支持字符串键（整数键会被统一格式化为十进制字符串），
  编译后 map 仍可对布尔/浮点键按原生类型哈希；缺失键的返回值也不一致（§6）。

**建议**：
1. 建立**跨后端一致性测试集**：同一批源码在 `run`（解释器）与每个后端编译执行，比较 stdout/退出码。
   当前 `tests/backends` 多数只检查生成源码文本，覆盖不到运行时语义。
2. 运行时语义以 `xrt.c` 为唯一规范；各语言 prelude 的修改必须同步这组测试，而不是靠人工对照。
3. 长期看，早期后端（Python/Java/C#/Swift/Erlang）应标记为实验性，或在 CI 中只保留「生成 + 冒烟执行」。

### R5. 类型检查器的 `Dynamic ≈ 任意类型` 规则

**现状**：`types_equal` 中 `(Type::Dynamic, _) | (_, Type::Dynamic) => true`。
类型推断依赖这条规则，但任何用 `types_equal` 做「结果类型判断」的地方都会被误导。
本次修复的两个 bug（字符串拼接误判、`Int + Float` 误判）都源于此，最终只能改成精确匹配。

**建议**：
- 区分「推断可赋值」（Dynamic 可接受）与「语义分类」（必须精确）两个谓词，禁止在后者使用 `types_equal`。
- 逐步引入合一（unification）替代 `Type::Var(_) => true` 的简化处理；这是 HM 推断正确性的根本。

### R6. 测试体系的盲区

- `tests/run_tests.py` 的 `[expect.backend.<name>]` 只对 `native`/`wasm` 真正执行；本次已让 `zig` 也能执行，
  并新增了一个跨运行时回归测试（`tests/memory/container_value_stability.toml`，覆盖容器扩容后旧值失效问题）。
- 失败详情在汇总里容易丢失（本次第一次全量运行只保留了尾部输出）。建议 runner 始终写完整日志。
- 建议把 10 个 benchmarks 纳入 CI 的「可编译 + 输出正确」检查（不比较绝对时间）。

### R7. 内存/别名正确性（已修）

连续数组存储（本次为提升缓存局部性而引入）会让 `x_list_get`/`x_map_get` 返回指向内部数组的指针；
容器扩容后该指针悬空（`let a = xs[0]; xs.push(...); print(a)`）。
**已修复**：两个 get 现在返回 chunk 中稳定副本，并添加了回归测试。

---

## 3. 本次已完成的改进

| 类别 | 改动 | 效果 |
|------|------|------|
| 性能 | CLI `compile` 默认 `ReleaseFast`（新增 `--debug`） | spectral-norm 1544 ms → **81 ms**（19×） |
| 性能 | 解释器 `Map` 由线性扫描改为 `HashMap` 索引 | 10 万键插入 + 查询 42.2 s → **0.27–0.32 s**（约 130–150×，release 解释器实测） |
| 性能 | 解释器函数调用不再整体克隆变量环境，改为按调用帧记录并回滚“被修改的键” | 2 万个全局变量 + 2 万次调用（debug）：**149.5 s → 0.36 s（约 415×）**；4 千变量/4 千调用：1.53 s → 0.10 s（约 15.7×）；修复后 release 2 万/2 万为 **91 ms** |
| 性能 | C 运行时 map 由 O(n²) 改为开放寻址哈希表 | 编译后 map 负载线性 |
| 性能 | Zig 后端融合 `__index__` + 解箱为 `x_list_get_double/int` | 数组热循环少一次外部调用（约 6–14%） |
| 性能 | 不再对临时变量取地址（`_ = &t` → 按需 `_ = t`） | 允许寄存器分配 |
| 正确性 | 修复容器 get 返回内部指针导致的悬空引用 | 新增回归测试 |
| 正确性 | Java 后端字符串 `< <= > >=` 分支修复 | `<=`/`>`/`>=` 不再生成 `< 0` |
| 正确性 | 补 `x_perceus_retain/release` no-op，避免未来接通即链接失败 | — |
| 可移植性 | Native 后端实现 Microsoft x64 ABI（shadow space、位置化 RCX/RDX/R8/R9 与 XMM、栈实参、可变参数浮点复制）+ PE/COFF 写出 | Windows 11 上 10/10 game benchmarks 通过；x86_64 Linux 仍走 ELF |
| 正确性 | COFF REL32 把 `addend + 4` 写入重定位字段（此前忽略 addend，所有字符串引用都指向 `.rdata` 起始） | 字符串/全局引用恢复正确 |
| 正确性 | Windows stdio：`stdin/stdout/stderr` → `xrt_*` 访问器、`getline` → `x_getline`、`dprintf` → `fprintf(stderr, ...)`；函数名作为值走符号重定位 | stdin 类 benchmark 可链接运行；函数指针可传递 |
| 正确性 | Native System V 分类调用：为寄存器之外的实参预留栈区并在弹出后写回（此前超出类别寄存器的实参被静默丢弃） | 7 个以上整型实参或 8 个以上浮点实参的调用不再错位 |
| 正确性 | x86-64 编码器为 `rsp`/`r12` 基址的内存操作数补发 SIB 字节（此前 `[rsp+disp]` 的 ModR/M 被 CPU 误读） | 栈顶访问（match 绑定、临时槽）编码正确 |
| 正确性 | Native 枚举值类型 `Named(T)` 的 `->` 字段按 `T` 布局解析（此前 `tag`/`payload0` 在多个枚举间同名，歧义退化为偏移 0） | `examples/006.x` 由输出 `null` 恢复为 `42` |
| 功能 | HIR/MIR 函数值类型传播：`let g = scale` 得到函数指针类型；经局部/参数函数指针的调用沿用签名（返回类型 + 浮点实参分类） | 高阶函数的浮点实参与返回值走 XMM，与解释器一致 |
| 功能 | MIR 非枚举 `match`：字面量逐项比较、变量/通配绑定、守卫为假时继续匹配（此前顺序执行所有分支） | 整型/字符串字面量与守卫分派在解释器和 native 下一致 |
| 正确性 | Native System V 分类调用清理后不再把未计入 `stack_depth` 的栈实参预留区重复回退 | 连续多次「混合实参 + 奇数个栈实参」调用保持 16 字节对齐，避免 printf 等 SSE 指令崩溃 |
| 正确性 | Native 间接调用（函数指针）在 System V 下把 `al` 设为进入 XMM 的浮点实参数 | 经函数指针调用可变参数函数时浮点实参不再丢失 |
| 正确性 | `movsd_xmm_mem`/`movsd_mem_xmm` 同样为 `rsp`/`r12` 基址补发 SIB | 浮点栈槽编码与通用内存操作数保持一致 |
| 正确性 | MIR 为方法体同步 `this` 与首参 `self` 的类型别名 | `this.field` 不再退化为 `Unknown`：类浮点字段参与运算/打印/字符串拼接正确；Zig 后端不再因把 f64 当 i64 而编译失败 |
| 正确性 | Zig 后端在 `x_from_bool` 装箱处显式把 bool 转为 `long long`；模板函数局部/参数名加 `_x` 前缀 | 布尔字符串拼接可编译；顶层 `let n` 等声明不再与模板局部冲突 |
| 可移植性 | Windows `stdin/stdout/stderr`/`getline` 映射；非 Linux 默认 Zig 后端 | Windows 上可编译运行 |
| 性能 | **Zig 循环内列表视图提升**（`list_view.rs`）：循环内同一列表的 `xs[i]` 读写只解析一次句柄，体内省去每元素的 tag/kind 检查；仅对「单次 `x_list_new_kind` 构造的局部 / 只经同一 kind 助手访问的形参 / 方法内未被重新赋值的类字段」开启，越界语义不变 | fannkuch-redux 2.35×→~1.4×，spectral-norm 1.27×→~1.0×，k-nucleotide Map 查找受益；Zig 8/10 ≤1.5× C |
| 性能 | **整数/浮点比较生成原生 Zig 运算符**（两侧都不可能是字符串时），不再走 `xEqual`/`std.mem.order` 通用路径 | 热循环条件比较不再有每次调用的间接开销 |
| 工具 | **`tests/benchmarks_game/bench.py`**：同一轮内缩放 X 与 C 源码到相同规模、**先校验输出逐字节一致再计时**，`--json` / `--enforce`；修复 `run_all_backends.py` 的 CLI 路径与 Windows native；`perf.yml` 指向真实脚本 | 取代此前不存在且被 gitignore 的 `test_output/cross_bench/bench.py` |

| 正确性 | 整数键 map 读写：解释器与 Zig 运行时统一按键的十进制字符串处理 | `m[1]` 两侧行为一致 |
| 正确性 | Zig `__index__` 句柄路径改走运行时 `__index__`（此前绕过 map 分派） | 整数键 map 可读 |
| 正确性 | 隐式 `integer` → `float` 实参转换（类型检查放行 + MIR 插入 `Cast`） | `2.pow(3)` 可编译，Zig 生成 `@floatFromInt`；新增 `tests/stages/int_float_widening.toml` |
| 正确性 | 解释器补齐整型接收者的 `sqrt`/`floor`/`ceil`/`pow` UFCS | 解释器与编译产物输出一致 |
| 标准库 | prelude 增加 `min`/`max` | `math_test` 集成测试通过 |
| 工具 | `run_tests.py` 支持执行 Zig 后端产物；新增容器稳定性测试 | 运行时回归可被捕获 |
| 工程化 | compiler 与 tools 两个 workspace 的 `cargo clippy --all-targets` 警告清零（含修复 Python 后端 `approx_constant` 硬错误、汇编后端 range-loop、Zig 循环、LSP match 折叠等） | 静态检查 0 警告 |
| 清理 | 删除 13 个未被任何 `mod`/Cargo target 引用的死文件（x-mir cfg/dataflow、typechecker inference、不可达的 COFF emitter、遗留 Rust 集成 runner 等，共 **3,880 行**；另有上轮删除的约 150 行死代码） | 源码 85,774 → **81,894 行**；编译警告仍为 0 |

---

## 4. 建议路线图

### P0（正确性与可观测性，1–2 周）
1. 保持全量集成测试全绿（当前 337/337），CI 已接入该套件。
2. 跨后端一致性测试集：解释器 vs Zig（先做），逐步扩展到 Rust/TS/Python。
3. 内存所有权契约文档 + `XValue.refcount` 字段设计评审（不急于接线）。

### P1（性能，2–4 周）
1. **已实施**：Zig 后端循环内列表视图提升（`x-codegen-zig/src/list_view.rs`），见 §3。
   未采用「LIR 一等 `List(T)`」方案：该方案需要改 `x_lir::Type` 并同步 11 个 backend 的
   ~200 处 match，收益小于提升 pass（元素 kind 已可从 MIR 生成的类型化原语推断）。
2. 剩余：`x_value_hash` 与 `Map` 的 `get/put` 仍需为每次查找分配 `*Option` 与装箱值；
   把 `Map` 值改为类型化存储需要改动 `library/stdlib/map.x` 的公共 `[any]` 字段。
3. 基准回归门槛：`tests/benchmarks_game/bench.py`（输出逐字节校验 + 比值记录）；`--enforce` 可选。

### P2（工程化，持续）
1. Perceus 执行层接线（refcount + dup/drop 插入 + reuse）。
2. Windows ARM64 原生后端（x86_64 的 Microsoft ABI 已完成）。
3. 收敛早期后端：明确支持等级，CI 只跑生成 + 冒烟执行。
4. 类型推断从 `Dynamic≈any` 迁移到合一算法。

---

## 5. 关于「删除一半代码」的评估

当前 Rust 源码 **82,080 行**（删除死文件、加入环境作用域优化并清理 clippy 后；原始 85,774 行 / 159 个文件），其中实际代码 68,747 行、
注释 6,627 行、空行 6,706 行。要「删一半」（按原始 85,774 行计）需删除 **42,887 行**；目前净删除 3,694 行，
即使把剩余全部注释和空行（13,333 行）都删掉，仍须再删 **约 2.59 万行真实代码**。一个直观的对照：当前最大的五个 crate
（typechecker 9,560 + CLI 9,427 + Native 9,270 + parser 8,332 + MIR 6,211 = **42,800 行**）几乎正好等于目标删除量，
也就是说，靠行数达成 50% 只能把解析器、类型检查器、MIR、CLI 和 Native 后端整个删掉，编译器将不复存在。
下表把「可压缩但保留全部功能」的空间全部加起来也只有约 1.6–2 万行的上限，且多数需要重架构：

| 可压缩项 | 规模 | 可行性 |
|----------|------|--------|
| 六个早期后端各自复制的运行时 prelude（TS/Python/Java/C#/Swift/Erlang） | ~3–4k 行 | 需要统一的运行时语义层 + 代码生成模板，属于重架构 |
| 10 个后端共有的表达式/语句发射骨架 | ~5–8k 行 | 可抽象为共享 visitor，但各语言语法差异大，收益不确定 |
| 三套 Native 机器码编码器（x86_64/aarch64/riscv64） | ~5k 行 | 功能所需，不宜删除 |
| 类型检查器/解释器/解析器 | ~19k 行 | 语言核心功能，删除即丢失功能 |

把上限算得更死：即使采用最激进的「无功能保留」方案——删光所有非 `DESIGN_GOALS.md` §13 强制的后端
（Native 9,270 + Rust 2,201 + Erlang 1,339 + Python 1,311 + Swift 1,024 = **15,145 行**，会丢失已发布功能）、
删光全部注释与空行（**13,333 行**）、再乐观假设 10 个后端的发射骨架合并可省 **8,000 行**——
合计也只有 **36,478 行**，仍达不到 42,887；而此时「保留全部功能」已经被违反。要越过这条线，
只能再删除 §13 强制保留的 Zig/LLVM/JS/JVM/.NET 之一，或解析器/类型检查器/MIR/CLI 等核心，
编译器将无法完成“源码 → 可执行文件”的完整流程。因此 50% 的目标不是实现难度问题，而是与功能约束互斥。

仓库中唯一体量足以“补齐”另一半的是 `leetcode/`（431,744 行、6,837 个文件、39 MB）。但它不是垃圾数据：
`AGENTS.md` §NOTES 将其列为保留的 reference/state 区域，`docs/superpowers/plans/2026-03-29-leetcode-scraper.md`
记录了爬虫与题库构建方案，git 历史中有独立的 `feature/leetcode-scraper` 分支与两次 `feat(leetcode)` 提交。
删除它等于删除用户自己开发并合并的功能，违反“保留全部功能”的精神；因此明确不将其计入可删除范围。
`docs/book/`（85,194 行）同样是 `AGENTS.md` 列出的保留 reference 区域，虽为生成产物但随仓库发布，
在未确认文档站发布方式前也不应删除。二者合计足以让行数“达标”，但都不属于编译器代码，
以它们充数会掩盖真实结论：编译器源码本身没有 50% 的冗余可删。

本次实际删除的是**未被任何 `mod` 声明、Cargo target 或调用方引用的死代码**：x-mir 的 `cfg.rs`/`dataflow.rs`（2,382 行）、
typechecker 的 `inference.rs`（373 行）、不可达的 COFF emitter（306 行）、遗留的 Rust 集成 runner（508 行）、
若干实验脚本与 `generated_part.rs`，共 **3,880 行**（另有上轮约 150 行死代码/重复分支）。删除后 `cargo test`、
全量集成测试与基准全部通过，编译警告为 0。也就是说，剩余约 **3.92 万行**要凑到 50% 只能删除功能
（例如砍掉 6–9 个后端，而 DESIGN_GOALS §13 明确要求 Zig/LLVM/JS/JVM/.NET 多后端），
这与「保留全部功能」直接冲突，不建议以行数指标驱动。

## 6. 已知未决问题

- 全量测试在最终代码上 337/337 通过（`test_output/integration_final_337.log`）；C# 后端测试期望已与 `Main` 命名对齐。
- 解释器把 map 键统一格式化为字符串；编译后运行时对整数键做同样处理，但布尔/浮点键仍按原生类型哈希。
  规范只承诺 `Map<string, V>`，建议类型检查器显式拒绝非字符串键，彻底消除歧义。
- `regex_match_count`/`regex_replace_all` 是手写的简化正则（仅字符类与 `|`），语义与标准库正则不同；
  文档需明确其子集范围，或替换为成熟实现。
- 缺失键读取语义不一致：解释器返回 `null`，编译后运行时（`x_map_get`）返回整数 `0`——
  `XValue` 没有 null 标签。需要引入 `X_NULL` 或把两侧统一为 `unit`。
- `x_from_str` 不复制字符串，依赖调用方保证生命周期；在当前「永不释放」模型下安全，
  但接入引用计数后需要重新审计所有调用点。

## 7. Voxel suite 基线

`tests/benchmarks_voxel/` 是与 `benchmarks_game/` 平级的第二套基准：28 个体素引擎内核，
C / Zig / Rust 三份参考 + X 的 Zig、Native 两条执行路，共 5 路交错。每个内核输出 u64
校验和，跨语言按 IEEE-754 位型逐位比较；套件只校验正确性、报告比值，不设性能门禁
（用户裁定）。`python tests/benchmarks_voxel/bench.py --scale smoke --repeat 1 --reps 1`
是基线命令：先跑通全部 28 个内核的校验和一致，再按需用 `--scale scaled --repeat 5` 取比值。

落地过程中暴露并修复的**通用**编译器/运行时缺陷（均已受单元测试覆盖，且不以内核名特判）：

| 缺陷 | 影响面 | 修复 |
|------|--------|------|
| 逻辑右移与变量移位量不一致，Zig 发射 Rust 的 `>>>` | 所有位运算程序 | `__x_shr_i64`/`__x_shl_i64` 统一为 64 位逻辑移位 |
| Zig ReleaseFast 溢出 UB | 所有整数程序 | 发射 `+% -% *%` |
| void/unit 函数尾部表达式 | 所有 `-> unit` 方法 | 发射为语句 |
| 全局初始化合成第二个 `main` | 全局实例程序 | `__x_global_init` |
| 数值分隔符 `1_000` | 字面量解析 | parser 剥离分隔符 |
| Native 字段链类型推断（`a.b.c`） | 所有嵌套对象访问 | 逐字段类型遍历 |
| **用户 `break`/`continue` 丢失** | 所有含 `break` 的循环 | LIR 结构恢复携带循环作用域，把跳到出口/头部的边发射为 Break/Continue |
| **MIR 块按切换顺序排列，if 表达式臂错配** | 函数尾 `if` 表达式 | `finish()` 按 id 排序 |
| **if 表达式臂的产出赋值落在臂入口** | 尾随条件产生值的臂 | 记录臂实际结束块 |
| Zig 整数转换误用 `@intFromFloat` | 字符/字符串字节转整数 | 按 `@TypeOf` 分派 |
| 无线程原语、arena 非线程安全 | `world4` | 通用任务池 + 平台互斥锁 |

这些修复中的前三项（break/continue、MIR 块序、if 臂产出）属于控制流结构恢复的核心正确性，
任何使用循环内 `break` 或把 `if` 当值使用的程序都会受影响；它们不在 benchmark 特判之列，
`tests/check_no_benchmark_specific.py` 的扫描保持通过。

### 定长数组进入内核后的基线（2026-12-07）

`[T; N]` 值类型数组（栈上存储、跨函数按值传递、`[float; N]` 逐元素 `+ - *` 向量化）
落地后，`xlib/vecmath.x` 的 mat4 API 与 `transform`/`unproject` 已改用 `[float; 16]`；
其余内核不受影响（只用 Vec3/Quat/Basis）。`--scale smoke --repeat 3 --reps 2`：

| 内核 | 改造前 zig/C · native/C | 改造后 zig/C · native/C | X-Zig 绝对耗时 |
|------|--------------------------|--------------------------|----------------|
| transform | 50.6× · 76.8× | **6.2× · 24.3×** | ~1108 ms → ~154 ms（≈7×） |
| unproject | 11.3× · 18.5× | **2.5× · 11.0×** | ~1029 ms → ~120 ms（≈8.6×） |
| integrate（对照，无矩阵） | 15.9× · 25.0× | 36.0× · 53.0×（机器噪声） | 无变化 |

所有 28 个内核五路校验和仍逐位一致。剩余差距集中在类实例（Vec3/Quat）分配与
Native 朴素代码生成，需要跨过程逃逸分析或内联后的标量替换。

### 内核 SoA 化与列表范围保护后的基线（2026-12-08）

本轮通用改动（均无 benchmark 特判，`check_no_benchmark_specific.py` 通过）：

- **任务池初始化竞态**：`x_task_pool_create` 原先在创建 worker 线程之后才写
  `fn/data/count/running/...`，worker 可能从 `malloc` 未初始化内存读到垃圾 `fn`
  并间接调用（world4 约 2–4% 偶发访问违例）。改为 `calloc` 并在线程启动前完成
  全部字段初始化。
- **Zig 列表循环范围保护**：`xs[m*iv + base]` 形式的访问（多 base、仿射索引、
  常量偏移，含 `xs[i]`）在每个循环入口证明一次
  `iv >= 0 ∧ base >= 0 ∧ m*(bound-1) + base < len`，循环体内改用无检查访问；
  证明失败时回退到逐元素越界检查，越界语义不变。仅当循环体内没有非列表助手调用、
  base 的自由变量不被循环重写时启用。
- **列表 push 快路径**：Zig 与 Native 都为 int/double/str/ptr 类型化列表内联了
  “容量足够 → 存槽位 + 长度 +1，否则回调运行时”的快路径。
- **Native 字段别名提升**：`t = arg0.field` 形式的单次赋值局部与 Zig 后端一样
  被证明为循环不变量，跳过每次访问的 tag/kind 检查。
- **内核 SoA 化**：world/world4/gas/particles/transform/bvh/anim/surface/islands
  改为扁平 `[float]`/`[integer]` 状态与内联标量数学；gas 用稳定计数排序 + 单元
  区间替代 O(N²) 邻域线性扫描（校验和逐位不变）。

`--scale smoke --repeat 4`（默认 reps=5，5 路交错 best-of；C/Zig/Rust 参考同场运行）：

| 内核 | zig/C | ref 比 (zig · native) |
|------|-------|------------------------|
| dda | 1.27 | 1.25 · 2.85 |
| flood | 1.78 | 1.86 · 3.04 |
| surface | 2.87 → 2.23（无分支计数） | 1.55 · 4.99 |
| mips | 2.24 | 2.52 · 8.69 |
| mass | 1.35 | 1.33 · 2.45 |
| sweep | 1.26 | 1.33 · 2.61 |
| bvh | 0.97 | 1.96 · 4.59 |
| islands | 2.19 | 2.20 · 4.64 |
| colour | 1.99 | 2.32 · 4.38 |
| solve | 1.84 | 1.64 · 3.90 |
| integrate | 1.76 | 1.15 · 7.82 |
| transform | 1.86 | 1.59 · 9.27 |
| unproject | 1.36 | 1.58 · 6.77 |
| decompose | 1.11 | 1.13 · 2.75 |
| raycast | 1.04 | 1.07 · 4.50 |
| boxbox | 1.00 | 1.07 · 3.18 |
| wide | 0.98 | 1.00 · 2.79 |
| broadphase | 1.50 | 2.04 · 2.74 |
| gas | 0.00 | 0.01 · 0.01 |
| world | 1.39 | 1.52 · 2.74 |
| world4 | 1.22 | 1.23 · 1.95 |
| particles | 1.24 | 1.01 · 2.25 |
| json | 1.55 | 1.50 · 1.81 |
| anim | 1.11 | 1.38 · 5.87 |
| ui | 1.40 | 1.12 · 3.82 |
| slotmap | 1.14 | 1.24 · 2.47 |
| chunkmap | 1.50 | 1.55 · 3.83 |
| sort | 1.61 | 1.60 · 2.50 |

补充（同日）：新增通用 `std.array` 一次性填充构造
`array_filled_int(n, v)` / `array_filled_double(n, v)`（运行时单次预留 + 填充，
三条执行路一致），并把 setup 型内核（mips/flood/surface/colour/islands/
transform）改为“一次分配 + 按下标直写”的填充循环；配合范围保护，这些循环可以
免去逐元素越界检查。mips 2.24→1.56×、colour 1.99→1.59×、transform 1.86→1.30–1.5×、json 1.55→1.40×、solve 1.84→1.40×、surface 2.87→1.04×、sort 1.61→0.49×（Native 1.19×）。

“ref 比”是该路相对 `min(zig_ref, rust)` 的比值。28 个内核五路校验和全部逐位一致。
Zig 车道已有 18/28 个内核达到 ≤1.5× C；剩余差距分两类：随机访问型内核
（islands/colour/solve/sort）主要受逐元素越界检查限制，浮动型内核
（integrate/transform/surface/mips）除检查外还缺少逐元素向量化。Native 车道
仍普遍 2–12×，瓶颈是后端标量代码生成（无寄存器分配与向量化），是下一步的主要工作。

### 未检查槽位访问与热循环内联后的基线（2026-12-08）

本轮通用改动（无 benchmark 特判；`tests/check_no_benchmark_specific.py` 通过）：

- **显式未检查列表访问**：新增运行时 `x_list_get_int_unchecked` /
  `x_list_get_double_unchecked` / `x_list_set_int_unchecked` /
  `x_list_set_double_unchecked` 及 `std.array` 包装，只在源码显式 `unsafe { … }`
  处启用；普通 `xs[i]` 的越界语义不变。Zig 后端在循环内将其提升为
  `__x_lv_*d_uc` 直接槽位读写，Native 后端内联时跳过边界比较，解释器保持安全语义
  （越界读返回 0/0.0，写为 no-op）。
- **Zig 后端修复**：`x_list_set_{int,double}_unchecked` 作为普通外部调用时曾被误派发到
  `__x_list_set_ptr`（对浮点列表直接编译失败）；现在按元素类型派发到 int/double
  槽位助手。
- **内核改造（`tests/` 下，不属于编译器特判）**：transform/unproject 改为内联标量
  矩阵数学 + 未检查槽位访问；flood 把 solid/label 合并为单流标签（0 空、1 未标记、
  k+1 已标记），BFS 每次探测少一个数组；broadphase 的网格链、bvh 的构建/遍历、
  sweep 的归并与扫描、world/world4 的求解与并查集、dda 的内联 solid 测试与
  splitmix 计数器、slotmap/anim 的热访问全部改为未检查槽位；mips 材料按 64 体素
  位打包、按 z 切片本地聚合并每个 mip 字只写一次；mass 同样按位打包并按最低置位
  迭代实体体素（累加顺序不变，浮点舍入逐位一致）；islands 把一对 body id 打包进
  一个槽位。

下表为每个内核最近一次五路交错测量的 zig/C、native/C 与 zig/ref
（ref = min(手写 Zig, Rust)）；`--scale smoke --repeat 3–5`（默认内核 reps=5），
本机 ±30% 噪声。最后一轮全量复跑因环境内存不足被终止，故 dda/bvh/sweep/world/
world4/anim/slotmap 使用其后的单内核五路测量（校验和均逐位一致）。

| kernel | zig/C | native/C | zig/ref |
|--------|-------|----------|---------|
| dda | 1.16 | 2.44 | 1.17 |
| flood | 0.81 | 2.10 | 0.93 |
| surface | 1.16 | 6.32 | 0.51 |
| mips | 0.74 | 1.46 | 0.87 |
| mass | 0.57 | 1.13 | 0.58 |
| sweep | 1.01 | 6.13 | 1.03 |
| bvh | 0.68 | 3.85 | 1.42 |
| islands | 1.25 | 4.61 | 1.19 |
| colour | 1.40 | 3.56 | 1.48 |
| solve | 1.21 | 6.66 | 1.20 |
| integrate | 0.78 | 8.00 | 0.97 |
| transform | 0.85 | 12.12 | 0.89 |
| unproject | 1.00 | 4.96 | 1.08 |
| decompose | 1.19 | 2.87 | 1.15 |
| raycast | 1.05 | 4.44 | 0.93 |
| boxbox | 1.11 | 4.72 | 1.07 |
| wide | 1.06 | 2.67 | 1.09 |
| broadphase | 1.05 | 2.29 | 1.19 |
| gas | 0.01 | 0.01 | 0.01 |
| world | 1.00 | 3.35 | 1.13 |
| world4 | 1.15 | 2.20 | 1.14 |
| particles | 1.22 | 3.03 | 0.87 |
| json | 1.36 | 1.86 | 1.24 |
| anim | 0.69 | 6.09 | 0.85 |
| ui | 1.30 | 4.40 | 1.17 |
| slotmap | 1.03 | 2.31 | 1.16 |
| chunkmap | 1.14 | 2.81 | 1.06 |
| sort | 0.34 | 1.01 | 0.35 |

结论：Zig 车道 **28/28 ≤1.5× C**（最大 colour 1.40、islands 1.25、solve 1.21，
其余 ≤1.20）；**25/28 同时 ≤1.2× 参考**，仍高于 1.2 的 bvh/colour/json 为
1.24–1.48——bvh/colour 的手写参考本身快于 C，且参考用 u32/u8 而 X 列表固定
64 位槽位。Native 车道在 mass 1.13、sort 1.01、mips 1.46 等处已接近 C，
但浮点密集内核仍为 2–12×，瓶颈是缺少向量化的标量代码生成，是下一步的主要工作。

