// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/constant/value_test.go
module constant

import fmt
import go.token
import math
import math.big
import strings
import testing

let int_tests = [
    "0_123 = 0123", "0123_456 = 0123456", "1_234 = 1234", "1_234_567 = 1234567", "0X_0 = 0",
    "0X_1234 = 0x1234", "0X_CAFE_f00d = 0xcafef00d", "0o0 = 0", "0o1234 = 01234",
    "0o01234567 = 01234567", "0O0 = 0", "0O1234 = 01234", "0O01234567 = 01234567", "0o_0 = 0",
    "0o_1234 = 01234", "0o0123_4567 = 01234567", "0O_0 = 0", "0O_1234 = 01234",
    "0O0123_4567 = 01234567", "0b0 = 0", "0b1011 = 0xb", "0b00101101 = 0x2d", "0B0 = 0",
    "0B1011 = 0xb", "0B00101101 = 0x2d", "0b_0 = 0", "0b10_11 = 0xb", "0b_0010_1101 = 0x2d"
]

// The RHS operand may be a floating-point quotient n/d of two integer values n and d.
let float_tests = [
    "1_2_3. = 123.", "0_123. = 123.", "0_0e0 = 0.", "1_2_3e0 = 123.", "0_123e0 = 123.",
    "0e-0_0 = 0.", "1_2_3E+0 = 123.", "0123E1_2_3 = 123e123", "0.e+1 = 0.",
    "123.E-1_0 = 123e-10", "01_23.e123 = 123e123", ".0e-1 = .0", ".123E+10 = .123e10",
    ".0123E123 = .0123e123", "1_2_3.123 = 123.123", "0123.01_23 = 123.0123",
    "1e-1000000000 = 0", "1e+1000000000 = ?", "6e5518446744 = ?", "-6e5518446744 = ?",
    "0x0.p+0 = 0.", "0Xdeadcafe.p-10 = 0xdeadcafe/1024",
    "0x1234.P84 = 0x1234000000000000000000000", "0x.1p-0 = 1/16",
    "0X.deadcafep4 = 0xdeadcafe/0x10000000", "0x.1234P+12 = 0x1234/0x10", "0x0p0 = 0.",
    "0Xdeadcafep+1 = 0x1bd5b95fc", "0x1234P-10 = 0x1234/1024", "0x0.0p0 = 0.",
    "0Xdead.cafep+1 = 0x1bd5b95fc/0x10000", "0x12.34P-10 = 0x1234/0x40000",
    "0Xdead_cafep+1 = 0xdeadcafep+1", "0x_1234P-10 = 0x1234p-10",
    "0X_dead_cafe.p-10 = 0xdeadcafe.p-10", "0x12_34.P1_2_3 = 0x1234.p123"
]

let imag_tests = [
    "1_234i = 1234i", "1_234_567i = 1234567i", "0.i = 0i", "123.i = 123i", "0123.i = 123i",
    "0.e+1i = 0i", "123.E-1_0i = 123e-10i", "01_23.e123i = 123e123i", "1e-1000000000i = 0i",
    "1e+1000000000i = ?", "6e5518446744i = ?", "-6e5518446744i = ?"
]

function test_numbers_inner(mutable t: &testing::T, kind: token::Token, tests: [string]) {
    for test in tests {
        let a = strings::split(test, " = ")
        if a.length() != 2 {
            t.common.errorf("invalid test case: %s", test)
            continue
        }
        let x = make_from_literal(a[0], kind, 0)
        let mutable y: Value = nil
        if a[1] == "?" {
            y = make_unknown()
        } else {
            {
                let (ns, ds, ok) = strings::cut(a[1], "/")
                if ok and kind == token::FLOAT {
                    let n = make_from_literal(ns, token::INT, 0)
                    let d = make_from_literal(ds, token::INT, 0)
                    y = binary_op(n, token::QUO, d)
                } else {
                    y = make_from_literal(a[1], kind, 0)
                }
            }
            if y.kind() == UNKNOWN {
                panic(fmt::sprintf("invalid test case: %s %d", test, y.kind()))
            }
        }
        let xk = x.kind()
        let yk = y.kind()
        if xk != yk {
            t.common.errorf("%s: got kind %d != %d", test, xk, yk)
            continue
        }
        if yk == UNKNOWN {
            continue
        }
        if not compare(x, token::EQL, y) {
            t.common.errorf("%s: %s != %s", test, x, y)
        }
    }
}

