# X 语言设计研究依据（Keenable 检索记录）

> 日期：2026-12-19 · 状态：设计过程记录 · 配套设计：[x-language-from-scratch-design.md](x-language-from-scratch-design.md) · 文法：[x-language-from-scratch.ebnf](x-language-from-scratch.ebnf)

本文件记录用 Keenable 检索、抓取公开资料后，如何把证据转化为 X 语言词法与语法设计的决定。检索重点：自然语言第一、非程序员可读、避免隐藏规则、字符串表达、命名参数、范围写法、错误信息与形式化验证方法。

## 1. 检索到的关键证据

### 1.1 自然编程（Natural Programming）

**来源**：B. A. Myers et al., *Natural Programming Languages and Environments*, Communications of the ACM, 2004；CMU Natural Programming 项目页与讲义。
<https://cacm.acm.org/research/natural-programming-languages-and-environments>
<https://cs.cmu.edu/~natprog/papers/Myers2004NaturalProgramming.pdf>
<https://cs.cmu.edu/~natprog/papers/NatProg%202017%20generalized.pdf>

要点：

- 设计与评估原则：把可用性当作一等目标；先理解目标用户（这里是非程序员）自然如何表达解决方案；按证据设计；迭代做用户研究。
- **接近映射（closeness of mapping）**：语言越贴近使用者的原始心理计划，转换成本越低；“环境按非程序员的预期工作，更有吸引力，也让人更自信、更高效。”
- **避免误导性外观**：同一段文本不要对应不同含义，警惕容易误读的语法；Pane 与 Myers 对新手编程系统的可用性指南也强调这一点（见 TC 论文第 6 章 <https://cs.cmu.edu/~rcm/papers/thesis/ch6.pdf>）。
- 非程序员更常用规则式（“当……就……”）表达与聚合/查询操作，而不是显式循环与布尔公式；他们常在布尔表达式上出错。
- 自然语言式编程要吸取自然语言，但不应让用户误以为系统能理解任意自由英语。

**对 X 设计的影响**：

- 设计原则把“可读性是第一位的、普通人也能读懂”写成硬标准；`when` 保留“当……时”的规则形状，`if`/`for ... in`/`while` 用完整英文词。
- 保留显式语法标记（`type T named n`）与单一含义，避免“靠 PascalCase 猜类型”这类误导性外观。
- 在标准库与开放问题中强调：常见操作应提供方法化的聚合/查询 API（如 `items.where(...)`、`items.count(...)`）；自然编程研究显示非程序员更偏好聚合操作，这一点在后续标准库设计中继续验证。
- 本设计的开放问题包含“对非程序员做对照阅读实验”，与自然编程的迭代评估方法一致。

### 1.2 关键字与语法直觉

**来源**：Stefik & Siebert 2013, *An Empirical Investigation into Programming Language Syntax*（ACM TOCE，DOI: 10.1145/2534973）；Stefik & Gellenbeck 2011；Lappi 等 2023 复制研究（Software Quality Journal，DOI: 10.1007/s11219-023-09631-7）。
<https://doi.org/10.1145/2534973>
<https://doi.org/10.1007/s11219-010-9106-7>
<https://link.springer.com/article/10.1007/s11219-023-09631-7>

要点：

- 新手把 `repeat`、`loop`、`again` 评为最直观的重复词；`for`、`while`、`foreach` 得分低；Lappi 等 2023 在芬兰大学生中复制了多数方向，并指出程序员的高分更多来自熟悉度。
- `and`/`or` 在程序员和非程序员中都是 AND/OR 的最高评分，高于 `||`、`|`、`∨` 等符号；这支持 X 只用英文词 `and`/`or`/`not`。
- Study 4 中传统 C 风格语言并不显著优于随机关键字安慰剂；Ruby 的 `for`/`in`/`..` 正确率低，说明“加更多英文词”不等于更好读；词是否直觉、语法结构是否一致更重要。
- Quorum 用单个 `=` 表示相等（Task 6 的 67% 正确率）仅有弱证据（n=12、2-1），不足以改变 X 的 `=`/`==`，但值得在文档与错误提示中解释。

