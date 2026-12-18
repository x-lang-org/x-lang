# 让代码更好读：X 语言词法与语法研究报告

> 对象：`x-lang-org/x-lang`（`master`，`d87e865a7`） · 工具：`bin/x.exe`（x0.0.3，windows/amd64） · 日期：2026-12-17

一份语言的可读性，最终由读者在某个具体的瞬间决定：他扫过一行代码，眼睛没有停顿，心里已经知道这行在做什么。那种“不用回头、不用猜”的顺畅，是任何语法设计都想抵达的地方。

X 把“容易读”写在了设计目标的第一条。这份报告想回答的是：它现在离这个目标有多远，哪里已经做到了，哪里还会让人卡住，下一步又该先修什么。整篇报告只采用一个标准——自然语言与可读性。所有判断都从“一个人读代码时会不会犹豫”出发，而不是从某种风格规范或学术体例出发。为了不停留在印象上，我们通读了编译器里真正处理 `.x` 的词法器和语法器，用 `bin/x.exe` 跑了五十多个最小程序，也查阅了语言设计与人机交互领域的公开研究。文中的源码位置（如 `parser.x:4599`）、实测编号（如 t4）和文献出处都可以追溯，附录里给出了完整的复现清单与来源。

## 先给结论

X 已经是一套读起来相当舒服的语法。关键字替代符号、`export` 取代“首字母大写即公开”、`::` 与 `.` 的分工、方法化的容器操作、`when` 和 `for ... in` 的统一形状、`Channel<T>` 与 `concurrently` 对并发符号的清理——这些不是装饰性的改名，而是实实在在地减少了阅读时的停顿。只看骨架，它比 Go 更接近“用英文写意图”。

但在骨架之下，还藏着几条会让读者误判的暗规则：同一条 `when` 语句究竟是值匹配还是类型匹配，取决于常量是否以大写字母开头、别的分支里有没有数字字面量；`a[1..3]` 是半开切片，而 `for i in 0..3` 直接报错；`type Age = integer` 造出新类型，`alias` 才是别名；`complex64` 实际对应 128 位复数；运算符优先级也和 Go 不一样。这些不是边角问题，因为它们破坏的是同一个东西——读者的信任：他以为自己读懂了，编译器却按另一种意思理解。

还有几块地基没有铺好：`xfmt` 不认识 `.x` 文件，语言规范只有一行标题，词法器和语法器几乎没有单元测试，错误信息有时会带上一个并不存在的 token，或者把内部脱糖后的 Go 名字亮给用户；`if let` 甚至会让编译器直接崩溃。

如果只做三件事，我建议是：

1. 把 `when` 的类型模式写成明文语法；
2. 修好自动分号与范围这两条最容易绊倒人的词法规则；
3. 给 `.x` 补上格式化器和能说人话的诊断。

做完这三件，再清理剩下的不一致，X 的可读性会从“看起来自然”变成“读起来确定”。

## X 想成为什么，这份报告怎么做的

X 的源码基线是 Go 1.27.5，但它的表面语法几乎被整体重写了一遍。`package` 变成 `module`，`func` 变成 `function`，`var` 变成 `let`，`switch` 变成 `when`，`go` 变成 `concurrently`，`select` 变成 `wait race`，`chan` 和 `<-` 变成 `Channel<T>` 与 `.send()`/`.receive()`。编译器对 `.x` 文件走一条专门的路径：`scanner.x` 里的 `XScanner`、`parser.x` 里的 `XParser`，由 `syntax.x` 按文件后缀分派；进入类型检查后，`types2` 通过 `is_x_file()` 钩子开启 X 专属语义。仓库里仍然保留着一套 Go 语法的旧工具链（`src/x/scanner`、`src/x/parser`、`src/x/printer`、`src/x/format` 和 `cmd/xfmt`），这也是后文许多问题的来源。

规模上，`src/` 下有 8,097 个 `.x` 文件，标准库和编译器源码都已转成 X 语法；`test/` 下另有 356 个 `.x` 文件。仓库的 `VERSION` 写着 `x0.0.4`，README 和源文件头注还停在 `x0.0.3`，随附的 `bin/x.exe` 也自报 `x0.0.3`。这只是个小细节，但语言边界的清晰感，往往就是从这种地方开始显得模糊的。

报告用了三种互相核对的办法。第一是读代码：从词法器的关键字表、分号插入规则，一路读到语法器如何解析 `when`、范围和泛型，再到类型检查器如何改写容器方法、如何判定不可变。第二是动手跑：用 `bin/x.exe` 对五十多个最小程序做了实测，覆盖关键字、声明、模式、错误提示和边界情况；这些文件保存在 `_scratch/tmp-xtest/`，编号为 t1 到 t56，正文里会直接引用“t4”这样的编号。第三是查外部资料：通过 Keenable 的检索工具查阅了语言可读性实证、认知维度理论、范围与分号的设计文献、错误信息研究和主流语言的官方文档，用来对照“哪些设计有依据、别的语言怎么做”。外部证据来自其他语言与通用研究，不能替代对 X 自己的观察，因此只放在对照和论证的位置。

## 读得顺的地方

### 关键字把符号的噪音按了下去

X 的 39 个关键字是从 Go 的 25 个改出来的：保留 12 个，删掉 13 个，新增 27 个。数字本身不说明问题，有意思的是换掉了哪些词。`package` 成了 `module`，`func` 成了 `function`，`var` 成了 `let`，`switch`、`case`、`default` 合成一个 `when`，`go` 成了 `concurrently`，`select` 成了 `wait race`，`goto` 成了 `jump`。逻辑运算里，`&&`、`||`、`!` 换成 `and`、`or`、`not`，`true`、`false`、`nil` 也成了关键字，不能再被同名变量遮住。

这些词不只是“翻译”，它们改变了阅读时的节奏。读一句 `if not found and is_valid`，眼睛不需要在符号和单词之间来回切换，这比 `if !found && isValid` 少了一层译码。仓库里 `not ` 出现在约 42,551 行，`!` 只剩约 44 行——这不是翻译没做完，而是改写方向真的落到了源码里。`fallthrough` 被删掉了，`when` 分支不会偷偷贯穿到下一支，读者少了一个要防的陷阱。

### `export`：可见性不再藏在大小写里

Go 里一个名字是否对外公开，取决于首字母是不是大写。读者要判断 API 边界，得在字母形状上停一下；写代码的人也会被命名美学和可见性相互绑架。X 把这件事交给了一个词：`export`。

实测跨包调用时，`export function public_thing()` 和 `export function PublicCamel()` 都能被别的包看见；没写 `export` 的 `function hidden_one()` 和 `function HiddenTwo()`（哪怕以大写开头）都不可见。于是名字回到了名字本身：函数、变量、字段用 `snake_case`，类型、接口、约束用 `PascalCase`，整库保持一致。这是 X 可读性上最漂亮的一步棋——可见性是显式说出来的，不是靠字母形状猜出来的。

### `::` 与 `.`：东西在哪里，和东西做什么

`::` 在语料里出现在 246,812 行，是 X 最有辨识度的记号之一。它和 `.` 的分工很清楚：`strconv::itoa`、`Channel<integer>::new()`、`T::zero()` 指向包或类型的命名空间；`p.type`、`x.length()` 指向某个值上的成员。读者看到一个名字，可以先判断它在说“谁家的东西”还是“这东西做什么”，两者在视觉上不会混。

一个贴心的细节是：写在 `.` 或 `::` 之后的成员名可以是任意关键字。结构体里有个叫 `type` 的字段，就真的能写 `p.type`，不会因为 `type` 是关键字而报错。普通标识符位置也开放了一批上下文关键字，`let type = 5` 能编译通过。关键字不再有“占领所有名字”的霸道感。

### 方法化的内建：让动作跟着主语走

Go 的 `len(s)`、`append(s, x)`、`make([]T, n)`、`delete(m, k)` 是自由函数；X 把它们收进了值自己身上：`s.length()`、`s.capacity()`、`s.appending(x)`、`s.appending_all(xs)`、`s.extend(xs)`、`m.remove(k)`、`m.clear()`、`T::with_capacity(n)`、`T::zero()`、`ch.send(v)`，接收用 `let (v, ok) = ch.receive()`。链式写下来，`s.appending(1).appending(2)` 是从左到右的“主语—动作—动作”，不用先读到函数名，再回头找它作用在谁身上。

`with_capacity`、`with_length`、`with_length_and_capacity` 这些构造器名字也接近日常英语。更难得的是，如果用户类型本来就有同名方法或字段，X 不会抢走它，只在对象是内建容器且确实没有同名成员时才改写。方法化内建因此是加法，而不是对用户 API 的侵占。

### 函数签名与控制流：句子有固定的形状

函数签名把接收者写成普通参数：`function (s: &Scanner).scan() -> Token`。返回类型用 `->`，多返回值写 `-> (T, bool)`，命名返回值写 `-> (q: integer, r: integer)`，没有返回值可以写 `-> unit`，也可以省略。`try_as<T>(err)` 给出 `(value, ok)`，确定时用 `assert_as<T>`。读一个签名就像读一行数学记号，接收者是谁、参数是什么、结果是什么，全在同一个方向上。

泛型也很清楚：`interface Ordered = integer | float | string`，`function larger<T: Ordered>(a: T, b: T) -> T`。实测 `larger(3, 7)` 和 `larger<integer>(3, 7)` 都能编译，调用处多数时候不必写类型实参。

