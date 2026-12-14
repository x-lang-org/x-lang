// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/js_test.go
module template

import errors
import math
import strings
import testing

export function test_next_js_ctx(mutable t: &testing::T) {
    let tests: [struct { js_ctx: JsCtx, s: string }] = [
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: ";" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "}" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: ")" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "]" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "(" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "[" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "{" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "=" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "+=" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "*=" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "*" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "!" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "+" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "-" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "--" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "++" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "x--" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "x---" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "return" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "return " },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "return\t" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "return\n" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "return\u2028" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "yield" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "x.yield" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "x?.yield" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "x.\nyield" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "x.in" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "x" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "x " },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "x\t" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "x\n" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "x\u2028" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "preturn" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "0" },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_DIV_OP, s: "0." },
        struct { js_ctx: JsCtx, s: string } { js_ctx: JS_CTX_REGEXP, s: "=\u00A0" }
    ]
    for test in tests {
        {
            let ctx = next_js_ctx(test.s as [byte], JS_CTX_REGEXP)
            if ctx != test.js_ctx {
                t.common.errorf("%q: want %s got %s", test.s, test.js_ctx, ctx)
            }
        }
        {
            let ctx = next_js_ctx(test.s as [byte], JS_CTX_DIV_OP)
            if ctx != test.js_ctx {
                t.common.errorf("%q: want %s got %s", test.s, test.js_ctx, ctx)
            }
        }
    }
    if next_js_ctx("   " as [byte], JS_CTX_REGEXP) != JS_CTX_REGEXP {
        t.common.error("Blank tokens")
    }
    if next_js_ctx("   " as [byte], JS_CTX_DIV_OP) != JS_CTX_DIV_OP {
        t.common.error("Blank tokens")
    }
}

struct JsonErrType {}

export function (e: &JsonErrType).marshal_json() -> ([byte], Error) {
    return (nil, errors::new("a */ b <script c </script d <!-- e <sCrIpT f </sCrIpT"))
}

export function test_js_val_escaper(mutable t: &testing::T) {
    let tests: [struct { x: any, js: string, skip_nest: boolean }] = [
        struct { x: any, js: string, skip_nest: boolean } { x: 42 as integer, js: " 42 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 42 as uint, js: " 42 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 42 as int16, js: " 42 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 42 as uint16, js: " 42 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: (-42) as int32, js: " -42 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 42 as uint32, js: " 42 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: (-42) as int16, js: " -42 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 42 as uint16, js: " 42 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: (-42) as int64, js: " -42 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 42 as uint64, js: " 42 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: (1 as uint64) << 53, js: " 9007199254740992 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: ((1 as uint64) << 53) + 1, js: " 9007199254740993 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 1.0 as float32, js: " 1 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: (-1.0) as float32, js: " -1 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 0.5 as float32, js: " 0.5 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: (-0.5) as float32, js: " -0.5 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: (1.0 as float32) / (256 as float32), js: " 0.00390625 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 0 as float32, js: " 0 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: math::copysign(0, -1), js: " -0 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 1.0 as float, js: " 1 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: (-1.0) as float, js: " -1 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 0.5 as float, js: " 0.5 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: (-0.5) as float, js: " -0.5 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: 0 as float, js: " 0 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: math::copysign(0, -1), js: " -0 ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: "", js: "\"\"", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: "foo", js: "\"foo\"", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: "\r\n\u2028\u2029", js: "\"\\r\\n\\u2028\\u2029\"", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: "\t\x0b", js: "\"\\t\\u000b\"", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: struct { export x: integer, export y: integer } { x: 1, y: 2 }, js: "{\"X\":1,\"Y\":2}", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: [], js: "[]", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: [42, "foo", nil], js: "[42,\"foo\",null]", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: ["<!--", "</script>", "-->"], js: "[\"\\u003c!--\",\"\\u003c/script\\u003e\",\"--\\u003e\"]", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: "<!--", js: "\"\\u003c!--\"", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: "-->", js: "\"--\\u003e\"", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: "<![CDATA[", js: "\"\\u003c![CDATA[\"", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: "]]>", js: "\"]]\\u003e\"", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: "</script", js: "\"\\u003c/script\"", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: "\U0001D11E", js: "\"\U0001D11E\"", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: nil, js: " null ", skip_nest: false },
        struct { x: any, js: string, skip_nest: boolean } { x: &JsonErrType {}, js: " /* json: error calling MarshalJSON for type *template.jsonErrType: a * / b \\x3Cscript c \\x3C/script d \\x3C!-- e \\x3Cscript f \\x3C/script */null ", skip_nest: true }
    ]
    for test in tests {
        {
            let js = js_val_escaper(test.x)
            if js != test.js {
                t.common.errorf("%+v: want\n\t%q\ngot\n\t%q", test.x, test.js, js)
            }
        }
        if test.skip_nest {
            continue
        }
        let a: [any] = [test.x]
        let want = "[" + strings::trim_space(test.js) + "]"
        {
            let js = js_val_escaper(a)
            if js != want {
                t.common.errorf("%+v: want\n\t%q\ngot\n\t%q", a, want, js)
            }
        }
    }
}

