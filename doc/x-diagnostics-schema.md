# X 诊断消息模式 / X diagnostics schema（v1）

本规范固定 stage0 OCaml 编译器（`compiler/lib/xdiag.ml` + `compiler/lib/xcli_json.ml`）对外发布的 JSON 诊断对象、诊断码与分类，供 `x check --json`、`x build --json`、`x vet --json` 与 `x test -vet` 的机器读者依赖。`compiler/lib/xdiag.ml` 第 4–6 行与 `compiler/lib/xcli_json.ml` 第 1–9 行引用的正是本文档。

> 实现位置：`compiler/lib/xdiag.ml`（消息模板 → 稳定诊断码的分类表）与 `compiler/lib/xcli_json.ml`（JSON 渲染）。改动 `xdiag.ml` 的规则或 `xcli_json.ml` 的字段前，必须同步本文档；诊断码一经发布不得复用或改义，新模板分配新号。

## 1. 顶层输出形状

所有 JSON 诊断输出都是单行（UTF-8、LF 结尾）的对象，顶层恰好两个键，顺序固定：

```json
{"ok":true,"diagnostics":[]}
{"ok":false,"diagnostics":[{"file":"...","line":2,"column":22,"severity":"error","message":"unknown name `unknown_thing`","code":"XLOW018","category":"name","help":"Declare the name before using it, or check its spelling and imports."}]}
```

| 顶层键 | 类型 | 说明 |
| --- | --- | --- |
| `ok` | boolean | `true` 当且仅当没有任何 `error` 且没有被检查文件缺失/IO 失败 |
| `diagnostics` | array | 诊断对象数组；按文件/检查顺序输出（`x check` 每条流水线错误前保留原顺序） |

`x build --json` 在**成功**且启用 `-n`/`-x`/`-v` 时改为输出另一形状（不混入 `diagnostics`；`x run` 当前没有 `--json` 模式）：

```json
{"ok":true,"commands":["zig cc -std=c23 -O3 -ffp-contract=off ... -o out.exe ..."]}
```

`x test --json` 输出测试结果对象（`ok`、`total`、`passed`、`failed`、可选 `shuffle_seed`、`tests` 数组，每个元素含 `name`/`file`/`passed`/`exit_code`/`duration_ms`/`message`/可选 `output`/可选 `commands`），不包含 `diagnostics` 数组；`x test -vet` 的 vet 警告以文本形式进入测试 `message`。

## 2. 诊断对象（schema v1）

`diagnostic_json` 的键顺序固定：先 5 个旧字段（`file`、`line`、`column`、`severity`、`message`），随后 `code`、`category` 恒存在，最后按需附加可选字段；空/未知的可选字段整个省略（不输出 `null`）。

| 键 | 类型 | 必选 | 说明 |
| --- | --- | --- | --- |
| `file` | string | 是 | 相对/绝对路径（CLI 传入路径的 JSON 转义形式；pattern 报错时为 pattern 字符串） |
| `line` | integer | 是 | 1 起始行号；无位置（IO/CLI/内部/后端错误）为 `0` |
| `column` | integer | 是 | 1 起始列号（UTF-8 字节列）；无位置为 `0` |
| `severity` | string | 是 | `"error"` 或 `"warning"`（`x vet` 的规则告警为 warning，其余 error） |
| `message` | string | 是 | 面向人的消息文本（见 §3 的分类规则） |
| `code` | string | 是 | 稳定诊断码 `X<AREA><NNN>`（见 §4）；未匹配到模板时取分类回退码（见 §3.2） |
| `category` | string | 是 | 分类：`parse`/`lex`/`interface`/`module`/`type`/`name`/`mutability`/`call`/`asm`/`control`/`pattern`/`entry`/`vet`/`cli`/`build`/`io`/`internal` |
| `help` | string | 否 | 修复提示；仅当分类命中（或回退）给出非空文本时输出 |
| `related` | array | 否 | 相关位置数组，元素为 `{"file","line","column","message"}`（键顺序固定）；仅当非空时输出 |
| `notes` | array of string | 否 | 补充说明；仅当非空时输出 |
| `end_line` | integer | 否 | 结束行；仅当 `end_line` 与 `end_column` 同时存在时输出 |
| `end_column` | integer | 否 | 结束列（与 `end_line` 同时输出） |