控制流的形状更是统一：`if`/`else if`/`else`、`while`、`loop`、`for x in xs`、`for (i, x) in xs`、`for (k, v) in m`、`for i in 0..<n`，全部带花括号，没有单行省略体。`when` 用 `=>` 引出分支，用 `_` 兜底，每个分支都是块，没有 `fallthrough`。语料里 `while` 出现在 15,889 行，`loop {` 出现在 14,950 行——两者区分得很干脆：`loop` 不说条件，就是一直做；`while` 先读条件，再决定做不做。

并发语法同样是重新命名的范例：`Channel<T>`、`Channel<in T>`、`Channel<out T>` 把方向写进类型（`in` 是往通道里送，只能发送；`out` 是从通道里取，只能接收）；`ch.send(v)`、`ch.receive()` 取代 `<-`；`concurrently { ... }` 取代 `go`；多路等待写成 `wait race { ... => { ... } }`。语料里 `Channel<` 出现在 2,616 行，`wait race` 671 行。即使只是读代码，也能一眼分清“发”和“收”、“起一个并发块”和“等其中任意一个”。

### 一些小而美的细节

标识符支持 Unicode，`let 数量 = 3` 可以编译；带 BOM 的文件能正常处理；`\0` 会被悄悄补成 `\000`，所以 `"a\0b".length() == 3`；`//x:build`、`//x:embed` 这类指令会改写成 `//go:` 交给编译器的指令处理；`@target(platform is windows)` 能真实裁掉另一个平台的函数（t14）。这些细节不抢主角，却都在降低读写时的摩擦。

## 词法里需要留神的地方

X 的词法并不复杂，大部分规则和 Go 一样，读起来没有陌生感。真正会让人停下来皱眉的，是几处细节。

### 换行有时会变成分号

X 和 Go 一样有自动分号插入：一行结束时，如果最后一个 token “看起来能结束一条语句”，扫描器就在行尾补一个分号。X 把下面这些关键字也列进了触发集合（`scanner.x:1640-1644`）：

```text
break continue return true false nil
alias public private type jump in label wait race as is
```

其中 `as`、`is`、`in` 通常是夹在句子中间的中缀词（`x as T`、`when x is {`、`for x in xs`）；`type`、`alias`、`public`、`private`、`label`、`jump`、`wait`、`race` 往往是句子的引导词。把它们当作“可以结束语句”的 token，等于把自然折行变成了语法错误。实测中，下面这些看起来很正常的折行都会失败（t1、t3、t16、t48）：

```x
let x = 1 as
    integer              // expected type (got ; "newline")

when x is
{                        // expected { (got ; "newline")，随后还有四个连带错误

for x in
    xs { ... }           // expected expression (got ; "newline")

type
    Foo = integer        // expected identifier (got ; "newline")
```

Go 规范只把很少的东西算作语句结尾：标识符、字面量、`break`/`continue`/`return`、`++`/`--` 以及右括号、右方括号、右花括号。这个规则简单到读者可以一眼预测。X 多出来的那批词，恰好都是句子内部或句首的词，读者很难猜到它们会在换行处变出一个分号。更麻烦的是错误会连锁：`when x is` 折行一次就报出五条错误，把真正的问题埋了起来。

好消息是修复不难。语法器的 `expect_semi` 本来就允许“换行即语句结束”作为兜底（`parser.x:3045-3047`）。把中缀词和引导词从分号触发集合里拿掉，`type\n Foo = ...`、`for x in\n xs`、`when x is\n {` 都能恢复正常，语句边界也不会乱。后面“外面的世界”会看到，Go 能长期维持这条简单规则，本身就是它可预测性的一部分。

### 单引号既是字符，也是标签

X 的字符字面量和标签共用同一个引号。`'a'` 是字符，`'outer`（没有闭合引号、后面跟标识符）是标签。扫描器的 `char_or_label` 入口（`scanner.x:1654-1715`）负责分辨，但人眼没有扫描器那么冷静：读到 `break 'outer` 时，得先确认有没有第二个引号，才知道自己看的不是字符。

标签本身的写法也不统一。实测 t47、t50、t50b 显示：`label out:` 合法，`label 'out:` 也合法；`jump done` 和 `jump 'done` 都合法；但 `break out` 会报错，必须写 `break 'out`。语料里 `jump '` 出现在 625 行、`label '` 出现在 507 行，带单引号的旧写法在真实代码里仍大量存在。

建议把标签统一成 `label out:` 加 `break out`、`continue out`、`jump out`，把单引号完整地还给字符字面量。若暂时保留 `'label`，至少让 `label`、`break`、`continue`、`jump` 四个地方对引号的要求一致，并让错误信息直接说“这里需要 `'`”或“这里不要 `'`”。

### 一个关键字，几副面孔

X 很喜欢让一个词身兼数职。`as` 至少有三副面孔：类型转换 `x as T`、模式绑定 `integer as n`、导入别名 `import bufio as .`。`is` 有两副：`when x is {` 里分隔标签，`@target(platform is windows)` 里表达属性条件。角色多本身不是错，但读者每次看到 `as` 都要根据上下文决定它是在“转类型”还是“起名字”，看到 `is` 要决定它是在“分支”还是“属性条件”。

另一个不对称藏在通道方向里：`in` 是关键字，`out` 不是；`Channel<out T>` 靠的是解析器比较字面量 `"out"`。这不影响日常使用，却意味着 `in` 和 `out` 在语言里的地位并不对等。若将来整理词法，可以让两个方向词站在同一层级，或者干脆把方向写成 `Channel<send T>` / `Channel<recv T>`，避开与普通类型名 `out` 的潜在冲突。

### 字面量里的小惊喜与小秘密

数字、字符串、原始字符串、字符、转义的规则基本沿用 Go：十进制、`0x`、`0o`、`0b`、下划线分隔、十六进制浮点、`"..."`、`` `...` ``、`'\n'` 都在。`1..2` 不会被误扫成浮点数，因为扫描器在 `.` 后会先看下一个字符是不是另一个 `.`（`scanner.x:1867`），这对范围语法很关键。

`\0` 的处理更宽松：扫描器会把 `\0` 自动规范化为 `\000`（`normalize_octal_zero`，`scanner.x:1233-1263`），照顾了 C 背景的习惯。它是个没有写进文档的小秘密，建议在语言规范里交代一句。注释方面，`//` 和 `/* ... */` 都支持，但不嵌套；行注释里的 `//x:` 指令会被识别并改写成 `//go:`，而块注释形式 `/*x:...*/` 目前不走指令回调，也就是说块注释里的指令不会被识别（`full_comment`，`scanner.x:1999-2011`）。这是个小缺口。

## 语法里的暗号

X 的语法骨架清晰，但在骨架缝隙里，有几条语义规则是隐式的。它们有一个共同特征：只看当前这一行，推不出编译器会怎么想。

### `when`：最需要猜的一处

X 用 `when` 统一了 Go 的 `switch`、类型 switch 和布尔 switch。语法只有一种样子：`when <tag> is { <模式> => { ... } }`，分支可以用 `|` 或 `,` 组合多个模式，可以用 `as name` 绑定，`_` 是默认分支。问题在于，语法里没有任何记号说明“这是值匹配”还是“这是类型匹配”。

当前的决定方式是一套藏在解析器里的启发式（`parse_when_stmt`，`parser.x:4599-4768`）。它先看有没有 `as name` 绑定；有，就当作类型 switch。没有的话，再看所有分支里有没有字面量（数字、字符串、`true`/`false`）；有字面量，就当作值 switch。如果还没有，就看有没有哪个分支“看起来像类型”：以 `struct`/`interface`/`function` 开头、写成切片或数组、是内建类型名（`integer`、`string`、`Channel` 等）、以 `pkg::CamelCase` 出现，或者——名字本身是 `CamelCase`（首字母大写且后面含小写字母）。只要有任一分支满足，整条 `when` 就被解析成类型 switch。到了类型检查阶段，`types2` 还有第二道猜测：如果解析器判的是值 switch，它会再看第一个分支的表达式，如果那个名字在作用域里解析成一个类型，就把它改判为类型 switch（`builtins.x:1349-1421`）。

于是，读者会见到下面这种情形（t4、t5、t7）：

```x
// 全小写常量：正常工作
when c is {
    red => { print("red") }
    green => { print("green") }
    _ => { print("other") }
}
```

```x
// 改成 PascalCase 常量：编译失败
when c is {
    Red => { print("red") }
    Green => { print("green") }
    _ => { print("other") }
}
// 报错：c (variable of int type Color) is not an interface；Red (constant) is not a type
```

```x
// 只要别的分支里出现一个数字字面量，又恢复正常
when c is {
    Red => { print("red") }
    2 => { print("two") }
    _ => { print("other") }
}
```

类型绑定写法则反过来依赖 `as`：

```x
when v is {
    integer as n => { ... }
    string as s => { ... }
    _ => { ... }
}
```

小写类型名 `point` 作为分支能工作，是因为 `types2` 的第二道猜测把值 switch 改成了类型 switch（t53）；但把 `red` 和 `Red` 两个常量混在一条 `when` 里，只要出现 `Red`，整条语句就被当成类型 switch 而失败（t55、t56）。换句话说，同一条 `when` 的含义，取决于常量怎么命名、别的分支碰巧写了什么、甚至分支的先后顺序。这些都不是读者能从当前语句本身推出来的信息。报错也不会告诉你“X 以为你在做类型匹配”：它只会说 `Red (constant) is not a type`，让人以为是常量写错了。

