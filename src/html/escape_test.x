// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/escape_test.go
module html

import strings
import testing

struct UnescapeTest {
    desc: string,
    html: string,
    unescaped: string,
}

let unescape_tests: [UnescapeTest] = [
    UnescapeTest { desc: "copy", html: "A\ttext\nstring", unescaped: "A\ttext\nstring" },
    UnescapeTest { desc: "simple", html: "&amp; &gt; &lt;", unescaped: "& > <" },
    UnescapeTest { desc: "stringEnd", html: "&amp &amp", unescaped: "& &" },
    UnescapeTest { desc: "multiCodepoint", html: "text &gesl; blah", unescaped: "text \u22db\ufe00 blah" },
    UnescapeTest { desc: "decimalEntity", html: "Delta = &#916; ", unescaped: "Delta = Δ " },
    UnescapeTest { desc: "hexadecimalEntity", html: "Lambda = &#x3bb; = &#X3Bb ", unescaped: "Lambda = λ = λ " },
    UnescapeTest { desc: "numericEnds", html: "&# &#x &#128;43 &copy = &#169f = &#xa9", unescaped: "&# &#x €43 © = ©f = ©" },
    UnescapeTest { desc: "numericReplacements", html: "Footnote&#x87;", unescaped: "Footnote‡" },
    UnescapeTest { desc: "copySingleAmpersand", html: "&", unescaped: "&" },
    UnescapeTest { desc: "copyAmpersandNonEntity", html: "text &test", unescaped: "text &test" },
    UnescapeTest { desc: "copyAmpersandHash", html: "text &#", unescaped: "text &#" }
]

export function test_unescape(mutable t: &testing::T) {
    for tt in unescape_tests {
        let unescaped = unescape_string(tt.html)
        if unescaped != tt.unescaped {
            t.common.errorf("TestUnescape %s: want %q, got %q", tt.desc, tt.unescaped, unescaped)
        }
    }
}

export function test_unescape_escape(mutable t: &testing::T) {
    let ss = [
        "", "abc def", "a & b", "a&amp;b", "a &amp b", "&quot;", "\"", "\"<&>\"",
        "&quot;&lt;&amp;&gt;&quot;", "3&5==1 && 0<1, \"0&lt;1\", a+acute=&aacute;",
        "The special characters are: <, >, &, ' and \""
    ]
    for s in ss {
        {
            let got = unescape_string(escape_string(s))
            if got != s {
                t.common.errorf("got %q want %q", got, s)
            }
        }
    }
}

let bench_escape_data = strings::repeat("AAAAA < BBBBB > CCCCC & DDDDD ' EEEEE \" ", 100)

let bench_escape_none = strings::repeat("AAAAA x BBBBB x CCCCC x DDDDD x EEEEE x ", 100)

let bench_unescape_sparse = strings::repeat(strings::repeat("AAAAA x BBBBB x CCCCC x DDDDD x EEEEE x ", 10) + "&amp;", 10)

let bench_unescape_dense = strings::repeat("&amp;&lt; &amp; &lt;", 100)

export function benchmark_escape(b: &testing::B) {
    let mutable n = 0
    {
        let mutable i = 0
        while i < b.n {
            n += escape_string(bench_escape_data).length()
            i += 1
        }
    }
}

export function benchmark_escape_none(b: &testing::B) {
    let mutable n = 0
    {
        let mutable i = 0
        while i < b.n {
            n += escape_string(bench_escape_none).length()
            i += 1
        }
    }
}

export function benchmark_unescape(b: &testing::B) {
    let s = escape_string(bench_escape_data)
    let mutable n = 0
    {
        let mutable i = 0
        while i < b.n {
            n += unescape_string(s).length()
            i += 1
        }
    }
}

export function benchmark_unescape_none(b: &testing::B) {
    let s = escape_string(bench_escape_none)
    let mutable n = 0
    {
        let mutable i = 0
        while i < b.n {
            n += unescape_string(s).length()
            i += 1
        }
    }
}

export function benchmark_unescape_sparse(b: &testing::B) {
    let mutable n = 0
    {
        let mutable i = 0
        while i < b.n {
            n += unescape_string(bench_unescape_sparse).length()
            i += 1
        }
    }
}

export function benchmark_unescape_dense(b: &testing::B) {
    let mutable n = 0
    {
        let mutable i = 0
        while i < b.n {
            n += unescape_string(bench_unescape_dense).length()
            i += 1
        }
    }
}
