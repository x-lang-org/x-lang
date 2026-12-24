# X 语言从零设计：词法与语法规范（草案 0.1）

> 日期：2026-12-18 · 状态：设计草案 · 配套 EBNF：[x-language-from-scratch.ebnf](x-language-from-scratch.ebnf) · 背景：[可读性再研究报告](x-language-readability-natural-math-report.md) · [前期词法语法报告](x-language-lexical-syntax-readability-report.md)

本设计**完全从零开始**重定 X 语言的词法与语法，不继承旧 X 语法的历史包袱；前期研究指出的问题（`when` 的隐藏启发式、`..`/`..<` 端点含混、`::` 与 `.` 的分裂、`type`/`alias` 的反直觉、自动分号的错误触发集合、`as`/`is` 的角色过载、`mutable` 的半途而废等）都作为反例吸收。

设计优先级只有一条主线：**自然语言第一，数学语言第二**。在 AI 时代，代码越来越多由人与 AI 共同产生，非程序员也需要能读懂、审阅和信任代码；数学记号只在它是**适当的简化**时使用，不引入高级数学表示。

## 1. 设计原则

### 1.1 自然语言第一

1. **像句子一样读**：关键字是完整的英文常用词（`function`、`record`、`until`、`through`），一个词只承担一个主要角色；语句具有固定的句子形状。
2. **非程序员也能猜出含义**：用 `let`、`if ... then`、`for ... in ...`、`when ... is`、`try ... catch` 等日常词；用 `until`（不含上界）和 `through`（包含上界）代替含混的点号范围。
3. **显式优于隐式**：类型模式写 `type T`，绑定写 `named n`；可见性写 `export`；可变性写 `mutable`；不存在“靠大小写判断语义”或“靠相邻分支猜测语义”的规则。
4. **完整词优于缩写**：`function`、`integer`、`boolean`、`character`、`constant`、`concurrently`、`receive`；下划线是词间空格，`snake_case` 用于值，`PascalCase` 用于类型——但这些只是风格约定，**永不改变语义**。
5. **调用点读起来像英语**：方法化内建（`items.length()`、`channel.send(value)`、`channel.receive()`），无副作用用名词短语和分词，有副作用用动词；函数调用和记录构造支持命名参数（`move(x: 10, y: 20)`、`Person(name: "Ada", age: 36)`），让读调用处的人不必回查声明。
6. **字符串直接嵌入表达式**：支持 `"Hello, {name}!"` 这样的字符串插值，而不是用 `+` 拼接碎片；一项 314 名参与者的随机对照实验发现，插值比拼接显著缩短理解时间、降低认知负担（见 [研究依据](x-language-design-research-notes.md)）。

### 1.2 数学语言第二，只作适当简化

1. **只吸收简单、广泛熟悉的记号**：算术与比较运算、`x: T` 类型标注、`->` 结果、`|` 联合类型、`[T]` 列表、`{K: V}` 映射、`(A, B)` 元组、`function(A) -> B` 函数类型。
2. **数学表示的范围仅限 ASCII 字符**：所有运算符与数学记号只使用 ASCII 字符，不使用任何非 ASCII 数学符号（没有 `≠`、`≥`、`≤`、`∀`、`∃`、`∈`、`∑` 等），也没有高级数学表示（集合构造 `{x | P(x)}`、函数映射 `f: A → B`、区间括号 `[a, b)` 等）；不等号写 `>=`、`<=`、`!=`，逻辑运算写英文词 `and`/`or`/`not`。词法分析器对非 ASCII 数学符号一律报错，不会静默接受。
3. **不以“更像数学”为目标**：数学记号只有在减少歧义或减轻阅读负担时才使用；否则宁可多写一个英文词。

### 1.3 明确、无隐藏规则

- 同一概念只保留一种规范写法（例如值模式用逗号分隔，不再用 `|` 兼作模式分隔符）。
- 语法在无需类型信息、无需符号表的条件下即可解析。
- 解析器不根据命名风格、常量大小写、分支里碰巧出现的字面量来决定语法结构。
- 换行是否结束语句由一条简单、可预测的规则决定（见 4.7），关键字不会意外触发分号。

## 2. 一览：一段 X 代码

```x
module greeting

import strings

export record Person {
    name: string,
    age: integer,
}

export function greet(person: Person) -> string {
    return "Hello, {person.name}!"
}

export function main() {
    let people = [
        Person(name: "Ada", age: 36),
        Person(name: "Alan", age: 41),
    ]

    for index, person in people {
        print(index, greet(person))
    }

    for i in 0 until people.length() {
        print(i)
    }
}
```

这段代码里已经能看到新设计的几个核心形状：`export record`、`function`、`let`、构造调用使用命名参数、`for index, person in ...`、自然语言范围 `0 until n`。

## 3. 与旧 X 的关键差异