从可读性的角度看，这是一条典型的“隐藏依赖”：决定语义的信息不在使用它的地方，而散落在命名风格和相邻分支里；它同时违背了一致性——`as` 在值模式里是转换，在类型模式里是绑定。规则还分散在解析器（四个辅助函数）和类型检查器（另一套 `looks_like_type_expr`）两处，行为与实现顺序有关，后续很容易再长出新的边角情况。

修法其实很直接：给类型模式一个明文记号。例如：

```x
when c is { ... }            // 值匹配
when v is type { ... }       // 类型匹配
```

`when v is type { ... }` 一出现，解析器就进入类型分支模式，`as name` 一律是绑定；普通 `when ... is { ... }` 里的 `as` 一律是表达式里的转换。这样，`Red` 是常量还是类型、分支里有没有字面量、首分支是不是类型名，都不再影响语义。解析器和 `types2` 里的两层启发式可以删掉，错误信息也能直接说“值模式不能写成类型”。旧代码里的类型绑定写法可以先保留一个版本、给出迁移告警，再机械地补上 `type`。这应该是 X 目前最值得做的一处语法修改。

### 两个点：`..` 与 `..<`

X 在切片里同时接受 `..` 和 `..<`，而且两者完全同义——都是半开区间，不包含右端点。实测 t6 中，`a[1..3]` 和 `a[1..<3]` 的长度都是 2。但 `for` 循环只接受 `..<`：写 `for i in 0..3 { }` 会直接报语法错误（t2）。

```x
let a = [10, 20, 30, 40]
a[1..3]                // [20, 30]，长度 2，右端不包含
a[1..<3]               // [20, 30]，长度 2，完全一样
for i in 0..3 { }      // 报错：expected { (got .. "0")
for i in 0..<3 { }     // 正常
```

读者的困惑来自两边：看到 `a[1..3]`，多数人会先想到“闭区间”（数学、Kotlin、旧式 Ruby 都这么写）；看到 `..<`，才会想到排他（Swift 用 `..<` 表示半开）。X 却让 `..` 在切片里悄悄等同于 `..<`，到了 `for` 里又拒绝 `..`。同一个记号，在一处是半开，在另一处是语法错误；读者既要记住“`..` 不是闭区间”，又要记住“`for` 里还不能写”。

Dijkstra 在 EWD 831 里早就论证过半开区间的好处：上界减下界正好是长度，相邻区间的端点可以直接对齐，空区间也不需要用奇怪的边界表示。Rust 的 RFC 3550 采纳了这一思路：`a..b` 是半开，`a..=b` 是闭区间，`a..` 是开放上界。X 可以直接借这个成熟方案：`..<` 表示半开，新增 `..=` 表示闭区间，`..` 只保留在开放切片尾部（`a[lo..]`、`a[..]`）；有界的 `a[lo..hi]` 要么明确禁止，要么在报错里提示“半开请写 `..<`，闭区间请写 `..=`”。`for` 同时支持 `..<` 和 `..=`，计数循环就完整了。规则统一后，读者看到三个点之间的差别，就能直接说出是否包含右端。

### `type` 和 `alias`：等号的意思与直觉相反

Go 程序员对 `type` 有两种熟悉写法：`type Age int` 造一个新类型，`type Num = int` 造一个别名。等号意味着“它们是同一个东西”。X 把这两件事分别叫 `type` 和 `alias`，但写法反过来：

```x
type Age = integer      // 这是新类型，和 integer 不通用
alias Num = integer     // 这才是别名
```

实测 t18 里，把 `Age` 类型的变量赋给 `Num` 类型的变量，会报 `cannot use a (variable of int type Age) as Num value`；`alias Num = integer` 的变量则可以当 `integer` 用。对从 Go 过来的人来说，看到 `type X = Y` 几乎条件反射地以为它是别名——结果得到一个类型不兼容的错误，而且错误信息不会提醒“你可能想写 `alias`”。

最省力的改法是在类型不匹配的报错里加一句提示：`note: 'type Age = integer' declares a new type; use 'alias Age = integer' to make an alias`；同时把 `type` 与 `alias` 的区别放在语言文档的第一页。更彻底的方案是让写法本身自明：用 `newtype Age = integer` 表示新类型，用 `alias Num = integer` 表示别名；或者恢复 Go 的写法——`type Age integer` 无等号是新类型，`type Num = integer` 有等号是别名。现有仓库里的 `type X = Y` 数量不少，但迁移是机械的。

### 内建类型的名字：大多好读，只有复数类型会绊人

X 给内建类型换了一批更接近自然语言的名字：`integer`、`boolean`、`character`、`float`、`unit`、`Channel<T>`。其中 `character` 对应 Go 的 `rune`，对新手友好得多；`unit` 让“没有返回值”也能写出来；`boolean` 比 `bool` 多几个字母，却少了缩写解码。

麻烦出在复数类型上。X 按每个分量的位宽给它们命名，于是：

| X 的写法 | 实际对应 Go 的类型 |
|---|---|
| `complex32` | `complex64` |
| `complex64` | `complex128` |

也就是说，X 的 `complex64` 实际是 128 位复数，而 Go 的 `complex64` 在 X 里叫 `complex32`。两套命名各自都说得通（X 说分量，Go 说总宽度），放在一起却极易读错。实测 t19 中 `let z: complex64 = nil` 报的是 `cannot use nil as complex128 value`——用户看到报错里的 `complex128`，大概要先愣一下才反应过来。

另外，这些内建名字是在解析阶段按字符串直接替换的（`parser.x:3765-3773`）：`integer` 变 `int`，`boolean` 变 `bool`，`complex64` 变 `complex128`。如果用户或旧代码定义了一个叫 `integer` 的类型，引用时仍然会被强行改写成 `int`。这属于保留名冲突。建议至少把 `complex64` 的名字与含义对齐（或加别名与错误提示），并让用户定义的同名类型得到明确的“这是保留名”报错，而不是悄悄失效。

### 一个竖线，两种身份

在 `when` 的模式位置，`|` 用来分隔多个模式；在表达式里，`|` 是按位或。同一个符号，身份取决于它站在哪里。实测 t22 中，模式 `1 | 2 | 3 => ...` 正常表示三个值；如果要在模式里写按位或表达式，就必须加括号 `(1 | 2)`，否则裸 `|` 会被当作模式分隔符。

建议值模式统一鼓励用逗号分隔（`,` 在表达式里不是按位运算符，歧义更少），类型联合里继续保留 `|`（`integer | float | string` 本身就是“或”的意思）。如果读者在值模式里写了裸 `|`，错误信息可以直说“这是模式分隔符；按位或请加括号，多个模式请用逗号”。

### 复合类型站在表达式前，需要穿件括号外套

`[T]`、`[T; N]`、`{K: V}` 这几个复合类型写起来比 Go 直观（元素在前、长度在后；map 用花括号）。但当它们作为表达式的前缀去调用静态方法或构造字面量时，必须加括号：

```x
let m = ({string: integer})::with_capacity(2)   // 正确
let q = {string: integer} {"x": 9}              // 语法错误
let r = ({string: integer}) {"x": 9}            // 正确
```

原因是表达式位置的 `{` 和 `[` 会优先被当成 map 字面量和切片字面量（`parse_atom`，`parser.x:5374-5376`）。读者看到 `{K: V}::` 时，很难第一反应想到“这是类型，不是 map”。建议在表达式前缀位置对 `{...}::`、`[...]::`、`{...} {`、`[...] {` 做一次 lookahead，认出类型；或者提供更自然的构造写法（比如 `new {string: integer}()`）；至少要让错误信息直接提示“把类型括起来”。

### 运算符优先级：更符合数学，但和 Go 不一样

X 有九级二元优先级，比 Go 的五级更细：

```text
or < and < 比较 < | < ^ < & < << >> < + - < * / %
```

（越往右绑定越紧。）也就是说，`+` 比 `<<` 紧，`&`、`^`、`|` 各自分层；Go 则把 `* / % << >> & &^` 放在同一级，把 `+ - | ^` 放在同一级。实测结果如下（t51、t52）：

| 表达式 | X 的结果 | Go 的结果 |
|---|---:|---:|
| `1 + 2 << 3` | 24 | 17 |
| `1 << 2 + 3` | 32 | 7 |
| `1 \| 2 ^ 3` | 1 | 0 |
| `6 & 3 == 3` | false | false |

X 的分层和 C、Rust、Python 的数学直觉一致，客观上更符合“先乘除后加减、位运算有自己层级”的阅读习惯；`&` 高于 `==` 也避开了 C 语言里著名的优先级坑。问题在于它是与 Go 的静默差异：一段从 Go 机械翻译过来的表达式，可能编译通过，值却变了。

外部资料对此没有给出“哪一种更好”的定论：Effective Go 认为 Go 的优先级“更短、更清晰”，让 `x<<8 + y<<16` 看起来就像它该有的意思；但那个例子在 X 里的结合方式并不一样。与其争论哪种更好，不如让规则显式可见：在语言规范里给出完整优先级表；让 `x vet` 对混合 `+`/`<<` 或 `&`/`^`/`|` 的无括号表达式给出风格警告；翻译器翻译 Go 代码时逐表达式检查括号；在迁移指南最显眼的位置列出这些差异。

