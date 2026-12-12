# X 语言规范文档

> 本文档是 X 语言的正式语法与语义定义。所有语言行为、语法规则和类型系统规则以本文档为准。

---

## 设计哲学

**可读性第一**：X 语言的语法设计遵循"代码即文档"原则，让代码读起来像自然语言一样流畅。

### 核心原则

| 原则 | 示例 |
|------|------|
| **全称关键字** | `function` 而非 `fn`，`let` 而非 `val` |
| **类型小写** | `integer` 而非 `Integer`，`string` 而非 `String` |
| **英文连接词** | `when x is 0 then "zero"`、`for each item in list` |
| **动词开头** | `let x = 1`、`export function foo()` |
| **从句风格** | `when x is 0 then "zero"` |

---

## ASCII 符号用法

X 语言使用英文关键字提高可读性，同时保留必要的符号用于表达常见操作。以下是 ASCII 可打印符号（共 32 个）在 X 语言中的用法：

### 32 个 ASCII 符号一览

ASCII 可打印符号（不含字母和数字）共 32 个，在 X 语言中均有明确用途：

| 序号 | 符号 | 名称 | X 语言用途 |
|:----:|:----:|------|------------|
| 1 | `!` | 感叹号 | 前置：逻辑非 `!flag`；后置：宏调用 `println!`、`assert!` |
| 2 | `"` | 双引号 | 字符串字面量 `"hello"` |
| 3 | `#` | 井号 | 编译属性 `#[inline]`、`#[test]`、`#[derive]` |
| 4 | `$` | 美元符号 | 字符串插值 `"Hello, $name!"`、`"Result: ${x + y}"` |
| 5 | `%` | 百分号 | 取模运算 `a % b` |
| 6 | `&` | 和号 | 位与运算 `a & b`；`&&` 逻辑与 `a && b` |
| 7 | `'` | 单引号 | 字符字面量 `'A'`、`'中'` |
| 8 | `(` | 左圆括号 | 函数参数、元组、分组、模式开始 |
| 9 | `)` | 右圆括号 | 函数参数、元组、分组、模式结束 |
| 10 | `*` | 星号 | 乘法运算 `a * b` |
| 11 | `+` | 加号 | 加法运算 `a + b` |
| 12 | `,` | 逗号 | 分隔符（参数、列表元素等） |
| 13 | `-` | 连字符 | 减法运算、Lambda 箭头一部分 |
| 14 | `.` | 句点 | 成员访问、方法调用 |
| 15 | `/` | 斜杠 | 除法运算 `a / b` |
| 16 | `:` | 冒号 | 类型注解、命名参数、字典键值对 |
| 17 | `;` | 分号 | 语句分隔符（可选） |
| 18 | `<` | 小于号 | 比较运算、泛型参数开始 |
| 19 | `=` | 等号 | 赋值、默认值 |
| 20 | `>` | 大于号 | 比较运算、泛型参数结束 |
| 21 | `?` | 问号 | 错误传播 `?`、可选链 `?.`、空合并 `??` |
| 22 | `@` | at 符号 | 注解 `@Deprecated`、`@Override`、`@Inject` |
| 23 | `[` | 左方括号 | 列表字面量、列表模式、索引访问开始 |
| 24 | `\` | 反斜杠 | 转义字符 `\n`、`\t`、`\\` |
| 25 | `]` | 右方括号 | 列表字面量、列表模式、索引访问结束 |
| 26 | `^` | 脱字符 | 按位异或 `a ^ b` |
| 27 | `_` | 下划线 | 通配符模式、数字分隔符 `1_000_000` |
| 28 | `` ` `` | 反引号 | 原始字符串 `` `C:\path\to\file` ``、模板字符串、关键字标识符 `` `type` `` |
| 29 | `{` | 左花括号 | 代码块、字典字面量、when 表达式开始 |
| 30 | `|` | 竖线 | 位或运算 `a | b`、或模式 `1 | 2 | 3`、`||` 逻辑或 |
| 31 | `}` | 右花括号 | 代码块、字典字面量、when 表达式结束 |
| 32 | `~` | 波浪号 | 位取反 `~bits`、模式守卫 `when x is _ if ~x.is_empty()` |