| 主题 | 旧 X 的问题 | 新设计 |
| --- | --- | --- |
| 范围 | `..` 在切片等同于 `..<`，`for` 却拒绝 `..`；无 `..=` | 只用英文词：`until`（不含上界）、`through`（含上界）；切片用 `from ... until/through ...` |
| `when` | 靠 PascalCase、字面量、类型名启发式判定值/类型匹配 | 类型模式写明 `type T`，绑定写 `named n`；值模式用逗号分隔 |
| 命名空间 | `::` 用于包/类型，`.` 用于值 | 统一用 `.` 表示“成员/所属”，减少一种符号 |
| 类型声明 | `type Age = integer` 是新类型、`alias` 才是别名 | `record`、`choice`、`interface`、`newtype`、`alias` 各司其职 |
| 标签与字符 | `'a'` 是字符，`'label` 又是标签 | 单引号只用于字符字面量；标签写 `outer: loop { ... }`、`break outer` |
| 自动分号 | 把 `as`/`in`/`is`/`type` 等词也当成语句结尾 | 只把“能结束表达式/语句”的 token 视为结尾；中缀词与引导词不会触发换行结束 |
| `as`/`is` | 各承担 2–3 种角色 | `as` 只做显式转换与导入重命名；`is` 只做类型判断；模式绑定用 `named` |
| 可变性 | `mutable` 在参数/接收者上未被检查 | 明确的 `let` / `let mutable`、参数 `mutable`、方法 `mutable self` 规则 |
| 可见性 | `export`、`public`、`private` 混用 | 只用 `export` 一个词 |
| 错误处理 | `if let` 语法存在但编译器崩溃；`iota` 恒为 0 | 不提供半成品；用 `try`/`catch`/`throw`；不提供 `iota` |
| 并发 | `wait race` 与 `=>` 组合晦涩 | `concurrently { ... }`、`Channel<T>`、`wait for any { ... }` |

## 4. 词法规范

### 4.1 源文件与编码

- 源文件为 UTF-8 编码；允许可选的 UTF-8 BOM（读取时忽略）。
- 换行支持 LF、CRLF、CR，统一视为一个换行。
- 标识符、字符串与注释中可使用 Unicode；运算符与标点只使用 ASCII。**数学表示的范围仅限 ASCII 字符**：词法分析器不识别任何 Unicode 数学符号（如 `≠`、`≥`、`≤`、`∀`、`∃`），遇到时报告清晰的错误并建议 ASCII 写法（如 `!=`、`>=`、`<=`、`and`/`or`/`not`）。
- 文件结尾隐式视为换行，方便最后一条声明无需额外空行。

### 4.2 空白、注释与换行

- 空白：空格、制表符、换页符、换行。
- 行注释：`//` 到行尾；文档注释 `///` 也是行注释，供工具提取。
- 块注释：`/* ... */`，**不嵌套**；块注释整体视为空白，其中的换行不会结束语句。
- 注释不能出现在标识符、数字或字符串字面量内部。
- 换行作为语句分隔符的规则见 4.7。

### 4.3 标识符与命名约定

- 标识符以 Unicode `XID_Start` 字符或 `_` 开头，后接 `XID_Continue` 字符或 `_`。
- 单独的 `_` 是通配符，不作为标识符；`_name`、`name_1` 是合法标识符。
- 大小写敏感，但**大小写不承载语法语义**。
- 命名约定（仅为风格，编译器不依赖）：
  - 类型、接口、约束、选择类型变体：`PascalCase`；
  - 函数、变量、字段、模块：`snake_case`；
  - 常量：`UPPER_SNAKE_CASE`。
- 关键字默认保留；但允许在 `.` 之后作为成员名，也允许作为命名参数标签与记录字段名（例如 `value.type`、`move(from: 1, to: 2)`）。

### 4.4 关键字

共 45 个，每个词的职责尽量单一：

| 类别 | 关键字 |
| --- | --- |
| 模块与声明 | `module` `import` `export` `function` `record` `choice` `interface` `newtype` `alias` `constant` |
| 绑定与接收者 | `let` `mutable` `self` |
| 控制流 | `if` `then` `else` `when` `while` `loop` `for` `in` `break` `continue` `return` |
| 类型、模式与约束 | `type` `named` `is` `as` `where` |
| 逻辑与字面量 | `and` `or` `not` `true` `false` `none` |
| 范围与切片 | `until` `through` `from` |
| 并发 | `concurrently` `wait` `any` |
| 错误处理 | `try` `catch` `finally` `throw` |

说明：

- `type` 只用于模式中的类型模式前缀（`type T`），不用于声明；
- `named` 只用于模式绑定（`type T named name`）；
- `in` 只用于循环与成员判断（`for x in xs`、`x in xs`）；
- `as` 只用于显式转换（`x as integer`）与导入重命名（`import "x" as y`）；
- `any` 只用于固定短语 `wait for any { ... }`。

### 4.5 字面量

- **整数**：十进制（`0` 或不以 `0` 开头的数字串）、`0x`/`0X` 十六进制、`0b`/`0B` 二进制、`0o`/`0O` 八进制。可用 `_` 分隔数字，但只能放在两个数字之间（`1_000` 合法，`1_`、`_1` 非法）。
- **浮点数**：`1.5`、`1_000.25`、`1e10`、`2.5e-3`；小数点两侧都必须有数字；可用 `_` 分隔数字串。
- **布尔与空值**：`true`、`false`、`none`。
- **字符**：单引号括起的单个 Unicode 标量值，如 `'a'`、`'\n'`、`'\u0041'`；单引号**不再**用于标签。
- **字符串**：双引号括起；支持转义 `\n \r \t \\ \" \' \0 \a \b \f \v \xHH \uHHHH \UHHHHHHHH`。支持字符串插值：`"Hello, {person.name}!"` 中的 `{表达式}` 会被求值并转换为文本；字面花括号写成 `{{` 与 `}}`；插值中的表达式按正常词法解析并允许嵌套花括号/字符串。不允许未转义的换行。
- **插值扫描规则**：字面文本中遇到单个 `{` 进入表达式模式，按正常词法读取表达式直到与起始 `{` 配对的 `}`；表达式内的 `()`/`[]`/`{}`、字符串、原始字符串与字符字面量内部的花括号不参与最外层配对；`{{`/`}}` 只在字面文本部分表示字面花括号；未配对的 `{` 或 `}` 报词法错误。插值结果调用 `string(value)` 转换，不提供格式说明符。
- **原始字符串**：反引号 `` `...` `` 括起；不做转义处理，也不做插值，可包含换行；换行按源文件换行规范化。
- 字符串插值没有格式说明符（首版保持简单）；需要对齐/补零等格式化时调用标准库函数，例如 `strings.pad_left(text, 4, "0")`。