字符串转义（`Xcli_json.escape`）：`"`→`\"`、`\`→`\\`、LF/CR/TAB/BS/FF 分别转 `\n`/`\r`/`\t`/`\b`/`\f`，其余 `< 0x20` 控制字符转 `\u00xx`；UTF-8 多字节原样透传。

`related` 的结构化补充目前由 `xdiag.ml` 的 `related_from_message` 从消息模板推导：若消息包含 `first declaration at line <L>, column <C>)`（`XIFC018` 重复接口声明），则产出一条 `related` 记录，`r_message = "first declaration is here"`，位置取 L/C、文件同外层 `file`。其余规则及所有 `Xdiag.error_diag` 调用点既不传 `related` 也不传 `notes`/`end_line`/`end_column`，因此当前实际输出仅 `XIFC018` 可能出现 `related`，`notes`/`end_line`/`end_column` 虽然字段已建模但 CLI 目前不会输出。`Xcli_json.make_diag` 保留给未来调用方使用（`error_diag`/`warning_diag` 经 `Xdiag.make_diag` 调用它）。

## 3. 分类规则

### 3.1 流水线与回退

CLI 边界上，前端错误保持 `Ast.Error (pos, message)`，由 `Xdiag.classify ~phase message` 先去掉 “in module <name> (...): ” 前缀包装（`unwrap_module_wrapper`：找到 `): ` 后取其后半段）然后按 §4 的登记顺序做纯子串/前缀/后缀匹配（无正则），第一条命中即停。没有规则命中时由 `fallback ~phase` 给出回退码与类别：

| `phase` | 回退码 | 类别 | `help` |
| --- | --- | --- | --- |
| `parse`、`lex` | `XPRS999` | `parse` | 无 |
| `load`、`import` | `XMOD999` | `module` | 无 |
| `interface` | `XIFC999` | `interface` | 无 |
| `lower` | `XLOW999` | `lower` | 无 |
| `vet` | `XVET999` | `vet` | 无 |
| `io` | `XIO001` | `io` | `Check that the file path exists and is readable.` |
| `cli` | `XCLI999` | `cli` | 无 |
| `build` | `XBLD999` | `build` | 无 |
| 其他（含 `pipeline`、`native`、`internal`） | `XINT999` | `internal` | 无 |

`x check` 的分阶段前端调用（`lower_source_phased`）依次使用 `parse` → `load` → `interface` → `lower`，`Failure` 归 `internal`，文件读取失败/缺失归 `io`（`XIO001`），CLI 参数/pattern 错误归 `cli`（`XCLI002`–`XCLI007`）。`x build` 另使用 `build`（C 编译器非零退出 `XBLD001`）、`pipeline`（IR 自检失败，落回退 `XINT999`）、`native`（native 后端未定义函数等，落回退 `XINT999`）。`x vet` 用 `io`/`parse`/`internal`，其 6 条告警规则带 `warning` 严重级与 `help`。

### 3.2 严重级

- `error`：`Xdiag.error_diag`（默认代码 `XINT999`/类别 `internal`，当消息未命中规则或调用方未传 `phase` 时）；前端/CLI/IO/构建/后端错误均为 error。
- `warning`：`Xdiag.warning_diag` 目前仅由 `x vet` 的 6 条规则（`XVET001`–`XVET006`）使用。
- 退出码约定（JSON 模式下同样适用）：`x check` 0 成功、1 有前端错误、2 文件缺失/CLI 用法错误；`x build` 0 成功、1 编译错误（含 native 后端）、2 IO/CLI 错误、4 pipeline 自检失败（成功但带 `-n`/`-x`/`-v` 时 JSON 输出 `{"ok":true,"commands":[...]}`）；`x vet` 0 无告警无错误、1 有诊断（告警也算）、2 用法/模式错误。

## 4. 诊断码登记表（189 条规则 + 9 个回退码）

`compiler/lib/xdiag.ml` 共登记 **189** 条分类规则（`parse` 26、`lex` 34、`interface` 18、`type` 10、`module` 15、`name` 16、`mutability` 7、`call` 17、`asm` 13、`control` 8、`pattern` 7、`entry` 2、`vet` 6、`cli` 7、`build` 1、`io` 1、`internal` 1；其中 57 条带内置 `help`），另有 9 个回退码（`XPRS999`、`XMOD999`、`XIFC999`、`XLOW999`、`XVET999`、`XCLI999`、`XBLD999`、`XINT999`，以及 `XIO001`——它既是规则也是 `io` 回退；`lex` 没有独立回退码，落为 `XPRS999`/`parse`）。编号在各前缀内连续（`XLEX001`–`XLEX034`、`XPRS001`–`XPRS026`、`XIFC001`–`XIFC018`、`XMOD001`–`XMOD015`、`XLOW001`–`XLOW079`、`XTYP001`、`XVET001`–`XVET006`、`XCLI001`–`XCLI007`、`XBLD001`、`XIO001`、`XINT001`）。

匹配函数记号：`包含` = `Xcli_util.contains_substring`（任意位置子串）；`前缀` = `has_prefix`；`后缀` = `has_suffix`；同一行多个条件以 `且` 连接（`both`/`all3`）。`help` 列为内部登记的英文提示文本（`—` 表示该规则无 `help`，输出时省略该键）。

| 代码 | 类别 | 匹配条件（按登记顺序匹配，命中即停；消息先去掉 “in module <name> (...): ” 前缀包装） | 内置 `help` 文本 |
| --- | --- | --- | --- |
| `XPRS001` | `parse` | 包含 `expected ` 且 包含 ` here, but found ` | `Check the token at this position; the message names the expected token and the token that was found.` |
| `XVET001` | `vet` | 包含 `mixed `<<`/`>>` and `+`/`-` without parentheses` | `Add parentheses to make the intended grouping explicit.` |
| `XVET002` | `vet` | 包含 `mixed bitwise `&`/`^`/`|` and shift `<<`/`>>` without parentheses` | `Add parentheses to make the intended grouping explicit.` |
| `XVET003` | `vet` | 包含 `mixed comparison and bitwise `&`/`^`/`|` without parentheses` | `Add parentheses to make the intended grouping explicit.` |
| `XVET004` | `vet` | 包含 `mixed `and` and `or` without parentheses` | `Add parentheses to make the intended grouping explicit.` |
| `XVET005` | `vet` | 包含 `comparison operators cannot be chained in X` | ``Compare one relation at a time and combine the results with `and`.`` |
| `XVET006` | `vet` | 前缀 `unreachable statement after `` | `Remove the unreachable statement or restructure the control flow.` |
| `XCLI001` | `cli` | 包含 `empty package pattern` | — |
| `XCLI002` | `cli` | 包含 `directory `` 且 包含 `` does not exist` | — |
| `XCLI003` | `cli` | 包含 ``` 且 包含 `` is not a directory` | — |
| `XCLI004` | `cli` | 包含 `invalid package pattern `` | — |
| `XCLI005` | `cli` | 包含 `` is not an X source file` | — |
| `XCLI006` | `cli` | 前缀 ``` 且 后缀 `` does not exist` | — |
| `XCLI007` | `cli` | 包含 `no X source files matched `` | ``Pass a `.x` file path or a package pattern that matches at least one source file.`` |
| `XBLD001` | `build` | 包含 `C compiler exited with status ` | ``Run `x build -n` or `x build -x` to inspect the C compiler command; the X frontend already succeeded.`` |
| `XIO001` | `io` | 包含 `No such file or directory` | `Check that the file path exists and is readable.` |
| `XLEX001` | `lex` | 包含 `the mathematical symbol U+` | `Write the ASCII X keyword or operator instead of a mathematical symbol.` |
| `XLEX002` | `lex` | 包含 `an underscore in a number must sit between two digits` | — |
| `XLEX003` | `lex` | 包含 `this number needs at least one digit after its base prefix` | — |
| `XLEX004` | `lex` | 包含 `this integer literal is too large for a 64-bit integer` | — |
| `XLEX005` | `lex` | 包含 `a decimal integer may start with 0 only when it is just 0` | — |
| `XLEX006` | `lex` | 包含 `this float literal is not valid` | — |
| `XLEX007` | `lex` | 包含 `this escape sequence is incomplete` | — |
| `XLEX008` | `lex` | 包含 `needs exactly two hexadecimal digits` | ``Write exactly two hexadecimal digits after `\\x`, for example `\\x41`.`` |
| `XLEX009` | `lex` | 包含 `needs exactly ` 且 包含 `hexadecimal digits` | — |
| `XLEX010` | `lex` | 包含 `this Unicode escape is not a valid Unicode scalar value` | — |
| `XLEX011` | `lex` | 包含 `is not an escape sequence; use one of` | — |
| `XLEX012` | `lex` | 包含 `this string literal is not closed; add a closing` | ``Add the closing `"` before the end of the literal.`` |
| `XLEX013` | `lex` | 包含 `a string literal cannot cross a line; close it before the line break` | `Close the string literal before the line break.` |
| `XLEX014` | `lex` | 包含 `string interpolation is missing its closing` | — |
| `XLEX015` | `lex` | 包含 `this block comment is not closed; add `*/`` | ``Add `*/` to close the block comment.`` |
| `XLEX016` | `lex` | 包含 `a character literal cannot cross a line; close it with` | — |
| `XLEX017` | `lex` | 包含 `this character literal is not closed; add` | ``Add `'` to close the character literal.`` |
| `XLEX018` | `lex` | 包含 `this raw string is not closed; add a closing backtick` | `Add a closing backtick to end the raw string.` |
| `XLEX021` | `lex` | 包含 `a character literal must contain exactly one character before `'`` | — |
| `XLEX019` | `lex` | 包含 `a character literal must contain exactly one character` | — |
| `XLEX020` | `lex` | 包含 `a character literal must stay on one line` | — |
| `XLEX022` | `lex` | 包含 `a single `}` in a string is not allowed; write `}}` for a literal brace` | — |
| `XLEX023` | `lex` | 包含 `is not X notation; use `until` (exclusive) or `through` (inclusive)` | ``Use `until` for an exclusive bound or `through` for an inclusive bound; slices are `from start until/through end`.`` |
| `XLEX024` | `lex` | 包含 `write `x += 1` or `x -= 1`` | ``Use `+=` or `-=` instead of `++`/`--`.`` |
| `XLEX025` | `lex` | 包含 `use the word `and` instead of `&&`` | `Replace the old notation with the X spelling named in the message.` |
| `XLEX026` | `lex` | 包含 `use the word `or` instead of `||`` | `Replace the old notation with the X spelling named in the message.` |
| `XLEX027` | `lex` | 包含 `use `!=` for not-equal comparisons` | `Replace the old notation with the X spelling named in the message.` |
| `XLEX028` | `lex` | 包含 `use `.` instead of `::` to name a member` | `Replace the old notation with the X spelling named in the message.` |
| `XLEX029` | `lex` | 包含 `X has no `:=`; declare a binding with `let name = value`` | `Replace the old notation with the X spelling named in the message.` |
| `XLEX030` | `lex` | 包含 `use `channel.send(value)` and `channel.receive()` instead of `<-`` | `Replace the old notation with the X spelling named in the message.` |
| `XLEX031` | `lex` | 包含 `X has no `&^` operator; combine `&` and `~` explicitly` | `Replace the old notation with the X spelling named in the message.` |
| `XLEX032` | `lex` | 包含 `use the word `not` instead of `!` (X keeps `!=` for not-equal)` | `Replace the old notation with the X spelling named in the message.` |
| `XLEX033` | `lex` | 包含 `cannot appear outside a string or character literal` | — |
| `XLEX034` | `lex` | 包含 `is not part of the X language here` | `Remove or replace the character; the message names the Unicode code point.` |
| `XPRS002` | `parse` | 包含 `expected `>` to close the type arguments, found `>=`` | — |
| `XPRS003` | `parse` | 包含 `expected a literal` | — |
| `XPRS004` | `parse` | 包含 `an asm string literal cannot contain interpolation` | — |
| `XPRS005` | `parse` | 前缀 `inline asm `` 且 包含 `is specified more than once` | — |
| `XPRS006` | `parse` | 包含 `expected `outputs:`, `inputs:`, or `clobbers:` in inline asm` | — |
| `XPRS007` | `parse` | 包含 `a one-element tuple with a trailing comma is not part of X` | — |
| `XPRS008` | `parse` | 包含 `a tuple binding needs at least one name` | — |
| `XPRS009` | `parse` | 包含 `an empty pattern `()` is not supported` | — |
| `XPRS010` | `parse` | 包含 `this block is not closed; add `}`` | ``Add the missing `}` to close this construct.`` |
| `XPRS011` | `parse` | 包含 `this `when` block is not closed; add `}`` | ``Add the missing `}` to close this construct.`` |
| `XPRS012` | `parse` | 包含 `this `wait for any` block is not closed; add `}`` | ``Add the missing `}` to close this construct.`` |
| `XPRS013` | `parse` | 包含 `labels belong only before `while`, `loop`, or `for` loops` | — |
| `XPRS014` | `parse` | 包含 `this record declaration is not closed; add `}`` | ``Add the missing `}` to close this construct.`` |
| `XPRS015` | `parse` | 包含 `this choice declaration is not closed; add `}`` | ``Add the missing `}` to close this construct.`` |
| `XPRS016` | `parse` | 包含 `this variant field list is not closed; add `)`` | ``Add the missing `}` to close this construct.`` |
| `XPRS017` | `parse` | 包含 `this interface declaration is not closed; add `}`` | ``Add the missing `}` to close this construct.`` |
| `XPRS018` | `parse` | 包含 ``naked` applies only to function declarations` | — |
| `XPRS019` | `parse` | 包含 ``module` cannot be exported` | — |
| `XPRS020` | `parse` | 包含 ``import` cannot be exported` | — |
| `XPRS021` | `parse` | 包含 `an import path string cannot contain interpolation` | — |
| `XPRS022` | `parse` | 包含 ``asm` cannot be exported` | — |
| `XPRS023` | `parse` | 包含 `global asm accepts only a template string` | — |
| `XPRS024` | `parse` | 包含 `X does not provide `if let`; use `when` with explicit patterns instead` | ``Use `when value is { pattern -> ... }` instead.`` |
| `XPRS025` | `parse` | 包含 `is old X syntax;` | `Rewrite the declaration with the current X keyword named in the message.` |
| `XPRS026` | `parse` | 包含 `a `module` line belongs at the top of the file, before imports and declarations` | — |
| `XIFC001` | `interface` | 包含 `declares type parameter `` 且 包含 ``` 且 包含 `more than once` | — |
| `XIFC002` | `interface` | 包含 `must declare `self` as its first parameter` | — |
| `XIFC003` | `interface` | 包含 `has duplicate parameter `` | — |
| `XIFC004` | `interface` | 包含 `parameter count mismatch (interface has` | — |
| `XIFC005` | `interface` | 包含 `receiver mismatch at parameter` | — |
| `XIFC006` | `interface` | 包含 `receiver mutability mismatch (interface expects` | — |
| `XIFC008` | `interface` | 包含 `return type mismatch (interface expects` | — |
| `XIFC007` | `interface` | 包含 `type mismatch (interface expects` 且 包含 `record has` | — |
| `XIFC009` | `interface` | 包含 `does not implement interface `` 且 包含 `missing method` | ``Add the missing method to the `<Interface>Impl` record or remove the interface implementation convention.`` |
| `XIFC010` | `interface` | 包含 `has a `where` constraint for `` 且 包含 `is not one of its type parameters` | — |
| `XIFC011` | `interface` | 包含 `` constraint with no bound type` 且 包含 `where` | — |
| `XIFC012` | `interface` | 包含 `has more than one `where` constraint for` | — |
| `XIFC013` | `interface` | 包含 `cannot take type arguments; write` | — |
| `XIFC014` | `interface` | 包含 `takes no type arguments but got` | — |
| `XIFC015` | `interface` | 包含 `type `` 且 包含 `type argument` 且 包含 `but got` | — |
| `XIFC016` | `interface` | 包含 `declares method `` 且 包含 `more than once` | — |
| `XIFC017` | `interface` | 包含 `declares `self` more than once` | — |
| `XIFC018` | `interface` | 包含 `is declared more than once (first declaration at line` | `Remove or rename the duplicate interface declaration.` |
| `XTYP001` | `type` | 包含 `expects `` 且 包含 ` but got `` 且 包含 ` for an explicit conversion` | ``Convert the value explicitly with `as <type>`, or change the expected type.`` |
| `XMOD001` | `module` | 包含 `is private (not exported)` | `Export the symbol from its module or import the module that provides it.` |
| `XMOD002` | `module` | 包含 `unknown module `` 且 包含 ` in type `` 且 包含 `module` | — |
| `XMOD003` | `module` | 包含 `has no type named `` | — |
| `XMOD004` | `module` | 包含 `has no function named `` | — |
| `XMOD005` | `module` | 包含 `has no symbol named `` | — |
| `XMOD006` | `module` | 包含 `has no constant named `` | — |
| `XMOD007` | `module` | 包含 `has no choice type named `` | — |
| `XMOD008` | `module` | 包含 `unknown module `` 且 包含 ` in pattern` 且 包含 `module` | — |
| `XMOD009` | `module` | 前缀 `unknown module `` 且 后缀 ``` | ``Check the import path and the `-I` module search directories.`` |
| `XMOD010` | `module` | 包含 `duplicate module basename found` | — |
| `XMOD011` | `module` | 包含 `circular import involving module `` | — |
| `XMOD012` | `module` | 包含 `module name `` 且 包含 `collides between` | — |
| `XMOD013` | `module` | 包含 `cannot read module `` | — |
| `XMOD014` | `module` | 包含 `declares itself as `` | — |
| `XMOD015` | `module` | 包含 `is already used by another import` | — |
| `XLOW001` | `name` | 包含 `is already declared in this block; choose a new name` | `Choose a new name or wrap the declaration in an inner block.` |
| `XLOW002` | `mutability` | 前缀 `cannot change `` 且 包含 ` because ` 且 包含 `is not declared with `let mutable`` | ``Declare the binding with `let mutable` or remove the assignment.`` |
| `XLOW003` | `mutability` | 前缀 `cannot assign to `` 且 包含 ` because ` 且 包含 `is not declared with `let mutable`` | ``Declare the binding with `let mutable` or remove the assignment.`` |
| `XLOW004` | `mutability` | 前缀 `cannot assign to constant `` | ``Constants cannot be reassigned; use a `let mutable` binding.`` |
| `XLOW005` | `mutability` | 包含 `this method was not declared with `mutable self`` | ``Mark the method `mutable self` if it must modify `self`.`` |
| `XLOW006` | `type` | 包含 `unknown basic type `` | — |
| `XLOW007` | `type` | 包含 `a union type cannot be used here directly` | — |
| `XLOW008` | `type` | 包含 `a union type needs at least one member` | — |
| `XLOW009` | `type` | 包含 `empty union type` | — |
| `XLOW010` | `call` | 包含 `takes positional arguments only` | — |
| `XLOW011` | `call` | 包含 ` expects ` 且 包含 ` argument` 且 包含 ` given` | ``Pass the number of arguments named in the message; named arguments use `name: value`.`` |
| `XLOW012` | `name` | 包含 `unknown built-in function `` | — |
| `XLOW013` | `call` | 包含 `positional arguments must come before named arguments` | — |
| `XLOW014` | `call` | 前缀 `too many arguments for ` | — |
| `XLOW015` | `call` | 包含 ` has no parameter named `` | — |
| `XLOW016` | `call` | 前缀 `the argument for `` 且 包含 `is given more than once` | — |
| `XLOW017` | `call` | 前缀 `missing argument `` | `Pass every required parameter or give the parameter a default value.` |
| `XLOW018` | `name` | 前缀 `unknown name `` | `Declare the name before using it, or check its spelling and imports.` |
| `XLOW019` | `name` | 包含 ``self` can only be used inside a method` | — |
| `XLOW020` | `type` | 包含 ``as` needs a single target type, not a union` | — |
| `XLOW021` | `call` | 包含 `Channel creation takes no arguments` | — |
| `XLOW022` | `type` | 包含 `is a choice type; construct a variant with` | — |
| `XLOW023` | `name` | 前缀 `unknown function or type `` | — |
| `XLOW024` | `name` | 前缀 `choice `` 且 包含 `has no variant named `` | `Use one of the variants declared by this choice type.` |
| `XLOW025` | `type` | 包含 `cannot send on a receive-only` | — |
| `XLOW026` | `call` | 包含 `channel `.send(value)` takes a positional argument` | — |
| `XLOW027` | `call` | 包含 `channel `.send(value)` expects exactly one value argument` | — |
| `XLOW028` | `type` | 包含 `cannot receive from a send-only` | — |
| `XLOW029` | `call` | 包含 `channel `.receive()` takes no arguments` | — |
| `XLOW030` | `mutability` | 包含 `changes its receiver, but` | ``Declare the receiver with `let mutable` or make the method non-mutating.`` |
| `XLOW031` | `mutability` | 包含 `method changes `self`, but this method is not declared with `mutable self`` | ``Mark the method `mutable self` if it must modify `self`.`` |
| `XLOW032` | `call` | 包含 ` needs ` 且 包含 `field` 且 包含 `construct it with` | — |
| `XLOW033` | `asm` | 包含 ``naked_asm` can only be used inside a `naked function`` | — |
| `XLOW034` | `asm` | 包含 `asm in a naked function cannot have operands or clobbers` | — |
| `XLOW035` | `asm` | 包含 `an asm output constraint cannot be empty` | — |
| `XLOW036` | `asm` | 包含 `an asm output constraint must start with` | — |
| `XLOW037` | `asm` | 包含 `an inline asm output must be a mutable variable` | — |
| `XLOW038` | `asm` | 包含 `inline asm output `` 且 包含 `must be declared with `let mutable`` | — |
| `XLOW039` | `asm` | 包含 `inline asm output cannot target a captured mutable variable` | — |
| `XLOW040` | `asm` | 包含 `unknown inline asm output variable `` | — |
| `XLOW041` | `asm` | 包含 `an asm input constraint cannot be empty` | — |
| `XLOW042` | `asm` | 包含 `an inline asm operand must be an integer, float, boolean, or character` | — |
| `XLOW043` | `asm` | 包含 `an asm clobber cannot be empty` | — |
| `XLOW044` | `name` | 包含 `an anonymous function cannot declare `self`` | — |
| `XLOW045` | `call` | 包含 `anonymous functions with default parameter values are not supported yet` | — |
| `XLOW046` | `call` | 包含 `has default parameters and cannot be used as a function value yet` | — |
| `XLOW047` | `call` | 包含 `record methods cannot be used as first-class function values yet` | — |
| `XLOW048` | `control` | 包含 ``break`/`continue` can only be used inside a loop` | — |
| `XLOW049` | `control` | 前缀 `no enclosing loop is labeled `` | — |
| `XLOW050` | `control` | 包含 `a `for` loop has one or two binding names` | — |
| `XLOW051` | `pattern` | 包含 `a string pattern cannot contain interpolation` | — |
| `XLOW052` | `pattern` | 包含 `must be a qualified type.variant name` | — |
| `XLOW053` | `pattern` | 包含 `write a constructor pattern as` | — |
| `XLOW054` | `pattern` | 包含 `unknown choice type `` 且 包含 ` in pattern` | — |
| `XLOW055` | `call` | 包含 `has no field named `` | — |
| `XLOW056` | `call` | 包含 `too many positional fields for variant `` | — |
| `XLOW057` | `mutability` | 包含 `the left side of an assignment must be` | — |
| `XLOW058` | `control` | 包含 `a label can only be attached to a` | — |
| `XLOW059` | `control` | 包含 ``concurrently` can only appear inside a function body` | — |
| `XLOW060` | `control` | 包含 ``wait for any` needs at least one clause` | — |
| `XLOW061` | `name` | 包含 `is declared more than once in this module` | — |
| `XLOW062` | `name` | 前缀 `constant `` 且 包含 `cannot refer to itself` | — |
| `XLOW063` | `name` | 前缀 `constant `` 且 包含 `before it is defined; move` | `Move the referenced constant above this declaration.` |
| `XLOW064` | `type` | 包含 `cyclic type alias involving `` | — |
| `XLOW065` | `name` | 前缀 `unknown type `` 且 后缀 ``` | — |
| `XLOW066` | `entry` | 包含 `the program needs a `main` function` | ``Define `function main() { ... }` as the program entry point.`` |
| `XLOW067` | `control` | 包含 ``let` binding is only allowed with `receive()`` | — |
| `XLOW068` | `control` | 包含 `a `wait for any` clause must be a channel` | — |
| `XLOW069` | `pattern` | 包含 `is bound twice in a pattern` | — |
| `XLOW070` | `name` | 包含 `is a built-in name and cannot be redeclared` | — |
| `XLOW071` | `name` | 前缀 `field `` 且 包含 `appears twice in record `` | — |
| `XLOW072` | `name` | 前缀 `method `` 且 包含 `appears twice in record `` | — |
| `XLOW073` | `name` | 前缀 `variant `` 且 包含 `appears twice in choice `` | — |
| `XLOW074` | `name` | 前缀 `field `` 且 包含 `appears twice in variant `` | — |
| `XLOW075` | `asm` | 包含 `a naked function needs at least one asm statement` | — |
| `XLOW076` | `asm` | 包含 `a naked function body may contain only asm statements` | — |
| `XLOW077` | `entry` | 包含 ``main` must not take parameters` | `` `main` takes no parameters; read arguments with `argument_integer`. `` |
| `XLOW078` | `pattern` | 包含 `a `when` branch needs at least one pattern` | — |
| `XLOW079` | `pattern` | 包含 `all patterns in one `when` branch must bind the same set of names` | — |
| `XINT001` | `internal` | 前缀 `internal: ` | `This is an internal compiler invariant failure; please report the input file.` |

## 5. 示例（真实输出，2026-12-27 实测）

```json
{"ok":true,"diagnostics":[]}
```

未知名字（`x check bad.x --json`，exit 1）：

```json
{"ok":false,"diagnostics":[{"file":".../bad.x","line":2,"column":22,"severity":"error","message":"unknown name `unknown_thing`","code":"XLOW018","category":"name","help":"Declare the name before using it, or check its spelling and imports."}]}
```

未闭合块（`XPRS010`，exit 1）：

```json
{"ok":false,"diagnostics":[{"file":".../badparse.x","line":3,"column":1,"severity":"error","message":"this block is not closed; add `}`","code":"XPRS010","category":"parse","help":"Add the missing `}` to close this construct."}]}
```