### 符号组合

X 语言支持以下符号组合：

| 组合 | 用途 | 示例 |
|------|------|------|
| `->` | Lambda 箭头 | `x -> x * 2`、`(a, b) -> a + b` |
| `=>` | when 分支箭头 | `pattern => value` |
| `==` | 相等比较（或 `eq`） | `a == b` |
| `!=` | 不等比较（或 `ne`） | `a != b` |
| `<=` | 小于等于 | `a <= b` |
| `>=` | 大于等于 | `a >= b` |
| `&&` | 逻辑与（或 `and`） | `a && b` |
| `||` | 逻辑或（或 `or`） | `a || b` |
| `+=` | 加法赋值 | `x += 1` |
| `-=` | 减法赋值 | `x -= 1` |
| `*=` | 乘法赋值 | `x *= 2` |
| `/=` | 除法赋值 | `x /= 2` |
| `%=` | 取模赋值 | `x %= 3` |
| `|>` | 管道运算符 | `data |> process() |> output()` |
| `..` | 范围表达式 | `1..10`、`90..100` |
| `??` | 空合并运算符 | `x ?? default` |
| `?.` | 可选链访问 | `user?.name` |
| `//` | 单行注释 | `// 这是注释` |
| `/*` `*/` | 多行注释 | `/* 注释 */` |
| `#[` `]` | 编译属性 | `#[inline]`、`#[test]` |
| `${` `}` | 复杂插值表达式 | `"Sum: ${a + b}"` |

### 符号与关键字分工

X 语言支持符号与关键字两种写法，用户可根据偏好选择：

| 场景 | 符号写法 | 关键字写法 |
|------|----------|------------|
| **逻辑非** | `!flag` | `not flag` |
| **逻辑与** | `a && b` | `a and b` |
| **逻辑或** | `a || b` | `a or b` |
| **相等比较** | `a == b` | `a eq b` |
| **不等比较** | `a != b` | `a ne b` |
| **位运算** | `&`、`|`、`^`、`~` | — |
| **算术运算** | `+`、`-`、`*`、`/`、`%` | — |
| **比较运算** | `<`、`>`、`<=`、`>=` | — |
| **函数返回类型** | `->` | — |
| **Lambda** | `->` | — |
| **分支匹配** | `=>` | `when`、`is` |
| **泛型参数** | `<` `>` | — |
| **宏调用** | 后置 `!` | — |
| **注解** | `@` 前置 | — |

**推荐风格**：优先使用关键字写法以提高可读性，符号写法适用于简洁场景。

---

## 语言概述

X 是 **AI 时代的系统级通用编程语言**——容易读、零依赖、编译快、高性能——适用于从底层系统编程到上层应用开发的全栈场景。

### 核心设计特征

| 特性 | 描述 |
|------|------|
| **AI 时代定位** | 代码主要由 AI 生成、人类审查；对人和模型同样易读，编译快以支撑 Agent 的迭代循环 |
| **自然语言语法** | 关键字全称、自然语序、英文连接词 |
| **类型安全** | Hindley-Milner 类型推断、代数数据类型、穷尽模式匹配 |
| **无 null、无异常** | 用 `Optional<T>` 代替 null，用 `Result<T, E>` 代替异常 |
| **内存安全** | Perceus 编译时引用计数——无 GC 停顿、无手动管理 |
| **零依赖** | 编译产物自包含，不依赖 GC 运行时、JVM、CLR 或 Node；标准库随编译器发布 |
| **多范式** | 函数式 + 面向对象 + 过程式 + 声明式 |
| **效果系统** | 函数副作用在类型签名中显式声明（`requires Effects`） |
| **结构化并发** | `async`/`await`、`concurrently`、`race`、`atomic`/`retry` |
| **多后端** | Zig → 原生/Wasm、JVM 字节码、.NET CIL、JavaScript |

---

## EBNF 约定

