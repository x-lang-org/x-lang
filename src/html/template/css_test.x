// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/css_test.go
module template

import strconv
import strings
import testing

export function test_ends_with_css_keyword(mutable t: &testing::T) {
    let tests: [struct { css: string, kw: string, want: boolean }] = [
        struct { css: string, kw: string, want: boolean } { css: "", kw: "url", want: false },
        struct { css: string, kw: string, want: boolean } { css: "url", kw: "url", want: true },
        struct { css: string, kw: string, want: boolean } { css: "URL", kw: "url", want: true },
        struct { css: string, kw: string, want: boolean } { css: "Url", kw: "url", want: true },
        struct { css: string, kw: string, want: boolean } { css: "url", kw: "important", want: false },
        struct { css: string, kw: string, want: boolean } { css: "important", kw: "important", want: true },
        struct { css: string, kw: string, want: boolean } { css: "image-url", kw: "url", want: false },
        struct { css: string, kw: string, want: boolean } { css: "imageurl", kw: "url", want: false },
        struct { css: string, kw: string, want: boolean } { css: "image url", kw: "url", want: true }
    ]
    for test in tests {
        let got = ends_with_css_keyword(test.css as [byte], test.kw)
        if got != test.want {
            t.common.errorf("want %t but got %t for css=%v, kw=%v", test.want, got, test.css, test.kw)
        }
    }
}

export function test_is_css_nmchar(mutable t: &testing::T) {
    let tests: [struct { rune: character, want: boolean }] = [
        struct { rune: int32, want: boolean } { rune: 0, want: false },
        struct { rune: int32, want: boolean } { rune: '0', want: true },
        struct { rune: int32, want: boolean } { rune: '9', want: true },
        struct { rune: int32, want: boolean } { rune: 'A', want: true },
        struct { rune: int32, want: boolean } { rune: 'Z', want: true },
        struct { rune: int32, want: boolean } { rune: 'a', want: true },
        struct { rune: int32, want: boolean } { rune: 'z', want: true },
        struct { rune: int32, want: boolean } { rune: '_', want: true },
        struct { rune: int32, want: boolean } { rune: '-', want: true },
        struct { rune: int32, want: boolean } { rune: ':', want: false },
        struct { rune: int32, want: boolean } { rune: ';', want: false },
        struct { rune: int32, want: boolean } { rune: ' ', want: false },
        struct { rune: int32, want: boolean } { rune: 0x7f, want: false },
        struct { rune: int32, want: boolean } { rune: 0x80, want: true },
        struct { rune: int32, want: boolean } { rune: 0x1234, want: true },
        struct { rune: int32, want: boolean } { rune: 0xd800, want: false },
        struct { rune: int32, want: boolean } { rune: 0xdc00, want: false },
        struct { rune: int32, want: boolean } { rune: 0xfffe, want: false },
        struct { rune: int32, want: boolean } { rune: 0x10000, want: true },
        struct { rune: int32, want: boolean } { rune: 0x110000, want: false }
    ]
    for test in tests {
        let got = is_css_nmchar(test.rune)
        if got != test.want {
            t.common.errorf("%q: want %t but got %t", test.rune as string, test.want, got)
        }
    }
}

