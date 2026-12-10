# X 编译器架构文档（2026）

本目录收录 X 编译器 2026 年的目标架构设计，以及两轮独立证据分析：TIOBE Top 100 语言（搜索热度）与 GitHub Top 100 语言实现项目（社区采用度）。

> **状态**：设计提案（2026-12-08）；M1 查询骨架已落地（`x-base`、`x-query`、`x-driver` 已加入 compiler workspace）。`x-driver` 的 `Session` 覆盖 source→parse→prepare（import 展开 + prelude 注入）→typecheck→HIR→MIR→LIR（含共享优化 pass），并提供结构化的 parse/typecheck 结果；模块解析规则由 `x-driver::DiskModuleLoader` 统一提供（CLI 内重复的 preparer 已删除）。`x run` / `x check` / `x compile` / `x build` / `x test` / `x bench` 与 LSP 诊断均已切到 driver，LSP 会话同样注入 stdlib 模块加载器，诊断与 `x check` 一致。取消会在查询边界以及 parser/typechecker 的声明、语句、表达式边界生效（单条超大表达式内部不设检查点）。M2 进行中：`x-syntax` 提供无损 token 树（保留 trivia、分隔符分组与错误恢复，`x compile --emit cst` 可查看，`to_source()` 逐字节往返），并按顶层 item 分区（推断 `module`/`import`/`function`/`class` 等语法类别，属性行归属其声明），支持 item 级增量重解析（只重词法化变化 item 及其左右邻居；50 个 `examples/` 文件全部通过逐字节、类别与增量一致性测试）；`x-xif` 提供确定性二进制头、SHA-256 内容哈希与函数签名表，driver 以查询方式产出接口，`x compile --emit iface` 输出 JSON，并新增 `x iface` 子命令（二进制导出/JSON/导入校验）与 `Session::module_interface` / `import_interfaces`：通过 `ModuleLoader::load_interface` 读取导入模块旁的 `.xif`，与当前源码重算的接口比对，报告 `Verified`/`Stale`/`Missing`/`Invalid`/`Unresolved`；接口签名类型以结构化 `TypeRepr` 树编码（`.xif` 格式 v2，无损覆盖 Record 字段、Union 变体、Wrapper、C FFI 类型与整数位宽），解码可逐字段还原 AST 类型。LSP 的定义/引用/大纲/悬停/补全（含 prelude 接口）已改为读取 driver 的 `SymbolIndexQuery`（基于无损树、parse 失败时仍可用；悬停签名来自 AST 渲染）。`x-syntax` 还提供声明/参数/块/语句/表达式级的 `SyntaxStructure`（driver 查询 `SyntaxStructureQuery`，`x compile --emit cst` 同时输出去重后的语法结构与 token 树），以及基于 token 树的无损格式化器：保留注释、字符串与插值原文，规范化缩进、空格与块布局，格式化幂等；`x fmt` 已切换到该实现，50 个 `examples/` 文件全部通过幂等、token 不变与结构嵌套/覆盖测试。M4 的 SSA MIR 已落地：`x-mir::ssa` 在 MIR CFG 上计算支配关系与支配边界，按活跃性插入剪枝 phi（避免死分支强制未定义值），完成支配树重命名，并以验证器检查单一定义、phi 前驱完整性与定义支配使用；driver 新增 `SsaQuery` / `Session::ssa`（构造后自动验证），`x compile --emit ssa` 输出文本形式，45 个可类型检查的 `examples/` 文件全部通过 SSA 构建与验证（其余 5 个为既有的解析/类型检查失败样例）。Perceus 的 SSA 分析第一步也已落地：`x-mir::perceus_ssa` 基于 `MirType` 分类 RC 值，收集显式 `dup`/`drop`、返回所有权转移与 `drop`→同类型 `alloc` 的 reuse 候选，并用 may-dropped 前向数据流验证 use-after-drop、double-drop 与 phi 入边 use-after-drop；driver 的 `OwnershipQuery`/`Session::ownership` 在 SSA 验证后运行该检查，`x compile --emit perceus` 输出报告。借用推断（Perceus 六步之首）也已落地：`x-mir::borrow::infer_borrows` 将 RC 参数视为 caller-owned 借用、用户函数 RC 返回视为 owned，`Alloc`/`Dup`/`Reuse` 与已知分配型运行时构造为 owned，`Assign` 解析为 canonical owner 的别名，投影/`Cast`/未知 extern 为 borrowed，混合 phi 视为 owned；写字段/索引/指针、`return`、`drop`、`reuse` 与 phi 入边为 consume 位点，借用值落到 consume 位点时报告 `requires_dup`。driver 新增 `BorrowQuery`/`Session::borrows`，`x compile --emit perceus` 同时打印借用推断摘要，45 个可类型检查示例全部通过。在此基础上新增 `x-mir::perceus_insert`：`insert_dups` 在每个需要所有权的 consume 位点前（或 phi 前驱末端 / `return` 前）插入 `Dup` 并改写操作数；`insert_drops` 用 owner-aware 活跃性（`Assign` 别名归一到 canonical owner，phi 入边计入前驱 live-out）在每个“引用在此死亡”的使用块内、最后一次使用之后插入 `Drop`：consume 块（store/return/phi 入边/reuse/显式 drop）、终结符读取该值的块与 live-out 块跳过；被 drop 的块在同一执行路径上互斥，因此兄弟分支各释放一次且不会双重释放，无 drop 也无 consume 位点的 owned 值才计为 `skipped`；`insert_reuse` 把同块内 `Drop x` 与其后同静态类型的 `Alloc T` 合成为 `Reuse x`（中间不得读 `x`，类型不得含 `Unknown`）。driver 新增 `DupInsertionQuery` / `PerceusInsertionQuery` 与 `Session::insert_dups` / `insert_perceus_ops`，插入后重新运行 SSA 与 RC 验证；`x compile --emit perceus` 打印 dup/drop/reuse/consume/跳过计数，45 个可类型检查示例全部通过（如 `hello.x` 插入 1 个 drop，`error_handling.x` 插入 24 个 dup、180 个 drop，75 个 owned 值由 consume 位点接管，0 个既无 drop 也无 consume）。同期修复了暴露出的 MIR lowering 缺口：字符串 `for` 循环降为 `strlen` + `x_str_char_at` 的真实 CFG、穷尽枚举 match 的默认块标为不可达、无尾表达式分支为 match 结果提供定义、动态 `Unknown` 可迭代值走列表循环。M5 的 ABI 契约开始落地：新增零依赖 `x-abi` crate，提供 `TargetSpec`（x86_64/aarch64/wasm32、OS、指针宽度、字节序）、C 兼容的 `AbiType`/`layout_of`（size/align/字段偏移）、`runtime_layout`（`XValue`、列表头与 32 字节 `XrtHeader`）及 `emit_c_header`/`emit_zig_constants`；单测直接读取 `library/runtime/xrt.h`，逐项校验生成的 `XRT_*` 常量与运行时一致（含 32 位指针目标）。M4 的运行时 RC 基础也已落地：`xrt.h` 定义 32 字节、16 字节对齐的 `XrtHeader`（rc/flags/kind/len/drop/reserved）与 `XRT_RC_FLAG_*`/`XRT_KIND_*`；`xrt.c` 实现 `xrt_alloc`/`xrt_retain`/`xrt_release`/`xrt_reuse`/`xrt_header_of`/`xrt_data`（非原子与 `ATOMIC` 两种计数路径、rc=0 时调用 drop 并回收、`STATIC` 对象忽略计数；`xrt_reuse` 在唯一所有权下原地回收同容量块，块过小则先析构旧内容再重新分配），以及 `XRT_DEBUG_ALLOC=1` 调试分配器（活跃分配计数、退出时泄漏报告、double free/invalid release 诊断，debug 模式保留已释放块以便二次释放可诊断）；`x-test-integration/tests/runtime_rc.rs` 用 `zig cc`/`cc` 编译真实 `xrt.c` 与 C harness，验证 retain/release 平衡、drop 恰好一次、零泄漏报告、泄漏报告、double free 终止，以及 `xrt_reuse` 的原地复用与扩容路径。该分配器已接到编译器生成的分配点：聚合分配经 `xrt_alloc_fields` 携带字段掩码，枚举/Result 的 boxed payload 经 `x_from_ptr_owned` 转移所有权，全局根在 `main` 返回前释放；`x_test_integration` 的运行时 harness 校验 retain/release 平衡、零泄漏、double-free 诊断与 `xrt_reuse`/`xrt_reuse_fields` 的原地回收。dup/drop/reuse 已降入 LIR：`Dup`/`Drop` 发射 `x_perceus_retain`/`x_perceus_release`（运行时按注册表安全忽略未跟踪指针），`Reuse` 发射 `x_reuse_bytes` 并由 `x-lir::use_rc_alloc` 改写为带字段掩码的 `xrt_reuse_fields`（唯一引用原地回收、释放旧字段、清零 payload、登记新掩码；共享或容量不足时消费旧引用并新分配）。Rust（RC 所有权）与 Zig/native 后端均已消费插入后的 SSA，可运行示例在 `XRT_DEBUG_ALLOC=1` 下报告零泄漏。drop 插入还做 all-paths 可用性分析（按逆后序放置，释放后立即 kill 可用性）：在“所有入边确定持有引用、本块不使用也不消费、且不是 live-out”的分支块/分支臂/循环出口补释放，菱形中一支把值存入对象而另一支完全不触碰、switch 无 payload 绑定的枚举匹配、以及循环在出口死亡的引用不再泄漏；环内块只释放环内定义的值（循环 phi/体内分配），循环不变量在出口释放。尚未完成：需要切边的临界边 drop（后继块无法 must 可用时保守跳过）、drop specialization、RC elision 与原子性，闭包转换，以及包管理与构建缓存等。M5 的 XIR 与后端契约已开始落地：新增 `x-xir` crate（Context/Operation/Region/Block/Value/Type/Location、六方言注册、确定性打印、验证器、固定点转换驱动、`PassManager`、可达/支配/可归约性分析、SSA MIR→XIR lowering、XIR→`x-abi` 类型桥、结构化控制流的状态机重建与块参数槽位），`x compile --emit xir` 与 driver 的 `XirQuery`/`Session::xir` 已可用，所有通过前端的 `examples/` 程序均可 lower 并通过验证；XIR 标准管线已有 const-fold 与 dce 两个 pass，`x compile --emit xir --print-ir-after-all` 输出未优化模块及每个 pass 后的确定性快照（两次运行逐字节一致）；`x-codegen` 新增 `Backend`/`DynBackend`/`BackendRegistry` 契约；Zig 后端的 `XValue`/`XList` 布局声明与 comptime 检查已改由 `x-abi::emit_zig_layout_helpers` 生成，native 与其余后端仍待迁移。M5 尚未完成：可归约 CFG 的 relooper 快速路径、`x.target` legalization/`--emit xir-legal`、Tier1/Tier2 后端改为消费 XIR、native 及剩余布局计算迁入 `x-abi`（唯一布局来源）、`x-conformance` 套件。
> 代码迁移从 [COMPILER_ARCHITECTURE_2026.md](./COMPILER_ARCHITECTURE_2026.md) 的第 8 章 M0 开始；本目录不包含代码改动。

