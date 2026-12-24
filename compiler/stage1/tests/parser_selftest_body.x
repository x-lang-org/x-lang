// X stage1 self-hosting compiler: parser selftest body (template)
//
// Assertions for the flat bundle compiled into tests/parser_selftest.x by
// tools/parser_generate_selftest.py.  The body has no module declaration and
// no imports; it relies on the bundle banner importing errors, floattext,
// strings and testing and on the flat stage1_ and stage1_parser_ /
// stage1_ast_ function names.
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/parser_selftest.x

function parser_expect_ok(label: string, source: string) -> Stage1AstProgram {
    when stage1_parser_parse(source) is {
        Result.ok(value: program) => { return program }
        Result.error(problem: e) => {
            testing.fail(label + ": expected parse to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }
    return Stage1AstProgram(
        module_name: Option.none,
        declarations: [],
        module_imports: [],
        constant_modules: [],
        decl_exports: [],
        module_exports: [],
        module_symbols: [])
}

function parser_expect_error(label: string, source: string) -> Stage1ParseError {
    when stage1_parser_parse(source) is {
        Result.ok(value: _) => {
            testing.fail(label + ": expected parse to fail but it succeeded")
        }
        Result.error(problem: e) => { return e }
    }
    return Stage1ParseError(message: "", line: 0, column: 0, offset: 0)
}

function parser_expect_dump(label: string, source: string, expected: string) {
    let program = parser_expect_ok(label, source)
    let actual = stage1_ast_dump(program)
    testing.equal(actual, expected, label + ": AST dump mismatch")
}

function parser_expect_error_at(label: string, source: string, expected_line: integer, expected_column: integer, needle: string) {
    let e = parser_expect_error(label, source)
    testing.equal(e.line, expected_line, label + ": error line")
    testing.equal(e.column, expected_column, label + ": error column")
    testing.is_true(strings.contains(e.message, needle),
        label + ": error message `" + e.message + "` should contain `" + needle + "`")
}

// ---------------------------------------------------------------- positive cases

function test_module_and_function() {
    parser_expect_dump("module/function",
        `module demo
export function add(a: integer, b: integer = 10) -> integer {
    return a + b
}
`,
        `program module=demo
  export function add(a: integer, b: integer = int(10)) -> integer
    return binary(+, var(a), var(b))
`)
}

function test_calls_and_members() {
    parser_expect_dump("call/named/member",
        `function main() {
    let c = add(1, 2 + 3)
    let d = add(1, b: 2, a: 3)
    let m = p.sum()
    let v = r.f.h
    print(d)
}
`,
        `program
  function main()
    let c = call(var(add), int(1), binary(+, int(2), int(3)))
    let d = call(var(add), int(1), b: int(2), a: int(3))
    let m = method_call(var(p), sum)
    let v = member(member(var(r), f), h)
    call(var(print), var(d))
`)
}

function test_generics_and_where() {
    parser_expect_dump("generics",
        `function identity<T>(value: T) -> T where T: integer {
    return value
}
record Box<T, U> {
    first: T,
    second: U,
}
choice Maybe<T> {
    some(value: T),
    none,
}
`,
        `program
  function identity<T>(value: T) -> T
    return var(value)
  record Box<T, U>
    field first: T
    field second: U
  choice Maybe<T>
    variant some(value: T)
    variant none
`)
    parser_expect_dump("multi-generic-where",
        `function unwrap<T, U>(m: Maybe<T>, fallback: U) -> Result<T, U> where T: integer, U: string {
    return Result.ok(value: m)
}
`,
        `program
  function unwrap<T, U>(m: Maybe<T>, fallback: U) -> Result<T, U>
    return method_call(var(Result), ok, value: var(m))
`)
}

function test_record_and_method() {
    parser_expect_dump("record/method",
        `export record Point {
    x: integer,
    y: integer,
    function sum(self) -> integer {
        return self.x + self.y
    }
}
`,
        `program
  export record Point
    field x: integer
    field y: integer
    method sum(self) -> integer
      return binary(+, member(self, x), member(self, y))
`)
}

function test_newtype_and_constant() {
    parser_expect_dump("newtype/constant",
        `export newtype Score = integer
export constant LIMIT: integer = 0x10
constant NAME = "x"
`,
        `program
  newtype Score = integer
  constant LIMIT: integer = int(16)
  constant NAME = str("x")
`)
}

function test_channel_types() {
    parser_expect_dump("channel types",
        `function use(ch: Channel<send: integer>, out: Channel<receive: string>, plain: Channel<float>) {
    let r = ch
}
`,
        `program
  function use(ch: Channel<send: integer>, out: Channel<receive: string>, plain: Channel<float>)
    let r = var(ch)
`)
}

function test_types_and_aliases() {
    parser_expect_dump("types/aliases",
        `alias Dict = {string: integer}
alias Callback = function(integer, string) -> boolean
alias Union = integer | string
alias Pair = (integer, string)
alias Unit = ()
alias Dyn = any
alias Matrix = [[integer]]
alias Pipe = function(integer) -> function(string) -> boolean
` + "alias Nested = Map<string, [Box<integer>]>;\nalias Deep = Result<Option<integer>, [string]>\n",
        `program
  alias Dict = {string: integer}
  alias Callback = function(integer, string) -> boolean
  alias Union = integer | string
  alias Pair = (integer, string)
  alias Unit = unit
  alias Dyn = _
  alias Matrix = [[integer]]
  alias Pipe = function(integer) -> function(string) -> boolean
  alias Nested = Map<string, [Box<integer>]>
  alias Deep = Result<Option<integer>, [string]>
`)
}

function test_imports() {
    parser_expect_dump("imports",
        `module demo
import errors
import stage1.lexer as lex
import "path/to/file.x" as f
import strings
`,
        `program module=demo
  import errors
  import stage1.lexer as lex
  import path/to/file.x as f
  import strings
`)
}

function test_interface() {
    parser_expect_dump("interface",
        `export interface Printable<T> {
    function show(self) -> string
    function value<T>(index: integer, fallback: T = 0) -> T
}
`,
        `program
  export interface Printable<T>
    method show(self) -> string
    method value<T>(index: integer, fallback: T = int(0)) -> T
`)
}

function test_bindings() {
    parser_expect_dump("bindings",
        `function main() {
    let a = 1
    let mutable b: integer = 2
    let (x, _) = pair
    let _ = f()
    let (p, (q, r)) = nested
}
`,
        `program
  function main()
    let a = int(1)
    let mutable b: integer = int(2)
    let (x, _) = var(pair)
    let _ = call(var(f))
    let (p, (q, r)) = var(nested)
`)
    parser_expect_dump("tuple-returning-function",
        `function pair<A, B>(a: A, b: B) -> (A, B) {
    return (a, b)
}
function main() {
    let (left, right) = pair(1, "a")
    print(left)
}
`,
        `program
  function pair<A, B>(a: A, b: B) -> (A, B)
    return tuple(var(a), var(b))
  function main()
    let (left, right) = call(var(pair), int(1), str("a"))
    call(var(print), var(left))
`)
}

function test_assignments() {
    parser_expect_dump("assignments",
        `function main() {
    x = 1
    x += 2
    x -= 3
    x *= 4
    x /= 5
    x %= 6
    x &= 7
    x |= 8
    x ^= 9
    x <<= 1
    x >>= 1
}
`,
        `program
  function main()
    var(x) = int(1)
    var(x) += int(2)
    var(x) -= int(3)
    var(x) *= int(4)
    var(x) /= int(5)
    var(x) %= int(6)
    var(x) &= int(7)
    var(x) |= int(8)
    var(x) ^= int(9)
    var(x) <<= int(1)
    var(x) >>= int(1)
`)
}

function test_if_chain() {
    parser_expect_dump("if/else-if/else",
        `function main() {
    if a > 1 then {
        p()
    } else if a < 0 then {
        n()
    } else {
        z()
    }
}
`,
        `program
  function main()
    if binary(>, var(a), int(1)) then
      call(var(p))
    else
      if binary(<, var(a), int(0)) then
        call(var(n))
      else
        call(var(z))
`)
}

function test_loops() {
    parser_expect_dump("loops",
        `function main() {
    while i < 4 {
        i += 1
        if i == 2 then { continue }
    }
    loop {
        break
    }
    outer: for x, row in rows {
        for y in 0 until 4 {
            continue outer
        }
        break outer
    }
    for _ in xs { }
}
`,
        `program
  function main()
    while binary(<, var(i), int(4))
      var(i) += int(1)
      if binary(==, var(i), int(2)) then
        continue
    loop
      break
    label outer:
      for x, row in var(rows)
        for y in range(until, int(0), int(4))
          continue outer
        break outer
    for _ in var(xs)
      (empty)
`)
    parser_expect_dump("bare-flow",
        `function main() {
    loop {
        break
    }
    while true {
        continue
    }
    return
}
`,
        `program
  function main()
    loop
      break
    while bool(true)
      continue
    return
`)
}

function test_try_catch_finally() {
    parser_expect_dump("try/catch/finally",
        `function f() -> integer {
    try {
        throw "boom"
    } catch e: string {
        print(e)
    } catch {
        print("other")
    } finally {
        return
    }
}
`,
        `program
  function f() -> integer
    try
      throw str("boom")
    catch e: string
      call(var(print), var(e))
    catch
      call(var(print), str("other"))
    finally
      return
`)
}

function test_when_patterns_and_guards() {
    parser_expect_dump("when/patterns/guards",
        `function f(x: integer, s: Shape) -> string {
    when x is {
        0 => { return "zero" }
        1, 2, 3 => { return "small" }
        n if n < 0 => { return "neg" }
        _ => { return "big" }
    }
    when s is {
        Shape.circle(radius: r) if r > 1.0 => { return "big" }
        Shape.rect(width: w, height: _) => { return "rect" }
        type string named t => { return t }
        (0, name) => { return name }
        Shape.empty => { }
    }
    return ""
}
`,
        `program
  function f(x: integer, s: Shape) -> string
    when var(x) is
      int(0) =>
        return str("zero")
      int(1), int(2), int(3) =>
        return str("small")
      n if binary(<, var(n), int(0)) =>
        return str("neg")
      _ =>
        return str("big")
    when var(s) is
      Shape.circle(radius: r) if binary(>, var(r), float(1)) =>
        return str("big")
      Shape.rect(width: w, height: _) =>
        return str("rect")
      type string named t =>
        return var(t)
      (int(0), name) =>
        return var(name)
      Shape.empty =>
        (empty)
    return str()
`)
    parser_expect_dump("when-empty-body",
        `function g() {
    when x is { }
}
`,
        `program
  function g()
    when var(x) is
`)
}

function test_precedence() {
    parser_expect_dump("precedence",
        `function main() {
    print(1 + 2 * 3 - 4 / 5 % 6)
    print(1 << 2 + 1)
    print(1 | 2 ^ 3 & 4)
    print(not a and b or c)
    print(a == b and c != d)
    print(1 until 5)
    print(1 through 5)
    print(x in xs)
    print(x is integer)
    print(-a * +b)
    print(~bits)
    print(v as integer)
    print(2 + 3 < 6)
}
`,
        `program
  function main()
    call(var(print), binary(-, binary(+, int(1), binary(*, int(2), int(3))), binary(%, binary(/, int(4), int(5)), int(6))))
    call(var(print), binary(<<, int(1), binary(+, int(2), int(1))))
    call(var(print), binary(|, int(1), binary(^, int(2), binary(&, int(3), int(4)))))
    call(var(print), binary(or, binary(and, unary(not, var(a)), var(b)), var(c)))
    call(var(print), binary(and, binary(==, var(a), var(b)), binary(!=, var(c), var(d))))
    call(var(print), range(until, int(1), int(5)))
    call(var(print), range(through, int(1), int(5)))
    call(var(print), binary(in, var(x), var(xs)))
    call(var(print), is(var(x), integer))
    call(var(print), binary(*, unary(-, var(a)), unary(+, var(b))))
    call(var(print), unary(~, var(bits)))
    call(var(print), as(var(v), integer))
    call(var(print), binary(<, binary(+, int(2), int(3)), int(6)))
`)
    parser_expect_dump("ranges-in-return",
        `function f(xs: [integer], x: integer) -> boolean {
    let r = 1 until 5
    let s = 1 through 5
    return x in r and x in s
}
`,
        `program
  function f(xs: [integer], x: integer) -> boolean
    let r = range(until, int(1), int(5))
    let s = range(through, int(1), int(5))
    return binary(and, binary(in, var(x), var(r)), binary(in, var(x), var(s)))
`)
}

function test_postfix_and_slices() {
    parser_expect_dump("postfix/slices",
        `function main() {
    print(f(1, 2))
    print(o.m(a: 1))
    print(o.f.g)
    print(xs[i])
    print(xs[:])
    print(xs[from 1])
    print(xs[from 1 until 3])
    print(xs[from 1 through 3])
    print(xs[until 2])
    print(xs[through 2])
}
`,
        `program
  function main()
    call(var(print), call(var(f), int(1), int(2)))
    call(var(print), method_call(var(o), m, a: int(1)))
    call(var(print), member(member(var(o), f), g))
    call(var(print), index(var(xs), var(i)))
    call(var(print), slice(var(xs), omitted, omitted))
    call(var(print), slice(var(xs), from(int(1)), omitted))
    call(var(print), slice(var(xs), from(int(1)), until(int(3))))
    call(var(print), slice(var(xs), from(int(1)), through(int(3))))
    call(var(print), slice(var(xs), omitted, until(int(2))))
    call(var(print), slice(var(xs), omitted, through(int(2))))
`)
}

function test_literals() {
    parser_expect_dump("literals",
        `constant C = 0xFF
constant D = 3.5
constant E = true
constant F = false
constant G = none
constant H = 'a'
constant I = "hi"
constant K = ()
constant L = [1, 2, 3]
constant M = {"a": 1, "b": 2}
constant N = (1, "x", true)
`,
        `program
  constant C = int(255)
  constant D = float(3.5)
  constant E = bool(true)
  constant F = bool(false)
  constant G = none
  constant H = char(97)
  constant I = str("hi")
  constant K = unit
  constant L = list(int(1), int(2), int(3))
  constant M = map(str("a"): int(1), str("b"): int(2))
  constant N = tuple(int(1), str("x"), bool(true))
`)
    let raw_source = "constant J = " + "\x60" + "raw brace" + "\x60" + "\n"
    parser_expect_dump("raw-string-literal", raw_source,
        `program
  constant J = raw("raw brace")
`)
}

function test_anonymous_and_channel() {
    parser_expect_dump("anon-function/channel",
        `function main() {
    let f = function (n: integer, s: string) -> boolean { return n > 0 and s == "ok" }
    let ch = Channel<send: integer>()
    let ch2 = Channel()
}
`,
        `program
  function main()
    let f = anon(n: integer, s: string) -> boolean { return binary(and, binary(>, var(n), int(0)), binary(==, var(s), str("ok"))) }
    let ch = channel(integer, send)
    let ch2 = call(var(Channel))
`)
}

function test_string_interpolation() {
    parser_expect_dump("string-interpolation",
        `function main() {
    p("a{b}c {{x}} \"q\"")
    p("{a + b * 2}")
}
`,
        `program
  function main()
    call(var(p), str("a", interp(var(b)), "c {x} \"q\""))
    call(var(p), str(interp(binary(+, var(a), binary(*, var(b), int(2))))))
`)
}

function test_layout_and_comments() {
    parser_expect_dump("layout/comments",
        `function main() {
    let xs = [
        10,
        20,
    ]
    let t = add(
        1,
        2,
    )
    let m = {
        "k": 1,
    }
    let a = 1; let b = 2
    if a > 0 then
    {
        p(a)
    }
    else
    {
        p(b)
    }
    // line comment
    /* block comment */
    p(xs[1])
}
`,
        `program
  function main()
    let xs = list(int(10), int(20))
    let t = call(var(add), int(1), int(2))
    let m = map(str("k"): int(1))
    let a = int(1)
    let b = int(2)
    if binary(>, var(a), int(0)) then
      call(var(p), var(a))
    else
      call(var(p), var(b))
    call(var(p), index(var(xs), int(1)))
`)
}

function test_concurrently_and_wait() {
    parser_expect_dump("concurrently/wait",
        `function main() {
    concurrently {
        a()
        b()
    }
    wait for any {
        let msg = ch.receive() => { print(msg) }
        signal => { print("done") }
    }
}
`,
        `program
  function main()
    concurrently
      call(var(a))
      call(var(b))
    wait for any
      let msg = method_call(var(ch), receive) =>
        call(var(print), var(msg))
      var(signal) =>
        call(var(print), str("done"))
`)
}

function test_return_and_layout_rules() {
    // `return` ends a statement: a following line is a new statement, so this
    // parses as a bare `return` followed by an expression statement.
    parser_expect_dump("return-newline-separates",
        `function f() -> integer {
    return
    5
}
`,
        `program
  function f() -> integer
    return
    int(5)
`)
    parser_expect_dump("trailing-comma-type-params",
        `function f<T,>(x: T) -> T { return x }
`,
        `program
  function f<T>(x: T) -> T
    return var(x)
`)
}

function test_empty_blocks() {
    parser_expect_dump("empty-blocks",
        `function f() { }
function g() {
    when x is { }
}
`,
        `program
  function f()
    (empty)
  function g()
    when var(x) is
`)
}

function test_interpolation_positions() {
    // An invalid expression inside an interpolation reports its adjusted
    // line, column and offset within the enclosing source file.
    let e = parser_expect_error("interp-error-position", `function f() {
    print("a{x +}")
}
`)
    testing.equal(e.line, 2, "interpolation error line")
    testing.equal(e.column, 17, "interpolation error column")
    testing.is_true(strings.contains(e.message, "expected an expression here"),
        "interpolation error message: " + e.message)
}

// ---------------------------------------------------------------- negative cases

function test_negative_parser_errors() {
    parser_expect_error_at("missing-then",
        `function main() {
    if true {
        print(1)
    }
}
`,
        2, 13, "expected keyword `then` here, but found `{{`")
    parser_expect_error_at("missing-in-for",
        `function main() {
    for i 0 until 3 { print(i) }
}
`,
        2, 11, "expected keyword `in` here, but found integer literal `0`")
    parser_expect_error_at("missing-arrow",
        `function main() {
    when 1 is {
        1 { print(1) }
    }
}
`,
        3, 11, "expected `=>` here, but found `{{`")
    parser_expect_error_at("if-let-rejected",
        `function main() {
    if let x = 1 then { print(x) }
}
`,
        2, 8, "expected an expression here, but found keyword `let`")
    parser_expect_error_at("tuple-trailing-comma",
        `function main() {
    let x = (1,)
}
`,
        2, 16, "a one-element tuple with a trailing comma is not part of X")
    parser_expect_error_at("missing-rbrace",
        `function main() {
    let x = 1
`,
        3, 1, "this block is not closed; add `}}`")
    parser_expect_error_at("missing-right-paren",
        `function main() {
    print(1
}
`,
        3, 1, "expected `)` here, but found `}}`")
    parser_expect_error_at("missing-right-bracket",
        `function main() {
    let x = xs[1
}
`,
        3, 1, "expected `]` here, but found `}}`")
    parser_expect_error_at("missing-else-block",
        `function main() {
    if true then { print(1) } else print(2)
}
`,
        2, 36, "expected `{{` here, but found identifier `print`")
    parser_expect_error_at("empty-pattern",
        `function f(x: integer) {
    when x is {
        () => { }
    }
}
`,
        3, 12, "an empty pattern `()` is not supported")
    parser_expect_error_at("unknown-pattern",
        `function f(x: integer) {
    when x is {
        + => { }
    }
}
`,
        3, 9, "expected a pattern here, but found `+`")
    parser_expect_error_at("bad-label",
        `function main() {
    foo: let x = 1
}
`,
        2, 5, "labels belong only before `while`, `loop`, or `for` loops")
    parser_expect_error_at("missing-type",
        "alias A =\n",
        2, 1, "expected a type here, but found end of file")
    parser_expect_error_at("array-length-not-integer",
        "alias A = [integer; n]\n",
        1, 19, "expected `]` here, but found statement separator")
    parser_expect_error_at("stray-top-level",
        `function main() { }
stray
`,
        2, 1, "expected a top-level declaration here, but found identifier `stray`")
    parser_expect_error_at("module-must-be-first",
        `module a
module b
`,
        2, 1, "a `module` line belongs at the top of the file")
}

function test_negative_declaration_errors() {
    parser_expect_error_at("old-keyword-func",
        `func main() {
    print(1)
}
`,
        1, 1, "`func` is old X syntax; use `function`")
    parser_expect_error_at("old-keyword-package",
        "package p\n",
        1, 1, "`package` is old X syntax; use `module`")
    parser_expect_error_at("unclosed-choice",
        `choice C {
    a,
`,
        3, 1, "this choice declaration is not closed; add `}}`")
    parser_expect_error_at("unclosed-record",
        `record R {
    x: integer,
`,
        3, 1, "this record declaration is not closed; add `}}`")
    parser_expect_error_at("unclosed-interface",
        `interface Printable {
    function show(self) -> string
`,
        3, 1, "this interface declaration is not closed; add `}}`")
    parser_expect_error_at("unclosed-when",
        `function f() {
    when x is {
        _ => { }
`,
        4, 1, "this `when` block is not closed; add `}}`")
    parser_expect_error_at("export-module",
        "export module m\n",
        1, 1, "`module` cannot be exported")
    parser_expect_error_at("naked-non-function",
        "naked constant A = 1\n",
        1, 1, "`naked` applies only to function declarations")
    parser_expect_error_at("wait-block-unclosed",
        `function f() {
    wait for any {
        a => { }
`,
        4, 1, "this `wait for any` block is not closed; add `}}`")
    parser_expect_error_at("while-brace-next-line",
        `function f() {
    while true
    { }
}
`,
        2, 15, "expected `{{` here, but found statement separator")
    parser_expect_error_at("export-asm",
        "export asm(\"nop\")\n",
        1, 1, "`asm` cannot be exported")
    parser_expect_error_at("global-asm-extra",
        "asm(\"nop\", \"x\")\n",
        1, 12, "global asm accepts only a template string")
    parser_expect_error_at("asm-interpolation",
        `function f() {
    asm("a{x}")
}
`,
        2, 9, "an asm string literal cannot contain interpolation")
    parser_expect_error_at("asm-bad-suffix",
        `function f() {
    asm("nop", foo: [])
}
`,
        2, 16, "expected `outputs:`, `inputs:`, or `clobbers:` in inline asm")
    parser_expect_error_at("asm-duplicate-suffix",
        `function f() {
    asm("nop", outputs: [], outputs: [])
}
`,
        2, 38, "inline asm `outputs` is specified more than once")
}

function test_asm_declarations() {
    parser_expect_dump("global-asm",
        `asm("nop")
`,
        `program
  global_asm("nop")
`)
    parser_expect_dump("global-asm-raw",
        "asm(" + "\x60" + "nop\n" + "\x60" + ")\n",
        `program
  global_asm("nop\n")
`)
    parser_expect_dump("inline-asm",
        `function f(mutable x: integer) {
    asm("addq %1, %0", outputs: [["+r", x]], inputs: [["r", 32]], clobbers: ["cc", "memory"])
}
`,
        `program
  function f(mutable x: integer)
    inline_asm("addq %1, %0", outs[["+r", var(x)]], ins[["r", int(32)]], clobbers["cc", "memory"], naked=false)
`)
    parser_expect_dump("naked-asm",
        `naked function raw() -> integer {
    naked_asm("nop")
}
`,
        `program
  naked function raw() -> integer
    inline_asm("nop", outs[], ins[], clobbers[], naked=true)
`)
    let prog = parser_expect_ok("global-asm-decls",
        `asm("nop")
function main() { asm("nop") }
`)
    testing.equal(prog.declarations.length(), 2, "global asm counts as a declaration")
}

function test_negative_lexical_errors() {
    // Lexer failures surface through stage1_parser_parse with their position.
    parser_expect_error_at("unclosed-string",
        `function main() {
    let s = "abc
}
`,
        2, 17, "a string literal cannot cross a line; close it before the line break")
    parser_expect_error_at("unclosed-raw-string",
        "let s = " + "\x60" + "abc\n",
        1, 9, "this raw string is not closed; add a closing backtick")
    parser_expect_error_at("bad-interpolation",
        `function main() {
    print("a{x +}")
}
`,
        2, 17, "expected an expression here, but found end of file")
}

function main() {
    test_module_and_function()
    print("ok module/function")
    test_calls_and_members()
    print("ok calls/members")
    test_generics_and_where()
    print("ok generics/where")
    test_record_and_method()
    print("ok record/method")
    test_newtype_and_constant()
    print("ok newtype/constant")
    test_channel_types()
    print("ok channel types")
    test_types_and_aliases()
    print("ok types/aliases")
    test_imports()
    print("ok imports")
    test_interface()
    print("ok interface")
    test_bindings()
    print("ok bindings")
    test_assignments()
    print("ok assignments")
    test_if_chain()
    print("ok if/else")
    test_loops()
    print("ok loops")
    test_try_catch_finally()
    print("ok try/catch/finally")
    test_when_patterns_and_guards()
    print("ok when patterns")
    test_precedence()
    print("ok precedence")
    test_postfix_and_slices()
    print("ok postfix/slices")
    test_literals()
    print("ok literals")
    test_anonymous_and_channel()
    print("ok anonymous/channel")
    test_string_interpolation()
    print("ok string interpolation")
    test_layout_and_comments()
    print("ok layout/comments")
    test_concurrently_and_wait()
    print("ok concurrently/wait")
    test_return_and_layout_rules()
    print("ok return/layout rules")
    test_empty_blocks()
    print("ok empty blocks")
    test_interpolation_positions()
    print("ok interpolation positions")
    test_negative_parser_errors()
    print("ok negative parser")
    test_negative_declaration_errors()
    print("ok negative declarations")
    test_negative_lexical_errors()
    print("ok negative lexical")
    test_asm_declarations()
    print("ok asm declarations")
    print("stage1 parser selftest: all checks passed")
}