### 模块路径里的点，和包名的 `::`

`module unicode.utf8` 会被当成 import path `unicode/utf8`、包名 `utf8`；`import unicode.utf8` 同理。带引号的路径 `import "golang.org/x/sync/semaphore"` 则原样保留斜杠。别名写法也很灵活：`import bufio as .`、`import bytes as bytes_pkg`、`import unsafe as _`。

陷阱在于，无引号路径里的每一个点都会被当作目录分隔符。模块实验里，`import example.com.ex.lib` 被 `x list -f '{{.Imports}}' .` 显示成了 `example/com/ex/lib`，构建随之失败；加上引号写成 `import "example.com/ex/lib"` 就正常了。建议在规范里写清“无引号点路径表示包路径分段；含域名或斜杠时请加引号”，并让解析器在导入路径的某一段本身含点（像是域名）时提示 `quote the import path: "example.com/..."`；也可以考虑直接支持无引号斜杠路径。

另一个新手常撞的墙是包名后的限定符：包和类型用 `::`，值成员才用 `.`。实测 `strings.length("abc")` 报的是 `undefined: strings.length`（t37），只字未提 `::`。这类错误完全可以在信息里补一句“包用 `::` 限定，例如 `strings::length(...)`”。

### `mutable`：写起来像承诺，检查时只兑现了一半

`let` 的不可变在重绑定这一层是真实生效的。实测 t8 给不可变变量重新赋值，会得到一条很好的错误：`cannot assign to immutable variable x (declare with 'let mutable')`——它既说了问题，也说了怎么改。`let mutable` 则允许重新赋值。

但再往下一层，检查就停了。实测 t31 到 t34 显示：`function bump(x: integer)` 里可以写 `x += 1`，尽管参数没有标 `mutable`；没有 `mutable` 的接收者 `(c: &Counter)` 可以直接改字段；一个不可变的 `let c = Counter{}` 仍然能执行 `c.n = 5`，也能调用会改状态的指针方法 `c.inc()`。实现上，解析器确实把 `mutable` 记在了 AST 的 `Name` 上，但 `types2` 只在局部 `let` 的 `decl.x:598` 读过它；参数和接收者上的 `mutable` 标记从未被检查。不可变检查（`assignments.x:193-196`）只看“变量标识符整体被重新赋值”。

于是，`mutable` 在参数和接收者上目前接近一种注释；`let` 的不可变也只是浅层保证。读者很容易高估 `mutable` 和 `let` 的约束力——看到一个没标 `mutable` 的参数，会以为它不会被改，实际上它可以被改。这比不写 `mutable` 更容易误导。

有两个方向，必须选一个：要么在 `types2` 里把语义真正落实——非 `mutable` 参数不可赋值，非 `mutable` 接收者不可调用写方法或取可变引用，并把规则写进文档；要么诚实地把它降级为“仅表示绑定可重赋值”的意图标注，考虑去掉参数和接收者上的 `mutable` 关键字，避免伪装。语料里 `let mutable` 出现在 114,609 行，篇幅不小；如果觉得太长，可以考虑 `let mut` 或 `var` 这类简洁写法来减少噪声，但要注意它与解构绑定的组合。无论选哪条路，都不能让标注只是装饰。

### `concurrently`：单句并发块的坑

`concurrently { ... }` 把 Go 的 `go` 和闭包语法收进一个清晰的块。但单语句写法有一个坑：`concurrently { ch.send(42) }` 会失败（t28a），报 `ch.send undefined (type chan int has no field or method send)`；而 `concurrently { let v = 40 + 2; ch.send(v) }` 和 `concurrently { function() { ch.send(42) }() }` 都正常（t28b、t28c）。

原因是解析器对单调用表达式的块走了特殊路径，直接生成 `GO` 调用节点（`parser.x:4276-4288`），而 `types2` 里把 `.send` 改写成通道发送的检查只处理普通表达式语句，没有覆盖 `GO` 调用（`builtins.x:1067-1068`）。语料里 2,210 行含 `concurrently`，其中约 1,505 行仍是翻译器生成的 `concurrently { function() { ... }() }` 闭包包裹形式。单句 `.send` 修好之后，这些行都可以简化为 `concurrently { ... }`，读起来会轻很多。

### `if let`：一个不该存在的崩溃

`if let v = m["a"] { ... }` 看起来像 Swift、Kotlin 里的可选绑定，语法器也确实接受它。但一旦走到这里，编译器就会直接 panic：

```text
panic: interface conversion: *syntax.DeclStmt is not syntax.SimpleStmt
```

位置在 `parser.x:4468-4469`：`assert_as<SimpleStmt>(p.parse_let_stmt())` 期望 `parse_let_stmt()` 返回一个简单语句，但非元组形式返回的是 `DeclStmt`，类型断言失败。要么把它实现成一个真正的可选绑定（这需要明确绑定模式和失败语义），要么删掉这个分支，给出“X 暂不支持 `if let`”的清晰错误。最不应该保留的，就是一个语法上存在、一用就让编译器崩溃的半成品。

### `iota`：不报错的错误

Go 的 `iota` 是常量声明组里的序号：在每个 `const` 声明组内从 0 开始，配合 `const ( ... )` 分组可以写出连续的常量。X 删掉了 `const ( ... )` 分组语法，每条 `const` 都是单独声明的（`parse_const_decl`，`parser.x:3551-3571` 生成 `group: nil` 的 `ConstDecl`）；而类型检查器在 `group == nil` 时，对每一条 `const` 都把序号起点重置为当前项（`resolver.x:282-288`）。结果就是：

```x
const a = iota
const b = iota
// 实测打印：0 0
```

`iota` 在 Go 里是合法的预声明标识符，在 X 里也能写，却永远等于 0。这是一个静默错误：不报错，只是值不对。要么实现 `const (...)` 分组并正确推进 `iota`，要么在 `.x` 文件里明确禁止 `iota`，报“iota 在 X 中不受支持，请显式声明常量”。让一个已知会出错的词继续存在，是最坏的选择。

### 还需要顺手收拾的小地方

可见性关键字有两套：顶层只能用 `export`，结构体字段可以用 `export` 或 `public`，接口方法可以用 `private`；字段默认私有，接口方法默认公开。同一件事有两种说法，读者需要记一份例外表。建议全语言统一用 `export`，去掉 `public` 别名，并把“字段默认私有、接口方法默认公开”的规则写进规范。

切片表达式上还有两个隐藏的“魔法方法”：`s[a..b].clip()` 和 `.with_max_capacity(n)` 会被解析器直接改写成完整的切片表达式（`parser.x:5199-5218`）。这属于语法里的暗门，至少应该写进文档。`defer` 接受任意表达式而不是只接受调用，由类型检查兜底；`if`、`while`、`for`、`when` 的头部表达式会临时禁止把 `{` 认作复合字面量，所以条件里的复合字面量需要加括号（和 Go 类似）。这些都在可接受的范围内，但最好在语言规范里各有交代。

## 当代码写错时，编译器会不会说人话

可读性不只发生在正确的代码里。写错的那一刻，错误信息就是读者唯一能抓住的东西。X 在这一环上，有很好的范例，也有几处会让人更困惑的地方。

### 报错里的“幽灵 token”

X 的词法器是一个长期存活的结构体，`lit` 字段只在标识符、字面量、关键字分支里写入；遇到运算符和标点时没有清空（`XScanner.next()`，`scanner.x:1292-1597`）。每个 token 又原样拷贝了这个 `lit`。于是解析器在 `syntax_error`（`parser.x:2916-2924`）里拼 `(got <token> <lit>)` 时，会把上一个词的字面量带出来。实测 t2、t39、t45 里的报错长这样：

```text
for i in 0..3             →  expected { (got .. "0")
let b = 1; ^a             →  expected expression (got operator "b")
{string: integer} {"x":9} →  expected semicolon or newline (got { "integer")
```

`..` 后面跟着 `"0"`，一个运算符后面跟着上一行的 `"b"`，看起来就像编译器在胡乱说话。修复只需要在 `next()` 开头清空 `s.lit = ""`，并让 `syntax_error` 在没有字面量时只打印 token 名。这是一处小改动，却能消掉一大类“看不懂的报错”。

### 用户写的是 X，报错却说着 Go

把 `m.remove("a")` 当作值使用，报错是 `delete(m, "a") (no value) used as value`（t44）。用户写的是 X 的 `remove`，听到的却是 Go 的 `delete`。类似地，`i++` 会得到 `println(i) (no value) used as value`（t38）——用户明明在写自增，却被忽悠去看 `println`。脱糖是编译器内部的事，错误信息应该用 X 的表层名字来叙述；用户不需要知道 `.remove` 底层调用了 `delete`。

### 被删掉的 Go 语法，没有路标

从 Go 迁到 X，最先撞上的往往不是复杂语法，而是那些已经不在 X 里的 Go 写法：`x := 1` 报 `expected semicolon or newline (got : "x")`（t38c），`a &^ 1` 报 `expected expression (got operator "a")`（t38b，还带着上一行的陈旧字面量），`strings.length("abc")` 报 `undefined: strings.length`（t37）。这些错误都准确地停在问题处，却没有告诉用户“在 X 里该写什么”。