// test_numbers verifies that differently written literals
// representing the same number do have the same value.
export function test_numbers(t: &testing::T) {
    test_numbers_inner(t, token::INT, int_tests)
    test_numbers_inner(t, token::FLOAT, float_tests)
    test_numbers_inner(t, token::IMAG, imag_tests)
}

let op_tests = [
    "+ 0 = 0", "+ ? = ?", "- 1 = -1", "- ? = ?", "^ 0 = -1", "^ ? = ?", "! true = false",
    "! false = true", "! ? = ?", "\"\" + \"\" = \"\"", "\"foo\" + \"\" = \"foo\"",
    "\"\" + \"bar\" = \"bar\"", "\"foo\" + \"bar\" = \"foobar\"", "0 + 0 = 0", "0 + 0.1 = 0.1",
    "0 + 0.1i = 0.1i", "0.1 + 0.9 = 1", "1e100 + 1e100 = 2e100", "? + 0 = ?", "0 + ? = ?",
    "0 - 0 = 0", "0 - 0.1 = -0.1", "0 - 0.1i = -0.1i", "1e100 - 1e100 = 0", "? - 0 = ?",
    "0 - ? = ?", "0 * 0 = 0", "1 * 0.1 = 0.1", "1 * 0.1i = 0.1i", "1i * 1i = -1", "? * 0 = ?",
    "0 * ? = ?", "0 * 1e+1000000000 = ?", "0 / 0 = \"division_by_zero\"", "10 / 2 = 5",
    "5 / 3 = 5/3", "5i / 3i = 5/3", "? / 0 = ?", "0 / ? = ?", "0 * 1e+1000000000i = ?",
    "0 % 0 = \"runtime_error:_integer_divide_by_zero\"", "10 % 3 = 1", "? % 0 = ?",
    "0 % ? = ?", "0 & 0 = 0", "12345 & 0 = 0", "0xff & 0xf = 0xf", "? & 0 = ?", "0 & ? = ?",
    "0 | 0 = 0", "12345 | 0 = 12345", "0xb | 0xa0 = 0xab", "? | 0 = ?", "0 | ? = ?",
    "0 ^ 0 = 0", "1 ^ -1 = -2", "? ^ 0 = ?", "0 ^ ? = ?", "0 &^ 0 = 0", "0xf &^ 1 = 0xe",
    "1 &^ 0xf = 0", "0 << 0 = 0", "1 << 10 = 1024", "0 >> 0 = 0", "1024 >> 10 == 1",
    "? << 0 == ?", "? >> 10 == ?", "false == false = true", "false == true = false",
    "true == false = false", "true == true = true", "false != false = false",
    "false != true = true", "true != false = true", "true != true = false",
    "\"foo\" == \"bar\" = false", "\"foo\" != \"bar\" = true", "\"foo\" < \"bar\" = false",
    "\"foo\" <= \"bar\" = false", "\"foo\" > \"bar\" = true", "\"foo\" >= \"bar\" = true",
    "0 == 0 = true", "0 != 0 = false", "0 < 10 = true", "10 <= 10 = true", "0 > 10 = false",
    "10 >= 10 = true", "1/123456789 == 1/123456789 == true",
    "1/123456789 != 1/123456789 == false", "1/123456789 < 1/123456788 == true",
    "1/123456788 <= 1/123456789 == false", "0.11 > 0.11 = false", "0.11 >= 0.11 = true",
    "? == 0 = false", "? != 0 = false", "? < 10 = false", "? <= 10 = false", "? > 10 = false",
    "? >= 10 = false", "0 == ? = false", "0 != ? = false", "0 < ? = false", "10 <= ? = false",
    "0 > ? = false", "10 >= ? = false"
]

