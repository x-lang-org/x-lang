# X 编译器目标架构 2026（XCA2）

**自研查询驱动 · 分层方言 · Perceus 原生**

| 项 | 值 |
|---|---|
| 文档版本 | 1.0（设计提案） |
| 日期 | 2026-12-08 |
| 状态 | 待评审；本文只做设计与迁移规划，不含代码改动 |
| 基线 | 2026-12-08 工作树（含未提交的 LIR `const_fold`/`forward` 与 Native 优化改动） |
| 宪法 | [DESIGN_GOALS.md](../../DESIGN_GOALS.md) 优先于本文；冲突时以宪法为准 |
| 配套 | [TIOBE_COMPILER_ANALYSIS_2026.md](./TIOBE_COMPILER_ANALYSIS_2026.md)、[README.md](./README.md) |
| 现状依据 | [docs/ARCHITECTURE_REVIEW.md](../ARCHITECTURE_REVIEW.md)（2026-12），本文逐项复核并标注采纳/推翻 |

---

## 目录

- [第 1 章 结论摘要](#第-1-章-结论摘要)
- [第 2 章 研究方法与范围](#第-2-章-研究方法与范围)
- [第 3 章 TIOBE Top 100 的架构结论](#第-3-章-tiobe-top-100-的架构结论)
- [第 4 章 X 编译器现状评估](#第-4-章-x-编译器现状评估)
- [第 5 章 目标架构 XCA2](#第-5-章-目标架构-xca2)
- [第 6 章 关键设计决策（ADR）](#第-6-章-关键设计决策adr)
- [第 7 章 目标 crate 结构与依赖图](#第-7-章-目标-crate-结构与依赖图)
- [第 8 章 迁移路线 M0–M6](#第-8-章-迁移路线-m0m6)
- [第 9 章 风险与缓解](#第-9-章-风险与缓解)
- [第 10 章 测试、基准与验证策略](#第-10-章-测试基准与验证策略)
- [附录 A：现状断言索引](#附录-a现状断言索引)
- [附录 B：与 ARCHITECTURE_REVIEW 的逐项关系](#附录-b与-architecture_review-的逐项关系)
- [附录 C：术语与缩写](#附录-c术语与缩写)

---

## 第 1 章 结论摘要

**一句话结论**：X 需要的不是给现有流水线再补几个优化，而是把“能跑通的原型”升级为“可增量、可验证、可扩展的编译器架构”。XCA2 以**查询驱动**为骨架，以**无损语法树 → 完整 FIR → SSA MIR → 方言化 XIR**为数据主干，以**共享 ABI + Perceus 运行时**为语义底座，把现有 10+ 个后端从“各自翻译结构化 C 树”改为“消费带类型的低层 IR 并只做合法化与发射”。

### 1.1 十条核心判断

1. **当前流水线是成功的原型，但债务是结构性的。** lex → parse → typecheck → HIR → MIR → LIR → 后端可端到端工作；问题不在某个 pass 缺失，而在 IR 不承载必要信息（类型、span、所有权、效果），导致上游的正确性无法被下游复用。
2. **Perceus 必须从 HIR 分析搬到 SSA MIR 执行。** 现状分析跑在 HIR 上、控制流是单块、只产出 `Dup`、`Drop` 只出现在测试与未被调用的插入函数里；运行时的 `retain/release` 是 no-op，分配器是永不释放的 arena。这不是“差一个优化”，而是内存契约尚未建立。
3. **类型信息必须只计算一次。** HIR 没有 span、trait/effect/newtype 在 HIR→MIR 被擦除、MIR 用 `infer_expr_type`/`type_of` 重推类型，三套类型系统手工转换。XCA2 的 FIR 是唯一类型权威，MIR/XIR 只消费它。
4. **SSA + phi 是后端质量的分水岭。** 没有 SSA 就没有全局寄存器分配、mem2reg、SCCP、LICM、CSE；Native 现在最多提升 5 个 GPR 的做法不是寄存器分配，而是局部缓存。
5. **LIR 不是编译器 IR。** 它是结构化 C 树：无表达式类型、无 def-use、临时量靠 `tN`/`argN` 名字识别、运行时函数靠字符串匹配、控制流靠后支配子启发式恢复。后端无法在它上面做可靠优化，也无法共享语义。
6. **后端契约必须能力化。** 现在只有一个 `generate_from_lir`，没有 capabilities/legalize/link/runtime/target 钩子；后端选择是 CLI 里的巨型 `match`，运行时被各后端 `include_str!` 重复嵌入，16 字节值布局在 C/Zig/Native 三处重复。语义漂移已经发生（Java 字符串比较 bug）。
7. **运行时语义必须有唯一权威。** `xrt.c`/`x-abi` 定义值表示、堆对象头、RC、列表、字符串、panic、效果、并发；所有后端只翻译，不重新定义。
8. **循环引用需要语言级答案。** X 允许任意环；引用堆提供**可选的 Bacon–Rajan 增量循环收集器**（非移动、非 STW，默认关闭），值类型与无环路径零开销。这与 `DESIGN_GOALS §3` 的“无 GC”存在张力，本文单列规范澄清建议（§4.10），不代改宪法。
9. **效果系统用 evidence passing 落地。** `requires`/`needs`/`given` 在 FIR 显式化为证据参数与 handler 字典；默认 one-shot continuation，multi-shot 显式标注并采用 CPS/栈复制。效果不能像现在这样在 HIR→MIR 被擦除。
10. **增量与 AI 友好是同一件事。** 查询引擎让 CLI/LSP/测试共享缓存；FIR 的“完整冗余”可序列化为 `.xif`，既服务独立编译，也服务 `x precompile` 的机器可读输出（`DESIGN_GOALS §18`）。

### 1.2 架构总图

```mermaid
flowchart TB
  S["源文件 .x"] --> SY["X-Syntax<br/>无损 CST + 错误恢复"]
  SY --> HIR["X-Semantic<br/>HIR 名字解析"]
  HIR --> TI["类型 / 效果推断<br/>合一 + 约束"]
  TI --> FIR["FIR<br/>完整冗余 + 决策树 + 证据"]
  FIR --> XIF[".xif 接口文件<br/>签名 / 效果 / borrow / 实例"]
  FIR --> MIR["X-MIR<br/>SSA CFG + Place"]
  MIR --> PER["Perceus 六步<br/>borrow / dup / drop / reuse"]
  PER --> OPT["优化管 + 验证器<br/>SCCP / inline / DCE / 单态化"]
  OPT --> XIR["XIR 方言<br/>core / mir / rc / effect / abi / target"]
  XIR --> LEG["目标合法化<br/>结构化 / 指令选择"]
  LEG --> T1A["Tier1 Native"]
  LEG --> T1B["Tier1 Zig"]
  LEG --> T1C["Tier1 LLVM-text"]
  LEG --> T2["Tier2 C / JS / JVM / .NET / ..."]
  T1A --> RT["xrt.c + x-abi<br/>堆头 RC + 可选循环收集器"]
  T1B --> RT
  T1C --> RT
  T2 --> RT
  Q["X-Query<br/>查询 / 缓存 / 取消 / 并行"] -.-> SY
  Q -.-> TI
  Q -.-> MIR
  Q -.-> OPT
```

### 1.3 非目标（明确不做）

| 非目标 | 说明 |
|---|---|
| 默认 GC / 移动 GC / stop-the-world GC | 仅保留可选的、非移动、非 STW 的循环收集器；见 ADR-006 与 §4.10 |
| Rust 式用户可见借用检查 | 借用推断是编译器内部优化与验证，不要求用户写生命周期 |
| 依赖类型、线性类型 | 效果 one-shot 是运行时约束，不进入类型层 |
| 首版 JIT | 解释器 + AOT 足够；查询/IR 为未来 JIT 留接口，但 M0–M6 不实现 |
| Self-hosting | 不要求用 X 重写编译器 |
| libLLVM / MLIR / Salsa / rowan / Cranelift 依赖 | 全部自研；LLVM 后端继续发射文本 IR |
| 100 种语言全覆盖 | TIOBE 分析是设计输入，不是实现承诺；Tier1 优先 |
| 本任务内修改编译器代码 | 本文与配套文档只做设计；代码迁移从 M0 开始另行排期 |

---

## 第 2 章 研究方法与范围

### 2.1 TIOBE 数据的角色

- 数据：TIOBE Index for December 2026，抓取于 2026-12-08；排名 1–50 有份额，51–100 按字母序列出。
- TIOBE 是**搜索热度**指标，不是编译器质量排名。本文用它回答“世界上有哪些主流实现路径”，而不是“哪种语言更好”。
- 分析单位是**编译器实现**：同一语言可有多个实现（C 有 GCC/Clang/MSVC），同一实现可服务多语言（Roslyn 服务 C#/VB.NET/F#）。

### 2.2 证据等级与覆盖

| 等级 | 含义 |
|---|---|
| S | 有公开源码，本文引用其关键源码路径/IR 名称 |
| D | 有官方架构文档/论文，未逐行读源码 |
| B | 只能从产物/行为观察推断 |
| C | 闭源且无公开架构资料，只做家族归类 |

Top 100 中大量语言闭源（MATLAB、SAS、LabVIEW、ABAP、MQL5、X++ 等）或共享前端（PL/SQL、T-SQL、VB6、Wolfram）。**源码级分析覆盖约 40 个开源代表；其余按家族归类**。附录 A 对 100 种语言逐行标注证据等级，不把推断写成事实。

### 2.3 现状基线

- 基线是 **2026-12-08 工作树**，包含未提交改动：`compiler/x-codegen-native/src/{encoding.rs,list_view.rs,machine/x86_64.rs}`、`compiler/x-lir/src/{forward.rs,lib.rs,const_fold.rs}`、`tools/x-cli/src/pipeline.rs`。
- 因此本文引用的行号是**当时的锚点**，不是永久契约；迁移后应以符号名（函数/结构体）为准。
- 性能数字（Native 2–12× C、Zig 28/28 体素内核 ≤1.5× C）来自 `ARCHITECTURE_REVIEW.md` 的实测记录，本文不重复测量，只作为门禁基线。

### 2.4 本文与配套文档的分工

| 文档 | 内容 |
|---|---|
| 本文 | 第 4–10 章：现状、目标架构、ADR、crate、路线、风险、验证 |
| `TIOBE_COMPILER_ANALYSIS_2026.md` | 第 3 章展开：10 大实现家族、2026 趋势、附录 A/B/C |
| `README.md` | 阅读顺序与文档权威关系 |

---

## 第 3 章 TIOBE Top 100 的架构结论

完整分析见 [TIOBE_COMPILER_ANALYSIS_2026.md](./TIOBE_COMPILER_ANALYSIS_2026.md)。本节只给主文档需要的结论。

### 3.1 十个实现家族与对 X 的最高杠杆借鉴

| 家族 | 代表 | 关键机制 | 对 X 的最高杠杆借鉴 |
|---|---|---|---|
| 1. 静态 + SSA + LLVM/机器码 | Clang/GCC、rustc、Swift、Zig、Julia | SSA/phi、pass pipeline、target 描述、DWARF | MIR 必须 SSA；`x-abi` 共享布局/调用约定 |
| 2. 托管字节码 + 分层 JIT | JVM/HotSpot、Roslyn/RyuJIT、Kotlin/JVM | 字节码 ABI、分层、去优化、独立编译 | `.xif` 接口文件；debug/release 两档共享 FIR |
| 3. 动态解释器 + 特化/JIT | CPython、V8、JSC、LuaJIT、Ruby | 特化、inline cache、形状、解释器作 oracle | 解释器做差分 oracle；类型化容器去检查 |
| 4. 查询驱动/增量/IDE | rustc query、rust-analyzer、Roslyn、K2、tsgo | 查询图、红绿树、错误恢复、取消 | X-Query + X-Syntax 是整个架构的地基 |
| 5. 多层 IR/方言 | LLVM/MLIR、SIL、GHC Core/STG/Cmm、HIR/THIR/MIR | 每层少而不变量、渐进 lowering、legality | FIR/MIR/XIR 分层 + 每层验证器 |
| 6. 函数式/效果/类型类 | GHC、OCaml、Koka、SBCL、BEAM | 字典传递、模式匹配决策树、尾调用、evidence | 效果 evidence passing；字典为语义、单态化为优化 |
| 7. RC/所有权 | Swift ARC、Rust、Koka Perceus、Nim ARC/ORC、PHP | borrow/reuse/drop specialization、循环收集 | 堆头 RC + Perceus 六步 + 可选 Bacon–Rajan |
| 8. 源到源/多目标 | TypeScript、Nim、Dart、Solidity、Simulink | 共享 shim、source map、结构化控制流 | Tier2 共享 `x-codegen-source`；relooper/状态机 |
| 9. VM/并发运行时 | BEAM、JVM、CLR、Dart VM、Wasm | 进程隔离、验证器、调度、快照 | 任务池/channel/actor；线程本地非原子 RC |
| 10. 专用/声明式 | SQL、CLIPS、LabVIEW、PLC、XQuery | 优化器为中心、RETE、领域 IR/验证器 | 模式匹配决策树；领域方言只守自己的不变量 |

### 3.2 2026 年的十个趋势

1. 编译阶段查询化、增量成为标配。
2. 多层 IR 各守少量不变量。
3. 渐进式 lowering + legality 取代“每个后端复制语义”。
4. 分层执行（解释器 → 基线 → 优化）仍是动态语言主流；静态语言用 debug/release + 增量。
5. 效果系统从论文走向生产（Koka、OCaml 5、Kotlin 协程）。
6. 非 GC 内存管理成熟（Rust/Swift/Koka/Nim）。
7. 接口文件与独立编译（TASTy、.cmi/.cmx、.hi、Go export data）。
8. 编译器即库/API，LSP/fmt/doc 共享同一引擎。
9. AI 友好 IR：结构化、可序列化、稳定 ID。
10. 编译速度成为一等指标。

### 3.3 对 X 的取舍

- **采纳**：查询、无损 CST、多层 IR、SSA、方言 legality、能力化后端、接口文件、evidence passing、Perceus、堆头 RC、可选循环收集。
- **不采纳**：托管运行时的 GC/类加载、动态语言的 inline cache、JIT 分层、依赖类型、用户可见生命周期。
- **差异化**：X 是少数同时具备“静态类型 + HM 推断 + 效果系统 + Perceus + 多后端”的语言；XCA2 的目标是让这些特性在 IR 层真正相遇，而不是在语法层并列、在实现层互相擦除。

---

## 第 4 章 X 编译器现状评估

> 本章每条断言都尽量给出 `file:line` 锚点；符号名比行号更稳定。基线见 §2.3。

### 4.1 流水线与 IR 形状

| 阶段 | 现状 | 证据 |
|---|---|---|
| 词法/语法 | `logos` 词法 + 手写/`lalrpop` 解析，产出 AST；无无损 CST、无错误恢复树 | `compiler/x-lexer`、`compiler/x-parser` |
| 类型检查 | 独立 `x-typechecker`，产出类型环境；HIR→typechecker 存在反向依赖 | `compiler/x-typechecker/src/lib.rs` |
| HIR | 名字解析/去糖后的树；节点无 `Span` 字段 | `compiler/x-hir/src/lib.rs:357`（`HirExpression`） |
| MIR | CFG 基本块 + 可变局部变量 + 三地址指令；无 SSA/phi | `compiler/x-mir/src/mir.rs:52`（`MirFunction`）、`:84`（`MirBasicBlock`） |
| Perceus | 分析跑在 **HIR** 上；控制流单块；只产 `Dup`；`Drop` 仅在测试/未调用函数 | `compiler/x-mir/src/perceus.rs:794`、`:928`、`:1106` |
| LIR | 结构化 C 树（`Program/Declaration/Function/Block/Statement/Expression`），不是指令流 | `compiler/x-lir/src/lib.rs:30`、`:36`、`:67`、`:314`、`:439` |
| 后端 | 10+ 个 `x-codegen-*`；契约只有 `generate_from_lir` | `compiler/x-codegen/src/lib.rs:72-81` |
| 运行时 | `xrt.c` + `xrt.h`；16 字节 `XValue`；arena 分配；RC 为 no-op | `library/runtime/xrt.h:31`、`xrt.c:1696-1697` |

### 4.2 MIR：有 CFG，但没有 SSA

MIR 的数据结构是：

- `MirFunction { name, type_params, parameters, return_type, blocks, locals, name_to_local, is_extern }`；
- `MirBasicBlock { id, instructions, terminator }`；
- `MirInstruction` 包含 `Assign/BinaryOp/Call/FieldAccess/Alloc/Dup/Drop/Reuse` 等；
- `MirOperand::{Local, Constant, Param, Global}`。

问题不在“有没有基本块”，而在：

1. **没有 phi**：控制流汇合点的值合并没有 SSA 表示，优化无法做全局数据流。
2. **局部变量可变**：`Assign` 到同名 local，def-use 需要额外的到达定值分析。
3. **没有 Place/Projection**：字段/索引/解引用没有统一抽象，别名与借用分析无处落脚。
4. **类型在 MIR 被重推**：`infer_expr_type`（`compiler/x-mir/src/lower.rs:3670`）与 `type_of`（`:3244`）在 MIR 层重新推断 HIR 已经知道的类型；HIR 的 trait/effect/impl/newtype 在 `lower.rs:652-660` 被直接跳过。
5. **`Dup/Drop/Reuse` 是“有指令、无生成”**：MIR 枚举里存在，但 HIR→MIR lower 不发射；Perceus 的插入函数 `insert_perceus_memory_ops`（`perceus.rs:1106`）没有调用方。

结论：MIR 目前是“带基本块的三地址 IR”，不是可做 SSA 优化的编译器 IR。ADR-004 决定重写为 SSA。

### 4.3 Perceus：分析存在，执行缺席

逐条核对：

| 断言 | 证据 |
|---|---|
| 分析入口在 HIR，不在 MIR | `compiler/x-mir/src/perceus.rs` 的 `analyze_hir`；`x-mir/CLAUDE.md` 明确“Perceus 分析既可填充 HIR 的 `perceus_info`” |
| 控制流分析返回单块、空边 | `build_control_flow`（`perceus.rs:928`）签名为 `fn build_control_flow(&self, _block: &x_hir::HirBlock)`，实现不遍历分支 |
| 只产 `Dup` | `perceus.rs:794` 是唯一的 `memory_ops.push(MemoryOp::Dup {...})` |
| `Drop` 只在测试与未调用函数 | `perceus.rs:1299` 在 `#[test]` 内；`:1150/:1161` 在 `insert_perceus_memory_ops` 内，而该函数无调用方（全仓库仅定义处命中） |
| 运行时 RC 是 no-op | `xrt.c:1696` `x_perceus_retain`、`:1697` `x_perceus_release` 均为空实现 |
| 分配器不释放 | `xrt.c` 的 arena `x_xalloc`/chunk 逻辑；Zig/Native 的 `arena_alloc` pass 也默认走 bump arena |

这带来三个后果：

1. **语义后果**：任何依赖“值生命周期”的优化（reuse、drop specialization、RC elision）都无法验证；内存只会增长。
2. **架构后果**：Perceus 的 borrow inference 需要跨函数签名，而签名在 MIR/LIR 已被擦除；继续在 HIR 上做，永远无法与后端共享。
3. **测试后果**：Perceus 测试是占位打印（`ARCHITECTURE_REVIEW.md` R6），没有“无环程序零泄漏”的断言。

ADR-005/006 与 M4 专门解决这一点。

### 4.4 LIR：结构化 C 树，不是低层 IR

`x-lir` 的根类型是 `Program { declarations: Vec<Declaration> }`，`Declaration` 包括 `Function/Global/Struct/Class/Enum/TypeAlias/Newtype/Trait/Effect/Impl/ExternFunction`；`Function { body: Block }`；`Statement`/`Expression` 是树。它有三个结构性问题：

1. **控制流是“恢复”出来的**：MIR CFG 经 `structure_mir_blocks`（`compiler/x-lir/src/lower.rs:367`）用后支配子/共享出口启发式恢复成 `while/if/switch`；`Goto/Label` 在 lower 中从不发射（全文件无 `Statement::Goto`/`Statement::Label` 命中）。不可归约区域没有可靠回退（注释说“falling back to Label/Goto”，但实现没有发射）。
2. **临时量靠名字识别**：`local_name(id) = "t{id}"`、`param_name(index) = "arg{index}"`（`lower.rs:1216-1222`）；pass 和后端靠变量名判断临时性、单次使用、列表证明。这是 stringly-typed IR（用字符串充当类型/标识），无法做可靠的数据流。
3. **没有类型/def-use**：`Expression` 不携带类型；后端只能靠 `infer_expr_type` 或上下文猜；运行时函数靠字符串匹配（无 `Intrinsic` 枚举）。

结论：LIR 适合“快速把程序翻译成 C 风格源码”，不适合作为多后端共享的优化 IR。ADR-008 决定用 XIR 取代它。

### 4.5 后端与运行时：复制导致漂移

| 问题 | 证据/表现 |
|---|---|
| 后端契约过窄 | `CodeGenerator` 只有 `new` + `generate_from_lir`（`compiler/x-codegen/src/lib.rs:72-81`）；无 capabilities/legalize/link/runtime/target |
| 后端选择硬编码 | `tools/x-cli/src/commands/compile.rs:168` 起是巨型 `match parsed_target`；pipeline 选项在 `:153-165` 用 `matches!(Target::Native \| Target::Zig)` 硬编码 |
| 运行时重复嵌入 | `xrt.c` 被 CLI 与 Zig 后端用 `include_str!` 各自嵌入；Native 又单独依赖 `xrt.c/.h` |
| 布局常量三处重复 | 16 字节 `XValue`/`XList` 偏移在 C（`xrt.h`）、Zig preamble、Native 机器码（`list_view.rs` 的 kind 1–4）各一份 |
| 语义漂移已发生 | `ARCHITECTURE_REVIEW.md` R4：Java 后端的字符串比较 bug |
| 未支持表达式静默错误 | Native `gen_expr` 的兜底 `_ => { log::debug!; xor rax, rax; Ok(()) }`（`x86_64.rs:4045-4048`）——未知表达式生成 0 而不是报错 |
| AVX 按宿主 CPU 决定 | `host_has_avx()`（`x86_64.rs:5371`）在编译期读取宿主能力；交叉编译可能生成目标不支持的指令 |
| 寄存器分配不是全局的 | `plan_promotion`（`x86_64.rs:9272`）按 use count 提升至多 5 个 callee-saved GPR；无 liveness/interference/classical alloc |

结论：后端层需要“共享 ABI + 能力声明 + 合法化 + 一致性套件”；否则后端越多，语义越不可控（ADR-009）。

### 4.6 类型检查器：`Dynamic` 是万能通行证

`types_equal`（`compiler/x-typechecker/src/lib.rs:6778`）中：

```rust
(Type::Dynamic, _) | (_, Type::Dynamic) => true,
```

（`:6800`）以及 `Type::Var(_) => true` 的宽松分支，使 `Dynamic` 与任意类型“相等”。这不是一个局部 bug，而是**类型系统尚未完成合一**的表现：

- 没有 union-find/occur-check，类型变量靠布尔通配；
- “可赋值（assignable）”与“语义等价（semantically equal）”没有分离；
- trait 约束、效果行、newtype 没有进入统一约束求解。

后果是误编译与误报并存：该拒绝的程序通过，该通过的程序可能因其他保守规则被拒。ADR 与 M3 要求：合一 + 双向检查 + 约束求解；`Dynamic` 只与 `Dynamic` 可赋值（显式 `as` 除外）。

### 4.7 工具链与测试

| 项 | 现状 |
|---|---|
| CLI | `run/check/compile/build/format/package/repl` 存在；但 `run`/`check`/`build`/`compile` 是四种不同流水线形状（大栈包装、pass 选项不同） |
| `--emit` | 与真实编译使用不同的 pass 选项；`--emit lir` 看不到真实优化后的 LIR，需 `X_DUMP_LIR=1` |
| LSP | 存在 `tools/x-lsp`，但没有查询引擎/无损 CST，增量能力有限 |
| 格式化 | `x format` 基于 AST/CST 能力不足，注释/trivia 保留不完整 |
| 测试规模 | 约 344 个集成 TOML、631 个单元测试（`ARCHITECTURE_REVIEW.md`） |
| 测试质量 | 后端执行仅覆盖 native/zig/wasm；IR 断言多为浅层子串；Perceus 测试是占位打印 |
| 基准 | `tests/benchmarks_*`、`bench.py --enforce`；Zig 28/28 体素 ≤1.5× C，Native 2–12× C |

结论：测试不是“数量不足”，而是**缺少语义 oracle 与 IR 验证器**；第 10 章给出差分执行、RC/泄漏断言、每 pass 验证与基准门禁。

### 4.8 对 ARCHITECTURE_REVIEW R1–R7 / P0–P2 的表态

| 项 | 表态 | 理由与落点 |
|---|---|---|
| **R1 容器类型擦除** | **采纳并扩展** | XIR 引入一等 `List<T>`/`Array<T>`，共享布局与 ABI；不再逐后端 `match` 容器类型。M5 / ADR-009 |
| **R2 Perceus 未接线** | **采纳目标，推翻布局方案** | 同意“必须执行 Perceus”；不同意 24 字节 `XValue`。改为 16 字节值 + 堆头 RC（ADR-005），避免跨后端值布局大改 |
| **R3 Windows ARM64 未实现** | **延后至 M6** | 不在 x86_64 后端上加分支；独立 AArch64 后端（Linux 已有 `aarch64.rs`），Windows ARM64 在 M6 评估 |
| **R4 后端语义漂移** | **采纳** | `x-abi` 单一权威 + 跨后端一致性套件；所有 Tier1/Tier2 后端跑同一组语义测试。M5 / ADR-009 |
| **R5 `Dynamic ≈ any`** | **采纳** | 合一 + 可赋值/语义等价分离；`Dynamic` 仅与 `Dynamic` 可赋值。M3 |
| **R6 测试盲区** | **采纳** | 差分执行（解释器 vs Tier1）、IR 验证器、RC/泄漏断言、基准门禁。第 10 章 |
| **R7 悬空容器指针** | **采纳** | 所有权/借用契约进入 MIR；容器视图的生命周期由 borrow 检查保证。M4 |
| **P0–P2 路线** | **采纳为输入，重新排期为 M0–M6** | P0 的“先修正确性”进入 M0/M4；P1 的“IR 重构”进入 M3/M4/M5；P2 的“性能/工具”进入 M6 |
| **P1.2 否决 LIR `List(T)`** | **推翻** | 当时 LIR 没有类型系统，`List(T)` 无法落地；XIR 有一等类型与共享 ABI，重开该方案（ADR-009） |

### 4.9 与 DESIGN_GOALS 18 条原则的差距矩阵

| # | 原则 | 现状 | 判定 | 架构落点 |
|---|---|---|---|---|
| 1 | 通用性 | 多范式语法齐全；后端/标准库覆盖不均 | 部分 | M5/M6 |
| 2 | 类型安全 | 无合一；`Dynamic` 通配；trait/effect 擦除 | **未满足** | M3 |
| 3 | 内存安全（Perceus，无 GC/无泄漏） | Perceus 未执行；arena 不释放；RC no-op | **未满足** | M4/ADR-005/006；§4.10 澄清 |
| 4 | 多范式 | FP/过程式可用；OOP 的 trait/impl/vtable 在 MIR 被擦除 | 部分 | M3/M4 |
| 5 | 参考语言 | 设计已参考；实现成熟度落后 | 部分 | 全路线 |
| 6 | HM 推断 | 无 union-find/occur-check；`Type::Var` 通配 | **未满足** | M3 |
| 7 | 默认不可变、值/引用区分 | 语法有 `let`/`let mutable`；MIR 是可变量，无借用/所有权 | 部分 | M4 |
| 8 | 多种并发（goroutine/Actor/async） | 运行时任务池存在；channel/actor/async 未端到端 | 部分 | M4/M6 |
| 9 | 工具链对标 Cargo | CLI 有；LSP/formatter/package/增量弱 | 部分 | M1/M2/M6 |
| 10 | 效果系统 | 语法/类型有；HIR→MIR 擦除；无 evidence | **未满足** | M3/M4 |
| 11 | C FFI | `extern` 存在；ABI/调用约定分散 | 部分 | M5/`x-abi` |
| 12 | 完整标准库 | Option/Result 等最小集；运行时重复 | 部分 | M5/M6 |
| 13 | 多后端 | 10+ 后端；语义漂移；无共享 ABI | 部分 | M5/ADR-009 |
| 14 | 无异常（Optional/Result/?） | 语言层有；Native 对 `Try` 未实现 | 部分 | M5 |
| 15 | 关键字全称 | 满足 | 满足 | — |
| 16 | 可读性第一 | 语言层满足；编译器 IR 可读性差（`tN`、无验证器） | 部分 | 全路线 |
| 17 | 不用奇怪符号 | 满足 | 满足 | — |
| 18 | AI 友好与预编译补全 | 预编译补全未实现；IR 不可序列化；无 JSON 诊断 | **未满足** | M3/M6 |

### 4.10 `DESIGN_GOALS §3` 的张力与规范澄清建议

宪法原文（§3）：

> X 采用与 Koka 相同的 Perceus 算法实现内存管理：编译时引用计数……**无垃圾回收器（No GC）**：无 stop-the-world 停顿，延迟确定……无手动管理……无泄漏。

XCA2 的选择是：**允许任意环；引用堆提供可选的 Bacon–Rajan 增量循环收集器（非移动、非 STW，默认关闭）**。这与“无 GC”的字面表述存在张力，必须显式记录，不能静默绕过。

**建议的澄清措辞**（需用户确认后才可修改宪法文件；本文不代改）：

> X 默认不提供自动垃圾回收：内存由 Perceus 编译期引用计数管理，值类型与无环引用路径零回收开销。对于可能形成环的引用对象，运行时提供一个**可选的、非移动、非 stop-the-world 的增量循环收集器**（Bacon–Rajan），默认关闭；启用时只回收不可达的环，不改变对象地址，不暂停整个程序。启用条件与暂停时间目标由运行时配置与测试门禁定义。因此“无 GC”精确化为“默认无自动回收；环形引用可选非移动循环回收”。

配套约束（ADR-006）：

- 默认构建不链接收集器代码路径（或仅保留空钩子），无环程序不付代价。
- 启用方式：`X_CYCLE_COLLECTOR=1` 或项目配置；可按模块/类型选择候选对象。
- 暂停目标：单次增量切片 p99 < 1 ms；不保证硬实时，但不得出现全堆 STW。
- 正确性：保守标记（线程栈、全局、channel、effect handler 栈均为根）；收集前必须确认对象不可达；drop 函数可能执行用户代码，必须在安全点延迟。
- 测试：环形分配基准的 RSS 有界；关闭收集器时泄漏可复现（作为对照）；开启时无 use-after-free（ASan/Valgrind）。

### 4.11 文档债清理

| 文档 | 处置 |
|---|---|
| `docs/src/compiler-architecture.md` | 旧 PIR/XIR/x-jit 设想与现状不符；标注 **historical/aspirational**，不删除（保留设计史） |
| `COMPILER_ARCHITECTURE_RESEARCH.md` | 旧 GitHub Top-20 调研；作为本文的先行材料保留，结论以本文为准 |
| `docs/ARCHITECTURE_REVIEW.md` | 现状事实基线；不编辑；本文附录 B 逐项标注采纳/延后/推翻 |
| `compiler/*/CLAUDE.md` | 各 crate 的操作说明；迁移后随代码更新，不在本次改动 |

---

## 第 5 章 目标架构 XCA2

### 5.0 八条总原则

后续所有 ADR 与实现决策都以这八条为裁决依据：

1. **语义单一权威**：值表示、布局、调用约定、RC、panic、效果、并发只由 `x-abi` + `xrt.c` 定义；后端不重新定义语义。
2. **一切阶段可查询/可缓存/可并行**：parse/resolve/infer/lower/optimize/codegen 都是查询；CLI/LSP/测试共用同一 Session。
3. **每个 IR 有可执行验证器**：SSA、类型、RC 平衡、借用线性、方言 legality 都可机器检查；验证失败是编译器 bug，不是用户错误。
4. **后端只做合法化与发射**：优化在共享 IR 层完成；后端不实现语言语义，只实现目标约束。
5. **诊断是数据**：错误码、span、label、suggestion、JSON 序列化；不是字符串拼接。
6. **全链路 source map**：从 CST 到机器码/DWARF，任何 IR 节点都能回答“来自哪一行”。
7. **机器可读优先**：稳定 ID、确定性打印、可序列化 FIR/`.xif`；服务工具与 AI（§18）。
8. **无隐藏运行时语义**：每个运行时调用都在 XIR 中有显式 op/`Intrinsic`，不靠字符串匹配或后端约定。

### 5.1 X-Base：基础层

**职责**：提供所有 crate 共享的标识、span、诊断、哈希与序列化原语；不依赖任何其他 X crate。

#### 5.1.1 关键数据结构

```rust
pub struct FileId(pub u32);
pub struct TextSize(pub u32);          // 字节偏移；文件 < 4 GiB
pub struct Span { pub file: FileId, pub start: TextSize, pub end: TextSize }

pub struct CrateId(pub u32);           // 本地 crate 为 0，依赖按 .xif 顺序编号
pub struct DefIndex(pub u32);
pub struct DefId { pub krate: CrateId, pub index: DefIndex }
pub struct LocalDefId(pub u32);        // crate 内稳定
pub struct BodyId { pub owner: DefId, pub kind: BodyKind } // Fn/Const/Static/Handler

pub struct Symbol(pub NonZeroU32);     // 会话内 interned
pub struct TyId(pub u32);              // 类型 interner 的稳定句柄
```

- **Interner**：每个 Session 一个；`Symbol` 用于标识符/字符串字面量键，`TyId` 用于类型；interning 表不跨 Session 持久化，`.xif` 用内容哈希与结构化编码保证稳定。
- **ID 稳定性**：`DefId`/`LocalDefId` 由 item 树的确定性遍历分配；增删 item 会改变后续编号，但 `.xif` 的 item 级指纹使增量失效只影响真正变化的定义。
- **哈希**：自研 64 位 FNV-1a/xxHash 变体（约 40 行），用于查询键与 `.xif` 内容哈希；输出顺序永远按稳定 ID 排序，不依赖 `HashMap` 迭代顺序。

#### 5.1.2 诊断

```rust
pub struct Diagnostic {
    pub code: DiagCode,            // 稳定错误码，如 E0308
    pub severity: Severity,        // Error/Warning/Note/Help
    pub message: String,
    pub labels: Vec<Label>,        // 主/次 span + 文本
    pub notes: Vec<String>,
    pub suggestions: Vec<Suggestion>, // 替换/插入，带适用性
}
```

- 人类可读渲染与 JSON（`--message-format=json`）共用同一结构。
- 每个错误码在 `docs/diagnostics/` 有说明与示例；`x explain E0308` 读取同一数据。
- 编译器的内部错误（ICE）带 `Span` 与查询栈，输出可复现的最小信息。

#### 5.1.3 不变量与失败模式

- `Span` 必须落在文件长度内；`SourceMap` 的 `LineIndex` 用二分查找行/列。
- 诊断不得 panic；渲染失败降级为纯文本。
- 基础层不做 IO、不做全局可变状态；Session 持有所有状态。

**迁移**：新 crate；现有 `x-lexer`/`x-parser`/`x-typechecker`/`x-cli` 逐步改用 `Span` 与 `Diagnostic`。

---

### 5.2 X-Query：查询引擎

**职责**：把编译阶段建模为带依赖图的记忆化查询；提供 revision 失效、循环检测、取消与并行。目标预算 ≤ 3,000 行。

#### 5.2.1 查询分类

| 类别 | 例子 | 失效规则 |
|---|---|---|
| Input | `source_text(FileId)`、`file_list`、`options`、`target_spec` | 显式 `set_input` 增加 revision |
| Derived | `parse(FileId)`、`item_tree(FileId)`、`def_map(CrateId)`、`type_of(DefId)`、`fir_body(DefId)`、`mir_body(DefId)`、`mono_body(InstanceKey)`、`xir_module(CrateId)` | 依赖变化时按图失效 |
| Disk-backed | `interface(CrateId)`（M3 起） | 内容哈希变化 |

#### 5.2.2 运行时结构

```rust
pub type Revision = u64;

pub struct QueryDb {
    memo: HashMap<QueryKey, Memo>,
    reverse_deps: HashMap<QueryKey, Vec<QueryKey>>,
    revision: Revision,
}

struct Memo {
    value: Arc<dyn Any + Send + Sync>,
    verified_at: Revision,      // 该 revision 下已确认有效
    deps: Vec<QueryKey>,        // 计算时记录的依赖
}

pub trait QueryDef: 'static {
    type Key: QueryKey;
    type Value: Clone + Send + Sync + 'static;
    const NAME: &'static str;
    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError>;
}

pub struct QueryCx<'a> {
    db: &'a QueryDb,
    revision: Revision,
    stack: RefCell<Vec<QueryKey>>,       // 循环检测
    cancel: &'a CancellationToken,
}
```

- `QueryKey` 是 `(TypeId, Box<dyn Any + Eq + Hash>)` 的类型擦除键；`QueryCx::query::<Q>(key)` 负责查表、记录依赖、调用 `compute`。
- **revision 失效**：输入变更时 `revision += 1`；查询命中时若 `verified_at == revision` 直接返回；否则检查依赖的 `verified_at`，全部有效则“背书”（backdate）到当前 revision，不重算；任一依赖失效则重算。
- **循环检测**：`stack` 中出现重复键 → `QueryError::Cycle(path)`；类型推断的 trait 求解允许显式声明 `fixpoint` 策略，默认报错而不是静默近似。
- **取消**：`CancellationToken` 是 `AtomicBool`；每个查询入口与每 1024 条指令检查；返回 `QueryError::Cancelled`，LSP 丢弃旧请求。
- **并行**：M1 用固定大小 `std::thread` 池 + 每键 `Once` 语义；查询值 `Send + Sync`；依赖记录线程安全；输出按稳定 ID 排序，保证确定性。不引入 rayon/tokio。

#### 5.2.3 不变量

1. `compute` 只通过 `cx.query` 读取其他查询，不直接读文件/环境。
2. 依赖记录完整；漏记会导致错误的缓存命中，验证器在 debug 构建中抽查。
3. 查询值不可变（`Arc`）；需要变更时产生新 revision。
4. 同一查询在并行下只计算一次；结果与串行一致。
5. 取消不是错误：上层可选择丢弃或重试。

#### 5.2.4 失败模式与缓解

| 失败 | 表现 | 缓解 |
|---|---|---|
| 依赖漏记 | 编辑后结果陈旧 | debug 断言 + `--query-log` 审计；关键查询用显式依赖参数 |
| 循环 | 栈溢出/挂起 | 主动检测并报 `Cycle`；trait 求解显式 fixpoint |
| 缓存膨胀 | 内存增长 | 每 revision 清理未背书条目；LSP 空闲时压缩 |
| 并行不确定 | 输出顺序抖动 | 稳定 ID 排序；不依赖 HashMap 迭代 |
| 取消泄漏 | 旧任务继续跑 | 每个 pass 边界检查 token；RAII 取消守卫 |

**迁移**：M1 先用查询包装现有 `run_pipeline`（parse/typecheck/HIR/MIR/LIR 各成一个查询），证明“未改动文件零重算”；M3 起查询直接服务 FIR/.xif。

---

### 5.3 X-Syntax：无损语法层

**职责**：词法 + 语法分析，产出**无损 CST**（保留所有 token/trivia/注释），支持错误恢复与增量重解析；为 formatter/LSP/IDE 提供统一树。目标预算 ≤ 5,000 行。

#### 5.3.1 绿树/红树

```rust
pub struct GreenNode {
    pub kind: SyntaxKind,
    pub width: TextSize,              // 所有 token 文本长度之和
    pub children: Box<[GreenChild]>,
}
pub enum GreenChild { Node(Arc<GreenNode>), Token(GreenToken) }
pub struct GreenToken { pub kind: SyntaxKind, pub text: Arc<str> }

pub struct SyntaxNode {               // 红树：带父指针与绝对偏移的视图
    green: Arc<GreenNode>,
    parent: Option<SyntaxNode>,
    offset: TextSize,
}
```

- **绿树**位置无关、不可变、可共享；相同子树可 hash-cons（可选）。
- **红树**是轻量 facade：`offset = parent.offset + 前序兄弟宽度`；按需构造，不长期持有。
- **Trivia**（空白/注释）作为 token 保留；格式化器与 LSP 都能看到原始文本。
- **错误节点**：`ERROR` 节点包住无法解析的 token 区间；解析器在 item/stmt/expr 边界恢复。

#### 5.3.2 解析与恢复

- 递归下降 + Pratt 表达式解析；每个非终结符有 `recovery_set`（如 `}`、`;`、关键字）。
- 恢复策略：插入虚拟 token（不写入文本）、跳过 token 到同步点、用 `ERROR` 节点包住。
- 任何输入都必须终止并产出树；深度限制防止栈溢出（大栈线程 + 显式深度计数）。

#### 5.3.3 增量重解析

1. 新旧文本做 token 级 diff（公共前缀/后缀；中间用最长公共子序列，长度受限时退化为整段重解析）。
2. 复用未变化区间内的绿子树；宽度由绿树自身记录，不受偏移影响。
3. 只重解析变化区间所在的 item；父节点重新拼接子节点。
4. 失败回退：整文件重解析，保证正确性优先。

#### 5.3.4 不变量与验证

- `node.width == sum(child.width)`；根宽度 == 源文件字节长度。
- 拼接所有 token 文本 == 源文件（逐字节），包括 trivia。
- 红树 `offset` 单调、父指针一致。
- 解析器对任意字节序列不 panic（fuzz 目标）。

```rust
pub fn validate_cst(root: &GreenNode, source: &str) -> Result<(), CstError>;
```

**迁移**：M2 新建 `x-syntax`，先以“AST facade”兼容现有 `x-parser` 接口；`x-lexer` 的 token 定义迁入 `x-syntax::lexer`，`logos` 可保留为内部实现。

---

### 5.4 X-Semantic：HIR、类型/效果推断与 FIR

**职责**：名字解析、类型检查、效果推断、trait 约束求解，产出**完全显式**的 FIR；FIR 是类型与语义的唯一权威，也是 `.xif` 与 §18 预编译补全的载体。

#### 5.4.1 HIR

- 结构：item 树 + 每 body 的表达式/语句树；每个节点带 `Span` 与 `HirId`。
- 名字解析：模块图、`use`/导入、局部作用域；未解析名字产生 `ResolutionError`，不进入类型检查。
- 去糖：`where`/`sort by`、管道、`?.`/`??`、字符串插值等在 HIR 降为 Core 表达式，但保留 span。
- HIR 不做类型推断；`Typed` 包装只记录显式标注。

#### 5.4.2 类型表示与合一

```rust
pub enum Ty {
    Int(IntTy), Float(FloatTy), Bool, Char, String, Unit, Never,
    Ref(Box<Ty>, Mutability),
    Adt(AdtId, Vec<Ty>),
    Fn(Box<FnSig>),
    Tuple(Vec<Ty>),
    Var(TyVarId),                 // 合一变量
    Dynamic,                      // 显式动态类型
}

pub struct FnSig {
    pub params: Vec<Ty>,
    pub ret: Box<Ty>,
    pub effects: EffectRow,
    pub param_modes: Vec<ParamMode>, // Owned/Borrow/BorrowMut（由 borrow 推断填充）
}

pub struct EffectRow {
    pub items: BTreeSet<EffectId>,
    pub tail: Option<RowVarId>,   // 行多态；闭合时为 None
}
```

- **合一**：union-find + path compression + occurs check；行合一单独实现（effect row 的 tail 变量）。
- **双向检查**：`infer_expr` 生成类型与约束；`check_expr(expr, expected)` 在 lambda/块/返回值处传播期望类型。
- **义务（obligations）**：trait 约束、效果包含、借用合法性；求解顺序确定，失败带 span。
- **`Dynamic` 规则**：`assignable(Dynamic, Dynamic) = true`；`assignable(Dynamic, T)`/`assignable(T, Dynamic)` 仅在显式 `as` 或 FFI 边界允许；`semantically_equal` 不使用通配。**删除** `types_equal` 中的 `(Dynamic, _) => true` 分支（`x-typechecker/src/lib.rs:6800`）。
- **可赋值 vs 等价**：`assignable(sub, sup)` 处理子类型/coercion（如 `Never`、引用可变性、整数提升）；`semantically_equal(a, b)` 在规范化后比较，用于重载/实例选择。

#### 5.4.3 FIR：完整冗余

```rust
pub struct FirBody {
    pub owner: DefId,
    pub params: Vec<FirParam>,
    pub locals: Vec<FirLocal>,
    pub blocks: Vec<FirBlock>,
    pub exprs: Arena<FirExpr>,
    pub ty: TyId,
    pub effects: EffectRow,
}

pub struct FirExpr {
    pub kind: FirExprKind,
    pub ty: TyId,                 // 每个表达式都有类型，无 Unknown
    pub span: Span,               // 每个表达式都有 span
}

pub enum FirExprKind {
    Literal(Lit),
    Local(LocalId),
    Call { callee: FirCallee, args: Vec<ExprId>, type_args: Vec<TyId>, dict_args: Vec<ExprId> },
    Match { scrutinee: ExprId, arms: Vec<FirArm>, decision: DecisionTree },
    Borrow { place: Place, mode: BorrowMode },
    EffectOp { effect: EffectId, op: OpId, evidence: ExprId, args: Vec<ExprId> },
    // ...
}
```

FIR 的“完整冗余”意味着：

1. 所有推断类型显式（`TyId`），不存在 `Unknown`/`Dynamic` 兜底。
2. 所有泛型实参、字典实参、效果证据显式。
3. 模式匹配已编译为**决策树**（Maranget），并带穷尽性/冗余诊断。
4. 借用模式（own/borrow/borrow-mut）显式。
5. 每个节点可序列化为 `.xif`/JSON，供 `x precompile` 与 AI 工具消费。

#### 5.4.4 效果 elaboration（evidence passing）

- `requires`/`needs`/`given` 在类型层形成 `EffectRow`；函数签名携带行。
- 每个 effect 操作在 FIR 变成 `EffectOp { evidence }`；evidence 是 handler 字典（函数指针表）。
- `handle` 表达式降为：构造 evidence → 调用 body → 处理 return/finalize；handler 的 `resume` 在 MIR 降为 continuation 对象。
- **one-shot 默认**：continuation 只能恢复一次，用普通栈帧/对象实现；**multi-shot** 需 `multi` 标注，采用 CPS 或栈复制，成本显式。
- async/await 是 effect 的语法糖；MIR 降为状态机（见 5.5.6）。

#### 5.4.5 泛型、trait 与单态化策略

- **字典传递为语义**：FIR 显式化类型实参与字典实参；trait 方法调用通过字典槽。
- **单态化为优化**：MIR 的 monomorphization pass 为可达实例生成专用 body；热路径去字典、去装箱。
- **多态递归**：检测到同一 `DefId` 以不同类型实参递归且无法静态展开时，保守回退到字典传递，并给出性能提示（不是错误）。
- `.xif` 携带实例表，跨 crate 的字典/单态化可复用。

#### 5.4.6 验证器与失败模式

- `verify_fir`：所有 `TyId` 已解析、效果行闭合、字典实参匹配约束、决策树覆盖所有分支、span 合法。
- 失败模式：合一失败（类型错误）、occurs check（无限类型）、效果行不匹配、trait 无实例、借用冲突；全部是用户诊断，不是 ICE。
- 内部错误（如 FIR 中残留 `Unknown`）在 debug 构建 panic，在 release 构建报 ICE 并请求最小复现。

**迁移**：M3 合并 `x-typechecker` + `x-hir` 为 `x-semantic`；先保留旧检查器并行运行（feature flag），差分对比通过后切换。

---

### 5.5 X-MIR：SSA CFG 与 Perceus

**职责**：把 FIR 降为 SSA 形式的控制流图；执行 Perceus 六步；运行优化管；为 XIR 提供带类型、带所有权、带 span 的低层语义。

#### 5.5.1 数据结构

```rust
pub struct MirBody {
    pub owner: DefId,
    pub arg_count: usize,
    pub locals: IndexVec<LocalId, LocalDecl>,
    pub blocks: IndexVec<BlockId, BasicBlock>,
}

pub struct LocalDecl {
    pub ty: MirTy,
    pub kind: LocalKind,          // Arg/Temp/Return/ClosureEnv
    pub span: Span,
    pub debug_name: Option<Symbol>,
}

pub struct BasicBlock {
    pub stmts: Vec<Statement>,
    pub terminator: Terminator,
}

pub enum Statement {
    Assign(Place, Rvalue),
    SetDiscriminant(Place, VariantId),
    Dup(Place),
    Drop(Place),
    Reuse { place: Place, ctor: Rvalue },
    StorageLive(LocalId),
    StorageDead(LocalId),
    // ...
}

pub struct Place {
    pub local: LocalId,
    pub projections: Vec<Projection>,
}
pub enum Projection { Field(FieldId), Index(Operand), Deref, Downcast(VariantId) }

pub enum Rvalue {
    Use(Operand),
    BinaryOp(BinOp, Operand, Operand),
    UnaryOp(UnOp, Operand),
    Aggregate(AggregateKind, Vec<Operand>),
    Ref(Place, BorrowKind),
    Len(Place),
    Cast(Operand, MirTy),
    Closure { fn_def: DefId, captures: Vec<Place> },
    // ...
}

pub enum Terminator {
    Goto(BlockId),
    SwitchInt { discr: Operand, targets: Vec<(u128, BlockId)>, otherwise: BlockId },
    Call { func: Operand, args: Vec<Operand>, dest: Place, target: BlockId, unwind: UnwindAction },
    Return,
    Unreachable,
    Drop { place: Place, target: BlockId },
}
```

#### 5.5.2 SSA 构造

1. 从 FIR 生成“可变局部”的 MIR（每个 local 可多次 `Assign`）。
2. 标记 address-taken local（被 `Ref`/`Borrow` 取址）；这些保留在内存，不提升。
3. 计算支配树（Cooper–Harvey–Kennedy）与支配边界。
4. 对非 address-taken local 插入 phi（在支配边界），做变量重命名（mem2reg）。
5. 清理无用的 `StorageLive/Dead`；运行 SSA 验证器。

phi 在 XIR 中可保留为 `x.core.phi` 或降为块参数（block arguments）；Tier1 后端直接消费 CFG。

#### 5.5.3 Perceus 六步

| 步骤 | 输入 | 输出 | 验证 |
|---|---|---|---|
| 1. borrow 推断 | FIR/MIR 调用图 + 签名 | 每个参数的 `Owned/Borrow/BorrowMut`；返回值 owned | 跨函数不动点；`.xif` 一致 |
| 2. dup/drop 插入 | SSA liveness + last use | `Dup`/`Drop` 指令；条件路径用 drop flag | RC 平衡数据流 |
| 3. reuse/FBIP | `Drop` 后同构构造 | `Reuse` 指令；原地更新 | 布局/别名检查 |
| 4. drop specialization | 单态化后的具体类型 | 每类型专用 `drop`；动态对象走头部函数指针 | drop 函数覆盖率 |
| 5. RC elision | 唯一所有权/借用 | 删除不必要的 dup/drop | 计数不变量 |
| 6. 原子性分析 | 线程/actor/channel 边界 | 共享对象原子 RC；转移所有权非原子 | 并发压力测试 |

**borrow 推断**细节：

- 参数默认 `Borrow`（只读）；需要消费时标 `Owned`；需要原地修改时 `BorrowMut`。
- 返回值默认 `Owned`；返回借用需要显式生命周期/约束（语言层用 `given`/引用类型表达）。
- 不动点迭代到签名稳定；超过阈值（如 100 轮）报 ICE 或保守全 `Owned`（正确性优先，性能次之）。

**RC 平衡验证器**：

- 数据流状态 `OwnedSet`；入口 = `Owned` 参数 + 局部 owned 值。
- `Dup` 增加引用；`Drop` 减少并在零时调用 drop 函数；`Reuse` 消耗旧值。
- 每个出口 `OwnedSet` 必须为空（或等于返回 owned 值）。
- 失败 → `MirError::RcImbalance { block, place }`。

#### 5.5.4 优化管

MIR pass 列表（按顺序，均可开关）：

1. `const_fold` / SCCP（稀疏条件常量传播）
2. `copy_prop` / `simplify_cfg`
3. `dce`（死代码/死存储）
4. `inline`（成本模型：语句数、调用次数、热提示）
5. `unbox`（`Dynamic`/`List<Dynamic>` → 具体类型，配合 typed_lists）
6. `devirt`（trait 字典 → 直接调用，单态化后）
7. `loop`（LICM、循环旋转、强度削减）
8. `monomorphize`（实例化收集 + body 生成）
9. `closure_convert`（捕获环境 + 代码指针）
10. `drop_specialize` + `reuse`（Perceus 后续步骤）

**Pass manager**：

```rust
pub trait MirPass {
    fn name(&self) -> &'static str;
    fn run(&mut self, cx: &mut MirCx<'_>, body: &mut MirBody) -> PassResult;
}
pub struct MirPipeline {
    passes: Vec<Box<dyn MirPass>>,
    verify_after_each: bool,
    analysis_cache: AnalysisCache,
}
```

- analysis cache 复用支配树、循环信息、liveness、调用图、逃逸信息。
- debug/CI 下每 pass 后跑 `verify_mir`；release 下只在启用 `--verify-ir` 时跑。
- `--print-ir-after-all` 输出确定性文本。

#### 5.5.5 闭包一等表示

```rust
pub struct ClosureTy { pub sig: FnSig, pub env_ty: TyId }
```

- `Rvalue::Closure { fn_def, captures }`：捕获按 place 分析；环境对象带堆头、drop 函数、RC。
- 调用：`Call` 的目标是 `Closure` 值；ABI 固定“env 作为第 0 个参数”，由 `x-abi` 定义。
- 闭包可跨线程发送时，环境必须 `Send`（由捕获类型/效果检查）；否则编译错误。
- 迁移：替代当前 HIR lambda → MIR `Null` 的缺口。

#### 5.5.6 效果/async 的 MIR 降级

- one-shot handler：`resume` 是普通函数调用 + continuation 对象；状态机化 async 函数（`Poll` 风格）。
- multi-shot：CPS 变换或栈复制；在 MIR 标记 `MultiShot`，后端选择支持方式。
- 取消/超时：运行时 task 句柄 + 取消 token；在 await 点检查。

#### 5.5.7 失败模式

| 失败 | 处理 |
|---|---|
| borrow 推断不收敛 | 保守全 Owned + 性能提示；不生成错误代码 |
| 多态递归 | 回退字典传递 + 提示 |
| 不支持的 FIR 构造 | `MirError` 带 span；禁止静默 0/Null |
| RC 不平衡 | 验证器报 ICE；阻止进入后端 |
| 借用冲突 | 用户诊断（不是 ICE） |

**迁移**：M4 原地重写 `x-mir`；保留 `lower_hir_to_mir` 作为兼容入口，内部走 FIR→MIR 新路径；旧 MIR 测试改为新结构。

---

### 5.6 XIR：自研最小方言框架

**职责**：提供多方言的低层 IR 基础设施：Context/Operation/Region/Block/Value/Type/Location、验证器、canonicalizer、conversion driver、pass manager。目标预算 ≤ 8,000 行。

#### 5.6.1 数据结构

```rust
pub struct Context {
    pub types: TypeInterner,
    pub dialects: DialectRegistry,
    pub locations: LocationTable,
}

pub struct Module { pub ops: Vec<Operation> }

pub struct Operation {
    pub name: OpName,
    pub operands: Vec<ValueId>,
    pub results: Vec<ValueId>,
    pub regions: Vec<Region>,
    pub attrs: AttrDict,
    pub location: Location,
}

pub struct Region { pub blocks: Vec<Block> }
pub struct Block {
    pub args: Vec<ValueId>,
    pub ops: Vec<Operation>,
    pub terminator: Operation,
}
```

- SSA 值 `ValueId` 由 Context 分配；块参数等价于 phi。
- 属性 `AttrDict` 是排序后的 `(Symbol, AttrValue)`，保证确定性打印。
- `Location` 指向 `Span` 链（内联栈），服务调试与诊断。

#### 5.6.2 方言

| 方言 | 典型 op | 不变量 |
|---|---|---|
| `x.core` | `const`、`add`、`cast`、`call`、`aggregate`、`select`、`global` | 类型正确、SSA 支配 |
| `x.mir` | `borrow`、`dup`、`drop`、`reuse`（调试/高层保留） | 与 MIR 语义一致 |
| `x.rc` | `alloc`、`retain`、`release`、`reuse` | RC 平衡 |
| `x.effect` | `perform`、`handle`、`resume` | handler 栈配对 |
| `x.abi` | `call.conv`、`layout`、`symbol` | 与 `x-abi` 一致 |
| `x.target` | 目标指令/内建（如 `x86.sse2.sqrt`） | 仅在合法化后出现 |

#### 5.6.3 验证器

- 每个 op 实现 `verify(&self, ctx) -> Result<(), VerifyError>`。
- 模块级：SSA 定义支配使用、块参数数量匹配前驱、region 终止符合法、类型存在。
- `x.target` op 不得出现在合法化之前；`x.rc` op 不得在 RC 平衡后残留未配对。
- 验证失败带 op 名、location、值 ID；禁止“跳过未知 op”。

#### 5.6.4 Conversion / legality

```rust
pub struct ConversionTarget {
    pub legal_ops: HashSet<OpName>,
    pub legal_types: HashSet<TypeId>,
    pub legal_dialects: HashSet<Symbol>,
}
pub trait RewritePattern {
    fn match_and_rewrite(&self, op: &Operation, ctx: &mut Context) -> Option<Operation>;
}
pub fn apply_conversion(module: &mut Module, target: &ConversionTarget, patterns: &[Box<dyn RewritePattern>]) -> Result<(), ConversionError>;
```

- 迭代到不动点；每个非法 op 必须有 pattern 可匹配，否则报 `ConversionError::IllegalOp`（带 location）。
- 类型转换器 `TypeConverter` 处理布局/表示变化（如 `List<T>` → 指针 + 长度）。
- 迁移时先实现 `x.core`/`x.rc`/`x.abi`，再加 `x.effect`/`x.target`。

#### 5.6.5 结构化控制流

- Tier1（Native/Zig/LLVM-text）可直接消费 CFG；Zig 源码需要结构化，但可由 `x.structured` 转换。
- Tier2（JS/JVM/.NET/C）需要结构化输出；使用 **relooper**（Wei–Mulligan）把 CFG 转成 `loop/switch/if`；不可归约时回退到**状态机 dispatch loop**（`pc` 变量 + `switch`），语义严格等价。
- 禁止当前 `x-lir` 的后支配子启发式静默失配；转换失败必须报错或走状态机回退。

#### 5.6.6 Pass manager 与打印

- `Pass { name, run(&mut Context, &mut Module) }`；pass 间可查询 analysis（支配、循环、使用计数）。
- `--print-ir-after-all` 输出每个 pass 后的模块；格式稳定，便于 diff。
- `--emit xir` 输出最终合法化前的 XIR；`--emit xir-legal` 输出目标合法化后的 XIR。

**迁移**：M5 新建 `x-xir`；`x-lir` 的 `Program/Declaration` 逐步映射为 `x.core`；`x-codegen::xir` 别名删除；后端改为消费 `x-xir`。

---

### 5.7 后端契约与目标合法化

**职责**：定义后端能力、合法化、发射、链接的统一接口；把“选后端 + 找运行时 + 链接”从 CLI 移到 driver。

#### 5.7.1 Backend trait

```rust
pub trait Backend {
    type Config;
    fn capabilities(&self) -> BackendCapabilities;
    fn legalize(
        &self,
        ctx: &mut xir::Context,
        module: &mut xir::Module,
        target: &TargetSpec,
    ) -> Result<(), BackendError>;
    fn emit(
        &mut self,
        ctx: &xir::Context,
        module: &xir::Module,
        out: &mut dyn Write,
    ) -> Result<EmitOutput, BackendError>;
    fn link(
        &self,
        inputs: &[Artifact],
        out: &Path,
        opts: &LinkOptions,
    ) -> Result<(), BackendError>;
}

pub struct BackendCapabilities {
    pub tier: Tier,                 // Tier1/Tier2
    pub structured_cfg: bool,       // 是否需要结构化控制流
    pub exceptions: bool,           // 目标是否支持异常（X 不用，但 FFI 可能）
    pub threads: bool,
    pub simd: SimdLevel,
    pub debug_info: DebugInfoLevel,
    pub pointer_width: u8,
    pub endian: Endian,
}
```

- `TargetSpec` 包含 triple/cpu/features/os/abi；由 `x-abi` 定义，CLI 只解析字符串。
- `EmitOutput` 包含主产物、source map、内联运行时依赖、诊断。
- `link` 是可选能力；纯源码后端返回 `Unsupported`，由 driver 调用外部工具。

#### 5.7.2 后端分级

| 级别 | 后端 | 要求 |
|---|---|---|
| Tier1 | Native、Zig、LLVM-text | 消费 XIR + `x-abi`；通过全部语义/一致性套件；支持调试信息（逐步） |
| Tier2 | C、Rust、TypeScript/JS、JVM、.NET、Python、Swift、Erlang | 消费 XIR 的结构化子集；共享 `x-codegen-source`；通过冒烟 + 一致性套件 |

Tier2 不追求与 Tier1 同等的优化；目标是**语义正确 + 可移植 + 可调试**。Tier2 的运行时 shim 由 `x-codegen-source` 统一生成，不各自手写。

#### 5.7.3 共享源码后端基础设施

`x-codegen-source` 提供：

- 命名/转义/关键字避让；
- 结构化控制流（relooper/状态机）；
- 运行时 shim（列表/字符串/RC/panic 的最小实现或 FFI 声明）；
- source map（X 行 → 目标行）；
- 类型映射与装箱策略。

后端只实现“目标语言方言”的 emitter，不复制语义。

#### 5.7.4 一致性套件

同一组程序在全部 Tier1/Tier2 后端上运行，比较：

- stdout/stderr（允许目标相关的浮点格式差异，用容差）；
- 退出码；
- 副作用顺序（日志/文件）；
- 错误路径（Result/Optional）。

失败即阻断合并（CI 门禁）。这直接回应 R4 的 Java 字符串比较 bug。

**迁移**：M5 实现 `Backend` trait 与 registry；现有 `CodeGenerator` 保留为适配器（`LegacyBackend`），逐个后端迁移。

---

### 5.8 X-Runtime 与 x-abi

**职责**：定义值表示、堆对象、RC、分配器、列表/字符串、panic、FFI、并发、效果运行时；`xrt.c`/`xrt.h` 是唯一语义权威，`x-abi` 是布局/调用约定的唯一 Rust 描述。

#### 5.8.1 值表示

```c
typedef struct { uint64_t tag; uint64_t payload; } XValue; // 16 字节，不变
```

- `tag` 区分 unit/bool/int/float/char/string/list/struct/adt/closure/effect/task/channel。
- 标量直接放 `payload`；引用类型 `payload` 是指向堆对象的指针。
- 保持 16 字节，避免 R2 提出的 24 字节布局跨后端大改；RC 只进堆对象头。

#### 5.8.2 堆对象头

```c
typedef struct XrtHeader {
    _Atomic uint32_t rc;       // 非共享对象用普通读写；共享对象用原子
    uint32_t flags;            // ATOMIC | CYCLE_CANDIDATE | STATIC | PINNED
    uint32_t kind;             // string/list/struct/closure/...
    uint32_t len;              // 元素数/字节数（按 kind）
    void (*drop)(struct XrtHeader *);
    uint64_t reserved;         // 对齐/未来扩展
} XrtHeader;                   // 32 字节，16 字节对齐；数据紧随其后
```

- `xrt_alloc(size, kind, drop_fn, flags)` 分配头 + 数据；`rc=1`。
- `xrt_retain(h)`：`flags & ATOMIC` 时原子加，否则普通加。
- `xrt_release(h)`：减到 0 时调用 `drop(h)`，再 `free(h)`；`STATIC` 对象不释放。
- `drop` 函数由编译器按类型生成（drop specialization）；动态/擦除对象用头部函数指针。
- 列表布局：`XrtHeader` + `cap` + 8 字节槽数组；元素 kind 记录在 `flags/kind` 的高位或独立字段，`x-abi` 定义。

#### 5.8.3 分配器

- 默认 `malloc/free`（或平台 `aligned_alloc`）；移除“永不释放”的 arena 作为默认。
- 保留 arena 作为**编译器内部/短生命周期**的优化选项，但必须有释放/重置点；语言语义不依赖 arena。
- 调试分配器：记录分配栈、检测 double free/leak（`XRT_DEBUG_ALLOC=1`）。

#### 5.8.4 可选循环收集器（Bacon–Rajan）

- 仅对 `flags & CYCLE_CANDIDATE` 的对象启用；候选由类型分析标记（可包含引用字段的堆类型、闭包、类实例）。
- 增量 trial deletion：从根（线程栈、全局、channel、handler 栈）出发标记；扫描候选对象，计算外部引用；白色集合回收。
- **非移动**：对象地址不变；**非 STW**：按时间片（默认 1 ms）推进，安全点执行 drop。
- 启用：`X_CYCLE_COLLECTOR=1` 或项目配置；默认关闭时与纯 Perceus 行为一致。
- 正确性保守：不确定可达时保留；收集器 bug 不得导致 use-after-free（宁可泄漏）。
- 测试：环形链表/闭包自引用/双向图；RSS 有界；暂停 p99 < 1 ms；关闭时泄漏可复现作为对照。

#### 5.8.5 并发运行时

- 任务池：已有基础；统一 `XrtTask` 句柄、取消 token、超时。
- channel：有界/无界；发送转移所有权（非原子 RC）；接收方获得 owned 值。
- actor：邮箱 + 调度；消息必须 `Send`（无线程本地借用）；跨 actor 引用需原子 RC 或序列化。
- 线程本地 RC 快路径；**原子性在分配点由编译器决定**：可能跨线程共享的对象从一开始使用原子 RC；仅在 actor/channel 转移唯一所有权时保持非原子。禁止运行时“升级”已被共享对象的 RC 模式（否则已存在的非原子引用不安全）。
- 禁止在信号处理/析构中执行用户代码；drop 延迟到安全点。

#### 5.8.6 效果运行时

- 每任务 handler 栈：`XrtHandler { evidence, next, task }`。
- one-shot resume：`XrtResume` 对象，恢复后失效；重复 resume 报运行时错误（debug）/未定义（release）。
- multi-shot：栈复制或 CPS；由编译器选择，运行时提供栈复制原语（平台相关）。
- 效果操作通过 evidence 表调用；无 evidence 时 panic（类型系统应已保证）。

#### 5.8.7 panic / FFI

- X 无异常：`panic` 是致命错误，输出消息 + 回溯后 `abort`；不跨 FFI 边界 unwinding。
- FFI：`extern` 使用 C ABI；`XValue` 与 C 类型在边界转换；跨边界传递引用需显式 `retain/release` 或复制。
- `x-abi` 生成 C 头（`xrt.h` 的布局常量）与 Zig 常量，编译期 `_Static_assert`/`comptime` 校验偏移。

#### 5.8.8 x-abi

```rust
pub struct Layout { pub size: u64, pub align: u64, pub fields: Vec<FieldLayout> }
pub enum CallConv { X, C, Fast }
pub struct TargetSpec { pub triple: String, pub cpu: String, pub features: Vec<String>, pub pointer_width: u8, pub endian: Endian }
```

- 所有布局/偏移/调用约定由 `x-abi` 计算；后端与运行时从同一描述生成常量。
- 变更布局需要 ABI 版本号；`.xif` 记录布局哈希，跨版本不兼容时拒绝链接。

**迁移**：M4 替换 `xrt.c` 的 arena/RC no-op；M5 引入 `x-abi` 并删除三处重复常量；循环收集器在 M4 后期作为可选特性。

---

### 5.9 接口文件 `.xif` 与独立编译

**职责**：跨编译单元传递签名、效果、borrow 模式、实例表、布局与文档；支持模块级增量与独立编译。

#### 5.9.1 内容

```rust
pub struct InterfaceFile {
    pub magic: [u8; 4],            // "XIF1"
    pub format_version: u16,
    pub compiler_version: String,
    pub crate_name: Symbol,
    pub content_hash: u64,
    pub deps: Vec<(CrateId, u64)>, // crate + 内容哈希
    pub items: Vec<InterfaceItem>,
    pub instances: Vec<Instance>,
    pub layouts: Vec<LayoutDesc>,
    pub effects: Vec<EffectDecl>,
}
```

`InterfaceItem` 包含：

- 函数：签名、泛型参数、where 约束、效果行、参数模式（owned/borrow/borrow-mut）、返回 owned 性；
- 类型：ADT/struct/class 的字段/变体、布局、可见性、newtype 表示；
- trait/impl：方法表、实例条件；
- 全局/常量/外部函数；
- 文档与弃用信息。

#### 5.9.2 序列化

- **规范二进制**：手写 Encoder/Decoder（约 500 行），版本化、确定性、小端；字符串/符号用长度前缀；哈希用内容哈希。
- **JSON 导出**：`x iface --json` 或 `x precompile --format=json`，服务 AI/工具；JSON 不是编译器的规范输入（避免浮点/顺序歧义）。
- **稳定性**：format_version 变更需迁移；内容哈希覆盖所有语义字段，不含时间戳/路径。

#### 5.9.3 增量与独立编译

- `interface(CrateId)` 查询读取 `.xif`；依赖哈希不变则直接复用类型/实例/布局。
- 依赖变化时，只重算受影响 item：item 级指纹（签名 + 效果 + borrow + 布局）比较；未变化 item 的 body 不重算。
- 编译顺序：拓扑排序 crate 图；循环依赖报错（X 不支持 crate 环）。
- 链接：`.xif` 的布局哈希与后端 `x-abi` 一致才允许链接；不一致时报 ABI 版本错误。

**迁移**：M3 先支持单 crate 的 `.xif` 往返（写入/读回/类型检查一致）；M5 接入跨 crate 增量与链接校验。

---

### 5.10 工具链与 AI 友好

#### 5.10.1 CLI（薄驱动）

`x` 只做参数解析、IO、退出码；所有编译逻辑在 `x-driver`：

- `x check`：解析 + 类型检查（查询缓存）。
- `x compile`：完整流水线 + 后端 + 链接。
- `x run`：解释器或快速后端；共享同一 FIR。
- `x format`：CST 格式化。
- `x lsp`：查询驱动的语言服务。
- `x precompile`：输出完整 FIR/`.xif`（§18）。
- `x explain E0308`：错误码说明。
- `x iface`：`.xif` 检查/导出。

#### 5.10.2 诊断与 IR 输出

- `--message-format=json`：结构化诊断（code/severity/spans/labels/suggestions）。
- `--emit cst|ast|hir|fir|mir|mir-opt|xir|xir-legal|zig|c|...`：统一从查询取结果，使用与真实编译相同的 pass 选项。
- `--print-ir-after-all`：每个 pass 后打印，确定性。
- `X_DUMP_LIR` 退役；由 `--emit`/`--print-ir-after-all` 取代。

#### 5.10.3 LSP / 编辑器

- 查询引擎提供 `parse`/`type_of`/`diagnostics`/`definition`/`references`/`hover`/`completion`。
- 取消：每次编辑增加 revision，旧请求取消。
- 增量：无损 CST + 查询缓存；编辑一个函数只重算该 body。
- `x-syntax-gen` 继续从 token 模型生成编辑器语法。

#### 5.10.4 调试信息与 source map

- 每个 MIR/XIR op 带 `Location`；后端生成 DWARF 行表/变量信息。
- 内联函数保留 inline stack；断点/单步映射回 X 源。
- Tier2 后端生成 source map（X 行 → 目标行），至少支持行级映射。

#### 5.10.5 AI 友好

- FIR/`.xif` 的稳定 ID、显式类型、完整冗余，使 AI 工具可以“读半成品”而不做类型推断。
- `x precompile` 输出 JSON：模块、定义、签名、效果、决策树、span；可选包含源码摘要。
- 机器可读错误 + 修复建议（suggestion 带适用性），便于自动修复。
- 所有 IR 打印确定性，便于 diff/评测。

**迁移**：M6 完成 LSP/formatter/DWARF/JSON；M3 先落 `.xif` 与 `x precompile` 的最小版本。

---

## 第 6 章 关键设计决策（ADR）

> 每篇 ADR 的结构：背景 → 选项 → 决策 → 理由 → 后果 → 验收 → 重新评估条件。
> “重新评估条件”是硬触发：达到条件必须回到决策桌，不允许默认漂移。

### ADR-001：查询引擎自研，而不是引入 Salsa

**背景**：rustc/rust-analyzer 证明查询驱动是增量与 IDE 的正确抽象；但项目约束是零重依赖，Salsa 会引入其运行时、宏与版本耦合。

**选项**：

1. 引入 Salsa；
2. 不做查询，继续“每次全量跑流水线”；
3. 自研精简查询引擎（input/derived、revision、依赖图、取消、并行）。

**决策**：选 3。范围限制在 `x-query`，预算 ≤ 3,000 行；不实现磁盘缓存（由 `.xif` 承担跨会话缓存）。

**理由**：

- 查询模型是架构属性，不能用“以后再加”补；LSP/增量/测试都依赖它。
- 自研可以把“编译阶段”与“查询键”设计成 X 自己的形状，不受 Salsa 数据结构约束。
- 3k 行足以覆盖 memoization/失效/取消/并行；复杂特性（持久化、GC）不需要。

**后果**：

- 正面：零新依赖；可与 `x-base` 的稳定 ID/诊断深度集成；并行策略可控。
- 负面：需要自己处理循环、取消、线程安全；与 Salsa 相比缺少成熟生态与调试工具。
- 风险：查询键设计错误会导致缓存污染；用 debug 依赖审计与差分测试缓解。

**验收**：

- 未改动文件二次 `x check` 零重算（查询计数器证明）。
- 编辑单个文件只重算该文件及其依赖；M3 后细化到 body/item 级。
- 并行与串行输出逐字节一致。
- 取消后 100 ms 内释放 worker。

**重新评估条件**：`x-query` 超过 3k 行，或增量命中率 < 80%，或出现无法定位的缓存一致性 bug。届时先评估“缩减查询粒度/范围”，是否放宽依赖约束需用户明确同意，**不自动引入 Salsa**。

---

### ADR-002：无损 CST，而不是仅保留 AST

**背景**：formatter、LSP、错误恢复、精确诊断都需要 trivia/注释/原始文本；现有 AST 丢失这些信息，`x format` 与 LSP 能力受限。

**选项**：

1. 继续 AST + 旁路 token 流；
2. 用 `rowan`/`roslyn` 式绿树自研；
3. 只做“带 span 的 AST”，不保留 trivia。

**决策**：选 2。`x-syntax` 自研绿树/红树，预算 ≤ 5,000 行。

**理由**：

- 绿树位置无关、可共享，天然支持增量重解析与多版本共存。
- trivia 保留让 formatter 不需要重新猜注释位置。
- 错误恢复树是 LSP 的基本要求；AST 无法表达“部分错误但可继续”的程序。

**后果**：

- 正面：formatter/LSP/诊断统一；增量解析可复用子树。
- 负面：内存占用高于 AST；红树 facade 需要小心父子/偏移一致性。
- 风险：绿树 hash-cons 过度会增加复杂度；先不做全局 hash-cons，只做子树复用。

**验收**：

- `validate_cst` 对全部 examples 与 spec 测试通过（逐字节往返）。
- 任意 fuzz 输入不 panic，且能产出带 `ERROR` 节点的树。
- 编辑单行只重解析所在 item（重解析字节数/节点数可观测）。

**重新评估条件**：CST 内存超过 AST 的 3 倍且无法通过共享/裁剪缓解，或 formatter 仍需要额外 token 流。

---

### ADR-003：FIR 作为“完整冗余”的预编译 IR

**背景**：`DESIGN_GOALS §18` 要求预编译阶段补齐可推导信息，使内部表示“完整而冗余”；现状 HIR 无 span/类型，MIR 重推类型，无法承担该职责。

**选项**：

1. 在 HIR 上增量补类型；
2. 新建 FIR（完全显式、可序列化）；
3. 直接用 MIR 作为预编译产物。

**决策**：选 2。FIR 是类型/效果/决策树/字典实参的唯一权威；`.xif` 与 `x precompile` 都从 FIR 生成。

**理由**：

- HIR 太早（未完成推断），MIR 太晚（已失去高层语义/效果结构）。
- FIR 可同时服务类型检查、独立编译、AI 工具与解释器。
- “完整冗余”意味着消费方不需要再推断；这是 §18 的直接落地。

**后果**：

- 正面：类型只算一次；MIR/XIR 不再 `infer_expr_type`；`.xif` 有稳定来源。
- 负面：FIR 体积大；需要序列化/版本化；设计不当会变成“第二套 AST”。
- 缓解：FIR 只保留语义必需节点；打印/JSON 是视图，不是第二套结构。

**验收**：

- FIR 中不存在 `Unknown`/未解析 `TyId`。
- 同一源文件的 FIR 两次编译逐字节一致（确定性）。
- `.xif` 往返后类型检查结果一致。
- `x precompile --format=json` 可被外部工具解析并还原签名/效果。

**重新评估条件**：FIR 节点种类超过 HIR 的 1.5 倍且无法合并，或序列化体积成为 LSP 瓶颈。

---

### ADR-004：MIR 采用 SSA + phi，而不是继续三地址/可变局部

**背景**：现状 MIR 有 CFG 但无 SSA/phi；优化与寄存器分配只能做局部窥孔，Native 后端最多提升 5 个 GPR。

**选项**：

1. 保留可变局部，补局部优化；
2. 直接重写为 SSA + phi；
3. 用块参数（block arguments）代替 phi。

**决策**：选 2，XIR 层可选择把 phi 降为块参数。SSA 构造用“可变局部 → mem2reg + 支配边界插 phi”。

**理由**：

- SSA 是 SCCP、GVN、LICM、寄存器分配的共同前提。
- phi 比块参数更接近传统编译器教材/LLVM，便于复用算法与调试。
- mem2reg 可复用现有 HIR→MIR 降低逻辑，迁移风险低于“直接生成 SSA”。

**后果**：

- 正面：全局优化与经典寄存器分配成为可能；def-use 明确。
- 负面：SSA 构造/销毁（phi 消除）需要正确实现；调试信息需跟随重命名。
- 风险：address-taken local 无法提升；用 Place/Projection 保留内存语义。

**验收**：

- SSA 验证器对全部 MIR 通过（支配、phi 参数、使用定义）。
- mem2reg 后非 address-taken local 的 `Assign` 消失。
- 同一程序在 SSA 前后解释执行结果一致（差分）。
- Native 后端能消费 SSA 并做线性扫描/图着色寄存器分配（M6）。

**重新评估条件**：SSA 构造在真实代码上产生 > 20% 的 phi 冗余且优化收益不足，考虑改用块参数或区域化 SSA。

---

### ADR-005：Perceus 执行与堆头 RC，而不是 24 字节 XValue

**背景**：`ARCHITECTURE_REVIEW` R2 建议用 24 字节 `XValue` 承载 RC；但 16 字节值布局已渗透 C/Zig/Native 三套代码，改值大小会引发跨后端大迁移。

**选项**：

1. 24 字节 `XValue`（tag + payload + rc）；
2. 16 字节值 + 堆对象头 RC；
3. 完全装箱（所有值都是堆指针）。

**决策**：选 2。`XValue` 保持 16 字节；引用类型 payload 指向带 `{rc, flags, kind, len, drop}` 头的堆对象；`dup/drop` 只作用于引用值。

**理由**：

- 值布局不变，后端/运行时的迁移可以渐进；标量/值类型零 RC 开销。
- RC 与对象生命周期绑定，语义清晰；drop specialization 可按类型生成。
- 24 字节值会让所有寄存器/栈/ABI 代码翻新，收益仅是省一次间接寻址。

**后果**：

- 正面：兼容现有 16 字节假设；RC 只影响堆对象；循环收集器可共用头部。
- 负面：引用值多一次指针间接；小对象（短字符串）有头部开销。
- 缓解：短字符串/小数组后续可做 SSO/内联；头部 32 字节保证 16 字节对齐。

**验收**：

- 无环程序在 `XRT_DEBUG_ALLOC=1` 下零泄漏。
- `dup/drop` 计数与 RC 平衡验证器一致。
- 所有 Tier1 后端通过同一组 RC/生命周期测试。
- 16 字节 `XValue` 的 `size_of` 在 C/Zig/Native 三处静态断言一致。

**重新评估条件**：堆头开销导致小对象基准 > 1.5× 现状，且 SSO/池化无法缓解；届时重新评估“值内 RC”或“分区堆”。

---

### ADR-006：允许任意环；可选 Bacon–Rajan 增量循环收集器

**背景**：Perceus 纯 RC 无法回收环；X 支持 OOP/闭包/可变引用，环是合法程序。`DESIGN_GOALS §3` 写“无 GC/无泄漏”，与“允许环”存在张力。

**选项**：

1. 禁止环（类型系统限制/运行时 panic）；
2. 要求用户用 `weak` 手动断环（Swift 路线）；
3. 可选的非移动、非 STW 增量循环收集器（Bacon–Rajan）；
4. 默认分代 GC（违背 §3）。

**决策**：选 3。默认关闭；启用时只对 `CYCLE_CANDIDATE` 对象做增量 trial deletion；值类型与无环路径零开销。同步提出 §3 的澄清措辞（§4.10），但不代改宪法。

**理由**：

- 禁止环会排除大量合法 OOP/闭包程序；`weak` 把负担转给用户且易泄漏。
- Bacon–Rajan 与 RC 共用头部/drop 函数，增量、非移动，符合“无 STW”的延迟目标。
- 默认关闭保证无环程序与纯 Perceus 完全一致；需要环的程序显式付费。

**后果**：

- 正面：语言可安全支持环；默认路径无额外成本；与 §3 的“确定性延迟”兼容（增量切片）。
- 负面：收集器实现复杂；需要根集合/安全点/并发正确性；drop 可能执行用户代码。
- 风险：收集器 bug 导致 use-after-free；用保守标记 + ASan/Valgrind + 压力测试缓解。

**验收**：

- 环形链表/自引用闭包/双向图在开启收集器时 RSS 有界（N 次分配后不线性增长）。
- 关闭收集器时同一程序泄漏可复现（对照测试）。
- 收集器开启时全部测试通过 ASan/Valgrind；p99 切片 < 1 ms。
- §3 澄清建议提交用户评审；未确认前文档明确标注“设计提案，待宪法澄清”。

**重新评估条件**：收集器无法在 1 ms 切片内完成增量工作，或与并发运行时根集合无法安全集成；届时退回“`weak` + 文档化泄漏”或重新讨论 GC 约束。

---

### ADR-007：效果 lowering 采用 evidence passing，one-shot 默认

**背景**：`requires`/`needs`/`given` 是语言核心；现状 HIR→MIR 直接擦除 effect/trait。需要可预测、与 Perceus 兼容的 lowering。

**选项**：

1. 解释器式 handler 栈（运行时查找）；
2. CPS 全变换；
3. evidence passing（字典参数）+ one-shot continuation；
4. 单态化所有 handler。

**决策**：选 3。默认 one-shot；`multi` 显式标注后采用 CPS/栈复制。

**理由**：

- evidence passing 把 handler 变成普通参数，调用点可内联/去虚化，性能可预测。
- one-shot 覆盖绝大多数 async/exception-like 用法；multi-shot 是少数，显式付费。
- 与类型类字典共用机制，减少两套 lowering。

**后果**：

- 正面：效果与 trait 统一；FIR 显式字典；后端无需理解效果语义。
- 负面：签名变长（证据参数）；multi-shot 需要栈复制/CPS，平台相关。
- 风险：evidence 传递错误会导致 handler 错配；用 FIR 验证器（证据类型匹配）缓解。

**验收**：

- 所有效果测试在 Tier1 后端通过；one-shot 的 resume 二次调用在 debug 下报错。
- handler 嵌套/转发/取消测试通过。
- 效果调用的生成代码无运行时字典查找（单态化后）。

**重新评估条件**：one-shot 性能不足以覆盖主流 async 负载，或 multi-shot 使用率 > 20%；届时评估混合方案。

---

### ADR-008：自研最小方言框架，而不是单体 LIR

**背景**：现有 LIR 是结构化 C 树，无法承载类型/SSA/legality；MLIR 证明方言化可以共享降低又保持验证边界，但引入 MLIR 违反零重依赖。

**选项**：

1. 继续扩展 LIR；
2. 自研最小方言框架；
3. 引入 MLIR。

**决策**：选 2。实现 Context/Op/Region/Block/Value/Type/Location + verifier + conversion + pass manager，预算 ≤ 8,000 行；不追求 MLIR 的全部特性。

**理由**：

- 多后端需要共享的低层表示与 legality 边界；单体 LIR 会继续复制语义。
- 最小核心足以覆盖 X 的六类方言；复杂特性（pattern rewrite  DSL、字节码）不需要。
- 自研可与 `x-abi`/`x-query` 深度集成。

**后果**：

- 正面：后端只做合法化/发射；验证器边界清晰；IR 可打印/可测试。
- 负面：需要自己实现 conversion/verifier；初期生产力低于直接改 LIR。
- 风险：范围蔓延成“重造 MLIR”；用预算与方言清单控制。

**验收**：

- `x.core`/`x.rc`/`x.abi` 三类方言的 verifier 全覆盖。
- 非法 op 在 conversion 中报错（不静默跳过）。
- `--print-ir-after-all` 输出可 diff；同一模块两次打印一致。

**重新评估条件**：XIR 超过 8k 行，或方言数量/转换规则复杂度接近 MLIR 子集；届时先缩减方言，是否放宽依赖需用户同意。

---

### ADR-009：后端分级 + ABI 一致性套件

**背景**：10+ 后端平权导致语义漂移（Java 字符串比较 bug）、运行时重复、维护成本高；CLI 里的巨型 `match` 无法持续。

**选项**：

1. 继续所有后端平权；
2. 分级（Tier1 三个、Tier2 其余）+ 共享 ABI/源码基础设施 + 一致性套件；
3. 只保留 Tier1，删除 Tier2。

**决策**：选 2。Tier1 = Native/Zig/LLVM-text；Tier2 = C/Rust/TS/JS/JVM/.NET/Python/Swift/Erlang；Tier2 共享 `x-codegen-source`，只要求语义正确/可移植/可调试。

**理由**：

- 资源有限，必须把“生产级”与“生态覆盖”分开。
- 一致性套件把语义漂移变成 CI 失败，而不是用户 bug。
- 共享 ABI/源码基础设施降低新增后端成本。

**后果**：

- 正面：维护焦点明确；Tier2 可快速覆盖生态；漂移可检测。
- 负面：Tier2 性能/调试能力有限；需要明确文档说明支持级别。
- 风险：Tier2 长期不达标成为负担；用“冒烟 + 一致性 + 定期审计”控制。

**验收**：

- 全部 Tier1 通过完整语义/一致性/基准套件。
- Tier2 通过冒烟 + 一致性套件（允许已知差异清单，必须显式）。
- 任一后端语义测试失败阻断合并。
- `x-abi` 是布局/调用约定的唯一来源（无重复常量）。

**重新评估条件**：Tier2 维护成本超过总预算 30%，或某后端连续两个版本无法通过一致性套件；届时降级/移除该后端。

---

### ADR-010：`.xif` 接口文件与模块级增量

**背景**：现状无接口文件、无独立编译、`run`/`check`/`compile` 流水线形状不同；LSP 无法只重算受影响模块。

**选项**：

1. 全程序编译（每次从源码开始）；
2. 仅内存查询缓存（会话内增量）；
3. `.xif` 接口文件 + 内容哈希 + 模块级增量。

**决策**：选 3。`.xif` 携带签名/效果/borrow/实例/布局；二进制规范 + JSON 导出；M3 单 crate 往返，M5 跨 crate。

**理由**：

- 独立编译是规模化生态与 LSP 的前提；仅内存缓存无法跨进程/跨会话。
- 接口文件让“类型信息只算一次”跨 crate 成立。
- 内容哈希 + item 指纹支持细粒度失效。

**后果**：

- 正面：模块级增量；跨 crate 类型/实例复用；AI 工具可读。
- 负面：格式版本/兼容性负担；布局哈希不一致会阻断链接。
- 风险：接口文件与实现不一致；用“生成时校验 + 加载时验证 + 差分测试”缓解。

**验收**：

- 单 crate `.xif` 写入/读回后类型检查结果一致。
- 修改一个不影响签名的函数体，依赖 crate 不重算类型。
- 修改签名，依赖 crate 只重算受影响 item。
- 布局哈希不匹配时链接报明确错误。

**重新评估条件**：`.xif` 体积/加载时间成为瓶颈，或格式版本迁移频繁；届时评估压缩/分片，不放弃接口文件本身。

---

### ADR-011：泛型/类型类——字典传递为语义，单态化为优化

**背景**：现状泛型仅以字符串 `type_params` 传到后端，trait/impl 在 HIR→MIR 被擦除；没有单态化，也没有字典。

**选项**：

1. 纯单态化（像 C++/Rust 的 mono）；
2. 纯字典传递（像 Haskell）；
3. 字典传递为语义 + 单态化/特化为优化。

**决策**：选 3。FIR 显式字典实参；MIR 的 monomorphization 对可达实例生成专用 body；多态递归保守回退字典。

**理由**：

- 纯单态化会导致代码膨胀/编译爆炸，且多态递归无法完全展开。
- 纯字典传递性能不可预测，热路径需要去虚化。
- 混合方案兼顾语义完整性与性能；`.xif` 可携带实例表。

**后果**：

- 正面：泛型/ trait 语义完整；热路径可去字典；跨 crate 实例复用。
- 负面：两套路径（dict/mono）需要一致性测试；编译时间增加。
- 风险：单态化爆炸；用实例去重、阈值、按需单态化控制。

**验收**：

- 泛型函数在 Tier1 后端结果正确；单态化后无字典参数。
- 多态递归回退字典并给出提示，不报 ICE。
- 跨 crate 实例在 `.xif` 中可复用。

**重新评估条件**：单态化导致编译时间/代码体积超过阈值（如 2×），或字典路径性能差距 < 10%；届时调整默认策略。

---

### ADR-012：闭包一等表示与 ABI

**背景**：现状 HIR lambda → MIR `Null`，闭包端到端缺失；高阶函数/回调/async 都依赖闭包。

**选项**：

1. 闭包 = 函数指针 + 手动传递环境（用户可见）；
2. 闭包 = 堆对象 `{fn_ptr, env}`，env 带 RC/drop；
3. 闭包 = 字典（trait object）。

**决策**：选 2。闭包是引用类型；环境对象带 `XrtHeader`；调用 ABI 固定 env 为第 0 个参数；捕获按 place 分析。

**理由**：

- 一等闭包是高阶函数/效果/async 的基础；用户不应手动拆环境。
- 与 Perceus 共用 RC/drop；与 `x-abi` 统一调用约定。
- 字典是“类型类”的表示，不应与闭包混用（避免两套语义纠缠）。

**后果**：

- 正面：闭包可存储/传递/跨线程（需 Send）；drop 自动。
- 负面：每次闭包构造分配环境；间接调用难内联。
- 缓解：逃逸分析 + 栈分配/内联；单态化后直接调用。

**验收**：

- 闭包捕获值/引用/可变引用的语义测试通过。
- 闭包跨函数/跨线程（Send）测试通过；非 Send 捕获编译错误。
- 闭包 drop 无泄漏；循环自引用闭包可由可选收集器回收。

**重新评估条件**：闭包分配成为基准瓶颈且逃逸分析无法消除；届时评估“环境内联到值”或“去虚化”。

---

## 第 7 章 目标 crate 结构与依赖图

### 7.1 目标 crate 清单

| Crate | 职责 | 关键依赖 |
|---|---|---|
| `x-base` | Symbol/TyId/DefId/Span/Diagnostic/哈希/序列化原语 | 无（仅 std） |
| `x-query` | 查询引擎：input/derived、revision、依赖图、取消、并行 | `x-base` |
| `x-syntax` | 词法、CST 绿树/红树、错误恢复、增量重解析、formatter | `x-base`、`x-query` |
| `x-semantic` | HIR、名字解析、类型/效果推断、trait 求解、FIR、`.xif` | `x-base`、`x-syntax`、`x-query` |
| `x-mir` | SSA CFG、Perceus、优化管、验证器、闭包转换、单态化 | `x-semantic` |
| `x-xir` | 方言框架、verifier、conversion、pass manager、结构化控制流 | `x-mir`、`x-abi` |
| `x-abi` | 布局、调用约定、TargetSpec、运行时符号/内建枚举 | `x-base` |
| `x-codegen` | `Backend` trait、registry、共享发射工具 | `x-xir`、`x-abi` |
| `x-codegen-source` | Tier2 共享：命名/转义/shim/source map/结构化输出 | `x-codegen` |
| `x-codegen-native` | Native 后端（x86_64/AArch64/RISC-V） | `x-codegen`、`x-abi` |
| `x-codegen-zig` | Zig 源码后端 | `x-codegen` |
| `x-codegen-llvm` | LLVM 文本 IR 后端 | `x-codegen` |
| `x-codegen-{c,rust,typescript,java,csharp,python,swift,erlang}` | Tier2 后端 | `x-codegen-source` |
| `x-runtime` | 运行时构建/链接描述；C 源码在 `library/runtime` | `x-abi` |
| `x-driver` | Session/查询编排、流水线、后端选择、链接 | 全部 |
| `x-interpreter` | AST/FIR 解释器；差分 oracle | `x-semantic`、`x-abi` |
| `x-lsp` | LSP 服务 | `x-driver`、`x-query` |
| `x-cli` | 参数/IO/退出码；二进制 `x` | `x-driver` |
| `x-syntax-gen` | 编辑器语法生成 | `x-syntax`（token 模型） |
| `x-test-integration` | 集成/规格/差分测试 | `x-driver` |
| `x-stdlib` | 标准库（X 源码） | 运行时接口 |

### 7.2 现有 crate 的处置

| 现有 | 目标 | 处置 |
|---|---|---|
| `x-lexer` | `x-syntax::lexer` | 合并；`logos` 保留为内部实现 |
| `x-parser` | `x-syntax::parser` | 合并；AST facade 兼容旧接口，逐步迁移 |
| `x-hir` | `x-semantic::hir` | 合并；消除 HIR→typechecker 反向依赖 |
| `x-typechecker` | `x-semantic::typeck` | 合并；旧检查器保留 feature flag 直到对齐 |
| `x-mir` | `x-mir` | 原地重写（SSA + Perceus），保留 crate 名 |
| `x-lir` | `x-xir` | 迁移后退役；`Program/Declaration` 映射为 `x.core` |
| `x-codegen` | `x-codegen` | 保留；删除 `xir.rs` 别名，XIR 定义移出 |
| `x-codegen-*` | 同名 | 改为消费 `x-xir` + `x-abi`；Tier2 共享 `x-codegen-source` |
| `tools/x-cli/src/pipeline.rs` | `x-driver` | 逻辑迁入 driver；CLI 变薄 |
| `x-interpreter` | `x-interpreter` | 改接 FIR，作为差分 oracle |
| 新增 | `x-base`、`x-query`、`x-abi`、`x-runtime`、`x-codegen-source` | 基础/查询/ABI/运行时/源码后端共享 |

### 7.3 依赖方向（严格无环）

```mermaid
flowchart BT
  BASE["x-base"]
  QUERY["x-query"] --> BASE
  SYNTAX["x-syntax"] --> BASE
  SYNTAX --> QUERY
  ABI["x-abi"] --> BASE
  SEM["x-semantic"] --> SYNTAX
  SEM --> QUERY
  SEM --> BASE
  MIR["x-mir"] --> SEM
  XIR["x-xir"] --> MIR
  XIR --> ABI
  CG["x-codegen"] --> XIR
  CG --> ABI
  CGS["x-codegen-source"] --> CG
  NATIVE["x-codegen-native"] --> CG
  ZIG["x-codegen-zig"] --> CG
  LLVM["x-codegen-llvm"] --> CG
  TIER2["x-codegen-c/rust/js/jvm/net/..."] --> CGS
  RT["x-runtime"] --> ABI
  DRV["x-driver"] --> NATIVE
  DRV --> ZIG
  DRV --> LLVM
  DRV --> TIER2
  DRV --> RT
  DRV --> SEM
  DRV --> MIR
  DRV --> XIR
  INTERP["x-interpreter"] --> SEM
  INTERP --> ABI
  LSP["x-lsp"] --> DRV
  CLI["x-cli"] --> DRV
  TEST["x-test-integration"] --> DRV
```

规则：

1. `x-base` 是唯一根；不得依赖任何 X crate。
2. `x-syntax` 不依赖 `x-semantic`；`x-semantic` 不依赖 `x-mir`；`x-mir` 不依赖 `x-codegen-*`。
3. 后端只依赖 `x-codegen`/`x-codegen-source`/`x-xir`/`x-abi`，不依赖 driver/CLI。
4. `x-driver` 是唯一可以“知道所有后端”的 crate；CLI/LSP 只依赖 driver。
5. 循环依赖在 CI 用 `cargo metadata` + 自定义检查阻断；`x-codegen` 不得反向依赖具体后端。

### 7.4 工作区布局

```text
compiler/
  x-base/ x-query/ x-syntax/ x-semantic/ x-mir/ x-xir/ x-abi/
  x-codegen/ x-codegen-source/ x-codegen-{native,zig,llvm,...}/
  x-runtime/ x-driver/ x-interpreter/ x-test-integration/
library/
  stdlib/            # X 源码标准库
  runtime/           # xrt.c/xrt.h（语义权威）
tools/
  x-cli/ x-lsp/ x-syntax-gen/
docs/
  architecture/      # 本文档
```

`x-runtime` 是 Rust 构建/链接描述 crate：它负责定位/编译 `library/runtime/xrt.c`、暴露 `RuntimeLib`（头文件路径、源文件、链接标志、特性宏），供 driver 与后端使用；C 源码仍在 `library/runtime`，不放进 Cargo 源树。

---

## 第 8 章 迁移路线 M0–M6

### 8.1 总体策略

- **绞杀者模式**：每个阶段的新实现放在 feature flag 后；旧流水线保持可用，`examples/` 与全量测试始终可编译运行。
- **MVP = M1–M4**：查询骨架 + 无损 CST + FIR + SSA MIR + Perceus 执行 + Native/Zig 两个 Tier1 后端。XIR 方言框架（M5）在 MIR 稳定后启动；Tier2 后端不在关键路径上。
- **估算口径**：按 1 名全职资深编译器工程师计；兼职/并行开发按 2–4 倍日历时间。周期是量级估计，不是承诺。
- **go/no-go 门禁**：每阶段验收不达标不进入下一阶段；允许缩减 scope（Tier2、SIMD、AArch64 可整体后移），不允许降低正确性标准。

### 8.2 阶段表

| 阶段 | 周期 | 交付 | 验收标准（可测量） | 回滚 |
|---|---|---|---|---|
| **M0 基线冻结** | 1–2 周 | ADR 评审通过；CI/基准门禁；文档权威清理；查询/IR 接口草签 | 全量测试与基准可复现；`bench.py --enforce` 基线记录；`git status` 仅文档改动 | 不涉及代码，无回滚 |
| **M1 查询骨架** | 3–5 周 | `x-base`/`x-query`/`x-driver`；包装现有 parse→typecheck→HIR→MIR→LIR | 未改动文件二次 `x check` 零重算；编辑单文件只重算该文件及依赖（body 级在 M3）；并行=串行输出；取消 100 ms 内生效 | feature flag 关闭，回到旧 `pipeline.rs` |
| **M2 无损语法** | 4–6 周 | `x-syntax` 绿树/红树、错误恢复、formatter；AST facade 兼容旧 parser | CST 逐字节往返；fuzz 不 panic；单行编辑只重解析所在 item；formatter 注释/空行保留 | 旧 parser 仍为默认；CST 仅 `--emit cst` |
| **M3 FIR 与接口文件** | 6–8 周 | `x-semantic` 合一类型检查、效果 elaboration、FIR、`.xif` 单 crate 往返 | 删除 `Dynamic≈any`；全部负例按预期拒绝；FIR 无 `Unknown`；`.xif` 往返类型一致；确定性输出 | 旧 typechecker 并行运行；FIR 只用于 `x precompile` |
| **M4 MIR 2.0 + Perceus** | 8–12 周 | SSA MIR、验证器、Perceus 六步、可回收运行时、闭包转换 | 无环程序零泄漏（debug allocator）；RC 平衡验证器全绿；闭包/效果测试通过；现有 examples 全部可运行 | 旧 MIR/LIR 路径保留；新路径按目标/特性开关 |
| **M5 XIR + 后端契约** | 8–12 周 | `x-xir` 方言、`Backend` trait、`x-abi`、一致性套件；Tier1 迁移 | 所有 Tier1 通过一致性套件；`x-abi` 为唯一布局来源；非法 op 报错；结构化回退状态机 | 旧 `CodeGenerator` 适配器保留；后端逐个切换 |
| **M6 性能与工具链** | 持续 | Native SSA+寄存器分配+SIMD；AArch64/Windows ARM64 评估；LSP/DWARF/JSON；fuzz | Native 达到 Zig 同档（体素 ≤1.5× C）；LSP p95 <100 ms；DWARF 行表正确；CI 门禁 | 性能 pass 可独立关闭 |

### 8.3 各阶段详细说明

#### M0 基线冻结（1–2 周）

- 评审并接受/修订 12 篇 ADR；冻结“本文为设计权威、ARCHITECTURE_REVIEW 为现状事实”的文档关系。
- 建立基准基线：体素内核、Benchmark Game、编译时延、增量时延；记录机器/工具链版本。
- CI 增加：`cargo test`、examples 冒烟、`bench.py --enforce`（阈值先宽松）、文档链接检查。
- 产出：`docs/architecture/` 三份文档；ADR 评审记录；基准报告模板。

**退出标准**：基线可重复；所有 ADR 有明确状态（接受/修改/拒绝）；没有未记录的宪法冲突。

#### M1 查询骨架（3–5 周）

- `x-base`：Interner/Span/Diagnostic/哈希。
- `x-query`：input/derived、revision、依赖图、取消、固定线程池。
- `x-driver`：Session、`check`/`compile` 的查询编排；CLI 只做参数/IO。
- 包装现有流水线：`parse(FileId)`、`typecheck(CrateId)`、`hir(CrateId)`、`mir(CrateId)`、`lir(CrateId)` 各成为查询。

**退出标准**：

- 查询计数器显示：未改动文件二次 `x check` 的 derived 查询重算数为 0。
- 编辑一个文件，只有该文件及其依赖重算；其他文件缓存命中（body 级细化在 M3）。
- 并行 8 线程与单线程输出逐字节一致。
- 取消后 worker 在 100 ms 内退出。

**风险**：把“全 crate 类型检查”粗粒度查询包装后，增量粒度不足。缓解：M1 先证明“文件级零重算”，M3 再细化到 body/item。

#### M2 无损语法（4–6 周）

- `x-syntax`：lexer（可复用 `logos`）、递归下降 + Pratt、绿树/红树、错误恢复、CST formatter。
- 增量：token diff + 子树复用；失败回退整文件重解析。
- AST facade：让现有 `x-hir`/`x-typechecker` 继续工作，逐步迁移。

**退出标准**：

- 全部 examples/spec 的 CST 逐字节往返。
- 100 万次 fuzz 输入无 panic、无无限循环。
- 单行编辑的重解析字节数 < 文件的 10%（大文件基准）。
- formatter 对注释/空行/尾随逗号保留，round-trip 稳定（format 两次结果相同）。

**风险**：绿树内存膨胀。缓解：不做全局 hash-cons；只复用未变化子树；必要时裁剪 trivia 视图（保留原文引用）。

#### M3 FIR 与接口文件（6–8 周）

- `x-semantic`：HIR、名字解析、合一、双向检查、trait 约束、效果行、FIR。
- `.xif`：单 crate 写入/读回；内容哈希；JSON 导出。
- `x precompile`：FIR JSON 最小版本。
- 删除 `Dynamic` 通配；旧 typechecker 以 feature flag 并行运行做差分。

**退出标准**：

- 类型系统负例（应拒绝）与正例（应通过）全部符合预期；`Dynamic` 不再通配。
- FIR 中无 `Unknown`/未解析类型；两次编译逐字节一致。
- `.xif` 往返后签名/效果/实例一致。
- 旧/新检查器在 examples 上的诊断差异有清单，且每项有解释。

**风险**：类型系统重写引入回归。缓解：旧检查器并行、差分测试、按模块逐个切换。

#### M4 MIR 2.0 + Perceus（8–12 周）

- SSA MIR：Place/Projection、phi、支配树、mem2reg、验证器。
- Perceus 六步：borrow 推断、dup/drop、reuse、drop specialization、RC elision、原子性。
- 运行时：堆头 RC、可回收分配器、调试分配器；可选循环收集器（后期）。
- 闭包转换、效果 MIR 降级、单态化。
- Native/Zig 先消费新 MIR（可经临时 XIR 或直接）。

**退出标准**：

- 无环程序在 `XRT_DEBUG_ALLOC=1` 下零泄漏；RC 平衡验证器全绿。
- 全部 examples 可运行；spec 测试通过率不低于基线。
- 闭包捕获/跨线程/循环自引用测试通过；循环收集器开启时 RSS 有界（若启用）。
- 性能不回归：现有基准下降不超过 10%（允许先慢后快）。

**风险**：Perceus 正确性是全项目最高风险。缓解：验证器 + 调试运行时 + 差分 + 分类型开启；必要时先只对引用类型启用，标量/字符串走保守路径。

#### M5 XIR + 后端契约（8–12 周）

- `x-xir`：Context/Op/Region/Block/Value、六类方言、verifier、conversion、pass manager。
- `x-abi`：布局/调用约定/TargetSpec；生成 C/Zig 常量。
- `Backend` trait + registry；Tier1 Native/Zig/LLVM-text 迁移；Tier2 适配器。
- 结构化控制流：relooper + 状态机回退。
- 一致性套件接入 CI。

**退出标准**：

- 所有 Tier1 通过语义/一致性套件；Tier2 通过冒烟 + 一致性（允许显式差异清单）。
- 非法 op 在 conversion 中报错；`--print-ir-after-all` 确定性。
- `x-abi` 是唯一布局来源：C/Zig/Rust 静态断言一致；无重复常量。
- 结构化转换对不可归约 CFG 走状态机，不静默失配。

**风险**：XIR 范围蔓延。缓解：只实现六类方言；conversion 只支持 X 需要的 pattern；预算 8k 行。

#### M6 性能与工具链（持续）

- Native：SSA 上的线性扫描/图着色寄存器分配、指令选择、SIMD（按目标特性而非宿主）、调用约定优化。
- AArch64 完善；Windows ARM64 评估。
- LSP：增量诊断/跳转/补全/重命名；formatter 稳定。
- DWARF/source map；`x explain`；JSON 诊断。
- fuzz：parser/typechecker/MIR/XIR；差分/一致性套件扩展。
- 基准门禁：体素、Benchmark Game、编译时延/增量时延。

**退出标准**：

- Native 在体素内核上 ≤1.5× C（与 Zig 同档）；Benchmark Game 不明显退化。
- LSP p95 响应 <100 ms（大文件编辑）。
- DWARF 行表可被 gdb/lldb 正确解析；断点命中源码行。
- 连续 7 天 fuzz 无新崩溃。

### 8.4 关键路径与并行

```mermaid
flowchart LR
  M0["M0 基线"] --> M1["M1 查询"]
  M1 --> M2["M2 CST"]
  M1 --> M3["M3 FIR"]
  M2 --> M3
  M3 --> M4["M4 SSA+Perceus"]
  M4 --> M5["M5 XIR+后端"]
  M5 --> M6["M6 性能/工具"]
```

- M2 与 M3 可在 M1 后并行（CST 与类型系统相对独立；FIR 需要 HIR，但 HIR 可先基于旧 parser）。
- M4 是最大瓶颈；M5 的 XIR 设计可在 M4 期间预研/原型，但默认路径必须等 M4 稳定。
- Tier2 后端迁移可在 M5 后并行，不阻塞 M6 性能。

### 8.5 资源与排期

| 角色 | M0–M4（MVP） | M5–M6 |
|---|---|---|
| 编译器前端/类型 | 1 FTE | 0.5 FTE |
| 中端/Perceus | 1 FTE | 1 FTE |
| 后端/Native | 0.5 FTE | 1 FTE |
| 工具链/LSP | 0.25 FTE | 1 FTE |
| 测试/基础设施 | 0.25 FTE | 0.5 FTE |

- 单人全职：MVP 约 22–33 周（不含缓冲）；加 30% 缓冲约 29–43 周。
- 两人并行（前端 + 中端/后端）：MVP 约 14–20 周；仍需 1 人维护旧流水线与测试。
- 兼职：按 2–4 倍日历时间估算；不建议在 M4 期间频繁切换人员。

### 8.6 每阶段门禁与回滚

- 门禁：验收指标全部通过 + 无 P0 回归 + 文档更新；由至少一名未参与实现的评审者签字。
- 回滚：feature flag 关闭新路径；旧路径保持可编译；新 crate 保留但不默认启用。
- 若 M3/M4 连续两个迭代未达门禁：缩减 scope（如先只支持单 crate、先只对引用类型做 Perceus），不降低“无错误代码”标准。

---

## 第 9 章 风险与缓解

| # | 风险 | 概率 | 影响 | 缓解 | 触发条件 |
|---|---|---|---|---|---|
| 1 | Perceus 正确性（漏 drop/重复 drop/use-after-free） | 高 | 极高 | RC 平衡验证器、debug 分配器、差分测试、分类型开启、ASan/Valgrind | 任一 RC 断言失败 |
| 2 | 类型系统重写回归 | 高 | 高 | 旧检查器并行、差分、负例库、按模块切换 | examples 诊断差异未解释 |
| 3 | 自研基础设施超支 | 中 | 高 | 行数预算（query 3k/CST 5k/XIR 8k）、接口先冻结、每月评审 | 超预算 20% |
| 4 | CST 内存/性能 | 中 | 中 | 子树复用、不做全局 hash-cons、trivia 视图裁剪 | 内存 > AST 3× |
| 5 | FIR 变成第二套 AST | 中 | 中 | FIR 只保留语义节点；打印/JSON 是视图；节点种类评审 | FIR 节点 > HIR 1.5× |
| 6 | XIR 重造 MLIR | 中 | 高 | 六类方言清单、conversion 最小集、预算硬门禁 | 超 8k 行或方言 > 8 |
| 7 | 后端矩阵膨胀 | 高 | 中 | Tier 分级、Tier2 冒烟+一致性、定期审计/降级 | Tier2 维护 > 30% 预算 |
| 8 | Native 性能回退 | 中 | 高 | SSA/regalloc 优先于 SIMD；体素/游戏基准门禁；可关闭新 pass | 基准下降 > 10% |
| 9 | 循环收集器复杂/暂停 | 中 | 高 | 默认关闭、保守标记、增量切片、压力/暂停门禁 | p99 > 1 ms 或 ASan 失败 |
| 10 | `DESIGN_GOALS §3` 张力 | 高 | 中 | §4.10 澄清建议；默认关闭；文档显式记录；不代改宪法 | 用户未确认前保持“提案”状态 |
| 11 | 测试 oracle 漂移（解释器 vs 编译后端） | 高 | 高 | 统一 FIR 语义；差分套件；不一致即阻断 | 任一差分失败 |
| 12 | 跨平台/交叉编译错误 | 中 | 中 | `x-abi` 单一来源；目标特性而非宿主特性；CI 矩阵 | 目标运行失败/非法指令 |
| 13 | 范围蔓延/AI 生成代码质量 | 中 | 中 | ADR 门禁；每阶段 scope 冻结；review + 测试 | 新增未排期特性 |
| 14 | 排期/人员不足 | 中 | 高 | MVP 优先；Tier2/AArch64/SIMD 可后移；预算缓冲 30% | 连续两迭代延期 |

### 9.1 最高风险：Perceus

Perceus 同时涉及类型、控制流、所有权、运行时与后端，是“正确性一旦错就很难定位”的典型。缓解组合必须是**多层**的：

1. **编译期**：borrow 推断 + RC 平衡验证器 + 借用线性验证器；每 pass 后运行（debug/CI）。
2. **运行时**：debug 分配器记录分配/释放栈；`XRT_DEBUG_ALLOC=1` 检测 double free/leak；release 下 RC 头部断言（可选）。
3. **测试**：差分（解释器 vs Tier1）、环形/闭包/异常路径、随机程序生成（fuzz + 结构化生成）。
4. **渐进启用**：先对引用类型启用 Perceus，标量/字符串走保守路径；先单线程后并发；先无环后环。
5. **可回滚**：feature flag 关闭新 Perceus，回到 arena/旧路径（仅用于定位，不作为长期方案）。

### 9.2 宪法张力管理

- 本文明确记录 §3 与 ADR-006 的张力；不静默修改宪法。
- 在用户确认澄清措辞前，循环收集器标记为“可选实验特性”，不作为默认构建的一部分。
- 若用户拒绝澄清，备选方案：默认禁止环（编译期检测/运行时 panic）或要求 `weak`；两者都需重新评估 ADR-006。

### 9.3 组织风险

- **知识集中**：Perceus/XIR 各只有一人理解 → 强制设计文档 + 交叉 review + 每阶段演示。
- **旧流水线维护**：绞杀者模式要求旧路径继续工作 → 预留 20% 时间修旧 bug，不全部投入新架构。
- **基准环境漂移**：机器/工具链变化导致不可比 → 记录 CPU/OS/Zig/Rust 版本；CI 固定 runner。

---

## 第 10 章 测试、基准与验证策略

### 10.1 测试金字塔

| 层 | 内容 | 频率 |
|---|---|---|
| 单元测试 | lexer/parser/typeck/MIR pass/XIR verifier 的细粒度断言 | 每次提交 |
| 规格测试 | TOML：`source`、`exit_code`、`compile_fail`、`error_contains`、`spec` 链接 | 每次提交 |
| 集成测试 | examples + 多文件/模块/标准库 | 每次提交 |
| 差分测试 | 解释器（FIR）vs Tier1 后端；跨后端 | 每次提交/夜间 |
| 不变量测试 | RC 平衡、借用线性、SSA、XIR legality | 每次提交（debug） |
| Fuzz | parser/CST、typechecker、MIR、XIR | 夜间/持续 |
| 基准 | 体素、Benchmark Game、编译/增量时延 | 每次合并/夜间 |
| 调试信息 | DWARF 行表/断点/变量 | 每次合并 |

### 10.2 规格测试

TOML 示例：

```toml
[[case]]
name = "perceus_closure_capture"
source = """
let f = (x: Int) => (y: Int) => x + y
let g = f(1)
println(g(2))
"""
exit_code = 0
stdout = "3\n"
spec = ["§3", "§18"]
```

- `compile_fail = true` + `error_contains` 用于负例（类型错误、借用冲突、效果未处理）。
- `spec` 链接到 `SPEC.md`/`docs/` 章节；新增语言特性必须带规格测试（CLAUDE.md 要求）。
- 测试运行器只真正执行 Tier1 后端；Tier2 用“编译成功 + 冒烟运行”或显式跳过清单。

### 10.3 差分执行

- **oracle**：`x-interpreter` 改接 FIR，作为语义基准；对同一程序，解释器与每个 Tier1 后端比较 stdout/stderr/退出码/副作用顺序。
- **跨后端**：同一程序在 Native/Zig/LLVM-text 上比较；浮点用相对/绝对容差；字符串/集合输出排序后比较。
- **差分失败处理**：阻断合并；最小化复现；先修 oracle 或后端，禁止“已知差异”长期白名单（必须有 issue + 到期日）。

### 10.4 内存与 Perceus 验证

| 检查 | 方法 | 门禁 |
|---|---|---|
| 无环零泄漏 | `XRT_DEBUG_ALLOC=1` 统计分配/释放；进程退出时未释放数 == 0 | 全部 examples/spec |
| double free/use-after-free | ASan（Linux/macOS）、Valgrind（Linux）、Windows Debug Heap | 夜间/合并前 |
| RC 平衡 | MIR 验证器数据流；每 pass 后 | debug/CI |
| 借用线性 | MIR 验证器：borrow 不超 owner 生命周期 | debug/CI |
| 环形回收 | 环形链表/自引用闭包/双向图；N 次分配后 RSS 有界 | 收集器开启时 |
| 收集器关闭对照 | 同一程序泄漏可复现（RSS 线性增长） | 文档化测试 |
| 暂停时间 | 收集器切片 p99 < 1 ms | 启用收集器时 |
| 并发 RC | 多线程共享/actor 消息压力测试；TSan | 夜间 |

### 10.5 IR 验证器测试

- 每个 pass 的**负例**：手工构造非法 MIR/XIR（未定义值、phi 参数不匹配、RC 不平衡、非法 op），断言验证器报错。
- 每个 pass 的**正例**：真实程序 + 随机程序，断言验证通过且语义不变。
- `--verify-ir` 在 release 可选；CI 始终开启。
- 验证器错误信息包含：pass 名、函数/块、值 ID、span。

### 10.6 查询/增量测试

- 计数器：`queries_total`、`queries_recomputed`、`cache_hits`；测试断言具体数字（如“未改动文件重算 = 0”）。
- 随机编辑序列：对同一文件做 N 次随机编辑，比较“增量结果”与“全量重算结果”逐字节一致。
- 取消：发起长查询后立即取消，断言 100 ms 内返回 `Cancelled` 且无泄漏线程。
- 并行：8 线程 vs 单线程，结果/诊断顺序一致。

### 10.7 Fuzz

| 目标 | 输入 | 断言 |
|---|---|---|
| Parser/CST | 随机字节/变异源码 | 不 panic、不超时、CST 往返一致（对合法输入） |
| Typechecker | 语法合法但类型任意的程序 | 不 ICE；错误有 span；终止 |
| MIR | 随机 FIR/程序 | SSA/RC 验证器通过或报用户错误；不生成错误代码 |
| XIR | 随机 op/region | verifier 不 panic；非法 op 报错 |
| 后端 | 小型随机程序 | 与解释器差分一致（Tier1） |

### 10.8 基准与门禁

| 基准 | 指标 | 门禁 |
|---|---|---|
| 体素内核（28 个） | 运行时间 vs C | Zig ≤1.5×；Native 逐步达到 ≤1.5× |
| Benchmark Game（10 个） | 运行时间/内存 | 不低于基线 10% |
| 编译时延 | `x check`/`x compile` 冷/热 | 冷编译不退化 > 20%；热（增量）显著优于冷 |
| 增量时延 | 单函数编辑到诊断 | p95 < 100 ms（LSP 场景） |
| 二进制大小 | 典型程序 | 记录趋势；无硬门禁（Tier2 可较大） |
| 收集器暂停 | p99 切片 | < 1 ms（启用时） |

- `bench.py --enforce` 接入 CI；阈值先宽松，M6 收紧。
- 基准环境固定：CPU 型号/OS/编译器版本写入报告；跨环境比较需标注。

### 10.9 调试信息测试

- 编译带 `-g` 的程序，用 `gdb`/`lldb` 批处理：
  - 断点命中源码行；
  - `backtrace` 显示 X 函数名/行号；
  - 变量值可读（标量/字符串/列表）。
- 行表覆盖：每行可执行代码至少一个地址映射；内联函数保留 inline stack。

### 10.10 CI 矩阵

| 平台 | 架构 | 后端 | 用途 |
|---|---|---|---|
| Linux | x86_64 | Native/Zig/LLVM-text/C | 主 CI、ASan/TSan、基准 |
| Linux | aarch64 | Native(AArch64)/Zig | 交叉/原生 |
| Windows | x86_64 | Native(COFF)/Zig | 主 CI、MSVC 链接 |
| macOS | x86_64/arm64 | Native(Mach-O)/Zig | 兼容性 |
| Wasm | wasm32 | Zig | 浏览器/沙箱冒烟 |

- 每个 PR：单元 + 规格 + examples + 差分 + 验证器。
- 每夜：fuzz + ASan/Valgrind + 全基准 + Tier2 一致性。
- 发布前：全矩阵 + 调试信息 + 收集器压力测试。

### 10.11 每阶段“完成”的定义

一个阶段只有同时满足以下条件才算完成：

1. 验收指标全部通过，且有 CI 证据。
2. 新增/修改的行为有规格测试或单元测试。
3. 相关文档（本文件、crate CLAUDE.md、`SPEC.md`）已更新。
4. 无未解释的差分/一致性失败。
5. 回滚开关可用，旧路径仍通过冒烟。
6. 至少一名未参与实现的评审者复核。

---

## 附录 A：现状断言索引

> 基线：2026-12-08 工作树。行号为当时锚点；迁移后以符号名为准。

| # | 断言 | 证据 |
|---|---|---|
| A1 | MIR 是基本块 + 可变局部，无 phi | `compiler/x-mir/src/mir.rs:52`（`MirFunction`）、`:84`（`MirBasicBlock`）；`MirInstruction` 枚举无 `Phi` |
| A2 | Perceus 分析在 HIR，控制流单块 | `compiler/x-mir/src/perceus.rs:928`（`build_control_flow`，参数 `_block`） |
| A3 | Perceus 只产 `Dup` | `perceus.rs:794`（唯一 `MemoryOp::Dup` 推送） |
| A4 | `Drop` 只在测试/未调用函数 | `perceus.rs:1299`（`#[test]`）；`:1150/:1161`（`insert_perceus_memory_ops`，无调用方） |
| A5 | `insert_perceus_memory_ops` 无调用方 | 全仓库 grep 仅定义处命中（`perceus.rs:1106`） |
| A6 | LIR 是结构化 C 树 | `compiler/x-lir/src/lib.rs:30`（`Program`）、`:36`（`Declaration`）、`:67`（`Function`）、`:314`（`Statement`）、`:439`（`Expression`） |
| A7 | 控制流由后支配子/共享出口启发式恢复 | `compiler/x-lir/src/lower.rs:367`（`structure_mir_blocks`）、`:724-762`（`find_join_point`） |
| A8 | `Goto/Label` 从不发射 | `x-lir/src/lower.rs` 无 `Statement::Goto`/`Statement::Label` 命中 |
| A9 | 临时量靠名字识别 | `lower.rs:1216-1222`（`local_name` = `t{id}`、`param_name` = `arg{index}`） |
| A10 | 后端契约只有 `generate_from_lir` | `compiler/x-codegen/src/lib.rs:72-81` |
| A11 | 后端选择是巨型 `match` | `tools/x-cli/src/commands/compile.rs:168` 起；`:153-165` 硬编码 pipeline 选项 |
| A12 | `XValue` 16 字节 | `library/runtime/xrt.h:31`（`XRT_VALUE_SIZE 16`） |
| A13 | RC retain/release 是 no-op | `library/runtime/xrt.c:1696-1697` |
| A14 | Native 未支持表达式静默生成 0 | `compiler/x-codegen-native/src/machine/x86_64.rs:4045-4048`（`xor rax, rax; Ok(())`） |
| A15 | AVX 按宿主 CPU 决定 | `x86_64.rs:5371`（`host_has_avx`）、`:421` 使用 |
| A16 | 寄存器提升最多 5 个 GPR | `x86_64.rs:9272`（`plan_promotion`） |
| A17 | `Dynamic` 与任意类型“相等” | `compiler/x-typechecker/src/lib.rs:6778`（`types_equal`）、`:6800`（`(Dynamic, _) \| (_, Dynamic) => true`） |
| A18 | HIR 节点无 span | `compiler/x-hir/src/lib.rs:357`（`HirExpression`）；全目录无 `Span` 字段命中 |
| A19 | HIR→MIR 擦除 trait/effect/impl/newtype | `compiler/x-mir/src/lower.rs:652-660` |
| A20 | MIR 重推类型 | `x-mir/src/lower.rs:3244`（`type_of`）、`:3670`（`infer_expr_type`） |
| A21 | 流水线选项硬编码 Native/Zig | `tools/x-cli/src/pipeline.rs:542-550`（`PipelineOptions`）、`compile.rs:159-163` |
| A22 | arena 分配/不释放 | `library/runtime/xrt.c` 的 `x_xalloc`/chunk 逻辑；`x-lir/src/arena.rs` 的 `use_arena_alloc` |

## 附录 B：与 ARCHITECTURE_REVIEW 的逐项关系

| 项 | 关系 | 里程碑 | 说明 |
|---|---|---|---|
| R1 容器类型擦除 | 采纳并扩展 | M5 | XIR 一等 `List<T>`/`Array<T>`；共享布局/ABI |
| R2 Perceus 未接线 | 采纳目标，推翻 24 字节布局 | M4 | 16 字节值 + 堆头 RC（ADR-005） |
| R3 Windows ARM64 未实现 | 延后 | M6 | 独立 AArch64 后端；Windows ARM64 评估 |
| R4 后端语义漂移 | 采纳 | M5 | `x-abi` + 一致性套件（ADR-009） |
| R5 `Dynamic ≈ any` | 采纳 | M3 | 合一 + 可赋值/等价分离 |
| R6 测试盲区 | 采纳 | M0/M4/M6 | 差分 + 验证器 + 基准门禁 |
| R7 悬空容器指针 | 采纳 | M4 | 所有权/借用契约进入 MIR |
| P0–P2 路线 | 采纳为输入，重排为 M0–M6 | 全程 | P0 正确性→M0/M4；P1 IR→M3/M4/M5；P2 性能/工具→M6 |
| P1.2 否决 LIR `List(T)` | 推翻 | M5 | XIR 有类型与 ABI，重开该方案 |

## 附录 C：术语与缩写

| 术语 | 含义 |
|---|---|
| **XCA2** | X Compiler Architecture 2026；本文的目标架构 |
| **CST** | Concrete Syntax Tree；保留全部 token/trivia 的语法树 |
| **绿树/红树** | 位置无关不可变节点 / 带父指针与绝对偏移的视图 |
| **HIR** | High-level IR；名字解析、去糖 |
| **FIR** | Fully-elaborated IR；所有类型/效果/字典/决策树显式 |
| **MIR** | Mid-level IR；SSA CFG + Place/Projection + Perceus |
| **XIR** | X Intermediate Representation；方言化低层 IR |
| **SSA/phi** | 静态单赋值 / 汇合点选择值 |
| **mem2reg** | 把可变局部提升为 SSA 值 |
| **支配树/支配边界** | 决定 phi 插入与循环分析 |
| **Perceus** | Koka 的编译期 RC：borrow + dup/drop + reuse |
| **FBIP** | Fully In-Place Functional Programming；原地复用 |
| **drop specialization** | 为具体类型生成专用析构 |
| **evidence passing** | 把 effect handler/类型类实例作为字典参数 |
| **one-shot/multi-shot** | 续延恢复一次/多次 |
| **relooper** | 把任意 CFG 重构为结构化控制流的算法 |
| **legality/conversion** | 方言转换中声明哪些 op/type 合法 |
| **`.xif`** | X Interface File；跨 crate 签名/效果/borrow/实例/布局 |
| **ABI** | 调用约定、布局、符号、RC/异常约定 |
| **DWARF** | 调试信息格式 |
| **Bacon–Rajan** | 增量循环收集算法（trial deletion + 标记） |
| **STW** | Stop-The-World；全程序暂停 |
| **PGO** | Profile-Guided Optimization |
| **deopt** | 去优化；优化假设失效时回退 |
| **RETE** | 规则引擎的增量模式匹配网络 |
| **TASTy** | Scala 3 可序列化类型树 |
| **CIL/BEAM/EVM** | .NET 中间语言 / Erlang VM / 以太坊 VM |

---

*本文是设计提案，不是已实现架构。迁移从 M0 开始，按阶段门禁推进；任何与 `DESIGN_GOALS.md` 的冲突以宪法为准，并在本文中显式记录。*