export function test_decode_css(mutable t: &testing::T) {
    let tests: [struct { css: string, want: string }] = [
        struct { css: string, want: string } { css: "", want: "" },
        struct { css: string, want: string } { css: "foo", want: "foo" },
        struct { css: string, want: string } { css: "foo\\", want: "foo" },
        struct { css: string, want: string } { css: "foo\\\\", want: "foo\\" },
        struct { css: string, want: string } { css: "\\", want: "" },
        struct { css: string, want: string } { css: "\\A", want: "\n" },
        struct { css: string, want: string } { css: "\\a", want: "\n" },
        struct { css: string, want: string } { css: "\\0a", want: "\n" },
        struct { css: string, want: string } { css: "\\00000a", want: "\n" },
        struct { css: string, want: string } { css: "\\000000a", want: "\u0000a" },
        struct { css: string, want: string } { css: "\\1234 5", want: "\u1234" + "5" },
        struct { css: string, want: string } { css: "\\1234\\20 5", want: "\u1234" + " 5" },
        struct { css: string, want: string } { css: "\\1234\\A 5", want: "\u1234" + "\n5" },
        struct { css: string, want: string } { css: "\\1234\t5", want: "\u1234" + "5" },
        struct { css: string, want: string } { css: "\\1234\n5", want: "\u1234" + "5" },
        struct { css: string, want: string } { css: "\\1234\r\n5", want: "\u1234" + "5" },
        struct { css: string, want: string } { css: "\\12345", want: "\U00012345" },
        struct { css: string, want: string } { css: "\\\\", want: "\\" },
        struct { css: string, want: string } { css: "\\\\ ", want: "\\ " },
        struct { css: string, want: string } { css: "\\\"", want: "\"" },
        struct { css: string, want: string } { css: "\\'", want: "'" },
        struct { css: string, want: string } { css: "\\.", want: "." },
        struct { css: string, want: string } { css: "\\. .", want: ". ." },
        struct { css: string, want: string } { css: "The \\3c i\\3equick\\3c/i\\3e,\\d\\A\\3cspan style=\\27 color:brown\\27\\3e brown\\3c/span\\3e  fox jumps\\2028over the \\3c canine class=\\22lazy\\22 \\3e dog\\3c/canine\\3e", want: "The <i>quick</i>,\r\n<span style='color:brown'>brown</span> fox jumps\u2028over the <canine class=\"lazy\">dog</canine>" }
    ]
    for test in tests {
        let got1 = decode_css(test.css as [byte]) as string
        if got1 != test.want {
            t.common.errorf("%q: want\n\t%q\nbut got\n\t%q", test.css, test.want, got1)
        }
        let recoded = css_escaper(got1)
        {
            let got2 = decode_css(recoded as [byte]) as string
            if got2 != test.want {
                t.common.errorf("%q: escape & decode not dual for %q", test.css, recoded)
            }
        }
    }
}

export function test_hex_decode(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 0x200000 {
            let mutable s = strconv::format_int(i as int64, 16)
            {
                let got = hex_decode(s as [byte]) as integer
                if got != i {
                    t.common.errorf("%s: want %d but got %d", s, i, got)
                }
            }
            s = strings::to_upper(s)
            {
                let got = hex_decode(s as [byte]) as integer
                if got != i {
                    t.common.errorf("%s: want %d but got %d", s, i, got)
                }
            }
            i += 101
        }
    }
}

export function test_skip_css_space(mutable t: &testing::T) {
    let tests: [struct { css: string, want: string }] = [
        struct { css: string, want: string } { css: "", want: "" },
        struct { css: string, want: string } { css: "foo", want: "foo" },
        struct { css: string, want: string } { css: "\n", want: "" },
        struct { css: string, want: string } { css: "\r\n", want: "" },
        struct { css: string, want: string } { css: "\r", want: "" },
        struct { css: string, want: string } { css: "\t", want: "" },
        struct { css: string, want: string } { css: " ", want: "" },
        struct { css: string, want: string } { css: "\f", want: "" },
        struct { css: string, want: string } { css: " foo", want: "foo" },
        struct { css: string, want: string } { css: "  foo", want: " foo" },
        struct { css: string, want: string } { css: "\\20", want: "\\20" }
    ]
    for test in tests {
        let got = skip_css_space(test.css as [byte]) as string
        if got != test.want {
            t.common.errorf("%q: want %q but got %q", test.css, test.want, got)
        }
    }
}

export function test_css_escaper(mutable t: &testing::T) {
    let input = "\x00\x01\x02\x03\x04\x05\x06\x07\x08\t\n\x0b\x0c\r\x0e\x0f" + "\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f" + " !\"#$%&'()*+,-./" + "0123456789:;<=>?" + "@ABCDEFGHIJKLMNO" + "PQRSTUVWXYZ[\\]^_" + "`abcdefghijklmno" + "pqrstuvwxyz{|}~\x7f" + "\u00A0\u0100\u2028\u2029\ufeff\U0001D11E"
    let want = "\\0\x01\x02\x03\x04\x05\x06\x07" + "\x08\\9 \\a\x0b\\c \\d\x0E\x0F" + "\x10\x11\x12\x13\x14\x15\x16\x17" + "\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f" + " !\\22#$%\\26\\27\\28\\29*\\2b,-.\\2f " + "0123456789\\3a\\3b\\3c=\\3e?" + "@ABCDEFGHIJKLMNO" + "PQRSTUVWXYZ[\\\\]^_" + "`abcdefghijklmno" + "pqrstuvwxyz\\7b|\\7d~" + "\u007f" + "\u00A0\u0100\u2028\u2029\ufeff\U0001D11E"
    let mutable got = css_escaper(input)
    if got != want {
        t.common.errorf("encode: want\n\t%q\nbut got\n\t%q", want, got)
    }
    got = decode_css(got as [byte]) as string
    if input != got {
        t.common.errorf("decode: want\n\t%q\nbut got\n\t%q", input, got)
    }
}