缺失文件（`io` 回退，exit 2）：

```json
{"ok":false,"diagnostics":[{"file":".../nope.x","line":0,"column":0,"severity":"error","message":".../nope.x: No such file or directory","code":"XIO001","category":"io","help":"Check that the file path exists and is readable."}]}
```

`x vet` 告警（`XVET001`，exit 1）：

```json
{"ok":false,"diagnostics":[{"file":".../vet.x","line":2,"column":18,"severity":"warning","message":"mixed `<<`/`>>` and `+`/`-` without parentheses; `+`/`-` bind tighter than shifts in X; add parentheses to make the grouping explicit","code":"XVET001","category":"vet","help":"Add parentheses to make the intended grouping explicit."}]}
```

`x build --json` 的 native 后端未定义函数（2026-12-27 WIP 基线的已知阻塞；exit 1，落回退 `XINT999`）：

```json
{"ok":false,"diagnostics":[{"file":".../imp_errors.x","line":0,"column":0,"severity":"error","message":"native backend: call to undefined function __xrt_br_io_flush","code":"XINT999","category":"internal"}]}
```

## 6. 与 CLI 测试/前端的已知不一致（Round 2 记录）

`compiler/tests/toolchain_cli/run.py`（基线已有，2026-12-23 写就）仍断言诊断对象只有 5 个旧键（`["file","line","column","severity","message"]`），并期望 `x build` 默认走 C 编译器（`check_build_default_flags` 用探针 `--cc` 检查 `-std=c23 -O3 -ffp-contract=off`）。2026-12-27 WIP 基线已经引入 `code`/`category`/`help` 字段与默认 native 后端（`compiler/bin/x.ml` 的 `native = ref true`），因此该套件 15/79 项按旧契约失败（`check/human_errors`、`check/json_errors`、`build/*` 等）；这些失败属于测试期望过期还是 WIP 行为回退，交 Round 3 统一裁决并同步测试。