| 符号 | 含义 |
|------|------|
| `=` | 定义 |
| `,` | 连接 |
| `\|` | 选择 |
| `[ ]` | 可选（0 或 1 次） |
| `{ }` | 重复（0 或多次） |
| `{ }+` | 重复（1 或多次） |
| `( )` | 分组 |
| `"..."` | 终结符（字面量） |
| `'...'` | 终结符（字面量） |
| `(* ... *)` | 注释 |

---

## 1. 词法结构

### 1.1 字符集

```ebnf
(* 基本字符 *)
letter = lowercase | uppercase | unicode_letter ;
lowercase = "a" | "b" | "c" | ... | "z" ;
uppercase = "A" | "B" | "C" | ... | "Z" ;
digit = "0" | "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9" ;
hex_digit = digit | "a" | "b" | "c" | "d" | "e" | "f" | "A" | "B" | "C" | "D" | "E" | "F" ;
number = digit { digit } ;  (* 用于任意位宽整数类型 *)

(* 空白字符 *)
whitespace = " " | "\t" | "\n" | "\r" ;
```

- 源代码使用 **UTF-8** 编码
- 标识符支持 Unicode 字母和数字

### 1.2 注释

```ebnf
comment = line_comment | block_comment ;
line_comment = "//" { (* 除换行符外的任何字符 *) } ;
block_comment = "/*" { block_comment_content } "*/" ;
block_comment_content = (* 任何字符 *) | block_comment ; (* 支持嵌套 *)
```

```x
// 这是单行注释，用于简短说明

/* 这是
   多行注释，
   用于较长说明 */

/* 嵌套注释 /* 也是支持的 */
   用于注释掉包含注释的代码段 */
```

### 1.3 标识符

```ebnf
identifier = identifier_start { identifier_continue } ;
identifier_start = letter | "_" | unicode_letter ;
identifier_continue = letter | digit | "_" | unicode_letter ;
```

```x
let name = "X"
let snake_case = 1
let camelCase = 2
let _private = 3
let 变量名 = 42  // 支持 Unicode，但推荐英文
```

### 1.4 关键字

```ebnf
keyword = "let" | "mutable" | "constant"
        | "function" | "->" | "async" | "await" | "return" | "yield"
        | "if" | "then" | "else" | "when" | "is" | "as"
        | "for" | "each" | "in" | "while" | "loop" | "break" | "continue"
        | "type" | "class" | "trait" | "implement" | "enum" | "record" | "effect"
        | "module" | "import" | "export"
        | "public" | "private" | "static"
        | "try" | "catch" | "finally" | "throw" | "defer"
        | "with" | "perform" | "handle" | "operation" | "given" | "needs"
        | "concurrently" | "race" | "atomic" | "retry"
        | "and" | "or" | "not" | "extends" | "super" | "where"
        | "true" | "false" | "self" | "Self" | "constructor" | "unsafe" ;
```

| 类别 | 关键字 | 自然语言含义 |
|------|--------|-------------|
| 声明 | `let`, `mutable`, `constant` | 绑定、可变、常量 |
| 函数 | `function`, `async`, `await`, `return`, `yield` | 函数、异步、等待、返回、生成 |
| 控制流 | `if`, `then`, `else`, `when`, `is` | 如果、则、否则、当、是 |
| 模式匹配 | `when`, `is`, `as` | 当、是、类型转换 |
| 循环 | `for`, `each`, `in`, `while`, `loop`, `break`, `continue` | 对于、每个、在...中、当...时、循环、中断、继续 |
| 类型 | `type`, `class`, `trait`, `implement`, `enum`, `record`, `effect` | 类型、类、特质、实现、枚举、记录、效果 |
| 模块 | `module`, `import`, `export` | 模块、导入、导出 |
| 异常 | `try`, `catch`, `finally`, `throw`, `defer` | 尝试、捕获、最终、抛出、延迟执行 |
| 效果 | `with`, `perform`, `handle`, `operation`, `given`, `needs` | 声明效果、执行效果、处理效果、定义操作、提供上下文、使用效果 |
| 并发 | `concurrently`, `race`, `atomic`, `retry` | 并发地、竞争、原子、重试 |
| 逻辑运算 | `and`, `or`, `not` | 逻辑与、逻辑或、逻辑非 |
| 继承 | `extends`, `super` | 继承父类、父类引用 |
| 泛型约束 | `where` | 泛型类型约束 |
| 访问控制 | `public`, `private`, `static` | 公共成员、私有成员、静态成员 |
| 安全 | `unsafe` | 不安全代码块（FFI） |
| 字面量 | `true`, `false`, `self`, `Self`, `constructor` | 真、假、自身实例、自身类型、构造器 |