### 4.6 运算符与标点

```text
+  -  *  /  %
== != <  <= >  >=
=  += -= *= /= %= &= |= ^= <<= >>=
&  |  ^  ~  <<  >>
.  ,  :  ;  (  )  [  ]  {  }
->  =>
_  （通配符）
```

- 逻辑运算只写 `and`、`or`、`not`；不识别 `&&`、`||`、`!`。
- 不等号只写 `!=`；不识别 `<>`。
- 不支持 `++`、`--`：请写 `x += 1`、`x -= 1`。
- 不支持 `::`：统一使用 `.`。
- 不支持 `..`、`..<`、`..=`：使用 `until`、`through` 与切片 `from`。
- 单引号、双引号、反引号的含义固定；没有 `'label` 写法。
- 遇到上述旧记法时，词法/语法错误应给出“请改用……”的平实提示。

### 4.7 布局规则：换行何时结束语句

换行只有在**语句/声明/分支/子句边界**上才可能结束当前条目。规则主要依赖换行前的最后一个 token，唯一的显式前瞻例外是 `}` 后接 `else`/`catch`/`finally`（见下）。`(...)` 与 `[...]` 内的换行始终是空白；`{...}` 块内的换行按下述规则产生语句分隔符。

**可以结束语句/条目的 token**（换行产生分隔符）：

- 标识符（包括 `_` 开头的标识符）、数字/字符串/字符/原始字符串字面量；
- 关键字字面量 `true`、`false`、`none`，以及表达式关键字 `self`；
- `)`、`]`、`}`；
- 紧跟在 `.` 之后、作为成员名的关键字（例如 `value.type` 的 `type`）；
- `return`、`break`、`continue`（它们本身可以构成完整语句；可选表达式/标签的换行限制见下）。

**不能结束语句的 token**（换行被忽略，语句继续）：

- 前缀运算符：`not`；
- 所有中缀/赋值/比较/范围运算符与分隔符：`and`、`or`、`in`、`is`、`as`、`until`、`through`、`where`、`named`、算术/比较/位运算符号、`=`/`+=` 等、`,`、`.`、`:`、`->`、`=>`、`(`、`[`、`{`；
- 其余全部引导词与上下文结构词（未列入“可结束”清单的关键字）：`module`、`import`、`export`、`function`、`record`、`choice`、`interface`、`newtype`、`alias`、`constant`、`let`、`mutable`、`if`、`then`、`else`、`when`、`while`、`loop`、`for`、`type`、`try`、`catch`、`finally`、`throw`、`concurrently`、`wait`、`any`、`from`。

**受限情形（必须写在同一行）**：

- `return` 后的表达式、`break`/`continue` 后的可选标签必须与关键字同一行：`return expr`、`break outer`、`continue outer`。换行紧跟在 `return` 后会结束为无值返回，紧跟在 `break`/`continue` 后会结束为无标签跳转；需要跨行表达式时用括号包裹。
- `if` 的条件末尾与 `then` 必须在同一行（`if x > 0 then`）；`while` 条件末尾、`for` 的 `in` 之前与遍历表达式末尾、`catch` 的类型/绑定末尾也不能在后续 token 前直接换行，否则换行会提前结束表达式或头部。因此推荐始终把块头写成一行：`if x > 0 then {`、`while condition {`、`for i in xs {`、`catch problem: Error {`。

**补充规则**：

- `;` 永远作为语句分隔符；空语句与多余分隔符被忽略。
- **显式前瞻例外**：`}` 之后的一个或多个换行（中间可含空白/注释）如果其后的下一个 token 是 `else`、`catch` 或 `finally`，则不结束当前语句；否则 `}` 结束当前条目。即 `if ... { ... }` 换行后写 `else` 仍属于同一语句，`try` 同理。
- **块头 `{` 的换行**：块头最后一个 token **不能**结束语句时（`then`、`is`、`loop`、`try`、`else`、`finally`、`concurrently`，或不带绑定的 `catch`），`{` 可以另起一行；若块头最后一个 token **能**结束语句（`while condition`、`for ... in xs`、`catch problem: Error`），`{` 必须与头部同一行，否则换行会提前结束头部。语言允许前一种情况换行，但**规范格式化器统一把 `{` 与块头写在同一行**（例如 `if x > 0 then {`、`when value is {`）。
- **长表达式折行**：推荐用括号/方括号包裹多行表达式，并把二元运算符放在续行行首：

```x
// 推荐：括号内换行是空白；行首运算符
let total = (price * quantity
             + tax)

let ok = (found
          and is_valid)
```

行尾运算符在括号外也仍被布局规则接受（因为运算符不能结束语句）：

```x
// 合法：行尾是 '+'
let total = price * quantity +
            tax
```

但**不使用括号时**，行首运算符续行仍会因前一行末尾的标识符结束语句而成为语法错误：