## 文档

| 文档 | 内容 | 适合谁读 |
|---|---|---|
| [COMPILER_ARCHITECTURE_2026.md](./COMPILER_ARCHITECTURE_2026.md) | **主设计文档 v2.0**：12 条判断、双透镜证据、现状评估、目标架构 XCA2、17 篇 ADR、crate 结构、M0–M7 路线、风险、测试策略 | 编译器开发者、架构评审者、项目维护者 |
| [GITHUB_TOP100_LANGUAGE_IMPLEMENTATIONS_2026.md](./GITHUB_TOP100_LANGUAGE_IMPLEMENTATIONS_2026.md) | **第二轮证据**：GitHub Top 100 实现的方法、全表、Top 20 深读、80 抽样聚合、与 TIOBE 的交叉验证、15 条发现 | 想了解“社区实际采用什么架构”的读者、选型评审者 |
| [TIOBE_COMPILER_ANALYSIS_2026.md](./TIOBE_COMPILER_ANALYSIS_2026.md) | **第一轮证据**：TIOBE 2026-12 Top 100 的 10 大实现家族源码级分析、2026 趋势、附录 A（100 语言全表）/B（源码索引）/C（术语） | 想了解“为什么这样设计”的读者、编译器研究者 |
| [data/](./data/) | 可复现数据：候选池、Top 100 快照、原始元数据 | 想复核数字/重跑排序的读者 |
| 本文件 | 阅读顺序、文档权威关系、更新规则 | 所有人 |

