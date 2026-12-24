// X stage1 self-hosting compiler: lowering selftest body (template)
//
// Assertions for the flat bundle compiled into tests/lower_selftest.x by
// tools/lower_generate_selftest.py.  The body has no module declaration and
// no imports; it relies on the bundle banner importing strings and testing,
// and on the flat stage1_parser_ / stage1_lower_ / stage1_xir_ names.
//
// Positive expectations were captured from the OCaml compiler with
//   ./compiler/_build/default/bin/x.exe xir <source>
// and are compared byte-for-byte with stage1_xir_dump_program output:
//   * the eight import-free lower_codegen positive fixtures
//     (mutability, records, closure_shared, finally_paths, when_choice,
//     defaults_named, generics, slices_builder);
//   * language / parser positive programs covering closures, typed catch,
//     channels/concurrently/wait for any, loops and labeled control flow,
//     exports/aliases/newtypes, maps/`in`/`any`, and local constants.
// The ninth lower_codegen positive (module_constants) imports stdlib modules
// and is compared against the loaded-stdlib `x xir` output by the separate
// module-mode harness documented in the README.
//
// Negative checks assert the exact Stage1LowerError line, column and message
// (or the parser diagnostic for missing `then`), and inspect the emitted
// XIR for the two runtime-error fixtures.
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/lower_selftest.x

