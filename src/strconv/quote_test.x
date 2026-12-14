// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strconv/quote_test.go
module strconv_test

import strconv as .
import strings
import testing
import unicode

// Verify that our IsPrint agrees with unicode.IsPrint.
export function test_is_print(mutable t: &testing::T) {
    let mutable n = 0
    {
        let mutable r = 0 as character
        while r <= unicode::MAX_RUNE {
            if is_print(r) != unicode::is_print(r) {
                t.common.errorf("IsPrint(%U)=%t incorrect", r, is_print(r))
                n += 1
                if n > 10 {
                    return
                }
            }
            r += 1
        }
    }
}

// Verify that our IsGraphic agrees with unicode.IsGraphic.
export function test_is_graphic(mutable t: &testing::T) {
    let mutable n = 0
    {
        let mutable r = 0 as character
        while r <= unicode::MAX_RUNE {
            if is_graphic(r) != unicode::is_graphic(r) {
                t.common.errorf("IsGraphic(%U)=%t incorrect", r, is_graphic(r))
                n += 1
                if n > 10 {
                    return
                }
            }
            r += 1
        }
    }
}

struct QuoteTest {
    in: string,
    out: string,
    ascii: string,
    graphic: string,
}

let quotetests: [QuoteTest] = [QuoteTest {
    in: "\a\b\f\r\n\t\v",
    out: "\"\\a\\b\\f\\r\\n\\t\\v\"",
    ascii: "\"\\a\\b\\f\\r\\n\\t\\v\"",
    graphic: "\"\\a\\b\\f\\r\\n\\t\\v\"",
}, QuoteTest { in: "\\", out: "\"\\\\\"", ascii: "\"\\\\\"", graphic: "\"\\\\\"" }, QuoteTest { in: "abc\xffdef", out: "\"abc\\xffdef\"", ascii: "\"abc\\xffdef\"", graphic: "\"abc\\xffdef\"" }, QuoteTest { in: "\u263a", out: "\"☺\"", ascii: "\"\\u263a\"", graphic: "\"☺\"" }, QuoteTest { in: "\U0010ffff", out: "\"\\U0010ffff\"", ascii: "\"\\U0010ffff\"", graphic: "\"\\U0010ffff\"" }, QuoteTest { in: "\x04", out: "\"\\x04\"", ascii: "\"\\x04\"", graphic: "\"\\x04\"" }, QuoteTest {
    in: "!\u00a0!\u2000!\u3000!",
    out: "\"!\\u00a0!\\u2000!\\u3000!\"",
    ascii: "\"!\\u00a0!\\u2000!\\u3000!\"",
    graphic: "\"!\u00a0!\u2000!\u3000!\"",
}, QuoteTest { in: "\x7f", out: "\"\\x7f\"", ascii: "\"\\x7f\"", graphic: "\"\\x7f\"" }]

export function test_quote(mutable t: &testing::T) {
    for tt in quotetests {
        {
            let out = quote(tt.in)
            if out != tt.out {
                t.common.errorf("Quote(%s) = %s, want %s", tt.in, out, tt.out)
            }
        }
        {
            let out = append_quote("abc" as [byte], tt.in)
            if out as string != "abc" + tt.out {
                t.common.errorf("AppendQuote(%q, %s) = %s, want %s", "abc", tt.in, out, "abc" + tt.out)
            }
        }
    }
}

export function test_quote_to_ascii(mutable t: &testing::T) {
    for tt in quotetests {
        {
            let out = quote_to_ascii(tt.in)
            if out != tt.ascii {
                t.common.errorf("QuoteToASCII(%s) = %s, want %s", tt.in, out, tt.ascii)
            }
        }
        {
            let out = append_quote_to_ascii("abc" as [byte], tt.in)
            if out as string != "abc" + tt.ascii {
                t.common.errorf("AppendQuoteToASCII(%q, %s) = %s, want %s", "abc", tt.in, out, "abc" + tt.ascii)
            }
        }
    }
}

export function test_quote_to_graphic(mutable t: &testing::T) {
    for tt in quotetests {
        {
            let out = quote_to_graphic(tt.in)
            if out != tt.graphic {
                t.common.errorf("QuoteToGraphic(%s) = %s, want %s", tt.in, out, tt.graphic)
            }
        }
        {
            let out = append_quote_to_graphic("abc" as [byte], tt.in)
            if out as string != "abc" + tt.graphic {
                t.common.errorf("AppendQuoteToGraphic(%q, %s) = %s, want %s", "abc", tt.in, out, "abc" + tt.graphic)
            }
        }
    }
}