export function test_ops(mutable t: &testing::T) {
    for test in op_tests {
        let a = strings::split(test, " ")
        let mutable i = 0
        let mutable x: Value = nil
        let mutable x0: Value = nil
        when a.length() is {
            4 => {
            }
            5 => {
                (x, x0) = (val_inner(a[0]), val_inner(a[0]))
                i = 1
            }
            _ => {
                t.common.errorf("invalid test case: %s", test)
                continue
            }
        }
        let (op, ok) = optab[a[i]]
        if not ok {
            panic("missing optab entry for " + a[i])
        }
        let y = val_inner(a[i + 1])
        let y0 = val_inner(a[i + 1])
        let got = do_op(x, op, y)
        let want = val_inner(a[i + 3])
        if not eql(got, want) {
            t.common.errorf("%s: got %s; want %s", test, got, want)
            continue
        }
        if x0 != nil and not eql(x, x0) {
            t.common.errorf("%s: x changed to %s", test, x)
            continue
        }
        if not eql(y, y0) {
            t.common.errorf("%s: y changed to %s", test, y)
            continue
        }
    }
}

function eql(x: Value, y: Value) -> boolean {
    let (_, ux) = try_as<UnknownVal>(x)
    let (_, uy) = try_as<UnknownVal>(y)
    if ux or uy {
        return ux == uy
    }
    return compare(x, token::EQL, y)
}

let xxx = strings::repeat("x", 68)

let issue14262 = "\"بموجب الشروط التالية نسب المصنف — يجب عليك أن تنسب العمل بالطريقة التي تحددها المؤلف أو المرخص (ولكن ليس بأي حال من الأحوال أن توحي وتقترح بتحول أو استخدامك للعمل).  المشاركة على قدم المساواة — إذا كنت يعدل ، والتغيير ، أو الاستفادة من هذا العمل ، قد ينتج عن توزيع العمل إلا في ظل تشابه او تطابق فى واحد لهذا الترخيص.\""

let string_tests: [struct { input: string, short: string, exact: string }] = [
    struct { input: string, short: string, exact: string } { input: "", short: "unknown", exact: "unknown" },
    struct { input: string, short: string, exact: string } { input: "0x", short: "unknown", exact: "unknown" },
    struct { input: string, short: string, exact: string } { input: "'", short: "unknown", exact: "unknown" },
    struct { input: string, short: string, exact: string } { input: "1f0", short: "unknown", exact: "unknown" },
    struct { input: string, short: string, exact: string } { input: "unknown", short: "unknown", exact: "unknown" },
    struct { input: string, short: string, exact: string } { input: "true", short: "true", exact: "true" },
    struct { input: string, short: string, exact: string } { input: "false", short: "false", exact: "false" },
    struct { input: string, short: string, exact: string } { input: "\"\"", short: "\"\"", exact: "\"\"" },
    struct { input: string, short: string, exact: string } { input: "\"foo\"", short: "\"foo\"", exact: "\"foo\"" },
    struct { input: string, short: string, exact: string } { input: "\"" + xxx + "xx\"", short: "\"" + xxx + "xx\"", exact: "\"" + xxx + "xx\"" },
    struct { input: string, short: string, exact: string } { input: "\"" + xxx + "xxx\"", short: "\"" + xxx + "...", exact: "\"" + xxx + "xxx\"" },
    struct { input: string, short: string, exact: string } { input: "\"" + xxx + xxx + "xxx\"", short: "\"" + xxx + "...", exact: "\"" + xxx + xxx + "xxx\"" },
    struct { input: string, short: string, exact: string } { input: issue14262, short: "\"بموجب الشروط التالية نسب المصنف — يجب عليك أن تنسب العمل بالطريقة ال...", exact: issue14262 },
    struct { input: string, short: string, exact: string } { input: "0", short: "0", exact: "0" },
    struct { input: string, short: string, exact: string } { input: "-1", short: "-1", exact: "-1" },
    struct { input: string, short: string, exact: string } { input: "12345", short: "12345", exact: "12345" },
    struct { input: string, short: string, exact: string } { input: "-12345678901234567890", short: "-12345678901234567890", exact: "-12345678901234567890" },
    struct { input: string, short: string, exact: string } { input: "12345678901234567890", short: "12345678901234567890", exact: "12345678901234567890" },
    struct { input: string, short: string, exact: string } { input: "0.", short: "0", exact: "0" },
    struct { input: string, short: string, exact: string } { input: "-0.0", short: "0", exact: "0" },
    struct { input: string, short: string, exact: string } { input: "10.0", short: "10", exact: "10" },
    struct { input: string, short: string, exact: string } { input: "2.1", short: "2.1", exact: "21/10" },
    struct { input: string, short: string, exact: string } { input: "-2.1", short: "-2.1", exact: "-21/10" },
    struct { input: string, short: string, exact: string } { input: "1e9999", short: "1e+9999", exact: "0x.f8d4a9da224650a8cb2959e10d985ad92adbd44c62917e608b1f24c0e1b76b6f61edffeb15c135a4b601637315f7662f325f82325422b244286a07663c9415d2p+33216" },
    struct { input: string, short: string, exact: string } { input: "1e-9999", short: "1e-9999", exact: "0x.83b01ba6d8c0425eec1b21e96f7742d63c2653ed0a024cf8a2f9686df578d7b07d7a83d84df6a2ec70a921d1f6cd5574893a7eda4d28ee719e13a5dce2700759p-33215" },
    struct { input: string, short: string, exact: string } { input: "2.71828182845904523536028747135266249775724709369995957496696763", short: "2.71828", exact: "271828182845904523536028747135266249775724709369995957496696763/100000000000000000000000000000000000000000000000000000000000000" },
    struct { input: string, short: string, exact: string } { input: "0e9999999999", short: "0", exact: "0" },
    struct { input: string, short: string, exact: string } { input: "-6e-1886451601", short: "0", exact: "0" },
    struct { input: string, short: string, exact: string } { input: "0i", short: "(0 + 0i)", exact: "(0 + 0i)" },
    struct { input: string, short: string, exact: string } { input: "-0i", short: "(0 + 0i)", exact: "(0 + 0i)" },
    struct { input: string, short: string, exact: string } { input: "10i", short: "(0 + 10i)", exact: "(0 + 10i)" },
    struct { input: string, short: string, exact: string } { input: "-10i", short: "(0 + -10i)", exact: "(0 + -10i)" },
    struct { input: string, short: string, exact: string } { input: "1e9999i", short: "(0 + 1e+9999i)", exact: "(0 + 0x.f8d4a9da224650a8cb2959e10d985ad92adbd44c62917e608b1f24c0e1b76b6f61edffeb15c135a4b601637315f7662f325f82325422b244286a07663c9415d2p+33216i)" }
]