export function test_js_str_escaper(mutable t: &testing::T) {
    let tests: [struct { x: any, esc: string }] = [
        struct { x: any, esc: string } { x: "", esc: "" },
        struct { x: any, esc: string } { x: "foo", esc: "foo" },
        struct { x: any, esc: string } { x: "\u0000", esc: "\\u0000" },
        struct { x: any, esc: string } { x: "\t", esc: "\\t" },
        struct { x: any, esc: string } { x: "\n", esc: "\\n" },
        struct { x: any, esc: string } { x: "\r", esc: "\\r" },
        struct { x: any, esc: string } { x: "\u2028", esc: "\\u2028" },
        struct { x: any, esc: string } { x: "\u2029", esc: "\\u2029" },
        struct { x: any, esc: string } { x: "\\", esc: "\\\\" },
        struct { x: any, esc: string } { x: "\\n", esc: "\\\\n" },
        struct { x: any, esc: string } { x: "foo\r\nbar", esc: "foo\\r\\nbar" },
        struct { x: any, esc: string } { x: "\"", esc: "\\u0022" },
        struct { x: any, esc: string } { x: "'", esc: "\\u0027" },
        struct { x: any, esc: string } { x: "&amp;", esc: "\\u0026amp;" },
        struct { x: any, esc: string } { x: "</script>", esc: "\\u003c\\/script\\u003e" },
        struct { x: any, esc: string } { x: "<![CDATA[", esc: "\\u003c![CDATA[" },
        struct { x: any, esc: string } { x: "]]>", esc: "]]\\u003e" },
        struct { x: any, esc: string } { x: "<!--", esc: "\\u003c!--" },
        struct { x: any, esc: string } { x: "-->", esc: "--\\u003e" },
        struct { x: any, esc: string } { x: "+ADw-script+AD4-alert(1)+ADw-/script+AD4-", esc: "\\u002bADw-script\\u002bAD4-alert(1)\\u002bADw-\\/script\\u002bAD4-" },
        struct { x: any, esc: string } { x: "foo\xA0bar", esc: "foo\xA0bar" },
        struct { x: any, esc: string } { x: "foo\xed\xa0\x80bar", esc: "foo\xed\xa0\x80bar" }
    ]
    for test in tests {
        let esc = js_str_escaper(test.x)
        if esc != test.esc {
            t.common.errorf("%q: want %q got %q", test.x, test.esc, esc)
        }
    }
}

