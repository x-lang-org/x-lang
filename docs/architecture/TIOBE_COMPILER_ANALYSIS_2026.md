# TIOBE Top 100 编译器架构全景分析（2026-12）

> 本文是 [COMPILER_ARCHITECTURE_2026.md](./COMPILER_ARCHITECTURE_2026.md) 的第 3 章与附录。
> 数据时点：TIOBE Index for December 2026，抓取于 2026-12-08。
> 本文只做架构分析，不评价语言优劣；TIOBE 是搜索热度指标，不代表编译器工程质量。
> 第二轮以 GitHub Star 为信号的实现分析见 [GITHUB_TOP100_LANGUAGE_IMPLEMENTATIONS_2026.md](./GITHUB_TOP100_LANGUAGE_IMPLEMENTATIONS_2026.md)；两轮排名口径不同，不可直接比较。

---

## 目录

1. [研究方法与证据等级](#1-研究方法与证据等级)
2. [家族 1：静态语言 + SSA + LLVM/自研机器码](#2-家族-1静态语言--ssa--llvm自研机器码)
3. [家族 2：托管字节码 + 分层 JIT](#3-家族-2托管字节码--分层-jit)
4. [家族 3：动态语言解释器 + 自适应特化/JIT](#4-家族-3动态语言解释器--自适应特化jit)
5. [家族 4：查询驱动 / 增量 / IDE 优先](#5-家族-4查询驱动--增量--ide-优先)
6. [家族 5：多层 IR 与方言框架](#6-家族-5多层-ir-与方言框架)
7. [家族 6：函数式 / 效果 / 类型类](#7-家族-6函数式--效果--类型类)
8. [家族 7：引用计数与所有权内存管理](#8-家族-7引用计数与所有权内存管理)
9. [家族 8：源到源转译 / 多目标](#9-家族-8源到源转译--多目标)
10. [家族 9：VM 与并发运行时生态](#10-家族-9vm-与并发运行时生态)
11. [家族 10：专用 / 声明式 / 数据流](#11-家族-10专用--声明式--数据流)
12. [2026 年编译器架构的 10 个趋势](#12-2026-年编译器架构的-10-个趋势)
13. [横向对照：八个编译器问题的解法谱系](#13-横向对照八个编译器问题的解法谱系)
14. [对 X 的 20 条可执行启示](#14-对-x-的-20-条可执行启示)
15. [编译器反模式：10 条教训](#15-编译器反模式10-条教训)
16. [附录 A：100 种语言全表](#附录-a100-种语言全表)
17. [附录 B：参考编译器源码索引](#附录-b参考编译器源码索引)
18. [附录 C：术语表](#附录-c术语表)
19. [附录 D：源码阅读路线](#附录-d源码阅读路线)

---

## 1. 研究方法与证据等级

### 1.1 数据来源

- 榜单：<https://www.tiobe.com/tiobe-index/>，December 2026。
- 排名 1–50 有评分；51–100 按字母序列出、无评分。
- 分析单位是**编译器实现技术**，不是语言排名。同一语言可能有多个实现（如 C 有 GCC/Clang/MSVC），同一实现也可能服务多种语言（如 Roslyn 同时服务 C# 与 VB.NET）。

### 1.2 证据等级

Top 100 中大量语言是闭源实现或没有独立编译器源码。本文对每条结论标注证据等级：

| 等级 | 含义 | 典型来源 |
|---|---|---|
| **S** | 有公开源码，且本文引用其关键源码路径/IR 名称 | GitHub 仓库、编译器源码树 |
| **D** | 有官方架构文档、论文、开发者指南，但未逐行读源码 | 语言规范、LLVM/MLIR 文档、GHC 论文 |
| **B** | 只能从产物/行为观察（字节码、生成代码、运行时行为）推断 | 反汇编、字节码转储、性能实验 |
| **C** | 闭源且无公开架构资料，只做家族归类 | 商业编译器 |

> 说明：本文不是对 100 个仓库的逐行审计。源码级分析覆盖约 40 个开源代表；其余按家族归类。对闭源语言，本文只陈述公开可知的事实，不臆测内部实现细节。

### 1.3 家族划分

家族是**分析视角**，不是互斥分类。一个语言可以跨族，例如 Kotlin 同时属于“托管字节码 + 分层 JIT”（JVM）、“多层 IR”（FIR/IR）和“静态语言 + SSA + LLVM”（Kotlin/Native）。附录 A 只记一个主族并注明跨族关系。

### 1.4 证据缺口与不确定性

- **闭源实现**：MATLAB、SAS、LabVIEW、ABAP、MQL5、X++、Simulink、Q、RPG、MFC/PLC 工具链等，只能依据官方文档与可观察行为；本文不臆测其内部 IR/优化细节。
- **共享前端**：PL/SQL、T-SQL、VB6、Wolfram、Apex 等与宿主平台/数据库紧耦合，公开资料多停留在“字节码/执行模型”层面。
- **源码路径是锚点，不是契约**：仓库目录会随版本移动；本文引用的是撰写时（2026-12）的公开布局。`S` 表示“有公开源码可核对”，不表示本文逐行审计了每个仓库。
- **榜单不等于质量**：TIOBE 是搜索热度；小语言可能只有一个实现、少量维护者。家族结论来自多个代表实现的交叉验证，不依赖单一项目。
- **性能数字**：本文不比较绝对性能；引用具体数字时以原项目论文/基准为准，并标注口径。

---

## 2. 家族 1：静态语言 + SSA + LLVM/自研机器码

### 2.1 代表实现

Clang/C++、GCC/C/C++/Fortran/Ada、rustc、Swift、Julia、D（LDC）、Crystal、Zig、Kotlin/Native、Cangjie、Objective-C（Clang）、OpenCL（Clang 系）。

### 2.2 源码结构（证据 S）

| 编译器 | 关键源码路径 | 关键 IR |
|---|---|---|
| Clang/LLVM | `clang/lib/Sema`、`clang/lib/CodeGen`、`llvm/lib/IR`、`llvm/lib/Transforms` | AST → LLVM IR → Machine IR |
| GCC | `gcc/c-family`、`gcc/tree-ssa`、`gcc/gimple`、`gcc/rtl` | GENERIC → GIMPLE → RTL |
| rustc | `compiler/rustc_hir`、`rustc_middle`、`rustc_mir_build`、`rustc_borrowck`、`rustc_codegen_llvm` | HIR → THIR → MIR → LLVM IR |
| Swift | `lib/Sema`、`lib/SIL`、`lib/SILOptimizer`、`lib/IRGen` | AST → SIL → LLVM IR |
| Zig | `src/AstGen.zig`、`src/Sema.zig`、`src/Zir.zig`、`src/Air.zig`、`src/codegen` | AST → ZIR → AIR → LLVM/自研后端 |
| Julia | `src/ast.c`、`src/interpreter.c`、`src/codegen.cpp`、`base/compiler` | AST → 类型推断 → LLVM IR |
| D/LDC | `compiler/src/dmd/frontend`、LDC `gen/` | D AST → DMD IR → LLVM IR |
| Crystal | `src/compiler/crystal/semantic`、`src/compiler/crystal/codegen` | AST → 语义树 → LLVM IR |

### 2.3 架构要点

1. **前端与后端彻底分离**：前端只负责语法、名字解析、类型检查、去糖；中端把语言语义降到与源语言无关的 SSA IR；后端负责指令选择、寄存器分配、调度、编码。
2. **SSA + phi 是优化与寄存器分配的共同基础**：GCC 的 GIMPLE-SSA、LLVM 的 SSA、Go 的 SSA、rustc 的 MIR（虽非严格 SSA，但 CFG + 局部数据流）都证明了这一点。
3. **Pass pipeline 有明确的不变量**：每个 pass 前后有验证器（LLVM `verify`、rustc MIR `validate`、GCC checking），pass 之间通过 analysis cache 复用支配树、循环信息、别名分析。
4. **目标描述（TargetTransformInfo / DataLayout）是共享层**：布局、调用约定、可用指令集由 target 描述，而不是散落在各 pass 里。
5. **调试信息贯穿全链路**：AST 节点的 source location 一路降到 LLVM `!dbg`/DWARF；没有 source map 的 IR 无法做生产级调试。
6. **编译速度成为显式目标**：Go 的“快速编译”设计、Zig 的 comptime 与增量编译、Rust 的增量查询，都把编译时延当作语言卖点。

### 2.4 对 X 的启示

- MIR 必须是真正的 SSA CFG；没有 phi/mem2reg，后端只能做局部窥孔，无法做全局寄存器分配。
- 布局/ABI 必须是独立 crate（`x-abi`），由所有后端共享；不能像现在这样在 C、Zig preamble、native 机器码里各写一份常量。
- 每个 pass 后跑验证器；这是 Perceus 正确性的唯一可扩展保障。
- 调试信息从 CST/HIR 起就要有 span，不能到 LIR 才想起。

---

## 3. 家族 2：托管字节码 + 分层 JIT

### 3.1 代表实现

Java（javac + HotSpot C1/C2/Graal）、C#/VB.NET/F#（Roslyn + RyuJIT）、Kotlin/JVM、Scala 3（dotc + JVM）、Groovy、Clojure、Hack（HHVM）、Apex、X++（CIL）、PowerShell（AST → CIL/表达式树）。

### 3.2 源码结构（证据 S/D）

| 实现 | 关键源码路径 | 关键机制 |
|---|---|---|
| javac | `src/jdk.compiler/share/classes/com/sun/tools/javac` | AST → 字节码；注解处理 |
| HotSpot | `src/hotspot/share/opto`（C2）、`c1`、`interpreter` | 解释器 → C1 → C2；去优化 |
| RyuJIT | `src/coreclr/jit` | CIL → 机器码；分层编译 |
| Roslyn | `src/Compilers/Core/Portable`、`CSharp/Portable` | 语法树 → 符号 → 绑定 → CIL |
| Scala 3 | `compiler/src/dotty/tools/dotc/{typer,transform,backend}` | TASTy → JVM 字节码 |
| Kotlin | `compiler/fir`、`compiler/ir`、`compiler/backend` | FIR → IR → JVM/JS/Native |
| HHVM | `hphp/compiler`、`hphp/runtime/vm/jit` | Hack → HHBC → JIT |

### 3.3 架构要点

1. **字节码是稳定 ABI**：JVM 字节码与 CIL 把“语言前端”和“运行时/后端”解耦；新语言（Kotlin/Scala/Clojure/F#）可以复用成熟的 JIT、GC、调试器、生态。
2. **分层执行**：解释器（快速启动）→ 基线 JIT（快速编译）→ 优化 JIT（峰值性能）；每层都有独立的编译预算与去优化点。
3. **去优化（deoptimization）是一等机制**：优化假设失效时能回到解释器状态；这要求 IR 保留足够的“重建解释器帧”的元数据。
4. **PGO/剖面驱动**：HotSpot/Graal/RyuJIT 都依赖分支概率、调用频率、类型剖面做内联与去虚拟化。
5. **接口元数据与独立编译**：`.class`/`.dll` 携带签名、泛型、注解；链接期做验证。

### 3.4 对 X 的启示

- X 不追求 JVM 式运行时，但**接口文件 + 稳定 ABI** 的思想必须借鉴：`.xif` 要携带类型、效果、borrow 模式、实例表。
- 分层执行可用于开发体验：解释器（已有）→ 快速 Native 后端（debug）→ 优化后端（release），共享同一 FIR/MIR。
- 去优化不是首版目标，但 MIR 要保留 source map 与“可重建”的局部信息，避免以后补不上。
- 托管运行时的 GC 集成、动态类加载等与 X 的 Perceus 模型不同，不能照搬。

---

## 4. 家族 3：动态语言解释器 + 自适应特化/JIT

### 4.1 代表实现

CPython、V8（JavaScript）、JavaScriptCore、SpiderMonkey、PHP/Zend、Ruby（YARV/YJIT/ZJIT）、Lua/LuaJIT、R、Perl、Tcl、MATLAB、Wolfram。

### 4.2 源码结构（证据 S）

| 实现 | 关键源码路径 | 关键机制 |
|---|---|---|
| CPython | `Python/compile.c`、`Python/bytecodes.c`、`Python/optimizer_bytecodes.c`、`Python/jit.c`、`Tools/jit` | 字节码 → 特化指令 → tier-2 uops → copy-and-patch JIT |
| V8 | `src/interpreter`、`src/maglev`、`src/compiler/turbofan`、`src/objects` | Ignition → Maglev → TurboFan；隐藏类/内联缓存 |
| JSC | `Source/JavaScriptCore/llint`、`baseline`、`dfg`、`ftl` | LLInt → Baseline → DFG → FTL |
| SpiderMonkey | `js/src/frontend`、`js/src/jit` | 字节码 → Baseline → Warp |
| PHP | `Zend/zend_compile.c`、`Zend/zend_vm_def.h`、`ext/opcache/jit` | opcode → opcache → JIT |
| Ruby | `compile.c`、`yjit/src`、`zjit` | YARV → YJIT/ZJIT |
| Lua | `lparser.c`、`lcode.c`、`lvm.c`；LuaJIT `src/lj_*` | 寄存器 VM；LuaJIT trace JIT |
| R | `src/main/eval.c`、`src/main/bytecode.c` | AST 求值 + 字节码编译器 + ALTREP |

### 4.3 架构要点

1. **字节码/opcode 是解释器的核心数据结构**：指令编码、栈效果、异常表、行号表都要稳定且有工具支持。
2. **自适应特化**：运行时观察类型/形状，把通用指令替换为特化指令；CPython 3.11+ 的 `LOAD_ATTR` 特化、V8 的 inline cache 都是这个思路。
3. **多层 JIT 的取舍**：trace JIT（LuaJIT）编译热路径；method JIT（V8 TurboFan、JSC FTL）编译热函数；copy-and-patch（CPython）以极低编译成本换取部分优化。
4. **动态语言的优化依赖“形状”**：隐藏类/对象形状、数组元素种类、字符串表示；静态语言没有这些运行时元数据，但可以借鉴“类型化容器 + 去装箱”的思路。
5. **解释器是语义基准**：动态语言通常以解释器行为为规范，JIT 必须与解释器逐位一致。

### 4.4 对 X 的启示

- X 的 `x-interpreter` 应作为**差分测试 oracle**，但必须与编译后端共享同一语义规范；当前解释器与编译后的 map 键/缺失键行为不一致，必须先收敛。
- 静态类型语言不需要 inline cache，但**类型化容器 + 形状特化**（当前 Zig/Native 的 list-view）是同类思想：在 IR 层证明形状，在代码生成层去掉检查。
- copy-and-patch 对 X 的 REPL/JIT 有参考价值，但首版不做 JIT；保留 `x-interpreter` 与快速 Native 后端即可。
- 动态语言的“去优化”提醒我们：任何优化假设都要有验证器/回退路径，不能静默生成错误代码。

---

## 5. 家族 4：查询驱动 / 增量 / IDE 优先

### 5.1 代表实现

rustc query system、rust-analyzer（Salsa）、Roslyn workspace、TypeScript language service（含 tsgo 原生移植）、Kotlin K2/FIR、Swift SourceKit、Dart analysis server、Scala 3 presentation compiler。

### 5.2 源码结构（证据 S/D）

| 实现 | 关键源码路径 | 关键机制 |
|---|---|---|
| rustc | `compiler/rustc_middle/src/query`、`compiler/rustc_query_system` | 查询键、依赖图、增量缓存、并行 |
| rust-analyzer | `crates/base-db`、`crates/hir-def`、`crates/hir-ty`、Salsa | 输入/派生查询、取消、持久化 |
| Roslyn | `src/Compilers/Core/Portable`（SyntaxTree、Compilation）、Workspaces | 红绿树、增量解析、快照 |
| TypeScript | `src/compiler/{parser,binder,checker,emitter}`、`src/services` | 惰性类型检查、语言服务、增量 |
| Kotlin K2 | `compiler/fir`、`compiler/fir/tree`、`compiler/fir/resolve` | FIR 树、惰性解析、会话 |
| Swift | `lib/Parse`、`lib/Sema`、SourceKit | 增量解析、IDE 查询 |

### 5.3 架构要点

1. **编译阶段 = 纯查询**：`parse(file)`、`resolve(module)`、`type_of(def)`、`body_mir(def)` 都是键值查询；结果 memoize，输入变化时按依赖图失效。
2. **红绿树/无损语法**：Roslyn 的 green tree（位置无关、可共享）+ red tree（带父指针/绝对偏移）是增量解析与格式化的事实标准；rust-analyzer 的 rowan 是 Rust 生态的同类实现。
3. **错误恢复是一等需求**：IDE 场景下解析器不能因为一个错误就放弃整个文件；要在语句/声明边界恢复，产出带错误节点的树。
4. **惰性求值**：只有被查询的 body 才做类型检查/降低；这使大型项目的编辑延迟可控。
5. **取消与并行**：用户输入新版本时，旧查询要能取消；查询之间可并行，但输出必须确定性。
6. **稳定 ID**：`FileId`/`DefId`/`BodyId`/`HirId` 要稳定、可序列化，否则增量缓存与 LSP 无法工作。

### 5.4 对 X 的启示

这是 XCA2 最直接借鉴的家族：
- `x-query` 自研引擎（零重依赖）实现 input/derived query、revision、依赖图、取消、并行。
- `x-syntax` 自研绿树/红树；formatter、LSP、错误恢复共用。
- 所有阶段（parse/resolve/infer/lower/opt/codegen）都变成查询；CLI/LSP/测试共用同一 Session。
- 稳定 ID + `.xif` 让增量编译与独立编译成为架构属性，而不是后加功能。

---

## 6. 家族 5：多层 IR 与方言框架

### 6.1 代表实现

LLVM/MLIR、Swift SIL、GHC Core/STG/Cmm、Rust HIR/THIR/MIR、Scala TASTy、Kotlin FIR/IR、Roslyn IOperation。

### 6.2 源码结构（证据 S/D）

| 实现 | 关键源码路径 | 层与不变量 |
|---|---|---|
| LLVM | `llvm/lib/IR`、`llvm/lib/Transforms`、`llvm/lib/CodeGen` | LLVM IR（SSA）→ SelectionDAG/GlobalISel → Machine IR |
| MLIR | `mlir/lib/IR`、`mlir/lib/Conversion`、`mlir/lib/Dialect` | 多方言；progressive lowering；legality |
| Swift | `lib/SIL`、`lib/SILOptimizer`、`lib/IRGen` | SIL（高层、带所有权）→ LLVM IR |
| GHC | `compiler/GHC/Core`、`GHC/Stg`、`GHC/Cmm`、`GHC/StgToCmm` | Core（类型类/惰性）→ STG → Cmm → 机器码 |
| Rust | `compiler/rustc_hir`、`rustc_middle/src/thir`、`rustc_mir_build` | HIR（去糖）→ THIR（类型化）→ MIR（CFG） |
| Scala 3 | `compiler/src/dotty/tools/dotc/core`、`tasty` | TASTy（可序列化类型树）→ JVM |
| Kotlin | `compiler/fir`、`compiler/ir` | FIR（前端）→ IR（后端统一） |

### 6.3 架构要点

1. **每层 IR 只守少量不变量**：HIR 守名字/作用域；THIR/FIR 守类型；MIR/SIL 守控制流/所有权；LLVM IR 守 SSA/目标无关；Machine IR 守寄存器/指令约束。
2. **渐进式 lowering（progressive lowering）**：高层 op 逐步降到低层 op，每一步都有 legality 声明与验证器；MLIR 的 `ConversionTarget` + `RewritePattern` + `TypeConverter` 是这一思想的工业化实现。
3. **方言（dialect）而不是单体 IR**：不同领域/不同后端可以扩展自己的 op，而不污染核心 IR；核心只提供 Context/Operation/Region/Block 等基础设施。
4. **可序列化接口**：TASTy、Rust metadata、Kotlin FIR 都能跨编译单元传递类型信息；这是独立编译与增量编译的前提。
5. **IR 打印/解析是调试基础设施**：`--emit llvm-ir`、`-Zunpretty=hir`、`-Xprint:phase`、MLIR `--mlir-print-ir-after-all` 都是必备工具。

### 6.4 对 X 的启示

- XCA2 的 IR 分层：HIR（名字）→ FIR（类型/效果/字典）→ MIR（SSA/Perceus）→ XIR（方言：core/mir/rc/effect/abi/target）。
- 每层有验证器；每层可打印/解析；`--print-ir-after-all` 作为标准调试开关。
- 自研最小方言框架（约 6–8k 行）只实现 Context/Op/Region/Block/Verifier/Conversion/PassManager，不追求 MLIR 的全部特性。
- FIR 是可序列化的“完整冗余”层，直接服务 `.xif` 与 AI 预编译。

---

## 7. 家族 6：函数式 / 效果 / 类型类

### 7.1 代表实现

GHC（Haskell）、OCaml、F#、Scala 3、SBCL（Common Lisp）、SML/NJ、MLton、Erlang/BEAM、Elixir、SWI-Prolog、Koka。

### 7.2 源码结构（证据 S/D）

| 实现 | 关键源码路径 | 关键机制 |
|---|---|---|
| GHC | `compiler/GHC/Core`、`GHC/Stg`、`GHC/StgToCmm` | Core → STG → Cmm；字典传递；惰性求值 |
| OCaml | `middle_end/flambda`、`backend/cmm`、`typing` | Lambda → Flambda → Cmm；effect handlers（5.x） |
| SBCL | `src/compiler`（IR1/IR2）、`src/runtime` | 类型推断 + 原生代码；CLOS |
| MLton | `mlton/` | 全程序优化；monomorphization |
| BEAM | `erts/emulator/beam`、`lib/compiler/src` | Erlang → BEAM 字节码；进程隔离；JIT |
| Koka | `src/Syntax`、`src/Core`、`src/IR`、`src/Backend/C`、`kklib` | Core → IR → C；Perceus；evidence passing |

### 7.3 架构要点

1. **类型类/字典传递**：GHC 把 type class 约束变成字典参数；Koka 把 effect handler 变成 evidence 参数。好处是语义清晰、可独立编译；代价是运行时间接调用，需要特化/内联来消除。
2. **模式匹配编译**：把嵌套模式编译成决策树/自动机（Maranget 算法），避免逐条线性比较；这对枚举/ADT 密集的语言至关重要。
3. **尾调用**：函数式语言要求正确的尾调用；在 C/JS 等目标上需要 trampoline 或显式循环。
4. **惰性 vs 严格**：GHC 的 thunk/STG 与 X 的严格求值不同；X 只借鉴“字典传递/模式匹配/效果”的部分。
5. **效果系统**：Koka 的 evidence passing 把 handler 变成参数，支持 one-shot/multi-shot 的不同 lowering；OCaml 5 用运行时 effect handler + 栈复制。
6. **全程序优化**：MLton 的 monomorphization + 全程序 DCE 说明“没有独立编译约束时能做到什么”；X 要在独立编译与优化之间取平衡。

### 7.4 对 X 的启示

- 效果系统用 evidence passing；默认 one-shot，multi-shot 显式标注并采用 CPS/栈复制。
- 类型类用“字典传递为语义、单态化/特化为优化”；`.xif` 携带实例表与泛型 body。
- 模式匹配在 FIR 就编译成决策树，而不是留到后端线性比较。
- 尾调用标记进入 MIR；目标不支持时用 trampoline，语义不能丢。

---

## 8. 家族 7：引用计数与所有权内存管理

### 8.1 代表实现

Swift（ARC + SIL ownership）、Rust（borrowck + `Rc`/`Arc`）、Koka（Perceus/FBIP）、Nim（ARC/ORC）、Objective-C（ARC）、C++（RAII/智能指针）、Perl/PHP/Python（引用计数 + 循环处理）、Java/C#/Go（GC 对照）。

### 8.2 源码结构（证据 S/D）

| 实现 | 关键源码路径 | 关键机制 |
|---|---|---|
| Swift | `lib/SIL`、`lib/SILOptimizer`（ARC 优化） | ARC；SIL ownership；weak/unowned |
| Rust | `compiler/rustc_borrowck`、`library/alloc/src/rc` | 借用检查；`Rc`/`Arc`；drop glue |
| Koka | `src/Backend/C`、`kklib` | Perceus；borrow inference；reuse/FBIP |
| Nim | `compiler/arc.nim`、`compiler/orc.nim` | ARC/ORC；move 分析 |
| PHP | `Zend/zend_gc.c` | 引用计数 + 同步循环收集器 |
| Python | `Python/gc.c`、`Objects/object.c` | 引用计数 + 分代循环 GC |
| .NET/JVM | `src/coreclr/gc`、`src/hotspot/share/gc` | 分代/并发 GC（对照） |

### 8.3 架构要点

1. **Perceus 的核心**：编译期插入 `dup`/`drop`；函数参数默认借用（borrow），返回值拥有（owned）；在 `drop` 后紧接同构构造时做 reuse（FBIP）。
2. **drop specialization**：为每个具体类型生成专用 drop 函数，避免运行时反射/分支。
3. **borrow inference**：跨函数分析参数是 consume/borrow/borrow-mut；接口文件必须携带这些信息。
4. **原子性**：非共享值用非原子 RC；跨线程共享用原子 RC；actor/消息传递可以转移所有权，避免原子操作。
5. **循环问题**：纯 RC 无法回收环。工业界做法：
   - Swift：允许环，靠 `weak`/`unowned` 由程序员避免；会泄漏。
   - PHP：同步 Bacon–Rajan 风格循环收集器。
   - Python/.NET/JVM：引用计数 + 分代 GC 或纯 GC。
   - Koka：默认假设无环（纯函数式数据）。
6. **RC 与优化**：RC 操作会阻碍内联/寄存器分配；borrow inference、RC elision、drop specialization、reuse 是性能关键。

### 8.4 对 X 的启示

- XValue 保持 16 字节；RC 放在**堆对象头**，不放值里；dup/drop 只作用于引用值。这避免 ARCHITECTURE_REVIEW 中 24 字节布局的跨后端大改。
- Perceus 六步必须完整实现：borrow inference → dup/drop → reuse → drop specialization → RC elision → 原子性。
- 循环治理是语言级决策：X 选择“允许任意环 + 可选 Bacon–Rajan 增量循环收集器（非移动、非 STW）”，默认关闭，无环路径零开销；这与 DESIGN_GOALS §3 的“无 GC”存在张力，需要规范澄清。
- 循环收集器与 Perceus 共用 RC 头/drop 函数；只对可能成环的引用对象启用；必须有暂停时间与 RSS 门禁。

---

## 9. 家族 8：源到源转译 / 多目标

### 9.1 代表实现

TypeScript（→JS，含 tsgo 原生移植）、Nim（→C/C++/JS）、V（→C）、Dart（CFE → kernel → JS/AOT）、Solidity（→Yul → EVM）、Simulink（→C）、BlitzMax（→C）、Xojo、FreeBASIC、GML（GameMaker）。

### 9.2 源码结构（证据 S/D）

| 实现 | 关键源码路径 | 关键机制 |
|---|---|---|
| TypeScript | `src/compiler/{parser,checker,transformer,emitter}`、`src/services` | AST → JS；类型擦除；增量语言服务 |
| tsgo | `internal/{parser,checker,ast}` | Go 原生移植；并行检查；保留 tsc 语义 |
| Nim | `compiler/{sem,codegen/cgen,jsgen}`、`lib/system.nim` | 语义分析 → C/C++/JS；ARC/ORC；共享 shim |
| V | `vlib/v/{checker,gen/c}` | 自举；→C；内存管理可选 |
| Dart | `pkg/front_end/lib/src/fasta`、`pkg/_fe_analyzer_shared`、`pkg/compiler` | CFE → kernel IR → JS/AOT |
| Solidity | `libsolidity/analysis`、`libyul`、`libevmasm` | Solidity → Yul → EVM 字节码；优化器 |
| Simulink | 闭源；Embedded Coder 文档 | 框图 → C；仿真调度 |
| FreeBASIC | `src/compiler` | BASIC → C/原生；自举 |
| GML | 闭源 | 游戏脚本 → C++/VM |

### 9.3 架构要点

1. **源到源是最高杠杆的可移植性策略**：复用目标语言的编译器/运行时/生态，快速覆盖多平台。
2. **共享运行时 shim**：Nim 的 `system.nim`、TypeScript 的 helper、Dart 的 `dart:core` 都是“源语言运行时”的对应物；没有共享 shim，各后端会语义漂移。
3. **source map**：TS→JS、Dart→JS 都生成 source map；没有它，调试体验不可用。
4. **类型擦除 vs 保留**：TS 擦除类型；Nim 保留并用于优化；X 的 Tier2 后端要决定哪些类型信息需要发射（运行时检查）哪些可以擦除。
5. **目标语言限制**：JS 没有 goto/尾调用；JVM 没有值类型（Valhalla 未普及）；.NET 有 struct/GC；Erlang 没有可变状态。后端必须做 legality/结构化转换。

### 9.4 对 X 的启示

- Tier2 后端共享 `x-codegen-source`：统一的结构化控制流、运行时 shim、命名/转义、source map；不要每个后端各写一份 PRELUDE。
- 控制流结构化是独立 pass（relooper/状态机回退），不能靠后支配子启发式。
- 语义以 `xrt.c`/`x-abi` 为唯一权威；Tier2 后端只做“翻译”，不定义语义。
- source map 从第一天就要有，否则 Tier2 后端无法生产使用。

---

## 10. 家族 9：VM 与并发运行时生态

### 10.1 代表实现

Erlang/BEAM、Elixir、JVM、CLR、Dart VM、Lua/Python/Ruby/PHP VM、WebAssembly（V8 Liftoff/TurboFan、Wasmtime/Cranelift、Binaryen）。

### 10.2 源码结构（证据 S/D）

| 实现 | 关键源码路径 | 关键机制 |
|---|---|---|
| Erlang/BEAM | `erts/emulator/beam/{beam_load.c,beam_exec,erl_process.c}`、`lib/compiler/src` | BEAM 字节码；进程隔离；抢占调度；JIT |
| Elixir | `lib/elixir/src` | 宏展开 → BEAM；OTP 行为 |
| JVM | `src/hotspot/share/{interpreter,codegen,opto,gc}` | 字节码验证；C1/C2；GC |
| CLR | `src/coreclr/{vm,jit,gc}` | CIL 验证；RyuJIT；GC |
| Dart VM | `runtime/vm/{interpreter,compiler,jit,isolate}` | isolate；snapshot；JIT/AOT |
| WebAssembly | V8 `src/wasm`；Wasmtime `cranelift`；Binaryen `src` | 验证/沙箱；基线+优化 JIT |
| Lua/Python/Ruby/PHP VM | 见家族 3 | 解释器/字节码 |

### 10.3 架构要点

1. **BEAM 的进程模型**：每个进程独立堆、抢占式调度、消息传递、热代码加载；非常适合 actor/容错系统。
2. **JVM/CLR 的验证器**：字节码在加载时验证类型安全/栈平衡；这是沙箱与安全的基础。
3. **Dart VM 的 isolate + snapshot**：isolate 之间不共享可变状态；snapshot 加速启动。
4. **WebAssembly 的验证 + 沙箱**：结构化控制流、类型化栈、线性内存；Liftoff（基线）/TurboFan（优化）/Cranelift（Wasmtime）多后端。
5. **热更新**：BEAM 的代码版本管理是独特能力；X 的 actor 模型可借鉴消息协议版本化，但不必首版实现热更新。

### 10.4 对 X 的启示

- X 的并发运行时：任务池（已有）+ channel + actor；线程本地非原子 RC；actor 边界转移所有权。
- 消息传递要有明确的序列化/所有权契约；不能默认深拷贝或共享可变引用。
- 字节码验证器的思想可用于 XIR 验证器；但 X 不需要 JVM 式沙箱（除非 Web/Wasm 目标）。
- 热更新不是首版目标；先把结构化并发与取消/超时做对。

---

## 11. 家族 10：专用 / 声明式 / 数据流

### 11.1 代表实现

SQL（PostgreSQL/DuckDB/HyPer 查询编译器）、PL/SQL、Transact-SQL、XQuery/XSLT（Saxon/BaseX）、CLIPS（RETE）、APL 家族（Q）、LabVIEW、Simulink、Scratch、Ladder Logic、Structured Text、Inform（Z-machine）、RPG、ABAP、COBOL。

### 11.2 源码结构（证据 S/D）

| 实现 | 关键源码路径 | 关键机制 |
|---|---|---|
| PostgreSQL | `src/backend/parser`、`src/backend/optimizer`、`src/backend/executor` | 解析 → 逻辑计划 → 代价优化 → 物理算子 |
| DuckDB | `src/parser`、`src/planner`、`src/execution` | 向量化执行；优化器 |
| HyPer | 论文/闭源 | 编译执行（LLVM）；混合 OLTP/OLAP |
| Saxon/BaseX | `net.sf.saxon`、`basex-core` | XPath/XQuery 编译；树/序列处理 |
| CLIPS | `src/{rete.c,factmng.c,engine.c}` | RETE；事实增量匹配 |
| GHDL | `src/vhdl`、`src/ghdldrv` | VHDL → LLVM/mcode；仿真 |
| Verilator | `src/{V3Parse,V3Width,V3EmitC}` | Verilog → C++；周期精确 |
| Solidity | `libyul`、`libevmasm` | Yul/EVM（与家族 8 交叉） |
| LabVIEW/Simulink/PLC | 闭源 | 框图/指令表 → 代码/字节码 |

### 11.3 架构要点

1. **声明式语言的核心是优化器**：SQL 的价值在查询计划/代价模型/算子实现；语法只是入口。
2. **规则引擎（RETE）**：CLIPS 把规则编译成 rete 网络，增量匹配事实；与模式匹配编译同源。
3. **数据流/可视化**：LabVIEW/Simulink/Scratch 的“程序”是图；编译器做调度、类型检查、代码生成（C/LLVM/VM）。
4. **专用 IR**：EVM 字节码（Solidity）、Z-machine（Inform）、PLC 指令表（Ladder/ST）都是领域 IR；通用编译器不应模仿其指令集，但要借鉴“领域不变量 + 验证器”。
5. **COBOL/ABAP/RPG 的遗产**：固定格式、十进制算术、事务语义、向后兼容；编译器要在现代 IR 上保留这些语义。

### 11.4 对 X 的启示

- X 的声明式特性（`where`/`sort by`）应在 FIR 降为普通高阶函数/循环，而不是引入独立查询引擎；如果未来做数据查询，再引入关系代数 IR。
- 模式匹配编译（决策树）与 RETE 同源，可复用。
- 可视化/数据流不是 X 的目标；但 actor/channel 的图调度可借鉴数据流调度。
- 领域 IR 的验证器思想适用于 XIR 方言：每个方言只守自己的不变量。

---

## 12. 2026 年编译器架构的 10 个趋势

1. **查询化/增量成为编译器标配**：rustc/rust-analyzer、Roslyn、K2、tsserver 都把编译阶段建模为可缓存查询；IDE 与 CLI 共用同一引擎。
2. **多层 IR 各守不变量**：单一 IR 无法同时服务高层语义与低层优化；HIR/FIR/MIR/LIR 的分层是工业共识。
3. **渐进式 lowering + legality**：MLIR 的 dialect conversion 证明“多后端”可以不靠复制语义，而靠可验证的转换规则。
4. **分层执行**：解释器 → 基线 JIT → 优化 JIT；静态语言则用 debug/release 两档 + 增量编译。
5. **效果系统落地**：Koka evidence passing、OCaml 5 effect handlers、Kotlin 协程状态机；效果从论文走向生产。
6. **非 GC 内存管理成熟**：Rust 所有权、Swift ARC、Koka Perceus、Nim ARC/ORC；RC 的 borrow/reuse/elision 技术足以支撑系统级性能。
7. **接口文件与独立编译**：TASTy、.cmi/.cmx、.hi、Go export data；没有稳定接口就没有规模化生态。
8. **编译器即库/API**：rustc driver、Roslyn workspace、Kotlin compiler API；工具链（LSP/fmt/doc）围绕同一 API 构建。
9. **AI 友好 IR**：结构化、可序列化、稳定 ID 的 IR（MLIR、FIR、TASTy）既服务工具，也服务 AI 代码理解/生成。
10. **编译速度成为一等指标**：Go/Zig 的快速编译、Rust 增量、TypeScript 的 tsgo 原生移植；开发者愿意用峰值性能换编译时延。

---

## 13. 横向对照：八个编译器问题的解法谱系

同一个问题在不同家族有不同解法；XCA2 的选择不是“最新”，而是在约束下的最优组合。

| # | 问题 | 解法谱系（代表） | X 的选择 | 理由 |
|---|---|---|---|---|
| 1 | 跨编译单元的类型信息 | 重解析源码 / 接口文件（TASTy、.cmi/.cmx、.hi、Go export data）/ 字节码元数据（JVM/CLR） | `.xif` | 独立编译、LSP、AI 工具共用；内容哈希支持细粒度失效 |
| 2 | 泛型/类型类 lowering | 全单态化（C++/Rust）/ 纯字典（Haskell）/ 混合（Kotlin/Swift） | 字典为语义 + 单态化为优化 | 语义完整、多态递归可回退、热路径可去虚化 |
| 3 | 降为结构化目标 | 源码限制（只允许结构化）/ relooper / 状态机 dispatch / trampoline | relooper + 状态机回退 | JS/JVM/.NET 无 goto；不可归约时语义等价 |
| 4 | 内存管理 | tracing GC（JVM/CLR/Go）/ RC（Swift/Perl/PHP）/ 所有权（Rust）/ arena | Perceus + 堆头 RC | §3 确定性延迟；值类型零开销；与 Koka 同源 |
| 5 | 环形引用 | 禁止环 / `weak`（Swift）/ Bacon–Rajan（PHP）/ 分代 GC | 可选非移动增量收集器 | 允许 OOP/闭包环；默认关闭，无环路径零开销 |
| 6 | 效果/错误 lowering | evidence passing（Koka）/ CPS / handler 栈（OCaml 5）/ Result | evidence + one-shot 默认 | 可预测、与字典统一、与 Perceus 兼容 |
| 7 | 多后端共享语义 | 字节码 ABI（JVM/CLR）/ 通用 IR（LLVM/MLIR）/ 源 shim / 每后端复制 | XIR + `x-abi` + `xrt.c` | 零重依赖； legality 边界清晰；运行时唯一权威 |
| 8 | 增量/IDE | 查询图（rustc/Salsa）/ 红绿树（Roslyn）/ 无（全量） | X-Query + X-Syntax | 自研零重依赖；CLI/LSP/测试共用；无损 CST |

**结论**：2026 年的“最先进”不是某个单一编译器，而是**可组合的架构属性**：查询驱动、无损语法、多层 IR、SSA、方言 legality、能力化后端、接口文件、evidence passing、RC 所有权、可选环回收。XCA2 的差异化在于：在“自研、零重依赖”的约束下，把 Perceus、效果系统、10+ 后端与 AI 友好 FIR 同时放进一套架构，而不是在语法层并列、在实现层互相擦除。

---

## 14. 对 X 的 20 条可执行启示

| # | 启示 | 来源家族 | XCA2 落点 |
|---|---|---|---|
| 1 | 所有阶段查询化，CLI/LSP/测试共用 | 4 | `x-query` |
| 2 | 无损语法树 + 错误恢复 | 4 | `x-syntax` |
| 3 | 稳定 ID + source map 贯穿全链路 | 1/4 | `x-base` |
| 4 | FIR 完整冗余、可序列化 | 5 | `x-semantic` |
| 5 | SSA + phi + 支配树 | 1 | `x-mir` |
| 6 | pass manager + analysis cache | 1/5 | `x-mir`/`x-xir` |
| 7 | 每 pass 后验证器 | 1/5 | 全部 IR |
| 8 | 方言化低层 IR | 5 | `x-xir` |
| 9 | 共享 ABI/布局/调用约定 | 1/2 | `x-abi` |
| 10 | 后端 capabilities + legality | 5/8 | Backend trait |
| 11 | Perceus 六步 + borrow inference | 7 | `x-mir` |
| 12 | 堆头 RC，XValue 保持 16 字节 | 7 | `x-runtime` |
| 13 | 可选循环收集器 | 7 | `x-runtime` |
| 14 | 效果 evidence passing，one-shot 默认 | 6 | FIR/MIR |
| 15 | 字典传递 + 单态化 | 6 | FIR/MIR |
| 16 | 模式匹配决策树 | 6/10 | FIR |
| 17 | 闭包一等表示 | 1/6 | MIR/XIR |
| 18 | 结构化控制流（relooper/状态机回退） | 8 | `x-xir` |
| 19 | 接口文件 `.xif` | 2/5 | `x-semantic` |
| 20 | 差分测试 + 基准门禁 | 1/3/4 | 第 10 章 |

---

## 15. 编译器反模式：10 条教训

> 以下不是“某个编译器很糟”，而是从多个实现中反复出现的结构性陷阱；XCA2 的规则就是针对它们的解药。

| # | 反模式 | 典型表现 | 后果 | XCA2 规则 |
|---|---|---|---|---|
| 1 | **字符串化 IR** | 临时量叫 `t1`/`arg2`，pass 靠变量名判断单次使用/临时性 | 数据流不可靠，优化只能靠名字猜测 | 显式 `ValueId`/`Place`/def-use；名字只用于调试 |
| 2 | **每后端复制运行时** | 每个后端各写一份列表/字符串/RC shim | 语义漂移（如字符串比较 bug） | `x-abi` + `xrt.c` 唯一权威；Tier2 共享 shim |
| 3 | **只有 AST，没有类型化 IR** | 下游反复 `infer_expr_type`，`Unknown` 兜底 | 类型信息丢失，误编译 | FIR 一次算清；MIR/XIR 不再推断 |
| 4 | **无验证器的优化** | pass 直接改 IR，错误只在运行时暴露 | 静默误编译，难定位 | 每 pass 后 `verify_*`；验证失败阻断 |
| 5 | **宿主 CPU 决定目标代码** | 编译期读 `host_has_avx()` 发射 AVX | 交叉编译在目标上非法指令 | `TargetSpec` 决定特性；宿主只影响 driver 默认值 |
| 6 | **未知构造静默降级** | 未支持表达式生成 `rax=0`/`Null` | 错误代码而非编译错误 | 不支持的构造必须报 `Unimplemented`/诊断 |
| 7 | **全程序编译、无接口文件** | 每次从源码全量重算；LSP 无法增量 | 编译慢、IDE 卡、无法独立编译 | `.xif` + 查询缓存；模块级增量 |
| 8 | **单一 IR 包打天下** | 高层语义与低层优化挤在一个结构里 | 不变量冲突，后端各自打补丁 | HIR/FIR/MIR/XIR 分层，每层少而不变量 |
| 9 | **把内存管理当不可变细节** | 先做 arena，之后再补 RC；布局已渗透三处 | 迁移成本指数级上升 | 先定 ABI/RC 契约，再写后端；堆头 RC |
| 10 | **语法层多范式、实现层互相擦除** | trait/effect/newtype 在 lowering 被跳过 | 特性名存实亡 | FIR 显式化；擦除必须有语义等价证明 |

**共同点**：反模式都在“省一次设计”的地方省钱，最后在“跨后端/跨版本/跨工具”处付高利贷。XCA2 的顺序是**先契约、后实现**：ABI/RC/类型/接口先定，后端与优化后填。

---

## 附录 A：100 种语言全表

> 证据等级：S=有公开源码可核对；D=官方架构文档/论文；B=行为/产物观察；C=闭源。家族编号对应正文 2–11 节。
> “跨族”表示该语言还有另一种重要实现路径，附录只记主族。

| # | 语言 | 份额 | 主要编译器/实现 | 家族 | 证据 | 架构注记 |
|---|---|---|---|---|---|---|
| 1 | Python | 22.49% | CPython；PyPy | 3 | S | 特化解释器 + tier-2 uops + copy-and-patch JIT；PyPy 用 RPython 元追踪 JIT |
| 2 | C | 12.13% | GCC、Clang/LLVM、MSVC | 1 | S | GENERIC→GIMPLE-SSA→RTL；Clang AST→LLVM IR；多目标后端 |
| 3 | Java | 9.39% | javac + HotSpot（C1/C2/Graal） | 2 | S | 字节码 ABI；分层 JIT；去优化；GC |
| 4 | C++ | 8.04% | GCC、Clang、MSVC | 1 | S | 模板实例化/constexpr 在前端；SSA 优化；异常表 |
| 5 | C# | 2.99% | Roslyn + RyuJIT；NativeAOT | 2 | S | 红绿树/符号/绑定；CIL；分层编译 |
| 6 | JavaScript | 2.72% | V8、JSC、SpiderMonkey | 3 | S | Ignition/Maglev/TurboFan；LLInt/DFG/FTL；隐藏类/IC |
| 7 | R | 2.08% | GNU R | 3 | S | AST 求值 + 字节码编译器；ALTREP；向量化内建 |
| 8 | SQL | 1.77% | PostgreSQL、DuckDB、HyPer 等 | 10 | S/D | 解析→逻辑计划→代价优化→物理算子；向量化/编译执行 |
| 9 | Rust | 1.69% | rustc | 1/4/5 | S | 查询系统；HIR/THIR/MIR；borrowck；LLVM/Cranelift |
| 10 | PHP | 1.65% | Zend Engine | 3/7 | S | opcode VM；opcache；JIT；RC + 循环收集器 |
| 11 | Visual Basic | 1.57% | VB.NET（Roslyn）；VB6（遗留） | 2 | S/C | VB.NET 走 CIL；VB6 p-code/native（闭源） |
| 12 | Scratch | 1.45% | scratch-vm | 10 | S | 块 IR → JS VM；可视化/教育；错误恢复友好 |
| 13 | Go | 1.40% | gc 编译器；gccgo | 1 | S | syntax→types2→unified IR→SSA→机器码；逃逸分析 |
| 14 | MATLAB | 1.37% | MathWorks（闭源） | 3/10 | D/C | JIT/加速器；数组语义；MATLAB Coder→C |
| 15 | Perl | 1.14% | perl5 | 3/7 | S | optree 解释器；引用计数；B 后端 |
| 16 | Swift | 0.97% | Swift 编译器 | 1/5/7 | S | AST→SIL（所有权/ARC）→LLVM IR；SourceKit |
| 17 | Fortran | 0.95% | gfortran、flang | 1 | S | GCC/LLVM 前端；数组/归约优化；与 C ABI 互操作 |
| 18 | Dart | 0.94% | Dart CFE + VM；dart2js | 3/8/9 | S | CFE→kernel IR→JIT/AOT/JS；isolate；snapshot |
| 19 | Assembly language | 0.89% | GAS、NASM、MASM | 1 | S/D | 汇编器而非编译器；指令编码/重定位/链接 |
| 20 | Delphi/Object Pascal | 0.88% | Delphi（闭源）、Free Pascal | 1 | C/S | 原生编译器；RTTI；Free Pascal 自举 |
| 21 | SAS | 0.81% | SAS（闭源） | 10 | C | DATA 步解释/编译；统计过程；宏系统 |
| 22 | Classic Visual Basic | 0.74% | VB6（闭源） | 2 | C | p-code/native 双路径；COM 互操作 |
| 23 | Lua | 0.68% | PUC Lua；LuaJIT | 3 | S | 寄存器 VM；LuaJIT trace JIT；轻量嵌入 |
| 24 | Ada | 0.68% | GNAT（GCC 前端） | 1 | S | 强类型/契约；GCC 后端；SPARK 验证工具链 |
| 25 | ABAP | 0.62% | SAP（闭源） | 10 | C | ABAP 字节码/运行时；数据库紧耦合 |
| 26 | Julia | 0.61% | Julia | 1/3 | S | 多重分派；类型推断；LLVM JIT |
| 27 | VBScript | 0.59% | Microsoft（闭源） | 3 | C | 解释器；COM 宿主 |
| 28 | PL/SQL | 0.58% | Oracle（闭源） | 10 | D/C | 编译为字节码/DIANA；数据库内执行 |
| 29 | Objective-C | 0.55% | Clang | 1/7 | S | Clang→LLVM IR；ARC；消息发送 |
| 30 | COBOL | 0.48% | GnuCOBOL、IBM Enterprise COBOL | 1/10 | S/C | GnuCOBOL→C；固定格式/十进制算术/事务 |
| 31 | Prolog | 0.44% | SWI-Prolog、GNU Prolog | 6/10 | S | WAM；子句索引；JIT/原生编译 |
| 32 | Ladder Logic | 0.41% | PLC 厂商（闭源） | 10 | C | IEC 61131-3；梯形图→指令表/字节码 |
| 33 | Ruby | 0.36% | CRuby；JRuby/TruffleRuby | 3 | S | YARV 字节码；YJIT/ZJIT；动态类型 |
| 34 | Lisp | 0.36% | SBCL、CCL、ECL | 6 | S | 原生编译器；CLOS；宏展开；类型推断 |
| 35 | Kotlin | 0.35% | Kotlin K2 | 2/4/5/1 | S | FIR/IR；JVM/JS/Native/Wasm；空安全 |
| 36 | ML | 0.33% | SML/NJ、MLton、OCaml | 6 | S | CPS/全程序优化；HM 推断；模式匹配 |
| 37 | Scala | 0.32% | Scala 3（dotc） | 2/5/6 | S | TASTy；given/implicit；JVM/JS/Native |
| 38 | Wolfram | 0.28% | Wolfram Language（闭源） | 3/10 | D/C | 符号重写；WVM 字节码；笔记本 |
| 39 | D | 0.27% | DMD、LDC、GDC | 1 | S | 前端共享；DMD 后端/LDC→LLVM/GDC→GCC |
| 40 | OCaml | 0.27% | OCaml | 1/6 | S | 字节码/native；Flambda；5.x effect handlers |
| 41 | Haskell | 0.24% | GHC | 6 | S | Core→STG→Cmm；字典传递；惰性；LLVM 可选 |
| 42 | TypeScript | 0.23% | tsc；tsgo | 4/8 | S | 语言服务/增量；类型擦除→JS；tsgo 原生移植 |
| 43 | LabVIEW | 0.23% | NI（闭源） | 10 | D/C | 数据流图；G 编译器；FPGA/实时目标 |
| 44 | Xojo | 0.23% | Xojo（闭源） | 8 | C | 跨平台原生编译；面向对象 BASIC |
| 45 | XSLT | 0.22% | Saxon、libxslt | 10 | S | 模板匹配；XPath 编译；树转换 |
| 46 | MS-DOS batch | 0.22% | cmd.exe（闭源） | 10 | C | 命令解释器；批处理控制流 |
| 47 | (Visual) FoxPro | 0.20% | Microsoft（闭源） | 3/10 | C | p-code/原生；数据库绑定 |
| 48 | Transact-SQL | 0.20% | SQL Server（闭源） | 10 | D/C | 查询编译器/优化器；过程式扩展 |
| 49 | Solidity | 0.20% | solc | 8 | S | Solidity→Yul→EVM 字节码；优化器；ABI |
| 50 | SystemVerilog | 0.18% | 商业仿真器；Verilator/Yosys | 10 | S/C | 仿真/综合；Verilator→C++；事件驱动 |
| 51 | ActionScript | — | AVM2（Tamarin 遗留） | 2/9 | B/C | 字节码 VM；JIT（历史） |
| 52 | Apex | — | Salesforce（闭源） | 2 | C | 类 Java 字节码；多租户运行时 |
| 53 | Applescript | — | Apple OSA（闭源） | 10 | C | 自然语言式脚本；OSA 组件 |
| 54 | Bash | — | GNU bash | 3/10 | S | yacc 解析；解释执行；作业控制 |
| 55 | BBC BASIC | — | 多种实现 | 3 | B | 解释器/编译器；教育 |
| 56 | BlitzMax | — | BlitzMax NG | 8 | S | BASIC→C→原生；模块系统 |
| 57 | Bourne shell | — | 历史 sh | 3/10 | S/D | 解释器；管道/重定向 |
| 58 | C shell | — | csh/tcsh | 3/10 | S | 解释器；交互式作业控制 |
| 59 | C++/CLI | — | MSVC | 2 | D | C++→CIL；托管/非托管混合 |
| 60 | Caml | — | OCaml | 6 | S | OCaml 前身；HM/模式匹配 |
| 61 | Cangjie | — | 华为 Cangjie | 1 | S/D | LLVM 后端；并发/安全；2024 开源 |
| 62 | Ch | — | SoftIntegration | 3 | C | C/C++ 解释器；嵌入式脚本 |
| 63 | CLIPS | — | CLIPS | 10 | S | 规则引擎；RETE；事实增量匹配 |
| 64 | Clojure | — | Clojure/JVM | 2/6 | S | JVM 字节码；持久化数据结构；宏 |
| 65 | Common Lisp | — | SBCL/CCL/ECL | 6 | S | 原生/C 后端；CLOS；条件系统 |
| 66 | cT | — | TIOBE 相关 | 10 | C | 公开资料有限；按专用语言处理 |
| 67 | Elixir | — | Elixir | 6/9 | S | 编译到 BEAM；宏；OTP |
| 68 | Erlang | — | Erlang/OTP | 6/9 | S | BEAM 字节码；进程隔离；JIT；热更新 |
| 69 | F# | — | FSharp.Compiler.Service | 2/6 | S | CIL；类型推断；计算表达式；Fable→JS |
| 70 | FreeBASIC | — | FreeBASIC | 8 | S | BASIC→C/原生；自举 |
| 71 | GML | — | GameMaker（闭源） | 8 | C | 游戏脚本；→C++/VM |
| 72 | Groovy | — | Groovy | 2 | S | JVM 字节码；invokedynamic；AST 转换 |
| 73 | Hack | — | HHVM | 2/3 | S | Hack→HHBC→JIT；类型检查器 |
| 74 | Inform | — | Inform 6/7 | 10 | S | Z-machine/Glulx 字节码；交互小说 |
| 75 | Io | — | Io | 3 | S | 原型对象；小 VM；消息传递 |
| 76 | JavaFX Script | — | 遗留 | 2 | B | JVM 字节码；已停止 |
| 77 | JScript | — | Microsoft（闭源） | 3 | C | 遗留 JS 引擎；COM 宿主 |
| 78 | JScript.NET | — | Microsoft（闭源） | 2 | C | .NET JS 编译器；遗留 |
| 79 | Logo | — | 多种实现 | 3/10 | B | 海龟绘图；解释器；教育 |
| 80 | Modula-2 | — | GNU Modula-2 | 1 | S | GCC 前端；强类型/模块 |
| 81 | MQL5 | — | MetaTrader（闭源） | 10 | C | 交易脚本；专用运行时 |
| 82 | OpenCL | — | Clang 系 | 1 | S | OpenCL C→LLVM IR；设备目标 |
| 83 | OpenEdge ABL | — | Progress（闭源） | 10 | C | ABL 编译器/VM；数据库/事务 |
| 84 | PL/I | — | IBM、Iron Spring | 1/10 | C/D | 全语言特性；固定格式；遗留系统 |
| 85 | PowerShell | — | PowerShell Core | 2/10 | S | AST→CIL/表达式树；管道对象流 |
| 86 | Programming Without Coding Technology | — | PWCT | 10 | B | 可视化编程；代码生成 |
| 87 | Q | — | Kx（闭源） | 10 | C | 数组语言；列式内存；解释/JIT |
| 88 | RPG | — | IBM（闭源） | 10 | C | 固定格式；数据库/事务 |
| 89 | S | — | R 前身（闭源） | 10 | C | 统计语言；向量化 |
| 90 | Simulink | — | MathWorks（闭源） | 10 | D/C | 框图→C（Embedded Coder）；仿真调度 |
| 91 | Structured Text | — | PLC 厂商 | 10 | C | IEC 61131-3；→指令表/字节码 |
| 92 | Tcl | — | Tcl/Tk | 3 | S | 字节码编译器；解释器；嵌入 |
| 93 | thinBasic | — | thinBasic（闭源） | 3 | C | BASIC 解释器；Windows |
| 94 | VHDL | — | GHDL、商业工具 | 10 | S/C | VHDL→LLVM/mcode；仿真/综合 |
| 95 | WebAssembly | — | V8/Wasmtime/Binaryen | 9 | S | 类型化栈机；验证/沙箱；多 JIT 后端 |
| 96 | X++ | — | Microsoft Dynamics | 2 | D/C | 编译到 CIL；ERP 专用 |
| 97 | xBase | — | dBase/Clipper 系 | 3/10 | C/B | 数据库脚本；解释/编译 |
| 98 | XQuery | — | Saxon、BaseX | 10 | S | XPath/XQuery 编译；树/序列处理 |
| 99 | Z shell | — | zsh | 3/10 | S | 解释器；补全/作业控制 |
| 100 | Zig | — | Zig 自举编译器 | 1 | S | AST→ZIR→AIR→LLVM/自研后端；comptime |

---

## 附录 B：参考编译器源码索引

> 以下仓库是本文家族分析的源码依据；路径为仓库内关键目录（以各项目当前布局为准）。

| 仓库 | 关键目录 | 用途 |
|---|---|---|
| `rust-lang/rust` | `compiler/rustc_{hir,middle,mir_build,borrowck,codegen_llvm}`、`compiler/rustc_query_system` | 查询系统、HIR/THIR/MIR、借用检查 |
| `rust-lang/rust-analyzer` | `crates/{base-db,hir-def,hir-ty,syntax}` | Salsa/无损语法/IDE |
| `llvm/llvm-project` | `clang/lib/{Sema,CodeGen}`、`llvm/lib/{IR,Transforms,CodeGen}`、`mlir/lib/{IR,Conversion,Dialect}` | SSA/优化/MLIR 方言 |
| `gcc-mirror/gcc` | `gcc/{c-family,tree-ssa,gimple,rtl}` | GIMPLE-SSA/RTL |
| `golang/go` | `src/cmd/compile/internal/{syntax,types2,noder,ssa,ssagen,walk}` | 快速 SSA 编译器 |
| `swiftlang/swift` | `lib/{Sema,SIL,SILOptimizer,IRGen}` | SIL/ARC |
| `python/cpython` | `Python/{compile.c,bytecodes.c,optimizer_bytecodes.c,jit.c}`、`Tools/jit` | 特化解释器/copy-and-patch |
| `v8/v8` | `src/{interpreter,maglev,compiler/turbofan,objects}` | 分层 JIT/隐藏类 |
| `WebKit/WebKit` | `Source/JavaScriptCore/{llint,baseline,dfg,ftl}` | 四层 JIT |
| `openjdk/jdk` | `src/hotspot/share/{opto,c1,interpreter}`、`src/jdk.compiler` | C1/C2/javac |
| `dotnet/roslyn` | `src/Compilers/{Core/Portable,CSharp/Portable}` | 红绿树/绑定/增量 |
| `dotnet/runtime` | `src/coreclr/jit` | RyuJIT |
| `JetBrains/kotlin` | `compiler/{fir,ir,backend}` | FIR/统一 IR |
| `scala/scala3` | `compiler/src/dotty/tools/dotc/{typer,transform,backend}` | TASTy/dotc |
| `microsoft/TypeScript` | `src/compiler`、`src/services` | 语言服务/增量 |
| `microsoft/typescript-go` | `internal/` | tsgo 原生移植 |
| `ziglang/zig` | `src/{AstGen,Sema,Zir,Air,codegen}` | ZIR/AIR/自研后端 |
| `dlang/dmd` | `compiler/src/dmd/{frontend,backend}` | D 前端/后端 |
| `nim-lang/Nim` | `compiler/{ast,sem,codegen,vm}` | 源到源/ARC |
| `crystal-lang/crystal` | `src/compiler/crystal/{semantic,codegen}` | LLVM 后端 |
| `koka-lang/koka` | `src/{Syntax,Core,IR,Backend/C}`、`kklib` | Perceus/evidence passing |
| `ghc/ghc` | `compiler/GHC/{Core,Stg,Cmm,StgToCmm}` | Core/STG/Cmm |
| `ocaml/ocaml` | `middle_end/{flambda,clambda}`、`backend/cmm` | Flambda/Cmm |
| `erlang/otp` | `erts/emulator/beam`、`lib/compiler/src` | BEAM |
| `elixir-lang/elixir` | `lib/elixir/src` | 编译到 BEAM |
| `sbcl/sbcl` | `src/compiler`、`src/runtime` | 原生 Lisp |
| `SWI-Prolog/swipl-devel` | `src/{pl-comp.c,pl-wam.c,pl-vmi.c}` | WAM/JIT |
| `php/php-src` | `Zend/`、`ext/opcache/jit` | opcode/JIT/循环收集器 |
| `ruby/ruby` | `compile.c`、`yjit/src`、`zjit` | YARV/YJIT/ZJIT |
| `LuaJIT/LuaJIT` | `src/{lj_parse,lj_ir,lj_opt,lj_asm,lj_trace}` | trace JIT |
| `lua/lua` | `lparser.c`、`lcode.c`、`lvm.c` | 寄存器 VM |
| `dart-lang/sdk` | `pkg/front_end`、`runtime/vm` | CFE/kernel/JIT/AOT |
| `JuliaLang/julia` | `src/{ast,interpreter,codegen}`、`base/compiler` | 多重分派/LLVM |
| `ethereum/solidity` | `libsolidity`、`libyul`、`libevmasm` | Solidity/Yul/EVM |
| `verilator/verilator` | `src` | Verilog→C++ |
| `ghdl/ghdl` | `src` | VHDL→LLVM/mcode |
| `facebook/hhvm` | `hphp/{compiler,runtime/vm/jit}` | HHBC/JIT |
| `PowerShell/PowerShell` | `src/System.Management.Automation/engine/{parser,compiler}` | AST→CIL |
| `wch/r-source` | `src/main/{eval.c,bytecode.c}` | R 解释器/字节码 |
| `gnu-cobol/gnu-cobol` | `cobc/` | COBOL→C |
| `fpc/`（Free Pascal） | `compiler/` | 自举 Pascal |
| `tcltk/tcl` | `generic/tclCompile.c`、`tclExecute.c` | 字节码解释器 |
| `Cangjie-SIG` | 编译器/运行时 | 华为 Cangjie |

---

## 附录 C：术语表

| 术语 | 含义 |
|---|---|
| **SSA** | Static Single Assignment；每个值只赋值一次，用 phi 合并控制流 |
| **phi** | SSA 中在控制流汇合点选择来自不同前驱的值 |
| **支配树/支配边界** | 决定 phi 插入位置与循环分析的基础结构 |
| **mem2reg** | 把可变局部变量提升为 SSA 值的过程 |
| **HIR/THIR/FIR/MIR/LIR** | 高层/类型化/完整化/中层/低层中间表示 |
| **Perceus** | Koka 的编译期引用计数算法：borrow inference + dup/drop + reuse |
| **FBIP** | Fully In-Place Functional Programming；函数式数据的原地复用 |
| **drop specialization** | 为具体类型生成专用析构函数，避免运行时分支 |
| **evidence passing** | 把 effect handler/类型类实例作为字典参数传递的 lowering |
| **one-shot/multi-shot continuation** | 续延只能恢复一次/可恢复多次 |
| **relooper** | 把任意 CFG 重新结构化成语义等价的结构化控制流 |
| **legality / conversion target** | MLIR 式方言转换中声明哪些 op/type 合法 |
| **red-green tree** | 无损语法树：green 为位置无关不可变节点，red 为带父/偏移的视图 |
| **query system** | 把编译阶段建模为带依赖图的记忆化查询 |
| **revision** | 查询系统中输入版本号；用于失效与重算 |
| **interface file** | 跨编译单元传递签名/类型/实例/布局的元数据文件 |
| **ABI** | 应用二进制接口：调用约定、布局、符号、异常/RC 约定 |
| **DWARF** | 调试信息格式：行表、变量、类型、栈帧 |
| **Bacon–Rajan** | 增量循环收集算法：trial deletion + 标记，用于 RC 环回收 |
| **STW** | Stop-The-World；GC 暂停整个程序 |
| **PGO** | Profile-Guided Optimization；用运行时剖面指导优化 |
| **deoptimization** | 优化假设失效时回退到解释器状态 |
| **inline cache** | 动态语言中缓存调用点类型/形状的机制 |
| **RETE** | 规则引擎的增量模式匹配网络 |
| **WAM** | Warren Abstract Machine；Prolog 的抽象机 |
| **TASTy** | Scala 3 的可序列化类型树 |
| **CIL** | .NET 公共中间语言 |
| **BEAM** | Erlang 虚拟机/字节码 |
| **EVM** | 以太坊虚拟机字节码 |
| **Z-machine/Glulx** | Inform/交互小说的虚拟机 |

---

## 附录 D：源码阅读路线

> 读编译器源码的最快路径不是“从头读到尾”，而是：**入口 → 核心数据结构 → 一个 pass/后端端到端 → 再扩展**。下表给出每个代表实现的最小路线。

| 编译器 | 建议顺序 | 重点 |
|---|---|---|
| rustc | `rustc_driver` → `rustc_interface` → `rustc_hir` → `rustc_mir_build` → `rustc_mir_transform` → `rustc_borrowck` → `rustc_codegen_llvm` | 查询系统、HIR/THIR/MIR、借用检查 |
| LLVM | `llvm/lib/IR` → `llvm/lib/Analysis` → `llvm/lib/Transforms/Scalar` → `llvm/lib/CodeGen/SelectionDAG` → `llvm/lib/Target/X86` | pass 管理、SSA、指令选择 |
| GCC | `gcc/c-family` → `gcc/gimple` → `gcc/tree-ssa` → `gcc/rtl` | GENERIC/GIMPLE-SSA/RTL |
| Go | `src/cmd/compile/internal/{syntax,types2,noder,walk,ssa,ssagen}` | 快速前端、逃逸分析、SSA |
| CPython | `Python/compile.c` → `Python/bytecodes.c` → `Python/optimizer_bytecodes.c` → `Tools/jit` | 特化指令、tier-2、copy-and-patch |
| V8 | `src/interpreter` → `src/maglev` → `src/compiler/turbofan` → `src/objects` | 隐藏类、IC、分层 JIT、去优化 |
| Roslyn | `src/Compilers/Core/Portable/Syntax` → `Symbols` → `Binding` → `Emit` | 红绿树、符号、增量 |
| Kotlin | `compiler/fir` → `compiler/ir` → `compiler/backend` | FIR、统一 IR、多后端 |
| GHC | `compiler/GHC/Core` → `GHC/Stg` → `GHC/StgToCmm` → `GHC/Cmm` | 字典传递、STG、惰性 |
| Koka | `src/Syntax` → `src/Core` → `src/IR` → `src/Backend/C` + `kklib` | Perceus、evidence passing |
| Zig | `src/AstGen.zig` → `src/Sema.zig` → `src/Zir.zig`/`src/Air.zig` → `src/codegen` | comptime、ZIR/AIR |
| Swift | `lib/Parse` → `lib/Sema` → `lib/SIL` → `lib/SILOptimizer` → `lib/IRGen` | SIL 所有权、ARC |
| BEAM | `erts/emulator/beam/beam_load.c` → `beam_exec` → `erl_process.c` | 字节码加载、调度、进程 |
| WebAssembly | V8 `src/wasm`；Wasmtime `cranelift`；Binaryen `src` | 验证、沙箱、基线/优化 JIT |
| PostgreSQL | `src/backend/parser` → `src/backend/optimizer` → `src/backend/executor` | 逻辑/物理计划、代价模型 |

**读法建议**：

1. 先找“入口函数”（`main`/driver/compile）与“最小数据结构”（IR 节点/类型/符号表）。
2. 选一个最小程序（hello/fib），用 `--emit`/调试打印跟一遍完整流水线。
3. 只精读一个 pass 或一个后端；其余按接口/不变量理解。
4. 对照本文的家族表，问三个问题：它的不变量是什么？验证器在哪？失败时是报错还是静默降级？