export function test_string(mutable t: &testing::T) {
    for test in string_tests {
        let x = val_inner(test.input)
        {
            let got = x.string()
            if got != test.short {
                t.common.errorf("%s: got %q; want %q as short string", test.input, got, test.short)
            }
        }
        {
            let got = x.exact_string()
            if got != test.exact {
                t.common.errorf("%s: got %q; want %q as exact string", test.input, got, test.exact)
            }
        }
    }
}

export function test_string_len(mutable t: &testing::T) {
    let tests: [struct { x: Value, want: int64 }] = [
        struct { x: Value, want: int64 } { x: make_unknown(), want: 0 },
        struct { x: Value, want: int64 } { x: val_inner("\"\""), want: 0 },
        struct { x: Value, want: int64 } { x: val_inner("\"foo\""), want: 3 },
        struct { x: Value, want: int64 } { x: val_inner("\"世界\""), want: 6 },
        struct { x: Value, want: int64 } { x: binary_op(val_inner("\"foo\""), token::ADD, val_inner("\"bar\"")), want: 6 },
        struct { x: Value, want: int64 } { x: binary_op(val_inner("\"世界\""), token::ADD, val_inner("\"!\"")), want: 7 },
        struct { x: Value, want: int64 } { x: binary_op(val_inner("\"a\""), token::ADD, binary_op(val_inner("\"b\""), token::ADD, val_inner("\"c\""))), want: 3 }
    ]
    for test in tests {
        {
            let got = string_len(test.x)
            if got != test.want {
                t.common.errorf("StringLen(%v): got %d; want %d", test.x, got, test.want)
            }
        }
    }
}