### 1.5 字面量

```ebnf
literal = integer_literal | float_literal | boolean_literal | string_literal
        | char_literal | list_literal | dict_literal | tuple_literal | unit_literal ;

(* 整数 *)
integer_literal = decimal_literal | hex_literal | octal_literal | binary_literal ;
decimal_literal = digit { digit } ;
hex_literal = "0" ("x" | "X") hex_digit { hex_digit } ;
octal_literal = "0" ("o" | "O") octal_digit { octal_digit } ;
binary_literal = "0" ("b" | "B") binary_digit { binary_digit } ;

(* 浮点数 *)
float_literal = decimal_literal "." decimal_literal [ exponent ] | decimal_literal exponent ;
exponent = ("e" | "E") ["+" | "-"] decimal_literal ;

(* 布尔 *)
boolean_literal = "true" | "false" ;

(* 字符串 *)
string_literal = `"` { string_char | escape_sequence } `"` ;
escape_sequence = `\` ("n" | "t" | "r" | `\` | `"` | `'` | "0" | unicode_escape) ;

(* 字符 *)
char_literal = `'` (char_char | escape_sequence) `'` ;

(* 列表 - 使用方括号 *)
list_literal = "[" [ expression { "," expression } ] "]" ;

(* 字典 - 使用大括号加冒号键值对 *)
dict_literal = "{" [ dict_entry { "," dict_entry } ] "}" ;
dict_entry = identifier ":" expression | string_literal ":" expression ;

(* 元组 - 使用圆括号，至少两个元素 *)
tuple_literal = "(" expression "," expression { "," expression } [ "," ] ")" ;

(* 单元值 - 空圆括号 *)
unit_literal = "()" ;
```

```x
// 整数
let age = 25
let hex = 0xFF
let octal = 0o755
let binary = 0b1010

// 浮点数
let pi = 3.14159
let scientific = 1.5e-10

// 布尔值
let active = true
let disabled = false

// 字符串
let greeting = "Hello, World!"
let multiline = "Line1\nLine2"
let escaped = "Tab:\tQuote:\""

// 字符
let grade = 'A'
let chinese = '中'

// 列表 - 方括号
let numbers = [1, 2, 3, 4, 5]
let names = ["Alice", "Bob", "Charlie"]

// 字典 - 大括号，键值对用冒号
let scores = { Alice: 95, Bob: 87, Charlie: 92 }
let config = { host: "localhost", port: 8080 }

// 元组 - 圆括号，至少两个元素
let point = (10, 20)
let person = ("Alice", 30, true)

// 单元值 - 空圆括号
let nothing = ()
```

---

## 2. 类型系统

### 2.1 基本类型

X 语言提供丰富的内置基本类型，均为**值类型**，使用**小写**命名。类型系统涵盖整数、浮点数、布尔、字符、字符串等。

#### 2.1.1 整数类型

```ebnf
integer_type = "integer"                          (* 平台相关，默认 32 位 *)
             | signed_integer_type
             | unsigned_integer_type ;

signed_integer_type = "signed 8-bit integer"      (*  8 位有符号整数 *)
                     | "signed 16-bit integer"     (* 16 位有符号整数 *)
                     | "signed 32-bit integer"     (* 32 位有符号整数 *)
                     | "signed 64-bit integer"     (* 64 位有符号整数 *)
                     | "signed 128-bit integer"    (* 128 位有符号整数 *)
                     | "signed" number "-bit integer" ;  (* N 位有符号整数 *)