**对 X 设计的影响**：

- 保留 `loop` 作为无条件重复的首选词；`for ... in`、`while` 需要显式文档说明。
- `and`/`or`/`not` 只用英文词，不引入 `&&`/`||`/`!` 或 `∧`/`∨`/`¬`。
- 阅读设计优先减少“词多但多义”：`when` 类型模式显式写 `type`，模式绑定用 `named`，值模式用逗号分隔，不再用 `|`。
- 对 `=` 与 `==` 的数学直觉差异写进文档与迁移提示，不仓促改运算符。

### 1.3 字符串插值

**来源**：*An Empirical Study on the Impact of String Interpolation on Program Readability and Comprehension*, arXiv:2611.39048 / ACM TOCE（2026），DOI 10.1145/3872269。
<https://arxiv.org/abs/2611.39048v1>
<https://danielogen.github.io/papers/toce-string-interpolation>
<https://github.com/unlv-evol/string-readability-study>

要点：

- 314 名有编程经验的参与者的随机对照实验（被试内重复测量）比较拼接与插值：拼接显著更慢，主效应 F(1, 5026) = 92.35, p < .001, η²_G = .018；在复杂表达式上更长。
- 定性反馈：插值更干净、更直观；偏好拼接主要来自熟悉度。参与者强调格式、变量高亮与 IDE 支持——可读性也取决于工具与约定，而不只是语法。

**对 X 设计的影响**：

- 推翻早先“首版不做字符串插值”的保守决定：双引号字符串支持 `{expression}` 插值，例如 `"Hello, {person.name}!"`；字面花括号用 `{{` / `}}`。
- 原始字符串（反引号）不做转义与插值；插值首版不带格式说明符（保持简单，格式化交给标准库）。
- 设计文档继续强调格式化器、语法高亮和编辑器支持。

### 1.4 错误信息

**来源**：P. E. Chapman（等），*Compiler Error Messages Considered Unhelpful: The Landscape of Text-Based Programming Error Message Research*, ITiCSE 2019；Barik 等 2018；Elm Guide。
<https://amirkamil.com/papers/iticse19.pdf>
<https://www.microsoft.com/en-us/research/wp-content/uploads/2019/10/barik_fse18.pdf>

要点：

- 眼动实验显示程序员确实阅读错误信息；阅读难度与读源码相近，且阅读错误信息的时间占调试总时间的 13–25%，能显著预测任务表现。
- 学生常觉得错误信息令人沮丧、困惑；应避免“非法/无效/错误”等负面措辞。
- 文献归纳的指南：提高可读性（平实词汇、不堆术语）、降低认知负荷（就近显示、不重复）、给出上下文（位置、符号、类型）、正面语气、给示例、给修复建议/提示、支持多层细节、脚手架、逻辑论证、及时报告。

**对 X 设计的影响**：

- 第 7 节“诊断与格式化原则”按此重写：平实语言、中性/建设性措辞、就近给出代码上下文、高置信度修复建议、支持多层细节、即时显示。
- 词法错误不携带旧 token 字面量（“幽灵 token”），不泄露内部脱糖名字。
- 旧语法迁移提示表（`..<` → `until`/`through`、`::` → `.` 等）。

### 1.5 命名参数

**来源**：*Named Arguments as Intersections, Optional Arguments as Unions*（ESOP 2025，DOI 10.1007/978-3-031-91121-7_14）；C++ 提案 N4172 *A proposal for named arguments for C++*；Rust 社区讨论。
<https://i.cs.hku.hk/~bruno/papers/esop25named.pdf>
<https://open-std.org/jtc1/sc22/wg21/docs/papers/2014/n4172.htm>
<https://internals.rust-lang.org/t/named-arguments-increase-readability-a-lot/12467>