function val_inner(mutable lit: string) -> Value {
    if lit.length() == 0 {
        return make_unknown()
    }
    when lit is {
        "?" => {
            return make_unknown()
        }
        "true" => {
            return make_bool(true)
        }
        "false" => {
            return make_bool(false)
        }
    }
    {
        let (as, bs, ok) = strings::cut(lit, "/")
        if ok {
            let a = make_from_literal(as, token::INT, 0)
            let b = make_from_literal(bs, token::INT, 0)
            return binary_op(a, token::QUO, b)
        }
    }
    let mutable tok = token::INT
    {
        let first = lit[0]
        let last = lit[lit.length() - 1]
        when {
            first == '"' or first == '`' => {
                tok = token::STRING
                lit = strings::replace_all(lit, "_", " ")
            }
            first == '\'' => {
                tok = token::CHAR
            }
            last == 'i' => {
                tok = token::IMAG
            }
            _ => {
                if not strings::has_prefix(lit, "0x") and strings::contains_any(lit, "./Ee") {
                    tok = token::FLOAT
                }
            }
        }
    }
    return make_from_literal(lit, tok, 0)
}

let optab = {
    "!": token::NOT,
    "+": token::ADD,
    "-": token::SUB,
    "*": token::MUL,
    "/": token::QUO,
    "%": token::REM,
    "<<": token::SHL,
    ">>": token::SHR,
    "&": token::AND,
    "|": token::OR,
    "^": token::XOR,
    "&^": token::AND_NOT,
    "==": token::EQL,
    "!=": token::NEQ,
    "<": token::LSS,
    "<=": token::LEQ,
    ">": token::GTR,
    ">=": token::GEQ,
}

function panic_handler(mutable v: &Value) {
    when recover() is {
        nil => {
        }
        string as p => {
            *v = make_string(p)
        }
        Error as p => {
            *v = make_string(p.error())
        }
        _ => {
            panic(p)
        }
    }
}

function do_op(x: Value, op: token::Token, y: Value) -> Value {
    let mutable z: Value = nil
    defer panic_handler(&z)
    if x == nil {
        return unary_op(op, y, 0)
    }
    when op is {
        token::EQL | token::NEQ | token::LSS | token::LEQ | token::GTR | token::GEQ => {
            return make_bool(compare(x, op, y))
        }
        token::SHL | token::SHR => {
            let (s, _) = int64_val(y)
            return shift(x, op, s as uint)
        }
        _ => {
            return binary_op(x, op, y)
        }
    }
}

let frac_tests = ["0", "1", "-1", "1.2", "-0.991", "2.718281828", "3.14159265358979323e-10", "1e100", "1e1000"]

export function test_fractions(mutable t: &testing::T) {
    for test in frac_tests {
        let x = val_inner(test)
        let q = binary_op(num(x), token::QUO, denom(x))
        let got = q.string()
        let want = x.string()
        if got != want {
            t.common.errorf("%s: got quotient %s, want %s", x, got, want)
        }
    }
}

let bytes_tests = ["0", "1", "123456789", "123456789012345678901234567890123456789012345678901234567890"]

export function test_bytes(mutable t: &testing::T) {
    for test in bytes_tests {
        let x = val_inner(test)
        let bytes = bytes(x)
        if sign(x) == 0 and bytes.length() != 0 {
            t.common.errorf("%s: got %v; want empty byte slice", test, bytes)
        }
        {
            let n = bytes.length()
            if n > 0 and bytes[n - 1] == 0 {
                t.common.errorf("%s: got %v; want no leading 0 byte", test, bytes)
            }
        }
        {
            let got = make_from_bytes(bytes)
            if not eql(got, x) {
                t.common.errorf("%s: got %s; want %s (bytes = %v)", test, got, x, bytes)
            }
        }
    }
}

export function test_unknown(mutable t: &testing::T) {
    let u = make_unknown()
    let values: [Value] = [
        u, make_bool(false), make_string(""), make_int64(1),
        make_from_literal("''", token::CHAR, 0),
        make_from_literal("-1234567890123456789012345678901234567890", token::INT, 0),
        make_float64(1.2), make_imag(make_float64(1.2))
    ]
    for val in values {
        let mutable x = val
        let mutable y = u
        for i in 0..<([integer; 2])::zero().length() {
            if i == 1 {
                (x, y) = (y, x)
            }
            {
                let got = binary_op(x, token::ADD, y)
                if got.kind() != UNKNOWN {
                    t.common.errorf("%s + %s: got %s; want %s", x, y, got, u)
                }
            }
            {
                let got = compare(x, token::EQL, y)
                if got {
                    t.common.errorf("%s == %s: got true; want false", x, y)
                }
            }
            {
                let got = compare(x, token::NEQ, y)
                if got {
                    t.common.errorf("%s != %s: got true; want false", x, y)
                }
            }
        }
    }
}

