# X 编译器架构文档（2026）

本目录收录 X 编译器 2026 年的目标架构设计，以及两轮独立证据分析：TIOBE Top 100 语言（搜索热度）与 GitHub Top 100 语言实现项目（社区采用度）。

> **状态**：设计提案（2026-12-08），尚未实现。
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

*最后更新：2026-12-08。*