unsigned_integer_type = "unsigned 8-bit integer"    (*  8 位无符号整数 *)
                       | "unsigned 16-bit integer"   (* 16 位无符号整数 *)
                       | "unsigned 32-bit integer"   (* 32 位无符号整数 *)
                       | "unsigned 64-bit integer"   (* 64 位无符号整数 *)
                       | "unsigned 128-bit integer"  (* 128 位无符号整数 *)
                       | "unsigned" number "-bit integer" ;  (* N 位无符号整数 *)
```

| 类型 | 位宽 | 范围 | 示例 |
|------|------|------|------|
| `integer` | 32 位（默认） | -2,147,483,648 ~ 2,147,483,647 | `42` |
| `signed 8-bit integer` | 8 位 | -128 ~ 127 | `127i8` |
| `signed 16-bit integer` | 16 位 | -32,768 ~ 32,767 | `-1000i16` |
| `signed 32-bit integer` | 32 位 | ±2.1×10⁹ | `100_000i32` |
| `signed 64-bit integer` | 64 位 | ±9.2×10¹⁸ | `999_999_999_999i64` |
| `signed 128-bit integer` | 128 位 | ±1.7×10³⁸ | `170141183460469231731687303715884105727i128` |
| `signed N-bit integer` | N 位 | -2^(N-1) ~ 2^(N-1)-1 | `signed 7-bit integer` |
| `unsigned 8-bit integer` | 8 位 | 0 ~ 255 | `255u8` |
| `unsigned 16-bit integer` | 16 位 | 0 ~ 65,535 | `65535u16` |
| `unsigned 32-bit integer` | 32 位 | 0 ~ 4.3×10⁹ | `4_000_000_000u32` |
| `unsigned 64-bit integer` | 64 位 | 0 ~ 1.8×10¹⁹ | `18_446_744_073_709_551_615u64` |
| `unsigned 128-bit integer` | 128 位 | 0 ~ 3.4×10³⁸ | `340282366920938463463374607431768211455u128` |
| `unsigned N-bit integer` | N 位 | 0 ~ 2^N-1 | `unsigned 10-bit integer` |

```x
// 基本整数
let age: integer = 25
let count: signed 32-bit integer = 1_000_000

// 有符号整数
let small: signed 8-bit integer = -128
let medium: signed 16-bit integer = 32767
let large: signed 64-bit integer = 9_223_372_036_854_775_807i64

// 无符号整数
let byte: unsigned 8-bit integer = 255u8
let word: unsigned 16-bit integer = 65535u16
let dword: unsigned 32-bit integer = 4_000_000_000u32
let qword: unsigned 64-bit integer = 18_446_744_073_709_551_615u64

// 任意位宽整数
let bits7: signed 7-bit integer = -64
let bits10: unsigned 10-bit integer = 1023
```

#### 2.1.2 浮点类型

```ebnf
float_type = "float"                    (* 平台相关，默认 64 位 *)
           | "16-bit float"             (* 16 位浮点（半精度） *)
           | "32-bit float"             (* 32 位浮点（单精度） *)
           | "64-bit float"             (* 64 位浮点（双精度） *)
           | "128-bit float"            (* 128 位浮点（四精度） *)
           | "long float"               (* 扩展精度 *)
           | decimal_type ;

decimal_type = "32-bit decimal"         (* 32 位十进制浮点 *)
             | "64-bit decimal"         (* 64 位十进制浮点 *)
             | "128-bit decimal" ;      (* 128 位十进制浮点 *)