要点：

- 命名参数提升调用点清晰度，例如 `copy(to: x, from: y)` 比 `copy(x, y)` 更自明；减少参数顺序错误。
- ESOP 2025 给出类型安全的基础（λiu 演算、Coq 形式化）；流行语言中命名与可选参数常见，但需注意调用点一致性。
- C++ N4172 提出 `name : value` 语法，强调阅读调用点时无需回查声明。

**对 X 设计的影响**：

- 保持函数调用、记录构造、变体构造、方法调用的命名参数语法 `name: value`（与字段/类型标注的 `:` 一致）。
- 匿名函数、`when` 模式字段也沿用 `label: pattern`，减少不同位置的语法切换。
- `Arg` 与 `PatternArg` 在 EBNF 中统一使用 `[MemberName ":"] ...`。

### 1.6 范围与区间记法

**来源**：Lupa 框架对 1 万个 Kotlin 项目的范围声明分析（ESEC/FSE 2022，DOI 10.1145/3524842.3528477）；*Designing the perfect range literal* 讨论；Dijkstra EWD 831、Rust RFC 3550（前期报告已引用）。
<https://dl.acm.org/doi/10.1145/3524842.3528477>
<https://softwareengineering.stackexchange.com/questions/64975/designing-the-perfect-range-literal>

要点：

- Kotlin 1 万项目、7 万余次范围用法中：`X..Y` 占 52.2%，`X until Y` 占 45.6%，其余两种写法合计 2.2%。
- 这说明英文词 `until` 的排除上界写法在真实代码中高度常用；同时 `..` 与 `until` 的包含规则差异仍是 Kotlin 学习者易混点（`..` 含上界、`until` 不含）。
- 讨论普遍强调：端点是否包含必须一眼可辨；用点号数量（`..` vs `...`）区分易看漏。

**对 X 设计的影响**：

- 用两个英文词直接把语义写出来：`until` = 不包含上界，`through` = 包含上界；不再用 `..` / `..<` / `..=` 点号。
- 切片写 `from 1 until 3`、`from 1 through 3`、`from 1`、`until 3`、`through 3`、`[:]`；不使用数学区间括号 `[a, b)`。
- 作为对比，旧 X 中 `..` 在切片等同于 `..<`、`for` 又拒绝 `..` 的含混设计被彻底移除。

### 1.7 形式化验证方法参考

**来源**：Lean 4 官方文档/发布页；Ilya Sergey 等 *langlib: Esoteric Programming Languages, Formally*（Lean 4，URM 编译器与图灵完备性证明）；多个 Lean 4 大步骤语义/确定性/类型保持项目（Leanified Hoare Logic、Yul Semantics、nanolang formalization 等）。
<https://github.com/ilyasergey/langlib>
<https://raw.githubusercontent.com/ilyasergey/langlib/master/docs/subleq/computability.md>
<https://github.com/facebookresearch/leanified-hoare-logic>
<https://github.com/powdr-labs/yul-semantics>
<https://github.com/jordanhubbard/nanolang/blob/main/formal/README.md>

要点：

- langlib 的 `TuringComplete` 证明思路：定义语言参考解释器/大步骤语义，再给出从通用计算模型（URM）到目标语言的**可运行编译器**，证明任何停机 URM 运行在目标语言中停机且结果一致；要求无 `sorry`、无自造公理。
- 大步骤语义适合证明：确定性、类型保持（大步骤版 type preservation）、实现解释器与关系语义的一致性。
- Lean 4 可以在不依赖 Mathlib 的情况下形式化小语言（多个项目采用零外部依赖）。

**对 X 设计的影响与正式化路线**：

- 最终设计下的 Lean 项目位于仓库 `formal/`（见 [formal/README.md](../formal/README.md)）：
  - 定义 X Core（类型标注的可变变量、表达式、块、赋值、`if`、`while`、`return`）；
  - 证明表达式求值类型保持、大步骤执行保持存储类型、大步骤执行确定性、类型检查器可靠且完备（可判定）；
  - 定义图灵机模型与 X Core 编译器，证明任意图灵机的停机运行都能被编译后的 X Core 程序模拟（图灵完备）；
  - 证明编译得到的程序通过类型检查器（类型安全 + 可行性）。
