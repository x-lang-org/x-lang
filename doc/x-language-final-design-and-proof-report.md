# X 语言从零设计：最终报告（可读性设计 · 形式化证明）

> 日期：2026-12-19 · 分支：`docs/readability-report`（未提交） · 相关文档：[设计规范](x-language-from-scratch-design.md) · [EBNF 文法](x-language-from-scratch.ebnf) · [Keenable 研究记录](x-language-design-research-notes.md) · [可读性研究报告](x-language-readability-natural-math-report.md) · [Lean 工程说明](../formal/README.md)

## 1. 交付物总览

| 交付物 | 路径 | 内容 |
| --- | --- | --- |
| 词法与语法设计规范 | `doc/x-language-from-scratch-design.md` | 从零设计的 X 语言词法/语法/布局/诊断规范（草案 0.1） |
| 完整 EBNF | `doc/x-language-from-scratch.ebnf` | 135 个产生式，覆盖源文件、声明、类型、语句、表达式、模式与词法；无重复产生式、全部内部引用有定义，文法主体为纯 ASCII |
| Keenable 证据记录 | `doc/x-language-design-research-notes.md` | 检索到的研究证据及其对设计决定的影响 |
| 可读性研究报告 | `doc/x-language-readability-natural-math-report.md` | 自然语言第一、数学语言第二的 12 条发现与可读性建议 |
| Lean 4 形式化工程 | `formal/` | 核心片段语义、类型安全/确定性/可判定性、图灵机模型与图灵完备性证明 |
| 形式化说明 | `formal/README.md` | 文件结构、主要定理、构建方式、范围边界 |

## 2. 设计立场与关键决定

设计坚持以下优先级：

1. **自然语言第一**：使用完整英文关键词与显式语法结构，避免依赖大小写、命名风格或“猜”的隐藏规则；普通人应能直接读懂控制流与数据声明。
2. **数学语言第二、仅限 ASCII**：只使用 ASCII 数学记法（如 `<=`、`!=`、`and/or/not`、`from ... until ...`），不引入 `≠ ≥ ≤ ∀ ∃ ∈` 等 Unicode 数学符号或高级数学表示；数学表示仅作为适当简化。
3. **可读性是硬标准**：减少误导性外观，同一文本只有一种含义；明确布局规则、显式表意、诊断信息平实且可操作。

主要语法决定（详见设计规范）：

- **45 个英文关键词**：`module import export function record choice interface newtype alias constant let mutable self if then else when while loop for in break continue return type named is as where and or not true false none until through from concurrently wait any try catch finally throw`。
- **范围与切片**：`until` 不含上界，`through` 含上界；支持 `from 1 until 3`、`from 1 through 3`、`from 1`、`until 3`、`through 3`，不使用 `..`/`..<`/`..=`。
- **模式匹配**：`when value is { ... }`，模式用逗号分隔，不依赖 `|`；类型模式显式写 `type T named n`。
- **统一成员访问**：使用 `.`，不引入 `::`；`record`、`choice`、`interface`、`newtype`、`alias`、`constant` 语义显式。
- **可变性显式**：`let` 不可变，`let mutable` 可变；方法修改接收者声明 `mutable self`；编译器必须在类型检查阶段落实可变性，而不是只当注释。
- **字符串插值**：双引号字符串支持 `{expr}`，字面花括号写 `{{` / `}}`；反引号原始字符串不做插值与转义；首版不提供格式说明符。
- **调用点可读性**：支持命名参数 `move(x: 10, y: 20)`；匿名函数用 `function (...) -> T { ... }`。
- **错误诊断**：平实、中性/正面语气、就近展示代码上下文、给出可操作修复建议、支持多层细节、旧语法迁移提示、不产生幽灵 token，并统一格式。
- **布局规则**：仅当换行前的 token 能结束语句/分支项时才产生语句终止；`and/or/in/is/as/until/through/type/...` 等不触发换行终止；`}` 后接 `else`/`catch`/`finally` 为显式前瞻例外；`return`/`break`/`continue` 的可选表达式/标签必须同行；块头以不能结束语句的 token（`then`/`is`/`loop` 等）收尾时 `{` 可换行，但规范格式化器统一同行；长表达式推荐括号内行首二元运算符折行，同时仍接受括号外行尾运算符。
- **审查后修订（2026-12-19）**：逐项审查见 [x-language-construct-readability-audit.md](x-language-construct-readability-audit.md)；修订包括布局规则重写、`return`/`break`/`continue` 与 `{` 换行澄清、括号内行首运算符推荐、表达式位置泛型 `<...>` 改为类型推断、`Channel<send: T>`/`Channel<receive: T>` 消歧、切片必须有 `from` 起点、补充 `()` 与 `choice` 构造、`for` 绑定与尾逗号统一、迁移提示补全，以及 §5.10 语义约定补遗。