```

| 类型 | 位宽 | 精度 | 示例 |
|------|------|------|------|
| `float` | 64 位（默认） | 约 15-17 位有效数字 | `3.14159` |
| `16-bit float` | 16 位 | 约 3 位有效数字（半精度） | `1.5f16` |
| `32-bit float` | 32 位 | 约 6-9 位有效数字（单精度） | `3.14f32` |
| `64-bit float` | 64 位 | 约 15-17 位有效数字（双精度） | `3.141592653589793f64` |
| `128-bit float` | 128 位 | 约 33-36 位有效数字（四精度） | `3.14159265358979323846f128` |
| `long float` | 平台相关 | 扩展精度 | `3.14159L` |
| `32-bit decimal` | 32 位 | 7 位有效十进制数字 | `123.45d32` |
| `64-bit decimal` | 64 位 | 16 位有效十进制数字 | `123456789.12345678d64` |
| `128-bit decimal` | 128 位 | 34 位有效十进制数字 | `123456789012345678901234567890.1234d128` |

```x
// 基本浮点
let pi: float = 3.141592653589793
let e: 64-bit float = 2.718281828459045f64

// 半精度浮点（GPU 计算）
let half: 16-bit float = 1.5f16

// 单精度浮点
let single: 32-bit float = 3.14f32

// 四精度浮点（高精度计算）
let quad: 128-bit float = 3.14159265358979323846264338327950288f128

// 十进制浮点（金融计算）
let money: 64-bit decimal = 123456789.12d64
let scientific: 128-bit decimal = 1.234567890123456789012345678901234e100d128
```

#### 2.1.3 复数与虚数类型

```ebnf
complex_type = "complex float"              (* 默认双精度复数 *)
             | "complex 32-bit float"       (* 单精度复数 *)
             | "complex 64-bit float"       (* 双精度复数 *)
             | "complex 128-bit float" ;    (* 四精度复数 *)

imaginary_type = "imaginary float"           (* 默认双精度虚数 *)
               | "imaginary 32-bit float"    (* 单精度虚数 *)
               | "imaginary 64-bit float" ;  (* 双精度虚数 *)
```

| 类型 | 描述 | 示例 |
|------|------|------|
| `complex float` | 双精度复数 | `1.0 + 2.0i` |
| `complex 32-bit float` | 单精度复数 | `(1.0f32, 2.0f32)` |
| `complex 64-bit float` | 双精度复数 | `(1.0, 2.0)` |
| `complex 128-bit float` | 四精度复数 | `(1.0f128, 2.0f128)` |
| `imaginary float` | 双精度纯虚数 | `2.0i` |
| `imaginary 32-bit float` | 单精度纯虚数 | `2.0fi32` |
| `imaginary 64-bit float` | 双精度纯虚数 | `2.0fi64` |

```x
// 复数
let z: complex float = 1.0 + 2.0i
let z32: complex 32-bit float = (1.0f32, 2.0f32)

// 纯虚数
let im: imaginary float = 2.0i
let im64: imaginary 64-bit float = 3.0fi64

// 复数运算
let sum: complex float = z + (3.0 + 4.0i)
let product: complex float = z * (2.0 + 1.0i)
```

#### 2.1.4 布尔类型

```ebnf
boolean_type = "boolean" ;
```

| 类型 | 描述 | 示例 |
|------|------|------|
| `boolean` | 布尔值 | `true` / `false` |

```x
let active: boolean = true
let disabled: boolean = false
let result: boolean = 5 > 3  // true
```

#### 2.1.5 字符类型

```ebnf
character_type = "character"           (* Unicode 码点，默认 UTF-32 *)
               | "utf-8 character"     (* UTF-8 编码字符 *)
               | "utf-16 character"    (* UTF-16 编码字符 *)
               | "utf-32 character" ;  (* UTF-32 编码字符 *)
```

| 类型 | 描述 | 大小 | 示例 |
|------|------|------|------|
| `character` | Unicode 码点 | 32 位 | `'A'`、`'中'`、`'😀'` |
| `utf-8 character` | UTF-8 编码 | 1-4 字节 | `'A'` |
| `utf-16 character` | UTF-16 编码 | 2 或 4 字节 | `'A'` |
| `utf-32 character` | UTF-32 编码 | 4 字节 | `'A'` |

```x
let letter: character = 'A'
let chinese: character = '中'
let emoji: character = '😀'