export function test_js_regexp_escaper(mutable t: &testing::T) {
    let tests: [struct { x: any, esc: string }] = [
        struct { x: any, esc: string } { x: "", esc: "(?:)" },
        struct { x: any, esc: string } { x: "foo", esc: "foo" },
        struct { x: any, esc: string } { x: "\u0000", esc: "\\u0000" },
        struct { x: any, esc: string } { x: "\t", esc: "\\t" },
        struct { x: any, esc: string } { x: "\n", esc: "\\n" },
        struct { x: any, esc: string } { x: "\r", esc: "\\r" },
        struct { x: any, esc: string } { x: "\u2028", esc: "\\u2028" },
        struct { x: any, esc: string } { x: "\u2029", esc: "\\u2029" },
        struct { x: any, esc: string } { x: "\\", esc: "\\\\" },
        struct { x: any, esc: string } { x: "\\n", esc: "\\\\n" },
        struct { x: any, esc: string } { x: "foo\r\nbar", esc: "foo\\r\\nbar" },
        struct { x: any, esc: string } { x: "\"", esc: "\\u0022" },
        struct { x: any, esc: string } { x: "'", esc: "\\u0027" },
        struct { x: any, esc: string } { x: "&amp;", esc: "\\u0026amp;" },
        struct { x: any, esc: string } { x: "</script>", esc: "\\u003c\\/script\\u003e" },
        struct { x: any, esc: string } { x: "<![CDATA[", esc: "\\u003c!\\[CDATA\\[" },
        struct { x: any, esc: string } { x: "]]>", esc: "\\]\\]\\u003e" },
        struct { x: any, esc: string } { x: "<!--", esc: "\\u003c!\\-\\-" },
        struct { x: any, esc: string } { x: "-->", esc: "\\-\\-\\u003e" },
        struct { x: any, esc: string } { x: "*", esc: "\\*" },
        struct { x: any, esc: string } { x: "+", esc: "\\u002b" },
        struct { x: any, esc: string } { x: "?", esc: "\\?" },
        struct { x: any, esc: string } { x: "[](){}", esc: "\\[\\]\\(\\)\\{\\}" },
        struct { x: any, esc: string } { x: "$foo|x.y", esc: "\\$foo\\|x\\.y" },
        struct { x: any, esc: string } { x: "x^y", esc: "x\\^y" }
    ]
    for test in tests {
        let esc = js_regexp_escaper(test.x)
        if esc != test.esc {
            t.common.errorf("%q: want %q got %q", test.x, test.esc, esc)
        }
    }
}

export function test_escapers_on_lower7_and_select_high_codepoints(mutable t: &testing::T) {
    let input = "\x00\x01\x02\x03\x04\x05\x06\x07\x08\t\n\x0b\x0c\r\x0e\x0f" + "\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f" + " !\"#$%&'()*+,-./" + "0123456789:;<=>?" + "@ABCDEFGHIJKLMNO" + "PQRSTUVWXYZ[\\]^_" + "`abcdefghijklmno" + "pqrstuvwxyz{|}~\x7f" + "\u00A0\u0100\u2028\u2029\ufeff\U0001D11E"
    let tests: [struct { name: string, escaper: ([any]) -> string, escaped: string }] = [struct { name: string, escaper: ([any]) -> string, escaped: string } { name: "jsStrEscaper", escaper: js_str_escaper, escaped: "\\u0000\\u0001\\u0002\\u0003\\u0004\\u0005\\u0006\\u0007" + "\\u0008\\t\\n\\u000b\\f\\r\\u000e\\u000f" + "\\u0010\\u0011\\u0012\\u0013\\u0014\\u0015\\u0016\\u0017" + "\\u0018\\u0019\\u001a\\u001b\\u001c\\u001d\\u001e\\u001f" + " !\\u0022#$%\\u0026\\u0027()*\\u002b,-.\\/" + "0123456789:;\\u003c=\\u003e?" + "@ABCDEFGHIJKLMNO" + "PQRSTUVWXYZ[\\\\]^_" + "\\u0060abcdefghijklmno" + "pqrstuvwxyz{|}~\u007f" + "\u00A0\u0100\\u2028\\u2029\ufeff\U0001D11E" }, struct { name: string, escaper: ([any]) -> string, escaped: string } { name: "jsRegexpEscaper", escaper: js_regexp_escaper, escaped: "\\u0000\\u0001\\u0002\\u0003\\u0004\\u0005\\u0006\\u0007" + "\\u0008\\t\\n\\u000b\\f\\r\\u000e\\u000f" + "\\u0010\\u0011\\u0012\\u0013\\u0014\\u0015\\u0016\\u0017" + "\\u0018\\u0019\\u001a\\u001b\\u001c\\u001d\\u001e\\u001f" + " !\\u0022#\\$%\\u0026\\u0027\\(\\)\\*\\u002b,\\-\\.\\/" + "0123456789:;\\u003c=\\u003e\\?" + "@ABCDEFGHIJKLMNO" + "PQRSTUVWXYZ\\[\\\\\\]\\^_" + "`abcdefghijklmno" + "pqrstuvwxyz\\{\\|\\}~" + "\u007f" + "\u00A0\u0100\\u2028\\u2029\ufeff\U0001D11E" }]
    for test in tests {
        {
            let s = test.escaper(input)
            if s != test.escaped {
                t.common.errorf("%s once: want\n\t%q\ngot\n\t%q", test.name, test.escaped, s)
                continue
            }
        }
        let mutable buf = strings::Builder {}
        for c in input {
            buf.write_string(test.escaper(c as string))
        }
        {
            let s = buf.string()
            if s != test.escaped {
                t.common.errorf("%s rune-wise: want\n\t%q\ngot\n\t%q", test.name, test.escaped, s)
                continue
            }
        }
    }
}

