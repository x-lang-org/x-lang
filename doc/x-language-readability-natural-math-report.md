# X 语言可读性再研究：自然语言第一，数学语言只作适当简化

> 对象：`x-lang-org/x-lang`（分支 `docs/readability-report`，提交 `b4e874f64`） · 前期报告：[x-language-lexical-syntax-readability-report.md](x-language-lexical-syntax-readability-report.md) · 方法：deep-research（5 个检索角度、24 个来源、120 条断言、25 条三票对抗核验、确认 24、否决 1，合并为 12 条结论） · 日期：2026-12-18

这份报告在前期《让代码更好读：X 语言词法与语法研究报告》的基础上，按两个出发点再次研究 X 语言的可读性，并明确优先级：

1. **自然语言（第一位）**：在 AI 时代，代码越来越多由人与 AI 共同产生，非程序员也需要能读懂、审阅和信任代码。评价语法首先看它是否像普通语言：读起来不需要专门训练就能猜出含义；X 的哪些选择读起来像英语，哪些地方违背自然语言直觉？
2. **数学语言（辅助）**：只把数学语言当作适当的简化——吸收简单、广为人知的数学约定来减少歧义，不使用高级数学表示，因为大多数人的数学水平并不会太高。本报告不以“更像数学”作为可读性的改进目标。

研究通过公开实证研究、其他语言的设计文档与语言规范，对 X 的现有记法逐项对照。前期报告回答的是“X 的词法与语法现在是什么样、哪里会绊住读者”；本报告回答的是“以自然语言为第一标准、数学语言为简化辅助，外部研究与语言设计先例支持什么、X 该改什么”。

## 摘要

本报告以**自然语言为第一位的评价标准**：在 AI 时代，代码越来越多由人与 AI 共同产生，非程序员也需要能读懂、审阅和信任代码；数学语言只作为适当的简化，不使用高级数学表示。自然语言与数学语言两条线索的证据强度也不对称：关于关键字/符号直觉的实证研究最多源、最可复制；数学记号方面则主要只有语言设计先例与官方规范，几乎缺少直接的阅读实验。**没有一条经核验的结论来自直接在 X、非程序员或中文母语读者上做的实验**；X 的现状依据是前期报告与 `scanner.x`/`parser.x` 的源码核对，向外推演时需保持谨慎。

主要结论：

- **自然语言（第一）**：`loop`、`and`/`or`/`not`、完整词与 `snake_case` 命名、方法化内建调用、`export` 等选择有证据或成熟设计先例支持；`for ... in`/`while` 的直觉偏弱；`as`/`is`/`in` 存在角色过载；`when` 用 PascalCase 判定类型模式，是把风格约定升级成了语义规则。
- **数学语言（只作简化）**：只吸收日常数学中广泛熟悉、能减少歧义的简单记法（如 `x: T`、`->`、`|`、`=>`）；不采用 `[a, b)` 之类的高级/专门数学表示（且与 X 的 `[...]` 索引、切片类型冲突）。X 目前 `..`/`..<` 端点含混、且尚无 `..=` 闭区间，是最容易误读之处，应按“显式、统一、少符号”的方向修正；`and`/`or` 的单词取向优先于数学符号。
- **首要行动**：统一范围记号（`..<` 半开、`..=` 闭区间、`..` 只留开放尾部；若面向非程序员可进一步评估更口语化的 `until`/`through` 写法），显式化 `when` 的类型模式（如 `when v is type { ... }`），为 `for ... in`/`in`/`while` 与 `=`/`==` 的差异补齐文档与错误提示，保留已经做对的选择，随后对 X 自身（尤其非程序员）做对照阅读实验。

## 一、研究问题与方法

### 1.1 评价原则：自然语言第一，数学语言只作适当简化

1. **自然语言第一位**：在 AI 时代，代码越来越多由人与 AI 共同产生，非程序员也需要能读懂、审阅和信任代码。评价语法首先看它是否像普通语言：读起来不需要专门训练就能猜出含义，而不是看它是否“像数学”或“像某种规范”。
2. **数学语言只作适当的简化，且范围仅限 ASCII 字符**：只吸收日常数学中广泛熟悉、能减少歧义的简单约定（例如 `x: T`、`->`、`|`、`=>`、算术与比较运算）；不使用任何非 ASCII 数学符号（如 `≠`/`≥`/`≤`/`∀`/`∃`/`∈`），也不使用高级数学表示（集合构造 `{x | P(x)}`、函数映射 `f: A → B`、区间括号 `[a, b)` 等），因为大多数人的数学水平并不会太高。
3. **不追求“更像数学”**：数学记号只有在确实让非程序员也更容易读懂时才是优点；如果它增加符号密度、需要额外数学训练或与现有语法冲突，就应当避免。

### 1.2 研究问题

- 出发点一（自然语言，第一）：X 的语法选择在“读起来像英语”方面做得如何、还有哪些违背自然语言直觉的地方？
- 出发点二（数学语言，辅助）：哪些简单数学约定能作为适当的简化而提升可读性？哪些“数学化”的做法（高级表示、符号重叠、区间括号等）反而会增加非程序员的阅读负担？（类型与模式的记号、范围与区间、运算符优先级、函数签名记法等。）

### 1.3 方法