// 特定编码
let utf8_char: utf-8 character = 'A'
let utf16_char: utf-16 character = '中'
```

#### 2.1.7 类型命名：值类型（小写）与引用类型（大写）

X 的类型名只使用**英文全称**，不接受缩写别名（`int`、`i32`、`i64`、`f32`、`f64`、`u8`、`u64`、`usize` 等不再合法）。字面量后缀同样使用全称（如 `255 unsigned 8-bit integer`）。

| 类别 | 拼写 | 语义 |
|------|------|------|
| **值类型** | 全小写：`integer`、`float`、`boolean`、`character`、`string` | 栈上值语义；`[float]` 等容器按值存储 |
| **引用类型** | 首字母大写：`Integer`、`Float`、`Boolean`、`Character`、`String` | 堆上包装对象，需要对象语义或统一容器时使用 |

> 抽象类型使用下划线全称标识符（`usize` 语义由 `unsigned 64-bit integer` 表达；C FFI 名称 `CInt`、`CSize` 等保留，见 §2.5）。

引用类型与对应值类型之间**双向隐式装箱/拆箱**：`let f: Float = 1.5` 接受 `float` 字面量，`let g: float = f` 直接得到值；`x as Float` 与 `x as float` 是同一个转换。包装类型的方法按内部值类型解析（`Float.sqrt()`、`Integer.abs()`）。


#### 2.1.6 字符串类型

```ebnf
string_type = "string"           (* UTF-8 字符串 *)
            | "utf-8 string"     (* 明确 UTF-8 编码 *)
            | "utf-16 string"    (* UTF-16 字符串 *)
            | "utf-32 string" ;  (* UTF-32 字符串 *)
```

| 类型 | 描述 | 编码 | 示例 |
|------|------|------|------|
| `string` | 字符串 | UTF-8 | `"Hello"` |
| `utf-8 string` | UTF-8 字符串 | UTF-8 | `"你好"` |
| `utf-16 string` | UTF-16 字符串 | UTF-16 | `"世界"` |
| `utf-32 string` | UTF-32 字符串 | UTF-32 | `"🌍"` |

```x
let name: string = "X Language"
let greeting: string = "Hello, 世界! 🌍"

// 字符串插值
let message: string = "Hello, $name!"

// 多行字符串
let multiline: string = """
    This is a
    multi-line string.
    """

// 原始字符串（不转义）
let path: string = `C:\Users\Documents\file.txt`
```

#### 2.1.8 特殊类型

```ebnf
special_type = "unit"       (* 空值，无返回值 *)
             | "nothing"    (* 永不返回，底类型 *)
             | "void" ;     (* C FFI 兼容的无类型 *)
```

| 类型 | 描述 | 示例 |
|------|------|------|
| `unit` | 空值，表示无有意义的返回值 | `()` |
| `nothing` | 永不返回（底类型），用于 `panic()`、无限循环等 | `panic("error")` |
| `void` | C FFI 兼容的无类型 | `external function foo() -> void` |

```x
// unit 类型
let result: unit = println("Hello")

// nothing 类型（永不返回）
function panic(message: string) -> nothing {
    // 永不返回
}

// 底类型用于类型推断
function fail() -> nothing = panic("error")

function compute(x: integer) -> integer {
    when x is {
        0 => 0
        _ => fail()  // nothing 是所有类型的子类型，这里返回 integer
    }
}
```

#### 2.1.9 类型全称速查表

X 的类型名**只使用英文全称**（见 §2.1.7），不存在 `int`/`i32`/`u64`/`f32`/`f64`/`bool`/`char` 之类的缩写别名。常用类型如下：

| 值类型（小写） | 引用类型（大写） | 描述 |
|----------------|------------------|------|
| `integer` | `Integer` | 默认整数 |
| `signed 8-bit integer` | — | 8 位有符号整数 |
| `signed 16-bit integer` | — | 16 位有符号整数 |
| `signed 32-bit integer` | — | 32 位有符号整数 |
| `signed 64-bit integer` | — | 64 位有符号整数 |
| `signed 128-bit integer` | — | 128 位有符号整数 |
| `unsigned 8-bit integer` | — | 8 位无符号整数 |
| `unsigned 16-bit integer` | — | 16 位无符号整数 |
| `unsigned 32-bit integer` | — | 32 位无符号整数 |
| `unsigned 64-bit integer` | — | 64 位无符号整数 |
| `unsigned 128-bit integer` | — | 128 位无符号整数 |
| `float` | `Float` | 双精度浮点（默认 64 位） |
| `32-bit float` | — | 单精度浮点 |
| `16-bit float` | — | 半精度浮点 |
| `boolean` | `Boolean` | 布尔类型 |
| `character` | `Character` | 字符类型 |
| `string` | `String` | 字符串类型 |

```x
// 使用完整类型名
let a: signed 32-bit integer = 42
let n: unsigned 8-bit integer = 255
let c: 32-bit float = 3.14
let b: boolean = true
let s: character = 'A'