function lower_selftest_parse_ok(label: string, source: string) -> Stage1AstProgram {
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

function lower_selftest_expect_xir(label: string, source: string, expected: string) {
    let program = lower_selftest_parse_ok(label, source)
    when stage1_lower_lower_program_result(program) is {
        Result.ok(value: program_xir) => {
            let actual = stage1_xir_dump_program(program_xir)
            if actual != expected then {
                testing.fail(label + ": lowered XIR differs from OCaml `x xir` output\n--- expected ---\n"
                    + expected + "--- actual ---\n" + actual)
            }
        }
        Result.error(problem: e) => {
            testing.fail(label + ": expected lowering to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }
}

function lower_selftest_expect_xir_contains(label: string, source: string, needle: string) {
    let program = lower_selftest_parse_ok(label, source)
    when stage1_lower_lower_program_result(program) is {
        Result.ok(value: program_xir) => {
            let actual = stage1_xir_dump_program(program_xir)
            testing.is_true(strings.contains(actual, needle),
                label + ": expected lowered XIR to contain: " + needle)
        }
        Result.error(problem: e) => {
            testing.fail(label + ": expected lowering to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }
}

function lower_selftest_expect_error(
    label: string,
    source: string,
    expected_line: integer,
    expected_column: integer,
    expected_message: string
) {
    let program = lower_selftest_parse_ok(label, source)
    when stage1_lower_lower_program_result(program) is {
        Result.ok(value: _) => {
            testing.fail(label + ": expected lowering to fail but it succeeded")
        }
        Result.error(problem: e) => {
            testing.equal(e.line, expected_line, label + ": error line")
            testing.equal(e.column, expected_column, label + ": error column")
            testing.equal(e.message, expected_message, label + ": error message")
        }
    }
}

function lower_selftest_expect_parse_error(
    label: string,
    source: string,
    expected_line: integer,
    expected_column: integer,
    expected_message: string
) {
    when stage1_parser_parse(source) is {
        Result.ok(value: _) => {
            testing.fail(label + ": expected parsing to fail but it succeeded")
        }
        Result.error(problem: e) => {
            testing.equal(e.line, expected_line, label + ": parse error line")
            testing.equal(e.column, expected_column, label + ": parse error column")
            testing.equal(e.message, expected_message, label + ": parse error message")
        }
    }
}

// ---------------------------------------------------------------- positive fixtures

function test_lower_codegen_fixtures() {
    lower_selftest_expect_xir("mutability", `function main() {
    let mutable x = 10
    x = x + 5
    x += 2
    x -= 1
    x *= 2
    x /= 3
    x %= 7
    print(string(x))
    let immutable = 42
    print(string(immutable))
    let mutable flag = false
    flag = true
    print(string(flag))
    let a = 0
    if true then {
        let a = 5
        print(string(a))
    }
    print(string(a))
    let mutable bits = 6
    bits &= 3
    print(string(bits))
    bits |= 8
    bits ^= 1
    bits <<= 2
    bits >>= 1
    print(string(bits))
    let (t0, t1) = (3, 4)
    print(string(t0) + "," + string(t1))
    print(string(7 is integer) + "," + string(7 is string))
    print(string(3 as string) == "3")
}
`, `constant initialization:
function main(slots=89, params=[]):
  t0 = int 10
  t1 = t0
  t2 = int 5
  t3 = t1 + t2
  t1 = t3
  t4 = t1
  t5 = int 2
  t6 = t4 + t5
  t1 = t6
  t7 = t1
  t8 = int 1
  t9 = t7 - t8
  t1 = t9
  t10 = t1
  t11 = int 2
  t12 = t10 * t11
  t1 = t12
  t13 = t1
  t14 = int 3
  t15 = t13 / t14
  t1 = t15
  t16 = t1
  t17 = int 7
  t18 = t16 % t17
  t1 = t18
  t19 = string(t1)
  t20 = builtin print(t19)
  t21 = int 42
  t22 = t21
  t23 = string(t22)
  t24 = builtin print(t23)
  t25 = false
  t26 = t25
  t27 = true
  t26 = t27
  t28 = string(t26)
  t29 = builtin print(t28)
  t30 = int 0
  t31 = t30
  t32 = true
  if not t32 jump L0
  t33 = int 5
  t34 = t33
  t35 = string(t34)
  t36 = builtin print(t35)
L0:
  t37 = string(t31)
  t38 = builtin print(t37)
  t39 = int 6
  t40 = t39
  t41 = t40
  t42 = int 3
  t43 = t41 & t42
  t40 = t43
  t44 = string(t40)
  t45 = builtin print(t44)
  t46 = t40
  t47 = int 8
  t48 = t46 | t47
  t40 = t48
  t49 = t40
  t50 = int 1
  t51 = t49 ^ t50
  t40 = t51
  t52 = t40
  t53 = int 2
  t54 = t52 << t53
  t40 = t54
  t55 = t40
  t56 = int 1
  t57 = t55 >> t56
  t40 = t57
  t58 = string(t40)
  t59 = builtin print(t58)
  t60 = int 3
  t61 = int 4
  t62 = (t60, t61)
  t63 = t62.0
  t64 = t63
  t65 = t62.1
  t66 = t65
  t67 = string(t64)
  t68 = string ","
  t69 = t67 + t68
  t70 = string(t66)
  t71 = t69 + t70
  t72 = builtin print(t71)
  t73 = int 7
  t74 = t73 is integer
  t75 = string(t74)
  t76 = string ","
  t77 = t75 + t76
  t78 = int 7
  t79 = t78 is string
  t80 = string(t79)
  t81 = t77 + t80
  t82 = builtin print(t81)
  t83 = int 3
  t84 = t83 as string
  t85 = string(t84)
  t86 = string "3"
  t87 = t85 == t86
  t88 = builtin print(t87)
  return
`)
    lower_selftest_expect_xir("records", `record Point {
    x: integer,
    y: integer,
    function shift(mutable self, dx: integer, dy: integer) {
        self.x += dx
        self.y += dy
    }
    function sum(self) -> integer {
        return self.x + self.y
    }
}
record Segment {
    start: Point,
    end: Point,
}
function main() {
    let mutable p = Point(x: 1, y: 2)
    p.x += 3
    p.y = p.x + p.y
    print(string(p.x) + "," + string(p.y))
    p.shift(dx: 4, dy: 6)
    print(string(p.x) + "," + string(p.y) + "," + string(p.sum()))
    let seg = Segment(start: Point(x: 1, y: 1), end: Point(x: 4, y: 5))
    print(string(seg.end.x - seg.start.x) + "," + string(seg.end.y - seg.start.y))
    let copy = Point(y: 10, x: 20)
    print(string(copy.x) + "," + string(copy.y))
    let mutable points = [Point(x: 1, y: 2), Point(x: 3, y: 4)]
    points[1].x = 30
    print(string(points[1].x))
}
`, `record Point #0
record Segment #1
constant initialization:
function main(slots=86, params=[]):
  t0 = int 1
  t1 = int 2
  t2 = record#0(t0, t1)
  t3 = t2
  t4 = typed_field(t3, x, record#0, 0)
  t5 = int 3
  t6 = t4 + t5
  typed_field(t3, x, record#0, 0) = t6
  t7 = typed_field(t3, x, record#0, 0)
  t8 = typed_field(t3, y, record#0, 1)
  t9 = t7 + t8
  typed_field(t3, y, record#0, 1) = t9
  t10 = typed_field(t3, x, record#0, 0)
  t11 = string(t10)
  t12 = string ","
  t13 = t11 + t12
  t14 = typed_field(t3, y, record#0, 1)
  t15 = string(t14)
  t16 = t13 + t15
  t17 = builtin print(t16)
  t18 = int 4
  t19 = int 6
  t20 = call Point#shift(t3, t18, t19)
  if throw jump L0
  t21 = typed_field(t3, x, record#0, 0)
  t22 = string(t21)
  t23 = string ","
  t24 = t22 + t23
  t25 = typed_field(t3, y, record#0, 1)
  t26 = string(t25)
  t27 = t24 + t26
  t28 = string ","
  t29 = t27 + t28
  t30 = call Point#sum(t3)
  if throw jump L0
  t31 = string(t30)
  t32 = t29 + t31
  t33 = builtin print(t32)
  t34 = int 1
  t35 = int 1
  t36 = record#0(t34, t35)
  t37 = int 4
  t38 = int 5
  t39 = record#0(t37, t38)
  t40 = record#1(t36, t39)
  t41 = t40
  t42 = typed_field(t41, end, record#1, 1)
  t43 = typed_field(t42, x, record#0, 0)
  t44 = typed_field(t41, start, record#1, 0)
  t45 = typed_field(t44, x, record#0, 0)
  t46 = t43 - t45
  t47 = string(t46)
  t48 = string ","
  t49 = t47 + t48
  t50 = typed_field(t41, end, record#1, 1)
  t51 = typed_field(t50, y, record#0, 1)
  t52 = typed_field(t41, start, record#1, 0)
  t53 = typed_field(t52, y, record#0, 1)
  t54 = t51 - t53
  t55 = string(t54)
  t56 = t49 + t55
  t57 = builtin print(t56)
  t58 = int 10
  t59 = int 20
  t60 = record#0(t59, t58)
  t61 = t60
  t62 = typed_field(t61, x, record#0, 0)
  t63 = string(t62)
  t64 = string ","
  t65 = t63 + t64
  t66 = typed_field(t61, y, record#0, 1)
  t67 = string(t66)
  t68 = t65 + t67
  t69 = builtin print(t68)
  t70 = int 1
  t71 = int 2
  t72 = record#0(t70, t71)
  t73 = int 3
  t74 = int 4
  t75 = record#0(t73, t74)
  t76 = [t72, t75]
  t77 = t76
  t78 = int 1
  t79 = list[t77] t78
  t80 = int 30
  typed_field(t79, x, record#0, 0) = t80
  t81 = int 1
  t82 = list[t77] t81
  t83 = typed_field(t82, x, record#0, 0)
  t84 = string(t83)
  t85 = builtin print(t84)
  return
L0:
  rethrow
function Point#shift(slots=7, params=[t0, t1, t2]):
  t3 = typed_field(t0, x, record#0, 0)
  t4 = t3 + t1
  typed_field(t0, x, record#0, 0) = t4
  t5 = typed_field(t0, y, record#0, 1)
  t6 = t5 + t2
  typed_field(t0, y, record#0, 1) = t6
  return
function Point#sum(slots=5, params=[t0]):
  t1 = typed_field(t0, x, record#0, 0)
  t2 = typed_field(t0, y, record#0, 1)
  t3 = t1 + t2
  t4 = t3
  return t4
  return
`)
    lower_selftest_expect_xir("closure_shared", `function make_pair() -> (function() -> integer, function(integer)) {
    let mutable n = 10
    let get = function () -> integer { return n }
    let add = function (d: integer) { n += d }
    return (get, add)
}
function make_counter(start: integer) -> function() -> integer {
    let mutable n = start
    return function () -> integer {
        n += 1
        return n
    }
}
function apply(f: function(integer) -> integer, x: integer) -> integer {
    return f(x)
}
function main() {
    let (get, add) = make_pair()
    add(5)
    print("shared=" + string(get()))
    add(-2)
    print("shared2=" + string(get()))
    let c1 = make_counter(5)
    let c2 = make_counter(0)
    print(string(c1()) + "," + string(c1()) + "," + string(c2()))
    let double = function (x: integer) -> integer { return x * 2 }
    print(string(apply(double, 21)))
    let mutable outer = 1
    let bump = function () { outer += 10 }
    bump()
    bump()
    print("outer=" + string(outer))
}
`, `constant initialization:
function make_pair(slots=8, params=[]):
  t0 = int 10
  t1 = box(t0)
  t2 = closure $anon_0[t1]
  t3 = t2
  t4 = closure $anon_1[t1]
  t5 = t4
  t6 = (t3, t5)
  t7 = t6
  return t7
  return
function make_counter(slots=4, params=[t0]):
  t1 = box(t0)
  t2 = closure $anon_2[t1]
  t3 = t2
  return t3
  return
function apply(slots=4, params=[t0, t1]):
  t2 = call_closure t0(t1)
  if throw jump L0
  t3 = t2
  return t3
  return
L0:
  rethrow
function main(slots=56, params=[]):
  t0 = call make_pair()
  if throw jump L0
  t1 = t0.0
  t2 = t1
  t3 = t0.1
  t4 = t3
  t5 = int 5
  t6 = call_closure t4(t5)
  if throw jump L0
  t7 = string "shared="
  t8 = call_closure t2()
  if throw jump L0
  t9 = string(t8)
  t10 = t7 + t9
  t11 = builtin print(t10)
  t12 = int 2
  t13 = - t12
  t14 = call_closure t4(t13)
  if throw jump L0
  t15 = string "shared2="
  t16 = call_closure t2()
  if throw jump L0
  t17 = string(t16)
  t18 = t15 + t17
  t19 = builtin print(t18)
  t20 = int 5
  t21 = call make_counter(t20)
  if throw jump L0
  t22 = t21
  t23 = int 0
  t24 = call make_counter(t23)
  if throw jump L0
  t25 = t24
  t26 = call_closure t22()
  if throw jump L0
  t27 = string(t26)
  t28 = string ","
  t29 = t27 + t28
  t30 = call_closure t22()
  if throw jump L0
  t31 = string(t30)
  t32 = t29 + t31
  t33 = string ","
  t34 = t32 + t33
  t35 = call_closure t25()
  if throw jump L0
  t36 = string(t35)
  t37 = t34 + t36
  t38 = builtin print(t37)
  t39 = closure $anon_3[]
  t40 = t39
  t41 = int 21
  t42 = call apply(t40, t41)
  if throw jump L0
  t43 = string(t42)
  t44 = builtin print(t43)
  t45 = int 1
  t46 = box(t45)
  t47 = closure $anon_4[t46]
  t48 = t47
  t49 = call_closure t48()
  if throw jump L0
  t50 = call_closure t48()
  if throw jump L0
  t51 = string "outer="
  t52 = box_get(t46)
  t53 = string(t52)
  t54 = t51 + t53
  t55 = builtin print(t54)
  return
L0:
  rethrow
function $anon_0(slots=3, params=[t0]):
  t1 = box_get(t0)
  t2 = t1
  return t2
  return
function $anon_1(slots=4, params=[t0, t1]):
  t2 = box_get(t0)
  t3 = t2 + t1
  box_set(t0, t3)
  return
function $anon_2(slots=6, params=[t0]):
  t1 = box_get(t0)
  t2 = int 1
  t3 = t1 + t2
  box_set(t0, t3)
  t4 = box_get(t0)
  t5 = t4
  return t5
  return
function $anon_3(slots=4, params=[t0]):
  t1 = int 2
  t2 = t0 * t1
  t3 = t2
  return t3
  return
function $anon_4(slots=4, params=[t0]):
  t1 = box_get(t0)
  t2 = int 10
  t3 = t1 + t2
  box_set(t0, t3)
  return
`)
    lower_selftest_expect_xir("finally_paths", `function order_return() -> integer {
    let mutable x = 0
    try {
        x = 1
        return x
    } catch e {
        x = 50
        return x
    } finally {
        x = 99
        print("fin-return=" + string(x))
    }
}
function order_break() -> integer {
    let mutable i = 0
    while i < 4 {
        i += 1
        try {
            if i == 2 then { print("break-path"); break }
            if i == 1 then { continue }
            print("body-" + string(i))
        } finally {
            print("fin-loop-" + string(i))
        }
    }
    return i
}
function order_throw() -> string {
    try {
        try {
            throw "boom"
        } finally {
            print("inner-finally")
        }
    } catch e: string {
        print("caught:" + e)
        return "handled:" + e
    } finally {
        print("outer-finally")
    }
}
function typed_catch(which: integer) -> string {
    try {
        if which == 0 then {
            throw "text"
        } else {
            throw 123
        }
    } catch value: string {
        return "string:" + value
    } catch value: integer {
        return "int:" + string(value)
    }
    return "none"
}
function main() {
    print("ret=" + string(order_return()))
    print("brk=" + string(order_break()))
    print("thr=" + order_throw())
    print(typed_catch(0))
    print(typed_catch(1))
}
`, `constant initialization:
function order_return(slots=29, params=[]):
  t0 = int 0
  t1 = t0
  t2 = int 1
  t1 = t2
  t3 = t1
  t4 = int 99
  t1 = t4
  t5 = string "fin-return="
  t6 = string(t1)
  t7 = t5 + t6
  t8 = builtin print(t7)
  return t3
  jump L1
L0:
  t9 = get_thrown
  clear_throw
  t10 = t9
  t11 = int 50
  t1 = t11
  t12 = t1
  t13 = int 99
  t1 = t13
  t14 = string "fin-return="
  t15 = string(t1)
  t16 = t14 + t15
  t17 = builtin print(t16)
  return t12
  jump L1
  jump L4
L1:
  t18 = int 99
  t1 = t18
  t19 = string "fin-return="
  t20 = string(t1)
  t21 = t19 + t20
  t22 = builtin print(t21)
  jump L2
L4:
  t23 = get_thrown
  clear_throw
  t24 = int 99
  t1 = t24
  t25 = string "fin-return="
  t26 = string(t1)
  t27 = t25 + t26
  t28 = builtin print(t27)
  set_throw t23
  rethrow
L2:
  return
function order_break(slots=36, params=[]):
  t0 = int 0
  t1 = t0
L0:
  t2 = int 4
  t3 = t1 < t2
  if not t3 jump L1
  t4 = t1
  t5 = int 1
  t6 = t4 + t5
  t1 = t6
  t7 = int 2
  t8 = t1 == t7
  if not t8 jump L6
  t9 = string "break-path"
  t10 = builtin print(t9)
  t11 = string "fin-loop-"
  t12 = string(t1)
  t13 = t11 + t12
  t14 = builtin print(t13)
  jump L1
L6:
  t15 = int 1
  t16 = t1 == t15
  if not t16 jump L8
  t17 = string "fin-loop-"
  t18 = string(t1)
  t19 = t17 + t18
  t20 = builtin print(t19)
  jump L0
L8:
  t21 = string "body-"
  t22 = string(t1)
  t23 = t21 + t22
  t24 = builtin print(t23)
  jump L3
L2:
  t25 = get_thrown
  jump L10
L3:
  t26 = string "fin-loop-"
  t27 = string(t1)
  t28 = t26 + t27
  t29 = builtin print(t28)
  jump L4
L10:
  t30 = get_thrown
  clear_throw
  t31 = string "fin-loop-"
  t32 = string(t1)
  t33 = t31 + t32
  t34 = builtin print(t33)
  set_throw t30
  rethrow
L4:
  jump L0
L1:
  t35 = t1
  return t35
  return
function order_throw(slots=23, params=[]):
  t0 = string "boom"
  set_throw t0
  jump L4
  jump L5
L4:
  t1 = get_thrown
  jump L8
L5:
  t2 = string "inner-finally"
  t3 = builtin print(t2)
  jump L6
L8:
  t4 = get_thrown
  clear_throw
  t5 = string "inner-finally"
  t6 = builtin print(t5)
  set_throw t4
  jump L0
L6:
  jump L1
L0:
  t7 = get_thrown
  t8 = t7 is string
  if not t8 jump L10
  clear_throw
  t9 = t7
  t10 = string "caught:"
  t11 = t10 + t9
  t12 = builtin print(t11)
  t13 = string "handled:"
  t14 = t13 + t9
  t15 = t14
  t16 = string "outer-finally"
  t17 = builtin print(t16)
  return t15
  jump L1
L10:
  jump L9
L1:
  t18 = string "outer-finally"
  t19 = builtin print(t18)
  jump L2
L9:
  t20 = get_thrown
  clear_throw
  t21 = string "outer-finally"
  t22 = builtin print(t21)
  set_throw t20
  rethrow
L2:
  return
function typed_catch(slots=19, params=[t0]):
  t1 = int 0
  t2 = t0 == t1
  if not t2 jump L3
  t3 = string "text"
  set_throw t3
  jump L0
  jump L4
L3:
  t4 = int 123
  set_throw t4
  jump L0
L4:
  jump L1
L0:
  t5 = get_thrown
  t6 = t5 is string
  if not t6 jump L5
  clear_throw
  t7 = t5
  t8 = string "string:"
  t9 = t8 + t7
  t10 = t9
  return t10
  jump L1
L5:
  t11 = t5 is integer
  if not t11 jump L6
  clear_throw
  t12 = t5
  t13 = string "int:"
  t14 = string(t12)
  t15 = t13 + t14
  t16 = t15
  return t16
  jump L1
L6:
  rethrow
L1:
  t17 = string "none"
  t18 = t17
  return t18
  return
function main(slots=20, params=[]):
  t0 = string "ret="
  t1 = call order_return()
  if throw jump L0
  t2 = string(t1)
  t3 = t0 + t2
  t4 = builtin print(t3)
  t5 = string "brk="
  t6 = call order_break()
  if throw jump L0
  t7 = string(t6)
  t8 = t5 + t7
  t9 = builtin print(t8)
  t10 = string "thr="
  t11 = call order_throw()
  if throw jump L0
  t12 = t10 + t11
  t13 = builtin print(t12)
  t14 = int 0
  t15 = call typed_catch(t14)
  if throw jump L0
  t16 = builtin print(t15)
  t17 = int 1
  t18 = call typed_catch(t17)
  if throw jump L0
  t19 = builtin print(t18)
  return
L0:
  rethrow
`)
    lower_selftest_expect_xir("when_choice", `choice Shape {
    circle(radius: integer),
    rect(width: integer, height: integer),
    point,
    tagged(label: string, value: integer),
}
function describe(s: Shape) -> string {
    when s is {
        Shape.circle(radius: r) if r > 10 => { return "big-circle:" + string(r) }
        Shape.circle(radius: r) => { return "circle:" + string(r) }
        Shape.rect(height: h, width: w) if w == h => { return "square:" + string(w * h) }
        Shape.rect(width: w, height: h) => { return "rect:" + string(w * h) }
        Shape.tagged(label: name, value: v) if v > 0 => { return name + ":" + string(v) }
        Shape.tagged(label: name, value: v) => { return name + "!" + string(v) }
        Shape.point => { return "point" }
    }
    return "none"
}
function grade(n: integer) -> string {
    when n is {
        0, 1 => { return "low" }
        x if x > 90 => { return "high" }
        n if n > 50 => { return "mid" }
        _ => { return "other" }
    }
    return "?"
}
function main() {
    print(describe(Shape.circle(radius: 4)))
    print(describe(Shape.circle(radius: 12)))
    print(describe(Shape.rect(width: 3, height: 5)))
    print(describe(Shape.rect(width: 4, height: 4)))
    print(describe(Shape.tagged(label: "k", value: 7)))
    print(describe(Shape.tagged(label: "k", value: -1)))
    print(describe(Shape.point))
    print(grade(0))
    print(grade(1))
    print(grade(95))
    print(grade(60))
    print(grade(20))
}
`, "choice Shape #0\n  variant circle #0\n  variant rect #1\n  variant point #2\n  variant tagged #3\nconstant initialization:\nfunction describe(slots=65, params=[t0]):\n  t2 = choice?#0.0(t0)\n  if not t2 jump L3\n  t3 = field(t0, 0)\n  t1 = t3\nL9:\n  t4 = int 10\n  t5 = t1 > t4\n  if not t5 jump L3\n  t6 = string \"big-circle:\"\n  t7 = string(t1)\n  t8 = t6 + t7\n  t9 = t8\n  return t9\n  jump L0\nL3:\n  t11 = choice?#0.0(t0)\n  if not t11 jump L4\n  t12 = field(t0, 0)\n  t10 = t12\nL10:\n  t13 = string \"circle:\"\n  t14 = string(t10)\n  t15 = t13 + t14\n  t16 = t15\n  return t16\n  jump L0\nL4:\n  t19 = choice?#0.1(t0)\n  if not t19 jump L5\n  t20 = field(t0, 1)\n  t17 = t20\n  t21 = field(t0, 0)\n  t18 = t21\nL11:\n  t22 = t18 == t17\n  if not t22 jump L5\n  t23 = string \"square:\"\n  t24 = t18 * t17\n  t25 = string(t24)\n  t26 = t23 + t25\n  t27 = t26\n  return t27\n  jump L0\nL5:\n  t30 = choice?#0.1(t0)\n  if not t30 jump L6\n  t31 = field(t0, 0)\n  t28 = t31\n  t32 = field(t0, 1)\n  t29 = t32\nL12:\n  t33 = string \"rect:\"\n  t34 = t28 * t29\n  t35 = string(t34)\n  t36 = t33 + t35\n  t37 = t36\n  return t37\n  jump L0\nL6:\n  t40 = choice?#0.3(t0)\n  if not t40 jump L7\n  t41 = field(t0, 0)\n  t38 = t41\n  t42 = field(t0, 1)\n  t39 = t42\nL13:\n  t43 = int 0\n  t44 = t39 > t43\n  if not t44 jump L7\n  t45 = string \":\"\n  t46 = t38 + t45\n  t47 = string(t39)\n  t48 = t46 + t47\n  t49 = t48\n  return t49\n  jump L0\nL7:\n  t52 = choice?#0.3(t0)\n  if not t52 jump L8\n  t53 = field(t0, 0)\n  t50 = t53\n  t54 = field(t0, 1)\n  t51 = t54\nL14:\n  t55 = string \"!\"\n  t56 = t50 + t55\n  t57 = string(t51)\n  t58 = t56 + t57\n  t59 = t58\n  return t59\n  jump L0\nL8:\n  t60 = choice?#0.2(t0)\n  if not t60 jump L1\nL15:\n  t61 = string \"point\"\n  t62 = t61\n  return t62\n  jump L0\nL1:\n  fail \"no matching branch in `when`\"\nL0:\n  t63 = string \"none\"\n  t64 = t63\n  return t64\n  return\nfunction grade(slots=21, params=[t0]):\n  t1 = int 0\n  t2 = t0 == t1\n  if not t2 jump L7\n  jump L6\nL7:\n  t3 = int 1\n  t4 = t0 == t3\n  if not t4 jump L3\nL6:\n  t5 = string \"low\"\n  t6 = t5\n  return t6\n  jump L0\nL3:\n  t7 = t0\nL8:\n  t8 = int 90\n  t9 = t7 > t8\n  if not t9 jump L4\n  t10 = string \"high\"\n  t11 = t10\n  return t11\n  jump L0\nL4:\n  t12 = t0\nL9:\n  t13 = int 50\n  t14 = t12 > t13\n  if not t14 jump L5\n  t15 = string \"mid\"\n  t16 = t15\n  return t16\n  jump L0\nL5:\nL10:\n  t17 = string \"other\"\n  t18 = t17\n  return t18\n  jump L0\nL1:\n  fail \"no matching branch in `when`\"\nL0:\n  t19 = string \"?\"\n  t20 = t19\n  return t20\n  return\nfunction main(slots=47, params=[]):\n  t0 = int 4\n  t1 = choice#0.0(t0)\n  t2 = call describe(t1)\n  if throw jump L0\n  t3 = builtin print(t2)\n  t4 = int 12\n  t5 = choice#0.0(t4)\n  t6 = call describe(t5)\n  if throw jump L0\n  t7 = builtin print(t6)\n  t8 = int 3\n  t9 = int 5\n  t10 = choice#0.1(t8, t9)\n  t11 = call describe(t10)\n  if throw jump L0\n  t12 = builtin print(t11)\n  t13 = int 4\n  t14 = int 4\n  t15 = choice#0.1(t13, t14)\n  t16 = call describe(t15)\n  if throw jump L0\n  t17 = builtin print(t16)\n  t18 = string \"k\"\n  t19 = int 7\n  t20 = choice#0.3(t18, t19)\n  t21 = call describe(t20)\n  if throw jump L0\n  t22 = builtin print(t21)\n  t23 = string \"k\"\n  t24 = int 1\n  t25 = - t24\n  t26 = choice#0.3(t23, t25)\n  t27 = call describe(t26)\n  if throw jump L0\n  t28 = builtin print(t27)\n  t29 = choice#0.2()\n  t30 = call describe(t29)\n  if throw jump L0\n  t31 = builtin print(t30)\n  t32 = int 0\n  t33 = call grade(t32)\n  if throw jump L0\n  t34 = builtin print(t33)\n  t35 = int 1\n  t36 = call grade(t35)\n  if throw jump L0\n  t37 = builtin print(t36)\n  t38 = int 95\n  t39 = call grade(t38)\n  if throw jump L0\n  t40 = builtin print(t39)\n  t41 = int 60\n  t42 = call grade(t41)\n  if throw jump L0\n  t43 = builtin print(t42)\n  t44 = int 20\n  t45 = call grade(t44)\n  if throw jump L0\n  t46 = builtin print(t45)\n  return\nL0:\n  rethrow\n")
    lower_selftest_expect_xir("defaults_named", `function trace(tag: string, v: integer = 1) -> integer {
    print(tag + "=" + string(v))
    return v
}
function defaults(a: integer = trace("d-a", 10), b: integer = trace("d-b", a + 1), c: integer = trace("d-c", b + 1)) -> integer {
    return a * 100 + b * 10 + c
}
function combine(a: integer, b: integer = 5, c: integer = 7) -> integer {
    return a * 100 + b * 10 + c
}
function main() {
    print("call1: " + string(defaults()))
    print("call2: " + string(defaults(2)))
    print("call3: " + string(defaults(c: 9)))
    print("combine: " + string(combine(1, c: 3)))
    print("combine2: " + string(combine(b: 2, a: 4)))
    print("combine3: " + string(combine(1, 2, 3)))
}
`, `constant initialization:
function trace(slots=8, params=[t0, t1]):
  t2 = string "="
  t3 = t0 + t2
  t4 = string(t1)
  t5 = t3 + t4
  t6 = builtin print(t5)
  t7 = t1
  return t7
  return
function defaults(slots=10, params=[t0, t1, t2]):
  t3 = int 100
  t4 = t0 * t3
  t5 = int 10
  t6 = t1 * t5
  t7 = t4 + t6
  t8 = t7 + t2
  t9 = t8
  return t9
  return
function combine(slots=10, params=[t0, t1, t2]):
  t3 = int 100
  t4 = t0 * t3
  t5 = int 10
  t6 = t1 * t5
  t7 = t4 + t6
  t8 = t7 + t2
  t9 = t8
  return t9
  return
function main(slots=67, params=[]):
  t0 = string "call1: "
  t1 = string "d-a"
  t2 = int 10
  t3 = call trace(t1, t2)
  if throw jump L0
  t4 = string "d-b"
  t5 = int 1
  t6 = t3 + t5
  t7 = call trace(t4, t6)
  if throw jump L0
  t8 = string "d-c"
  t9 = int 1
  t10 = t7 + t9
  t11 = call trace(t8, t10)
  if throw jump L0
  t12 = call defaults(t3, t7, t11)
  if throw jump L0
  t13 = string(t12)
  t14 = t0 + t13
  t15 = builtin print(t14)
  t16 = string "call2: "
  t17 = int 2
  t18 = string "d-b"
  t19 = int 1
  t20 = t17 + t19
  t21 = call trace(t18, t20)
  if throw jump L0
  t22 = string "d-c"
  t23 = int 1
  t24 = t21 + t23
  t25 = call trace(t22, t24)
  if throw jump L0
  t26 = call defaults(t17, t21, t25)
  if throw jump L0
  t27 = string(t26)
  t28 = t16 + t27
  t29 = builtin print(t28)
  t30 = string "call3: "
  t31 = int 9
  t32 = string "d-a"
  t33 = int 10
  t34 = call trace(t32, t33)
  if throw jump L0
  t35 = string "d-b"
  t36 = int 1
  t37 = t34 + t36
  t38 = call trace(t35, t37)
  if throw jump L0
  t39 = call defaults(t34, t38, t31)
  if throw jump L0
  t40 = string(t39)
  t41 = t30 + t40
  t42 = builtin print(t41)
  t43 = string "combine: "
  t44 = int 1
  t45 = int 3
  t46 = int 5
  t47 = call combine(t44, t46, t45)
  if throw jump L0
  t48 = string(t47)
  t49 = t43 + t48
  t50 = builtin print(t49)
  t51 = string "combine2: "
  t52 = int 2
  t53 = int 4
  t54 = int 7
  t55 = call combine(t53, t52, t54)
  if throw jump L0
  t56 = string(t55)
  t57 = t51 + t56
  t58 = builtin print(t57)
  t59 = string "combine3: "
  t60 = int 1
  t61 = int 2
  t62 = int 3
  t63 = call combine(t60, t61, t62)
  if throw jump L0
  t64 = string(t63)
  t65 = t59 + t64
  t66 = builtin print(t65)
  return
L0:
  rethrow
`)
    lower_selftest_expect_xir("generics", `function identity<T>(v: T) -> T {
    return v
}
function pair_second<A, B>(first: A, second: B) -> B {
    return second
}
function call_twice<T>(f: function(T) -> T, v: T) -> T {
    return f(f(v))
}
function first<T>(items: [T]) -> T {
    return items[0]
}
record Pair<A, B> {
    first: A,
    second: B,
}
choice Box<T> {
    some(value: T),
    none,
}
function unwrap_or<T>(box: Box<T>, fallback: T) -> T {
    when box is {
        Box.some(value: v) => { return v }
        Box.none => { return fallback }
    }
    return fallback
}
function main() {
    print(string(identity(42)))
    print(identity("hello"))
    print(string(pair_second(1, "two")))
    print(string(pair_second("a", 3)))
    print(string(call_twice(identity, 5)))
    print(string(first([9, 8, 7])))
    print(first(["a", "b"]))
    let p = Pair(first: 1, second: "x")
    print(string(p.first) + p.second)
    print(string(unwrap_or(Box.some(value: 5), 0)))
    print(string(unwrap_or(Box.none, 7)))
}
`, "record Pair #0\nchoice Box #1\n  variant some #0\n  variant none #1\nconstant initialization:\nfunction identity(slots=2, params=[t0]):\n  t1 = t0\n  return t1\n  return\nfunction pair_second(slots=3, params=[t0, t1]):\n  t2 = t1\n  return t2\n  return\nfunction call_twice(slots=5, params=[t0, t1]):\n  t2 = call_closure t0(t1)\n  if throw jump L0\n  t3 = call_closure t0(t2)\n  if throw jump L0\n  t4 = t3\n  return t4\n  return\nL0:\n  rethrow\nfunction first(slots=4, params=[t0]):\n  t1 = int 0\n  t2 = list[t0] t1\n  t3 = t2\n  return t3\n  return\nfunction unwrap_or(slots=9, params=[t0, t1]):\n  t3 = choice?#1.0(t0)\n  if not t3 jump L3\n  t4 = field(t0, 0)\n  t2 = t4\nL4:\n  t5 = t2\n  return t5\n  jump L0\nL3:\n  t6 = choice?#1.1(t0)\n  if not t6 jump L1\nL5:\n  t7 = t1\n  return t7\n  jump L0\nL1:\n  fail \"no matching branch in `when`\"\nL0:\n  t8 = t1\n  return t8\n  return\nfunction main(slots=54, params=[]):\n  t0 = int 42\n  t1 = call identity(t0)\n  if throw jump L0\n  t2 = string(t1)\n  t3 = builtin print(t2)\n  t4 = string \"hello\"\n  t5 = call identity(t4)\n  if throw jump L0\n  t6 = builtin print(t5)\n  t7 = int 1\n  t8 = string \"two\"\n  t9 = call pair_second(t7, t8)\n  if throw jump L0\n  t10 = string(t9)\n  t11 = builtin print(t10)\n  t12 = string \"a\"\n  t13 = int 3\n  t14 = call pair_second(t12, t13)\n  if throw jump L0\n  t15 = string(t14)\n  t16 = builtin print(t15)\n  t17 = closure identity[]\n  t18 = int 5\n  t19 = call call_twice(t17, t18)\n  if throw jump L0\n  t20 = string(t19)\n  t21 = builtin print(t20)\n  t22 = int 9\n  t23 = int 8\n  t24 = int 7\n  t25 = [t22, t23, t24]\n  t26 = call first(t25)\n  if throw jump L0\n  t27 = string(t26)\n  t28 = builtin print(t27)\n  t29 = string \"a\"\n  t30 = string \"b\"\n  t31 = [t29, t30]\n  t32 = call first(t31)\n  if throw jump L0\n  t33 = builtin print(t32)\n  t34 = int 1\n  t35 = string \"x\"\n  t36 = record#0(t34, t35)\n  t37 = t36\n  t38 = typed_field(t37, first, record#0, 0)\n  t39 = string(t38)\n  t40 = typed_field(t37, second, record#0, 1)\n  t41 = t39 + t40\n  t42 = builtin print(t41)\n  t43 = int 5\n  t44 = choice#1.0(t43)\n  t45 = int 0\n  t46 = call unwrap_or(t44, t45)\n  if throw jump L0\n  t47 = string(t46)\n  t48 = builtin print(t47)\n  t49 = choice#1.1()\n  t50 = int 7\n  t51 = call unwrap_or(t49, t50)\n  if throw jump L0\n  t52 = string(t51)\n  t53 = builtin print(t52)\n  return\nL0:\n  rethrow\n")
    lower_selftest_expect_xir("slices_builder", `function main() {
    let s = "hello world"
    print(s[:])
    print(s[0])
    print(s[from 2 until 5])
    print(s[from 6 through 8])
    print(s[until 3])
    print(s[through 2])
    let u = "héllo wörld"
    print(u[from 1 until 3])
    print(string(u.length()))
    let mutable nums = [10, 20, 30, 40]
    print(string(nums[1]))
    nums[1] = 99
    nums[0] += 5
    print(string(nums[0]) + "," + string(nums[1]))
    let slice = nums[from 1 until 3]
    print(string(slice.length()))
    let mutable sb = new_string_builder()
    sb.append("x=")
    sb.append_integer(42)
    sb.append_char('!')
    sb.append_byte(65)
    sb.append("|")
    sb.append(7)
    print(sb.to_string())
    sb.clear()
    sb.append("ok")
    print(sb.to_string())
    print(format_fixed(3.141592653589793, 4))
}
`, `constant initialization:
function main(slots=88, params=[]):
  t0 = string "hello world"
  t1 = t0
  t2 = t1[]
  t3 = builtin print(t2)
  t4 = int 0
  t5 = string[t1] t4
  t6 = builtin print(t5)
  t7 = int 2
  t8 = int 5
  t9 = t1[from t7 until t8]
  t10 = builtin print(t9)
  t11 = int 6
  t12 = int 8
  t13 = t1[from t11 through t12]
  t14 = builtin print(t13)
  t15 = int 3
  t16 = t1[until t15]
  t17 = builtin print(t16)
  t18 = int 2
  t19 = t1[through t18]
  t20 = builtin print(t19)
  t21 = string "h\195\169llo w\195\182rld"
  t22 = t21
  t23 = int 1
  t24 = int 3
  t25 = t22[from t23 until t24]
  t26 = builtin print(t25)
  t27 = t22.length()
  t28 = string(t27)
  t29 = builtin print(t28)
  t30 = int 10
  t31 = int 20
  t32 = int 30
  t33 = int 40
  t34 = [t30, t31, t32, t33]
  t35 = t34
  t36 = int 1
  t37 = list[t35] t36
  t38 = string(t37)
  t39 = builtin print(t38)
  t40 = int 1
  t41 = int 99
  list[t35][t40] = t41
  t42 = int 0
  t43 = list[t35] t42
  t44 = int 5
  t45 = t43 + t44
  list[t35][t42] = t45
  t46 = int 0
  t47 = list[t35] t46
  t48 = string(t47)
  t49 = string ","
  t50 = t48 + t49
  t51 = int 1
  t52 = list[t35] t51
  t53 = string(t52)
  t54 = t50 + t53
  t55 = builtin print(t54)
  t56 = int 1
  t57 = int 3
  t58 = t35[from t56 until t57]
  t59 = t58
  t60 = list_length t59
  t61 = string(t60)
  t62 = builtin print(t61)
  t63 = builtin new_string_builder()
  if throw jump L0
  t64 = t63
  t65 = string "x="
  t66 = t64.append(t65)
  t67 = int 42
  t68 = t64.append_integer(t67)
  t69 = char 33
  t70 = builder_append_char t64 t69
  t71 = int 65
  t72 = t64.append_byte(t71)
  t73 = string "|"
  t74 = t64.append(t73)
  t75 = int 7
  t76 = t64.append(t75)
  t77 = builder_to_string t64
  t78 = builtin print(t77)
  t79 = builder_clear t64
  t80 = string "ok"
  t81 = t64.append(t80)
  t82 = builder_to_string t64
  t83 = builtin print(t82)
  t84 = float 0x400921fb54442d18
  t85 = int 4
  t86 = builtin format_fixed(t84, t85)
  if throw jump L0
  t87 = builtin print(t86)
  return
L0:
  rethrow
`)
}

function test_language_fixtures() {
    lower_selftest_expect_xir("closures_test", `function add(a: integer, b: integer) -> integer {
    return a + b
}

function apply(f: function(integer) -> integer, x: integer) -> integer {
    return f(x)
}

function make_adder(base: integer) -> function(integer) -> integer {
    return function (x: integer) -> integer {
        return x + base
    }
}

function make_counter(start: integer) -> function() -> integer {
    let mutable n = start
    return function () -> integer {
        n += 1
        return n
    }
}

function make_shared_counter(start: integer) -> (function() -> integer, function() -> integer) {
    let mutable n = start
    let increment = function () -> integer {
        n += 1
        return n
    }
    let read = function () -> integer {
        return n
    }
    return (increment, read)
}

function call_catching(f: function(integer) -> integer) -> string {
    try {
        return string(f(0))
    } catch problem: string {
        return "caught " + problem
    }
}

function fail_with(_unused: integer) -> integer {
    throw "lambda failure"
}

function main() {
    print(add(3, 4))
    let double = function (x: integer) -> integer {
        return x * 2
    }
    print(double(21))
    print(double(x: 5))
    print(apply(double, 4))
    let add5 = make_adder(5)
    print(add5(10))
    let f: function(integer, integer) -> integer = add
    print(f(3, 4))
    print(f(b: 10, a: 2))
    let mutable base = 10
    let read_base = function () -> integer {
        return base
    }
    base = 20
    print(read_base())
    let counter = make_counter(5)
    print(counter())
    print(counter())
    let (increment, read) = make_shared_counter(7)
    print(increment())
    print(read())
    print(call_catching(fail_with))
}
`, `constant initialization:
function add(slots=4, params=[t0, t1]):
  t2 = t0 + t1
  t3 = t2
  return t3
  return
function apply(slots=4, params=[t0, t1]):
  t2 = call_closure t0(t1)
  if throw jump L0
  t3 = t2
  return t3
  return
L0:
  rethrow
function make_adder(slots=3, params=[t0]):
  t1 = closure $anon_0[t0]
  t2 = t1
  return t2
  return
function make_counter(slots=4, params=[t0]):
  t1 = box(t0)
  t2 = closure $anon_1[t1]
  t3 = t2
  return t3
  return
function make_shared_counter(slots=8, params=[t0]):
  t1 = box(t0)
  t2 = closure $anon_2[t1]
  t3 = t2
  t4 = closure $anon_3[t1]
  t5 = t4
  t6 = (t3, t5)
  t7 = t6
  return t7
  return
function call_catching(slots=11, params=[t0]):
  t1 = int 0
  t2 = call_closure t0(t1)
  if throw jump L0
  t3 = string(t2)
  t4 = t3
  return t4
  jump L1
L0:
  t5 = get_thrown
  t6 = t5 is string
  if not t6 jump L3
  clear_throw
  t7 = t5
  t8 = string "caught "
  t9 = t8 + t7
  t10 = t9
  return t10
  jump L1
L3:
  rethrow
L1:
  return
function fail_with(slots=2, params=[t0]):
  t1 = string "lambda failure"
  throw t1
  return
function main(slots=58, params=[]):
  t0 = int 3
  t1 = int 4
  t2 = call add(t0, t1)
  if throw jump L0
  t3 = builtin print(t2)
  t4 = closure $anon_4[]
  t5 = t4
  t6 = int 21
  t7 = call_closure t5(t6)
  if throw jump L0
  t8 = builtin print(t7)
  t9 = int 5
  t10 = call_closure t5(x: t9)
  if throw jump L0
  t11 = builtin print(t10)
  t12 = int 4
  t13 = call apply(t5, t12)
  if throw jump L0
  t14 = builtin print(t13)
  t15 = int 5
  t16 = call make_adder(t15)
  if throw jump L0
  t17 = t16
  t18 = int 10
  t19 = call_closure t17(t18)
  if throw jump L0
  t20 = builtin print(t19)
  t21 = closure add[]
  t22 = t21
  t23 = int 3
  t24 = int 4
  t25 = call_closure t22(t23, t24)
  if throw jump L0
  t26 = builtin print(t25)
  t27 = int 10
  t28 = int 2
  t29 = call_closure t22(b: t27, a: t28)
  if throw jump L0
  t30 = builtin print(t29)
  t31 = int 10
  t32 = box(t31)
  t33 = closure $anon_5[t32]
  t34 = t33
  t35 = int 20
  box_set(t32, t35)
  t36 = call_closure t34()
  if throw jump L0
  t37 = builtin print(t36)
  t38 = int 5
  t39 = call make_counter(t38)
  if throw jump L0
  t40 = t39
  t41 = call_closure t40()
  if throw jump L0
  t42 = builtin print(t41)
  t43 = call_closure t40()
  if throw jump L0
  t44 = builtin print(t43)
  t45 = int 7
  t46 = call make_shared_counter(t45)
  if throw jump L0
  t47 = t46.0
  t48 = t47
  t49 = t46.1
  t50 = t49
  t51 = call_closure t48()
  if throw jump L0
  t52 = builtin print(t51)
  t53 = call_closure t50()
  if throw jump L0
  t54 = builtin print(t53)
  t55 = closure fail_with[]
  t56 = call call_catching(t55)
  if throw jump L0
  t57 = builtin print(t56)
  return
L0:
  rethrow
function $anon_0(slots=4, params=[t0, t1]):
  t2 = t1 + t0
  t3 = t2
  return t3
  return
function $anon_1(slots=6, params=[t0]):
  t1 = box_get(t0)
  t2 = int 1
  t3 = t1 + t2
  box_set(t0, t3)
  t4 = box_get(t0)
  t5 = t4
  return t5
  return
function $anon_2(slots=6, params=[t0]):
  t1 = box_get(t0)
  t2 = int 1
  t3 = t1 + t2
  box_set(t0, t3)
  t4 = box_get(t0)
  t5 = t4
  return t5
  return
function $anon_3(slots=3, params=[t0]):
  t1 = box_get(t0)
  t2 = t1
  return t2
  return
function $anon_4(slots=4, params=[t0]):
  t1 = int 2
  t2 = t0 * t1
  t3 = t2
  return t3
  return
function $anon_5(slots=3, params=[t0]):
  t1 = box_get(t0)
  t2 = t1
  return t2
  return
`)
    lower_selftest_expect_xir("exceptions_test", `function may_fail(flag: boolean) -> integer {
    if flag then {
        throw "boom"
    }
    return 7
}

function catch_typed(which: integer) -> string {
    try {
        if which == 0 then {
            throw "text"
        } else {
            throw 123
        }
    } catch value: string {
        return "string:" + value
    } catch value: integer {
        return "int:" + string(value)
    }
    return "none"
}

function catch_any() -> string {
    try {
        throw "plain"
    } catch problem {
        return "any:" + problem
    }
}

function finally_paths(flag: boolean) -> integer {
    let mutable x = 0
    try {
        x = 1
        if flag then {
            throw "bad"
        }
        x = 2
    } catch problem: string {
        x = 3
        print("caught " + problem)
    } finally {
        x += 10
        print("finally " + string(x))
    }
    return x
}

function return_with_finally() -> integer {
    let mutable x = 1
    try {
        x = 2
        return x
    } finally {
        x = 99
        print("return finally " + string(x))
    }
}

function loop_with_finally() {
    let mutable i = 0
    while i < 3 {
        try {
            i += 1
            if i == 1 then {
                continue
            }
            if i == 3 then {
                break
            }
            print("body " + string(i))
        } finally {
            print("loop finally " + string(i))
        }
    }
}

function nested_throw(which: integer) -> string {
    try {
        try {
            if which == 0 then {
                throw "inner"
            }
            throw 42
        } catch problem: string {
            throw "wrapped " + problem
        } finally {
            print("inner finally")
        }
    } catch problem: string {
        return "outer " + problem
    } catch value: integer {
        return "outer int " + string(value)
    } finally {
        print("outer finally")
    }
    return "unreachable"
}

function closure_throw() -> string {
    let f = function () -> integer {
        throw "from closure"
    }
    try {
        return string(f())
    } catch problem: string {
        return "caught " + problem
    }
}

function main() {
    print(may_fail(false))
    print(catch_typed(0))
    print(catch_typed(1))
    print(catch_any())
    print(finally_paths(false))
    print(finally_paths(true))
    print(return_with_finally())
    loop_with_finally()
    print(nested_throw(0))
    print(nested_throw(1))
    print(closure_throw())
}
`, `constant initialization:
function may_fail(slots=4, params=[t0]):
  if not t0 jump L0
  t1 = string "boom"
  throw t1
L0:
  t2 = int 7
  t3 = t2
  return t3
  return
function catch_typed(slots=19, params=[t0]):
  t1 = int 0
  t2 = t0 == t1
  if not t2 jump L3
  t3 = string "text"
  set_throw t3
  jump L0
  jump L4
L3:
  t4 = int 123
  set_throw t4
  jump L0
L4:
  jump L1
L0:
  t5 = get_thrown
  t6 = t5 is string
  if not t6 jump L5
  clear_throw
  t7 = t5
  t8 = string "string:"
  t9 = t8 + t7
  t10 = t9
  return t10
  jump L1
L5:
  t11 = t5 is integer
  if not t11 jump L6
  clear_throw
  t12 = t5
  t13 = string "int:"
  t14 = string(t12)
  t15 = t13 + t14
  t16 = t15
  return t16
  jump L1
L6:
  rethrow
L1:
  t17 = string "none"
  t18 = t17
  return t18
  return
function catch_any(slots=6, params=[]):
  t0 = string "plain"
  set_throw t0
  jump L0
  jump L1
L0:
  t1 = get_thrown
  clear_throw
  t2 = t1
  t3 = string "any:"
  t4 = t3 + t2
  t5 = t4
  return t5
  jump L1
  rethrow
L1:
  return
function finally_paths(slots=29, params=[t0]):
  t1 = int 0
  t2 = t1
  t3 = int 1
  t2 = t3
  if not t0 jump L4
  t4 = string "bad"
  set_throw t4
  jump L0
L4:
  t5 = int 2
  t2 = t5
  jump L1
L0:
  t6 = get_thrown
  t7 = t6 is string
  if not t7 jump L7
  clear_throw
  t8 = t6
  t9 = int 3
  t2 = t9
  t10 = string "caught "
  t11 = t10 + t8
  t12 = builtin print(t11)
  jump L1
L7:
  jump L6
L1:
  t13 = t2
  t14 = int 10
  t15 = t13 + t14
  t2 = t15
  t16 = string "finally "
  t17 = string(t2)
  t18 = t16 + t17
  t19 = builtin print(t18)
  jump L2
L6:
  t20 = get_thrown
  clear_throw
  t21 = t2
  t22 = int 10
  t23 = t21 + t22
  t2 = t23
  t24 = string "finally "
  t25 = string(t2)
  t26 = t24 + t25
  t27 = builtin print(t26)
  set_throw t20
  rethrow
L2:
  t28 = t2
  return t28
  return
function return_with_finally(slots=21, params=[]):
  t0 = int 1
  t1 = t0
  t2 = int 2
  t1 = t2
  t3 = t1
  t4 = int 99
  t1 = t4
  t5 = string "return finally "
  t6 = string(t1)
  t7 = t5 + t6
  t8 = builtin print(t7)
  return t3
  jump L1
L0:
  t9 = get_thrown
  jump L4
L1:
  t10 = int 99
  t1 = t10
  t11 = string "return finally "
  t12 = string(t1)
  t13 = t11 + t12
  t14 = builtin print(t13)
  jump L2
L4:
  t15 = get_thrown
  clear_throw
  t16 = int 99
  t1 = t16
  t17 = string "return finally "
  t18 = string(t1)
  t19 = t17 + t18
  t20 = builtin print(t19)
  set_throw t15
  rethrow
L2:
  return
function loop_with_finally(slots=33, params=[]):
  t0 = int 0
  t1 = t0
L0:
  t2 = int 3
  t3 = t1 < t2
  if not t3 jump L1
  t4 = t1
  t5 = int 1
  t6 = t4 + t5
  t1 = t6
  t7 = int 1
  t8 = t1 == t7
  if not t8 jump L6
  t9 = string "loop finally "
  t10 = string(t1)
  t11 = t9 + t10
  t12 = builtin print(t11)
  jump L0
L6:
  t13 = int 3
  t14 = t1 == t13
  if not t14 jump L8
  t15 = string "loop finally "
  t16 = string(t1)
  t17 = t15 + t16
  t18 = builtin print(t17)
  jump L1
L8:
  t19 = string "body "
  t20 = string(t1)
  t21 = t19 + t20
  t22 = builtin print(t21)
  jump L3
L2:
  t23 = get_thrown
  jump L10
L3:
  t24 = string "loop finally "
  t25 = string(t1)
  t26 = t24 + t25
  t27 = builtin print(t26)
  jump L4
L10:
  t28 = get_thrown
  clear_throw
  t29 = string "loop finally "
  t30 = string(t1)
  t31 = t29 + t30
  t32 = builtin print(t31)
  set_throw t28
  rethrow
L4:
  jump L0
L1:
  return
function nested_throw(slots=38, params=[t0]):
  t1 = int 0
  t2 = t0 == t1
  if not t2 jump L8
  t3 = string "inner"
  set_throw t3
  jump L4
L8:
  t4 = int 42
  set_throw t4
  jump L4
  jump L5
L4:
  t5 = get_thrown
  t6 = t5 is string
  if not t6 jump L11
  clear_throw
  t7 = t5
  t8 = string "wrapped "
  t9 = t8 + t7
  set_throw t9
  jump L10
  jump L5
L11:
  jump L10
L5:
  t10 = string "inner finally"
  t11 = builtin print(t10)
  jump L6
L10:
  t12 = get_thrown
  clear_throw
  t13 = string "inner finally"
  t14 = builtin print(t13)
  set_throw t12
  jump L0
L6:
  jump L1
L0:
  t15 = get_thrown
  t16 = t15 is string
  if not t16 jump L13
  clear_throw
  t17 = t15
  t18 = string "outer "
  t19 = t18 + t17
  t20 = t19
  t21 = string "outer finally"
  t22 = builtin print(t21)
  return t20
  jump L1
L13:
  t23 = t15 is integer
  if not t23 jump L14
  clear_throw
  t24 = t15
  t25 = string "outer int "
  t26 = string(t24)
  t27 = t25 + t26
  t28 = t27
  t29 = string "outer finally"
  t30 = builtin print(t29)
  return t28
  jump L1
L14:
  jump L12
L1:
  t31 = string "outer finally"
  t32 = builtin print(t31)
  jump L2
L12:
  t33 = get_thrown
  clear_throw
  t34 = string "outer finally"
  t35 = builtin print(t34)
  set_throw t33
  rethrow
L2:
  t36 = string "unreachable"
  t37 = t36
  return t37
  return
function closure_throw(slots=11, params=[]):
  t0 = closure $anon_0[]
  t1 = t0
  t2 = call_closure t1()
  if throw jump L0
  t3 = string(t2)
  t4 = t3
  return t4
  jump L1
L0:
  t5 = get_thrown
  t6 = t5 is string
  if not t6 jump L3
  clear_throw
  t7 = t5
  t8 = string "caught "
  t9 = t8 + t7
  t10 = t9
  return t10
  jump L1
L3:
  rethrow
L1:
  return
function main(slots=28, params=[]):
  t0 = false
  t1 = call may_fail(t0)
  if throw jump L0
  t2 = builtin print(t1)
  t3 = int 0
  t4 = call catch_typed(t3)
  if throw jump L0
  t5 = builtin print(t4)
  t6 = int 1
  t7 = call catch_typed(t6)
  if throw jump L0
  t8 = builtin print(t7)
  t9 = call catch_any()
  if throw jump L0
  t10 = builtin print(t9)
  t11 = false
  t12 = call finally_paths(t11)
  if throw jump L0
  t13 = builtin print(t12)
  t14 = true
  t15 = call finally_paths(t14)
  if throw jump L0
  t16 = builtin print(t15)
  t17 = call return_with_finally()
  if throw jump L0
  t18 = builtin print(t17)
  t19 = call loop_with_finally()
  if throw jump L0
  t20 = int 0
  t21 = call nested_throw(t20)
  if throw jump L0
  t22 = builtin print(t21)
  t23 = int 1
  t24 = call nested_throw(t23)
  if throw jump L0
  t25 = builtin print(t24)
  t26 = call closure_throw()
  if throw jump L0
  t27 = builtin print(t26)
  return
L0:
  rethrow
function $anon_0(slots=1, params=[]):
  t0 = string "from closure"
  throw t0
  return
`)
    lower_selftest_expect_xir("concurrency_test", `function double_worker(input: Channel<integer>, output: Channel<integer>) {
    let value = input.receive()
    output.send(value * 2)
}

function shared_counter() -> integer {
    let mutable total = 0
    let inner = Channel<integer>()
    let done = Channel<integer>()
    concurrently {
        concurrently {
            total = total + 1
            total = total + 2
            inner.send(0)
        }
        inner.receive()
        done.send(total)
    }
    let result = done.receive()
    return result
}

function task_error() -> string {
    try {
        task_failure()
    } catch problem: string {
        return "caught " + problem
    }
    return "unreachable"
}

function task_failure() -> integer {
    concurrently {
        throw "task failed"
    }
    return 1
}

function main() {
    let input = Channel<integer>()
    let output = Channel<integer>()
    concurrently {
        double_worker(input, output)
    }
    input.send(21)
    print(output.receive())

    let text_channel = Channel<string>()
    concurrently {
        text_channel.send("hello")
    }
    wait for any {
        let text = text_channel.receive() => { print(text) }
    }

    let handshake = Channel<integer>()
    concurrently {
        let value = handshake.receive()
        print(value + 1)
    }
    wait for any {
        handshake.send(41) => { print("sent") }
    }

    let left = Channel<integer>()
    let right = Channel<integer>()
    concurrently { left.send(3) }
    concurrently { right.send(4) }
    let mutable sum = 0
    let mutable picks = 0
    while picks < 2 {
        wait for any {
            let x = left.receive() => { sum += x; picks += 1 }
            let y = right.receive() => { sum += y; picks += 1 }
        }
    }
    print(sum)

    print(shared_counter())
    print(task_error())
}
`, `constant initialization:
function double_worker(slots=7, params=[t0, t1]):
  t2 = channel_receive(t0)
  t3 = t2
  t4 = int 2
  t5 = t3 * t4
  channel_send(t1, t5)
  t6 = ()
  return
function shared_counter(slots=15, params=[]):
  t0 = builtin _runtime_task_group_new()
  t1 = int 0
  t2 = box(t1)
  t3 = channel_new()
  t4 = t3
  t5 = channel_new()
  t6 = t5
  t7 = closure $anon_0[t2, t4, t6]
  t8 = builtin _runtime_task_spawn(t0, t7)
  t9 = channel_receive(t6)
  t10 = t9
  t11 = t10
  t12 = builtin _runtime_task_join_all(t0)
  if throw jump L0
  return t11
  t13 = builtin _runtime_task_join_all(t0)
  if throw jump L0
  return
L0:
  t14 = builtin _runtime_task_join_all(t0)
  rethrow
function task_error(slots=9, params=[]):
  t0 = call task_failure()
  if throw jump L0
  jump L1
L0:
  t1 = get_thrown
  t2 = t1 is string
  if not t2 jump L3
  clear_throw
  t3 = t1
  t4 = string "caught "
  t5 = t4 + t3
  t6 = t5
  return t6
  jump L1
L3:
  rethrow
L1:
  t7 = string "unreachable"
  t8 = t7
  return t8
  return
function task_failure(slots=8, params=[]):
  t0 = builtin _runtime_task_group_new()
  t1 = closure $anon_1[]
  t2 = builtin _runtime_task_spawn(t0, t1)
  t3 = int 1
  t4 = t3
  t5 = builtin _runtime_task_join_all(t0)
  if throw jump L0
  return t4
  t6 = builtin _runtime_task_join_all(t0)
  if throw jump L0
  return
L0:
  t7 = builtin _runtime_task_join_all(t0)
  rethrow
function main(slots=77, params=[]):
  t0 = builtin _runtime_task_group_new()
  t1 = channel_new()
  t2 = t1
  t3 = channel_new()
  t4 = t3
  t5 = closure $anon_2[t2, t4]
  t6 = builtin _runtime_task_spawn(t0, t5)
  t7 = int 21
  channel_send(t2, t7)
  t8 = ()
  t9 = channel_receive(t4)
  t10 = builtin print(t9)
  t11 = channel_new()
  t12 = t11
  t13 = closure $anon_3[t12]
  t14 = builtin _runtime_task_spawn(t0, t13)
  t16 = builtin _runtime_channel_add_receive_offer(t12)
L0:
  t17 = builtin _runtime_channel_can_receive(t12)
  if t17 jump L3
  t18 = builtin _runtime_wait_channel_change()
  jump L0
L3:
  t19 = builtin _runtime_channel_remove_receive_offer(t12)
  t15 = channel_receive(t12)
  t20 = t15
  t21 = builtin print(t20)
  jump L1
L2:
  fail "wait for any pattern did not match"
L1:
  t22 = channel_new()
  t23 = t22
  t24 = closure $anon_4[t23]
  t25 = builtin _runtime_task_spawn(t0, t24)
  t26 = int 41
L4:
  t27 = builtin _runtime_channel_can_send(t23)
  if t27 jump L7
  t28 = builtin _runtime_wait_channel_change()
  jump L4
L7:
  channel_send(t23, t26)
  t29 = string "sent"
  t30 = builtin print(t29)
  jump L5
L6:
  fail "wait for any pattern did not match"
L5:
  t31 = channel_new()
  t32 = t31
  t33 = channel_new()
  t34 = t33
  t35 = closure $anon_5[t32]
  t36 = builtin _runtime_task_spawn(t0, t35)
  t37 = closure $anon_6[t34]
  t38 = builtin _runtime_task_spawn(t0, t37)
  t39 = int 0
  t40 = box(t39)
  t41 = int 0
  t42 = box(t41)
L8:
  t43 = box_get(t42)
  t44 = int 2
  t45 = t43 < t44
  if not t45 jump L9
  t48 = builtin _runtime_channel_add_receive_offer(t32)
  t49 = builtin _runtime_channel_add_receive_offer(t34)
L10:
  t50 = builtin _runtime_channel_can_receive(t32)
  if t50 jump L13
  t51 = builtin _runtime_channel_can_receive(t34)
  if t51 jump L14
  t52 = builtin _runtime_wait_channel_change()
  jump L10
L13:
  t53 = builtin _runtime_channel_remove_receive_offer(t32)
  t54 = builtin _runtime_channel_remove_receive_offer(t34)
  t46 = channel_receive(t32)
  t55 = t46
  t56 = box_get(t40)
  t57 = t56 + t55
  box_set(t40, t57)
  t58 = box_get(t42)
  t59 = int 1
  t60 = t58 + t59
  box_set(t42, t60)
  jump L11
L14:
  t61 = builtin _runtime_channel_remove_receive_offer(t32)
  t62 = builtin _runtime_channel_remove_receive_offer(t34)
  t47 = channel_receive(t34)
  t63 = t47
  t64 = box_get(t40)
  t65 = t64 + t63
  box_set(t40, t65)
  t66 = box_get(t42)
  t67 = int 1
  t68 = t66 + t67
  box_set(t42, t68)
  jump L11
L12:
  fail "wait for any pattern did not match"
L11:
  jump L8
L9:
  t69 = box_get(t40)
  t70 = builtin print(t69)
  t71 = call shared_counter()
  if throw jump L15
  t72 = builtin print(t71)
  t73 = call task_error()
  if throw jump L15
  t74 = builtin print(t73)
  t75 = builtin _runtime_task_join_all(t0)
  if throw jump L15
  return
L15:
  t76 = builtin _runtime_task_join_all(t0)
  rethrow
function $anon_0(slots=11, params=[t0, t1, t2]):
  t3 = builtin _runtime_task_group_new()
  t4 = closure $anon_7[t0, t1]
  t5 = builtin _runtime_task_spawn(t3, t4)
  t6 = channel_receive(t1)
  t7 = box_get(t0)
  channel_send(t2, t7)
  t8 = ()
  t9 = builtin _runtime_task_join_all(t3)
  if throw jump L0
  return
L0:
  t10 = builtin _runtime_task_join_all(t3)
  rethrow
function $anon_1(slots=1, params=[]):
  t0 = string "task failed"
  throw t0
  return
function $anon_2(slots=3, params=[t0, t1]):
  t2 = call double_worker(t0, t1)
  if throw jump L0
  return
L0:
  rethrow
function $anon_3(slots=3, params=[t0]):
  t1 = string "hello"
  channel_send(t0, t1)
  t2 = ()
  return
function $anon_4(slots=6, params=[t0]):
  t1 = channel_receive(t0)
  t2 = t1
  t3 = int 1
  t4 = t2 + t3
  t5 = builtin print(t4)
  return
function $anon_5(slots=3, params=[t0]):
  t1 = int 3
  channel_send(t0, t1)
  t2 = ()
  return
function $anon_6(slots=3, params=[t0]):
  t1 = int 4
  channel_send(t0, t1)
  t2 = ()
  return
function $anon_7(slots=10, params=[t0, t1]):
  t2 = box_get(t0)
  t3 = int 1
  t4 = t2 + t3
  box_set(t0, t4)
  t5 = box_get(t0)
  t6 = int 2
  t7 = t5 + t6
  box_set(t0, t7)
  t8 = int 0
  channel_send(t1, t8)
  t9 = ()
  return
`)
    lower_selftest_expect_xir("syntax_control_flow", `function may_fail(fail: boolean) -> integer {
    if fail then {
        throw "boom"
    }
    return 7
}

function main() {
    let mutable i = 0
    let mutable total = 0
    while i < 4 {
        i += 1
        if i == 2 then { continue }
        total += i
    }
    print(total)

    let mutable count = 0
    loop {
        count += 1
        if count >= 3 then { break }
    }
    print(count)

    let mutable labeled = 0
    outer: for x in 0 until 4 {
        for y in 0 until 4 {
            if y == 2 then { continue outer }
            if x == 3 then { break outer }
            labeled += 1
        }
    }
    print(labeled)

    try {
        print(may_fail(true))
    } catch e: string {
        print("caught:{e}")
    } finally {
        print("finally")
    }
    print(may_fail(false))
}
`, `constant initialization:
function may_fail(slots=4, params=[t0]):
  if not t0 jump L0
  t1 = string "boom"
  throw t1
L0:
  t2 = int 7
  t3 = t2
  return t3
  return
function main(slots=62, params=[]):
  t0 = int 0
  t1 = t0
  t2 = int 0
  t3 = t2
L0:
  t4 = int 4
  t5 = t1 < t4
  if not t5 jump L1
  t6 = t1
  t7 = int 1
  t8 = t6 + t7
  t1 = t8
  t9 = int 2
  t10 = t1 == t9
  if not t10 jump L2
  jump L0
L2:
  t11 = t3
  t12 = t11 + t1
  t3 = t12
  jump L0
L1:
  t13 = builtin print(t3)
  t14 = int 0
  t15 = t14
L4:
  t16 = t15
  t17 = int 1
  t18 = t16 + t17
  t15 = t18
  t19 = int 3
  t20 = t15 >= t19
  if not t20 jump L6
  jump L5
L6:
  jump L4
L5:
  t21 = builtin print(t15)
  t22 = int 0
  t23 = t22
  t24 = int 0
  t25 = int 4
  t26 = t24
L8:
  t27 = t26 < t25
  if not t27 jump L10
  t28 = int 0
  t29 = int 4
  t30 = t28
L11:
  t31 = t30 < t29
  if not t31 jump L13
  t32 = int 2
  t33 = t30 == t32
  if not t33 jump L14
  jump L9
L14:
  t34 = int 3
  t35 = t26 == t34
  if not t35 jump L16
  jump L10
L16:
  t36 = t23
  t37 = int 1
  t38 = t36 + t37
  t23 = t38
L12:
  t39 = int 1
  t40 = t30 + t39
  t30 = t40
  jump L11
L13:
L9:
  t41 = int 1
  t42 = t26 + t41
  t26 = t42
  jump L8
L10:
  t43 = builtin print(t23)
  t44 = true
  t45 = call may_fail(t44)
  if throw jump L18
  t46 = builtin print(t45)
  jump L19
L18:
  t47 = get_thrown
  t48 = t47 is string
  if not t48 jump L23
  clear_throw
  t49 = t47
  t50 = string "caught:"
  t51 = string(t49)
  t52 = concat t50 t51
  t53 = builtin print(t52)
  jump L19
L23:
  jump L22
L19:
  t54 = string "finally"
  t55 = builtin print(t54)
  jump L20
L22:
  t56 = get_thrown
  clear_throw
  t57 = string "finally"
  t58 = builtin print(t57)
  set_throw t56
  rethrow
L20:
  t59 = false
  t60 = call may_fail(t59)
  if throw jump L24
  t61 = builtin print(t60)
  return
L24:
  rethrow
`)
    lower_selftest_expect_xir("syntax_declarations", `module demo

export alias Number = integer
export newtype Score = integer
export constant ZERO = 0

export record Point {
    x: integer,
    y: integer,
    function sum(self) -> integer {
        return self.x + self.y
    }
}

export record Box<T> {
    name: string,
    value: T,
    function describe(self) -> string {
        return "{self.name}={self.value}"
    }
}

export choice Color {
    red,
    green,
    blue(brightness: integer),
}

export interface Printable {
    function show(self) -> string
    function name(self) -> string
}

function main() {
    let p: Point = Point(x: 1, y: 2)
    let p2 = Point(3, 4)
    let b = Box(value: 3, name: "v")
    let score: Score = 9
    print(p.x + p.y)
    print(p.sum())
    print(p2.sum())
    print(b.describe())
    print(Color.red)
    print(Color.green)
    print(Color.blue(brightness: 7))
    print(ZERO)
    let n: Number = 5
    print(n + score)
}
`, `record Point #0
record Box #1
choice Color #2
  variant red #0
  variant green #1
  variant blue #2
constant initialization:
  t0 = int 0
  global ZERO = t0
function main(slots=37, params=[]):
  t0 = int 1
  t1 = int 2
  t2 = record#0(t0, t1)
  t3 = t2
  t4 = int 3
  t5 = int 4
  t6 = record#0(t4, t5)
  t7 = t6
  t8 = int 3
  t9 = string "v"
  t10 = record#1(t9, t8)
  t11 = t10
  t12 = int 9
  t13 = t12
  t14 = typed_field(t3, x, record#0, 0)
  t15 = typed_field(t3, y, record#0, 1)
  t16 = t14 + t15
  t17 = builtin print(t16)
  t18 = call Point#sum(t3)
  if throw jump L0
  t19 = builtin print(t18)
  t20 = call Point#sum(t7)
  if throw jump L0
  t21 = builtin print(t20)
  t22 = call Box#describe(t11)
  if throw jump L0
  t23 = builtin print(t22)
  t24 = choice#2.0()
  t25 = builtin print(t24)
  t26 = choice#2.1()
  t27 = builtin print(t26)
  t28 = int 7
  t29 = choice#2.2(t28)
  t30 = builtin print(t29)
  t31 = global ZERO
  t32 = builtin print(t31)
  t33 = int 5
  t34 = t33
  t35 = t34 + t13
  t36 = builtin print(t35)
  return
L0:
  rethrow
function Point#sum(slots=5, params=[t0]):
  t1 = typed_field(t0, x, record#0, 0)
  t2 = typed_field(t0, y, record#0, 1)
  t3 = t1 + t2
  t4 = t3
  return t4
  return
function Box#describe(slots=9, params=[t0]):
  t1 = typed_field(t0, name, record#1, 0)
  t2 = string(t1)
  t3 = string "="
  t4 = typed_field(t0, value, record#1, 1)
  t5 = string(t4)
  t6 = concat t2 t3
  t7 = concat t6 t5
  t8 = t7
  return t8
  return
`)
    lower_selftest_expect_xir("syntax_types", `alias IntList = [integer]
alias Dict = {string: integer}
alias Callback = function(integer, string) -> boolean
alias Union = integer | string

record Entry {
    values: IntList,
}

function main() {
    let xs: IntList = [1, 2, 3]
    let d: Dict = {"a": 1, "b": 2}
    print(xs[from 0 until 2])
    print(d["a"] + d["b"])
    let x: any = 5
    if x is integer then {
        let y = x as integer
        print(y + 1)
    }
    print(3 in [1, 2, 3])
    print("b" in {"a": 1, "b": 2})
    let fn: Callback = function (n: integer, s: string) -> boolean { return n > 0 and s == "ok" }
    print(fn(2, "ok"))
    let e = Entry(values: xs)
    print(e.values[1])
}
`, `record Entry #0
constant initialization:
function main(slots=56, params=[]):
  t0 = int 1
  t1 = int 2
  t2 = int 3
  t3 = [t0, t1, t2]
  t4 = t3
  t5 = string "a"
  t6 = int 1
  t7 = string "b"
  t8 = int 2
  t9 = {t5: t6, t7: t8}
  t10 = t9
  t11 = int 0
  t12 = int 2
  t13 = t4[from t11 until t12]
  t14 = builtin print(t13)
  t15 = string "a"
  t16 = t10[t15]
  t17 = string "b"
  t18 = t10[t17]
  t19 = t16 + t18
  t20 = builtin print(t19)
  t21 = int 5
  t22 = t21
  t23 = t22 is integer
  if not t23 jump L0
  t24 = t22 as integer
  t25 = t24
  t26 = int 1
  t27 = t25 + t26
  t28 = builtin print(t27)
L0:
  t29 = int 3
  t30 = int 1
  t31 = int 2
  t32 = int 3
  t33 = [t30, t31, t32]
  t34 = t29 in t33
  t35 = builtin print(t34)
  t36 = string "b"
  t37 = string "a"
  t38 = int 1
  t39 = string "b"
  t40 = int 2
  t41 = {t37: t38, t39: t40}
  t42 = t36 in t41
  t43 = builtin print(t42)
  t44 = closure $anon_0[]
  t45 = t44
  t46 = int 2
  t47 = string "ok"
  t48 = call_closure t45(t46, t47)
  if throw jump L2
  t49 = builtin print(t48)
  t50 = record#0(t4)
  t51 = t50
  t52 = typed_field(t51, values, record#0, 0)
  t53 = int 1
  t54 = t52[t53]
  t55 = builtin print(t54)
  return
L2:
  rethrow
function $anon_0(slots=8, params=[t0, t1]):
  t2 = false
  t3 = int 0
  t4 = t0 > t3
  if not t4 jump L0
  t5 = string "ok"
  t6 = t1 == t5
  t2 = t6
L0:
  t7 = t2
  return t7
  return
`)
    lower_selftest_expect_xir("synth_constants", `constant A = 3
constant B = A + 4
constant F = 1.5
function main() {
    let x = ~A
    print(string(x) + "," + string(B) + "," + string(F))
}
`, `constant initialization:
  t0 = int 3
  global A = t0
  t1 = global A
  t2 = int 4
  t3 = t1 + t2
  global B = t3
  t4 = float 0x3ff8000000000000
  global F = t4
function main(slots=15, params=[]):
  t0 = global A
  t1 = ~ t0
  t2 = t1
  t3 = string(t2)
  t4 = string ","
  t5 = t3 + t4
  t6 = global B
  t7 = string(t6)
  t8 = t5 + t7
  t9 = string ","
  t10 = t8 + t9
  t11 = global F
  t12 = string(t11)
  t13 = t10 + t12
  t14 = builtin print(t13)
  return
`)
}

function test_asm_support() {
    lower_selftest_expect_xir("inline_and_global_asm", `asm(".globl asm_fixture_value\n.data\nasm_fixture_value:\n.quad 7\n")

function add_asm(mutable x: integer) -> integer {
    asm("addq $3, %0", outputs: [["+r", x]])
    return x
}

naked function asm_ret() -> integer {
    naked_asm("movl $9, %eax\nret")
}

function main() {
    let mutable total = 1
    asm("addq %1, %0", outputs: [["+r", total]], inputs: [["r", 5]], clobbers: ["cc"])
    print(string(total + add_asm(2) + asm_ret()))
}
`, `constant initialization:
function add_asm(slots=3, params=[t0]):
  t1 = asm "addq $3, %0" outs[+r t0] ins[] clobbers[]
  t2 = t0
  return t2
  return
function asm_ret(slots=1, params=[]):
  t0 = asm "movl $9, %eax\nret" outs[] ins[] clobbers[]
  return
function main(slots=11, params=[]):
  t0 = int 1
  t1 = t0
  t2 = int 5
  t3 = asm "addq %1, %0" outs[+r t1] ins[r t2] clobbers[cc]
  t4 = int 2
  t5 = call add_asm(t4)
  if throw jump L0
  t6 = t1 + t5
  t7 = call asm_ret()
  if throw jump L0
  t8 = t6 + t7
  t9 = string(t8)
  t10 = builtin print(t9)
  return
L0:
  rethrow
`)
    let global_prog = lower_selftest_parse_ok("global_asm_field", `asm("nop")
asm("hlt")
function main() {}
`)
    when stage1_lower_lower_program_result(global_prog) is {
        Result.ok(value: program_xir) => {
            testing.equal(program_xir.global_asm.length(), 2, "global asm count")
            testing.equal(program_xir.global_asm[0], "nop", "global asm 0")
            testing.equal(program_xir.global_asm[1], "hlt", "global asm 1")
        }
        Result.error(problem: e) => {
            testing.fail("global asm field: expected lowering to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }

    lower_selftest_expect_error("asm_naked_outside", `function main() { naked_asm("nop") }
`, 1, 19, "`naked_asm` can only be used inside a `naked function`")
    lower_selftest_expect_error("asm_operands_in_naked", `naked function f() { naked_asm("nop", clobbers: ["memory"]) }
`, 1, 22, "asm in a naked function cannot have operands or clobbers")
    lower_selftest_expect_error("asm_non_asm_naked", `naked function f() { print(1) }
`, 1, 22, "a naked function body may contain only asm statements")
    lower_selftest_expect_error("asm_empty_naked", `naked function f() {}
`, 1, 7, "a naked function needs at least one asm statement")
    lower_selftest_expect_error("asm_bad_output_constraint", `function main() { let mutable x = 0
    asm("nop", outputs: [["r", x]]) }
`, 2, 26, "an asm output constraint must start with `=` or `+`")
    lower_selftest_expect_error("asm_empty_output_constraint", `function main() { let mutable x = 0
    asm("nop", outputs: [["", x]]) }
`, 2, 26, "an asm output constraint cannot be empty")
    lower_selftest_expect_error("asm_immutable_output", `function main() { let x = 0
    asm("nop", outputs: [["=r", x]]) }
`, 2, 26, "inline asm output `x` must be declared with `let mutable`")
    lower_selftest_expect_error("asm_unknown_output", `function main() { let mutable x = 0
    asm("nop", outputs: [["=r", missing]]) }
`, 2, 26, "unknown inline asm output variable `missing`")
    lower_selftest_expect_error("asm_nonvar_output", `function main() { let mutable x = 0
    asm("nop", outputs: [["=r", 1]]) }
`, 2, 26, "an inline asm output must be a mutable variable")
    lower_selftest_expect_error("asm_empty_input_constraint", `function main() { let mutable x = 0
    asm("nop", inputs: [["", x]]) }
`, 2, 25, "an asm input constraint cannot be empty")
    lower_selftest_expect_error("asm_bad_input_type", `function main() { let mutable x = 0
    asm("nop", inputs: [["r", "str"]]) }
`, 2, 25, "an inline asm operand must be an integer, float, boolean, or character")
    lower_selftest_expect_error("asm_empty_clobber", `function main() { let mutable x = 0
    asm("nop", clobbers: ["  "]) }
`, 2, 5, "an asm clobber cannot be empty")
    lower_selftest_expect_error("asm_boxed_output", `function main() { let mutable x = 0
    let f = function () { x += 1; return x }
    asm("nop", outputs: [["=r", x]]) }
`, 3, 26, "inline asm output cannot target a captured mutable variable")
}

// ---------------------------------------------------------------- negative diagnostics

function test_negative_diagnostics() {
    lower_selftest_expect_error("assign_let", `function main() {
    let x = 1
    x = 2
}
`, 3, 5, "cannot assign to `x` because it is not declared with `let mutable`")
    lower_selftest_expect_error("unknown_name", `function main() {
    print(does_not_exist)
}
`, 2, 11, "unknown name `does_not_exist`")
    lower_selftest_expect_error("arity_missing", `function add(a: integer, b: integer) -> integer { return a + b }
function main() {
    print(add(1))
}
`, 3, 11, "missing argument `b` for function `add`")
    lower_selftest_expect_error("too_many_args", `function f(a: integer) -> integer { return a }
function main() { f(1, 2) }
`, 2, 24, "too many arguments for function `f`")
    lower_selftest_expect_error("dup_local", `function main() {
    let x = 1
    let x = 2
    print(x)
}
`, 3, 5, "`x` is already declared in this block; choose a new name or use an inner block to shadow it")
    lower_selftest_expect_error("dup_decl", `function foo() {}
function foo() {}
`, 2, 1, "`foo` is declared more than once in this module")
    lower_selftest_expect_error("bad_as", `function main() {
    let x = 1 as NoSuchType
    print(x)
}
`, 2, 13, "unknown type `NoSuchType`")
    lower_selftest_expect_error("bad_as_union", `function main() { let x = 1 as integer | string }
`, 1, 27, "`as` needs a single target type, not a union")
    lower_selftest_expect_error("const_assign", `constant K = 5
function main() { K = 6 }
`, 2, 19, "cannot assign to constant `K`")
    lower_selftest_expect_error("wrong_type", `function f(a: integer) -> integer { return a }
function main() { f("x") }
`, 2, 21, "argument `a` of function `f` expects `integer` but got `string`; use `as integer` for an explicit conversion")
    lower_selftest_expect_error("bad_variant", `choice C { a, b }
function main() { let c = C.a; when c is { C.c => {} } }
`, 2, 44, "choice `C` has no variant named `c`")
    lower_selftest_expect_error("dup_field_init", `record P { x: integer }
function main() { let p = P(x: 1, x: 2) }
`, 2, 38, "the argument for `x` of record `P` is given more than once")
    lower_selftest_expect_error("dup_record_field", `record P { x: integer, x: integer }
function main() {}
`, 1, 24, "field `x` appears twice in record `P`")
    lower_selftest_expect_error("dup_variant_field", `choice C { a(x: integer, x: integer) }
function main() {}
`, 1, 26, "field `x` appears twice in variant `C.a`")
    lower_selftest_expect_error("missing_field_init", `record P { x: integer, y: integer }
function main() { let p = P(x: 1) }
`, 2, 27, "missing argument `y` for record `P`")
    lower_selftest_expect_error("immutable_self", `record P {
    x: integer,
    function change(self) { self.x = 2 }
}
function main() {}
`, 3, 29, "this method was not declared with `mutable self`, so it cannot change `self`")
    lower_selftest_expect_error("mutating_method", `record P {
    x: integer,
    function set(self) { self.x = 2 }
}
function main() { let p = P(x: 1); p.set() }
`, 3, 26, "this method was not declared with `mutable self`, so it cannot change `self`")
    lower_selftest_expect_error("variant_pos_extra", `choice C { a }
function main() { let c = C.a; when c is { C.a(x: 1) => {} } }
`, 2, 44, "variant `C.a` has no field named `x`")
    lower_selftest_expect_error("pattern_dup", `function main() { let t = (1, 2); when t is { (x, x) => {} } }
`, 1, 47, "name `x` is bound twice in a pattern")
    lower_selftest_expect_error("bad_module_type", `function main() { let x: no_such_mod.Thing = 1 }
`, 1, 19, "unknown module `no_such_mod` in type `no_such_mod.Thing`")
    lower_selftest_expect_error("call_unknown", `function main() { no_such_fn() }
`, 1, 19, "unknown function or type `no_such_fn`")
    lower_selftest_expect_parse_error("missing_then", `function main() {
    if true { print("x") }
}
`, 2, 13,
        "expected keyword `then` here, but found `{{`")
}

function test_runtime_diagnostics() {
    let throw_source = `function main() {
    throw "oops"
}
`
    lower_selftest_expect_xir_contains("unhandled_throw", throw_source, "  throw t0\n")
    let when_source = `choice C { a, b }
function main() {
    let c = C.a
    when c is {
        C.b => { print("b") }
    }
    print("after")
}
`
    lower_selftest_expect_xir_contains("when_no_match", when_source,
        "fail \"no matching branch in `when`\"")
}

function main() {
    test_lower_codegen_fixtures()
    test_language_fixtures()
    test_asm_support()
    print("ok asm support")
    test_negative_diagnostics()
    test_runtime_diagnostics()
    print("stage1 lower selftest: all checks passed")
}