本报告由 deep-research 工作流生成，流程为：将问题拆解为 5 个检索角度 → 并检索与抓取 24 个来源 → 提取 120 条可证伪断言 → 对 25 条候选断言做三票对抗核验（需 2/3 否决才淘汰）→ 确认 24 条、否决 1 条 → 合并语义重复并按置信度排序，得到 12 条结论。

5 个检索角度：

1. 自然语言视角 · 实证与认知机制
2. 自然语言视角 · 他语言设计文档与规范
3. 数学语言视角 · 类型、模式、量词与集合记号
4. 数学语言视角 · 范围区间与运算符优先级
5. 反向与批判视角 · 像英语/像数学的局限与代价

### 1.4 证据分级

- **置信度 高**：多来源、可复制，或直接来自语言规范/官方设计文档的明确表述。
- **置信度 中**：单项研究、样本有限、存在未复现结果，或投票非全票。
- **置信度 低**：探索性小样本研究，仅作为待验证假设。

同时区分三类证据：**阅读实验**（最直接，但多为其他语言/其他语种学习者）> **语言设计先例与规范**（说明“可以这样做”，不等于“更容易读”）> **解释性类比**（最弱）。

## 二、出发点一：自然语言

### 2.1 实证证据

#### 循环词：`loop`/`repeat` 比 `for`/`while` 更直觉（高置信）

Stefik & Siebert（2013）Study 1 中，非程序员对循环词的 0–10 直觉评分：`repeat` 6.88、`again` 6.43、`loop` 6.30 居前；`foreach` 2.99、`while` 2.37、`for` 2.13 居末。Lappi 等（2023）的复制研究（158 应答、153 分析：90 程序员/63 非程序员，芬兰大学）复现了多数方向，并指出程序员给 `foreach`/`for`/`while` 较高评分（约 5.6–6.8）而非程序员约 2.4–2.8，作者推断这更多来自**熟悉度**而非自然语言贴合度。

X 同时有 `loop`、`while`、`for ... in`。建议把 `loop` 作为无条件重复的首选写法，并对 `for ... in`（尤其 `in`）与 `while` 提供显式教学/文档说明；不要因为它们是常见英文词就假设对新手自明，也不要再新增同义循环词。