> **v1 与 v2 的关系**：v1（仅 TIOBE）冻结在 git 提交 `b8e4e243`；v2 在同一文件上合并第二轮结论，`git diff b8e4e243 -- docs/architecture/COMPILER_ARCHITECTURE_2026.md` 即完整评审依据。主文档版本表记录每次证据基础变化。

## 推荐阅读顺序

### 只想快速了解结论

1. 主文档 [第 1 章 结论摘要](./COMPILER_ARCHITECTURE_2026.md#第-1-章-结论摘要)
2. 主文档 [1.2 架构总图](./COMPILER_ARCHITECTURE_2026.md#12-架构总图)
3. 主文档 [1.3 非目标](./COMPILER_ARCHITECTURE_2026.md#13-非目标明确不做)
4. GitHub 文档 [第 6 章 对 X 的 15 条发现](./GITHUB_TOP100_LANGUAGE_IMPLEMENTATIONS_2026.md#第-6-章-对-x-的-15-条发现)

### 想评审设计

1. 主文档第 1 章（结论）
2. GitHub 文档 [第 5 章 交叉验证](./GITHUB_TOP100_LANGUAGE_IMPLEMENTATIONS_2026.md#第-5-章-与-tiobe-第一轮的交叉验证)（证实/挑战/反例）
3. [第 4 章 现状评估](./COMPILER_ARCHITECTURE_2026.md#第-4-章-x-编译器现状评估)（每条断言带 `file:line`）
4. [第 5 章 目标架构](./COMPILER_ARCHITECTURE_2026.md#第-5-章-目标架构-xca2)
5. [第 6 章 ADR](./COMPILER_ARCHITECTURE_2026.md#第-6-章-关键设计决策adr)
6. [第 8 章 路线](./COMPILER_ARCHITECTURE_2026.md#第-8-章-迁移路线-m0m7) 与 [第 9 章 风险](./COMPILER_ARCHITECTURE_2026.md#第-9-章-风险与缓解)

### 想了解 GitHub 分析

1. [GitHub 文档第 1 节 方法与范围](./GITHUB_TOP100_LANGUAGE_IMPLEMENTATIONS_2026.md#第-1-章-方法与范围)
2. [第 2 章 Top 100 全表](./GITHUB_TOP100_LANGUAGE_IMPLEMENTATIONS_2026.md#第-2-章-top-100-全表)
3. [第 3 章 Top 20 深读](./GITHUB_TOP100_LANGUAGE_IMPLEMENTATIONS_2026.md#第-3-章-top-20-深读)
4. [第 4 章 80 抽样聚合](./GITHUB_TOP100_LANGUAGE_IMPLEMENTATIONS_2026.md#第-4-章-80-个抽样聚合)

### 想了解 TIOBE 分析

1. [TIOBE 文档第 1 节 方法](./TIOBE_COMPILER_ANALYSIS_2026.md#1-研究方法与证据等级)
2. 按家族阅读第 2–11 节
3. [第 12 节 2026 趋势](./TIOBE_COMPILER_ANALYSIS_2026.md#12-2026-年编译器架构的-10-个趋势)
4. [附录 A 100 语言全表](./TIOBE_COMPILER_ANALYSIS_2026.md#附录-a100-种语言全表)

## 文档权威关系

发生冲突时，按以下顺序裁决：

| 优先级 | 文档 | 角色 |
|---|---|---|
| 1 | [DESIGN_GOALS.md](../../DESIGN_GOALS.md) | **宪法**：语言设计目标的最终裁决依据 |
| 2 | [SPEC.md](../../SPEC.md)、[docs/](../) 下的语言规范（lexer/types/expressions 等；不含本目录） | **规范**：语法/语义的权威定义 |
| 3 | 本目录的设计文档 | **设计**：目标架构与迁移方案；与 1/2 冲突时以 1/2 为准 |
| 4 | [ARCHITECTURE_REVIEW.md](../ARCHITECTURE_REVIEW.md) | **现状事实**：2026-12 的代码核对基线；与设计文档对现状的描述冲突时，以该文件的实测为准 |
| 5 | GitHub/TIOBE 证据文档 | **证据**：用于支持或挑战设计判断；本身不是规范，也不直接产生代码要求 |
| 6 | 历史/愿景文档 | **无规范权威**；仅作设计史参考 |

### 特别说明

- **`ARCHITECTURE_REVIEW.md` 不被本目录编辑**。主文档第 4.8 节与附录 B 逐项标注了“采纳/延后/推翻”关系；推翻项（如 24 字节 `XValue`、P1.2 否决 `List<T>`）有明确理由。
- **`DESIGN_GOALS §3` 的张力**：宪法写“无 GC/无泄漏”，而本设计选择“允许环 + 可选非移动循环收集器”。主文档 [§4.10](./COMPILER_ARCHITECTURE_2026.md#410-design_goals-3-的张力与规范澄清建议) 单列澄清建议；在用户确认前，循环收集器只是“可选实验特性”，不代改宪法。
- **证据不投票**：GitHub Star 只用于选样本，不用于判优劣；任何“高星项目这么做”都必须回到仓库路径与语义证据，再经 ADR 门禁决定是否进入 X。
- **历史文档**：`docs/src/compiler-architecture.md`（旧 PIR/XIR/x-jit 设想）与 `COMPILER_ARCHITECTURE_RESEARCH.md`（旧 Top-20 调研）保留，但不再代表当前设计；阅读时以本目录为准。

## 基线与时点

- TIOBE 数据：**December 2026**，抓取于 2026-12-08；排名会随月份变化。
- GitHub 数据：**2026-12-08 快照**，候选池 211 个项目、Top 100 截断线 4,597 ★（#100 Gravity）/#101 4,506 ★（Janet）；数字以 [data/github_top100_2026-12-08.json](./data/github_top100_2026-12-08.json) 为准。
- 代码现状：**2026-12-08 工作树**，包含当时未提交的 LIR `const_fold`/`forward` 与 Native 优化改动。
- 文中 `file:line` 是当时的锚点；迁移后以符号名（函数/结构体/枚举）为准。
- 性能数字（Native 2–12× C、Zig 28/28 体素 ≤1.5× C）来自 `ARCHITECTURE_REVIEW.md` 的实测记录，不是本文重新测量。

## 更新规则

1. **设计变更**：先改主文档对应章节 + 新增/修订 ADR，再改代码；ADR 的“重新评估条件”触发时必须回到决策桌。
2. **现状变更**：代码合入后，更新主文档第 4 章的 `file:line` 锚点；不编辑 `ARCHITECTURE_REVIEW.md`（它是历史快照）。
3. **TIOBE 数据**：每年更新一次；新增语言/家族时同步附录 A 的 100 行表与证据等级。
4. **GitHub 数据**：每次刷新快照时同步更新 `data/*.json`、GitHub 文档的两张全表与分布、主文档版本表；星数变化不改架构结论，除非触发 ADR 的重新评估条件。
5. **宪法冲突**：任何与 `DESIGN_GOALS.md` 的冲突必须在主文档显式记录，并提交用户裁决；不得静默修改宪法。
6. **链接检查**：提交前跑一次 Markdown 链接检查（相对路径 + 锚点）。

## 评审清单（简版）

- [ ] 第 4 章每条现状断言可在代码中复核（`file:line` 或符号名）。
- [ ] ADR 均有选项、决策、后果、验收、重新评估条件。
- [ ] M0–M7 每阶段有可测量验收与回滚策略。
- [ ] 与 `DESIGN_GOALS` 18 条的映射无未说明的违背；§3 张力已单列。
- [ ] 与 `ARCHITECTURE_REVIEW` R1–R7/P0–P2 的采纳/延后/推翻逐项写明。
- [ ] 附录 A 覆盖 TIOBE 2026-12 全部 100 种语言，无遗漏/重复。
- [ ] GitHub Top 100 表与 JSON 逐项一致；#100/#101 边界已记录。
- [ ] 每条“证实/挑战”结论能指向 GitHub 文档章节或仓库路径。
- [ ] Mermaid/链接语法正确；文档可离线阅读。

---

*最后更新：2026-12-09。*