```x
// 错误：行尾 quantity 结束语句，'+ tax' 成为新语句
let total = price * quantity
            + tax

// 修正：加括号后行首 '+' 是合法续行
let total = (price * quantity
             + tax)
```

这一首选风格参考了眼动研究关于行首二元运算符减少回视与阅读时间的证据（见 [研究记录](x-language-design-research-notes.md) 与 [逐项审查报告](x-language-construct-readability-audit.md)）；仍建议通过 X 自身实验验证括号+行首风格对非程序员的负担。

```x
// 成员名可以是一个关键字，并且可以正常结束语句
let kind = value.type

// `is` 不能结束语句，因此换行后写 `{` 在语言上合法；
// 规范格式化器会把它写为 `when value is {`
when value is
{
    _ => { print("other") }
}
```

## 5. 语法规范

完整的产生式见 [x-language-from-scratch.ebnf](x-language-from-scratch.ebnf)。本节说明各部分的设计意图与示例。

### 5.1 程序结构、模块与导入

```ebnf
SourceFile ::= { Separator } [ ModuleDecl Separators ]
               { ImportDecl Separators }
               { TopLevelDecl Separators } ;
```

- 文件开头可选的 `module greeting` 声明模块名；省略时由文件路径推导。
- 导入路径有两种：未加引号的简单标识符（如 `import strings`）用于简单模块名；带引号的字符串用于文件路径或域名路径（`import "example.com/ex/lib" as lib`）。这样彻底避免旧 X 无引号点路径把域名拆成目录的问题。
- `import ... as ...` 用 `as` 重命名；默认导入名为路径最后一段。

```x
module demo

import strings
import "example.com/ex/lib" as lib
import "fmt"
```

### 5.2 顶层声明与可见性

- 顶层声明：`export` 可选，默认模块私有；只有 `export` 一个可见性关键字，没有 `public`/`private` 别名。
- 声明种类：`function`、`record`、`choice`、`interface`、`newtype`、`alias`、`constant`。

```x
export function add(a: integer, b: integer) -> integer {
    return a + b
}

constant ANSWER: integer = 42
```

### 5.3 函数、参数、泛型与约束

- 函数签名：`function name<T>(params) -> ReturnType where T: Constraint { ... }`。
- 参数：`name: Type`，可选默认值 `= expr`；参数前加 `mutable` 表示允许重新赋值或修改。
- 返回值类型可省略，等价于 `unit`；需要明确写 `-> unit` 也可以。
- 方法声明在 `record` / `interface` 内，首参数可以是 `self` 或 `mutable self`（类型由外层类型隐含）。
- 泛型约束写在 `where` 子句，冒号注解沿用 `x: T` 的简单数学式写法。

```x
export function maximum<T>(a: T, b: T) -> T where T: Ordered {
    if a >= b then { return a } else { return b }
}

record Counter {
    count: integer,

    function increment(mutable self) {
        self.count = self.count + 1
    },
}
```

### 5.4 记录、选择类型、接口、newtype、alias、constant

- **record**：带字段与方法的产品类型；使用命名参数构造 `Person(name: "Ada", age: 36)`。
- **choice**：带命名字段的变体类型（和类型）；每个变体有名字，字段可有可无。
- **interface**：方法签名集合；方法签名不写函数体，方法之间用逗号分隔。
- **newtype**：声明全新的名义类型（与底层类型不通用），如 `newtype Age = integer`。
- **alias**：声明类型别名（完全等价），如 `alias Number = integer | float`。
- **constant**：常量声明，可选类型标注。

```x
choice Result<T, E> {
    ok(value: T),
    error(problem: E),
}

interface Printable {
    function print(self) -> unit,
}

newtype Age = integer
alias Number = integer | float

// 选择类型构造使用与记录相同的调用/命名参数语法（字段顺序与声明一致时也可位置传参）
let good = Result.ok(value: 42)
let bad = Result.error(problem: "bad input")
```

- 选择类型变体构造：`Result.ok(value: 42)`，模式匹配：`Result.ok(value: v) => ...`；推荐使用命名字段，位置参数必须按声明顺序。

### 5.5 类型语法

- 基本类型：`integer`、`float`、`boolean`、`character`、`string`、`unit`；内建 `Channel<T>`、`Channel<send: T>`、`Channel<receive: T>`。
- 复合类型：`[T]` 列表、`[T; N]` 定长数组、`{K: V}` 映射、`(A, B)` 元组、`A | B` 联合；`function(A, B) -> C` 函数类型。
- 泛型实参：`Box<T>`。
- 所有类型语法保持简单，不引入集合构造 `{x | P(x)}`、函数映射 `f: A → B` 等高级数学表示。

### 5.6 语句

#### 5.6.1 绑定与赋值

```x
let x = 10
let mutable count = 0
let (a, b) = pair()
count += 1
```

- `let` 绑定默认不可变；`let mutable` 允许重新赋值与可变操作。
- 元组解构写 `let (a, b) = ...`。
- 没有 `:=`、`++`、`--`。

#### 5.6.2 `if ... then ... else`

```x
if x > 0 then {
    print("positive")
} else if x < 0 then {
    print("negative")
} else {
    print("zero")
}
```

块必须带花括号；`else` 可以另起一行；条件与 `then {` 保持在同一行。

#### 5.6.3 `when` 模式匹配

`when` 的语法固定为 `when 表达式 is { ... }`。类型模式必须写 `type`，从而彻底消除旧 X 中“根据 PascalCase 或其它分支猜类型匹配”的隐藏规则：

```x
when value is {
    0 => { print("zero") }
    1, 2 => { print("one or two") }
    type string named text if text.length() > 0 => { print(text) }
    Shape.circle(radius: r) => { print(r) }
    _ => { print("other") }
}
```

- 分支以逗号分隔多个模式；**不再**用 `|` 作为模式分隔符（`|` 只表示联合类型与按位或）。
- 模式中的裸小写标识符是绑定；常量路径必须以 `.` 限定（例如 `Color.red`）；类型模式写 `type T`，绑定写 `type T named n`。
- 支持 `if` 守卫条件。
- 分支体必须是块 `{ ... }`；`when` 是语句，不是表达式。

#### 5.6.4 循环、标签与跳转

```x
while x < 10 {
    x += 1
}

loop {
    if done() then { break }
}

for i in 0 until 10 { print(i) }        // 0..9
for i in 0 through 10 { print(i) }      // 0..10
for item in items { print(item) }
for index, item in items { print(index, item) }

outer: loop {
    for i in 0 until 10 {
        if i == 5 then { break outer }
    }
}
```

- `until` 不包含上界，`through` 包含上界；两者是普通范围表达式，同时适用于 `for` 与切片。
- 循环标签写 `name:` 放在循环前；`break name`、`continue name` 跳转到对应循环。没有 `goto` / `jump`。
- `for` 支持 1 个或 2 个绑定名（集合/映射的索引与值）。

#### 5.6.5 切片

```x
items[0]                      // 单个元素
items[from 1 until 3]         // 下标 1、2
items[from 1 through 3]       // 下标 1、2、3
items[from 1]                 // 从 1 到末尾
items[until 3]                // 从头到下标 3（不含 3）
items[through 3]              // 从头到下标 3（含 3）
items[:]                      // 整个列表
```

- 端点含混通过词本身解决：`until` = 不含，`through` = 含。
- 有起点的切片必须写 `from`（不支持 `items[1 until 3]` 这类省略 `from` 的简写），这样 `[...]` 内的 `BitOrExpr` 只有一种解释：有 `from`/`until`/`through` 或 `:` 是切片，否则是单元素索引；消除了范围表达式与索引表达式的语法歧义。
- `from` 只用于切片；不引入 `[a, b)` 这类与索引/类型冲突的数学括号。

#### 5.6.6 错误处理

```x
try {
    risky()
} catch problem: Error {
    print(problem.message())
} catch {
    print("unknown error")
} finally {
    cleanup()
}

throw Error(message: "something went wrong")
```

- `try` 后跟块；`catch` 可绑定错误名与类型，也可省略（捕获所有）；`finally` 可选；`catch`/`finally` 可另起一行。
- `throw` 接受错误类型的值；错误构造遵循与记录/选择类型相同的命名参数风格（如 `Error(message: "...")`）；位置参数仅在按声明顺序传参时使用。
- 不提供 `if let` 这类半成品语法；可选值用 `when` 的模式匹配处理。

#### 5.6.7 并发

```x
let inbox = Channel<string>()
let outbox = Channel<string>()

concurrently {
    let message = inbox.receive()
    print(message)
}

outbox.send("hello")

wait for any {
    let message = inbox.receive() => { handle(message) }
    outbox.send(note) => { print("sent") }
}
```

- `concurrently { ... }` 启动并发任务并继续执行后续语句，不再需要 `go` 或闭包包装；同一函数启动的全部任务在函数返回前（包括正常结束、提前 `return` 或 `throw` 离开）统一等待完成，`return` 的值在 `finally` 与任务汇合之前求值并快照，任务中未捕获的 `throw` 在汇合点向该函数的调用者传播。
- `Channel<T>` 提供 `.send(value)` 与 `.receive()`；方向类型写 `Channel<send: T>` / `Channel<receive: T>`（`send`/`receive` 是仅在 `Channel<...>` 内、且后面跟 `:` 时才具有方向含义的上下文词，避免与名为 `send`/`receive` 的类型冲突）。
- `wait for any { ... }` 等待多个通信操作中最先就绪的一个；多个操作同时就绪时按源码顺序选择；每个子句由通信操作（可选 `let` 绑定接收值）与 `=>` 块组成。

### 5.7 模式

模式文法：

```ebnf
Pattern ::= "_" | Literal | Identifier | QualifiedName [ "(" [ PatternArgList ] ")" ]
          | TypePattern | TuplePattern ;
TypePattern ::= "type" Type [ "named" Identifier ] ;
TuplePattern ::= "(" Pattern { "," Pattern } [ "," ] ")" ;
PatternArgList ::= PatternArg { "," PatternArg } [ "," ] ;
PatternArg ::= [ MemberName ":" ] Pattern ;
QualifiedName ::= Identifier "." MemberName { "." MemberName } ;
```

- `_`：通配符；
- 字面量：数字、字符串、字符、`true`、`false`、`none`；
- 裸标识符：绑定一个新名字；
- 限定路径 `Shape.circle(...)` 或 `Color.red`：匹配合法常量或变体构造器；
- `type T`：匹配类型 `T`；`type T named n`：匹配并绑定；
- 元组模式：`(a, b)`。

### 5.8 表达式与优先级

```ebnf
Expr ::= OrExpr ;
OrExpr ::= AndExpr { "or" AndExpr } ;
AndExpr ::= NotExpr { "and" NotExpr } ;
NotExpr ::= "not" NotExpr | ComparisonExpr ;
ComparisonExpr ::= RangeExpr [ ( CompareOp RangeExpr | "is" Type ) ] ;
RangeExpr ::= BitOrExpr [ ( "until" | "through" ) BitOrExpr ] ;
```

优先级从低到高：

| 优先级 | 运算 | 结合性 |
| --- | --- | --- |
| 1 | `or` | 左 |
| 2 | `and` | 左 |
| 3 | `not`（前缀） | 右 |
| 4 | `==` `!=` `<` `<=` `>` `>=` `in` / `is Type` | 非结合 |
| 5 | `until` `through` | 非结合 |
| 6 | `|`（按位或） | 左 |
| 7 | `^`（按位异或） | 左 |
| 8 | `&`（按位与） | 左 |
| 9 | `<<` `>>` | 左 |
| 10 | `+` `-` | 左 |
| 11 | `*` `/` `%` | 左 |
| 12 | 一元 `-` `+` `~` | 右 |
| 13 | `as Type`（显式转换） | 后缀 |
| 14 | `.` 成员、`()` 调用、`[]` 索引/切片 | 左 |

示例：

```x
1 + 2 << 3                 // (1 + 2) << 3 == 24（加减比移位紧）
x in 0 until n             // x in (0 until n)
a and not b                // a and (not b)
value as integer           // 显式转换
value is string            // 类型判断
```

其他表达式：

- 列表字面量 `[1, 2, 3]`、空列表 `[]`；
- 映射字面量 `{"a": 1, "b": 2}`、空映射 `{}`；
- 元组字面量 `(1, "two")`；`()` 是 `unit` 类型的唯一值；`(x)` 是括号分组，不提供单元素元组 `(x,)`（避免尾逗号歧义）；
- 泛型函数调用不写显式类型实参：`maximum(3, 7)` 由参数与上下文推断类型；类型位置仍写 `Box<T>`。首版不在表达式位置使用 `<...>` 类型实参，以避免与小于比较产生不可预测的歧义（未来如需要显式实参，必须设计无歧义语法并经过可用性测试）；
- 字符串插值 `"Hello, {name}! You have {count} messages."`：`{expression}` 内是普通表达式，可访问字段、调用函数、嵌套字符串；需要字面花括号时写 `{{` / `}}`；插值结果按 `string(value)` 转换；
- 调用与命名参数 `move(x: 10, y: 20)`、`Person(name: "Ada", age: 36)`；匿名函数也支持：
  ```x
  let double = function (x: integer) -> integer {
      return x * 2
  }
  ```
- 泛型类型实参只在类型位置出现（如 `Box<integer>`、`Result<integer, string>`）；表达式位置不写 `f<integer>(...)`，避免与 `a < b > (c)` 这类比较表达式产生语法歧义。

### 5.9 可变性语义（语法承诺）

为避免旧 X “写了 `mutable` 却不检查”的问题，新设计明确：

- `let name = value`：绑定不可重新赋值，也不可调用需要可变接收者的操作；
- `let mutable name = value`：可重新赋值，可调用可变操作；
- 函数参数默认不可变；`mutable name: T` 允许在函数内重新赋值/修改；
- 方法修改接收者时声明 `mutable self`，调用处对应对象必须是可变绑定；
- 编译器必须在类型检查阶段落实这些规则，而不是只把它们当注释。

### 5.10 语义约定（草案补充）

为避免“语法读起来自然、语义却靠猜”，首版对以下语义作显式约定；未在此列出的高级特性（如取消/关闭通道、可选值完整类型语法、反射/元编程）需在后续规范中补齐后才能实现。

1. **作用域与遮蔽**：`let`/`let mutable` 绑定从其声明处到所在块结束可见；内层块可以遮蔽外层同名绑定，同一块内重复声明同名绑定报错；循环绑定仅在循环体可见；模式绑定仅在对应守卫与该分支块内可见；循环标签仅在标记循环内可见；同一模块内重复顶层声明报错。
2. **模块与导入**：`export` 声明对其他模块可见，未导出声明模块私有。`import` 的默认绑定名取路径最后一段（字符串路径取最后一个 `/` 后的部分，如 `"example.com/ex/lib"` → `lib`）；`as` 重命名；重复导入绑定名报错；被导入模块先于导入者初始化；首版禁止循环导入（报错）。
3. **求值顺序与短路**：表达式从左到右求值；函数实参、命名参数、列表/映射/元组字面量、字符串插值中的表达式均按书写顺序从左到右求值；`and`/`or` 短路，`not` 不求值额外操作数；赋值先按从左到右求目标位置（含索引下标与成员访问链），再求右侧表达式，最后写入目标。
4. **类型与 `unit`**：`let` 绑定类型由初始值推断（无隐式数值/布尔转换）；函数返回类型省略等价于 `unit`；`()` 是 `unit` 的唯一值；`as` 是唯一的显式值转换语法，转换失败（如非法数值转换/越界）报运行时错误。
5. **数值与字符串**：整数运算不得静默溢出——实现须使用足够大整数或检测溢出并报错；整数除法和取模要求除数非零，否则报运行时错误（形式化核心 `formal/` 为证明方便使用自然数总函数约定，除零取 0，不改变表层语言的错误规范）；浮点遵循 IEEE 754，NaN/无穷比较按 IEEE；字符串是 UTF-8 编码的 Unicode 标量序列，长度/索引单位为 Unicode 标量（码点），字素簇属于上层库的可选能力；插值按 `string(value)` 格式化，其表达式按第 3 条顺序求值。标准库的文本、字节与数值契约见[标准库设计](x-standard-library-design.md)第 6 节。
6. **模式匹配**：`when` 分支自上而下尝试，首个匹配且守卫为真的分支执行；守卫失败继续尝试后续分支；无匹配时首版报运行时错误，编译器对非穷尽匹配发出警告；裸标识符总是新绑定，常量/变体必须用限定名或字面量；绑定仅作用于守卫与分支体。
7. **范围与切片**：`a until b` 生成 `a` 到 `b - 1` 的范围，`a through b` 生成 `a` 到 `b` 的范围；起点大于终点时为空范围；范围端点为非负整数。切片使用长度为 `length` 的集合：`from s until e` 要求 `0 <= s <= e <= length`（下标 `s` 到 `e - 1`）；`from s through e` 要求 `0 <= s <= e < length`（下标 `s` 到 `e`）；省略起点为 0，`until e` 省略起点、`from s` 省略终点（到末尾）、`from s through e` 不可省略终点；起点大于终点或边界越界报运行时错误；单元素索引要求 `0 <= i < length`，越界报运行时错误；`[:]` 返回整个集合的切片；字符串与列表的切片返回副本（不共享底层存储），其他容器的切片/复制语义由[标准库设计](x-standard-library-design.md)第 5.3 与 6.2 节按容器类型分别规定。
8. **控制流**：`if` 条件必须为布尔；`while` 每轮先求条件；`for` 按源码顺序遍历，双绑定时第一个为索引或键、第二个为值；`break`/`continue` 只作用于当前循环或指定标签循环；`return expr` 求值并返回值，裸 `return` 返回 `unit`（仅返回类型可接受 `unit` 的函数允许裸返回，否则类型检查报错）；函数体自然结束时返回 `unit`（返回类型必须为 `unit`）。
9. **错误处理**：`throw` 接受错误类型值；`catch` 自上而下匹配声明的错误类型，首个匹配处理错误；未匹配则向外层传播；`finally` 无论在 `try` 中正常结束、抛错、`return`、`break` 或 `continue` 离开都执行；`Error(message: "...")` 按记录/错误构造器的命名参数约定。标准库的常规可恢复失败统一以 `Result` 返回，`throw`/panic 用于程序错误与不变量破坏，两者的分工与 `errors.Error` 契约见[标准库设计](x-standard-library-design.md)第 6.1 节。
10. **并发与通道（首版基线）**：`concurrently { ... }` 启动并发任务并继续执行后续语句，同一函数启动的全部任务在函数返回前（含提前 `return` 或 `throw` 路径）汇合等待，任务中的未捕获错误在汇合点向该函数的调用者传播；`Channel<T>` 为无缓冲同步通道，`.send(value)` 阻塞到有接收者、`.receive()` 阻塞到有值；`Channel<send: T>`/`Channel<receive: T>` 在类型检查阶段限制方向；`wait for any { ... }` 等待子句中通信操作最先就绪者，多个同时就绪时按源码顺序选择。更细的取消、关闭、缓冲与调度策略列入后续规范工作。
11. **常量**：`constant` 在模块初始化时求值一次，初始值表达式不得含副作用或依赖未初始化绑定；跨模块循环依赖报错。

## 6. 完整 EBNF 与规范关系

- 完整词法与语法产生式见 [x-language-from-scratch.ebnf](x-language-from-scratch.ebnf)。
- EBNF 中 `NEWLINE` 表示按 4.7 规则产生的语句分隔符；`;` 始终是显式分隔符。
- 括号 `(...)`、`[...]` 内的换行以及声明成员列表中的换行按空白处理；`when` 与 `wait for any` 的分支之间用换行或 `;` 分隔。
- `Channel<send: T>` / `Channel<receive: T>` 中的 `send`、`receive` 是上下文词，只在 `Channel<...>` 内且后跟 `:` 时具有方向含义；不跟 `:` 时（如成员名 `.send(...)`、`.receive()` 或名为 `send` 的类型）仍是普通标识符。

## 7. 诊断与格式化原则

错误信息是读者在出错时唯一能抓住的东西；错误信息研究（ITiCSE 2019 综述等）表明，可读性、就近给出上下文、给出可操作建议与友好的语气会显著影响新手能否独立修复问题。本设计据此规定：

1. **用平实的话说**：指出问题、给出可操作的修复建议、引用出错代码片段；不泄露编译器的内部脱糖名字，不使用晦涩缩写与编译器术语。
2. **避免负面词汇**：用中性、建设性的措辞（“这里需要 `{`”而不是“非法 token”），不责备用户。
3. **就近给出上下文**：错误包含位置、相关标识符/类型以及出错行片段；尽量在编辑器中即时显示。
4. **给出下一步**：高置信度时给出修复建议（以“可以改为……”的措辞），必要时给正确示例；并支持“更多细节”的多层信息。
5. **旧语法迁移提示**：遇到 `:=`、`++`、`--`、`&^`、`..`、`..<`、`..=`、`::`、`&&`、`||`、`!`、`<>`、`func`、`package`、`switch`、`struct`、`go`、`chan`、`wait race`、`if let`、`iota`、`label`/`jump` 等，直接告诉用户新写法（例如 `!`→`not`、`<>`→`!=`、`go`→`concurrently`、`chan`→`Channel<T>`、`wait race`→`wait for any`）。注意 `!=` 仍是合法运算符，只有单独的 `!` 才提示。
6. **不产生幽灵 token**：词法错误不携带上一个 token 的字面量；错误显示的 token 必须真实存在于输入。
7. **单一规范格式**：建议采用 4 空格缩进、起始花括号与声明头同行、多行列表带尾逗号、每行一条语句；格式化器不提供风格开关。
8. **语义显式化**：编译器不在命名风格、分支顺序或相邻字面量上做语法猜测；所有决定语法结构的规则都在本规范中写明。

## 8. 旧 X 到新设计迁移对照

| 旧 X | 新设计 |
| --- | --- |
| `package` / `module` | `module` |
| `struct` | `record` |
| `type Age = integer`（新类型） | `newtype Age = integer` |
| `alias Num = integer` | `alias Num = integer` |
| `const` | `constant` |
| `public` / `private` / `export` | 只用 `export` |
| `::` 命名空间 | `.` |
| `a[1..3]`、`a[1..<3]` | `a[from 1 until 3]` |
| `a[2..]` | `a[from 2]` |
| `a[..<2]` | `a[until 2]` |
| `for i in 0..<n` | `for i in 0 until n` |
| 闭区间 `..=`（待实现） | `through` |
| `go` / `concurrently` | `concurrently` |
| `wait race` | `wait for any` |
| `chan T` / `Channel<T>` | `Channel<T>` |
| `ch <- v` / `<-ch` | `ch.send(v)` / `ch.receive()` |
| `label 'x:` / `jump 'x` / `break 'x` | `x: loop { ... }` / `break x` |
| `if let` / `iota` | 不提供；用 `when` 或显式 `constant` |

## 9. 研究依据与开放问题

本设计的可读性取舍参考了自然编程（Natural Programming）、编程语言语法直觉、字符串插值、错误信息、命名参数与范围记法的公开研究；完整检索记录与来源见 [x-language-design-research-notes.md](x-language-design-research-notes.md)，逐项词法/语法/语义审查见 [x-language-construct-readability-audit.md](x-language-construct-readability-audit.md)。其中直接影响本规范的决定包括：命名参数与字符串插值提升调用点/字符串表达的可读性；`when` 不依赖隐式规则、界面遵循“避免误导性外观”；`until`/`through` 用英文词消除端点含混；错误信息遵循平实、正面、就近、可操作的原则。

开放问题与验证计划：

1. **非程序员对照阅读实验**：验证 `until`/`through` 是否比 `..<`/`..=` 更易懂；`from ... until ...` 切片是否比 `[a:b]` 更清晰；`when` 的 `type T named n` 与 `Shape.circle(radius: r)` 是否足够直观；以及括号内行首运算符风格与花括号换行对普通读者的实际影响。
2. **纯英文词与符号的边界**：`and`/`or`/`not` 与 `|`/`&`/`^`/`~` 混用时的学习成本；是否需要在初学文档中暂时避免位运算内容。自然编程研究还提示应多用聚合/查询操作（如 `items.where(...)`, `items.count(...)`），标准库应以方法形式提供于常见容器上。
3. **泛型显式实参**：首版表达式位置不提供 `<...>` 类型实参、改由类型推断，避免与 `<` 比较歧义；未来若需显式实参，必须同时设计无歧义语法并做可用性测试。
4. **`as` 的两个角色**（转换与导入重命名）是否足够清晰；若实验显示混淆，可把导入重命名改为别的写法。
5. **`Channel<send: T>` / `Channel<receive: T>`** 的方向词语法（相对 `Channel<T>` 的额外价值与学习成本）是否值得保留，还是只保留 `Channel<T>`；当前形式通过 `Direction ":"` 消除了与同名类型的歧义。
6. **字符串插值的细节**：嵌套表达式、`{{`/`}}` 转义与格式说明符的选择需要可用性测试；首版不提供格式说明符。
7. **可选值类型语法**：`none` 与 `when` 模式匹配已经出现，但尚未定义对应的可选类型语法（例如 `Option<T>`/`T | none` 及其 `some(...)` 构造/模式），需要在下一版设计中补齐并测试。

## 10. 形式化验证与证明状态

为了让“可行性”与“图灵完备性”可以被机器检查，本设计配套了 Lean 4 工程 [../formal/](../formal/README.md)（不依赖 Mathlib）：

- `formal/XDesign/Core.lean`：核心片段（整数/布尔变量、表达式、块、赋值、`if`、`while`、`return`）的 AST、声明式类型系统、可判定类型检查器与大步骤语义 `Exec`；
- `formal/XDesign/Feasibility.lean`：证明类型检查器可靠且完备（`typeCheck_sound/complete`、`checkStmt_sound/complete`）、求值尊重类型（`eval_has_type`）、执行保持类型（`exec_preserves_types`）以及大步骤语义确定（`exec_deterministic`）；
- `formal/XDesign/TM.lean` 与 `formal/XDesign/Turing.lean`：定义图灵机模型，把任意图灵机编译为仅含 8 个整数变量的核心程序，并证明每个停机运行都被逐步精确模拟且程序良类型（主定理 `XDesign.turing_complete`）。

构建命令为 `cd formal && lake build`（Lean 4.37.1）；已完整构建通过，无 `sorry`，仅使用 Lean 标准公理。证明范围、定理列表与边界说明见 [formal/README.md](../formal/README.md) 和 [x-language-final-design-and-proof-report.md](x-language-final-design-and-proof-report.md)。