export function benchmark_quote(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            quote("\a\b\f\r\n\t\v\a\b\f\r\n\t\v\a\b\f\r\n\t\v")
            i += 1
        }
    }
}

export function benchmark_quote_rune(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            quote_rune('\a')
            i += 1
        }
    }
}

let mutable bench_quote_buf: [byte] = nil

export function benchmark_append_quote(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            bench_quote_buf = append_quote(bench_quote_buf[..<0], "\a\b\f\r\n\t\v\a\b\f\r\n\t\v\a\b\f\r\n\t\v")
            i += 1
        }
    }
}

let mutable bench_quote_rune_buf: [byte] = nil

export function benchmark_append_quote_rune(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            bench_quote_rune_buf = append_quote_rune(bench_quote_rune_buf[..<0], '\a')
            i += 1
        }
    }
}

struct QuoteRuneTest {
    in: character,
    out: string,
    ascii: string,
    graphic: string,
}

let quoterunetests: [QuoteRuneTest] = [
    QuoteRuneTest { in: 'a', out: "'a'", ascii: "'a'", graphic: "'a'" },
    QuoteRuneTest { in: '\a', out: "'\\a'", ascii: "'\\a'", graphic: "'\\a'" },
    QuoteRuneTest { in: '\\', out: "'\\\\'", ascii: "'\\\\'", graphic: "'\\\\'" },
    QuoteRuneTest { in: 0xFF, out: "'ÿ'", ascii: "'\\u00ff'", graphic: "'ÿ'" },
    QuoteRuneTest { in: 0x263a, out: "'☺'", ascii: "'\\u263a'", graphic: "'☺'" },
    QuoteRuneTest { in: 0xdead, out: "'�'", ascii: "'\\ufffd'", graphic: "'�'" },
    QuoteRuneTest { in: 0xfffd, out: "'�'", ascii: "'\\ufffd'", graphic: "'�'" },
    QuoteRuneTest { in: 0x0010ffff, out: "'\\U0010ffff'", ascii: "'\\U0010ffff'", graphic: "'\\U0010ffff'" },
    QuoteRuneTest { in: 0x0010ffff + 1, out: "'�'", ascii: "'\\ufffd'", graphic: "'�'" },
    QuoteRuneTest { in: 0x04, out: "'\\x04'", ascii: "'\\x04'", graphic: "'\\x04'" },
    QuoteRuneTest { in: '\u00a0', out: "'\\u00a0'", ascii: "'\\u00a0'", graphic: "'\u00a0'" },
    QuoteRuneTest { in: '\u2000', out: "'\\u2000'", ascii: "'\\u2000'", graphic: "'\u2000'" },
    QuoteRuneTest { in: '\u3000', out: "'\\u3000'", ascii: "'\\u3000'", graphic: "'\u3000'" }
]

export function test_quote_rune(mutable t: &testing::T) {
    for tt in quoterunetests {
        {
            let out = quote_rune(tt.in)
            if out != tt.out {
                t.common.errorf("QuoteRune(%U) = %s, want %s", tt.in, out, tt.out)
            }
        }
        {
            let out = append_quote_rune("abc" as [byte], tt.in)
            if out as string != "abc" + tt.out {
                t.common.errorf("AppendQuoteRune(%q, %U) = %s, want %s", "abc", tt.in, out, "abc" + tt.out)
            }
        }
    }
}

export function test_quote_rune_to_ascii(mutable t: &testing::T) {
    for tt in quoterunetests {
        {
            let out = quote_rune_to_ascii(tt.in)
            if out != tt.ascii {
                t.common.errorf("QuoteRuneToASCII(%U) = %s, want %s", tt.in, out, tt.ascii)
            }
        }
        {
            let out = append_quote_rune_to_ascii("abc" as [byte], tt.in)
            if out as string != "abc" + tt.ascii {
                t.common.errorf("AppendQuoteRuneToASCII(%q, %U) = %s, want %s", "abc", tt.in, out, "abc" + tt.ascii)
            }
        }
    }
}

export function test_quote_rune_to_graphic(mutable t: &testing::T) {
    for tt in quoterunetests {
        {
            let out = quote_rune_to_graphic(tt.in)
            if out != tt.graphic {
                t.common.errorf("QuoteRuneToGraphic(%U) = %s, want %s", tt.in, out, tt.graphic)
            }
        }
        {
            let out = append_quote_rune_to_graphic("abc" as [byte], tt.in)
            if out as string != "abc" + tt.graphic {
                t.common.errorf("AppendQuoteRuneToGraphic(%q, %U) = %s, want %s", "abc", tt.in, out, "abc" + tt.graphic)
            }
        }
    }
}