## 3. Keenable 研究如何改变设计

| 来源主题 | 证据要点 | 对 X 设计的改变 |
| --- | --- | --- |
| Natural Programming（Myers 等） | 贴近用户心智模型、避免误导性外观、非程序员偏好规则式/聚合式表达 | 将“可读性第一、普通人能读懂”作为硬标准；`when` 保持规则形状；显式 `type T named n`；标准库方向强调聚合/查询方法 |
| 关键字直觉（Stefik & Siebert 2013；Lappi 等 2023） | `repeat`/`loop` 更直观；`and`/`or` 在程序员与非程序员中评分最高；词是否直觉与结构一致性比“词多”更重要 | `and/or/not` 只用英文词；保留 `loop`；减少词多但多义的构造（模式用逗号分隔）；`=`/`==` 的数学直觉差异写入文档和迁移提示 |
| 字符串插值实证研究（arXiv:2611.39048 / TOCE，2026；314 名参与者） | 插值显著影响可读性与理解 | 增设 `{expr}` 字符串插值及 `{{`/`}}` 转义；首版不引入格式说明符 |
| 错误信息研究（ITiCSE 2019 综述等） | 可读性、就近上下文、可操作建议与友好语气影响新手独立修复 | 将诊断原则写入规范第 7 节，并规定旧语法迁移提示与统一格式 |
| 范围记法与命名参数研究 | `X..Y` 与 `X until Y` 的偏好差异；命名参数提升调用点可读性 | 用 `until`/`through` 消除端点含混；支持调用点命名参数 |
| 形式化验证方法参考 | Lean 4 中可对核心语言建模并证明类型安全、确定性与图灵完备性 | 建立 `formal/` 工程，用机器检查“可行性与图灵完备性” |

完整来源链接与检索摘录见 [x-language-design-research-notes.md](x-language-design-research-notes.md)。EBNF 的检查结果：135 个定义全部唯一且相互引用完整（仅 `UNICODE_XID_START`/`UNICODE_XID_CONTINUE` 为外部 Unicode 类别描述），词法/语法部分无 Unicode 数学符号。

## 4. Lean 4 形式化证明

工程位于 `formal/`，使用 Lean 4.37.1，仅依赖标准库（无 Mathlib）。结构：

- `formal/XDesign/Core.lean`：核心片段 AST、类型关系、类型检查器与大步骤语义；
- `formal/XDesign/Feasibility.lean`：可行性定理；
- `formal/XDesign/TM.lean`：图灵机模型；
- `formal/XDesign/Turing.lean`：编译器、模拟证明与主定理。

### 4.1 核心片段

核心片段对应设计规范表层语法的严格子集：整数/布尔变量、纯表达式（算术、比较、布尔运算、`if` 表达式）、语句（`skip`、赋值、顺序 `seq`、`if`、`while`、`return`）。块 `{ s1; s2; ... }` 脱糖为右结合 `seq` 并以 `skip` 收尾。存储 `Store := Nat → Nat`，布尔值用 `0`/`1`，除法/取模采用 Lean `Nat` 约定（除以零取 0）。

### 4.2 可行性的机器检查定理