export function test_css_value_filter(mutable t: &testing::T) {
    let tests: [struct { css: string, want: string }] = [
        struct { css: string, want: string } { css: "", want: "" },
        struct { css: string, want: string } { css: "foo", want: "foo" },
        struct { css: string, want: string } { css: "0", want: "0" },
        struct { css: string, want: string } { css: "0px", want: "0px" },
        struct { css: string, want: string } { css: "-5px", want: "-5px" },
        struct { css: string, want: string } { css: "1.25in", want: "1.25in" },
        struct { css: string, want: string } { css: "+.33em", want: "+.33em" },
        struct { css: string, want: string } { css: "100%", want: "100%" },
        struct { css: string, want: string } { css: "12.5%", want: "12.5%" },
        struct { css: string, want: string } { css: ".foo", want: ".foo" },
        struct { css: string, want: string } { css: "#bar", want: "#bar" },
        struct { css: string, want: string } { css: "corner-radius", want: "corner-radius" },
        struct { css: string, want: string } { css: "-moz-corner-radius", want: "-moz-corner-radius" },
        struct { css: string, want: string } { css: "#000", want: "#000" },
        struct { css: string, want: string } { css: "#48f", want: "#48f" },
        struct { css: string, want: string } { css: "#123456", want: "#123456" },
        struct { css: string, want: string } { css: "U+00-FF, U+980-9FF", want: "U+00-FF, U+980-9FF" },
        struct { css: string, want: string } { css: "color: red", want: "color: red" },
        struct { css: string, want: string } { css: "<!--", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "-->", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "<![CDATA[", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "]]>", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "</style", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "\"", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "'", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "`", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "\x00", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "/* foo */", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "//", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "[href=~", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "expression(alert(1337))", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "-expression(alert(1337))", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "expression", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "Expression", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "EXPRESSION", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "-moz-binding", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "-expr\x00ession(alert(1337))", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "-expr\\0ession(alert(1337))", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "-express\\69on(alert(1337))", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "-express\\69 on(alert(1337))", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "-exp\\72 ession(alert(1337))", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "-exp\\52 ession(alert(1337))", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "-exp\\000052 ession(alert(1337))", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "-expre\\0000073sion", want: "-expre\x073sion" },
        struct { css: string, want: string } { css: "@import url evil.css", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: "<", want: "ZgotmplZ" },
        struct { css: string, want: string } { css: ">", want: "ZgotmplZ" }
    ]
    for test in tests {
        let got = css_value_filter(test.css)
        if got != test.want {
            t.common.errorf("%q: want %q but got %q", test.css, test.want, got)
        }
    }
}

export function benchmark_css_escaper(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            css_escaper("The <i>quick</i>,\r\n<span style='color:brown'>brown</span> fox jumps\u2028over the <canine class=\"lazy\">dog</canine>")
            i += 1
        }
    }
}

export function benchmark_css_escaper_no_specials(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            css_escaper("The quick, brown fox jumps over the lazy dog.")
            i += 1
        }
    }
}

export function benchmark_decode_css(mutable b: &testing::B) {
    let s = "The \\3c i\\3equick\\3c/i\\3e,\\d\\A\\3cspan style=\\27 color:brown\\27\\3e brown\\3c/span\\3e fox jumps\\2028over the \\3c canine class=\\22lazy\\22 \\3edog\\3c/canine\\3e" as [byte]
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            decode_css(s)
            i += 1
        }
    }
}

export function benchmark_decode_css_no_specials(mutable b: &testing::B) {
    let s = "The quick, brown fox jumps over the lazy dog." as [byte]
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            decode_css(s)
            i += 1
        }
    }
}

export function benchmark_css_value_filter(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            css_value_filter("  e\\78preS\\0Sio/**/n(alert(1337))")
            i += 1
        }
    }
}

export function benchmark_css_value_filter_ok(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            css_value_filter("Times New Roman")
            i += 1
        }
    }
}