export function test_make_float64(mutable t: &testing::T) {
    let zero: float = 0.0
    for arg in [-math::MAX_FLOAT32, -10, -0.5, -zero, zero, 1, 10, 123456789.87654321e-23, 1e10, math::MAX_FLOAT64] {
        let val = make_float64(arg)
        if val.kind() != FLOAT {
            t.common.errorf("%v: got kind = %d; want %d", arg, val.kind(), FLOAT)
        }
        let (got, exact) = float64_val(val)
        if not exact or math::float64bits(got) != math::float64bits(arg + 0) {
            t.common.errorf("%v: got %v (exact = %v)", arg, got, exact)
        }
    }
    for sign in 0..<[-1, 1].length() {
        let arg = math::inf(sign)
        let val = make_float64(arg)
        if val.kind() != UNKNOWN {
            t.common.errorf("%v: got kind = %d; want %d", arg, val.kind(), UNKNOWN)
        }
    }
}

struct MakeTestCase {
    kind: Kind,
    arg: any,
    want: any,
}

function dup(k: Kind, x: any) -> MakeTestCase {
    return MakeTestCase { kind: k, arg: x, want: x }
}

export function test_make(mutable t: &testing::T) {
    for test in [
        MakeTestCase { kind: BOOL, arg: false, want: false },
        MakeTestCase { kind: STRING, arg: "hello", want: "hello" },
        MakeTestCase { kind: INT, arg: 1 as int64, want: 1 as int64 },
        MakeTestCase { kind: INT, arg: big::new_int(10), want: 10 as int64 },
        MakeTestCase { kind: INT, arg: (&big::Int {}).lsh(big::new_int(1), 62), want: (1 << 62) as int64 },
        dup(INT, (&big::Int {}).lsh(big::new_int(1), 63)),
        MakeTestCase { kind: FLOAT, arg: big::new_float(0), want: float_val0.val },
        dup(FLOAT, big::new_float(2.0)), dup(FLOAT, big::new_rat(1, 3))
    ] {
        let val = make(test.arg)
        let got = val(val)
        if val.kind() != test.kind or got != test.want {
            t.common.errorf("got %v (%T, kind = %d); want %v (%T, kind = %d)", got, got, val.kind(), test.want, test.want, test.kind)
        }
    }
}

export function benchmark_string_add(mutable b: &testing::B) {
    {
        let mutable size = 1
        while size <= 65536 {
            b.run(fmt::sprint(size), function(mutable b: &testing::B) {
                b.report_allocs()
                let mutable n = 0 as int64
                {
                    let mutable i = 0
                    while i < b.n {
                        let x = make_string(strings::repeat("x", 100))
                        let mutable y = x
                        {
                            let mutable j = 0
                            while j < size - 1 {
                                y = binary_op(y, token::ADD, x)
                                j += 1
                            }
                        }
                        n += string_val(y).length() as int64
                        i += 1
                    }
                }
                if n != (b.n as int64) * (size as int64) * 100 {
                    b.common.fatalf("bad string %d != %d", n, (b.n as int64) * (size as int64) * 100)
                }
            })
            size *= 4
        }
    }
}

let bit_len_tests: [struct { val: int64, want: integer }] = [
    struct { val: int64, want: integer } { val: 0, want: 0 },
    struct { val: int64, want: integer } { val: 1, want: 1 },
    struct { val: int64, want: integer } { val: -16, want: 5 },
    struct { val: int64, want: integer } { val: 1 << 61, want: 62 },
    struct { val: int64, want: integer } { val: 1 << 62, want: 63 },
    struct { val: int64, want: integer } { val: -1 << 62, want: 63 },
    struct { val: int64, want: integer } { val: -1 << 63, want: 64 }
]

export function test_bit_len(mutable t: &testing::T) {
    for test in bit_len_tests {
        {
            let got = bit_len(make_int64(test.val))
            if got != test.want {
                t.common.errorf("%v: got %v, want %v", test.val, got, test.want)
            }
        }
    }
}