export function test_is_js_mime_type(mutable t: &testing::T) {
    let tests: [struct { in: string, out: boolean }] = [
        struct { in: string, out: boolean } { in: "application/javascript;version=1.8", out: true },
        struct { in: string, out: boolean } { in: "application/javascript;version=1.8;foo=bar", out: true },
        struct { in: string, out: boolean } { in: "application/javascript/version=1.8", out: false },
        struct { in: string, out: boolean } { in: "text/javascript", out: true },
        struct { in: string, out: boolean } { in: "application/json", out: true },
        struct { in: string, out: boolean } { in: "application/ld+json", out: true },
        struct { in: string, out: boolean } { in: "module", out: true }
    ]
    for test in tests {
        if is_js_type(test.in) != test.out {
            t.common.errorf("isJSType(%q) = %v, want %v", test.in, not test.out, test.out)
        }
    }
}

export function benchmark_js_val_escaper_with_num(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            js_val_escaper(3.141592654)
            i += 1
        }
    }
}

export function benchmark_js_val_escaper_with_str(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            js_val_escaper("The <i>quick</i>,\r\n<span style='color:brown'>brown</span> fox jumps\u2028over the <canine class=\"lazy\">dog</canine>")
            i += 1
        }
    }
}

export function benchmark_js_val_escaper_with_str_no_specials(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            js_val_escaper("The quick, brown fox jumps over the lazy dog")
            i += 1
        }
    }
}

export function benchmark_js_val_escaper_with_obj(b: &testing::B) {
    let o = struct { export s: string, export n: integer } { s: "The <i>quick</i>,\r\n<span style='color:brown'>brown</span> fox jumps\u2028over the <canine class=\"lazy\">dog</canine>\u2028", n: 42 }
    {
        let mutable i = 0
        while i < b.n {
            js_val_escaper(o)
            i += 1
        }
    }
}

export function benchmark_js_val_escaper_with_obj_no_specials(b: &testing::B) {
    let o = struct { export s: string, export n: integer } { s: "The quick, brown fox jumps over the lazy dog", n: 42 }
    {
        let mutable i = 0
        while i < b.n {
            js_val_escaper(o)
            i += 1
        }
    }
}

export function benchmark_js_str_escaper_no_specials(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            js_str_escaper("The quick, brown fox jumps over the lazy dog.")
            i += 1
        }
    }
}

export function benchmark_js_str_escaper(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            js_str_escaper("The <i>quick</i>,\r\n<span style='color:brown'>brown</span> fox jumps\u2028over the <canine class=\"lazy\">dog</canine>")
            i += 1
        }
    }
}

export function benchmark_js_regexp_escaper_no_specials(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            js_regexp_escaper("The quick, brown fox jumps over the lazy dog")
            i += 1
        }
    }
}

export function benchmark_js_regexp_escaper(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            js_regexp_escaper("The <i>quick</i>,\r\n<span style='color:brown'>brown</span> fox jumps\u2028over the <canine class=\"lazy\">dog</canine>")
            i += 1
        }
    }
}