struct CanBackquoteTest {
    in: string,
    out: boolean,
}

let canbackquotetests: [CanBackquoteTest] = [
    CanBackquoteTest { in: "`", out: false },
    CanBackquoteTest { in: 0 as character as string, out: false },
    CanBackquoteTest { in: 1 as character as string, out: false },
    CanBackquoteTest { in: 2 as character as string, out: false },
    CanBackquoteTest { in: 3 as character as string, out: false },
    CanBackquoteTest { in: 4 as character as string, out: false },
    CanBackquoteTest { in: 5 as character as string, out: false },
    CanBackquoteTest { in: 6 as character as string, out: false },
    CanBackquoteTest { in: 7 as character as string, out: false },
    CanBackquoteTest { in: 8 as character as string, out: false },
    CanBackquoteTest { in: 9 as character as string, out: true },
    CanBackquoteTest { in: 10 as character as string, out: false },
    CanBackquoteTest { in: 11 as character as string, out: false },
    CanBackquoteTest { in: 12 as character as string, out: false },
    CanBackquoteTest { in: 13 as character as string, out: false },
    CanBackquoteTest { in: 14 as character as string, out: false },
    CanBackquoteTest { in: 15 as character as string, out: false },
    CanBackquoteTest { in: 16 as character as string, out: false },
    CanBackquoteTest { in: 17 as character as string, out: false },
    CanBackquoteTest { in: 18 as character as string, out: false },
    CanBackquoteTest { in: 19 as character as string, out: false },
    CanBackquoteTest { in: 20 as character as string, out: false },
    CanBackquoteTest { in: 21 as character as string, out: false },
    CanBackquoteTest { in: 22 as character as string, out: false },
    CanBackquoteTest { in: 23 as character as string, out: false },
    CanBackquoteTest { in: 24 as character as string, out: false },
    CanBackquoteTest { in: 25 as character as string, out: false },
    CanBackquoteTest { in: 26 as character as string, out: false },
    CanBackquoteTest { in: 27 as character as string, out: false },
    CanBackquoteTest { in: 28 as character as string, out: false },
    CanBackquoteTest { in: 29 as character as string, out: false },
    CanBackquoteTest { in: 30 as character as string, out: false },
    CanBackquoteTest { in: 31 as character as string, out: false },
    CanBackquoteTest { in: 0x7F as character as string, out: false },
    CanBackquoteTest { in: "' !\"#$%&'()*+,-./:;<=>?@[\\]^_{|}~", out: true },
    CanBackquoteTest { in: "0123456789", out: true },
    CanBackquoteTest { in: "ABCDEFGHIJKLMNOPQRSTUVWXYZ", out: true },
    CanBackquoteTest { in: "abcdefghijklmnopqrstuvwxyz", out: true },
    CanBackquoteTest { in: "☺", out: true }, CanBackquoteTest { in: "\x80", out: false },
    CanBackquoteTest { in: "a\xe0\xa0z", out: false },
    CanBackquoteTest { in: "\ufeffabc", out: false },
    CanBackquoteTest { in: "a\ufeffz", out: false }
]

export function test_can_backquote(mutable t: &testing::T) {
    for tt in canbackquotetests {
        {
            let out = can_backquote(tt.in)
            if out != tt.out {
                t.common.errorf("CanBackquote(%q) = %v, want %v", tt.in, out, tt.out)
            }
        }
    }
}

struct UnQuoteTest {
    in: string,
    out: string,
}