- 证明不依赖任何外部库，只有 Lean 4 核心工具链；所有定理 `sorry`-free，并检查公理依赖（仅标准 Lean 公理）。

## 2. 设计决定变更记录

| 设计点 | 检索前草案 | 检索后决定 | 依据 |
| --- | --- | --- | --- |
| 字符串插值 | 不做插值，用 `+` 拼接 | 双引号字符串支持 `{expr}` 插值，`{{`/`}}` 转义；原始字符串不插值 | 1.3 实证研究 |
| 命名参数 | 已有 `label: expr` | 保留并扩展到调用/构造/模式；在原则中强调调用点可读 | 1.5 |
| 范围写法 | `until` / `through` 英文词 | 维持，并明确移除点号与数学区间括号 | 1.6 + 前期研究 |
| 错误信息 | 6 条原则 | 扩展为 8 条，加入中性措辞、就近上下文、多层细节、修复建议 | 1.4 |
| 聚合/查询 | 未特别说明 | 写入开放问题与标准库方向：方法化聚合操作服务非程序员 | 1.1 |
| 类型模式 | `when ... is { type T named n }` | 维持，作为避免误导性外观的显式规则 | 1.1, 1.2 |

## 3. 来源清单

- B. A. Myers et al., *Natural Programming Languages and Environments*, CACM 2004. <https://cacm.acm.org/research/natural-programming-languages-and-environments>
- CMU Natural Programming Project: <https://cs.cmu.edu/~natprog/papers/Myers2004NaturalProgramming.pdf>, <https://cs.cmu.edu/~natprog/papers/NatProg%202017%20generalized.pdf>
- R. Pane & B. Myers, TC thesis Ch. 6 usability guidelines: <https://cs.cmu.edu/~rcm/papers/thesis/ch6.pdf>
- A. Stefik & S. Siebert, *An Empirical Investigation into Programming Language Syntax*, ACM TOCE 2013: <https://doi.org/10.1145/2534973>
- A. Stefik & E. Gellenbeck, 2011: <https://doi.org/10.1007/s11219-010-9106-7>
- Lappi et al., *A replication study on the intuitiveness of programming language syntax*, 2023: <https://link.springer.com/article/10.1007/s11219-023-09631-7>
- *An Empirical Study on the Impact of String Interpolation on Program Readability and Comprehension*, arXiv:2611.39048 / TOCE 2026: <https://arxiv.org/abs/2611.39048v1>, <https://danielogen.github.io/papers/toce-string-interpolation>
- *Compiler Error Messages Considered Unhelpful*, ITiCSE 2019: <https://amirkamil.com/papers/iticse19.pdf>
- Barik et al., *How Should Compilers Explain Problems to Developers?*, FSE 2018: <https://www.microsoft.com/en-us/research/wp-content/uploads/2019/10/barik_fse18.pdf>
- *Named Arguments as Intersections, Optional Arguments as Unions*, ESOP 2025: <https://i.cs.hku.hk/~bruno/papers/esop25named.pdf>
- C++ N4172, *A proposal for named arguments for C++*: <https://open-std.org/jtc1/sc22/wg21/docs/papers/2014/n4172.htm>
- Lupa: *A framework for large scale analysis of the programming language usage*, FSE 2022: <https://dl.acm.org/doi/10.1145/3524842.3528477>
- *Designing the perfect range literal* (StackExchange discussion): <https://softwareengineering.stackexchange.com/questions/64975/designing-the-perfect-range-literal>
- langlib (Lean 4 Turing completeness library): <https://github.com/ilyasergey/langlib>
- Lean 4 releases: <https://github.com/leanprover/lean4/releases>