可以在 `syntax_error`、`parse_atom`、`parse_stmt` 的兜底分支里放一张 Go 到 X 的迁移提示表，命中时附在错误后面：

| 用户写了 | 建议的提示 |
|---|---|
| `:=` | 用 `let x = ...` 或 `let mutable x = ...` |
| `++` / `--` | 用 `x += 1` / `x -= 1` |
| `&^` | 用 `a & ~b` |
| `func` / `package` | 用 `function` / `module` |
| `switch` / `case` / `default` | 用 `when`、`=>`、`_` |
| `go` / `select` / `chan` / `<-` | 用 `concurrently` / `wait race` / `Channel<T>` / `.send` / `.receive` |
| 包名后用 `.` | 包用 `::` 限定，例如 `strings::length(...)` |
| `{K: V}::...` | 给类型加上括号：`({K: V})::...` |

### 一个错误不要变成一串错误

一条折行触发自动分号，往往不止报一条错。`when x is\n {` 实测会报出五条错误（t3）：第一条说这里期望 `{`，后面四条是解析器向前挣扎时碰到的连带错误。对读者来说，真正有用的信息只有第一条。可以让 `syntax_error` 对自动分号触发的错误给出 `newline not allowed here` 这样的明确说明，并同步整行到下一行；同时减少“同一行连续报错”，让主错误单独站在最前面。

### X 已经有会说话的报错

也不是所有报错都需要重写。前面提过的 `cannot assign to immutable variable x (declare with 'let mutable')` 就是一个很好的例子：它指出问题（给不可变变量赋值），说明修复方法（用 `let mutable` 声明）。如果每个高频错误都能做到“一句主错误 + 一行代码片段 + 一条可操作提示”，X 的诊断可读性会提升一大截。

### 外面的研究怎么说

这并不是主观偏好。Barik 等人（FSE 2018）分析开发者如何理解编译错误，发现开发者偏好有完整论证的错误信息，但只要信息给出可执行的解决线索，即使论证并不完整，他们也愿意接受。此前的眼动研究也显示，读错误信息消耗的注意力与读源码相差不大，能否读懂它直接影响任务能否做对。2020 年一项七百多人参与的随机对照实验则表明，更易读、简短、带解决提示的错误文案，能显著缩短新手调试的时间。Elm 编译器和 C++ 提案 P2429R0 总结的实践很一致：用平实的语言写给人类看，把信息放在出错代码附近，给出具体示例，给出修复建议。

把上面这几类诊断问题放到这些研究里看，每一条都命中：陈旧 `lit` 是“不准确的证据”；脱糖泄漏是“用错误的词汇解释问题”；没有迁移提示是“只指出失败，不给出路”；连锁错误是“冗余信息稀释主错误”。这些都可以通过工程手段解决。

## 外面的世界怎么说

X 不是凭空设计语法。把它的选择放回语言设计与人机交互的研究里，可以看到哪些直觉有实证支持，哪些是别人已经踩过的坑，以及下一步可以借什么经验。

### 关键字更接近自然语言，但只换词还不够

Stefik 与 Siebert 在 2013 年的 ACM TOCE 论文里做了一组实证研究，比较不同语法对新手学习与编程准确率的影响。一个引人注意的结论是：采用传统 C 风格语法的语言，新手表现并不比一个关键字随机生成的安慰剂语言更好；真正拉开差距的，是偏离 C 风格、词法更接近自然语言的语言。更直觉的词和符号，确实能帮助人更快学会语法。2023 年的一项复制研究复现了主要的直觉性排序，同时提醒：母语非英语但英语能力尚可的受访者受影响不大；单纯把关键字换成另一些词，效果有限，语法结构与一致性才是关键。

社区讨论也给出了另一面的观察。在 Language Design 和 Rust 社区的讨论里，支持关键字的人说它接近自然语言、对新手和屏幕阅读器友好、不需要按组合键；反对的人担心关键字和普通标识符字形相近，扫读时容易滑过去（`foo and not bar and baz is qux` 不如 `foo && !bar && baz == qux` 那样一眼分出运算符与操作数），而且 C++ 虽然提供了 `and`/`or`/`not` 替代记号，真正用的人却很少。

对 X 来说，这意味着两件事。一方面，`and`/`or`/`not`、`when`、`let`、`export` 这些选择方向是对的，`export` 尤其比“首字母大写即导出”更容易猜对。另一方面，关键字化不会自动修好一致性、隐式规则和诊断问题；`as` 承担三种角色、`is` 承担两种角色，都属于“角色过载”；关键字密集的表达式也更依赖语法高亮。好的语法设计不是把符号全换成词，而是让每个词只做一件事，让读者不用猜。

### 认知维度：好记法会把重要信息露出来

Green 与 Petre 在 1996 年提出的“认知维度”框架，常被用来分析软件记法是否好用。与 X 相关的几个维度是：

- **隐藏依赖**：某个实体会影响别处，但使用它的地方看不出来。`when` 分支是值模式还是类型模式，居然取决于别处有没有字面量、常量是不是 `CamelCase`；`mutable` 标记和真实可变性不一致；`{K: V}::...` 非得加括号才能解析——这些都是隐藏依赖。
- **一致性**：相似的意思是否用相似的形式表达。`..` 在切片里等同于 `..<`、在 `for` 里却非法；`type` 造新类型、`alias` 才是别名；`export`/`public`/`private` 的默认值各不相同；标签有三套写法——这些都在消耗一致性。
- **角色表达力**：读者能不能一眼看出每个成分的用途。这是 X 的强项：`export`、`::`、`->`、`when ... =>`、`.send`/`.receive`、`function (r: &T).m()` 都很清楚；弱项是 `'label` 与 `'a'` 同前缀、`as` 多义。
- **冗长**：表达一个意思要多少符号。`let mutable`（114,609 行）和 `::`（246,812 行）带来一些冗余感；但它们换来了明确的角色，算是可接受的取舍。
- **易错性**：记法本身是否诱发粗心错误。改个常量大小写、加个字面量分支就改变 `when` 的含义；自然折行报错；`..`/`..<` 容易误读；`|` 既像按位或又像模式分隔。
- **高心智负担**：需要打草稿或反复翻查才能跟踪。连锁错误、陈旧 `lit`、没有格式化器时读者要自行对齐缩进，都属于此类。
- **二次记法**：排版、缩进、命名等超出形式语义的线索。格式化器缺位，团队就没法统一二次记法。

这个框架最有启发的一句话是：每种记法在照亮某些信息的同时，也会遮住另一些信息；设计工作的一部分，就是把被遮住的信息重新露出来。X 已经用 `export` 和 `::` 把可见性和命名空间露了出来；接下来该露出来的是 `when` 的类型模式、变量可变性和范围端点。把它们写出来，读者就不用从命名风格里找线索了。

### 半开区间和两个点：Dijkstra 的答案

Dijkstra 在 EWD 831 里比较了四种表示区间的方式：`2 ≤ i < 13`、`1 < i ≤ 12`、`2 ≤ i ≤ 12`、`1 < i < 13`。他的结论是半开区间 `[a, b)` 最好：上界减下界正好是区间长度；相邻区间的上界等于下一区间的下界，不用加一减一；从最小的自然数开始时，下界取包含不会落入非自然数，序列为空时，上界取不包含也不会出现非自然的上界。配合从 0 开始的下标，就得到干净的 `0 ≤ i < N`。

Rust 的 RFC 3550 沿着这个思路定义了 `a..b`（半开）、`a..=b`（闭区间）、`a..`（开放上界）。Rust 社区内部也有争论：用点的多少区分开闭是否好记、关于 `..=` 是否容易看漏，Kotlin 的 `0..10` 是闭区间又让跨语言的读者困惑。但无论如何，主流语言都把“包含不包含右端”写成了看得见的记号。X 目前让 `..` 在切片里等于 `..<`，在 `for` 里干脆不接受，恰好是两头不讨好。把 `..<` 定为半开、`..=` 定为闭区间，`..` 只留给开放尾部，是最贴近读者直觉的选择；如果越界，还可以像 Rust 那样在错误里提示“要不要改用闭区间”。

### 分号该由谁决定：Go 的简单规则与 JavaScript 的教训

Go 的分号规则只有一个动作：看换行前的最后一个 token。是标识符、字面量、`break`/`continue`/`fallthrough`/`return`、`++`/`--`，或者 `)`、`]`、`}`，就插入分号。规则不依赖下一行，也不依赖解析进度，所以扫描器就能完成，读者也能一眼判断分号会在哪里出现。《Under the hood of Go》第 15 章解释过这种设计的好处：简单、局部、可预测。

JavaScript 的自动分号插入则是一个著名的反面教材。ESLint 的 `semi` 规则文档和 Armin Ronacher 的分析都讨论过它的复杂之处：`return` 后换行会在 `return` 处插入分号，下一行以 `(`、`[`、`+`、`-` 开头又可能被当作续行，规则复杂到需要 linter 的 `no-unexpected-multiline` 这样的规则来兜底。X 虽然不打算学 JavaScript，但它把中缀词和引导词放进插入集合，实际上同样让读者难以预测分号的位置。恢复成 Go 那种“只有语句结尾才触发”的集合，规则就重新变得可预测了。

### gofmt：格式不是小事