let unquotetests: [UnQuoteTest] = [
    UnQuoteTest { in: "\"\"", out: "" }, UnQuoteTest { in: "\"a\"", out: "a" },
    UnQuoteTest { in: "\"abc\"", out: "abc" }, UnQuoteTest { in: "\"☺\"", out: "☺" },
    UnQuoteTest { in: "\"hello world\"", out: "hello world" },
    UnQuoteTest { in: "\"\\xFF\"", out: "\xFF" }, UnQuoteTest { in: "\"\\377\"", out: "\377" },
    UnQuoteTest { in: "\"\\u1234\"", out: "\u1234" },
    UnQuoteTest { in: "\"\\U00010111\"", out: "\U00010111" },
    UnQuoteTest { in: "\"\\U0001011111\"", out: "\U0001011111" },
    UnQuoteTest { in: "\"\\a\\b\\f\\n\\r\\t\\v\\\\\\\"\"", out: "\a\b\f\n\r\t\v\\\"" },
    UnQuoteTest { in: "\"'\"", out: "'" }, UnQuoteTest { in: "'a'", out: "a" },
    UnQuoteTest { in: "'☹'", out: "☹" }, UnQuoteTest { in: "'\\a'", out: "\a" },
    UnQuoteTest { in: "'\\x10'", out: "\x10" }, UnQuoteTest { in: "'\\377'", out: "\377" },
    UnQuoteTest { in: "'\\u1234'", out: "\u1234" },
    UnQuoteTest { in: "'\\U00010111'", out: "\U00010111" },
    UnQuoteTest { in: "'\\t'", out: "\t" }, UnQuoteTest { in: "' '", out: " " },
    UnQuoteTest { in: "'\\''", out: "'" }, UnQuoteTest { in: "'\"'", out: "\"" },
    UnQuoteTest { in: "``", out: "" }, UnQuoteTest { in: "`a`", out: "a" },
    UnQuoteTest { in: "`abc`", out: "abc" }, UnQuoteTest { in: "`☺`", out: "☺" },
    UnQuoteTest { in: "`hello world`", out: "hello world" },
    UnQuoteTest { in: "`\\xFF`", out: "\\xFF" }, UnQuoteTest { in: "`\\377`", out: "\\377" },
    UnQuoteTest { in: "`\\`", out: "\\" }, UnQuoteTest { in: "`\n`", out: "\n" },
    UnQuoteTest { in: "`	`", out: "\t" }, UnQuoteTest { in: "` `", out: " " },
    UnQuoteTest { in: "`a\rb`", out: "ab" }
]

let misquoted = [
    "", "\"", "\"a", "\"'", "b\"", "\"\\\"", "\"\\9\"", "\"\\19\"", "\"\\129\"", "'\\'",
    "'\\9'", "'\\19'", "'\\129'", "'ab'", "\"\\x1!\"", "\"\\U12345678\"", "\"\\z\"", "`",
    "`xxx", "``x\r", "`\"", "\"\\'\"", "'\\\"'", "\"\n\"", "\"\\n\n\"", "'\n'", "\"\\udead\"",
    "\"\\ud83d\\ude4f\""
]

export function test_unquote(t: &testing::T) {
    for tt in unquotetests {
        test_unquote_inner(t, tt.in, tt.out, nil)
    }
    for tt in quotetests {
        test_unquote_inner(t, tt.out, tt.in, nil)
    }
    for s in misquoted {
        test_unquote_inner(t, s, "", err_syntax)
    }
}

// Issue 23685: invalid UTF-8 should not go through the fast path.
export function test_unquote_invalid_utf8(t: &testing::T) {
    let tests: [struct { in: string, want: string, want_err: Error }] = [
        struct { in: string, want: string, want_err: Error } { in: "\"foo\"", want: "foo" },
        struct { in: string, want: string, want_err: Error } { in: "\"foo", want_err: err_syntax },
        struct { in: string, want: string, want_err: Error } { in: "\"" + "\xc0" + "\"", want: "\xef\xbf\xbd" },
        struct { in: string, want: string, want_err: Error } { in: "\"a" + "\xc0" + "\"", want: "a\xef\xbf\xbd" },
        struct { in: string, want: string, want_err: Error } { in: "\"\\t" + "\xc0" + "\"", want: "\t\xef\xbf\xbd" }
    ]
    for tt in tests {
        test_unquote_inner(t, tt.in, tt.want, tt.want_err)
    }
}

function test_unquote_inner(mutable t: &testing::T, mutable in: string, mutable want: string, mutable want_err: Error) {
    let (mutable got, mutable got_err) = unquote(in)
    if got != want or got_err != want_err {
        t.common.errorf("Unquote(%q) = (%q, %v), want (%q, %v)", in, got, got_err, want, want_err)
    }
    if got_err == nil {
        want = in
    }
    let mutable suffix = "\n\r\\\"`'"
    if in.length() > 0 {
        suffix = strings::replace_all(suffix, in[..<1], "")
    }
    in += suffix
    (got, got_err) = quoted_prefix(in)
    if got_err == nil and want_err != nil {
        (_, want_err) = unquote(got)
        want = got
    }
    if got != want or got_err != want_err {
        t.common.errorf("QuotedPrefix(%q) = (%q, %v), want (%q, %v)", in, got, got_err, want, want_err)
    }
}

export function benchmark_unquote_easy(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            unquote("\"Give me a rock, paper and scissors and I will move the world.\"")
            i += 1
        }
    }
}

export function benchmark_unquote_hard(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            unquote("\"\\x47ive me a \\x72ock, \\x70aper and \\x73cissors and \\x49 will move the world.\"")
            i += 1
        }
    }
}