来源：[Stefik & Siebert 2013](https://doi.org/10.1145/2534973)，[Stefik & Gellenbeck 2011](https://doi.org/10.1007/s11219-010-9106-7)，[Lappi 等 2023](https://link.springer.com/article/10.1007/s11219-023-09631-7)

#### C 风格语法不自动带来新手优势（中置信）

Study 4（6 种语言、72 名无编程经验新手）中，传统 C 风格语言没有显著优于随机关键字安慰剂 Randomo：Perl .429（p=.573）、Java .396（p=.922）对 Randomo .344 均未显著；显著胜出的只有 Ruby .558（p=.003）、Python .528（p=.011）、Quorum .508（p=.033）。

对 X 的启示：C 系表面语法本身不自动带来新手优势，X 把关键字改得更像英文**并不构成可读性证明**；需要 X 自己的学习/阅读实验。此外语言间差异不只是关键字（缩进、生态、语言复杂度等均为混淆变量），不能把 Ruby/Python 的优势单独归因于关键字英文度。注意：未显著不等于等价证明（Perl/Java 均值也高于 Randomo），且该准确率实验未被独立复制。

来源：[Stefik & Siebert 2013](https://doi.org/10.1145/2534973)

#### 更多英语词不等于更易理解；角色过载有风险（中置信）

Ruby 的 `for` 循环任务（Task 4，无参考表）中，新手 token 正确率仅为：`for` 18%、`in` 9%、`..` 27%。作者明确指出：简单地往语法里加更多英语词（例如 `in`、`then`）未必对新手有益（`then` 在 Exp 4 正确率仅 8%）；同时 Quorum 的直觉词 `repeat` 正确率 58%，提示“选词是否直觉”比“词多不多”更重要。

对 X：`in`（`for ... in` 与导入别名）、`as`（类型转换、模式绑定、导入别名）、`is`（`when` 模式与属性条件）都是普通英文词兼多角色，是高风险点。与其继续堆英文词，不如给 `when` 的类型模式提供明文记号并减少角色过载。

来源：[Stefik & Siebert 2013](https://doi.org/10.1145/2534973)

#### 逻辑运算符：`and`/`or` 比符号更符合直觉（高置信）

Lappi 等（2023）中，程序员与非程序员的 AND/OR 最高评分都是 `and`、`or`：非程序员 `and` 9.30、`or` 8.59；程序员 `and` 9.27、`or` 9.22；程序员的下一选择是 `||` 6.75、`|` 5.64、`∨` 4.26。

这直接支持 X 用 `and`/`or`/`not` 取代 `&&`/`||`/`!` 的选择。按“自然语言第一”的原则，X 应保持单词为规范写法，不引入 Unicode 数学符号 `∧`/`∨`/`¬` 作为主要形式；限定：`not` 属同类但未在该研究中直接测试；XOR 问题的两组偏好不一致。

来源：[Lappi 等 2023](https://link.springer.com/article/10.1007/s11219-023-09631-7)，[Stefik & Gellenbeck 2011](https://doi.org/10.1007/s11219-010-9106-7)

#### `=` 还是 `==`：一条需谨慎对待的线索（中置信，2-1 投票）

Study 4 的 Task 6 中，Quorum 用单个 `=` 表示相等，67% 新手正确放置；而用 `==` 的四组仅 0、0、.08、0（Randomo 为 .08，其相等 token 实为 `!`）。同时 Quorum 用同一个 `=` 做赋值也达到 100% 正确。

该证据只有单一任务、Quorum 组 n=12 且投票 2-1，不足以支撑 X 立刻改动。但 X（`=` 赋值、`==` 相等）与数学书写（`=` 相等）的冲突值得在文档和教学中正面说明；若未来讨论运算符改革，应把此证据纳入。建议至少在文档中说明 `=` 在 X 是绑定/赋值、数学式子中的 `=` 应读作 `==`，并考虑在错误提示里补充提醒。

来源：[Stefik & Siebert 2013](https://doi.org/10.1145/2534973)

#### 代码阅读与自然语言阅读：相似性取决于任务（中置信）

Binkley 等（2013）的 5 项研究（150 名参与者）发现：代码阅读/理解与自然语言阅读“根本上不同”；但当任务越接近读散文（例如把 SAT 文章片段改写为 camelCase/下划线形式），结果越与自然语言阅读研究一致——散文任务中 camelCase 更慢且准确率更低，而代码任务中则出现 camelCase 优势或无差异。

对 X 的启示：“读起来像英文”只能在具体阅读任务上检验，不能由自然语言直觉外推；大小写、下划线等只能是风格约定，不能像当前 `when` 用 PascalCase 判定类型模式那样成为语义规则。

来源：[Binkley 等 2013](https://link.springer.com/article/10.1007/s10664-012-9201-4)

#### 完整单词标识符有助于语义理解（中置信）

Hofmeister 等（2018）让 72 名职业 C# 开发者阅读 15 行片段：完整单词比缩写或单字母更快发现语义缺陷（合并约 19%，效应量小到中等 dz≈0.31–0.34）；语法错误查找则不受命名风格影响；单字母与缩写的差异不显著。不过 Scanniello 等（TOSEM 2017）、Beniamini 等（ICPC 2017）、Endres 等（TSE 2024）在不同任务/人群中未发现同等效应，2023 年的系统综述也指出标识符风格结论存在分歧。

对 X 的启示：这支持 `integer`、`boolean`、`character`、`function`、`concurrently`、`with_capacity`、`snake_case` 的完整词取向，不支持 `proc`/`const` 式缩写；但收益限于语义任务且效应中等，不要把它当作语法错误提示的论据。前期报告指出的 `complex64`（实为 128 位复数）属于“完整词仍可能误导”的反例。

来源：[Hofmeister 等 2018](https://link.springer.com/article/10.1007/s10664-018-9621-x)

#### 低置信线索：被挪用的英文词可能比新造词更误导（低置信）

Mason & Seton（2026）的探索性研究（第 1 周 n=27 新手）发现，构造关键字分类准确率 45.37% 高于被挪用英文词 32.36%（W=25.00, p=.005, d=.61），但任务中只有 4 个构造词 vs 19 个挪用词，作者明确警告存在严重混淆，不能下因果结论。

对 X 仅能作为待验证假设：`for`/`in`/`as`/`is` 这类复用词可能比 `loop`、`concurrently`、`export` 等更易被日常含义干扰，值得在命名评审中检查，而非据此改词。

来源：[Mason & Seton 2026](https://doi.org/10.3390/educsci16040657)

### 2.2 语言设计先例

- **Ada '83 的设计理由**把词法当作英语单词来处理：偏好完整词（`procedure` 而非 `proc`，`constant` 而非 `const`），完整词中又偏好较短者（`access` 而非 `reference`，`task` 而非 `process`）；下划线是有意义的“词间空格”（`BYTES_PER_WORD` 优于 `BYTESPERWORD`，`SPACE_PER_SON`、`SPACEPERSON`、`SPACE_PERSON` 是三个不同标识符）。→ 支持 X 的 `snake_case`、下划线词间隔与完整词关键字/API 命名；`concurrently`/`with_length_and_capacity` 这类长名需要在 Ada 偏好短词与 Swift“清晰优先于简洁”之间作自觉取舍。
  来源：[Ada '83 Rationale §2.1](http://archive.adaic.com/standards/83rat/html/ratl-02-01.html)，[Ada 2022 RM 2.3](https://ada-rapporteur-group.github.io/ARM/Ada_2022/RM-2-3.html)
- **Go 的设计**把语法视为语言的用户界面，以可读性与清晰度为目标，并把可解析性（不依赖类型信息/符号表）列为首要设计约束；采用 Pascal 式声明（名字在类型前、关键字引导），让类型语法与表达式语法分开，称其“增加语法但消除歧义”。→ X 继承的 `function`/`let`/`type` 关键字引导声明、`x: T` 名字在前与 `->` 独立的类型语法是有意为之的可读性资产；但 X 的 `when` 要靠 CamelCase/字面量/类型名启发式以及类型检查器二次猜测来决定值或类型匹配，违背“无需语义信息即可解析”的原则。为 `when v is type` 这类写法正名是恢复该原则的关键动作。
  来源：[Go SPLASH 2012](https://go.dev/talks/2012/splash.article)，[Go FAQ](https://go.dev/doc/faq)，[Go Spec](https://go.dev/ref/spec)
- **Swift API 设计指南**把“使用点清晰”列为最高目标且高于简洁，判断标准是调用点而非声明本身；调用点应读成合乎语法的英语短语（无副作用用名词短语如 `x.distance(to: y)`，有副作用用祈使动词短语如 `x.sort()`/`x.append(y)`）；首参是否省略标签由英文句法决定。→ X 的 `s.length()`、`s.appending(x)`、`m.remove(k)`、`ch.send(v)`、`ch.receive()`、`try_as<T>` 这类方法化内建与“名词 vs 动词”直觉一致，是 X 最像英语的部分。X 没有参数标签，Swift 的首参规则不能照搬，但新增 API 时以调用点朗读是否通顺应作为验收标准。
  来源：[Swift API Design Guidelines](https://swift.org/documentation/api-design-guidelines)

### 2.3 对 X 的对照

| X 的现有选择 | 证据与先例 | 评价与建议 |
| --- | --- | --- |
| `loop` / `while` / `for ... in` | 新手把 `repeat`/`loop` 评为最直观，`for`/`while` 最末；程序员高分源于熟悉度 | 保留并推广 `loop`；对 `for ... in`、`in`、`while` 提供显式文档/示例；不再新增同义循环词 |
| `and` / `or` / `not` | 两类人群的 AND/OR 最高评分都是单词形式 | 保持单词为规范形式；不引入 `∧`/`∨`/`¬` 作为规范或主要写法（自然语言第一） |
| 完整词（`function`、`integer`、`character`、`with_capacity`）与 `snake_case` | Ada '83 完整词与下划线先例；Hofmeister 2018（中置信）；Swift 清晰优先 | 保持方向；权衡长名；修正 `complex64` 的命名错位 |
| `export` 显式可见性 | 前期报告；显式声明更易判断 API 边界 | 保留；并统一 `public`/`private` 等别名（见前期报告） |
| 方法化内建 `s.length()`、`s.appending(x)`、`m.remove(k)`、`ch.send(v)`、`ch.receive()` | Swift 调用点应读成英语短语 | X 最像英语的部分；新增 API 以调用点朗读顺畅为验收标准 |
| `as` / `is` / `in` 多角色 | 更多英语词不保证更懂；角色过载增加猜测 | 减少角色过载；`when` 类型模式显式化；在文档中说明 `for ... in`、`is` 等用法 |
| `when` 的 PascalCase/字面量/类型名启发式 | Go 的“无需类型信息即可解析”原则；Binkley 2013（风格不应成为语义） | 改为显式 `when v is type { ... }`（或等价明文记号），删除解析器与 `types2` 两层启发式 |
| `=` 赋值、`==` 相等 | Quorum 单 `=` 线索（中置信，2-1，n=12） | 证据不足，暂不改动；在文档与错误提示中说明 `=` 与数学相等 `==` 的差异 |
| `let mutable`、`let` 不可变 | 完整词与显式意图有先例；前期报告指出可变性语义只落实了一半 | 词法方向可保留；语义落实属于前期报告的行动项 |

## 三、出发点二：数学语言——只作适当简化，不使用高级表示

### 3.1 数学记法进入语法的先例（高置信，仅作参考）

以下先例说明数学约定可以进入语言设计，但**不构成 X 引入高级数学表示的理由**；X 只应吸收其中简单、广泛为人熟悉的约定：

- **Ada '83** 明确允许在程序印刷列表中按传统数学记号书写复合定界符：`/=` 可排成 ≠、`>=` 可排成 ≥、`<=` 可排成 ≤（这是许可而非强制，源字符集仍为 ASCII）。
- **Swift** 把 `sin(x)` 这类既有数学记法列为例外：在特定领域（如数学）中，已有广泛先例的记号优先于“避免缩写”的规则，并允许自由函数；`sin(x)` 在数学界已使用数百年。
- **Julia** 用中缀冒号 `a:b`（步长 1）和 `a:s:b`（步长 s）表达含端点范围。

限定：Ada 的表述是 “can be represented” 而非强制；Julia 文档把它描述为 range，把它等同于“数学区间记法”只是解释性类比（标准数学区间用 `[a,b]`/`[a,b)`），且步长不能整除 `stop - start` 时终点会提前。就本报告的原则而言，这些只说明可能性，不等于对非程序员更可读。

来源：[Ada '83 Rationale](http://archive.adaic.com/standards/83rat/html/ratl-02-01.html)，[Swift API Design Guidelines](https://swift.org/documentation/api-design-guidelines)，[Julia Punctuation](https://docs.julialang.org/en/v1/base/punctuation)

### 3.2 X 已有的简单数学化记法

X 的若干记法已带简单的数学/逻辑风味：

- 函数签名 `function f(x: integer) -> integer`：名字在类型前、`->` 引向结果；
- `x: T` 类型标注；
- `interface Ordered = integer | float | string` 的 `|` 联合/约束；
- `when` 的 `=>` 分支与 `is` 匹配；
- 九级二元优先级（`or < and < 比较 < | < ^ < & < 移位 < + - < * / %`），比 Go 的五级更接近数学分层。

其中 `x: T`、`->`、`|`、`=>` 属于“适当的简化”：符号少、含义直观、不要求高级数学训练；其方向主要由 Go 的 Pascal 式声明先例支持，Swift 的数学先例仅说明简单记号可以被吸收。但**没有已核验证据直接检验它们在 X 上的可读性**，尤其没有面向非程序员的证据。九级优先级与 Go 的差异同样是静默差异：从 Go 机械翻译过来的表达式可能编译通过但值不同；外部证据不足以判定“更数学”是否更好，只能支持“把规则显式化”（完整优先级表、`x vet` 括号提示、迁移指南与翻译器检查）。

前期报告还记载：X 的 scanner/parser 目前只有 `..`、`..<`、`...` 三种点号 token，没有 `..=` 分支；X 支持 Unicode 标识符，但扫描器对非 ASCII 运算符走 `unexpected character`。

### 3.3 范围与区间：最明确的缺口（高置信）

X 在切片里同时接受 `..` 与 `..<`，且两者完全同义（都是半开区间，不包含右端点）：

```x
let a = [10, 20, 30, 40]
a[1..3]                // [20, 30]，长度 2，右端不包含
a[1..<3]               // [20, 30]，长度 2，完全一样
for i in 0..3 { }      // 报错：expected { (got .. "0")
for i in 0..<3 { }     // 正常
```

读者的困惑来自两边：看到 `a[1..3]`，多数人会先想到闭区间（数学、Kotlin、旧式 Ruby 都这么写）；看到 `..<` 才会想到排他（Swift 用 `..<` 表示半开）。X 却让 `..` 在切片里悄悄等同于 `..<`，到了 `for` 里又拒绝 `..`。同一个记号在一处是半开、另一处是语法错误；读者既要知道“`..` 不是闭区间”，又要记住“`for` 里还不能写”。

建议（与前期报告一致）：

- `..<` 表示半开；
- 新增 `..=` 表示闭区间；
- `..` 只保留在开放切片尾部（`a[lo..]`、`a[..]`）；有界的 `a[lo..hi]` 要么明确禁止，要么在报错里提示“半开请写 `..<`，闭区间请写 `..=`”；
- `for` 同时支持 `..<` 和 `..=`，计数循环就完整了；
- 与切片保持一致，并补上折叠/越界等测试。

在自然语言优先的标准下，还需要补充两点：

- 不采用数学区间括号 `[a, b)` / `[a, b]` 作为源码写法：它与 X 的索引 `a[...]`、切片/数组类型 `[T]`、`[T; N]` 及数组字面量冲突，括号不配对也会干扰解析与编辑器；这种写法也并非所有读者都熟悉。
- `..<` / `..=` 仍是符号记法，但属于简单、ASCII、易解析的“适当简化”，且兼容现有语料。如果想进一步照顾非程序员，应把更口语化的自然语言写法（如 `until` 表示不包含上界、`through` 表示包含上界，例如 `for i in 0 until n`、`for i in 0 through n`）作为候选原型，先做阅读实验再决定；这目前没有已验证的证据。

依据：Dijkstra 在 EWD 831 论证半开区间 `[a, b)` 的好处（长度、相邻区间对齐、空区间与从 0 开始的自然数）；Rust 的 RFC 3550 用 `a..b` 半开、`a..=b` 闭区间、`a..` 开放上界；Swift SE-0172 处理单边范围；Rust 社区也有关于 `..`/`..=` 易看漏或混记的争论，但主流语言都把“是否包含右端”写成了看得见的记号。

来源：[EWD 831](https://cs.utexas.edu/~EWD/transcriptions/EWD08xx/EWD831.html)，[Rust RFC 3550](https://github.com/rust-lang/rfcs/blob/main/text/3550-new-range.md)，[Rust Internals #1539](https://internals.rust-lang.org/t/vs-for-inclusive-ranges/1539)，[Swift SE-0172](https://github.com/swiftlang/swift-evolution/blob/master/proposals/0172-one-sided-ranges.md)

### 3.4 英文词与符号：自然语言优先，少用数学符号

- `and`/`or`/`not` 得到两类人群最高评分。按“自然语言第一”的原则，应保持单词为规范形式，不引入 `∧`/`∨`/`¬` 作为规范或主要写法；符号背景读者对 `&&`/`||`/`!` 的熟悉度不应压过非程序员的阅读需求。
- `=` 在 X 用于赋值/绑定，数学书写中 `=` 表示相等（X 的 `==`）。除文档说明外，可在相关错误提示中提醒；不要基于现有小样本证据仓促改运算符。
- `|` 在类型中表示联合（`integer | float | string`），在 `when` 模式中是分支分隔符，在表达式里又是按位或。同一符号身份取决于位置：值模式中裸 `|` 会被当作模式分隔符（按位或需括号 `(1 | 2)`）。建议值模式统一鼓励用逗号分隔、类型联合继续保留 `|`，遇到裸 `|` 时给出明确提示。
- 不建议为了“更像数学”在源码中引入 `≠`/`≥`/`≤` 等非 ASCII 符号或符号别名：X 扫描器目前也不接受非 ASCII 运算符，且多数非程序员并不依赖这些符号。文档如需解释区间，可用平实语言说明“包含/不包含上界”。

### 3.5 高级数学表示：不作为目标

X 目前没有 `∀`/`∃`/`∈`、集合构造 `{x | P(x)}`、函数映射 `f: A → B` 的一等语法（`|`、`{K: V}`、`->` 各有别的用途）。本次研究没有找到支持引入它们的可读性证据；按照“大多数人的数学水平并不会太高、自然语言第一”的原则，**结论是默认不引入高级数学表示**。若未来仍有人提议，须先证明它能被非程序员直接读懂、不会与 `for ... in`、`|`、`{K: V}` 冲突，并通过阅读实验验证。

## 四、行动建议（按优先级）

以下建议均以**自然语言第一、数学语言只作适当简化**为标准；不以“更像数学”为目标。

### 第一优先：无需新实验即可推进的

1. **显式化 `when` 类型模式**：采用 `when v is type { ... }`（或等价明文记号），让“值匹配”与“类型匹配”在语法层面可辨；删除解析器中的命名/字面量/首分支启发式与 `types2` 的二次猜测，旧写法可保留一个版本并给迁移告警。这同时满足 Go 的“无需类型信息即可解析”原则与“风格不承载语义”的实证要求。
2. **统一范围写法**：`..<` 半开、`..=` 闭区间、`..` 只留开放尾部；`for` 同时支持 `..<` 与 `..=`；有界 `a[lo..hi]` 禁止或给出明确迁移提示。不采用 `[a, b)` 区间括号源码写法（与 `[...]` 索引/类型冲突，也非普遍熟悉的写法）；若进一步面向非程序员，可原型评估 `until`/`through` 等口语化写法。
3. **保留并推广已经做对的选择**：`loop` 作为无条件重复首选；`and`/`or`/`not` 保持规范单词形式；完整词与 `snake_case` 命名；`export` 显式可见性；方法化内建（`s.length()`、`s.appending(x)`、`m.remove(k)`、`ch.send(v)`、`ch.receive()`）；新增 API 以“调用点读起来像英语”为验收标准。
4. **补齐文档与诊断**：说明 `for ... in`/`in`、`while` 的用法（其直觉弱于 `repeat`/`loop`）；说明 `=`（赋值/绑定）与 `==`（相等）的差异；说明九级运算符优先级与 Go 的差异并给出括号风格建议；对 `as`/`is`/`in` 的多角色用法给出错误提示；修正 `complex64` 等完整词仍误导的命名。不要用高级数学记号解释这些规则，用平实的自然语言。
5. **治理角色过载**：`as`（转换/模式绑定/导入别名）、`is`（模式/属性条件）、`in`（循环/导入别名）尽量在后续版本中拆分或明确限定语法位置；值模式统一用逗号分隔。

### 第二优先：先对 X 自身做实验再定

1. **对照阅读实验**：在非程序员、无编程经验者、有数学背景者与 X 熟练者上，比较 `for ... in`/`in`、`=` vs `==`、`when v is type`、`..<`/`..=`、`until`/`through`、九级优先级、`as`/`is` 等记法的理解准确率与排查错误时间。目前这些结论都只是跨语言类比，尤其缺少非程序员数据。
2. **符号 vs 自然语言写法**：在自然语言优先的前提下，评估更口语化的范围写法（`until`/`through`）能否优于 `..<`/`..=`，以及任何“符号别名”是否会增加普通读者的学习负担；不把满足数学背景读者作为目标。
3. **高级数学记法（默认不做）**：`∀`/`∃`/`∈`、集合构造、函数映射等不作为语法演进方向；只有在能证明其显著简化非程序员理解时，才重新进入讨论。

## 五、证据质量、局限与反证

1. **推断边界**：24 条确认结论没有一条是直接在 X、非程序员或中文母语读者上做的实验；X 的现状依据是前期报告与 `src/cmd/compile/internal/syntax/scanner.x`、`parser.x` 的源码核对（前期报告基线 `d87e865a7`；当前分支 `docs/readability-report` 提交 `b4e874f64`）。X 仍在快速变化（`VERSION` 为 `x0.0.4`，README/二进制自报 `x0.0.3`），`..=` 缺失、`when` 启发式等细节可能已修，实施前应重新核对。
2. **实证样本限制**：Study 4 每组仅 n=11–13（共 72 名新手），其准确率实验未被独立复制；Perl/Java 的“未显著高于安慰剂”不等于等价证明；Study 1 的 82 名非程序员包含在 166 人总样本中；Lappi 2023 为 153 名芬兰大学生，测的是 0–10 自评直观性而非行为正确率；“`for` 比 `repeat` 差 673%”是作者对主观评分的聚合比例，不是 673% 的难度增幅；Stefik & Siebert 设计了 Quorum，存在利益关联。
3. **反证与适用面**：Hofmeister 2018 只测 15 行 C# 片段上的语义缺陷检测，效应小到中等（dz≈0.31–0.34），Scanniello 等 TOSEM 2017、Beniamini 等 ICPC 2017、Endres 等 TSE 2024 在不同任务/人群未发现同等效应；Binkley 2013 中 camelCase 在散文与代码任务上方向相反，2023 系统综述指出标识符风格结论存在分歧；多数样本为英语母语或英语流利的大学参与者，向中文母语读者与 X 用户外推需谨慎。
4. **语言设计文献不是阅读实验**：Ada '83 是 1983 年历史文档，`/= as ≠ >= as ≥ <= as ≤` 是“可以”而非强制的印刷映射；Go 的 eliminate ambiguity 是设计者自述，Go FAQ 自己说只是 mostly 分开且当前规范仍有泛型/复合字面量歧义；Swift 是 API 命名建议（Prefer/should）而非编译器强制，且明确容许首参之后流畅度下降；Julia 的 `a:b`/`a:s:b` 文档描述的是 range，将其等同于“数学区间记法”只是解释性类比，且步长不能整除 `stop - start` 时终点会提前。
5. **未覆盖与弱证据**：没有已核验证据直接检验 X 的九级运算符优先级与 Go 的差异、`->` 函数签名记法、量词/集合/映射符号（∀/∃/∈/{x | P}/f: A→B）或 Unicode 数学运算符的可读性（本报告原则下这些高级表示也不建议引入）；Mason & Seton 2026 是单个 n=27 的探索性研究（4 个构造词 vs 19 个挪用词），同一论文另一条纵向结论被 0-3 否决，因此其发现标为低置信。

## 六、开放问题

1. 对 X 做直接对照阅读实验：`for ... in`/`in`、`=` vs `==`、`when v is type`、`..<`/`..=`、九级运算符优先级等，分别在非程序员、无编程经验者、有数学背景者与 X 熟练者身上测量理解准确率和排查错误时间；目前这些结论都只是跨语言类比。
2. 自然语言 vs 符号写法：在非程序员读者中，`until`/`through` 这类英文词是否真的比 `..<`/`..=` 更易懂？不同背景（数学训练、编程经验）的读者如何看待 `and`/`or`、`=`/`==`、`|` 的多义？任何符号别名都要先确认不会增加普通读者的负担。
3. 高级数学记法：按“自然语言第一、不使用高级数学表示”的原则默认不引入 ∀/∃/∈、集合构造、函数映射等；仅在能证明其显著简化非程序员理解时才重新考虑，并需先评估与 `for ... in`、`|`、`{K: V}` 的冲突。
4. `when` 的类型模式与关键字角色：`when v is type`、`when v is T`、`case T` 等显式方案中，哪一种同时符合自然语言直觉、无语义歧义和“无需类型信息即可解析”？`as`/`is` 目前分别承担 3 种/2 种角色，是否应拆分或合并？

## 附录 A：12 条经核验结论一览

| # | 结论（浓缩） | 置信度 | 投票 | 主要来源 |
| --- | --- | --- | --- | --- |
| 1 | 新手把 `repeat`/`loop`/`again` 评为最直观，`foreach`/`while`/`for` 最末；2023 复制研究重现方向，程序员高分来自熟悉度 | 高 | 3-0 | Stefik & Siebert 2013；Stefik & Gellenbeck 2011；Lappi 2023 |
| 2 | Study 4 六语言中传统 C 风格语言对 Randomo 无显著优势，仅 Ruby/Python/Quorum 胜出 | 中 | 3-0 | Stefik & Siebert 2013 |
| 3 | 多加英语词不保证更懂：Ruby 的 `for`/`in`/`..` 正确率低；`in`、`then` 未必有益 | 中 | 3-0 | Stefik & Siebert 2013 |
| 4 | Quorum 用单个 `=` 表示相等，Task 6 中 67% 新手正确 vs `==` 接近 0 | 中 | 2-1 | Stefik & Siebert 2013 |
| 5 | `and`/`or` 是程序员与非程序员的 AND/OR 最高评分 | 高 | 3-0 | Lappi 2023；Stefik & Gellenbeck 2011 |
| 6 | 构造词 vs 挪用词的分类准确率差异（存在严重混淆，仅作假设） | 低 | 3-0 | Mason & Seton 2026 |
| 7 | 读代码与读自然语言根本上不同，但任务越接近读散文，结果越趋同 | 中 | 3-0 | Binkley 等 2013 |
| 8 | 完整单词标识符带来约 19% 的语义缺陷发现速度优势；语法错误查找不受影响 | 中 | 3-0 | Hofmeister 等 2018 |
| 9 | Ada '83 词法偏好完整英文词，完整词中偏好较短者；下划线是有意义的词间空格 | 高 | 3-0 | Ada '83 Rationale；Ada 2022 RM 2.3 |
| 10 | 数学记法有被语法吸收的先例（Ada 的 ≠/≥/≤ 印刷映射、Swift 的 `sin(x)` 先例、Julia 的 `a:b`/`a:s:b` 范围）；按本报告原则仅借鉴简单约定 | 高 | 3-0 | Ada '83；Swift API Guidelines；Julia Docs |
| 11 | Go 把语法视为用户界面，以可读性为目标，并要求无需类型信息即可解析；采用 Pascal 式声明 | 高 | 3-0 | Go SPLASH 2012；Go FAQ；Go Spec |
| 12 | Swift API 指南要求调用点清晰、高于简洁，调用点应读成合语法的英语短语 | 高 | 3-0 | Swift API Design Guidelines |

## 附录 B：被否决的断言

工作流中 1 条断言经 3 票对抗核验被 0-3 否决，未采用：

- Mason & Seton 2026：在 27 名新手（15 EAL、12 ENL）的六周 Python 课程中，关键字识别准确率从第 1 周（39.80%）到第 6 周（48.16%）无显著提升、分类准确率在两个时间点都约 40%，据此称“关键字知识不会附带习得”。（来源：<https://doi.org/10.3390/educsci16040657>）

## 附录 C：已抓取来源（24 个，按检索角度）

> 以下来源于 2026-12-18 通过 Keenable 检索与抓取；有个别链接可能迁移，可按标题与作者检索。另有一次抓取失败（pg.ucsd.edu，HTTP 400），未影响已确认结论。

### 自然语言视角 · 实证与认知机制

- Stefik & Siebert 2013，*An Empirical Investigation into Programming Language Syntax*（ACM TOCE）：<https://doi.org/10.1145/2534973>
- Stefik & Gellenbeck 2011：<https://doi.org/10.1007/s11219-010-9106-7>
- Lappi 等 2023，语法直觉复制研究：<https://link.springer.com/article/10.1007/s11219-023-09631-7>
- Mason & Seton 2026，*Education Sciences*：<https://doi.org/10.3390/educsci16040657>
- Binkley 等 2013，读代码与读自然语言（EMSE）：<https://link.springer.com/article/10.1007/s10664-012-9201-4>
- Hofmeister 等 2018，Short identifiers / full words（EMSE）：<https://link.springer.com/article/10.1007/s10664-018-9621-x>

### 自然语言视角 · 他语言设计文档与规范

- Ada '83 Rationale, Section 2.1: Lexical Structure：<http://archive.adaic.com/standards/83rat/html/ratl-02-01.html>
- Ada 2022 Reference Manual 2.3（标识符与下划线）：<https://ada-rapporteur-group.github.io/ARM/Ada_2022/RM-2-3.html>
- Go SPLASH 2012，*Go at Google: Language Design in the Service of Software Engineering*：<https://go.dev/talks/2012/splash.article>
- Go FAQ：<https://go.dev/doc/faq>
- Go Programming Language Specification：<https://go.dev/ref/spec>
- Swift API Design Guidelines：<https://swift.org/documentation/api-design-guidelines>
- Julia Documentation — Punctuation（`a:b`、`a:s:b`）：<https://docs.julialang.org/en/v1/base/punctuation>

### 数学语言视角 · 类型、模式、量词与集合记号

- K. E. Iverson，*Notation as a Tool of Thought*（1979 Turing Award Lecture）：<https://jsoftware.com/papers/tot1.htm>
- ACM DL 10.1145/1596655.1596667：<https://dl.acm.org/doi/10.1145/1596655.1596667>
- Fortress Language Specification：<https://khoury.northeastern.edu/home/samth/fortress-spec.pdf>
- arXiv:2308.06971（ar5iv HTML）：<https://ar5iv.labs.arxiv.org/html/2308.06971>

### 数学语言视角 · 范围区间与运算符优先级

- E. W. Dijkstra，*EWD 831: Why numbering should start at zero*：<https://cs.utexas.edu/~EWD/transcriptions/EWD08xx/EWD831.html>
- Fortress Reference（web archive）：<https://web.archive.org/web/20160304052722/https:/java.net/downloads/projectfortress/reference.pdf>
- Rust RFC 3550，*New range syntax*：<https://github.com/rust-lang/rfcs/blob/main/text/3550-new-range.md>
- Rust Internals #1539，range inclusive 讨论：<https://internals.rust-lang.org/t/vs-for-inclusive-ranges/1539>
- Swift SE-0172，*One-sided ranges*：<https://github.com/swiftlang/swift-evolution/blob/master/proposals/0172-one-sided-ranges.md>
- Go Spec — Operator precedence：<https://go.dev/ref/spec#Operator_precedence>

### 反向与批判视角 · 像英语/像数学的局限与代价

- Edwards & Bruckman, *Should We Leverage Natural-Language Knowledge?*（CHI 1999）：<https://faculty.cc.gatech.edu/~asb/papers/edwards_bruckman_chi99.html>
- Project MUSE article 700660：<https://muse.jhu.edu/article/700660>
- ACM DL 10.1145/2693208.2693232：<https://doi.org/10.1145/2693208.2693232>
- S. Wolfram，*Mathematical notation: Past and future*：<https://www.stephenwolfram.com/publications/mathematical-notation-past-future/>

## 附录 D：与前期报告的关系

- 前期报告 [x-language-lexical-syntax-readability-report.md](x-language-lexical-syntax-readability-report.md) 提供了 X 的实测清单（t1–t56）、源码位置以及词法/语法层面的具体缺陷；本报告不重复这些实测，而是在其基础上补充自然语言与数学语言两方面的外部证据、语言设计先例与演进行动。
- 两份报告相互印证的共同建议：显式 `when` 类型模式、统一 `..`/`..<`/`..=` 与 `for` 范围、修复自动分号集合、补 `.x` 格式化器、清理迁移/诊断提示、落实或诚实说明 `mutable` 语义、修正 `complex64` 命名、统一标签与可见性写法。
- 本报告的结论置信度与本报告第五节所述局限同时适用；任何涉及 X 语法的改动，实施前应以当前分支源码重新核对。