Go 博客介绍 gofmt 时说，统一的格式让代码更容易写（不必操心排版）、更容易读（不用在脑中把别人的格式转换成自己熟悉的样式）、更容易维护（机械修改不会产生无关的格式 diff）、也没有争议（不必再争空格和花括号放在哪里）。Effective Go 干脆建议：如果 gofmt 的输出看起来不对，就重新组织程序，而不是绕过它。Rob Pike 在 2015 年的演讲里说，gofmt 只有一个风格、没有开关，大意是“gofmt 的风格不是任何人的最爱，却是所有人的共同最爱”。

X 的 `xfmt` 目前对 `.x` 文件直接报错 `expected 'package', found module`（t10），因为 `src/x/parser`、`src/x/printer`、`src/x/format` 和 `cmd/xfmt` 都还是 Go 语法实现。这不只是少了一个工具：没有统一的格式化器，缩进和换行就没法达成一致；更糟的是，前面那条折行敏感的自动分号规则会让作者不敢按可读性需要换行。格式化器应当和 `.x` 语法一起重写，并且延续 Go 的经验——少选项、强默认，不要做成选项爆炸的配置中心。2022 年关于格式元素对程序理解影响的系统综述也表明，格式不是表面功夫，而是读者理解程序的一部分。

### 可变性与命名：来自 Rust、Swift 和一堆互相矛盾的实验

Rust 的 `let` 默认不可变，`let mut` 才可重新赋值。《Rust 程序设计语言》说，加上 `mut` 不仅是语法要求，也在向未来的读者传达意图：这部分代码会修改这个变量的值。Rust 社区的讨论里有人把 `mut` 形容为“给自己的备注”，它让 `unused_mut` 成为最有价值的 lint 之一；也有人指出 `mut` 是模式的一部分，`let (mut a, b) = ...` 这样可以组合，所以不能简单用 `var` 别名替换。Wing 语言甚至有意让可变声明多打几个字（`let var` 而不是 `var`），制造一种“良性的认知摩擦”，避免代码库里到处默认可变。反面观点也有：Mojo 的一个提案认为具名的 `let` 对 Python 背景的用户是额外概念负担，主张只保留 `var`，把不可变放到借用和引用参数上。

X 选择了 `let` / `let mutable`，符合“不可变默认、可变显式”的方向。`let mutable` 在语料里很多（114,609 行），读起来略长，但这属于可接受的认知摩擦。真正的问题是 `mutable` 的语义半途而废：Rust 的不可变是强制的，而 X 只检查变量重新绑定，字段修改、指针间接修改、参数和接收者上的 `mutable` 都没约束。**不完整的不可变标记比没有标记更危险**，因为读者会高估它的保证。

命名方面，Rust API Guidelines 和 PEP 8 都建议：类型用 `UpperCamelCase`（Rust）或 `CapWords`（Python），函数、变量、字段用 `snake_case`；Rust 的常量用 `SCREAMING_SNAKE_CASE`，Python 用 `UPPER_CASE_WITH_UNDERSCORES`；Rust 的构造器用 `new` 或 `with_more_details`。X 的 PascalCase 类型加 snake_case 值、以及 `T::new`、`T::with_capacity` 等命名，与这些指南高度一致。但大小写与可读性的实验结论并不统一：Binkley 等人的研究发现 camelCase 提高准确率；Sharif 与 Maletic 的眼动研究发现两种风格准确率无差异，但习惯下划线的被试识别更快；2022 年的格式化综述指出多项结果存在分歧；Hofmeister 等人的研究则表明完整、较长的标识符比短缩写在缺陷发现上快约 19%。这些结果共同指向一个结论：大小写和命名是风格与习惯问题，可以作为约定，但**绝不能让语义依赖大小写**。X 用 `export` 取代“首字母大写即导出”因此是正确方向；反过来，`when` 把类型与值的判定绑在 `CamelCase` 上，是双重倒退——既违背了“命名只管可读性”的新原则，又把一条实证上并不稳定的风格约定升级成了语法规则。

### 别的语言怎么表示“这是类型”

所有主流语言在模式匹配里，都用显式记号区分值与类型：

| 语言 | 类型分支的写法 |
|---|---|
| Go | `switch v := i.(type) { case T: ... }`，`.(type)` 是明确入口 |
| Swift | `case is DIPSwitchCell:`、`case let led as LEDCell:`，`is`/`as` 是模式的一部分 |
| Kotlin | `when (data) { is Int -> ... }`，`is` 标明类型条件 |
| Rust | `match` 模式配合 `if let PAT = EXPR`；`let PAT = EXPR else { ... }` |

没有一种语言需要读者根据常量是否大写、有没有字面量分支来推断。X 是其中的异类。`when v is type { ... }` 这种写法不需要发明复杂的新语法，就能把 X 拉回显式阵营；Swift 的 `is integer` 只测试不绑定的形式，也可以作为无绑定类型分支的备选写法。

### `if let` 和 `iota`：成熟语法要有明确规则

Rust Reference 给出的 `if let` 语法是 `if let <Pattern> = <Scrutinee> { ... }`，语义等价于单臂 `match`（RFC 160 引入，部分参考了 Swift 的先例）；RFC 3137 又补上了 `let PATTERN = EXPRESSION else { ... }`，失败分支必须发散。这说明可选绑定完全可以被清晰地规格化。X 的语法器已经能接受 `if let`，却在类型断言处崩溃，属于“承诺了却没有实现”。要么照 Rust 的参考语法做完整，要么明确拒绝，不能保留半成品。

`iota` 的规则同样来自 Go 规范：它是 `const` 声明组里的序号，从 0 开始，在每次新的 `const` 组出现时重置；配合括号分组可以写出连续常量。X 删掉了分组语法，却留下了 `iota`，让它永远等于 0。语言规范里写清“不支持分组就禁用 `iota`”，或者把分组实现出来，都是明确的做法；让一个词表面可用、实际恒为错误值，是最不可读的状态。

### 优先级：短一点好，还是数学一点好

Effective Go 解释说，Go 的运算符优先级层级短而清晰，所以 `x<<8 + y<<16` 看起来就是它该有的意思，不需要像 C 和 Java 那样加很多括号。这个例子在 X 里恰好会得到不同的解析：X 的 `+` 比 `<<` 紧，表达式会变成 `x << (8 + y) << 16`。从数学和 C、Rust、Python 读者的直觉看，X 的分层更自然；从 Go 迁移者的角度看，它则是一个静默的变化。外部证据不足以判定哪种更好，但足以支持一个要求：优先级必须显式可见。完整的表、`x vet` 的括号提示、翻译器的测试，都是把“规则”从读者脑中的记忆变为工具能看见的东西。

## 从哪里改起

把上面的观察落到行动，顺序比清单更重要。先修“信任”和“地基”，再统一细节，最后做打磨。

### 第一优先：让读者重新相信自己的眼睛

**把 `when` 的类型模式写出来。** 增加 `when v is type { ... }`，让类型分支一眼可辨；删掉解析器里的命名/字面量/首分支启发式，以及 `types2` 的二次猜测；旧的类型绑定写法保留一个版本的迁移告警。收益是直接的：读者不再需要知道 `Red` 是不是 `PascalCase`，增加或删掉一个数字分支也不会改变语义。这个改动同时会让 `as` 的角色变清楚——在 `is type` 块里是绑定，在别处是转换。

**精简自动分号集合。** 只保留真正能结束语句的 token：标识符、字面量、`return`、`break`、`continue`、`true`、`false`、`nil`、`)`、`]`、`}`、`...` 和标签字面量。把 `alias`、`as`、`in`、`is`、`type`、`public`、`private`、`jump`、`label`、`wait`、`race` 从触发集合中移除。`expect_semi` 已经有换行边界的兜底，不需要额外机制。补一组折行测试，确保 `type\n Foo = ...`、`for x in\n xs`、`when x is\n {` 都能正常解析。

**统一范围写法。** `..<` 表示半开，新增 `..=` 表示闭区间；`..` 只保留在开放切片尾部（`a[lo..]`、`a[..]`），有界的 `a[lo..hi]` 禁止，并在错误里提示改用 `..<` 或 `..=`；`for` 同时支持 `..<` 和 `..=`。这样三种写法各有唯一含义，读者不用再背场景。

```x
for i in 0..<n { }     // 半开
for i in 0..=n { }     // 闭区间
a[lo..<hi]             // 半开切片
a[lo..]                // 开放尾部
```

**给 `type` / `alias` 一条不反直觉的出路。** 短期内，在类型不匹配错误里加提示，告诉用户“`type Age = integer` 声明的是新类型，若要别名请用 `alias`”；长期可以把写法改成 `newtype Age = integer`，或恢复 `type Age integer`（新类型）/ `type Num = integer`（别名）的传统。同时把 `complex64` 的命名与精度对齐，或至少在文档和报错里解释清楚 X 与 Go 的差别。

**给 `.x` 一个格式化器。** 短期让 `xfmt` 识别 `.x` 后缀，扩展 `syntax` 包里的打印器，支持 X 的导出标记、可变性、`when`、`Channel<T>`、`AssertExpr` 和所有新关键字；中期让 `x fmt`、`x doc`、`x vet` 的语法前端也切到 `.x` 路径，或明确声明它们只支持旧语法。格式化器要坚持 gofmt 的“少选项、强默认”：它的价值不在于审美，而在于让所有代码看起来一样，让读者不必在脑内转换格式，让 diff 只包含语义改动。