// 引用类型（大写）与对应值类型可隐式装箱/拆箱
let x: Integer = 42
let y: Float = 3.14

// 使用默认类型（类型推断）
let p = 42          // 推断为 integer
let q = 3.14        // 推断为 float
let r = true        // 推断为 boolean
```



---

## 2.2 复合类型：列表与定长数组

X 区分两种数组表示：

| 写法 | 名称 | 语义 | 表示 |
|------|------|------|------|
| `[T]` | 动态列表 | 引用语义、可变长度 | 运行时列表对象（堆上） |
| `[T; N]` | 定长数组 | **值语义**、长度是类型的一部分 | 栈上内联存储（`N` 个 `T`） |

```x
// 动态列表：长度可变，按引用传递
let xs: [integer] = [1, 2, 3]
xs.push(4)

// 定长数组：长度固定，按值存储；索引读写不分配
let m: [float; 4] = [1.0, 2.0, 3.0, 4.0]
m[1] = 10.0
println(m[0] + m[1])   // 11.0
```

`std.array` 还提供一次性分配并填充的构造：

```x
import std.array

let zeros: [integer] = array_filled_int(1024, 0)      // 1024 个 0
let ones: [float] = array_filled_double(256, 1.0)     // 256 个 1.0
```

两个构造都先按长度预留容量、再填入初值，随后可以用下标写入替换元素；
它们与 `push` 构建的列表完全等价（同一运行时列表表示），区别只是分配一次完成。

### 定长数组的值语义与逐元素运算

```x
function add(a: [float; 4], b: [float; 4]) -> [float; 4] {
    a + b                    // 逐元素加法（后端向量化）
}

let a: [float; 4] = [1.0, 2.0, 3.0, 4.0]
let b: [float; 4] = [10.0, 20.0, 30.0, 40.0]
let c: [float; 4] = a + b    // [11.0, 22.0, 33.0, 44.0]
let d: [float; 4] = b - a    // [9.0, 18.0, 27.0, 36.0]
let e: [float; 4] = a * b    // [10.0, 40.0, 90.0, 160.0]
```

- **值语义（含跨函数边界）**：`let b: [T; N] = a` 复制元素；作为函数参数按值传递（被调方修改不影响调用方）；作为返回值按值返回。这与 `[T]`（引用语义、共享底层存储）不同。
- **逐元素算术（SIMD）**：两个同长 `[float; N]` 的 `+`、`-`、`*` 逐元素计算，结果仍为 `[float; N]`。Zig 后端生成 `@Vector` 向量指令；Native 后端调用运行时的 SSE2 辅助函数（无 SSE2 的目标退化为标量循环）。
- **类型规则**：`[T; N]` 与 `[T]` 不是同一类型；数组字面量可初始化 `[T; N]`（元素类型须兼容，长度在 lowering 时校验）。
- **索引边界不做运行时检查**（与 C 数组一致）；越界读写是未定义行为。
- **内存管理**：定长数组是值类型，随作用域结束而消失，不需要 Perceus 的 dup/drop（元素若需 drop 则随元素规则处理）。
- **当前限制**：全局变量与类/记录字段中的定长数组尚未实现（需要内联布局），编译器给出明确诊断。