| 定理 | 结论 |
| --- | --- |
| `eval_has_type` | 若 `HasType ctx e t` 且 `StoreOk ctx st`，则 `ValHasType t (Expr.eval st e)` |
| `typeCheck_sound` | `Expr.typeCheck ctx e = some t → HasType ctx e t` |
| `typeCheck_complete` | `HasType ctx e t → Expr.typeCheck ctx e = some t` |
| `checkStmt_sound` | `checkStmt ctx s = true → WellTyped ctx s` |
| `checkStmt_complete` | `WellTyped ctx s → checkStmt ctx s = true` |
| `exec_preserves_types` | 良类型语句从良类型存储出发，大步骤执行结果仍良类型 |
| `exec_deterministic` | 同一语句从同一存储出发的任意两个大步骤结果相等 |

因此，该核心片段的类型检查是可判定的、可靠且完备的；类型系统可靠（保类型）；大步骤语义是确定的。

### 4.3 图灵完备性证明

- **图灵机模型**（`TM.lean`）：`Config` 含 `state, left, right`，其中 `left` 与 `right` 是以 `k` 为基的两段自然数磁带编码（`right % k` 为当前头格符号），转移表为有限列表并按表序取第一条匹配转移；`TMHalts tm c cf` 是停机的大步骤关系。
- **编译器**（`Turing.lean`）：`compileTM` 生成仅使用 8 个整数变量（状态、左右磁带、当前符号、运行标志及三个暂存变量）的核心程序；循环体读取 `right % k`、以嵌套 `if` 链匹配转移表、更新磁带与状态，并在无匹配转移后通过 `running := 0` 退出外层 `while`。
- **模拟与类型正确性**：
  - `exec_loop_halts`：若 `TMHalts tm c cf`，编译出的循环从对应变量存储出发执行结束，且 `state/left/right` 与 `cf` 一致；
  - `compileTM_wellTyped`：编译出的程序是良类型的；
  - `compileTM_exec`：程序体从 `initStore c` 执行得到停机配置的存储；
  - **`XDesign.turing_complete`**（主定理）：

    ```lean
    theorem turing_complete (tm : TM) (c cf : Config) (h : TMHalts tm c cf) :
        checkStmt (compileTM tm).ctx (compileTM tm).body = true ∧
        WellTyped (compileTM tm).ctx (compileTM tm).body ∧
        ∃ stf, Exec (compileTM tm).body (initStore c) (.done stf) ∧
          stf stateVar = cf.state ∧ stf leftVar = cf.left ∧ stf rightVar = cf.right
    ```

### 4.4 验证结果

- `cd formal && lake build`：成功（13 jobs），无错误、无警告、无 `sorry`。
- 公理检查：
  - `XDesign.turing_complete`、`XDesign.checkStmt_sound`：仅依赖 `propext, Classical.choice, Quot.sound`；
  - `XDesign.checkStmt_complete`：依赖 `propext, Classical.choice`；
  - `XDesign.exec_preserves_types`：依赖 `propext`；
  - `XDesign.exec_deterministic`：不依赖任何公理。

这给出了 X 核心设计在 Lean 4 中的机器可检查可行性证据和相对任意图灵机的图灵完备性证明。

## 5. 范围边界与后续工作

- Lean 形式化覆盖**核心片段**（足以承载图灵完备性证明和类型安全/确定性/可判定性），不覆盖完整表层语法的词法分析、布局规则、字符串插值、模块、泛型、记录/选择类型、并发与异常等特性的实现正确性；这些属于后续编译器前端与测试工作。
- 图灵完备性证明针对所有**停机**的图灵机运行；不停机运行对应编译程序的发散循环，这是图灵完备语言的预期行为。
- 模型使用任意精度自然数与 Lean `Nat` 除法约定，不建模固定宽度整数溢出。
- 设计规范中已经列出需要进一步做非程序员对照阅读实验的开放问题（`until`/`through`、切片写法、`when` 模式、泛型显式实参、`as` 的多角色、`Channel<send: T>`、字符串插值格式说明符、可选值类型语法等）；逐项审查与修订记录见 [x-language-construct-readability-audit.md](x-language-construct-readability-audit.md)。

## 6. 复现命令

```sh
# 构建并检查形式化证明
cd formal
lake build

# 如需检查公理依赖，见 formal/README.md 中的 #print axioms 片段
```

设计文档与 EBNF 分别位于 `doc/x-language-from-scratch-design.md` 和 `doc/x-language-from-scratch.ebnf`；研究依据位于 `doc/x-language-design-research-notes.md`。