**把诊断当产品来做。** 在 `XScanner.next()` 开头清空 `lit`，让错误信息只显示真实的 token；在解析器和类型检查器的兜底分支加入 Go 到 X 的迁移提示；错误信息优先使用 X 的表层名字（`remove` 而不是脱糖后的 `delete`）；对自动分号触发的错误给出 `newline not allowed here` 并同步到下一行，避免连锁报错。可以先做一小批高频错误（`:=`、`++`、`&^`、包名 `.`、`{K: V}::`、缺括号的类型），每一条都配上“问题 + 怎么改”的短句。

### 第二优先：把不一致收拢

**`if let`。** 要么按照可选绑定的语义完整实现，要么删除这个分支，报一个清楚的语法错误。绝不能让编译器 panic。

**`concurrently` 的单语句路径。** 修复 `concurrently { ch.send(v) }` 的脱糖；顺手把语料中约 1,505 处 `concurrently { function() { ... }() }` 改成块形式。单句并发块应当是最常用的写法。

**`mutable` 的语义。** 要么在 `types2` 落实参数、接收者、字段和引用的可变性检查，要么在文档里诚实说明“仅检查 `let` 绑定的重新赋值”，并考虑去掉参数和接收者上的 `mutable`（避免它看起来像保证）。若要减少 `let mutable` 的篇幅，可以再讨论 `let mut` 或 `var` 的别名。

**复合类型前缀。** 允许 `[T]::new()`、`{K: V}::with_capacity(n)`、`{K: V} { ... }` 不加括号；或者至少给出准确的提示“把类型括起来”。不要让用户对着 `expected semicolon or newline (got { "integer")` 猜半天。

**`|` 模式。** 值模式鼓励用逗号分隔；在值模式里遇到裸 `|` 时，报错并提示“按位或请加括号”或“多模式请用逗号”；类型联合里的 `|` 保留。

**可见性。** 统一用 `export`，移除 `public` 别名；把“字段默认私有、接口方法默认公开、`private` 只在字段/接口方法上使用”的规则写清。若接口方法默认公开是出于契约考虑，就把这条例外留在规范里，而不是让读者自己发现。

**导入路径。** 在文档里说明无引号点路径与带引号路径的区别；解析器遇到形如域名段后还有点的情况时，提示“给导入路径加引号”。也可以考虑支持无引号斜杠路径，减少这层记忆负担。

**命名规范。** 一旦 `when` 不再依赖大小写，就可以明确地告诉用户：类型用 `PascalCase`，函数/变量/字段用 `snake_case`，常量两种都可以。它们只是风格，不再影响语义。

### 第三优先：打磨与治理

**标签。** 统一为 `label name:` 加 `break name`、`continue name`、`jump name`，移除 `'label` 形式，把单引号留给字符字面量。若保留旧写法，至少让四个关键字对引号的要求一致，并让错误信息说明缺了什么。

**`iota`。** 要么实现 `const (...)` 分组，要么在 X 文件中禁止 `iota` 并报错。不要让 `iota` 静默等于 0。

**测试、规范与版本。** 给 `XScanner` 和 `XParser` 增加单元测试：token 表、nlsemi、错误文案、`when` 的显式模式、范围、括号类型、导入点路径、`concurrently` 单语句，都该有固定用例。修复并启用 `parser_test.x` 里被 `t.skip` 掉的标准库全量解析测试（当前它还引用不存在的 `library` 目录）。把语言规范写进 `doc/initial/2-language.md`：词法、语法、与 Go 的语义差异各占一章，本文的正文与附录可以直接作为整理起点。顺便统一版本号（`VERSION` 的 x0.0.4 与 README、源码头、二进制里的 x0.0.3）。

**小项。** 让 `/*x:...*/` 块注释也能识别指令；把 `out` 提升为关键字，或把通道方向改成 `Channel<send T>`、`Channel<recv T>`，消除与类型名 `out` 的潜在冲突；给 `unit`、`integer` 等内建保留名一个明确的保留名冲突报错；把 `.clip()`、`.with_max_capacity()` 写进文档。都是小修，但会让语言边界更干净。

### 一份写给 X 程序员的风格约定（草案）

1. **命名**：类型、接口、约束用 `PascalCase`；函数、变量、字段用 `snake_case`；常量可用 `PascalCase`——等 `when` 显式化后，大小写不再影响语法。
2. **可见性**：对外一律写 `export`；结构体字段默认私有，接口方法默认公开（把例外写进团队约定）。
3. **可变性**：默认用 `let`；需要重新赋值才写 `let mutable`；在语义尚未落实前，不要给函数参数加 `mutable`，除非只是把它当意图说明。
4. **`when`**：值分支用逗号分隔；类型分支写 `T as v`；保留 `_` 默认分支，并写清它的行为。
5. **循环**：集合用 `for x in xs` / `for (i, x) in xs`；计数用 `for i in 0..<n`；条件用 `while`；无限循环用 `loop`。
6. **范围**：一律用 `..<` 表示半开；需要闭区间时写 `..=`（待实现）或 `a..<b + 1`；切片尾部写 `a[lo..]`；不写有界的 `a[lo..hi]`。
7. **命名空间**：包和类型用 `::`，值和方法用 `.`；容器操作尽量使用方法形式（`.length()`、`.appending()`、`.receive()`）。
8. **并发**：`Channel<T>` 加 `.send` / `.receive`；并发块用 `concurrently { ... }`；多路等待用 `wait race`。
9. **错误处理**：用 `try_as<T>(err)` 提取类型；只在确定时用 `assert_as<T>`；错误作为 `-> (T, Error)` 的返回值。
10. **精确**：混合 `+`/`<<`、`&`/`^`/`|` 时加括号，尤其是从 Go 翻译过来的表达式。

## 结语

X 已经让代码读起来更像人话。它最好的那些设计——`export`、`::`、方法化内建、统一的 `when` 和 `for ... in`、干净的并发语法——都在做同一件事：把读者需要的信息放到读者看得见的地方。它还缺的，也是同一件事：`when` 的类型模式还藏在对常量的命名猜测里，`..` 的含义还藏在切片与循环的区别里，`mutable` 的承诺还没有兑现，错误信息还在说一些用户没写过的词。

让 X 的可读性再上一个台阶，不需要更多漂亮的语法糖。真正需要的是把隐式规则变成看得见的承诺，再把格式化器、语言规范和测试这些基础设施补齐。那样，读者看到一行 X 代码时，不必再猜编译器怎么想——这应当是一门以“容易读”为第一目标的语言，最基本的体面。

## 附：证据、复现与来源

### 自己验证

全部实测用 `bin/x.exe run <file>.x`（或 `x build .`）完成，复现文件在 `_scratch/tmp-xtest/`。下面是最关键的一批结果：

| 编号 | 场景 | 实际结果 |
|---|---|---|
| t1 | `let x = 1 as` 后换行写 `integer` | `syntax error: expected type (got ; "newline")` |
| t2 | `for i in 0..3` | `syntax error: expected { (got .. "0")` |
| t3 | `when x is` 后换行写 `{` | `expected { (got ; "newline")`，并连带 4 条错误 |
| t4 | `when c is { Red => ..., _ => ... }`（PascalCase 常量） | `c (variable of int type Color) is not an interface`；`Red (constant) is not a type` |
| t5 | 同样的写法改用小写常量 `red`/`green` | 正常输出 `red` |
| t6 | `a[1..3]` 与 `a[1..<3]`；`a[2..]`；`a[..<2]` | 前两者长度相同（2）；后两者长度 3 / 2 |
| t7 | 在 `Red` 常量分支旁加一个 `2 =>` 分支 | 正常输出 `red` |
| t8 | 给不可变 `let` 重新赋值 | `cannot assign to immutable variable x (declare with 'let mutable')` |
| t9 | `if let v = m["a"]` | 编译器 panic：`*syntax.DeclStmt is not syntax.SimpleStmt` |
| t10 | `bin/xfmt.exe t9.x` | `t9.x:1:1: expected 'package', found module` |
| t11 | 类型 switch 写 `integer as n` / `string as s` / `boolean` / `_` | 正常 |
| t12 | `Channel<out T>` 接收、`Channel<in T>` 发送、`Channel<T>::with_capacity` | 正常；向只接收通道发送会报 `cannot send to receive-only channel <-chan int` |
| t14 | `@target(platform is windows)` / `is linux` | 仅对应平台的函数生效 |
| t15 | `5 ^ 3`、`~6`、`!true`、`not true` | 6、-7、false、false |
| t16 | `for x in` 后换行写 `xs` | `expected expression (got ; "newline")` 并连带错误 |
| t18 | `type Age = integer` 与 `alias Num = integer` 混用 | `cannot use a (variable of int type Age) as Num value` |
| t19 | `let z: complex64 = nil` | `cannot use nil as complex128 value in variable declaration` |
| t21 | `p.type` 成员访问；`let type = 5` | 正常 |
| t22 | `when` 模式 `1 \| 2 \| 3`、`4, 5`；表达式 `(1 \| 2)` | 正常 |
| t26 | 无 tag 的 `when { cond => ... }` | 正常，按布尔条件选分支 |
| t28a/b/c | `concurrently` 单 `.send` / 闭包形式 / 多语句块 | 前者失败：`ch.send undefined`；后两者输出 42 |
| t31–t34 | `mutable` 参数、非 `mutable` 参数、不可变 `let` 改字段、非 `mutable` 接收者改字段 | 全部可以编译，`mutable` 标记未被检查 |
| t37 | `strings.length("abc")`（误用 `.`） | `undefined: strings.length` |
| t38 | `i++`；t38b `a &^ 1`；t38c `x := 1` | 分别报 `println(i) (no value) used as value`、`expected expression (got operator "a")`、`expected semicolon or newline (got : "x")` |
| t39 | `^a` 一元按位取反 | `expected expression (got operator "b")`（陈旧 lit） |
| t40 / t41 | 带 BOM 的文件；中文标识符 `数量` | 正常编译 |
| t42 | 泛型 `interface Ordered = ...`、推断与显式实参 | 正常 |
| t44 / t45 | `({string: integer})::with_capacity(2)`；`m.remove("a")` 作值；无括号的 `{string: integer} {"x": 9}` | 正常；`delete(m, "a") (no value) used as value`；无括号时报 `expected semicolon or newline (got { "integer")` |
| t46 | `const a = iota; const b = iota` | 输出 `0 0` |
| t47 / t50 / t50b | `label out:` + `break out`；`jump 'done` / `jump done` | `break out` 报错，需 `break 'out`；两种 `jump` 都正常 |
| t48 | `type` 后换行写 `Foo = integer` | `expected identifier (got ; "newline")` |
| t51 / t52 | `1 + 2 << 3`、`1 \| 2 ^ 3`、`6 & 3 == 3`、`1 \| 2 & 4`；`1 << 2 + 3` | 24 / 1 / false / 1；32 |
| t53 / t54 | 小写类型 `point` / 大写类型 `Point` 作 type switch 分支 | 正常（`point` 靠 types2 二次判定） |
| t55 / t56 | 混合常量 `red` + `Red`；跨包 `export` 与 `import example.com.ex.lib` | 前者报错；跨包 `export` 正常，未 `export` 不可见；无引号点路径变成 `example/com/ex/lib`，加引号后正常 |

### 关键源码位置

| 主题 | 位置 |
|---|---|
| `.x` 文件分派到 `parse_x` | `src/cmd/compile/internal/syntax/syntax.x:75-76` |
| X token 与 39 个关键字 | `src/cmd/compile/internal/syntax/scanner.x:906-1081` |
| nlsemi 关键字集合 | `src/cmd/compile/internal/syntax/scanner.x:1640-1644` |
| 标签/字符共用的词法入口 | `src/cmd/compile/internal/syntax/scanner.x:1654-1715` |
| `\0` 规范化 | `src/cmd/compile/internal/syntax/scanner.x:1233-1263` |
| `lit` 未清空与错误拼接 | `scanner.x:1292-1597`；`parser.x:2916-2924` |
| `module` 与导入路径 | `src/cmd/compile/internal/syntax/parser.x:3055-3153` |
| `type` / `alias` 声明 | `src/cmd/compile/internal/syntax/parser.x:3531-3549` |
| 内建类型映射表 | `src/cmd/compile/internal/syntax/parser.x:3765-3773` |
| `if let` panic | `src/cmd/compile/internal/syntax/parser.x:4468-4469` |
| `for` 与范围 | `src/cmd/compile/internal/syntax/parser.x:4496-4585` |
| `when` 解析与启发式 | `src/cmd/compile/internal/syntax/parser.x:4599-4768, 4785-4936, 4838-4872` |
| 类型 switch 的二次判定 | `src/cmd/compile/internal/types2/builtins.x:1349-1421`；`stmt.x:590-605` |
| `concurrently` 脱糖 | `src/cmd/compile/internal/syntax/parser.x:4276-4288` |
| 切片 / 范围解析 | `src/cmd/compile/internal/syntax/parser.x:5276-5308` |
| 二元优先级 | `src/cmd/compile/internal/syntax/parser.x:5065-5106` |
| `mutable` 与不可变检查 | `types2/decl.x:598-600`；`types2/assignments.x:193-196` |
| 可见性判定 | `types2/object.x:93-128` |
| `iota` 重置 | `parser.x:3551-3571`；`types2/resolver.x:282-288` |
| `xfmt` 入口 | `src/cmd/xfmt/gofmt.x:16-17` |
| 测试与文档缺口 | `parser_test.x:819-820`；`doc/initial/2-language.md:1-3` |

### 研究、规范与文章

以下来源于 2026-12-17 通过 Keenable 检索访问，按主题分组；若个别链接迁移，可按标题与作者检索。

**语言可读性与认知维度**

- A. Stefik, S. Siebert, *An Empirical Investigation into Programming Language Syntax*, ACM TOCE, 2013. https://doi.org/10.1145/2534973
- *A replication study on the intuitiveness of programming language syntax*, Software Quality Journal, 2023. https://doi.org/10.1007/s11219-023-09631-7
- T. R. G. Green, M. Petre, *Usability Analysis of Visual Programming Environments: A 'Cognitive Dimensions' Framework*, Journal of Visual Languages & Computing, 1996. https://www.sciencedirect.com/science/article/pii/S1045926X96900099
- A. F. Blackwell, T. R. G. Green, *Notational Systems — the Cognitive Dimensions of Notations Framework*. https://www.cl.cam.ac.uk/~afb21/publications/BlackwellGreenCD.pdf
- Language Design StackExchange 讨论 #2161；Rust Internals 讨论 #16842（关键字与符号的取舍）

**范围、自动分号与优先级**

- E. W. Dijkstra, *EWD 831: Why numbering should start at zero*. https://www.cs.utexas.edu/~EWD/transcriptions/EWD08xx/EWD831.html
- Rust RFC 3550, *New range syntax*. https://github.com/rust-lang/rfcs/blob/master/text/3550-new-range.md
- Rust Internals 讨论 #10573、#1539（`..`/`..=` 范围写法的争议）
- The Go Programming Language Specification（Semicolons、Constants、Operators、Type switches）. https://go.dev/ref/spec
- *Under the Hood of Go*, Chapter 15. https://golang.design/under-the-hood/
- ESLint, `semi` rule. https://eslint.org/docs/latest/rules/semi.html
- A. Ronacher, *Automatic Semicolon Insertion* (2011). https://lucumr.pocoo.org/2011/2/6/automatic-semicolon-insertion/
- *Effective Go*. https://go.dev/doc/effective_go

**错误信息**

- T. Barik, D. Ford, E. Murphy-Hill, C. Parnin, *How Should Compilers Explain Problems to Developers?*, FSE 2018. https://www.microsoft.com/en-us/research/wp-content/uploads/2019/10/barik_fse18.pdf
- T. Barik et al., eye-tracking study of compiler error messages, 2017. https://ieeexplore.ieee.org/document/7985695
- *Error Message Readability and Novice Debugging Performance* (2020). https://researchrepository.ucd.ie/entities/publication/ed663b9b-ea5f-4e9e-89fb-f1cb5d385cfd
- *Towards Assessing the Readability of Programming Error Messages* (2021). https://doi.org/10.1145/3441636.3442320
- C++ proposal P2429R0（human-readable diagnostics）；Elm Guide（类型与错误提示）. https://guide.elm-lang.org/

**格式化器**

- The Go Blog, *go fmt your code*. https://go.dev/blog/gofmt
- R. Pike, *gofmt* (GopherCon 2015 slides). https://go.dev/talks/2015/gofmt-en.slide
- *A Systematic Literature Review on the Impact of Formatting Elements on Program Understandability* (2022). https://arxiv.org/abs/2208.12141

**可变性、命名与语言设计**

- The Rust Programming Language, Chapter 3.1, *Variables and Mutability*. https://doc.rust-lang.org/book/ch03-01-variables-and-mutability.html
- Rust API Guidelines — Naming. https://rust-lang.github.io/api-guidelines/naming.html
- PEP 8 — *Style Guide for Python Code*. https://peps.python.org/pep-0008/
- Wing Language, *Introducing let var and good cognitive friction*. https://winglang.io/blog/2023/02/02/good-cognitive-friction
- Rust Internals 讨论（`let mut` 的语义与组合，如 #8851、#7346）；Mojo 的 remove-let 提案
- D. Binkley et al., *To CamelCase or Under_score* (ICPC 2009)；B. Sharif, M. L. Maletic, *An Eye Tracking Study on camelCase and under_score Identifier Styles* (ICPC 2010). https://ieeexplore.ieee.org/document/5504285
- J. Hofmeister, J. Siegmund, D. V. Holt, *Shorter identifier names take longer to comprehend*, Empirical Software Engineering, 2018. https://link.springer.com/article/10.1007/s10664-018-9621-x

**类型模式、`if let` 与 `iota`**

- The Swift Programming Language — *Patterns*. https://docs.swift.org/latest/documentation/the-swift-programming-language/patterns
- Kotlin — *Type checks and casts*、*Control flow*. https://kotlinlang.org/docs/typecasts.html ；https://kotlinlang.org/docs/control-flow.html
- A Tour of Go — *Type switches*. https://go.dev/tour/methods/16
- The Rust Reference — *`if` expressions*；Rust RFC 160（`if let`）；Rust RFC 3137（`let ... else`）. https://doc.rust-lang.org/reference/expressions/if-expr.html ；https://github.com/rust-lang/rfcs/blob/master/text/0160-if-let.md ；https://github.com/rust-lang/rfcs/blob/master/text/3137-let-else.md
- Go Wiki — *Iota*. https://go.dev/wiki/Iota
